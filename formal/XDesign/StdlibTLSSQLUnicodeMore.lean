/-
  XDesign.StdlibTLSSQLUnicodeMore
  -------------------------------
  Lean 4 core-only (`Init`) contract models for additional pure surfaces of:

    * `stdlib/ext/tls/tls.x`             — version/cipher-suite name
                                            formatting and hex fallbacks, the
                                            static cipher-suite table, signature
                                            scheme tables and key matching,
                                            TLS 1.3 version gating, and 16/24-bit
                                            record-field bounds and roundtrips.
    * `stdlib/ext/database/sql.x`       — isolation-level names and fallback,
                                            nullable value constructors, rows
                                            column/error/empty helpers, and the
                                            built-in driver-name table.
    * `stdlib/ext/database/sqldriver.x` — connection/statement closed guards and
                                            close transitions, column-type
                                            formatting fallbacks, converter
                                            constructor kinds, valuer and no-rows
                                            error helpers, connector fields.
    * `stdlib/core/text/unicode_tables.x` — the 250-entry table-name list and
                                            sequential `find`, range edge cases,
                                            binary-search fuel monotonicity,
                                            `table_contains` classification, and
                                            concrete membership for White_Space,
                                            Join_Control, Bidi_Control, and
                                            Unicode 17 new script tables.

  Complements the existing `StdlibTLS`, `StdlibText2`, and
  `StdlibPlatformNetSync` models; their already-proved laws are not re-proved
  here.  No Mathlib, no placeholders, no kernel bypasses.  Runtime FFI,
  mutable aliasing, signed shift behaviour on negative inputs, and conversion
  error payloads are abstracted as documented in
  `formal/ProofLedgerTLSSQLUnicodeMore.md`.
-/
import Init

namespace XDesign.Stdlib.TLSSQLUnicodeMore

/-! ## Shared string and result helpers -/

/-- X `string` values are modelled as lists of characters. -/
abbrev Str := List Char

/-- Convert a Lean string literal to a character list. -/
def sc (s : String) : Str := s.toList

/-- Signed decimal rendering of an `Int`, matching `string(n)` for our models. -/
def intChars (n : Int) : Str :=
  if n < 0 then '-' :: Nat.toDigits 10 n.natAbs else Nat.toDigits 10 n.toNat

/-- A small two-way result used for driver helpers (`err` carries a message). -/
inductive ResultM (α : Type) where
  | ok (value : α)
  | err (message : Str)
  deriving DecidableEq, Repr

/-! ==========================================================================
    1. `tls.x` — names, tables, scheme matching, version gate, record bounds
    ========================================================================== -/

def hexDigits : Str := sc "0123456789ABCDEF"

def hexNibble (k : Nat) : Char := hexDigits.getD k '0'

/-- Four uppercase hex nibbles of `v`, highest first (`tls_version_name` /
    `tls_cipher_suite_name` fallback loop, `tls.x:343`–`349`, `361`–`367`). -/
def hex4Suffix (v : Nat) : Str :=
  [hexNibble ((v / 4096) % 16), hexNibble ((v / 256) % 16),
   hexNibble ((v / 16) % 16), hexNibble (v % 16)]

def hex4 (v : Nat) : Str := sc "0x" ++ hex4Suffix v

/-- `tls_version_name` (`tls.x:334`–`350`), nonnegative `Nat` version codes. -/
def tlsVersionName (version : Nat) : Str :=
  if version = 769 then sc "TLS 1.0"
  else if version = 770 then sc "TLS 1.1"
  else if version = 771 then sc "TLS 1.2"
  else if version = 772 then sc "TLS 1.3"
  else hex4 version

/-- `tls_cipher_suite_name` (`tls.x:352`–`368`), named suites and hex fallback. -/
def tlsCipherSuiteName (suite : Nat) : Str :=
  if suite = 4865 then sc "TLS_AES_128_GCM_SHA256"
  else if suite = 4867 then sc "TLS_CHACHA20_POLY1305_SHA256"
  else if suite = 49195 then sc "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256"
  else if suite = 49199 then sc "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256"
  else hex4 suite

theorem tlsVersionName_known :
    tlsVersionName 769 = sc "TLS 1.0" ∧
    tlsVersionName 770 = sc "TLS 1.1" ∧
    tlsVersionName 771 = sc "TLS 1.2" ∧
    tlsVersionName 772 = sc "TLS 1.3" := by decide

theorem tlsVersionName_fallback (v : Nat)
    (h769 : v ≠ 769) (h770 : v ≠ 770) (h771 : v ≠ 771) (h772 : v ≠ 772) :
    (tlsVersionName v).length = 6 ∧ (tlsVersionName v).take 2 = sc "0x" := by
  unfold tlsVersionName
  rw [ite_eq_right h769, ite_eq_right h770, ite_eq_right h771, ite_eq_right h772]
  unfold hex4 hex4Suffix
  constructor <;> simp [sc]

theorem tlsCipherSuiteName_known :
    tlsCipherSuiteName 4865 = sc "TLS_AES_128_GCM_SHA256" ∧
    tlsCipherSuiteName 4867 = sc "TLS_CHACHA20_POLY1305_SHA256" ∧
    tlsCipherSuiteName 49195 = sc "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256" ∧
    tlsCipherSuiteName 49199 = sc "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256" := by decide

theorem tlsCipherSuiteName_fallback (suite : Nat)
    (h1 : suite ≠ 4865) (h2 : suite ≠ 4867)
    (h3 : suite ≠ 49195) (h4 : suite ≠ 49199) :
    (tlsCipherSuiteName suite).length = 6 ∧
    (tlsCipherSuiteName suite).take 2 = sc "0x" := by
  unfold tlsCipherSuiteName
  rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3, ite_eq_right h4]
  unfold hex4 hex4Suffix
  constructor <;> simp [sc]

/-- `TlsCipherSuite` rows returned by `tls_cipher_suites`
    (`tls.x:4139`–`4148`) and `tls_insecure_cipher_suites` (`4150`–`4154`). -/
structure TlsCipherSuiteM where
  id : Nat
  name : Str
  insecure : Bool
  supportedVersions : List Nat
  deriving DecidableEq, Repr

def tlsCipherSuitesModel : List TlsCipherSuiteM :=
  [ { id := 4865, name := sc "TLS_AES_128_GCM_SHA256", insecure := false,
      supportedVersions := [772] },
    { id := 4867, name := sc "TLS_CHACHA20_POLY1305_SHA256", insecure := false,
      supportedVersions := [772] } ]

def tlsInsecureCipherSuitesModel : List TlsCipherSuiteM := []

theorem tlsCipherSuites_model :
    tlsCipherSuitesModel.length = 2 ∧
    tlsInsecureCipherSuitesModel = [] ∧
    tlsCipherSuitesModel.map (fun s => s.id) = [4865, 4867] ∧
    tlsCipherSuitesModel.map (fun s => s.name) =
      [sc "TLS_AES_128_GCM_SHA256", sc "TLS_CHACHA20_POLY1305_SHA256"] ∧
    (∀ s ∈ tlsCipherSuitesModel, s.insecure = false ∧ s.supportedVersions = [772]) ∧
    (∀ s ∈ tlsCipherSuitesModel, tlsCipherSuiteName s.id = s.name) := by
  refine ⟨by decide, rfl, by decide, by decide, ?_, ?_⟩
  · intro s hs
    simp [tlsCipherSuitesModel] at hs
    rcases hs with rfl | rfl <;> decide
  · intro s hs
    simp [tlsCipherSuitesModel] at hs
    rcases hs with rfl | rfl <;> decide

