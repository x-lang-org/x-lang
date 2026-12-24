/-
  XDesign.StdlibTLSSQLDebugMoreB
  ------------------------------
  Lean 4 core-only (`Init`) contract models for additional uncovered pure
  families in:

    * `stdlib/ext/tls/tls.x`               — curve/signature-scheme/client-auth/
                                             QUIC-level/alert name tables and
                                             fallbacks, verification error
                                             helpers, option presence.
    * `stdlib/ext/database/sql.x`           — result/named-value projection,
                                             row/table clone helpers, table row
                                             matching, parser expect/ident
                                             guards, transaction temp DB fields.
    * `stdlib/ext/database/sqldriver.x`     — driver error constructors, memory
                                             driver and prepare guard, rows
                                             columns/close delegation, rows next
                                             and scan-column transitions.
    * `stdlib/ext/debug/dwarf.x`            — common/basic type accessors, basic
                                             wrapper fallbacks, pointer/qual/
                                             typedef/array/enum/struct/func type
                                             strings, DwarfType and error helpers.
    * `stdlib/ext/debug/rpprof.x`           — CPU state transition, profile
                                             registry put/lookup, new-profile
                                             validation, add/remove entries and
                                             CPU profile start/stop state.
    * `stdlib/ext/debug/rtrace.x`           — next-id allocation, recorder
                                             accessors and `rtrace_format`
                                             percent substitution.
    * `stdlib/platform/os/slog.x`           — prefixed attrs, discard/multi
                                             handlers, handler level updates,
                                             logger/handler projections.
    * `stdlib/platform/os/osx.x`            — root name/ensure-open, file-name and
                                             stat error, process/signal state.
    * `stdlib/platform/net/net.x`           — error predicate stubs, address
                                             constants, wrapper projections,
                                             error constructors and dialer.
    * `stdlib/platform/net/netip.x`         — bit length/classification, as4/
                                             as16 views, from4/from16/zone,
                                             text append/marshal helpers.
    * `stdlib/platform/net/netconn.x`       — error constructors, raw-conn
                                             control guard, address conversions,
                                             socket-info and TCP projections.
    * `stdlib/platform/sync/sync3x.x`       — mutex/rwlock accessors, guard
                                             map/filter-map, PoisonError,
                                             SyncView, LazyLock and MPSC sender
                                             accessors.
    * `stdlib/platform/time/time_ext.x`     — location/clock/parse-error record
                                             helpers, transition-index spec,
                                             location offset/dst/name and
                                             datetime zone fallbacks, text
                                             marshal/append JSON helpers.

  Complements existing `StdlibTLS`, `StdlibPlatformNetSync`,
  `StdlibNetOsDebugMore`, `StdlibPlatformSmallMore`,
  `StdlibTimeNetTextMore`, `StdlibDebugPlatformMore`, `StdlibPlatformFS`,
  `StdlibNetPath`, `StdlibPlatformNetPathMore`, `StdlibTLSSQLUnicodeMore`,
  and `StdlibDebugFormats`; already-proved laws are not repeated.
  Runtime FFI, mutable aliasing, clocks and filesystem effects are abstracted.
  Every proof is complete and kernel-checked with core Lean tactics; the
  ledger is `formal/ProofLedgerTLSSQLDebugMoreB.md`.
-/
import Init

namespace XDesign.Stdlib.TLSSQLDebugMoreB

/-! ## Shared helpers -/

/-- X string/byte lists are modelled as `Nat` character/byte codes. -/
abbrev Str := List Nat
abbrev Bytes := List Nat

/-- Lower an ASCII string literal to a code list. -/
def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

/-- Decimal rendering of a natural number (matches `string(n)`). -/
def natStr (n : Nat) : Str := (Nat.toDigits 10 n).map (fun c => c.toNat)

/-- Decimal rendering of a signed integer (used by fallback constructors). -/
def intStr (n : Int) : Str :=
  if n < 0 then 45 :: natStr n.natAbs else natStr n.toNat

/-- Error kinds used by the modelled helpers. -/
inductive ErrKindM where
  | invalidInput
  | invalidData
  | invalidState
  | unsupported
  | alreadyExists
  | notFound
  | ioFailure
  | other
  deriving DecidableEq, Repr

structure ErrM where
  kind : ErrKindM
  message : Str
  deriving DecidableEq, Repr

/-- Result abstraction mirroring X `Result<T, Error>`. -/
inductive ResM (α : Type) where
  | ok (value : α)
  | err (error : ErrM)
  deriving DecidableEq, Repr

/-- Generic association-list lookup used by the table models. -/
def assocLookup {β : Type} (key : Int) : List (Int × β) → Option β
  | [] => none
  | (k, v) :: rest => if k = key then some v else assocLookup key rest

theorem assocLookup_none_of_forall {β : Type} (key : Int) (xs : List (Int × β))
    (h : ∀ kv ∈ xs, kv.1 ≠ key) : assocLookup key xs = none := by
  induction xs with
  | nil => rfl
  | cons kv rest ih =>
      rcases kv with ⟨k, v⟩
      have hk : k ≠ key := h (k, v) (by simp)
      unfold assocLookup
      rw [ite_eq_right hk]
      apply ih
      intro kv hkv
      exact h kv (by simp [hkv])

/-- Table-driven name formatting with a parenthesised decimal fallback. -/
def tableName (pre : Str) (table : List (Int × Str)) (v : Int) : Str :=
  match assocLookup v table with
  | some s => s
  | none => pre ++ intStr v ++ lit ")"

theorem tableName_fallback (pre : Str) (table : List (Int × Str)) (v : Int)
    (h : ∀ kv ∈ table, kv.1 ≠ v) :
    tableName pre table v = pre ++ intStr v ++ lit ")" := by
  unfold tableName
  rw [assocLookup_none_of_forall v table h]

/-- Structural list copy matching the mutable append-copy loops in the
    sources. -/
def listCopy {α : Type} : List α → List α
  | [] => []
  | x :: xs => x :: listCopy xs

theorem listCopy_eq_self {α : Type} (xs : List α) : listCopy xs = xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih => simp [listCopy, ih]

/-! ==========================================================================
    1. `tls.x` — name tables, fallbacks, error helpers and option presence
    ========================================================================== -/

def tlsCurveTable : List (Int × Str) :=
  [ (23, lit "CurveP256"), (24, lit "CurveP384"),
    (25, lit "CurveP521"), (29, lit "X25519") ]

/-- `tls_curve_id_string` (`tls.x:4168`–`4174`). -/
def tlsCurveIdString (v : Int) : Str :=
  tableName (lit "CurveID(") tlsCurveTable v

def tlsSignatureSchemeTable : List (Int × Str) :=
  [ (0x0401, lit "PKCS1WithSHA256"), (0x0501, lit "PKCS1WithSHA384"),
    (0x0601, lit "PKCS1WithSHA512"), (0x0403, lit "ECDSAWithP256AndSHA256"),
    (0x0503, lit "ECDSAWithP384AndSHA384"), (0x0603, lit "ECDSAWithP521AndSHA512"),
    (0x0804, lit "PSSWithSHA256"), (0x0805, lit "PSSWithSHA384"),
    (0x0806, lit "PSSWithSHA512"), (0x0807, lit "Ed25519") ]

/-- `tls_signature_scheme_string` (`tls.x:4176`–`4188`). -/
def tlsSignatureSchemeString (v : Int) : Str :=
  tableName (lit "SignatureScheme(0x") tlsSignatureSchemeTable v

def tlsClientAuthTable : List (Int × Str) :=
  [ (0, lit "NoClientCert"), (1, lit "RequestClientCert"),
    (2, lit "RequireAnyClientCert"), (3, lit "VerifyClientCertIfGiven"),
    (4, lit "RequireAndVerifyClientCert") ]

/-- `tls_client_auth_type_string` (`tls.x:4190`–`4197`). -/
def tlsClientAuthTypeString (v : Int) : Str :=
  tableName (lit "ClientAuthType(") tlsClientAuthTable v

def tlsQuicLevelTable : List (Int × Str) :=
  [ (0, lit "Initial"), (1, lit "Early"),
    (2, lit "Handshake"), (3, lit "Application") ]

/-- `tls_quic_encryption_level_string` (`tls.x:4199`–`4205`). -/
def tlsQuicEncryptionLevelString (v : Int) : Str :=
  tableName (lit "QUICEncryptionLevel(") tlsQuicLevelTable v

def tlsAlertTable : List (Int × Str) :=
  [ (0, lit "tls: close notify"), (10, lit "tls: unexpected message"),
    (20, lit "tls: bad record MAC"), (21, lit "tls: decryption failed"),
    (22, lit "tls: record overflow"), (30, lit "tls: decompression failure"),
    (40, lit "tls: handshake failure"), (42, lit "tls: bad certificate"),
    (43, lit "tls: unsupported certificate"), (44, lit "tls: revoked certificate"),
    (45, lit "tls: expired certificate"), (46, lit "tls: unknown certificate"),
    (47, lit "tls: illegal parameter"), (48, lit "tls: unknown certificate authority"),
    (49, lit "tls: access denied"), (50, lit "tls: error decoding message"),
    (51, lit "tls: error decrypting message"), (60, lit "tls: export restriction"),
    (70, lit "tls: protocol version not supported"), (71, lit "tls: insufficient security level"),
    (80, lit "tls: internal error"), (86, lit "tls: inappropriate fallback"),
    (90, lit "tls: user canceled"), (100, lit "tls: no renegotiation"),
    (109, lit "tls: missing extension"), (110, lit "tls: unsupported extension"),
    (111, lit "tls: certificate unobtainable"), (112, lit "tls: unrecognized name"),
    (113, lit "tls: bad certificate status response"), (114, lit "tls: bad certificate hash value"),
    (115, lit "tls: unknown PSK identity"), (116, lit "tls: certificate required"),
    (120, lit "tls: no application protocol"), (121, lit "tls: encrypted client hello required") ]

/-- `tls_alert_error_error` (`tls.x:4207`–`4243`). -/
def tlsAlertErrorText (v : Int) : Str :=
  tableName (lit "tls: alert(") tlsAlertTable v

theorem tls_name_tables_known :
    tlsCurveIdString 23 = lit "CurveP256" ∧
    tlsCurveIdString 24 = lit "CurveP384" ∧
    tlsCurveIdString 25 = lit "CurveP521" ∧
    tlsCurveIdString 29 = lit "X25519" ∧
    tlsSignatureSchemeString 0x0401 = lit "PKCS1WithSHA256" ∧
    tlsSignatureSchemeString 0x0501 = lit "PKCS1WithSHA384" ∧
    tlsSignatureSchemeString 0x0601 = lit "PKCS1WithSHA512" ∧
    tlsSignatureSchemeString 0x0403 = lit "ECDSAWithP256AndSHA256" ∧
    tlsSignatureSchemeString 0x0503 = lit "ECDSAWithP384AndSHA384" ∧
    tlsSignatureSchemeString 0x0603 = lit "ECDSAWithP521AndSHA512" ∧
    tlsSignatureSchemeString 0x0804 = lit "PSSWithSHA256" ∧
    tlsSignatureSchemeString 0x0805 = lit "PSSWithSHA384" ∧
    tlsSignatureSchemeString 0x0806 = lit "PSSWithSHA512" ∧
    tlsSignatureSchemeString 0x0807 = lit "Ed25519" ∧
    tlsClientAuthTypeString 0 = lit "NoClientCert" ∧
    tlsClientAuthTypeString 1 = lit "RequestClientCert" ∧
    tlsClientAuthTypeString 2 = lit "RequireAnyClientCert" ∧
    tlsClientAuthTypeString 3 = lit "VerifyClientCertIfGiven" ∧
    tlsClientAuthTypeString 4 = lit "RequireAndVerifyClientCert" ∧
    tlsQuicEncryptionLevelString 0 = lit "Initial" ∧
    tlsQuicEncryptionLevelString 1 = lit "Early" ∧
    tlsQuicEncryptionLevelString 2 = lit "Handshake" ∧
    tlsQuicEncryptionLevelString 3 = lit "Application" := by
  decide

theorem tls_name_table_fallbacks (v : Int)
    (hc : ∀ kv ∈ tlsCurveTable, kv.1 ≠ v)
    (hs : ∀ kv ∈ tlsSignatureSchemeTable, kv.1 ≠ v)
    (ha : ∀ kv ∈ tlsClientAuthTable, kv.1 ≠ v)
    (hq : ∀ kv ∈ tlsQuicLevelTable, kv.1 ≠ v) :
    tlsCurveIdString v = lit "CurveID(" ++ intStr v ++ lit ")" ∧
    tlsSignatureSchemeString v = lit "SignatureScheme(0x" ++ intStr v ++ lit ")" ∧
    tlsClientAuthTypeString v = lit "ClientAuthType(" ++ intStr v ++ lit ")" ∧
    tlsQuicEncryptionLevelString v = lit "QUICEncryptionLevel(" ++ intStr v ++ lit ")" := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · unfold tlsCurveIdString
    rw [tableName_fallback _ _ v hc]
  · unfold tlsSignatureSchemeString
    rw [tableName_fallback _ _ v hs]
  · unfold tlsClientAuthTypeString
    rw [tableName_fallback _ _ v ha]
  · unfold tlsQuicEncryptionLevelString
    rw [tableName_fallback _ _ v hq]

theorem tls_alert_error_text_known :
    tlsAlertErrorText 0 = lit "tls: close notify" ∧
    tlsAlertErrorText 10 = lit "tls: unexpected message" ∧
    tlsAlertErrorText 20 = lit "tls: bad record MAC" ∧
    tlsAlertErrorText 40 = lit "tls: handshake failure" ∧
    tlsAlertErrorText 42 = lit "tls: bad certificate" ∧
    tlsAlertErrorText 47 = lit "tls: illegal parameter" ∧
    tlsAlertErrorText 70 = lit "tls: protocol version not supported" ∧
    tlsAlertErrorText 80 = lit "tls: internal error" ∧
    tlsAlertErrorText 112 = lit "tls: unrecognized name" ∧
    tlsAlertErrorText 116 = lit "tls: certificate required" ∧
    tlsAlertErrorText 120 = lit "tls: no application protocol" ∧
    tlsAlertErrorText 121 = lit "tls: encrypted client hello required" := by
  decide

theorem tls_alert_error_text_fallback (v : Int)
    (h : ∀ kv ∈ tlsAlertTable, kv.1 ≠ v) :
    tlsAlertErrorText v = lit "tls: alert(" ++ intStr v ++ lit ")" := by
  unfold tlsAlertErrorText
  rw [tableName_fallback _ _ v h]

def tlsRecordHeaderErrorText (msg : Str) : Str := lit "tls: " ++ msg

def tlsEchRejectionErrorText : Str := lit "tls: server rejected ECH"

def tlsCertVerifyErrorText (err : Str) : Str :=
  lit "tls: failed to verify certificate: " ++ err

def tlsCertVerifyErrorNew (msg : Str) : ErrM :=
  { kind := .invalidData, message := tlsCertVerifyErrorText msg }

def tlsCertVerifyErrorError (err : Str) : Str := tlsCertVerifyErrorText err

def tlsCertVerifyErrorUnwrap (err : Str) : ErrM :=
  { kind := .invalidData, message := err }

theorem tls_error_helper_contracts (msg err : Str) :
    tlsRecordHeaderErrorText msg = lit "tls: " ++ msg ∧
    tlsEchRejectionErrorText = lit "tls: server rejected ECH" ∧
    tlsCertVerifyErrorError err = lit "tls: failed to verify certificate: " ++ err ∧
    (tlsCertVerifyErrorNew msg).kind = .invalidData ∧
    (tlsCertVerifyErrorNew msg).message =
      lit "tls: failed to verify certificate: " ++ msg ∧
    (tlsCertVerifyErrorUnwrap err).kind = .invalidData ∧
    (tlsCertVerifyErrorUnwrap err).message = err := by
  simp [tlsRecordHeaderErrorText, tlsEchRejectionErrorText,
    tlsCertVerifyErrorError, tlsCertVerifyErrorNew, tlsCertVerifyErrorText,
    tlsCertVerifyErrorUnwrap]

def tlsOptionPresent {α : Type} : Option α → Bool
  | none => false
  | some _ => true

theorem tls_option_present_iff {α : Type} (value : Option α) :
    tlsOptionPresent value = true ↔ value ≠ none := by
  cases value with
  | none => simp [tlsOptionPresent]
  | some v => simp [tlsOptionPresent]

/-! ==========================================================================
    2. `sql.x` — named/result helpers, clones, row matching, parser guards,
        transaction temp DB fields
    ========================================================================== -/

inductive SqlValM where
  | nullValue
  | integerValue (n : Int)
  | floatValue (n : Int)
  | textValue (s : Str)
  | bytesValue (b : Bytes)
  | booleanValue (b : Bool)
  deriving DecidableEq, Repr