def tlsSchemeIsPss (s : Nat) : Bool :=
  decide (s = 0x0804 ∨ s = 0x0805 ∨ s = 0x0806 ∨
    s = 0x0809 ∨ s = 0x080a ∨ s = 0x080b)

def tlsSchemeIsRsaPkcs1 (s : Nat) : Bool :=
  decide (s = 0x0401 ∨ s = 0x0501 ∨ s = 0x0601)

theorem tlsSchemeIsPss_iff (s : Nat) :
    tlsSchemeIsPss s = true ↔
      s = 0x0804 ∨ s = 0x0805 ∨ s = 0x0806 ∨
        s = 0x0809 ∨ s = 0x080a ∨ s = 0x080b := by
  simp [tlsSchemeIsPss]

theorem tlsSchemeIsRsaPkcs1_iff (s : Nat) :
    tlsSchemeIsRsaPkcs1 s = true ↔
      s = 0x0401 ∨ s = 0x0501 ∨ s = 0x0601 := by
  simp [tlsSchemeIsRsaPkcs1]

theorem tlsPssPkcs1_disjoint (s : Nat)
    (hp : tlsSchemeIsPss s = true) : tlsSchemeIsRsaPkcs1 s = false := by
  have hp' := (tlsSchemeIsPss_iff s).mp hp
  rcases hp' with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

/-- `tls_signature_scheme_preferences` (`tls.x:1609`–`1619`). -/
def tlsSchemePrefs : List Nat :=
  [0x0807, 0x0804, 0x0805, 0x0806, 0x0403, 0x0503, 0x0603]

theorem tlsSchemePrefs_model :
    tlsSchemePrefs.length = 7 ∧
    0x0807 ∈ tlsSchemePrefs ∧
    0x0403 ∈ tlsSchemePrefs ∧
    0x0804 ∈ tlsSchemePrefs ∧
    ∀ x ∈ tlsSchemePrefs, tlsSchemeIsRsaPkcs1 x = false := by
  refine ⟨by decide, by decide, by decide, by decide, ?_⟩
  intro x hx
  simp only [tlsSchemePrefs, List.mem_cons, List.not_mem_nil, or_false] at hx
  rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide

/-- `tls_scheme_hash_name` (`tls.x:1629`–`1633`). -/
def tlsSchemeHashName (s : Nat) : Str :=
  if s = 0x0805 ∨ s = 0x0501 ∨ s = 0x0503 ∨ s = 0x080a then sc "SHA-384"
  else if s = 0x0806 ∨ s = 0x0601 ∨ s = 0x0603 ∨ s = 0x080b then sc "SHA-512"
  else sc "SHA-256"

theorem tlsSchemeHashName_cases (s : Nat) :
    (s = 0x0805 ∨ s = 0x0501 ∨ s = 0x0503 ∨ s = 0x080a →
      tlsSchemeHashName s = sc "SHA-384") ∧
    (s = 0x0806 ∨ s = 0x0601 ∨ s = 0x0603 ∨ s = 0x080b →
      tlsSchemeHashName s = sc "SHA-512") ∧
    (¬ (s = 0x0805 ∨ s = 0x0501 ∨ s = 0x0503 ∨ s = 0x080a) →
      ¬ (s = 0x0806 ∨ s = 0x0601 ∨ s = 0x0603 ∨ s = 0x080b) →
      tlsSchemeHashName s = sc "SHA-256") := by
  unfold tlsSchemeHashName
  constructor
  · intro h384
    rw [ite_eq_left h384]
  · constructor
    · intro h512
      have hnot : ¬ (s = 0x0805 ∨ s = 0x0501 ∨ s = 0x0503 ∨ s = 0x080a) := by
        rcases h512 with rfl | rfl | rfl | rfl <;> decide
      rw [ite_eq_right hnot, ite_eq_left h512]
    · intro h1 h2
      rw [ite_eq_right h1, ite_eq_right h2]

/-- `tls_scheme_cert_algorithm` (`tls.x:1635`–`1646`). -/
def tlsSchemeCertAlgorithm (s : Nat) : Str :=
  if s = 0x0804 ∨ s = 0x0805 ∨ s = 0x0806 then sc "RSASSA-PSS"
  else if s = 0x0809 ∨ s = 0x080a ∨ s = 0x080b then sc "RSASSA-PSS-PSS"
  else if s = 0x0807 then sc "Ed25519"
  else if s = 0x0403 ∨ s = 0x0503 ∨ s = 0x0603 then sc "ECDSA"
  else if tlsSchemeIsRsaPkcs1 s = true then sc "RSA-PKCS1"
  else []

theorem tlsSchemeCertAlgorithm_cases :
    tlsSchemeCertAlgorithm 0x0804 = sc "RSASSA-PSS" ∧
    tlsSchemeCertAlgorithm 0x0809 = sc "RSASSA-PSS-PSS" ∧
    tlsSchemeCertAlgorithm 0x0807 = sc "Ed25519" ∧
    tlsSchemeCertAlgorithm 0x0403 = sc "ECDSA" ∧
    tlsSchemeCertAlgorithm 0x0401 = sc "RSA-PKCS1" ∧
    tlsSchemeCertAlgorithm 0x0501 = sc "RSA-PKCS1" ∧
    tlsSchemeCertAlgorithm 0x0000 = [] ∧
    tlsSchemeCertAlgorithm 0x0808 = [] := by decide

/-- Leaf public-key profiles used by `tls_cert_leaf_signature_schemes`
    (`tls.x:1536`–`1553`) and `tls_scheme_matches_key` (`1648`–`1664`). -/
inductive LeafKey where
  | ed25519
  | ecdsaP256
  | ecdsaP384
  | ecdsaP521
  | ecdsaOther
  | rsa
  | rsaPss
  | other
  deriving DecidableEq, Repr

def tlsCertLeafSchemes : LeafKey → List Nat
  | .ed25519 => [0x0807]
  | .ecdsaP256 => [0x0403]
  | .ecdsaP384 => [0x0503]
  | .ecdsaP521 => [0x0603]
  | .ecdsaOther => []
  | .rsa => [0x0401, 0x0501, 0x0601, 0x0804, 0x0805, 0x0806]
  | .rsaPss => []
  | .other => []

theorem tlsCertLeafSchemes_cases :
    tlsCertLeafSchemes .ed25519 = [0x0807] ∧
    tlsCertLeafSchemes .ecdsaP256 = [0x0403] ∧
    tlsCertLeafSchemes .ecdsaP384 = [0x0503] ∧
    tlsCertLeafSchemes .ecdsaP521 = [0x0603] ∧
    tlsCertLeafSchemes .rsa = [0x0401, 0x0501, 0x0601, 0x0804, 0x0805, 0x0806] ∧
    tlsCertLeafSchemes .ecdsaOther = [] ∧
    tlsCertLeafSchemes .rsaPss = [] ∧
    tlsCertLeafSchemes .other = [] := by decide

/-- `tls_scheme_matches_key` (`tls.x:1648`–`1664`) over key profiles. -/
def tlsSchemeMatchesKey (s : Nat) (k : LeafKey) : Bool :=
  if s = 0x0804 ∨ s = 0x0805 ∨ s = 0x0806 then
    decide (k = .rsa ∨ k = .rsaPss)
  else if s = 0x0809 ∨ s = 0x080a ∨ s = 0x080b then
    decide (k = .rsaPss)
  else if tlsSchemeIsRsaPkcs1 s = true then
    decide (k = .rsa)
  else if s = 0x0807 then
    decide (k = .ed25519)
  else if s = 0x0403 then
    decide (k = .ecdsaP256)
  else if s = 0x0503 then
    decide (k = .ecdsaP384)
  else if s = 0x0603 then
    decide (k = .ecdsaP521)
  else false

theorem tlsSchemeMatchesKey_rules :
    tlsSchemeMatchesKey 0x0804 .rsa = true ∧
    tlsSchemeMatchesKey 0x0804 .rsaPss = true ∧
    tlsSchemeMatchesKey 0x0804 .ed25519 = false ∧
    tlsSchemeMatchesKey 0x0809 .rsa = false ∧
    tlsSchemeMatchesKey 0x0809 .rsaPss = true ∧
    tlsSchemeMatchesKey 0x0401 .rsa = true ∧
    tlsSchemeMatchesKey 0x0401 .rsaPss = false ∧
    tlsSchemeMatchesKey 0x0807 .ed25519 = true ∧
    tlsSchemeMatchesKey 0x0807 .ecdsaP256 = false ∧
    tlsSchemeMatchesKey 0x0403 .ecdsaP256 = true ∧
    tlsSchemeMatchesKey 0x0403 .ecdsaP384 = false ∧
    tlsSchemeMatchesKey 0x0503 .ecdsaP384 = true ∧
    tlsSchemeMatchesKey 0x0603 .ecdsaP521 = true ∧
    tlsSchemeMatchesKey 0x0603 .ecdsaP256 = false := by decide

theorem tlsSchemeMatchesKey_unknown (k : LeafKey) :
    tlsSchemeMatchesKey 0x0101 k = false := by
  cases k <;> decide

/-- `tls_config_version_allows_tls13` (`tls.x:518`–`522`). -/
def tlsConfigVersionAllowsTls13 (minV maxV : Nat) : Bool :=
  if minV > 772 then false
  else if maxV ≠ 0 ∧ maxV < 772 then false
  else true

theorem tlsConfigVersionAllowsTls13_iff (minV maxV : Nat) :
    tlsConfigVersionAllowsTls13 minV maxV = true ↔
      minV ≤ 772 ∧ (maxV = 0 ∨ 772 ≤ maxV) := by
  unfold tlsConfigVersionAllowsTls13
  by_cases h1 : minV > 772
  · rw [ite_eq_left h1]
    constructor
    · intro h; exact absurd h (by decide)
    · intro h; omega
  · rw [ite_eq_right h1]
    by_cases h2 : maxV ≠ 0 ∧ maxV < 772
    · rw [ite_eq_left h2]
      constructor
      · intro h; exact absurd h (by decide)
      · intro h; omega
    · rw [ite_eq_right h2]
      constructor
      · intro _
        refine ⟨by omega, ?_⟩
        by_cases hm : maxV = 0
        · exact Or.inl hm
        · right
          have hnot : ¬ maxV < 772 := by
            intro hlt
            exact h2 ⟨hm, hlt⟩
          omega
      · intro _; rfl

/-- `tls_u16` (`tls.x:310`–`314`): two masked bytes combined big-endian. -/
def tlsU16 (hi lo : Nat) : Nat := (hi % 256) * 256 + (lo % 256)

/-- `tls_u24` (`tls.x:316`–`321`): three masked bytes combined big-endian. -/
def tlsU24 (a b c : Nat) : Nat :=
  (a % 256) * 65536 + (b % 256) * 256 + (c % 256)

theorem tlsU16_lt_65536 (hi lo : Nat) : tlsU16 hi lo < 65536 := by
  unfold tlsU16
  have h1 : hi % 256 < 256 := Nat.mod_lt hi (by decide : 0 < 256)
  have h2 : lo % 256 < 256 := Nat.mod_lt lo (by decide : 0 < 256)
  omega

theorem tlsU16_roundtrip (v : Nat) (hv : v < 65536) :
    tlsU16 (v / 256) (v % 256) = v := by
  unfold tlsU16
  have hdivlt : v / 256 < 256 := by
    have hdm := Nat.div_add_mod v 256
    have hmod := Nat.mod_lt v (by decide : 0 < 256)
    omega
  rw [Nat.mod_eq_of_lt hdivlt, Nat.mod_eq_of_lt (Nat.mod_lt v (by decide : 0 < 256))]
  have hdm := Nat.div_add_mod v 256
  omega

theorem tlsU24_lt_16777216 (a b c : Nat) : tlsU24 a b c < 16777216 := by
  unfold tlsU24
  have h1 : a % 256 < 256 := Nat.mod_lt a (by decide : 0 < 256)
  have h2 : b % 256 < 256 := Nat.mod_lt b (by decide : 0 < 256)
  have h3 : c % 256 < 256 := Nat.mod_lt c (by decide : 0 < 256)
  omega

/-! ==========================================================================
    2. `sql.x` — isolation names, nullable values, rows and driver names
    ========================================================================== -/

inductive SqlV where
  | null
  | int (n : Int)
  | float (f : Int)
  | text (s : Str)
  | bytes (b : Str)
  | boolean (b : Bool)
  deriving DecidableEq, Repr

/-- `sql_isolation_level_string` (`sql.x:1718`–`1728`). -/
def sqlIsolationLevelString (level : Int) : Str :=
  if level = 0 then sc "Default"
  else if level = 1 then sc "Read Uncommitted"
  else if level = 2 then sc "Read Committed"
  else if level = 3 then sc "Write Committed"
  else if level = 4 then sc "Repeatable Read"
  else if level = 5 then sc "Snapshot"
  else if level = 6 then sc "Serializable"
  else if level = 7 then sc "Linearizable"
  else sc "IsolationLevel(" ++ intChars level ++ sc ")"

theorem sqlIsolationLevelString_known :
    sqlIsolationLevelString 0 = sc "Default" ∧
    sqlIsolationLevelString 1 = sc "Read Uncommitted" ∧
    sqlIsolationLevelString 2 = sc "Read Committed" ∧
    sqlIsolationLevelString 3 = sc "Write Committed" ∧
    sqlIsolationLevelString 4 = sc "Repeatable Read" ∧
    sqlIsolationLevelString 5 = sc "Snapshot" ∧
    sqlIsolationLevelString 6 = sc "Serializable" ∧
    sqlIsolationLevelString 7 = sc "Linearizable" := by decide

theorem sqlIsolationLevelString_fallback (level : Int)
    (h0 : level ≠ 0) (h1 : level ≠ 1) (h2 : level ≠ 2) (h3 : level ≠ 3)
    (h4 : level ≠ 4) (h5 : level ≠ 5) (h6 : level ≠ 6) (h7 : level ≠ 7) :
    sqlIsolationLevelString level =
      sc "IsolationLevel(" ++ intChars level ++ sc ")" := by
  unfold sqlIsolationLevelString
  rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2, ite_eq_right h3,
      ite_eq_right h4, ite_eq_right h5, ite_eq_right h6, ite_eq_right h7]

/-- The `*_value` accessors of the nullable SQL wrappers (`sql.x:295`–`298`,
    `315`–`318`, `336`–`339`, `353`–`356`, `1756`–`1759`, `1787`–`1790`,
    `1818`–`1821`, `1835`–`1838`): valid values yield their typed payload,
    invalid values yield `null`.  Byte/int16/int32/int64 share the `int`
    constructor. -/
def sqlNullStringValue (s : Str) (valid : Bool) : SqlV :=
  if valid then .text s else .null

def sqlNullIntValue (n : Int) (valid : Bool) : SqlV :=
  if valid then .int n else .null

def sqlNullFloatValue (f : Int) (valid : Bool) : SqlV :=
  if valid then .float f else .null