/-- `sql_value_equal` (`sql.x:225`–`259`); float values share the `Int`
    representation used by the existing SQL ledgers. -/
def sqlValueEqualM : SqlValM → SqlValM → Bool
  | .nullValue, _ => false
  | .integerValue a, .integerValue b => a == b
  | .integerValue a, .floatValue b => a == b
  | .floatValue a, .floatValue b => a == b
  | .floatValue a, .integerValue b => a == b
  | .textValue a, .textValue b => a == b
  | .bytesValue a, .bytesValue b => a == b
  | .booleanValue a, .booleanValue b => a == b
  | _, _ => false

structure SqlResultM where
  lastInsertId : Int
  rowsAffected : Int
  deriving DecidableEq, Repr

structure SqlNamedM where
  name : Str
  ordinal : Int
  value : SqlValM
  deriving DecidableEq, Repr

/-- `sql_named` (`sql.x:380`–`382`). -/
def sqlNamed (name : Str) (value : SqlValM) : SqlNamedM :=
  { name := name, ordinal := 0, value := value }

/-- `sql_result_last_insert_id` (`sql.x:386`–`388`) and
    `sql_result_rows_affected` (`sql.x:390`–`392`). -/
def sqlResultLastInsertId (r : SqlResultM) : ResM Int := .ok r.lastInsertId

def sqlResultRowsAffected (r : SqlResultM) : ResM Int := .ok r.rowsAffected

structure SqlTableM where
  name : Str
  columns : List Str
  rows : List (List SqlValM)
  deriving DecidableEq, Repr

/-- `sql_clone_row` / `sql_clone_rows` / `sql_clone_tables`
    (`sql.x:679`–`714`). -/
def sqlCloneRow (row : List SqlValM) : List SqlValM := listCopy row

def sqlCloneRows : List (List SqlValM) → List (List SqlValM)
  | [] => []
  | row :: rest => sqlCloneRow row :: sqlCloneRows rest

def sqlCloneTable (table : SqlTableM) : SqlTableM :=
  { name := table.name,
    columns := listCopy table.columns,
    rows := sqlCloneRows table.rows }

def sqlCloneTables : List SqlTableM → List SqlTableM
  | [] => []
  | table :: rest => sqlCloneTable table :: sqlCloneTables rest

theorem sql_named_result_clone_laws (name : Str) (value : SqlValM)
    (r : SqlResultM) (row : List SqlValM) (rows : List (List SqlValM))
    (tables : List SqlTableM) :
    (sqlNamed name value).name = name ∧
    (sqlNamed name value).ordinal = 0 ∧
    (sqlNamed name value).value = value ∧
    sqlResultLastInsertId r = .ok r.lastInsertId ∧
    sqlResultRowsAffected r = .ok r.rowsAffected ∧
    sqlCloneRow row = row ∧
    sqlCloneRows rows = rows ∧
    sqlCloneTables tables = tables := by
  have hrows : ∀ rs : List (List SqlValM), sqlCloneRows rs = rs := by
    intro rs
    induction rs with
    | nil => rfl
    | cons r rest ih =>
        simp [sqlCloneRows, sqlCloneRow, listCopy_eq_self, ih]
  have htables : ∀ ts : List SqlTableM, sqlCloneTables ts = ts := by
    intro ts
    induction ts with
    | nil => rfl
    | cons t rest ih =>
        simp [sqlCloneTables, sqlCloneTable, listCopy_eq_self, hrows (t.rows), ih]
  simp [sqlNamed, sqlResultLastInsertId, sqlResultRowsAffected,
    sqlCloneRow, listCopy_eq_self, hrows, htables]

/-- `sql_table_row_matches` (`sql.x:748`–`752`). -/
def sqlTableRowMatchesM (row : List SqlValM) (whereCol : Int)
    (whereValue : SqlValM) : Bool :=
  if whereCol < 0 then true
  else if (row.length : Int) ≤ whereCol then false
  else
    match row[whereCol.toNat]? with
    | some value => sqlValueEqualM value whereValue
    | none => false

theorem sql_table_row_matches_cases (row : List SqlValM) (c : Int)
    (v : SqlValM) :
    (c < 0 → sqlTableRowMatchesM row c v = true) ∧
    (0 ≤ c → (row.length : Int) ≤ c →
      sqlTableRowMatchesM row c v = false) ∧
    (∀ (i : Nat) (rowi : SqlValM), c = (i : Int) → i < row.length →
      row[i]? = some rowi →
      sqlTableRowMatchesM row c v = sqlValueEqualM rowi v) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold sqlTableRowMatchesM
    rw [ite_eq_left h]
  · intro h0 hlen
    unfold sqlTableRowMatchesM
    rw [ite_eq_right (by omega : ¬ c < 0), ite_eq_left hlen]
  · intro i rowi hc hi hget
    subst hc
    have h0 : ¬ ((i : Int) < 0) := by omega
    have hlen : ¬ ((row.length : Int) ≤ (i : Int)) := by omega
    unfold sqlTableRowMatchesM
    rw [ite_eq_right h0, ite_eq_right hlen]
    have ht : ((i : Int).toNat) = i := Int.toNat_natCast i
    rw [ht, hget]

structure SqlTokenM where
  kind : Str
  text : Str
  deriving DecidableEq, Repr

structure SqlParserM where
  tokens : List SqlTokenM
  index : Nat
  deriving DecidableEq, Repr

def sqlParserPeekM (tokens : List SqlTokenM) (index : Nat) : SqlTokenM :=
  tokens.getD index { kind := lit "eof", text := [] }