def sqlNullBoolValue (b : Bool) (valid : Bool) : SqlV :=
  if valid then .boolean b else .null

def sqlNullTimeValue (s : Str) (valid : Bool) : SqlV :=
  if valid then .text s else .null

theorem sql_null_value_valid_cases :
    sqlNullStringValue (sc "abc") true = .text (sc "abc") ∧
    sqlNullIntValue 42 true = .int 42 ∧
    sqlNullFloatValue 7 true = .float 7 ∧
    sqlNullBoolValue true true = .boolean true ∧
    sqlNullTimeValue (sc "2026-01-01") true = .text (sc "2026-01-01") := by decide

theorem sql_null_value_invalid_cases :
    sqlNullStringValue (sc "abc") false = .null ∧
    sqlNullIntValue 42 false = .null ∧
    sqlNullFloatValue 7 false = .null ∧
    sqlNullBoolValue true false = .null ∧
    sqlNullTimeValue (sc "2026-01-01") false = .null := by decide

/-- `SqlRows` fields relevant to `sql_rows_columns` (`sql.x:394`–`399`),
    `sql_rows_err` (`424`–`429`), and `sql_empty_rows` (`1499`–`1504`). -/
structure SqlRowsModel where
  columns : List Str
  data : List (List SqlV)
  cursor : Nat
  closed : Bool
  hasError : Bool
  errorMessage : Str
  rowsAffected : Int
  deriving DecidableEq, Repr

def sqlEmptyRowsModel : SqlRowsModel :=
  { columns := [], data := [], cursor := 0, closed := false,
    hasError := true, errorMessage := sc "sql: no rows in result set",
    rowsAffected := 0 }

def sqlRowsColumnsResult (r : SqlRowsModel) : Option (List Str) :=
  if r.hasError then none else some r.columns

def sqlRowsErrOption (r : SqlRowsModel) : Option Str :=
  if r.hasError then some r.errorMessage else none

theorem sql_rows_headers_iff (r : SqlRowsModel) :
    (sqlRowsColumnsResult r = none ↔ r.hasError = true) ∧
    (sqlRowsErrOption r = some r.errorMessage ↔ r.hasError = true) := by
  constructor
  · unfold sqlRowsColumnsResult
    by_cases h : r.hasError = true
    · rw [ite_eq_left h]; simp [h]
    · rw [ite_eq_right h]
      have hf : r.hasError = false := by
        cases hr : r.hasError with
        | false => rfl
        | true => exact absurd hr h
      rw [hf]
      simp
  · unfold sqlRowsErrOption
    by_cases h : r.hasError = true
    · rw [ite_eq_left h]; simp [h]
    · rw [ite_eq_right h]
      have hf : r.hasError = false := by
        cases hr : r.hasError with
        | false => rfl
        | true => exact absurd hr h
      rw [hf]
      simp

theorem sql_empty_rows_model :
    sqlEmptyRowsModel.columns = [] ∧
    sqlEmptyRowsModel.data = [] ∧
    sqlEmptyRowsModel.cursor = 0 ∧
    sqlEmptyRowsModel.closed = false ∧
    sqlEmptyRowsModel.hasError = true ∧
    sqlEmptyRowsModel.errorMessage = sc "sql: no rows in result set" ∧
    sqlEmptyRowsModel.rowsAffected = 0 ∧
    sqlRowsColumnsResult sqlEmptyRowsModel = none ∧
    sqlRowsErrOption sqlEmptyRowsModel = some (sc "sql: no rows in result set") := by
  decide

/-- `SqlRow` error fields for `sql_row_err` (`sql.x:445`–`452`). -/
structure SqlRowModel where
  hasError : Bool
  errorMessage : Str
  deriving DecidableEq, Repr

def sqlRowErrOption (r : SqlRowModel) : Option Str :=
  if r.hasError then some r.errorMessage else none

theorem sql_row_err_option_iff (r : SqlRowModel) :
    sqlRowErrOption r = some r.errorMessage ↔ r.hasError = true := by
  unfold sqlRowErrOption
  by_cases h : r.hasError = true
  · rw [ite_eq_left h]; simp [h]
  · rw [ite_eq_right h]
    have hf : r.hasError = false := by
      cases hr : r.hasError with
      | false => rfl
      | true => exact absurd hr h
    rw [hf]
    simp

/-- `sql_db_drivers` (`sql.x:1844`–`1855`) and the `sql_drivers` alias
    (`1840`–`1842`): registered names followed by the three built-ins. -/
def sqlDbDriversModel (registered : List Str) : List Str :=
  registered ++ [sc "mem", sc "memory", sc "sqlite-mem"]

theorem sqlDbDrivers_model (registered : List Str) :
    (sqlDbDriversModel registered).length = registered.length + 3 ∧
    (sqlDbDriversModel registered).take registered.length = registered ∧
    sc "mem" ∈ sqlDbDriversModel registered ∧
    sc "memory" ∈ sqlDbDriversModel registered ∧
    sc "sqlite-mem" ∈ sqlDbDriversModel registered := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · simp [sqlDbDriversModel]
  · simp [sqlDbDriversModel]
  · simp [sqlDbDriversModel]
  · simp [sqlDbDriversModel]
  · simp [sqlDbDriversModel]

/-! ==========================================================================
    3. `sqldriver.x` — state guards, column-type fallbacks, converters
    ========================================================================== -/

def sqldriverConnValid (closed : Bool) : Bool := !closed

theorem sqldriver_conn_valid_iff (closed : Bool) :
    sqldriverConnValid closed = true ↔ closed = false := by
  cases closed <;> decide

structure DriverConnM where
  closed : Bool
  deriving DecidableEq, Repr

structure DriverStmtM where
  closed : Bool
  deriving DecidableEq, Repr

def sqldriverConnClose (_c : DriverConnM) : ResultM Unit × DriverConnM :=
  (.ok (), { closed := true })

def sqldriverStmtClose (_s : DriverStmtM) : ResultM Unit × DriverStmtM :=
  (.ok (), { closed := true })

theorem sqldriver_close_setters (c : DriverConnM) (s : DriverStmtM) :
    (sqldriverConnClose c).1 = .ok () ∧
    (sqldriverConnClose c).2.closed = true ∧
    (sqldriverConnClose (sqldriverConnClose c).2).2.closed = true ∧
    (sqldriverStmtClose s).1 = .ok () ∧
    (sqldriverStmtClose s).2.closed = true := by
  simp [sqldriverConnClose, sqldriverStmtClose]

def sqldriverStmtCheck (closed : Bool) : ResultM Unit :=
  if closed then .err (sc "driver: statement is closed") else .ok ()

theorem sqldriver_stmt_check_cases (closed : Bool) :
    (closed = true → sqldriverStmtCheck closed =
      .err (sc "driver: statement is closed")) ∧
    (closed = false → sqldriverStmtCheck closed = .ok ()) := by
  constructor
  · intro h; subst h; rfl
  · intro h; subst h; rfl

/-- Column-type projection used by the five `sqldriver_rows_column_type_*`
    helpers (`sqldriver.x:488`–`526`). -/
structure SqlColumnTypeRec where
  scanType : Str
  databaseTypeName : Str
  length : Option Int
  nullable : Option Bool
  decimalSize : Option (Int × Int)
  deriving DecidableEq, Repr

def colAt (types : List SqlColumnTypeRec) (index : Int) :
    Option SqlColumnTypeRec :=
  if 0 ≤ index ∧ index < (types.length : Int) then
    types[index.toNat]?
  else none

def sqldriverColScanType (types : List SqlColumnTypeRec) (index : Int) : Str :=
  match colAt types index with
  | some c => c.scanType
  | none => sc "any"

def sqldriverColDatabaseType (types : List SqlColumnTypeRec) (index : Int) : Str :=
  match colAt types index with
  | some c => c.databaseTypeName
  | none => []

def sqldriverColLength (types : List SqlColumnTypeRec) (index : Int) : Option Int :=
  match colAt types index with
  | some c => c.length
  | none => none

def sqldriverColNullable (types : List SqlColumnTypeRec) (index : Int) : Option Bool :=
  match colAt types index with
  | some c => c.nullable
  | none => none

def sqldriverColPrecisionScale (types : List SqlColumnTypeRec) (index : Int) :
    Option (Int × Int) :=
  match colAt types index with
  | some c => c.decimalSize
  | none => none

theorem sqldriver_column_type_out_of_range (types : List SqlColumnTypeRec) (index : Int)
    (h : index < 0 ∨ (types.length : Int) ≤ index) :
    sqldriverColScanType types index = sc "any" ∧
    sqldriverColDatabaseType types index = [] ∧
    sqldriverColLength types index = none ∧
    sqldriverColNullable types index = none ∧
    sqldriverColPrecisionScale types index = none := by
  have hc : colAt types index = none := by
    unfold colAt
    have hguard : ¬ (0 ≤ index ∧ index < (types.length : Int)) := by omega
    rw [ite_eq_right hguard]
  unfold sqldriverColScanType sqldriverColDatabaseType sqldriverColLength
    sqldriverColNullable sqldriverColPrecisionScale
  rw [hc]
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

theorem sqldriver_column_type_in_range (types : List SqlColumnTypeRec) (index : Int)
    (c : SqlColumnTypeRec)
    (h0 : 0 ≤ index) (hlt : index < (types.length : Int))
    (hget : types[index.toNat]? = some c) :
    sqldriverColScanType types index = c.scanType ∧
    sqldriverColDatabaseType types index = c.databaseTypeName ∧
    sqldriverColLength types index = c.length ∧
    sqldriverColNullable types index = c.nullable ∧
    sqldriverColPrecisionScale types index = c.decimalSize := by
  have hguard : 0 ≤ index ∧ index < (types.length : Int) := ⟨h0, hlt⟩
  unfold sqldriverColScanType sqldriverColDatabaseType sqldriverColLength
    sqldriverColNullable sqldriverColPrecisionScale colAt
  rw [ite_eq_left hguard]
  rw [hget]
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- `DriverConverter` kind values produced by
    `sqldriver_bool_converter` (`532`), `sqldriver_int32_converter` (`536`),
    `sqldriver_string_converter` (`540`), `sqldriver_default_parameter_converter`
    (`544`) and `sqldriver_rows_column_converter` (`528`). -/
structure DriverConverterM where
  kind : Nat
  deriving DecidableEq, Repr

def sqldriverBoolConverter : DriverConverterM := { kind := 1 }
def sqldriverInt32Converter : DriverConverterM := { kind := 2 }
def sqldriverStringConverter : DriverConverterM := { kind := 3 }
def sqldriverDefaultParameterConverter : DriverConverterM := { kind := 0 }
def sqldriverRowsColumnConverter : DriverConverterM := { kind := 0 }

theorem sqldriver_converter_function_kinds :
    sqldriverBoolConverter.kind = 1 ∧
    sqldriverInt32Converter.kind = 2 ∧
    sqldriverStringConverter.kind = 3 ∧
    sqldriverDefaultParameterConverter.kind = 0 ∧
    sqldriverRowsColumnConverter = sqldriverDefaultParameterConverter := by
  decide

def sqldriverValuerValue (v : SqlV) : ResultM SqlV := .ok v

theorem sqldriver_valuer_value_ok (v : SqlV) :
    sqldriverValuerValue v = .ok v := rfl

/-- No-rows return shape and terminal errors (`sqldriver.x:216`–`230`,
    `484`–`486`). -/
structure DriverNoRowsM where
  marker : Int
  deriving DecidableEq, Repr

def sqldriverResultNoRows : DriverNoRowsM := { marker := 0 }

def sqldriverNoRowsLastInsertId : ResultM Int :=
  .err (sc "driver: no rows returned")

def sqldriverNoRowsRowsAffected : ResultM Int :=
  .err (sc "driver: no rows returned")

def sqldriverRowsNextResultSet : ResultM Unit :=
  .err (sc "driver: no next result set")

theorem sqldriver_no_rows_error_helpers :
    sqldriverResultNoRows.marker = 0 ∧
    sqldriverNoRowsLastInsertId = .err (sc "driver: no rows returned") ∧
    sqldriverNoRowsRowsAffected = .err (sc "driver: no rows returned") ∧
    sqldriverRowsNextResultSet = .err (sc "driver: no next result set") := by
  decide

/-- Connector record returned by `sqldriver_driver_open_connector`
    (`sqldriver.x:247`–`249`) and its `sqldriver_connector_driver` accessor
    (`255`–`257`). -/
structure DriverConnectorM where
  driverName : Str
  dsn : Str
  deriving DecidableEq, Repr

def sqldriverOpenConnector (name : Str) : ResultM DriverConnectorM :=
  .ok { driverName := sc "mem", dsn := name }

def sqldriverConnectorDriver (c : DriverConnectorM) : Str := c.driverName

theorem sqldriver_open_connector_fields (name : Str) :
    sqldriverOpenConnector name =
      .ok { driverName := sc "mem", dsn := name } ∧
    sqldriverConnectorDriver { driverName := sc "mem", dsn := name } =
      sc "mem" ∧
    ({ driverName := sc "mem", dsn := name } : DriverConnectorM).dsn = name := by
  exact ⟨rfl, rfl, rfl⟩

/-! ==========================================================================
    4. `unicode_tables.x` — names/find, range edges, search, classification
    ========================================================================== -/

/-- The exact 250 names returned by `unicode_tables_names`
    (`unicode_tables.x:3372`–`3407`). -/