def asciiLowerM (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def lowerStrM (s : Str) : Str := s.map asciiLowerM

/-- `sql_parser_at_keyword` / `sql_parser_take_keyword` /
    `sql_parser_expect_keyword` (`sql.x:570`–`589`). -/
def sqlAtKeywordM (tokens : List SqlTokenM) (index : Nat) (keyword : Str) : Bool :=
  let token := sqlParserPeekM tokens index
  token.kind == lit "id" && lowerStrM token.text == lowerStrM keyword

def sqlParserTakeKeywordM (tokens : List SqlTokenM) (index : Nat)
    (keyword : Str) : Bool × Nat :=
  if sqlAtKeywordM tokens index keyword then (true, index + 1) else (false, index)

def sqlParserExpectKeywordM (tokens : List SqlTokenM) (index : Nat)
    (keyword : Str) : ResM Unit × Nat :=
  let step := sqlParserTakeKeywordM tokens index keyword
  if step.1 then (.ok (), step.2)
  else (.err { kind := .invalidInput, message := lit "sql: expected " ++ keyword }, step.2)

/-- `sql_parser_at_symbol` / `sql_parser_take_symbol` /
    `sql_parser_expect_symbol` (`sql.x:591`–`609`). -/
def sqlAtSymbolM (tokens : List SqlTokenM) (index : Nat) (symbol : Str) : Bool :=
  let token := sqlParserPeekM tokens index
  token.kind == lit "symbol" && token.text == symbol

def sqlParserTakeSymbolM (tokens : List SqlTokenM) (index : Nat)
    (symbol : Str) : Bool × Nat :=
  if sqlAtSymbolM tokens index symbol then (true, index + 1) else (false, index)

def sqlParserExpectSymbolM (tokens : List SqlTokenM) (index : Nat)
    (symbol : Str) : ResM Unit × Nat :=
  let step := sqlParserTakeSymbolM tokens index symbol
  if step.1 then (.ok (), step.2)
  else (.err { kind := .invalidInput,
                message := lit "sql: expected '" ++ symbol ++ lit "'" }, step.2)

/-- `sql_parser_ident` (`sql.x:611`–`618`). -/
def sqlParserIdentM (tokens : List SqlTokenM) (index : Nat) : ResM Str × Nat :=
  let token := sqlParserPeekM tokens index
  if token.kind = lit "id" then (.ok token.text, index + 1)
  else (.err { kind := .invalidInput,
               message := lit "sql: expected identifier" }, index)

theorem sql_parser_expect_and_ident_laws (tokens : List SqlTokenM)
    (index : Nat) (keyword symbol : Str) :
    (sqlAtKeywordM tokens index keyword = true →
      sqlParserTakeKeywordM tokens index keyword = (true, index + 1) ∧
      sqlParserExpectKeywordM tokens index keyword = (.ok (), index + 1)) ∧
    (sqlAtKeywordM tokens index keyword = false →
      sqlParserTakeKeywordM tokens index keyword = (false, index) ∧
      sqlParserExpectKeywordM tokens index keyword =
        (.err { kind := .invalidInput,
                message := lit "sql: expected " ++ keyword }, index)) ∧
    (sqlAtSymbolM tokens index symbol = true →
      sqlParserTakeSymbolM tokens index symbol = (true, index + 1) ∧
      sqlParserExpectSymbolM tokens index symbol = (.ok (), index + 1)) ∧
    (sqlAtSymbolM tokens index symbol = false →
      sqlParserTakeSymbolM tokens index symbol = (false, index) ∧
      sqlParserExpectSymbolM tokens index symbol =
        (.err { kind := .invalidInput,
                message := lit "sql: expected '" ++ symbol ++ lit "'" }, index)) ∧
    ((sqlParserPeekM tokens index).kind = lit "id" →
      sqlParserIdentM tokens index =
        (.ok (sqlParserPeekM tokens index).text, index + 1)) ∧
    ((sqlParserPeekM tokens index).kind ≠ lit "id" →
      sqlParserIdentM tokens index =
        (.err { kind := .invalidInput,
                message := lit "sql: expected identifier" }, index)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    simp [sqlParserTakeKeywordM, sqlParserExpectKeywordM, h]
  · intro h
    simp [sqlParserTakeKeywordM, sqlParserExpectKeywordM, h]
  · intro h
    simp [sqlParserTakeSymbolM, sqlParserExpectSymbolM, h]
  · intro h
    simp [sqlParserTakeSymbolM, sqlParserExpectSymbolM, h]
  · intro h
    simp [sqlParserIdentM, h]
  · intro h
    simp [sqlParserIdentM, h]

structure SqlDbM where
  tables : List SqlTableM
  closed : Bool
  lastInsertId : Int
  maxOpenConns : Int
  maxIdleConns : Int
  driverName : Str
  connMaxLifetimeNs : Int
  connMaxIdleTimeNs : Int
  openedAtNs : Int
  lastUsedAtNs : Int
  deriving DecidableEq, Repr

structure SqlTxM where
  db : SqlDbM
  tables : List SqlTableM
  lastInsertId : Int
  done : Bool
  readOnly : Bool
  deriving DecidableEq, Repr

/-- `sql_tx_temp` (`sql.x:1554`–`1556`). -/
def sqlTxTemp (tx : SqlTxM) : SqlDbM :=
  { tables := tx.tables,
    closed := false,
    lastInsertId := tx.lastInsertId,
    maxOpenConns := 1,
    maxIdleConns := 1,
    driverName := tx.db.driverName,
    connMaxLifetimeNs := tx.db.connMaxLifetimeNs,
    connMaxIdleTimeNs := tx.db.connMaxIdleTimeNs,
    openedAtNs := tx.db.openedAtNs,
    lastUsedAtNs := tx.db.lastUsedAtNs }

theorem sql_tx_temp_fields (tx : SqlTxM) :
    (sqlTxTemp tx).tables = tx.tables ∧
    (sqlTxTemp tx).closed = false ∧
    (sqlTxTemp tx).lastInsertId = tx.lastInsertId ∧
    (sqlTxTemp tx).maxOpenConns = 1 ∧
    (sqlTxTemp tx).maxIdleConns = 1 ∧
    (sqlTxTemp tx).driverName = tx.db.driverName ∧
    (sqlTxTemp tx).connMaxLifetimeNs = tx.db.connMaxLifetimeNs ∧
    (sqlTxTemp tx).connMaxIdleTimeNs = tx.db.connMaxIdleTimeNs ∧
    (sqlTxTemp tx).openedAtNs = tx.db.openedAtNs ∧
    (sqlTxTemp tx).lastUsedAtNs = tx.db.lastUsedAtNs := by
  simp [sqlTxTemp]

/-! ==========================================================================
    3. `sqldriver.x` — error constructors, memory driver, prepare guard,
        rows columns/close/next and scan-column transitions
    ========================================================================== -/

def sqldriverError (message : Str) : ErrM :=
  { kind := .invalidInput, message := message }

def sqldriverErrSkip : ErrM :=
  sqldriverError (lit "driver: skip fast-path; continue as if unimplemented")

def sqldriverErrBadConn : ErrM :=
  sqldriverError (lit "driver: bad connection")

def sqldriverErrRemoveArgument : ErrM :=
  sqldriverError (lit "driver: remove argument from query")

structure DriverMemM where
  name : Str
  deriving DecidableEq, Repr

def sqldriverMemDriver (name : Str) : DriverMemM :=
  { name := name }

structure DriverConnM where
  closed : Bool
  deriving DecidableEq, Repr

structure DriverStmtM where
  query : Str
  closed : Bool
  deriving DecidableEq, Repr

def sqldriverConnCheck (conn : DriverConnM) : ResM Unit :=
  if conn.closed then .err sqldriverErrBadConn else .ok ()

/-- `sqldriver_conn_prepare` (`sqldriver.x:271`–`278`). -/
def sqldriverConnPrepare (conn : DriverConnM) (query : Str) :
    ResM DriverStmtM :=
  match sqldriverConnCheck conn with
  | .err e => .err e
  | .ok _ => .ok { query := query, closed := false }

theorem sqldriver_errors_mem_and_prepare_laws (name query : Str)
    (conn : DriverConnM) :
    sqldriverErrSkip.kind = .invalidInput ∧
    sqldriverErrSkip.message =
      lit "driver: skip fast-path; continue as if unimplemented" ∧
    sqldriverErrBadConn.kind = .invalidInput ∧
    sqldriverErrBadConn.message = lit "driver: bad connection" ∧
    sqldriverErrRemoveArgument.kind = .invalidInput ∧
    sqldriverErrRemoveArgument.message =
      lit "driver: remove argument from query" ∧
    (sqldriverMemDriver name).name = name ∧
    (conn.closed = true →
      sqldriverConnPrepare conn query = .err sqldriverErrBadConn) ∧
    (conn.closed = false →
      sqldriverConnPrepare conn query =
        .ok { query := query, closed := false }) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro h
    simp [sqldriverConnPrepare, sqldriverConnCheck, h]
  · intro h
    simp [sqldriverConnPrepare, sqldriverConnCheck, h]

/-- SQL row state reused by the sqldriver rows transitions. -/
structure SqlRowsStateM where
  columns : List Str
  data : List (List SqlValM)
  cursor : Nat
  closed : Bool
  hasError : Bool
  errorMessage : Str
  rowsAffected : Int
  deriving DecidableEq, Repr

def sqlRowsColumnsModel (rows : SqlRowsStateM) : ResM (List Str) :=
  if rows.hasError then
    .err { kind := .invalidInput, message := rows.errorMessage }
  else .ok rows.columns

def sqlRowsCloseModel (rows : SqlRowsStateM) : ResM Unit × SqlRowsStateM :=
  (.ok (), { rows with closed := true })

/-- `sqldriver_rows_columns` (`sqldriver.x:433`–`435`) and
    `sqldriver_rows_close` (`437`–`442`). -/
def sqldriverRowsColumns (rows : SqlRowsStateM) : ResM (List Str) :=
  sqlRowsColumnsModel rows

def sqldriverRowsClose (rows : SqlRowsStateM) :
    ResM Unit × SqlRowsStateM :=
  sqlRowsCloseModel rows

theorem sqldriver_rows_columns_close_laws (rows : SqlRowsStateM) :
    (rows.hasError = true →
      sqldriverRowsColumns rows =
        .err { kind := .invalidInput, message := rows.errorMessage }) ∧
    (rows.hasError = false →
      sqldriverRowsColumns rows = .ok rows.columns) ∧
    (sqldriverRowsClose rows).1 = .ok () ∧
    (sqldriverRowsClose rows).2.closed = true ∧
    (sqldriverRowsClose rows).2.columns = rows.columns ∧
    (sqldriverRowsClose rows).2.data = rows.data ∧
    (sqldriverRowsClose rows).2.cursor = rows.cursor := by
  refine ⟨?_, ?_, by simp [sqldriverRowsClose, sqlRowsCloseModel],
    by simp [sqldriverRowsClose, sqlRowsCloseModel],
    by simp [sqldriverRowsClose, sqlRowsCloseModel],
    by simp [sqldriverRowsClose, sqlRowsCloseModel],
    by simp [sqldriverRowsClose, sqlRowsCloseModel]⟩
  · intro h
    unfold sqldriverRowsColumns sqlRowsColumnsModel
    rw [ite_eq_left h]
  · intro h
    unfold sqldriverRowsColumns sqlRowsColumnsModel
    rw [ite_eq_right (by simp [h])]

def sqlRowsNextModel (rows : SqlRowsStateM) : Bool × SqlRowsStateM :=
  if rows.closed || rows.hasError then (false, rows)
  else if rows.cursor < rows.data.length then
    (true, { rows with cursor := rows.cursor + 1 })
  else (false, rows)

def sqlRowsScanModel (rows : SqlRowsStateM) : ResM (List SqlValM) :=
  if rows.hasError then
    .err { kind := .invalidInput, message := rows.errorMessage }
  else if rows.closed then
    .err { kind := .invalidInput, message := lit "sql: Rows are closed" }
  else if rows.cursor = 0 ∨ rows.data.length < rows.cursor then
    .err { kind := .invalidInput, message := lit "sql: no rows in result set" }
  else
    .ok (rows.data.getD (rows.cursor - 1) [])

/-- `sqldriver_rows_next` (`sqldriver.x:444`–`456`). -/
def sqldriverRowsNext (rows : SqlRowsStateM) :
    ResM (Option (List SqlValM)) × SqlRowsStateM :=
  match sqlRowsNextModel rows with
  | (true, inner) =>
      match sqlRowsScanModel inner with
      | .err e => (.err e, inner)
      | .ok row => (.ok (some row), inner)
  | (false, inner) => (.ok none, inner)

/-- `sqldriver_rows_next_row` (`sqldriver.x:458`–`463`). -/
def sqldriverRowsNextRow (rows : SqlRowsStateM) :
    ResM Bool × SqlRowsStateM :=
  let step := sqlRowsNextModel rows
  (.ok step.1, step.2)

theorem sqldriver_rows_next_and_next_row_laws (rows : SqlRowsStateM) :
    (rows.closed = true ∨ rows.hasError = true ∨
        rows.data.length ≤ rows.cursor →
      sqldriverRowsNext rows = (.ok none, rows)) ∧
    (rows.closed = false → rows.hasError = false →
      rows.cursor < rows.data.length →
      sqldriverRowsNext rows =
        (.ok (some (rows.data.getD rows.cursor [])),
          { rows with cursor := rows.cursor + 1 })) ∧
    (sqldriverRowsNextRow rows) =
      (.ok (sqlRowsNextModel rows).1, (sqlRowsNextModel rows).2) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    have hnext : sqlRowsNextModel rows = (false, rows) := by
      unfold sqlRowsNextModel
      by_cases hce : rows.closed = true
      · simp [hce]
      · by_cases herr : rows.hasError = true
        · simp [herr]
        · have hcl : rows.closed = false := by
            cases hc : rows.closed with
            | false => rfl
            | true => exact absurd hc hce
          have her : rows.hasError = false := by
            cases he : rows.hasError with
            | false => rfl
            | true => exact absurd he herr
          have hle : rows.data.length ≤ rows.cursor := by
            rcases h with h1 | h2 | h3
            · exact absurd h1 hce
            · exact absurd h2 herr
            · exact h3
          have hnot : ¬ rows.cursor < rows.data.length := by omega
          simp [hcl, her, hnot]
    simp [sqldriverRowsNext, hnext]
  · intro hclosed herror hlt
    have hnext : sqlRowsNextModel rows =
        (true, { rows with cursor := rows.cursor + 1 }) := by
      unfold sqlRowsNextModel
      rw [ite_eq_right (by simp [hclosed, herror])]
      rw [ite_eq_left hlt]
    have hscan : sqlRowsScanModel { rows with cursor := rows.cursor + 1 } =
        .ok (rows.data.getD rows.cursor []) := by
      unfold sqlRowsScanModel
      rw [ite_eq_right (by simp [herror])]
      rw [ite_eq_right (by simp [hclosed])]
      have hbad : ¬ (rows.cursor + 1 = 0 ∨
          rows.data.length < rows.cursor + 1) := by omega
      rw [ite_eq_right hbad]
      have hidx : rows.cursor + 1 - 1 = rows.cursor := by omega
      rw [hidx]
    unfold sqldriverRowsNext
    rw [hnext]
    simp [hscan]
  · simp [sqldriverRowsNextRow]

/-- `sqldriver_rows_scan_column` (`sqldriver.x:465`–`478`). -/
def sqldriverRowsScanColumn (rows : SqlRowsStateM) (index : Int) :
    ResM SqlValM :=
  match sqlRowsScanModel rows with
  | .err e => .err e
  | .ok row =>
      if index < 0 then
        .err (sqldriverError (lit "driver: column index out of range"))
      else if (row.length : Int) ≤ index then
        .err (sqldriverError (lit "driver: column index out of range"))
      else
        match row[index.toNat]? with
        | some value => .ok value
        | none => .err (sqldriverError (lit "driver: scan column failed"))

theorem sqldriver_rows_scan_column_laws (rows : SqlRowsStateM) (index : Int) :
    (∀ e : ErrM, sqlRowsScanModel rows = .err e →
      sqldriverRowsScanColumn rows index = .err e) ∧
    (∀ row : List SqlValM, sqlRowsScanModel rows = .ok row →
      (index < 0 → sqldriverRowsScanColumn rows index =
        .err (sqldriverError (lit "driver: column index out of range"))) ∧
      ((row.length : Int) ≤ index → sqldriverRowsScanColumn rows index =
        .err (sqldriverError (lit "driver: column index out of range"))) ∧
      (∀ (i : Nat) (value : SqlValM), index = (i : Int) → i < row.length →
        row[i]? = some value →
        sqldriverRowsScanColumn rows index = .ok value)) := by
  refine ⟨?_, ?_⟩
  · intro e herr
    simp [sqldriverRowsScanColumn, herr]
  · intro row hrow
    refine ⟨?_, ?_, ?_⟩
    · intro hneg
      simp [sqldriverRowsScanColumn, hrow, hneg]
    · intro hlen
      have hnotneg : ¬ index < 0 := by omega
      simp [sqldriverRowsScanColumn, hrow, hnotneg, hlen]
    · intro i value hi hlt hget
      have hnotneg : ¬ index < 0 := by omega
      have hnotlen : ¬ (row.length : Int) ≤ index := by omega
      have ht : (index).toNat = i := by
        rw [hi]
        exact Int.toNat_natCast i
      simp [sqldriverRowsScanColumn, hrow, hnotneg, hnotlen, ht, hget]

/-! ==========================================================================
    4. `dwarf.x` — type accessors, wrapper fallback names and error helpers
    ========================================================================== -/

structure DwarfCommonM where
  byteSize : Int
  name : Str
  deriving DecidableEq, Repr

structure DwarfBasicM where
  common : DwarfCommonM
  bitOffset : Int
  bitSize : Int
  dataBitOffset : Int
  deriving DecidableEq, Repr

def dwarfCommonTypeCommon (value : DwarfCommonM) : DwarfCommonM := value
def dwarfCommonTypeSize (value : DwarfCommonM) : Int := value.byteSize

def dwarfBasicTypeBasic (value : DwarfBasicM) : DwarfBasicM := value
def dwarfBasicTypeCommon (value : DwarfBasicM) : DwarfCommonM := value.common
def dwarfBasicTypeSize (value : DwarfBasicM) : Int := value.common.byteSize
def dwarfBasicTypeString (value : DwarfBasicM) : Str :=
  if value.common.name ≠ [] then value.common.name else lit "basic"

inductive BasicWrapperKind where
  | addr | bool | char | complex | float | int | uchar | uint | unspecified
  deriving DecidableEq, Repr

def basicWrapperFallback : BasicWrapperKind → Str
  | .addr => lit "addr"
  | .bool => lit "bool"
  | .char => lit "char"
  | .complex => lit "complex"
  | .float => lit "float"
  | .int => lit "int"
  | .uchar => lit "uchar"
  | .uint => lit "uint"
  | .unspecified => lit "unspecified"

/-- The nine `Dwarf*Type` wrapper records all carry a `DwarfBasicType` field;
    the kind selects the concrete fallback string (`dwarf.x:727`–`883`). -/
structure BasicWrapperM where
  basic : DwarfBasicM
  deriving DecidableEq, Repr

def dwarfWrapperBasic (_kind : BasicWrapperKind) (value : BasicWrapperM) :
    DwarfBasicM := value.basic
def dwarfWrapperCommon (_kind : BasicWrapperKind) (value : BasicWrapperM) :
    DwarfCommonM := value.basic.common
def dwarfWrapperSize (_kind : BasicWrapperKind) (value : BasicWrapperM) : Int :=
  value.basic.common.byteSize
def dwarfWrapperString (kind : BasicWrapperKind) (value : BasicWrapperM) : Str :=
  if value.basic.common.name ≠ [] then value.basic.common.name
  else basicWrapperFallback kind

theorem dwarf_common_basic_and_wrapper_laws (c : DwarfCommonM) (b : DwarfBasicM)
    (kind : BasicWrapperKind) (w : BasicWrapperM) :
    dwarfCommonTypeCommon c = c ∧
    dwarfCommonTypeSize c = c.byteSize ∧
    dwarfBasicTypeBasic b = b ∧
    dwarfBasicTypeCommon b = b.common ∧
    dwarfBasicTypeSize b = b.common.byteSize ∧
    (b.common.name ≠ [] → dwarfBasicTypeString b = b.common.name) ∧
    (b.common.name = [] → dwarfBasicTypeString b = lit "basic") ∧
    dwarfWrapperBasic kind w = w.basic ∧
    dwarfWrapperCommon kind w = w.basic.common ∧
    dwarfWrapperSize kind w = w.basic.common.byteSize ∧
    (w.basic.common.name ≠ [] →
      dwarfWrapperString kind w = w.basic.common.name) ∧
    (w.basic.common.name = [] →
      dwarfWrapperString kind w = basicWrapperFallback kind) ∧
    basicWrapperFallback .addr = lit "addr" ∧
    basicWrapperFallback .bool = lit "bool" ∧
    basicWrapperFallback .char = lit "char" ∧
    basicWrapperFallback .complex = lit "complex" ∧
    basicWrapperFallback .float = lit "float" ∧
    basicWrapperFallback .int = lit "int" ∧
    basicWrapperFallback .uchar = lit "uchar" ∧
    basicWrapperFallback .uint = lit "uint" ∧
    basicWrapperFallback .unspecified = lit "unspecified" := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, ?_, rfl, rfl, rfl, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  · intro h; simp [dwarfBasicTypeString, h]
  · intro h; simp [dwarfBasicTypeString, h]
  · intro h; simp [dwarfWrapperString, h]
  · intro h; simp [dwarfWrapperString, h]

structure DwarfPtrM where
  common : DwarfCommonM
  typeRef : Int
  deriving DecidableEq, Repr

structure DwarfQualM where
  common : DwarfCommonM
  qual : Int
  typeRef : Int
  deriving DecidableEq, Repr

structure DwarfTypedefM where
  common : DwarfCommonM
  typeRef : Int
  deriving DecidableEq, Repr

def dwarfPtrCommon (p : DwarfPtrM) : DwarfCommonM := p.common
def dwarfPtrSize (p : DwarfPtrM) : Int := p.common.byteSize
def dwarfPtrString (p : DwarfPtrM) : Str :=
  if p.common.name ≠ [] then lit "*" ++ p.common.name else lit "*"

def dwarfQualCommon (q : DwarfQualM) : DwarfCommonM := q.common
def dwarfQualSize (q : DwarfQualM) : Int := q.common.byteSize
def dwarfQualString (q : DwarfQualM) : Str :=
  if q.common.name ≠ [] then q.common.name else lit "qual"

def dwarfTypedefCommon (t : DwarfTypedefM) : DwarfCommonM := t.common
def dwarfTypedefSize (t : DwarfTypedefM) : Int := t.common.byteSize
def dwarfTypedefString (t : DwarfTypedefM) : Str :=
  if t.common.name ≠ [] then t.common.name else lit "typedef"

theorem dwarf_pointer_qual_typedef_strings (p : DwarfPtrM) (q : DwarfQualM)
    (t : DwarfTypedefM) :
    dwarfPtrCommon p = p.common ∧
    dwarfPtrSize p = p.common.byteSize ∧
    (p.common.name ≠ [] → dwarfPtrString p = lit "*" ++ p.common.name) ∧
    (p.common.name = [] → dwarfPtrString p = lit "*") ∧
    dwarfQualCommon q = q.common ∧
    dwarfQualSize q = q.common.byteSize ∧
    (q.common.name ≠ [] → dwarfQualString q = q.common.name) ∧
    (q.common.name = [] → dwarfQualString q = lit "qual") ∧
    dwarfTypedefCommon t = t.common ∧
    dwarfTypedefSize t = t.common.byteSize ∧
    (t.common.name ≠ [] → dwarfTypedefString t = t.common.name) ∧
    (t.common.name = [] → dwarfTypedefString t = lit "typedef") := by
  refine ⟨rfl, rfl, ?_, ?_, rfl, rfl, ?_, ?_, rfl, rfl, ?_, ?_⟩
  · intro h; simp [dwarfPtrString, h]
  · intro h; simp [dwarfPtrString, h]
  · intro h; simp [dwarfQualString, h]
  · intro h; simp [dwarfQualString, h]
  · intro h; simp [dwarfTypedefString, h]
  · intro h; simp [dwarfTypedefString, h]

structure DwarfArrayM where
  common : DwarfCommonM
  typeRef : Int
  count : Int
  deriving DecidableEq, Repr

structure DwarfEnumM where
  common : DwarfCommonM
  enumName : Str
  deriving DecidableEq, Repr

structure DwarfStructM where
  common : DwarfCommonM
  structName : Str
  fields : List Int
  deriving DecidableEq, Repr

structure DwarfFuncM where
  common : DwarfCommonM
  returnType : Int
  paramTypes : List Int
  deriving DecidableEq, Repr

structure DwarfNamedOnlyM where
  common : DwarfCommonM
  deriving DecidableEq, Repr

def dwarfArrayCommon (a : DwarfArrayM) : DwarfCommonM := a.common
def dwarfArraySize (a : DwarfArrayM) : Int := a.common.byteSize
def dwarfArrayString (a : DwarfArrayM) : Str :=
  if a.common.name ≠ [] then a.common.name
  else lit "[" ++ intStr a.count ++ lit "]" ++ intStr a.typeRef

def dwarfEnumCommon (e : DwarfEnumM) : DwarfCommonM := e.common
def dwarfEnumSize (e : DwarfEnumM) : Int := e.common.byteSize
def dwarfEnumString (e : DwarfEnumM) : Str :=
  if e.common.name ≠ [] then e.common.name
  else if e.enumName ≠ [] then e.enumName
  else lit "enum"

def dwarfStructCommon (s : DwarfStructM) : DwarfCommonM := s.common
def dwarfStructSize (s : DwarfStructM) : Int := s.common.byteSize
def dwarfStructTypeDefn (s : DwarfStructM) : List Int := s.fields
def dwarfStructString (s : DwarfStructM) : Str :=
  if s.common.name ≠ [] then s.common.name
  else if s.structName ≠ [] then s.structName
  else lit "struct"

def dwarfFuncCommon (f : DwarfFuncM) : DwarfCommonM := f.common
def dwarfFuncSize (f : DwarfFuncM) : Int := f.common.byteSize
def dwarfFuncString (f : DwarfFuncM) : Str :=
  if f.common.name ≠ [] then f.common.name else lit "func"

def dwarfNamedOnlyCommon (v : DwarfNamedOnlyM) : DwarfCommonM := v.common
def dwarfNamedOnlySize (v : DwarfNamedOnlyM) : Int := v.common.byteSize

def dwarfDotDotDotString (v : DwarfNamedOnlyM) : Str :=
  if v.common.name ≠ [] then v.common.name else lit "dot_dot_dot"
def dwarfVoidString (v : DwarfNamedOnlyM) : Str :=
  if v.common.name ≠ [] then v.common.name else lit "void"
def dwarfUnsupportedString (v : DwarfNamedOnlyM) : Str :=
  if v.common.name ≠ [] then v.common.name else lit "unsupported"

theorem dwarf_array_enum_struct_func_strings (a : DwarfArrayM)
    (e : DwarfEnumM) (s : DwarfStructM) (f : DwarfFuncM)
    (v : DwarfNamedOnlyM) :
    (a.common.name ≠ [] → dwarfArrayString a = a.common.name) ∧
    (a.common.name = [] → dwarfArrayString a =
      lit "[" ++ intStr a.count ++ lit "]" ++ intStr a.typeRef) ∧
    dwarfArraySize a = a.common.byteSize ∧
    (e.common.name ≠ [] → dwarfEnumString e = e.common.name) ∧
    (e.common.name = [] → e.enumName ≠ [] → dwarfEnumString e = e.enumName) ∧
    (e.common.name = [] → e.enumName = [] → dwarfEnumString e = lit "enum") ∧
    dwarfEnumSize e = e.common.byteSize ∧
    (s.common.name ≠ [] → dwarfStructString s = s.common.name) ∧
    (s.common.name = [] → s.structName ≠ [] → dwarfStructString s = s.structName) ∧
    (s.common.name = [] → s.structName = [] → dwarfStructString s = lit "struct") ∧
    dwarfStructTypeDefn s = s.fields ∧
    (f.common.name ≠ [] → dwarfFuncString f = f.common.name) ∧
    (f.common.name = [] → dwarfFuncString f = lit "func") ∧
    (v.common.name ≠ [] → dwarfDotDotDotString v = v.common.name) ∧
    (v.common.name = [] → dwarfDotDotDotString v = lit "dot_dot_dot") ∧
    (v.common.name ≠ [] → dwarfVoidString v = v.common.name) ∧
    (v.common.name = [] → dwarfVoidString v = lit "void") ∧
    (v.common.name ≠ [] → dwarfUnsupportedString v = v.common.name) ∧
    (v.common.name = [] → dwarfUnsupportedString v = lit "unsupported") := by
  refine ⟨?_, ?_, rfl, ?_, ?_, ?_, rfl, ?_, ?_, ?_, rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h; simp [dwarfArrayString, h]
  · intro h; simp [dwarfArrayString, h]
  · intro h; simp [dwarfEnumString, h]
  · intro h1 h2; simp [dwarfEnumString, h1, h2]
  · intro h1 h2; simp [dwarfEnumString, h1, h2]
  · intro h; simp [dwarfStructString, h]
  · intro h1 h2; simp [dwarfStructString, h1, h2]
  · intro h1 h2; simp [dwarfStructString, h1, h2]
  · intro h; simp [dwarfFuncString, h]
  · intro h; simp [dwarfFuncString, h]
  · intro h; simp [dwarfDotDotDotString, h]
  · intro h; simp [dwarfDotDotDotString, h]
  · intro h; simp [dwarfVoidString, h]
  · intro h; simp [dwarfVoidString, h]
  · intro h; simp [dwarfUnsupportedString, h]
  · intro h; simp [dwarfUnsupportedString, h]

structure DwarfTypeM where
  offset : Int
  tag : Int
  name : Str
  byteSize : Int
  text : Str
  typeOffset : Int
  deriving DecidableEq, Repr

def dwarfTypeCommon (value : DwarfTypeM) : DwarfCommonM :=
  { byteSize := value.byteSize, name := value.name }

def dwarfTypeSize (value : DwarfTypeM) : Int := value.byteSize

def dwarfTypeString (value : DwarfTypeM) : Str :=
  if value.name ≠ [] then value.name else value.text

def dwarfDataError (message : Str) : ErrM :=
  { kind := .invalidData, message := message }

def dwarfErrUnknownPc : ErrM :=
  { kind := .invalidInput, message := lit "unknown PC" }

theorem dwarf_type_accessors_and_error_constants (value : DwarfTypeM)
    (message : Str) :
    (dwarfTypeCommon value).byteSize = value.byteSize ∧
    (dwarfTypeCommon value).name = value.name ∧
    dwarfTypeSize value = value.byteSize ∧
    (value.name ≠ [] → dwarfTypeString value = value.name) ∧
    (value.name = [] → dwarfTypeString value = value.text) ∧
    (dwarfDataError message).kind = .invalidData ∧
    (dwarfDataError message).message = message ∧
    dwarfErrUnknownPc.kind = .invalidInput ∧
    dwarfErrUnknownPc.message = lit "unknown PC" := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, rfl, rfl, rfl, rfl⟩
  · intro h; simp [dwarfTypeString, h]
  · intro h; simp [dwarfTypeString, h]


/-! ==========================================================================
    5. `rpprof.x` — registry put/lookup, new-profile validation, add/remove
        entries and CPU profile state
    ========================================================================== -/

structure PprofEntryM where
  key : Str
  valueTag : Int
  stack : List Int
  deriving DecidableEq, Repr

structure PprofProfileM where
  name : Str
  builtin : Str
  entries : List PprofEntryM
  deriving DecidableEq, Repr

structure PprofStateM where
  profiles : List (Str × PprofProfileM)
  cpuActive : Bool
  cpuHandle : Int
  cpuStartNs : Int
  cpuStartWallNs : Int
  goroutineLabels : List (Int × Str)
  deriving DecidableEq, Repr

def strMapGet {α : Type} (key : Str) : List (Str × α) → Option α
  | [] => none
  | (k, v) :: rest => if k = key then some v else strMapGet key rest

def strMapPut {α : Type} (key : Str) (value : α) : List (Str × α) → List (Str × α)
  | [] => [(key, value)]
  | (k, v) :: rest =>
      if k = key then (key, value) :: rest
      else (k, v) :: strMapPut key value rest

theorem strMap_put_lookup_laws {α : Type} (m : List (Str × α)) (key other : Str)
    (value : α) :
    strMapGet key (strMapPut key value m) = some value ∧
    (other ≠ key →
      strMapGet other (strMapPut key value m) = strMapGet other m) := by
  induction m with
  | nil =>
      refine ⟨?_, ?_⟩
      · simp [strMapPut, strMapGet]
      · intro hother
        have hok : key ≠ other := fun h => hother h.symm
        simp [strMapPut, strMapGet, hok]
  | cons kv rest ih =>
      rcases kv with ⟨k, v⟩
      by_cases hk : k = key
      · subst hk
        refine ⟨?_, ?_⟩
        · simp [strMapPut, strMapGet]
        · intro hother
          have hok : k ≠ other := fun h => hother h.symm
          simp [strMapPut, strMapGet, hok]
      · refine ⟨?_, ?_⟩
        · simp [strMapPut, strMapGet, hk, ih.1]
        · intro hother
          by_cases hok : k = other
          · subst hok
            simp [strMapPut, strMapGet, hk]
          · simp [strMapPut, strMapGet, hk, hok, ih.2 hother]

def pprofStatePut (state : PprofStateM) (profile : PprofProfileM) :
    PprofStateM :=
  { state with profiles := strMapPut profile.name profile state.profiles }

def pprofLookup (state : PprofStateM) (name : Str) : Option PprofProfileM :=
  strMapGet name state.profiles

theorem rpprof_state_put_lookup_laws (state : PprofStateM)
    (profile : PprofProfileM) (otherName : Str) :
    pprofLookup (pprofStatePut state profile) profile.name = some profile ∧
    (otherName ≠ profile.name →
      pprofLookup (pprofStatePut state profile) otherName =
        pprofLookup state otherName) ∧
    (pprofStatePut state profile).cpuActive = state.cpuActive ∧
    (pprofStatePut state profile).cpuHandle = state.cpuHandle ∧
    (pprofStatePut state profile).cpuStartNs = state.cpuStartNs ∧
    (pprofStatePut state profile).cpuStartWallNs = state.cpuStartWallNs ∧
    (pprofStatePut state profile).goroutineLabels = state.goroutineLabels := by
  have h := strMap_put_lookup_laws state.profiles profile.name otherName profile
  refine ⟨?_, ?_, rfl, rfl, rfl, rfl, rfl⟩
  · simpa [pprofLookup, pprofStatePut] using h.1
  · intro hother
    simpa [pprofLookup, pprofStatePut] using h.2 hother

def pprofStateSetCpu (state : PprofStateM) (active : Bool) (handle startNs
    wallNs : Int) : PprofStateM :=
  { state with
      cpuActive := active
      cpuHandle := handle
      cpuStartNs := startNs
      cpuStartWallNs := wallNs }

theorem rpprof_state_set_cpu_laws (state : PprofStateM) (active : Bool)
    (handle startNs wallNs : Int) :
    (pprofStateSetCpu state active handle startNs wallNs).cpuActive = active ∧
    (pprofStateSetCpu state active handle startNs wallNs).cpuHandle = handle ∧
    (pprofStateSetCpu state active handle startNs wallNs).cpuStartNs = startNs ∧
    (pprofStateSetCpu state active handle startNs wallNs).cpuStartWallNs = wallNs ∧
    (pprofStateSetCpu state active handle startNs wallNs).profiles = state.profiles ∧
    (pprofStateSetCpu state active handle startNs wallNs).goroutineLabels =
      state.goroutineLabels := by
  simp [pprofStateSetCpu]

def pprofNewProfileStep (state : PprofStateM) (name : Str) :
    Option (PprofProfileM × PprofStateM) :=
  if name = [] then none
  else if (pprofLookup state name).isSome then none
  else
    let profile : PprofProfileM := { name := name, builtin := [], entries := [] }
    some (profile, pprofStatePut state profile)

theorem rpprof_new_profile_laws (state : PprofStateM) (name : Str) :
    (name = [] → pprofNewProfileStep state name = none) ∧
    ((pprofLookup state name).isSome = true →
      pprofNewProfileStep state name = none) ∧
    (pprofLookup state name = none → name ≠ [] →
      ∃ profile s, pprofNewProfileStep state name = some (profile, s) ∧
        profile.name = name ∧ profile.builtin = [] ∧ profile.entries = [] ∧
        pprofLookup s name = some profile) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [pprofNewProfileStep, h]
  · intro h
    by_cases hname : name = []
    · simp [pprofNewProfileStep, hname]
    · simp [pprofNewProfileStep, hname, h]
  · intro hnone hname
    have hisnone : (pprofLookup state name).isSome = false := by
      cases h : (pprofLookup state name).isSome <;> simp_all
    refine ⟨{ name := name, builtin := [], entries := [] },
      pprofStatePut state { name := name, builtin := [], entries := [] },
      ?_, rfl, rfl, rfl, ?_⟩
    · simp [pprofNewProfileStep, hname, hisnone]
    · simpa [pprofLookup, pprofStatePut] using
        (strMap_put_lookup_laws state.profiles name name
          { name := name, builtin := [], entries := [] }).1

def pprofProfileAddWithKey? (profile : PprofProfileM) (key : Str)
    (valueTag skip threadId : Int) : Option PprofProfileM :=
  if profile.builtin ≠ [] then none
  else if profile.entries.any (fun e => e.key == key) then none
  else
    some { profile with
      entries := profile.entries ++
        [{ key := key, valueTag := valueTag, stack := [threadId, skip] }] }

def pprofRemoveKey (entries : List PprofEntryM) (key : Str) :
    List PprofEntryM :=
  match entries with
  | [] => []
  | e :: rest =>
      if e.key = key then rest else e :: pprofRemoveKey rest key

theorem rpprof_profile_add_remove_laws (profile : PprofProfileM) (key : Str)
    (valueTag skip threadId : Int) :
    (profile.builtin ≠ [] →
      pprofProfileAddWithKey? profile key valueTag skip threadId = none) ∧
    (profile.entries.any (fun e => e.key == key) = true →
      pprofProfileAddWithKey? profile key valueTag skip threadId = none) ∧
    (profile.builtin = [] →
      profile.entries.any (fun e => e.key == key) = false →
      ∃ added, pprofProfileAddWithKey? profile key valueTag skip threadId =
          some added ∧
        added.name = profile.name ∧ added.builtin = profile.builtin ∧
        added.entries = profile.entries ++
          [{ key := key, valueTag := valueTag, stack := [threadId, skip] }] ∧
        added.entries.length = profile.entries.length + 1) ∧
    (∀ entries : List PprofEntryM,
      (∀ e ∈ entries, e.key ≠ key) → pprofRemoveKey entries key = entries) ∧
    (∀ (e : PprofEntryM) (rest : List PprofEntryM), e.key = key →
      pprofRemoveKey (e :: rest) key = rest) ∧
    (∀ entries : List PprofEntryM, (∃ e ∈ entries, e.key = key) →
      (pprofRemoveKey entries key).length + 1 = entries.length) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    simp [pprofProfileAddWithKey?, h]
  · intro h
    by_cases hbuiltin : profile.builtin ≠ []
    · simp [pprofProfileAddWithKey?, hbuiltin]
    · simp [pprofProfileAddWithKey?, hbuiltin, h]
  · intro hbuiltin hany
    refine ⟨{ profile with
        entries := profile.entries ++
          [{ key := key, valueTag := valueTag, stack := [threadId, skip] }] },
      ?_, rfl, rfl, rfl, ?_⟩
    · simp [pprofProfileAddWithKey?, hbuiltin, hany]
    · simp
  · intro entries
    induction entries with
    | nil => intro _; rfl
    | cons e rest ih =>
        intro hnone
        have hne : e.key ≠ key := hnone e (by simp)
        have hrest : ∀ x ∈ rest, x.key ≠ key := by
          intro x hx; exact hnone x (by simp [hx])
        simp [pprofRemoveKey, hne, ih hrest]
  · intro e rest hkey
    simp [pprofRemoveKey, hkey]
  · intro entries
    induction entries with
    | nil =>
        intro h; rcases h with ⟨e, hmem, _⟩; simp at hmem
    | cons e rest ih =>
        intro h
        rcases h with ⟨x, hxmem, hxkey⟩
        by_cases he : e.key = key
        · simp [pprofRemoveKey, he]
        · have hrest : ∃ y ∈ rest, y.key = key := by
            simp only [List.mem_cons] at hxmem
            rcases hxmem with hxhead | hxtail
            · rw [hxhead] at hxkey; exact absurd hxkey he
            · exact ⟨x, hxtail, hxkey⟩
          have ih' := ih hrest
          simp [pprofRemoveKey, he]
          omega

def pprofStartCpu (state : PprofStateM) (handle startNs wallNs : Int) :
    ResM Unit × PprofStateM :=
  if state.cpuActive then
    (.err { kind := .alreadyExists,
            message := lit "cpu profiling already in use" }, state)
  else
    (.ok (), { state with
      cpuActive := true
      cpuHandle := handle
      cpuStartNs := startNs
      cpuStartWallNs := wallNs })

def pprofStopCpu (state : PprofStateM) (nowNs : Int) :
    Option (Int × PprofStateM) :=
  if state.cpuActive = false then none
  else
    let duration := if nowNs - state.cpuStartNs < 0 then 0 else nowNs - state.cpuStartNs
    some (duration, { state with
      cpuActive := false
      cpuHandle := 0
      cpuStartNs := 0
      cpuStartWallNs := 0 })

theorem rpprof_cpu_profile_state_laws (state : PprofStateM) (handle startNs
    wallNs nowNs : Int) :
    (state.cpuActive = true →
      pprofStartCpu state handle startNs wallNs =
        (.err { kind := .alreadyExists,
                message := lit "cpu profiling already in use" }, state)) ∧
    (state.cpuActive = false →
      pprofStartCpu state handle startNs wallNs =
        (.ok (), { state with
          cpuActive := true
          cpuHandle := handle
          cpuStartNs := startNs
          cpuStartWallNs := wallNs })) ∧
    (state.cpuActive = false → pprofStopCpu state nowNs = none) ∧
    (state.cpuActive = true →
      ∃ result, pprofStopCpu state nowNs = some result ∧
        result.1 = (if nowNs - state.cpuStartNs < 0 then 0
                    else nowNs - state.cpuStartNs) ∧
        0 ≤ result.1 ∧
        result.2.cpuActive = false ∧
        result.2.cpuHandle = 0 ∧
        result.2.cpuStartNs = 0 ∧
        result.2.cpuStartWallNs = 0 ∧
        result.2.profiles = state.profiles ∧
        result.2.goroutineLabels = state.goroutineLabels) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    simp [pprofStartCpu, h]
  · intro h
    simp [pprofStartCpu, h]
  · intro h
    simp [pprofStopCpu, h]
  · intro h
    have hdur : 0 ≤ (if nowNs - state.cpuStartNs < 0 then (0 : Int)
                     else nowNs - state.cpuStartNs) := by
      by_cases hd : nowNs - state.cpuStartNs < 0
      · rw [ite_eq_left hd]; omega
      · rw [ite_eq_right hd]; omega
    refine ⟨((if nowNs - state.cpuStartNs < 0 then (0 : Int)
              else nowNs - state.cpuStartNs),
      { state with
        cpuActive := false
        cpuHandle := 0
        cpuStartNs := 0
        cpuStartWallNs := 0 }), ?_, rfl, hdur, rfl, rfl, rfl, rfl, rfl, rfl⟩
    simp [pprofStopCpu, h]

/-! ==========================================================================
    6. `rtrace.x` — next-id allocation, recorder accessors and format model
    ========================================================================== -/

def rtraceNextId (nextId : Int) : Int × Int := (nextId, nextId + 1)

def rtraceFlightRecorderEnabledM (enabled : Bool) : Bool := enabled

def rtraceFlightRecorderCountM (events : List Nat) : Nat := events.length

theorem rtrace_next_id_and_accessor_laws (nextId : Int) (enabled : Bool)
    (events : List Nat) :
    (rtraceNextId nextId).1 = nextId ∧
    (rtraceNextId nextId).2 = nextId + 1 ∧
    (rtraceNextId (rtraceNextId nextId).2).1 = nextId + 1 ∧
    nextId ≤ (rtraceNextId nextId).2 ∧
    rtraceFlightRecorderEnabledM enabled = enabled ∧
    rtraceFlightRecorderCountM events = events.length := by
  refine ⟨rfl, rfl, rfl, ?_, rfl, rfl⟩
  show nextId ≤ nextId + 1
  omega

def isFormatSpec (c : Nat) : Bool :=
  c = 118 ∨ c = 115 ∨ c = 100 ∨ c = 102

/-- `rtrace_format` (`rtrace.x:240`–`273`) over already-rendered argument
    strings; `rtrace_any_string` is abstracted to the argument string. -/
def rtraceFormat : Str → List Str → Str
  | [], _ => []
  | 37 :: [], _ => [37]
  | 37 :: 37 :: rest, args => 37 :: rtraceFormat rest args
  | 37 :: spec :: rest, args =>
      if isFormatSpec spec then
        match args with
        | [] => [37, 33, spec] ++ rtraceFormat rest []
        | arg :: args' => arg ++ rtraceFormat rest args'
      else 37 :: rtraceFormat (spec :: rest) args
  | c :: rest, args => c :: rtraceFormat rest args

theorem rtrace_format_literal_and_single_spec (fmt rest arg : Str)
    (spec : Nat)
    (hlit : ∀ c ∈ fmt, c ≠ 37)
    (hspec : isFormatSpec spec = true) :
    rtraceFormat fmt [] = fmt ∧
    rtraceFormat (37 :: spec :: rest) [arg] =
      arg ++ rtraceFormat rest [] ∧
    rtraceFormat (37 :: spec :: rest) [] =
      [37, 33, spec] ++ rtraceFormat rest [] := by
  have hliteral : ∀ (f : Str), (∀ c ∈ f, c ≠ 37) →
      rtraceFormat f [] = f := by
    intro f hf
    induction f with
    | nil => rfl
    | cons c tail ih =>
        have hc : c ≠ 37 := hf c (by simp)
        have htail : ∀ x ∈ tail, x ≠ 37 := by
          intro x hx; exact hf x (by simp [hx])
        simp [rtraceFormat, hc, ih htail]
  have hne : spec ≠ 37 := by
    intro hs
    subst hs
    simp [isFormatSpec] at hspec
  refine ⟨hliteral fmt hlit, ?_, ?_⟩
  · simp [rtraceFormat, hspec]
  · simp [rtraceFormat, hspec]

theorem rtrace_format_examples :
    rtraceFormat (lit "%s") [lit "x"] = lit "x" ∧
    rtraceFormat (lit "a%%b") [] = lit "a%b" ∧
    rtraceFormat (lit "%v|%s|%d|%f")
      [lit "a", lit "b", lit "c", lit "d"] = lit "a|b|c|d" ∧
    rtraceFormat (lit "%v %d") [lit "x"] = lit "x %!d" ∧
    rtraceFormat (lit "%q") [] = lit "%q" ∧
    rtraceFormat (lit "%s") [] = lit "%!s" ∧
    rtraceFormat (lit "a%sb") [lit "X"] = lit "aXb" ∧
    rtraceFormat (lit "plain") [] = lit "plain" := by
  decide

/-! ==========================================================================
    7. `slog.x` — prefixed attrs, discard/multi handlers, level updates and
        logger/handler projections
    ========================================================================== -/

structure SlogValueM where
  kind : Str
  text : Str
  ival : Int
  bval : Bool
  deriving DecidableEq, Repr

structure SlogAttrM where
  key : Str
  value : SlogValueM
  deriving DecidableEq, Repr

structure SlogSourceM where
  file : Str
  functionName : Str
  line : Int
  deriving DecidableEq, Repr

structure SlogRecordM where
  level : Nat
  message : Str
  attrs : List SlogAttrM
  pc : Int
  source : Option SlogSourceM
  deriving DecidableEq, Repr

structure SlogTextHandlerM where
  writer : Int
  level : Nat
  attrs : List SlogAttrM
  groupPrefix : Str
  deriving DecidableEq, Repr

abbrev SlogJSONHandlerM := SlogTextHandlerM

structure SlogMultiHandlerM where
  textHandlers : List SlogTextHandlerM
  jsonHandlers : List SlogJSONHandlerM
  deriving DecidableEq, Repr

structure SlogLoggerM where
  writer : Int
  minLevel : Nat
  attrs : List SlogAttrM
  groupPrefix : Str
  deriving DecidableEq, Repr

structure SlogDiscardHandlerM where
  discarded : Int
  deriving DecidableEq, Repr

/-- `slog_prefixed_attr` (`slog.x:405`–`410`). -/
def slogPrefixedAttr (attr : SlogAttrM) (pfx : Str) : SlogAttrM :=
  if pfx = [] then attr
  else { key := pfx ++ [46] ++ attr.key, value := attr.value }

theorem slog_prefixed_attr_laws (attr : SlogAttrM) (pfx : Str) :
    (pfx = [] → slogPrefixedAttr attr pfx = attr) ∧
    (pfx ≠ [] →
      (slogPrefixedAttr attr pfx).key = pfx ++ [46] ++ attr.key ∧
      (slogPrefixedAttr attr pfx).value = attr.value) := by
  constructor
  · intro h
    simp [slogPrefixedAttr, h]
  · intro h
    simp [slogPrefixedAttr, h]

def slogDiscardHandler : SlogDiscardHandlerM := { discarded := 0 }

def slogDiscardHandle (_rec : SlogRecordM) : ResM Unit := .ok ()

/-- `slog_new_multi_handler` (`slog.x:619`–`633`). -/
def slogNewMultiHandler (texts : List SlogTextHandlerM)
    (jsons : List SlogJSONHandlerM) : SlogMultiHandlerM :=
  { textHandlers := listCopy texts, jsonHandlers := listCopy jsons }

def slogTextHandlerWithLevel (handler : SlogTextHandlerM) (level : Nat) :
    SlogTextHandlerM :=
  { writer := handler.writer, level := level, attrs := handler.attrs,
    groupPrefix := handler.groupPrefix }

def slogJSONHandlerWithLevel (handler : SlogJSONHandlerM) (level : Nat) :
    SlogJSONHandlerM :=
  { writer := handler.writer, level := level, attrs := handler.attrs,
    groupPrefix := handler.groupPrefix }

theorem slog_discard_multi_and_level_laws (rec : SlogRecordM)
    (texts : List SlogTextHandlerM) (jsons : List SlogJSONHandlerM)
    (th jh : SlogTextHandlerM) (level : Nat) :
    slogDiscardHandler.discarded = 0 ∧
    slogDiscardHandle rec = .ok () ∧
    (slogNewMultiHandler texts jsons).textHandlers = texts ∧
    (slogNewMultiHandler texts jsons).jsonHandlers = jsons ∧
    (slogTextHandlerWithLevel th level).writer = th.writer ∧
    (slogTextHandlerWithLevel th level).level = level ∧
    (slogTextHandlerWithLevel th level).attrs = th.attrs ∧
    (slogTextHandlerWithLevel th level).groupPrefix = th.groupPrefix ∧
    (slogJSONHandlerWithLevel jh level).writer = jh.writer ∧
    (slogJSONHandlerWithLevel jh level).level = level ∧
    (slogJSONHandlerWithLevel jh level).attrs = jh.attrs ∧
    (slogJSONHandlerWithLevel jh level).groupPrefix = jh.groupPrefix := by
  simp [slogDiscardHandler, slogDiscardHandle, slogNewMultiHandler,
    listCopy_eq_self, slogTextHandlerWithLevel, slogJSONHandlerWithLevel]

def slogLoggerHandler (logger : SlogLoggerM) : SlogTextHandlerM :=
  { writer := logger.writer, level := logger.minLevel,
    attrs := logger.attrs, groupPrefix := logger.groupPrefix }

def slogNewLogLogger (handler : SlogTextHandlerM) (level : Nat) :
    SlogLoggerM :=
  { writer := handler.writer, minLevel := level,
    attrs := handler.attrs, groupPrefix := handler.groupPrefix }

def slogRecordSource (rec : SlogRecordM) : Option SlogSourceM := rec.source

def slogLevelIdentity (level : Nat) : Nat := level

theorem slog_logger_and_record_accessor_laws (logger : SlogLoggerM)
    (handler : SlogTextHandlerM) (level : Nat) (rec : SlogRecordM) :
    (slogLoggerHandler logger).writer = logger.writer ∧
    (slogLoggerHandler logger).level = logger.minLevel ∧
    (slogLoggerHandler logger).attrs = logger.attrs ∧
    (slogLoggerHandler logger).groupPrefix = logger.groupPrefix ∧
    (slogNewLogLogger handler level).writer = handler.writer ∧
    (slogNewLogLogger handler level).minLevel = level ∧
    (slogNewLogLogger handler level).attrs = handler.attrs ∧
    (slogNewLogLogger handler level).groupPrefix = handler.groupPrefix ∧
    slogRecordSource rec = rec.source ∧
    slogLevelIdentity level = level := by
  simp [slogLoggerHandler, slogNewLogLogger, slogRecordSource,
    slogLevelIdentity]

/-! ==========================================================================
    8. `osx.x` — root/file guards, process-time stubs and signal state
    ========================================================================== -/

structure RootM where
  name : Str
  closed : Bool
  deriving DecidableEq, Repr

def osxRootName (root : RootM) : Str := root.name

def osxRootIsClosed (root : RootM) : Bool := root.closed

/-- `osx_root_ensure_open` (`osx.x:410`–`417`). -/
def osxRootEnsureOpen (root : RootM) (op : Str) : ResM Unit :=
  if root.closed then
    .err { kind := .invalidState,
           message := lit "osx." ++ op ++ lit ": root is closed" }
  else .ok ()

def osxFileName (_handle : Int) : Str := []

def osxFileStatError : ErrM :=
  { kind := .unsupported,
    message := lit "os: File.Stat on open handle requires a runtime fstat primitive" }

def osxFileChmodError : ErrM :=
  { kind := .unsupported,
    message := lit "os: File.Chmod on open handle requires a runtime fchmod primitive" }

theorem osx_root_and_file_laws (root : RootM) (op : Str) (handle : Int) :
    osxRootName root = root.name ∧
    osxRootIsClosed root = root.closed ∧
    (root.closed = true →
      osxRootEnsureOpen root op =
        .err { kind := .invalidState,
               message := lit "osx." ++ op ++ lit ": root is closed" }) ∧
    (root.closed = false → osxRootEnsureOpen root op = .ok ()) ∧
    osxFileName handle = [] ∧
    osxFileStatError.kind = .unsupported ∧
    osxFileStatError.message =
      lit "os: File.Stat on open handle requires a runtime fstat primitive" ∧
    osxFileChmodError.kind = .unsupported ∧
    osxFileChmodError.message =
      lit "os: File.Chmod on open handle requires a runtime fchmod primitive" := by
  refine ⟨rfl, rfl, ?_, ?_, rfl, rfl, rfl, rfl, rfl⟩
  · intro h; simp [osxRootEnsureOpen, h]
  · intro h; simp [osxRootEnsureOpen, h]

def osxProcessStateSystemTime (_status : Int) : Int := 0

def osxProcessStateUserTime (_status : Int) : Int := 0

def osxProcessStateSysUsage (status : Int) : Int := status

structure SignalStateM where
  enabled : Bool
  watched : List Int
  deriving DecidableEq, Repr

def osxSignalStateStore (enabled : Bool) (watched : List Int)
    (_state : SignalStateM) : SignalStateM :=
  { enabled := enabled, watched := watched }

def osxSignalStop (_state : SignalStateM) : SignalStateM :=
  { enabled := false, watched := [] }

def osxNotifyContext (toCode : Nat → Int) (signals : List Nat) (ctx : Nat) :
    Nat × SignalStateM :=
  (ctx, { enabled := true, watched := signals.map toCode })

theorem osx_process_and_signal_state_laws (status : Int) (enabled : Bool)
    (watched : List Int) (state : SignalStateM) (toCode : Nat → Int)
    (signals : List Nat) (ctx : Nat) :
    osxProcessStateSystemTime status = 0 ∧
    osxProcessStateUserTime status = 0 ∧
    osxProcessStateSysUsage status = status ∧
    (osxSignalStateStore enabled watched state).enabled = enabled ∧
    (osxSignalStateStore enabled watched state).watched = watched ∧
    (osxSignalStop state).enabled = false ∧
    (osxSignalStop state).watched = [] ∧
    (osxNotifyContext toCode signals ctx).1 = ctx ∧
    (osxNotifyContext toCode signals ctx).2.enabled = true ∧
    (osxNotifyContext toCode signals ctx).2.watched = signals.map toCode := by
  simp [osxProcessStateSystemTime, osxProcessStateUserTime,
    osxProcessStateSysUsage, osxSignalStateStore, osxSignalStop,
    osxNotifyContext]

/-! ==========================================================================
    9. `net.x` — error predicate stubs/constructors, IP constants, address
        wrappers, text helpers and digit char
    ========================================================================== -/

def netAddrErrorTemporaryM (_addr _err : Str) : Bool := false
def netAddrErrorTimeoutM (_addr _err : Str) : Bool := false

def netDnsErrorTemporaryM (isTemporary : Bool) : Bool := isTemporary
def netDnsErrorTimeoutM (isTimeout : Bool) : Bool := isTimeout

def netDnsConfigErrorTemporaryM (_err : Str) : Bool := false
def netDnsConfigErrorTimeoutM (_err : Str) : Bool := false
def netDnsConfigErrorUnwrapM (err : Str) : Str := err

def netOpErrorTemporaryM (_op _netName _source _addr _err : Str) : Bool := false
def netOpErrorTimeoutM (_op _netName _source _addr _err : Str) : Bool := false
def netOpErrorUnwrapM (_op _netName _source _addr err : Str) : Str := err

def netParseErrorTemporaryM (_text _typeName : Str) : Bool := false
def netParseErrorTimeoutM (_text _typeName : Str) : Bool := false

def netInvalidAddrErrorTemporaryM (_addr : Str) : Bool := false
def netInvalidAddrErrorTimeoutM (_addr : Str) : Bool := false

def netUnknownNetworkErrorTemporaryM (_network : Str) : Bool := false
def netUnknownNetworkErrorTimeoutM (_network : Str) : Bool := false

structure NetAddrM where
  text : Str
  is6 : Bool
  deriving DecidableEq, Repr

def netErrClosedM : ErrM :=
  { kind := .invalidState,
    message := lit "use of closed network connection" }

def netErrWriteToConnectedM : ErrM :=
  { kind := .invalidInput,
    message := lit "write to a connected socket" }

structure NetDialerM where
  timeoutMs : Int
  localIp : Str
  localPort : Int
  deriving DecidableEq, Repr

def netDialerNewM : NetDialerM :=
  { timeoutMs := 0, localIp := [], localPort := 0 }

theorem net_error_predicate_and_constructor_laws (a b c d e : Str)
    (isTemporary isTimeout : Bool) :
    netAddrErrorTemporaryM a b = false ∧
    netAddrErrorTimeoutM a b = false ∧
    netDnsErrorTemporaryM isTemporary = isTemporary ∧
    netDnsErrorTimeoutM isTimeout = isTimeout ∧
    netDnsConfigErrorTemporaryM c = false ∧
    netDnsConfigErrorTimeoutM c = false ∧
    netDnsConfigErrorUnwrapM c = c ∧
    netOpErrorTemporaryM a b c d e = false ∧
    netOpErrorTimeoutM a b c d e = false ∧
    netOpErrorUnwrapM a b c d e = e ∧
    netParseErrorTemporaryM c d = false ∧
    netParseErrorTimeoutM c d = false ∧
    netInvalidAddrErrorTemporaryM a = false ∧
    netInvalidAddrErrorTimeoutM a = false ∧
    netUnknownNetworkErrorTemporaryM a = false ∧
    netUnknownNetworkErrorTimeoutM a = false ∧
    netErrClosedM.kind = .invalidState ∧
    netErrClosedM.message = lit "use of closed network connection" ∧
    netErrWriteToConnectedM.kind = .invalidInput ∧
    netErrWriteToConnectedM.message = lit "write to a connected socket" ∧
    netDialerNewM.timeoutMs = 0 ∧
    netDialerNewM.localIp = [] ∧
    netDialerNewM.localPort = 0 := by
  simp [netAddrErrorTemporaryM, netAddrErrorTimeoutM,
    netDnsErrorTemporaryM, netDnsErrorTimeoutM,
    netDnsConfigErrorTemporaryM, netDnsConfigErrorTimeoutM,
    netDnsConfigErrorUnwrapM, netOpErrorTemporaryM, netOpErrorTimeoutM,
    netOpErrorUnwrapM, netParseErrorTemporaryM, netParseErrorTimeoutM,
    netInvalidAddrErrorTemporaryM, netInvalidAddrErrorTimeoutM,
    netUnknownNetworkErrorTemporaryM, netUnknownNetworkErrorTimeoutM,
    netErrClosedM, netErrWriteToConnectedM, netDialerNewM]

def netIpAddr (text : Str) (is6 : Bool) : NetAddrM :=
  { text := text, is6 := is6 }

def netIpv4ZeroM : NetAddrM := netIpAddr (lit "0.0.0.0") false
def netIpv4BcastM : NetAddrM := netIpAddr (lit "255.255.255.255") false
def netIpv4AllsysM : NetAddrM := netIpAddr (lit "224.0.0.1") false
def netIpv4AllrouterM : NetAddrM := netIpAddr (lit "224.0.0.2") false
def netIpv6ZeroM : NetAddrM := netIpAddr (lit "::") true
def netIpv6UnspecifiedM : NetAddrM := netIpAddr (lit "::") true
def netIpv6LoopbackM : NetAddrM := netIpAddr (lit "::1") true
def netIpv6LinklocalAllnodesM : NetAddrM := netIpAddr (lit "ff02::1") true
def netIpv6LinklocalAllroutersM : NetAddrM := netIpAddr (lit "ff02::2") true
def netIpv6InterfacelocalAllnodesM : NetAddrM := netIpAddr (lit "ff01::1") true

theorem net_ip_constant_laws :
    netIpv4ZeroM.text = lit "0.0.0.0" ∧ netIpv4ZeroM.is6 = false ∧
    netIpv4BcastM.text = lit "255.255.255.255" ∧ netIpv4BcastM.is6 = false ∧
    netIpv4AllsysM.text = lit "224.0.0.1" ∧ netIpv4AllsysM.is6 = false ∧
    netIpv4AllrouterM.text = lit "224.0.0.2" ∧ netIpv4AllrouterM.is6 = false ∧
    netIpv6ZeroM.text = lit "::" ∧ netIpv6ZeroM.is6 = true ∧
    netIpv6UnspecifiedM = netIpv6ZeroM ∧
    netIpv6LoopbackM.text = lit "::1" ∧ netIpv6LoopbackM.is6 = true ∧
    netIpv6LinklocalAllnodesM.text = lit "ff02::1" ∧
    netIpv6LinklocalAllnodesM.is6 = true ∧
    netIpv6LinklocalAllroutersM.text = lit "ff02::2" ∧
    netIpv6LinklocalAllroutersM.is6 = true ∧
    netIpv6InterfacelocalAllnodesM.text = lit "ff01::1" ∧
    netIpv6InterfacelocalAllnodesM.is6 = true := by
  simp [netIpv4ZeroM, netIpv4BcastM, netIpv4AllsysM, netIpv4AllrouterM,
    netIpv6ZeroM, netIpv6UnspecifiedM, netIpv6LoopbackM,
    netIpv6LinklocalAllnodesM, netIpv6LinklocalAllroutersM,
    netIpv6InterfacelocalAllnodesM, netIpAddr]

structure SocketAddrM where
  ipText : Str
  port : Nat
  deriving DecidableEq, Repr

structure NetUdpAddrM where
  ipText : Str
  port : Nat
  zone : Str
  deriving DecidableEq, Repr

def netUdpAddrFromAddrPortM (address : SocketAddrM) : NetUdpAddrM :=
  { ipText := address.ipText, port := address.port, zone := [] }

def netIpAddrNetworkM (_ip : NetAddrM) : Str := lit "ip"

def netTcpAddrNetworkM (_addr : NetUdpAddrM) : Str := lit "tcp"

def netUdpAddrNetworkM (_addr : NetUdpAddrM) : Str := lit "udp"

def netHardwareAddrStringM (text : Str) : Str := text

def netUnixAddrStringM (name : Str) : Str := name

def netIpAppendTextM (pfx : Str) (ip : NetAddrM) : Str :=
  pfx ++ ip.text

def netIpMarshalTextM (ip : NetAddrM) : Str := ip.text

def netIpUnmarshalTextM (parse : Str → ResM NetAddrM) (text : Str) :
    ResM NetAddrM := parse text

def netDigitChar (value : Nat) : Nat :=
  (lit "0123456789abcdef").getD value 0

theorem net_address_wrapper_text_and_digit_laws (address : SocketAddrM)
    (ip : NetAddrM) (udp : NetUdpAddrM) (pfx text : Str)
    (parse : Str → ResM NetAddrM) :
    (netUdpAddrFromAddrPortM address).ipText = address.ipText ∧
    (netUdpAddrFromAddrPortM address).port = address.port ∧
    (netUdpAddrFromAddrPortM address).zone = [] ∧
    netIpAddrNetworkM ip = lit "ip" ∧
    netTcpAddrNetworkM udp = lit "tcp" ∧
    netUdpAddrNetworkM udp = lit "udp" ∧
    netHardwareAddrStringM text = text ∧
    netUnixAddrStringM text = text ∧
    netIpAppendTextM pfx ip = pfx ++ ip.text ∧
    netIpMarshalTextM ip = ip.text ∧
    netIpUnmarshalTextM parse text = parse text ∧
    netDigitChar 0 = 48 ∧
    netDigitChar 9 = 57 ∧
    netDigitChar 10 = 97 ∧
    netDigitChar 15 = 102 := by
  have hd0 : netDigitChar 0 = 48 := by decide
  have hd9 : netDigitChar 9 = 57 := by decide
  have hd10 : netDigitChar 10 = 97 := by decide
  have hd15 : netDigitChar 15 = 102 := by decide
  simp [netUdpAddrFromAddrPortM, netIpAddrNetworkM, netTcpAddrNetworkM,
    netUdpAddrNetworkM, netHardwareAddrStringM, netUnixAddrStringM,
    netIpAppendTextM, netIpMarshalTextM, netIpUnmarshalTextM,
    hd0, hd9, hd10, hd15]


/-! ==========================================================================
    10. `netip.x` — raw bit length/classification, as4/as16/as_slice views,
        from4/from16/from_slice/with_zone and text append/marshal helpers
    ========================================================================== -/

structure RawM where
  valid : Bool
  is6 : Bool
  octets : Bytes
  zone : Str
  deriving DecidableEq, Repr

def netipInvalidRawM : RawM :=
  { valid := false, is6 := false, octets := [], zone := [] }

def netipV4In6RawM (r : RawM) : Bool :=
  r.valid && r.is6 &&
    ((r.octets.take 10) == List.replicate 10 0) &&
    ((r.octets.getD 10 0) % 256 == 255) &&
    ((r.octets.getD 11 0) % 256 == 255)

def rawBitLengthM (r : RawM) : Nat :=
  if !r.valid then 0 else if r.is6 then 128 else 32

def netipAddrIsValidM (r : RawM) : Bool := r.valid
def netipAddrIs4In6M (r : RawM) : Bool := netipV4In6RawM r
def netipAddrIs4M (r : RawM) : Bool := r.valid && !r.is6
def netipAddrIs6M (r : RawM) : Bool := r.valid && r.is6
def netipAddrBitLengthM (r : RawM) : Nat := rawBitLengthM r
def netipAddrZoneM (r : RawM) : Str := r.zone

theorem netip_raw_bit_length_and_classification_laws (r : RawM) :
    (r.valid = false → rawBitLengthM r = 0) ∧
    (r.valid = true → r.is6 = true → rawBitLengthM r = 128) ∧
    (r.valid = true → r.is6 = false → rawBitLengthM r = 32) ∧
    netipAddrIsValidM r = r.valid ∧
    netipAddrIs4In6M r = netipV4In6RawM r ∧
    netipAddrIs4M r = (r.valid && !r.is6) ∧
    netipAddrIs6M r = (r.valid && r.is6) ∧
    netipAddrBitLengthM r = rawBitLengthM r ∧
    netipAddrZoneM r = r.zone := by
  refine ⟨?_, ?_, ?_, rfl, rfl, rfl, rfl, rfl, rfl⟩
  · intro h; simp [rawBitLengthM, h]
  · intro hv h6; simp [rawBitLengthM, hv, h6]
  · intro hv h4; simp [rawBitLengthM, hv, h4]

def netipAs4Raw (r : RawM) : Bytes :=
  if !r.valid then []
  else if !r.is6 then r.octets
  else if netipV4In6RawM r then r.octets.drop 12
  else [0, 0, 0, 0]

def netipAs16Raw (r : RawM) : Bytes :=
  if !r.valid then List.replicate 16 0
  else if r.is6 then r.octets
  else List.replicate 10 0 ++ [255, 255] ++ r.octets

def netipAsSliceRaw (r : RawM) : Bytes :=
  if !r.valid then [] else r.octets

theorem netip_addr_byte_views_laws (r : RawM) :
    (r.valid = false →
      netipAs4Raw r = [] ∧ (netipAs4Raw r).length = 0 ∧
      netipAs16Raw r = List.replicate 16 0 ∧ (netipAs16Raw r).length = 16 ∧
      netipAsSliceRaw r = [] ∧ (netipAsSliceRaw r).length = 0) ∧
    (r.valid = true → r.is6 = false → r.octets.length = 4 →
      netipAs4Raw r = r.octets ∧ (netipAs4Raw r).length = 4 ∧
      netipAs16Raw r = List.replicate 10 0 ++ [255, 255] ++ r.octets ∧
      (netipAs16Raw r).length = 16 ∧
      netipAsSliceRaw r = r.octets ∧ (netipAsSliceRaw r).length = 4) ∧
    (r.valid = true → r.is6 = true → r.octets.length = 16 →
      netipAs16Raw r = r.octets ∧ (netipAs16Raw r).length = 16 ∧
      (netipV4In6RawM r = true →
        netipAs4Raw r = r.octets.drop 12 ∧ (netipAs4Raw r).length = 4) ∧
      (netipV4In6RawM r = false →
        netipAs4Raw r = [0, 0, 0, 0] ∧ (netipAs4Raw r).length = 4) ∧
      netipAsSliceRaw r = r.octets ∧ (netipAsSliceRaw r).length = 16) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [netipAs4Raw, netipAs16Raw, netipAsSliceRaw, h]
  · intro hv h4 hlen
    have h4eq : netipAs4Raw r = r.octets := by
      simp [netipAs4Raw, hv, h4]
    have h16eq : netipAs16Raw r =
        List.replicate 10 0 ++ [255, 255] ++ r.octets := by
      simp [netipAs16Raw, hv, h4]
    have hslice : netipAsSliceRaw r = r.octets := by
      simp [netipAsSliceRaw, hv]
    refine ⟨h4eq, ?_, h16eq, ?_, hslice, ?_⟩
    · rw [h4eq, hlen]
    · rw [h16eq]
      simp [hlen]
    · rw [hslice, hlen]
  · intro hv h6 hlen
    have h16eq : netipAs16Raw r = r.octets := by
      simp [netipAs16Raw, hv, h6]
    have hslice : netipAsSliceRaw r = r.octets := by
      simp [netipAsSliceRaw, hv]
    refine ⟨h16eq, ?_, ?_, ?_, hslice, ?_⟩
    · rw [h16eq, hlen]
    · intro hm
      refine ⟨?_, ?_⟩
      · simp [netipAs4Raw, hv, h6, hm]
      · simp [netipAs4Raw, hv, h6, hm, List.length_drop, hlen]
    · intro hm
      simp [netipAs4Raw, hv, h6, hm]
    · rw [hslice, hlen]

def netipFrom4Raw (data : Bytes) : RawM :=
  if data.length = 4 then
    { valid := true, is6 := false, octets := data, zone := [] }
  else netipInvalidRawM

def netipFrom16Raw (data : Bytes) : RawM :=
  if data.length = 16 then
    { valid := true, is6 := true, octets := data, zone := [] }
  else netipInvalidRawM

def netipFromSliceRaw (data : Bytes) : RawM :=
  if data.length = 4 then netipFrom4Raw data
  else if data.length = 16 then netipFrom16Raw data
  else netipInvalidRawM

def netipWithZoneRaw (r : RawM) (zone : Str) : RawM :=
  if !r.valid then netipInvalidRawM
  else if !r.is6 then r
  else { r with zone := zone }

structure PrefixM where
  raw : RawM
  bits : Int
  valid : Bool
  deriving DecidableEq, Repr

def netipPrefixValidM (pfx : PrefixM) : Bool :=
  if !pfx.valid then false
  else pfx.raw.valid &&
    decide (0 ≤ pfx.bits) &&
    decide (pfx.bits ≤ (rawBitLengthM pfx.raw : Int))

def netipPrefixStringM (fmt : RawM → Str) (pfx : PrefixM) : Str :=
  if !netipPrefixValidM pfx then lit "invalid Prefix"
  else fmt pfx.raw ++ [47] ++ intStr pfx.bits

def netipPrefixAppendToM (fmt : RawM → Str) (pfx : PrefixM)
    (existing : Bytes) : Bytes :=
  if !netipPrefixValidM pfx then existing
  else existing ++ netipPrefixStringM fmt pfx

def netipPrefixAppendTextM (fmt : RawM → Str) (pfx : PrefixM)
    (existing : Bytes) : ResM Bytes :=
  .ok (netipPrefixAppendToM fmt pfx existing)

def netipPrefixMarshalTextM (fmt : RawM → Str) (pfx : PrefixM) :
    ResM Bytes :=
  if !netipPrefixValidM pfx then .ok []
  else .ok (netipPrefixStringM fmt pfx)

def netipAddrAppendToM (fmt : RawM → Str) (r : RawM)
    (existing : Bytes) : Bytes :=
  if !r.valid then existing else existing ++ fmt r

def netipAddrAppendTextM (fmt : RawM → Str) (r : RawM)
    (existing : Bytes) : ResM Bytes :=
  .ok (netipAddrAppendToM fmt r existing)

def netipAddrMarshalTextM (fmt : RawM → Str) (r : RawM) : ResM Bytes :=
  if !r.valid then .ok [] else .ok (fmt r)

def netipAddrPortAppendToM (valid : Bool) (text : Str)
    (existing : Bytes) : Bytes :=
  if !valid then existing else existing ++ text

def netipAddrPortAppendTextM (valid : Bool) (text : Str)
    (existing : Bytes) : ResM Bytes :=
  .ok (netipAddrPortAppendToM valid text existing)

def netipAddrPortMarshalTextM (valid : Bool) (text : Str) : ResM Bytes :=
  if !valid then .ok [] else .ok text

theorem netip_addr_constructor_and_zone_laws (data : Bytes) (r : RawM)
    (zone : Str) :
    (data.length = 4 →
      (netipFrom4Raw data).valid = true ∧
      (netipFrom4Raw data).is6 = false ∧
      (netipFrom4Raw data).octets = data ∧
      (netipFrom4Raw data).zone = []) ∧
    (data.length ≠ 4 → netipFrom4Raw data = netipInvalidRawM) ∧
    (data.length = 16 →
      (netipFrom16Raw data).valid = true ∧
      (netipFrom16Raw data).is6 = true ∧
      (netipFrom16Raw data).octets = data ∧
      (netipFrom16Raw data).zone = []) ∧
    (data.length ≠ 16 → netipFrom16Raw data = netipInvalidRawM) ∧
    (data.length = 4 → netipFromSliceRaw data = netipFrom4Raw data) ∧
    (data.length ≠ 4 → data.length = 16 →
      netipFromSliceRaw data = netipFrom16Raw data) ∧
    (data.length ≠ 4 → data.length ≠ 16 →
      netipFromSliceRaw data = netipInvalidRawM) ∧
    (r.valid = false → netipWithZoneRaw r zone = netipInvalidRawM) ∧
    (r.valid = true → r.is6 = false → netipWithZoneRaw r zone = r) ∧
    (r.valid = true → r.is6 = true →
      (netipWithZoneRaw r zone).valid = true ∧
      (netipWithZoneRaw r zone).is6 = true ∧
      (netipWithZoneRaw r zone).octets = r.octets ∧
      (netipWithZoneRaw r zone).zone = zone) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    simp [netipFrom4Raw, h]
  · intro h
    simp [netipFrom4Raw, h]
  · intro h
    simp [netipFrom16Raw, h]
  · intro h
    simp [netipFrom16Raw, h]
  · intro h
    simp [netipFromSliceRaw, h]
  · intro h4 h16
    simp [netipFromSliceRaw, h16]
  · intro h4 h16
    simp [netipFromSliceRaw, h4, h16]
  · intro h
    simp [netipWithZoneRaw, h]
  · intro hv h4
    simp [netipWithZoneRaw, hv, h4]
  · intro hv h6
    simp [netipWithZoneRaw, hv, h6]

theorem netip_text_append_laws (fmt : RawM → Str) (r : RawM)
    (pfx : PrefixM) (existing : Bytes) (addrPortText : Str)
    (addrPortValid : Bool) :
    (r.valid = false →
      netipAddrAppendToM fmt r existing = existing ∧
      netipAddrAppendTextM fmt r existing = .ok existing ∧
      netipAddrMarshalTextM fmt r = .ok []) ∧
    (r.valid = true →
      netipAddrAppendToM fmt r existing = existing ++ fmt r ∧
      netipAddrAppendTextM fmt r existing = .ok (existing ++ fmt r) ∧
      netipAddrMarshalTextM fmt r = .ok (fmt r)) ∧
    (netipPrefixValidM pfx = false →
      netipPrefixStringM fmt pfx = lit "invalid Prefix" ∧
      netipPrefixAppendToM fmt pfx existing = existing ∧
      netipPrefixAppendTextM fmt pfx existing = .ok existing ∧
      netipPrefixMarshalTextM fmt pfx = .ok []) ∧
    (netipPrefixValidM pfx = true →
      netipPrefixStringM fmt pfx =
        fmt pfx.raw ++ [47] ++ intStr pfx.bits ∧
      netipPrefixAppendToM fmt pfx existing =
        existing ++ (fmt pfx.raw ++ [47] ++ intStr pfx.bits) ∧
      netipPrefixAppendTextM fmt pfx existing =
        .ok (existing ++ (fmt pfx.raw ++ [47] ++ intStr pfx.bits)) ∧
      netipPrefixMarshalTextM fmt pfx =
        .ok (fmt pfx.raw ++ [47] ++ intStr pfx.bits)) ∧
    (addrPortValid = false →
      netipAddrPortAppendToM addrPortValid addrPortText existing = existing ∧
      netipAddrPortAppendTextM addrPortValid addrPortText existing =
        .ok existing ∧
      netipAddrPortMarshalTextM addrPortValid addrPortText = .ok []) ∧
    (addrPortValid = true →
      netipAddrPortAppendToM addrPortValid addrPortText existing =
        existing ++ addrPortText ∧
      netipAddrPortAppendTextM addrPortValid addrPortText existing =
        .ok (existing ++ addrPortText) ∧
      netipAddrPortMarshalTextM addrPortValid addrPortText =
        .ok addrPortText) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    simp [netipAddrAppendToM, netipAddrAppendTextM, netipAddrMarshalTextM, h]
  · intro h
    simp [netipAddrAppendToM, netipAddrAppendTextM, netipAddrMarshalTextM, h]
  · intro h
    simp [netipPrefixStringM, netipPrefixAppendToM, netipPrefixAppendTextM,
      netipPrefixMarshalTextM, h]
  · intro h
    simp [netipPrefixStringM, netipPrefixAppendToM, netipPrefixAppendTextM,
      netipPrefixMarshalTextM, h]
  · intro h
    simp [netipAddrPortAppendToM, netipAddrPortAppendTextM,
      netipAddrPortMarshalTextM, h]
  · intro h
    simp [netipAddrPortAppendToM, netipAddrPortAppendTextM,
      netipAddrPortMarshalTextM, h]


/-! ==========================================================================
    11. `netconn.x` — error constructors, raw-connection guard, address
        conversions and TCP connection projections
    ========================================================================== -/

def netconnClosedErrorM : ErrM :=
  { kind := .invalidState,
    message := lit "use of closed network connection" }

def netconnInvalidM (message : Str) : ErrM :=
  { kind := .invalidInput, message := message }

def netconnWriteToConnectedErrorM : ErrM :=
  { kind := .invalidInput,
    message := lit "use of WriteTo with pre-connected connection" }

structure RawConnM where
  fd : Int
  networkName : Str
  closed : Bool
  deriving DecidableEq, Repr

def netconnRawConnNew (fd : Int) (networkName : Str) : RawConnM :=
  { fd := fd, networkName := networkName, closed := false }

def netconnRawConnFd (conn : RawConnM) : Int := conn.fd

/-- `netconn_raw_conn_control` (`netconn.x:79`–`83`). -/
def netconnRawConnControl (conn : RawConnM) (hook : Int → ResM Unit) :
    ResM Unit :=
  if conn.closed then .err netconnClosedErrorM else hook conn.fd

theorem netconn_error_and_raw_conn_laws (message : Str) (fd : Int)
    (networkName : Str) (conn : RawConnM) (hook : Int → ResM Unit) :
    netconnClosedErrorM.kind = .invalidState ∧
    netconnClosedErrorM.message = lit "use of closed network connection" ∧
    (netconnInvalidM message).kind = .invalidInput ∧
    (netconnInvalidM message).message = message ∧
    netconnWriteToConnectedErrorM.kind = .invalidInput ∧
    netconnWriteToConnectedErrorM.message =
      lit "use of WriteTo with pre-connected connection" ∧
    (netconnRawConnNew fd networkName).fd = fd ∧
    (netconnRawConnNew fd networkName).networkName = networkName ∧
    (netconnRawConnNew fd networkName).closed = false ∧
    netconnRawConnFd conn = conn.fd ∧
    (conn.closed = true →
      netconnRawConnControl conn hook = .err netconnClosedErrorM) ∧
    (conn.closed = false →
      netconnRawConnControl conn hook = hook conn.fd) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro h
    simp [netconnRawConnControl, h]
  · intro h
    simp [netconnRawConnControl, h]

structure SocketAddressM where
  ipText : Str
  port : Nat
  deriving DecidableEq, Repr

structure NetIPAddrM where
  ipText : Str
  zone : Str
  deriving DecidableEq, Repr

structure NetTcpAddrM where
  ipText : Str
  port : Nat
  zone : Str
  deriving DecidableEq, Repr

structure NetfinalTCPConnM where
  fd : Int
  localAddr : NetTcpAddrM
  remoteAddr : NetTcpAddrM
  networkName : Str
  multipath : Bool
  closed : Bool
  deriving DecidableEq, Repr

def netconnSocketAddressToUdp (address : SocketAddressM) : NetUdpAddrM :=
  { ipText := address.ipText, port := address.port, zone := [] }

def netconnUdpToSocketAddress (address : NetUdpAddrM) : SocketAddressM :=
  { ipText := address.ipText, port := address.port }

def netconnIpAddrFromInfo (ipText : Str) : NetIPAddrM :=
  { ipText := ipText, zone := [] }

def netconnTcpConnLocalAddr (conn : NetfinalTCPConnM) : NetTcpAddrM :=
  conn.localAddr

def netconnTcpConnRemoteAddr (conn : NetfinalTCPConnM) : NetTcpAddrM :=
  conn.remoteAddr

def netconnTcpConnMultipathTcp (conn : NetfinalTCPConnM) : Bool :=
  conn.multipath

def netconnTcpConnSyscallConn (conn : NetfinalTCPConnM) : RawConnM :=
  { fd := conn.fd, networkName := conn.networkName, closed := conn.closed }

theorem netconn_address_conversion_and_projection_laws
    (sa : SocketAddressM) (udp : NetUdpAddrM) (ipText : Str)
    (conn : NetfinalTCPConnM) :
    (netconnSocketAddressToUdp sa).ipText = sa.ipText ∧
    (netconnSocketAddressToUdp sa).port = sa.port ∧
    (netconnSocketAddressToUdp sa).zone = [] ∧
    (netconnUdpToSocketAddress udp).ipText = udp.ipText ∧
    (netconnUdpToSocketAddress udp).port = udp.port ∧
    (netconnIpAddrFromInfo ipText).ipText = ipText ∧
    (netconnIpAddrFromInfo ipText).zone = [] ∧
    netconnTcpConnLocalAddr conn = conn.localAddr ∧
    netconnTcpConnRemoteAddr conn = conn.remoteAddr ∧
    netconnTcpConnMultipathTcp conn = conn.multipath ∧
    (netconnTcpConnSyscallConn conn).fd = conn.fd ∧
    (netconnTcpConnSyscallConn conn).networkName = conn.networkName ∧
    (netconnTcpConnSyscallConn conn).closed = conn.closed := by
  simp [netconnSocketAddressToUdp, netconnUdpToSocketAddress,
    netconnIpAddrFromInfo, netconnTcpConnLocalAddr,
    netconnTcpConnRemoteAddr, netconnTcpConnMultipathTcp,
    netconnTcpConnSyscallConn]

/-! ==========================================================================
    12. `sync3x.x` — mutex/rwlock accessors, guard map/filter-map,
        PoisonError, SyncView, LazyLock and MPSC accessors
    ========================================================================== -/

def cellGetM : List Nat → Nat
  | [] => 0
  | x :: _ => x

def cellSetM : List Nat → Nat → List Nat
  | [], value => [value]
  | _ :: rest, value => value :: rest

structure MutexStateM where
  cells : List Nat
  poison : Bool
  deriving DecidableEq, Repr

def sync3xMutexNew (value : Nat) : MutexStateM :=
  { cells := [value], poison := false }

def sync3xMutexGetMut (mutex : MutexStateM) : Nat := cellGetM mutex.cells

def sync3xMutexGetCloned (mutex : MutexStateM) : Nat := cellGetM mutex.cells

def sync3xMutexSet (mutex : MutexStateM) (value : Nat) : MutexStateM :=
  { mutex with cells := cellSetM mutex.cells value }

def sync3xMutexReplace (mutex : MutexStateM) (value : Nat) :
    Nat × MutexStateM :=
  (sync3xMutexGetMut mutex, sync3xMutexSet mutex value)

def sync3xMutexIntoInner (mutex : MutexStateM) : Nat :=
  cellGetM mutex.cells

def sync3xMutexDataPtr (mutex : MutexStateM) : List Nat := mutex.cells

def sync3xMutexIsPoisoned (mutex : MutexStateM) : Bool := mutex.poison

def sync3xMutexWithMut (mutex : MutexStateM) (action : Nat → Nat) :
    MutexStateM :=
  { mutex with
      cells := cellSetM mutex.cells (action (sync3xMutexGetMut mutex)) }

structure MutexGuardM where
  cells : List Nat
  deriving DecidableEq, Repr

def sync3xMutexGuardGet (guard : MutexGuardM) : Nat := cellGetM guard.cells

def sync3xMutexGuardMap (guard : MutexGuardM) (transform : Nat → Nat) :
    MutexGuardM :=
  { cells := [transform (sync3xMutexGuardGet guard)] }

def sync3xMutexGuardFilterMap (guard : MutexGuardM)
    (transform : Nat → Option Nat) : Option MutexGuardM :=
  match transform (sync3xMutexGuardGet guard) with
  | some mapped => some { cells := [mapped] }
  | none => none

def sync3xMappedMutexGuardGet (guard : MutexGuardM) : Nat :=
  cellGetM guard.cells

theorem sync3x_mutex_accessor_and_guard_laws (value : Nat)
    (mutex : MutexStateM) (guard : MutexGuardM) (transform : Nat → Nat)
    (filterMap : Nat → Option Nat) :
    (sync3xMutexNew value).cells = [value] ∧
    (sync3xMutexNew value).poison = false ∧
    sync3xMutexGetMut mutex = cellGetM mutex.cells ∧
    sync3xMutexGetCloned mutex = sync3xMutexGetMut mutex ∧
    sync3xMutexIntoInner mutex = sync3xMutexGetMut mutex ∧
    sync3xMutexDataPtr mutex = mutex.cells ∧
    sync3xMutexIsPoisoned mutex = mutex.poison ∧
    (sync3xMutexSet mutex value).cells = cellSetM mutex.cells value ∧
    (sync3xMutexSet mutex value).poison = mutex.poison ∧
    sync3xMutexGetMut (sync3xMutexSet mutex value) = value ∧
    (sync3xMutexReplace mutex value).1 = sync3xMutexGetMut mutex ∧
    (sync3xMutexReplace mutex value).2 =
      sync3xMutexSet mutex value ∧
    sync3xMutexGetMut (sync3xMutexWithMut mutex transform) =
      transform (sync3xMutexGetMut mutex) ∧
    sync3xMutexGuardGet (sync3xMutexGuardMap guard transform) =
      transform (sync3xMutexGuardGet guard) ∧
    (∀ mapped : Nat, filterMap (sync3xMutexGuardGet guard) = some mapped →
      sync3xMutexGuardFilterMap guard filterMap =
          some { cells := [mapped] } ∧
        sync3xMappedMutexGuardGet { cells := [mapped] } = mapped) ∧
    (filterMap (sync3xMutexGuardGet guard) = none →
      sync3xMutexGuardFilterMap guard filterMap = none) := by
  have hset : ∀ (cells : List Nat) (x : Nat),
      cellGetM (cellSetM cells x) = x := by
    intro cells x
    cases cells <;> rfl
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    hset mutex.cells value, rfl, rfl,
    hset mutex.cells (transform (sync3xMutexGetMut mutex)), rfl, ?_, ?_⟩
  · intro mapped hmap
    exact ⟨by simp [sync3xMutexGuardFilterMap, hmap], rfl⟩
  · intro hnone
    simp [sync3xMutexGuardFilterMap, hnone]

structure RwLockStateM where
  cells : List Nat
  poison : Bool
  deriving DecidableEq, Repr

def sync3xRwlockNew (value : Nat) : RwLockStateM :=
  { cells := [value], poison := false }

def sync3xRwlockGetMut (lock : RwLockStateM) : Nat := cellGetM lock.cells

def sync3xRwlockGetCloned (lock : RwLockStateM) : Nat := cellGetM lock.cells

def sync3xRwlockSet (lock : RwLockStateM) (value : Nat) : RwLockStateM :=
  { lock with cells := cellSetM lock.cells value }

def sync3xRwlockReplace (lock : RwLockStateM) (value : Nat) :
    Nat × RwLockStateM :=
  (sync3xRwlockGetMut lock, sync3xRwlockSet lock value)

def sync3xRwlockIntoInner (lock : RwLockStateM) : Nat := cellGetM lock.cells

def sync3xRwlockDataPtr (lock : RwLockStateM) : List Nat := lock.cells

def sync3xRwlockIsPoisoned (lock : RwLockStateM) : Bool := lock.poison

def sync3xRwlockWith (lock : RwLockStateM) (action : Nat → Unit) : Unit :=
  action (sync3xRwlockGetMut lock)

def sync3xRwlockWithMut (lock : RwLockStateM) (action : Nat → Nat) :
    RwLockStateM :=
  { lock with cells := cellSetM lock.cells (action (sync3xRwlockGetMut lock)) }

structure PoisonErrorM where
  value : Nat
  message : Str
  deriving DecidableEq, Repr

def sync3xPoisonErrorNew (value : Nat) : PoisonErrorM :=
  { value := value, message := lit "poisoned" }

def sync3xPoisonErrorGetRef (error : PoisonErrorM) : Nat := error.value

def sync3xPoisonErrorGetMut (error : PoisonErrorM) : Nat := error.value

def sync3xPoisonErrorIntoInner (error : PoisonErrorM) : Nat := error.value

structure SyncViewM where
  cells : List Nat
  deriving DecidableEq, Repr

def sync3xSyncViewNew (value : Nat) : SyncViewM := { cells := [value] }

def sync3xSyncViewFromMut (value : Nat) : SyncViewM :=
  sync3xSyncViewNew value

def sync3xSyncViewFromPinMut (value : Nat) : SyncViewM :=
  sync3xSyncViewNew value

def sync3xSyncViewIntoInner (view : SyncViewM) : Nat := cellGetM view.cells

def sync3xSyncViewAsPinRef (view : SyncViewM) : Nat := cellGetM view.cells

def sync3xSyncViewAsPinMut (view : SyncViewM) : Nat := cellGetM view.cells

structure LazyLockM where
  cell : Option Nat
  deriving DecidableEq, Repr

def sync3xLazyLockGetMut (state : LazyLockM) : Option Nat := state.cell

def sync3xLazyLockIntoInner (state : LazyLockM) : Option Nat := state.cell

theorem sync3x_rwlock_poison_syncview_lazy_laws (value : Nat)
    (lock : RwLockStateM) (action : Nat → Nat) (poison : PoisonErrorM)
    (view : SyncViewM) (lazy : LazyLockM) :
    (sync3xRwlockNew value).cells = [value] ∧
    (sync3xRwlockNew value).poison = false ∧
    sync3xRwlockGetMut lock = cellGetM lock.cells ∧
    sync3xRwlockGetCloned lock = sync3xRwlockGetMut lock ∧
    sync3xRwlockIntoInner lock = sync3xRwlockGetMut lock ∧
    sync3xRwlockDataPtr lock = lock.cells ∧
    sync3xRwlockIsPoisoned lock = lock.poison ∧
    (sync3xRwlockSet lock value).cells = cellSetM lock.cells value ∧
    (sync3xRwlockSet lock value).poison = lock.poison ∧
    sync3xRwlockGetMut (sync3xRwlockSet lock value) = value ∧
    (sync3xRwlockReplace lock value).1 = sync3xRwlockGetMut lock ∧
    (sync3xRwlockReplace lock value).2 = sync3xRwlockSet lock value ∧
    sync3xRwlockWithMut lock action = { lock with
      cells := cellSetM lock.cells (action (sync3xRwlockGetMut lock)) } ∧
    sync3xRwlockGetMut (sync3xRwlockWithMut lock action) =
      action (sync3xRwlockGetMut lock) ∧
    (sync3xPoisonErrorNew value).value = value ∧
    (sync3xPoisonErrorNew value).message = lit "poisoned" ∧
    sync3xPoisonErrorGetRef poison = poison.value ∧
    sync3xPoisonErrorGetMut poison = poison.value ∧
    sync3xPoisonErrorIntoInner poison = poison.value ∧
    (sync3xSyncViewNew value).cells = [value] ∧
    sync3xSyncViewFromMut value = sync3xSyncViewNew value ∧
    sync3xSyncViewFromPinMut value = sync3xSyncViewNew value ∧
    sync3xSyncViewIntoInner view = cellGetM view.cells ∧
    sync3xSyncViewAsPinRef view = cellGetM view.cells ∧
    sync3xSyncViewAsPinMut view = cellGetM view.cells ∧
    sync3xLazyLockGetMut lazy = lazy.cell ∧
    sync3xLazyLockIntoInner lazy = lazy.cell := by
  have hset : ∀ (cells : List Nat) (x : Nat),
      cellGetM (cellSetM cells x) = x := by
    intro cells x
    cases cells <;> rfl
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    hset lock.cells value, rfl, rfl, rfl,
    hset lock.cells (action (sync3xRwlockGetMut lock)), rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

structure MpscSenderM where
  queue : List Nat
  capacity : Nat
  openFlag : Bool
  deriving DecidableEq, Repr

structure MpscReceiverM where
  queue : List Nat
  openFlag : Bool
  deriving DecidableEq, Repr

def sync3xMpscSenderLen (sender : MpscSenderM) : Nat := sender.queue.length

def sync3xMpscSenderCapacity (sender : MpscSenderM) : Nat := sender.capacity

def sync3xMpscSenderIsEmpty (sender : MpscSenderM) : Bool :=
  sender.queue.length == 0

def sync3xMpscSenderIsFull (sender : MpscSenderM) : Bool :=
  decide (sender.queue.length ≥ sender.capacity)

def sync3xMpscSenderIsDisconnected (sender : MpscSenderM) : Bool :=
  !sender.openFlag

def sync3xMpscReceiverSameChannel (first second : MpscReceiverM) : Bool :=
  first.queue == second.queue

theorem sync3x_mpsc_accessor_laws (sender : MpscSenderM)
    (first second : MpscReceiverM) :
    sync3xMpscSenderLen sender = sender.queue.length ∧
    sync3xMpscSenderCapacity sender = sender.capacity ∧
    sync3xMpscSenderIsEmpty sender = (sender.queue.length == 0) ∧
    sync3xMpscSenderIsFull sender =
      decide (sender.queue.length ≥ sender.capacity) ∧
    sync3xMpscSenderIsDisconnected sender = !sender.openFlag ∧
    sync3xMpscReceiverSameChannel first second =
      (first.queue == second.queue) ∧
    (first.queue = second.queue →
      sync3xMpscReceiverSameChannel first second = true) ∧
    sync3xMpscReceiverSameChannel first first = true := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, ?_, by simp [sync3xMpscReceiverSameChannel]⟩
  intro h
  simp [sync3xMpscReceiverSameChannel, h]


/-! ==========================================================================
    13. `time_ext.x` — location/date projections, parse-error record, text
        marshal helpers, transition-index specification and zone lookups
    ========================================================================== -/

structure TimeLocationM where
  name : Str
  offsetSeconds : Int
  transitions : List Int
  transitionOffsets : List Int
  transitionDst : List Bool
  transitionNames : List Str
  initialName : Str
  initialDst : Bool
  deriving DecidableEq, Repr

structure DateTimeM where
  year : Int
  month : Int
  day : Int
  hour : Int
  minute : Int
  second : Int
  nanosecond : Int
  offsetSeconds : Int
  deriving DecidableEq, Repr

def timeExtFixedZone (name : Str) (offsetSeconds : Int) : TimeLocationM :=
  { name := name,
    offsetSeconds := offsetSeconds,
    transitions := [],
    transitionOffsets := [],
    transitionDst := [],
    transitionNames := [],
    initialName := [],
    initialDst := false }

def timeExtUtcLocation : TimeLocationM :=
  { name := lit "UTC",
    offsetSeconds := 0,
    transitions := [],
    transitionOffsets := [],
    transitionDst := [],
    transitionNames := [],
    initialName := [],
    initialDst := false }

def timeExtDatetimeLocation (dt : DateTimeM) : TimeLocationM :=
  { name := [],
    offsetSeconds := dt.offsetSeconds,
    transitions := [],
    transitionOffsets := [],
    transitionDst := [],
    transitionNames := [],
    initialName := [],
    initialDst := false }

def timeExtClock (dt : DateTimeM) : Int × Int × Int :=
  (dt.hour, dt.minute, dt.second)

def timeExtDatetimeFields (dt : DateTimeM) : Int × Int × Int :=
  (dt.year, dt.month, dt.day)

structure ParseErrorM where
  layout : Str
  value : Str
  layoutElement : Str
  valueElement : Str
  message : Str
  deriving DecidableEq, Repr

def timeExtParseErrorNew (layout value layoutElement valueElement message : Str) :
    ParseErrorM :=
  { layout := layout,
    value := value,
    layoutElement := layoutElement,
    valueElement := valueElement,
    message := message }

def timeExtMarshalTextM (toIso : DateTimeM → Str) (dt : DateTimeM) :
    ResM Bytes :=
  .ok (toIso dt)

def timeExtAppendTextM (toIso : DateTimeM → Str) (dt : DateTimeM)
    (data : Bytes) : ResM Bytes :=
  .ok (data ++ toIso dt)

def timeExtMarshalJsonM (toIso : DateTimeM → Str) (dt : DateTimeM) :
    ResM Bytes :=
  .ok ([34] ++ toIso dt ++ [34])

theorem time_ext_location_projection_parse_and_text_laws (name : Str)
    (offset : Int) (dt : DateTimeM) (toIso : DateTimeM → Str)
    (layout value layoutElement valueElement message : Str) (data : Bytes) :
    (timeExtFixedZone name offset).name = name ∧
    (timeExtFixedZone name offset).offsetSeconds = offset ∧
    (timeExtFixedZone name offset).transitions = [] ∧
    (timeExtFixedZone name offset).transitionOffsets = [] ∧
    (timeExtFixedZone name offset).transitionDst = [] ∧
    (timeExtFixedZone name offset).transitionNames = [] ∧
    (timeExtFixedZone name offset).initialName = [] ∧
    (timeExtFixedZone name offset).initialDst = false ∧
    timeExtUtcLocation.name = lit "UTC" ∧
    timeExtUtcLocation.offsetSeconds = 0 ∧
    timeExtUtcLocation.transitions = [] ∧
    (timeExtDatetimeLocation dt).name = [] ∧
    (timeExtDatetimeLocation dt).offsetSeconds = dt.offsetSeconds ∧
    (timeExtDatetimeLocation dt).transitions = [] ∧
    (timeExtDatetimeLocation dt).transitionOffsets = [] ∧
    (timeExtDatetimeLocation dt).transitionDst = [] ∧
    (timeExtDatetimeLocation dt).transitionNames = [] ∧
    (timeExtDatetimeLocation dt).initialName = [] ∧
    (timeExtDatetimeLocation dt).initialDst = false ∧
    timeExtClock dt = (dt.hour, dt.minute, dt.second) ∧
    timeExtDatetimeFields dt = (dt.year, dt.month, dt.day) ∧
    (timeExtParseErrorNew layout value layoutElement valueElement message).layout =
      layout ∧
    (timeExtParseErrorNew layout value layoutElement valueElement message).value =
      value ∧
    (timeExtParseErrorNew layout value layoutElement valueElement message).layoutElement =
      layoutElement ∧
    (timeExtParseErrorNew layout value layoutElement valueElement message).valueElement =
      valueElement ∧
    (timeExtParseErrorNew layout value layoutElement valueElement message).message =
      message ∧
    timeExtMarshalTextM toIso dt = .ok (toIso dt) ∧
    timeExtAppendTextM toIso dt data = .ok (data ++ toIso dt) ∧
    timeExtMarshalJsonM toIso dt = .ok ([34] ++ toIso dt ++ [34]) := by
  simp [timeExtFixedZone, timeExtUtcLocation, timeExtDatetimeLocation,
    timeExtClock, timeExtDatetimeFields, timeExtParseErrorNew,
    timeExtMarshalTextM, timeExtAppendTextM, timeExtMarshalJsonM]

/-- Specification of `time_ext_location_transition_index`
    (`time_ext.x:721`–`735`): index of the last transition `≤ t`, or none.
    The source binary-search loop computes this value on sorted transition
    lists; the model states the order-theoretic result directly. -/
def timeExtLastLEIndex (t : Int) : List Int → Option Nat
  | [] => none
  | x :: rest =>
      match timeExtLastLEIndex t rest with
      | some j => some (j + 1)
      | none => if x ≤ t then some 0 else none

theorem time_ext_transition_index_laws (xs : List Int) (t x : Int) :
    timeExtLastLEIndex t [] = none ∧
    ((∀ y ∈ xs, ¬ y ≤ t) → timeExtLastLEIndex t xs = none) ∧
    (∀ i : Nat, timeExtLastLEIndex t xs = some i → i < xs.length) ∧
    (∀ i : Nat, timeExtLastLEIndex t xs = some i →
      ∃ v : Int, xs[i]? = some v ∧ v ≤ t) ∧
    (x ≤ t → timeExtLastLEIndex t (xs ++ [x]) = some xs.length) ∧
    (¬ x ≤ t → timeExtLastLEIndex t (xs ++ [x]) =
      timeExtLastLEIndex t xs) := by
  have hnone : ∀ ys : List Int, (∀ y ∈ ys, ¬ y ≤ t) →
      timeExtLastLEIndex t ys = none := by
    intro ys
    induction ys with
    | nil => intro _; rfl
    | cons y rest ih =>
        intro hall
        have hy : ¬ y ≤ t := hall y (by simp)
        have hrest : ∀ z ∈ rest, ¬ z ≤ t := by
          intro z hz; exact hall z (by simp [hz])
        simp [timeExtLastLEIndex, ih hrest, hy]
  have hsome : ∀ ys : List Int, ∀ i : Nat,
      timeExtLastLEIndex t ys = some i →
      i < ys.length ∧ ∃ v : Int, ys[i]? = some v ∧ v ≤ t := by
    intro ys
    induction ys with
    | nil =>
        intro i h
        simp [timeExtLastLEIndex] at h
    | cons y rest ih =>
        intro i h
        unfold timeExtLastLEIndex at h
        cases hrest : timeExtLastLEIndex t rest with
        | none =>
            rw [hrest] at h
            by_cases hy : y ≤ t
            · simp [hy] at h
              subst h
              refine ⟨Nat.zero_lt_succ rest.length, y, ?_, hy⟩
              simp
            · simp [hy] at h
        | some j =>
            rw [hrest] at h
            simp at h
            subst h
            have hrec := ih j hrest
            refine ⟨Nat.succ_lt_succ hrec.1, ?_⟩
            rcases hrec.2 with ⟨v, hget, hv⟩
            exact ⟨v, by simp [hget], hv⟩
  have happend : ∀ ys : List Int, x ≤ t →
      timeExtLastLEIndex t (ys ++ [x]) = some ys.length := by
    intro ys
    induction ys with
    | nil =>
        intro hx
        simp [timeExtLastLEIndex, hx]
    | cons y rest ih =>
        intro hx
        have hstep := ih hx
        simp [timeExtLastLEIndex, hstep]
  have happendNot : ∀ ys : List Int, ¬ x ≤ t →
      timeExtLastLEIndex t (ys ++ [x]) = timeExtLastLEIndex t ys := by
    intro ys
    induction ys with
    | nil =>
        intro hx
        simp [timeExtLastLEIndex, hx]
    | cons y rest ih =>
        intro hx
        have hstep := ih hx
        simp [timeExtLastLEIndex, hstep]
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_⟩
  · intro hall
    exact hnone xs hall
  · intro i hi
    exact (hsome xs i hi).1
  · intro i hi
    exact (hsome xs i hi).2
  · intro hx
    exact happend xs hx
  · intro hx
    exact happendNot xs hx

def timeExtLocationOffsetAt (loc : TimeLocationM) (seconds : Int) : Int :=
  match timeExtLastLEIndex seconds loc.transitions with
  | none => loc.offsetSeconds
  | some i => loc.transitionOffsets.getD i loc.offsetSeconds

def timeExtLocationIsDstAt (loc : TimeLocationM) (seconds : Int) : Bool :=
  match timeExtLastLEIndex seconds loc.transitions with
  | none => loc.initialDst
  | some i => loc.transitionDst.getD i loc.initialDst

def timeExtLocationNameAt (locString : TimeLocationM → Str)
    (loc : TimeLocationM) (seconds : Int) : Str :=
  match timeExtLastLEIndex seconds loc.transitions with
  | none =>
      if loc.initialName ≠ [] then loc.initialName
      else if loc.name ≠ [] then loc.name
      else locString loc
  | some i => loc.transitionNames.getD i []

def timeExtDatetimeZoneOffsetM (loc : TimeLocationM)
    (converted : ResM Int) : Int :=
  match converted with
  | .ok seconds => timeExtLocationOffsetAt loc seconds
  | .err _ => loc.offsetSeconds

def timeExtDatetimeZoneNameM (locString : TimeLocationM → Str)
    (loc : TimeLocationM) (converted : ResM Int) : Str :=
  match converted with
  | .ok seconds => timeExtLocationNameAt locString loc seconds
  | .err _ => locString loc

def timeExtDatetimeIsdstM (loc : TimeLocationM)
    (converted : ResM Int) : Bool :=
  match converted with
  | .ok seconds => timeExtLocationIsDstAt loc seconds
  | .err _ => false

theorem time_ext_location_at_and_datetime_zone_laws
    (loc : TimeLocationM) (locString : TimeLocationM → Str) (seconds : Int) :
    (timeExtLastLEIndex seconds loc.transitions = none →
      timeExtLocationOffsetAt loc seconds = loc.offsetSeconds ∧
      timeExtLocationIsDstAt loc seconds = loc.initialDst ∧
      timeExtLocationNameAt locString loc seconds =
        (if loc.initialName ≠ [] then loc.initialName
         else if loc.name ≠ [] then loc.name else locString loc)) ∧
    (∀ i : Nat, timeExtLastLEIndex seconds loc.transitions = some i →
      timeExtLocationOffsetAt loc seconds =
          loc.transitionOffsets.getD i loc.offsetSeconds ∧
      timeExtLocationIsDstAt loc seconds =
          loc.transitionDst.getD i loc.initialDst ∧
      timeExtLocationNameAt locString loc seconds =
          loc.transitionNames.getD i []) ∧
    (∀ secs : Int,
      timeExtDatetimeZoneOffsetM loc (.ok secs) =
        timeExtLocationOffsetAt loc secs ∧
      timeExtDatetimeZoneNameM locString loc (.ok secs) =
        timeExtLocationNameAt locString loc secs ∧
      timeExtDatetimeIsdstM loc (.ok secs) =
        timeExtLocationIsDstAt loc secs) ∧
    (∀ e : ErrM,
      timeExtDatetimeZoneOffsetM loc (.err e) = loc.offsetSeconds ∧
      timeExtDatetimeZoneNameM locString loc (.err e) = locString loc ∧
      timeExtDatetimeIsdstM loc (.err e) = false) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    refine ⟨?_, ?_, ?_⟩
    · unfold timeExtLocationOffsetAt; rw [h]
    · unfold timeExtLocationIsDstAt; rw [h]
    · unfold timeExtLocationNameAt; rw [h]
  · intro i h
    refine ⟨?_, ?_, ?_⟩
    · unfold timeExtLocationOffsetAt; rw [h]
    · unfold timeExtLocationIsDstAt; rw [h]
    · unfold timeExtLocationNameAt; rw [h]
  · intro secs
    simp [timeExtDatetimeZoneOffsetM, timeExtDatetimeZoneNameM,
      timeExtDatetimeIsdstM]
  · intro e
    simp [timeExtDatetimeZoneOffsetM, timeExtDatetimeZoneNameM,
      timeExtDatetimeIsdstM]

end XDesign.Stdlib.TLSSQLDebugMoreB