def uniTableNames : List String := [
  "ASCII_Hex_Digit", "Adlam", "Ahom", "Anatolian_Hieroglyphs", "Arabic", "Armenian", "Avestan", "Balinese",
  "Bamum", "Bassa_Vah", "Batak", "Bengali", "Beria_Erfe", "Bhaiksuki", "Bidi_Control", "Bopomofo",
  "Brahmi", "Braille", "Buginese", "Buhid", "C", "Canadian_Aboriginal", "Carian", "Caucasian_Albanian",
  "Cc", "Cf", "Chakma", "Cham", "Cherokee", "Chorasmian", "Cn", "Co",
  "Common", "Coptic", "Cs", "Cuneiform", "Cypriot", "Cypro_Minoan", "Cyrillic", "Dash",
  "Deprecated", "Deseret", "Devanagari", "Diacritic", "Dives_Akuru", "Dogra", "Duployan", "Egyptian_Hieroglyphs",
  "Elbasan", "Elymaic", "Ethiopic", "Extender", "Garay", "Georgian", "Glagolitic", "Gothic",
  "Grantha", "Greek", "Gujarati", "Gunjala_Gondi", "Gurmukhi", "Gurung_Khema", "Han", "Hangul",
  "Hanifi_Rohingya", "Hanunoo", "Hatran", "Hebrew", "Hex_Digit", "Hiragana", "Hyphen", "IDS_Binary_Operator",
  "IDS_Trinary_Operator", "IDS_Unary_Operator", "ID_Compat_Math_Continue", "ID_Compat_Math_Start", "Ideographic", "Imperial_Aramaic", "Inherited", "Inscriptional_Pahlavi",
  "Inscriptional_Parthian", "Javanese", "Join_Control", "Kaithi", "Kannada", "Katakana", "Kawi", "Kayah_Li",
  "Kharoshthi", "Khitan_Small_Script", "Khmer", "Khojki", "Khudawadi", "Kirat_Rai", "L", "LC",
  "Lao", "Latin", "Lepcha", "Limbu", "Linear_A", "Linear_B", "Lisu", "Ll",
  "Lm", "Lo", "Logical_Order_Exception", "Lt", "Lu", "Lycian", "Lydian", "M",
  "Mahajani", "Makasar", "Malayalam", "Mandaic", "Manichaean", "Marchen", "Masaram_Gondi", "Mc",
  "Me", "Medefaidrin", "Meetei_Mayek", "Mende_Kikakui", "Meroitic_Cursive", "Meroitic_Hieroglyphs", "Miao", "Mn",
  "Modi", "Modifier_Combining_Mark", "Mongolian", "Mro", "Multani", "Myanmar", "N", "Nabataean",
  "Nag_Mundari", "Nandinagari", "Nd", "New_Tai_Lue", "Newa", "Nko", "Nl", "No",
  "Noncharacter_Code_Point", "Nushu", "Nyiakeng_Puachue_Hmong", "Ogham", "Ol_Chiki", "Ol_Onal", "Old_Hungarian", "Old_Italic",
  "Old_North_Arabian", "Old_Permic", "Old_Persian", "Old_Sogdian", "Old_South_Arabian", "Old_Turkic", "Old_Uyghur", "Oriya",
  "Osage", "Osmanya", "Other_Alphabetic", "Other_Default_Ignorable_Code_Point", "Other_Grapheme_Extend", "Other_ID_Continue", "Other_ID_Start", "Other_Lowercase",
  "Other_Math", "Other_Uppercase", "P", "Pahawh_Hmong", "Palmyrene", "Pattern_Syntax", "Pattern_White_Space", "Pau_Cin_Hau",
  "Pc", "Pd", "Pe", "Pf", "Phags_Pa", "Phoenician", "Pi", "Po",
  "Prepended_Concatenation_Mark", "Ps", "Psalter_Pahlavi", "Quotation_Mark", "Radical", "Regional_Indicator", "Rejang", "Runic",
  "S", "Samaritan", "Saurashtra", "Sc", "Sentence_Terminal", "Sharada", "Shavian", "Siddham",
  "Sidetic", "SignWriting", "Sinhala", "Sk", "Sm", "So", "Soft_Dotted", "Sogdian",
  "Sora_Sompeng", "Soyombo", "Sundanese", "Sunuwar", "Syloti_Nagri", "Syriac", "Tagalog", "Tagbanwa",
  "Tai_Le", "Tai_Tham", "Tai_Viet", "Tai_Yo", "Takri", "Tamil", "Tangsa", "Tangut",
  "Telugu", "Terminal_Punctuation", "Thaana", "Thai", "Tibetan", "Tifinagh", "Tirhuta", "Todhri",
  "Tolong_Siki", "Toto", "Tulu_Tigalari", "Ugaritic", "Unified_Ideograph", "Vai", "Variation_Selector", "Vithkuqi",
  "Wancho", "Warang_Citi", "White_Space", "Yezidi", "Yi", "Z", "Zanabazar_Square", "Zl",
  "Zp", "Zs",
]

set_option maxRecDepth 10000 in
theorem uniTableNames_length : uniTableNames.length = 250 := rfl

set_option maxRecDepth 10000 in
theorem uniTableNames_mem_selected :
    "ASCII_Hex_Digit" ∈ uniTableNames ∧
    "Bidi_Control" ∈ uniTableNames ∧
    "Join_Control" ∈ uniTableNames ∧
    "White_Space" ∈ uniTableNames ∧
    "Zs" ∈ uniTableNames ∧
    "Beria_Erfe" ∈ uniTableNames ∧
    "Dives_Akuru" ∈ uniTableNames ∧
    "Garay" ∈ uniTableNames ∧
    "Gurung_Khema" ∈ uniTableNames ∧
    "Kirat_Rai" ∈ uniTableNames ∧
    "Ol_Onal" ∈ uniTableNames ∧
    "Sidetic" ∈ uniTableNames ∧
    "Sunuwar" ∈ uniTableNames ∧
    "Tai_Yo" ∈ uniTableNames ∧
    "Todhri" ∈ uniTableNames ∧
    "Tolong_Siki" ∈ uniTableNames ∧
    "Tulu_Tigalari" ∈ uniTableNames := by
  exact ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide⟩

structure UniRange where
  lo : Nat
  hi : Nat
  stride : Nat
  deriving DecidableEq, Repr

structure UniTable where
  name : String
  latinOffset : Nat
  r16 : List UniRange
  r32 : List UniRange
  deriving DecidableEq, Repr

/-- `unicode_tables_range_contains` (`unicode_tables.x:3663`–`3671`). -/
def uniRangeContains (r : UniRange) (code : Nat) : Bool :=
  if code < r.lo ∨ r.hi < code then false
  else if r.stride = 1 then true
  else (code - r.lo) % r.stride = 0

def uniListRangeAt (ranges : List UniRange) (i : Nat) : UniRange :=
  ranges.getD i { lo := 0, hi := 0, stride := 1 }

/-- Shared binary search of `unicode_tables_is16` / `unicode_tables_is32`
    (`unicode_tables.x:3673`–`3705`). -/
def uniSearchFuel (get : Nat → UniRange) (code : Nat) : Nat → Nat → Nat → Bool
  | 0, _, _ => false
  | fuel + 1, low, high =>
      if low < high then
        let mid := low + (high - low) / 2
        let r := get mid
        if code < r.lo then uniSearchFuel get code fuel low mid
        else if code > r.hi then uniSearchFuel get code fuel (mid + 1) high
        else uniRangeContains r code
      else false

def uniSearch (get : Nat → UniRange) (n : Nat) (code : Nat) : Bool :=
  uniSearchFuel get code (n + 1) 0 n

def uniIs16 (ranges : List UniRange) (code : Nat) : Bool :=
  uniSearch (uniListRangeAt ranges) ranges.length code

def uniIs32 (ranges : List UniRange) (code : Nat) : Bool :=
  uniSearch (uniListRangeAt ranges) ranges.length code

/-- `unicode_tables_table_contains` (`unicode_tables.x:3707`–`3718`). -/
def uniTableContains (t : UniTable) (code : Int) : Bool :=
  if code < 0 ∨ code > 1114111 then false
  else if code ≤ 65535 then uniIs16 t.r16 code.toNat || uniIs32 t.r32 code.toNat
  else uniIs32 t.r32 code.toNat

/-- `unicode_tables_find` (`unicode_tables.x:3409`–`3661`) as a sequential
    branch-chain over an ordered `(name, table)` registry. -/
def uniFind : List (String × UniTable) → String → Option UniTable
  | [], _ => none
  | (k, t) :: rest, name => if name = k then some t else uniFind rest name

theorem uniFind_none_iff : ∀ (entries : List (String × UniTable)) (name : String),
    uniFind entries name = none ↔ ∀ k t, (k, t) ∈ entries → k ≠ name
  | [], name => by simp [uniFind]
  | (k, t) :: rest, name => by
      have hstep : uniFind ((k, t) :: rest) name =
          (if name = k then some t else uniFind rest name) := rfl
      rw [hstep]
      by_cases h : name = k
      · rw [ite_eq_left h]
        constructor
        · intro hnone; cases hnone
        · intro hall
          exact absurd h.symm (hall k t (by simp))
      · rw [ite_eq_right h]
        constructor
        · intro hnone k' t' hm
          rcases List.mem_cons.mp hm with heq | hrest
          · have hk' : k' = k := congrArg Prod.fst heq
            subst hk'
            intro hkn
            exact h hkn.symm
          · exact (uniFind_none_iff rest name).mp hnone k' t' hrest
        · intro hall
          apply (uniFind_none_iff rest name).mpr
          intro k' t' hrest
          exact hall k' t' (List.mem_cons_of_mem _ hrest)

theorem uniFind_some_mem : ∀ (entries : List (String × UniTable)) (name : String) (t : UniTable),
    uniFind entries name = some t → ∃ k, (k, t) ∈ entries ∧ name = k
  | [], name, t, h => by simp [uniFind] at h
  | (k, t0) :: rest, name, t, h => by
      have hstep : uniFind ((k, t0) :: rest) name =
          (if name = k then some t0 else uniFind rest name) := rfl
      rw [hstep] at h
      by_cases hk : name = k
      · rw [ite_eq_left hk] at h
        have ht : t0 = t := by injection h
        subst ht
        exact ⟨k, by simp, hk⟩
      · rw [ite_eq_right hk] at h
        obtain ⟨k', hm, hnk⟩ := uniFind_some_mem rest name t h
        exact ⟨k', List.mem_cons_of_mem _ hm, hnk⟩

theorem uniFind_some_of_unique (entries : List (String × UniTable))
    (name : String) (t : UniTable)
    (hmem : (name, t) ∈ entries)
    (huniq : ∀ t', (name, t') ∈ entries → t' = t) :
    uniFind entries name = some t := by
  cases hfind : uniFind entries name with
  | none =>
      have := (uniFind_none_iff entries name).mp hfind name t hmem
      exact absurd rfl this
  | some t' =>
      obtain ⟨k, hm, hnk⟩ := uniFind_some_mem entries name t' hfind
      have hmem' : (name, t') ∈ entries := by
        rw [← hnk] at hm
        exact hm
      have ht : t' = t := huniq t' hmem'
      rw [ht]

theorem uniFind_some_name (entries : List (String × UniTable))
    (name : String) (t : UniTable)
    (hinv : ∀ k u, (k, u) ∈ entries → u.name = k)
    (h : uniFind entries name = some t) : t.name = name := by
  obtain ⟨k, hm, hnk⟩ := uniFind_some_mem entries name t h
  have hname := hinv k t hm
  rw [hname, hnk]

theorem uniRangeContains_singleton_iff (lo stride code : Nat) :
    uniRangeContains { lo := lo, hi := lo, stride := stride } code = true ↔
      code = lo := by
  unfold uniRangeContains
  by_cases hout : code < lo ∨ lo < code
  · rw [ite_eq_left hout]
    simp
    omega
  · rw [ite_eq_right hout]
    have hcode : code = lo := by omega
    subst hcode
    by_cases hs : stride = 1
    · rw [ite_eq_left hs]; simp
    · rw [ite_eq_right hs]; simp

theorem uniRangeContains_empty (r : UniRange) (code : Nat) (h : r.hi < r.lo) :
    uniRangeContains r code = false := by
  unfold uniRangeContains
  have hcond : code < r.lo ∨ r.hi < code := by omega
  rw [ite_eq_left hcond]

theorem uniSearchFuel_mono (get : Nat → UniRange) (code : Nat) :
    ∀ (f g : Nat), f ≤ g → ∀ (low high : Nat),
      uniSearchFuel get code f low high = true →
      uniSearchFuel get code g low high = true := by
  intro f
  induction f with
  | zero =>
      intro g _ low high h
      simp [uniSearchFuel] at h
  | succ f ih =>
      intro g hfg low high h
      cases g with
      | zero => omega
      | succ g =>
          have hfg' : f ≤ g := by omega
          unfold uniSearchFuel at h ⊢
          by_cases hlt : low < high
          · rw [ite_eq_left hlt] at h
            rw [ite_eq_left hlt]
            by_cases h1 : code < (get (low + (high - low) / 2)).lo
            · rw [ite_eq_left h1] at h
              rw [ite_eq_left h1]
              exact ih g hfg' low (low + (high - low) / 2) h
            · rw [ite_eq_right h1] at h
              rw [ite_eq_right h1]
              by_cases h2 : code > (get (low + (high - low) / 2)).hi
              · rw [ite_eq_left h2] at h
                rw [ite_eq_left h2]
                exact ih g hfg' (low + (high - low) / 2 + 1) high h
              · rw [ite_eq_right h2] at h
                rw [ite_eq_right h2]
                exact h
          · rw [ite_eq_right hlt] at h
            cases h

theorem uniTableContains_iff (t : UniTable) (code : Int)
    (h0 : 0 ≤ code) (hmax : code ≤ 1114111) :
    uniTableContains t code = true ↔
      (code ≤ 65535 ∧
        (uniIs16 t.r16 code.toNat = true ∨ uniIs32 t.r32 code.toNat = true)) ∨
      (65535 < code ∧ uniIs32 t.r32 code.toNat = true) := by
  unfold uniTableContains
  have hnot : ¬ (code < 0 ∨ 1114111 < code) := by omega
  rw [ite_eq_right hnot]
  by_cases hlow : code ≤ 65535
  · rw [ite_eq_left hlow]
    rw [Bool.or_eq_true]
    constructor
    · intro h
      left
      exact ⟨hlow, h⟩
    · intro h
      rcases h with h | h
      · exact h.2
      · omega
  · rw [ite_eq_right hlow]
    constructor
    · intro h
      right
      exact ⟨by omega, h⟩
    · intro h
      rcases h with h | h
      · omega
      · exact h.2

/-- `unicode_tables_ascii_hex_digit` (`unicode_tables.x:33`–`40`). -/
def uniAsciiHexTable : UniTable :=
  { name := "ASCII_Hex_Digit", latinOffset := 3,
    r16 := [ { lo := 48, hi := 57, stride := 1 },
             { lo := 65, hi := 70, stride := 1 },
             { lo := 97, hi := 102, stride := 1 } ],
    r32 := [] }

/-- `unicode_tables_white_space` (`unicode_tables.x:3299`–`3307`). -/
def uniWhiteSpaceTable : UniTable :=
  { name := "White_Space", latinOffset := 2,
    r16 := [ { lo := 9, hi := 13, stride := 1 },
             { lo := 32, hi := 133, stride := 101 },
             { lo := 160, hi := 5760, stride := 5600 },
             { lo := 8192, hi := 8202, stride := 1 },
             { lo := 8232, hi := 8233, stride := 1 },
             { lo := 8239, hi := 8287, stride := 48 },
             { lo := 12288, hi := 12288, stride := 1 } ],
    r32 := [] }

/-- `unicode_tables_join_control` (`unicode_tables.x:1104`–`1111`). -/
def uniJoinControlTable : UniTable :=
  { name := "Join_Control", latinOffset := 0,
    r16 := [ { lo := 8204, hi := 8205, stride := 1 } ], r32 := [] }

/-- `unicode_tables_bidi_control` (`unicode_tables.x:169`–`176`). -/
def uniBidiControlTable : UniTable :=
  { name := "Bidi_Control", latinOffset := 0,
    r16 := [ { lo := 1564, hi := 8206, stride := 6642 },
             { lo := 8207, hi := 8234, stride := 27 },
             { lo := 8235, hi := 8238, stride := 1 },
             { lo := 8294, hi := 8297, stride := 1 } ],
    r32 := [] }

/-- `unicode_tables_gurung_khema` (`unicode_tables.x:897`–`904`). -/
def uniGurungKhemaTable : UniTable :=
  { name := "Gurung_Khema", latinOffset := 0, r16 := [],
    r32 := [ { lo := 90368, hi := 90425, stride := 1 } ] }

/-- `unicode_tables_kirat_rai` (`unicode_tables.x:1209`–`1216`). -/
def uniKiratRaiTable : UniTable :=
  { name := "Kirat_Rai", latinOffset := 0, r16 := [],
    r32 := [ { lo := 93504, hi := 93561, stride := 1 } ] }

/-- `unicode_tables_sidetic` (`unicode_tables.x:2843`–`2850`). -/
def uniSideticTable : UniTable :=
  { name := "Sidetic", latinOffset := 0, r16 := [],
    r32 := [ { lo := 67904, hi := 67929, stride := 1 } ] }

/-- `unicode_tables_todhri` (`unicode_tables.x:3194`–`3201`). -/
def uniTodhriTable : UniTable :=
  { name := "Todhri", latinOffset := 0, r16 := [],
    r32 := [ { lo := 67008, hi := 67059, stride := 1 } ] }

def uniSampleRegistry : List (String × UniTable) :=
  [ ("ASCII_Hex_Digit", uniAsciiHexTable),
    ("Bidi_Control", uniBidiControlTable),
    ("Gurung_Khema", uniGurungKhemaTable),
    ("Join_Control", uniJoinControlTable),
    ("Kirat_Rai", uniKiratRaiTable),
    ("Sidetic", uniSideticTable),
    ("Todhri", uniTodhriTable),
    ("White_Space", uniWhiteSpaceTable) ]

theorem uniSampleRegistry_lookup_and_names :
    uniFind uniSampleRegistry "ASCII_Hex_Digit" = some uniAsciiHexTable ∧
    uniFind uniSampleRegistry "Bidi_Control" = some uniBidiControlTable ∧
    uniFind uniSampleRegistry "Gurung_Khema" = some uniGurungKhemaTable ∧
    uniFind uniSampleRegistry "Join_Control" = some uniJoinControlTable ∧
    uniFind uniSampleRegistry "Kirat_Rai" = some uniKiratRaiTable ∧
    uniFind uniSampleRegistry "Sidetic" = some uniSideticTable ∧
    uniFind uniSampleRegistry "Todhri" = some uniTodhriTable ∧
    uniFind uniSampleRegistry "White_Space" = some uniWhiteSpaceTable ∧
    uniFind uniSampleRegistry "Nope" = none ∧
    uniFind uniSampleRegistry "" = none ∧
    (∀ k u, (k, u) ∈ uniSampleRegistry → u.name = k) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, ?_⟩
  intro k u hmem
  have hwf : uniSampleRegistry.all (fun e => decide (e.2.name = e.1)) = true := by
    decide
  have hall := List.all_eq_true.mp hwf
  have h := hall (k, u) hmem
  simpa using h

theorem uniWhiteSpace_joinControl_membership :
    uniWhiteSpaceTable.name = "White_Space" ∧
    uniWhiteSpaceTable.latinOffset = 2 ∧
    uniWhiteSpaceTable.r16.length = 7 ∧
    uniWhiteSpaceTable.r32 = [] ∧
    uniTableContains uniWhiteSpaceTable 9 = true ∧
    uniTableContains uniWhiteSpaceTable 13 = true ∧
    uniTableContains uniWhiteSpaceTable 32 = true ∧
    uniTableContains uniWhiteSpaceTable 133 = true ∧
    uniTableContains uniWhiteSpaceTable 160 = true ∧
    uniTableContains uniWhiteSpaceTable 5760 = true ∧
    uniTableContains uniWhiteSpaceTable 8239 = true ∧
    uniTableContains uniWhiteSpaceTable 8287 = true ∧
    uniTableContains uniWhiteSpaceTable 12288 = true ∧
    uniTableContains uniWhiteSpaceTable 0 = false ∧
    uniTableContains uniWhiteSpaceTable 8 = false ∧
    uniTableContains uniWhiteSpaceTable 14 = false ∧
    uniTableContains uniWhiteSpaceTable 132 = false ∧
    uniTableContains uniWhiteSpaceTable 159 = false ∧
    uniTableContains uniWhiteSpaceTable 161 = false ∧
    uniTableContains uniWhiteSpaceTable 8191 = false ∧
    uniTableContains uniWhiteSpaceTable 8203 = false ∧
    uniTableContains uniWhiteSpaceTable 8288 = false ∧
    uniJoinControlTable.name = "Join_Control" ∧
    uniJoinControlTable.r16.length = 1 ∧
    uniJoinControlTable.r32 = [] ∧
    uniTableContains uniJoinControlTable 8204 = true ∧
    uniTableContains uniJoinControlTable 8205 = true ∧
    uniTableContains uniJoinControlTable 8203 = false ∧
    uniTableContains uniJoinControlTable 8206 = false ∧
    uniAsciiHexTable.latinOffset = 3 ∧
    uniTableContains uniAsciiHexTable 48 = true ∧
    uniTableContains uniAsciiHexTable 70 = true ∧
    uniTableContains uniAsciiHexTable 71 = false ∧
    uniTableContains uniAsciiHexTable 103 = false := by
  decide

theorem uniBidiControl_stride_membership :
    uniBidiControlTable.name = "Bidi_Control" ∧
    uniBidiControlTable.r16.length = 4 ∧
    uniBidiControlTable.r32 = [] ∧
    uniTableContains uniBidiControlTable 1564 = true ∧
    uniTableContains uniBidiControlTable 8206 = true ∧
    uniTableContains uniBidiControlTable 1565 = false ∧
    uniTableContains uniBidiControlTable 8207 = true ∧
    uniTableContains uniBidiControlTable 8234 = true ∧
    uniTableContains uniBidiControlTable 8208 = false ∧
    uniTableContains uniBidiControlTable 8235 = true ∧
    uniTableContains uniBidiControlTable 8238 = true ∧
    uniTableContains uniBidiControlTable 8239 = false ∧
    uniTableContains uniBidiControlTable 8294 = true ∧
    uniTableContains uniBidiControlTable 8297 = true ∧
    uniTableContains uniBidiControlTable 8298 = false := by
  decide

theorem uniNewScripts_membership :
    uniTableContains uniGurungKhemaTable 90368 = true ∧
    uniTableContains uniGurungKhemaTable 90425 = true ∧
    uniTableContains uniGurungKhemaTable 90367 = false ∧
    uniTableContains uniGurungKhemaTable 90426 = false ∧
    uniTableContains uniKiratRaiTable 93504 = true ∧
    uniTableContains uniKiratRaiTable 93561 = true ∧
    uniTableContains uniKiratRaiTable 93562 = false ∧
    uniTableContains uniSideticTable 67904 = true ∧
    uniTableContains uniSideticTable 67929 = true ∧
    uniTableContains uniSideticTable 67930 = false ∧
    uniTableContains uniTodhriTable 67008 = true ∧
    uniTableContains uniTodhriTable 67059 = true ∧
    uniTableContains uniTodhriTable 67060 = false ∧
    uniTableContains uniTodhriTable 100 = false ∧
    uniGurungKhemaTable.r16 = [] ∧
    uniKiratRaiTable.r16 = [] ∧
    uniSideticTable.r16 = [] ∧
    uniTodhriTable.r16 = [] := by
  decide

end XDesign.Stdlib.TLSSQLUnicodeMore
