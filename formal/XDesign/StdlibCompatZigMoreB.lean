/-
  XDesign.Stdlib.CompatZigMoreB
  -----------------------------
  Lean 4 models and machine-checked contracts for pure helpers in eleven
  `stdlib/ext/compat-zig/` modules:

    * `ziglogapi.x`    — log level filtering and terminal-mode selection
    * `zigtzapi.x`     — TZif flag reconstruction and timetype-name identity
    * `zigatomicapi.x` — atomic CAS-loop success/error/retry contracts
    * `zigcapi.x`      — stat record construction, birthtime fallback, libc alias
    * `zigzoir.x`      — ZOIR record accessors, signed range indexing, no-ops
    * `zcryptoalg.x`   — cert-pool rescan counting, deinit helpers
    * `zighashapi.x`   — logical shift formula, Adler-32 packing, u64 load
    * `zigfmtapi.x`    — signed-index parser errors and arg-next behavior
    * `zhttpalg.x`     — send-file none/chunked outcomes and response overwrite
    * `zigjsonapi.x`   — column diagnostics and JSON emission token contracts
    * `ziglit.x`       — literal-error formatting, string/number literal parsing

  Conventions
  * Strings and bytes are `List Nat` of character/byte code units.  In X,
    `"{{"`/`"}}"` denote literal single braces; the JSON token models use the
    evaluated codes `123`/`125`.
  * X `Option<T>` is modelled by Lean `Option`; `Result<T, Error>` shapes are
    modelled by small local result sums or exact branches, with error kinds
    represented by their name strings (e.g. `["i","n","v",...]` for
    `invalid_input`).
  * Nonnegative indices/offsets use `Nat`; signed entry points use `Int` and
    mirror the source's explicit negative-index guards.
  * Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
    no custom axioms and no `native_decide`.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreB

/-! ## Shared helpers -/

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- ASCII/character code-unit list of a Lean string literal. -/
def S (s : String) : Str := s.toList.map Char.toNat

/-- Safe list lookup with an `Int` index: negative or out-of-range yields
    `none`. -/
def atI {α : Type} (xs : List α) (i : Int) : Option α :=
  if i < 0 then none else xs[i.toNat]?

theorem atI_of_nonneg {α : Type} (xs : List α) {i : Int} (h : 0 ≤ i) :
    atI xs i = xs[i.toNat]? := by
  unfold atI
  rw [ite_eq_right (by omega : ¬ i < 0)]

theorem atI_out {α : Type} (xs : List α) {i : Int}
    (h : i < 0 ∨ (xs.length : Int) ≤ i) : atI xs i = none := by
  unfold atI
  by_cases hneg : i < 0
  · rw [ite_eq_left hneg]
  · rw [ite_eq_right hneg]
    have h0 : 0 ≤ i := by omega
    have hle : xs.length ≤ i.toNat := by
      have hto : (i.toNat : Int) = i := Int.toNat_of_nonneg h0
      omega
    rw [List.getElem?_eq_none hle]

/-! ## ziglogapi — log levels and terminal-mode detection -/

/-- `ziglogapi_log_enabled`: level passes a threshold (signed `Int` levels). -/
def zigLogapiEnabled (level threshold : Int) : Bool :=
  decide (threshold ≤ level)

theorem zigLogapi_enabled_iff (level threshold : Int) :
    zigLogapiEnabled level threshold = true ↔ threshold ≤ level := by
  unfold zigLogapiEnabled
  rw [decide_eq_true_eq]

theorem zigLogapi_enabled_false_iff (level threshold : Int) :
    zigLogapiEnabled level threshold = false ↔ level < threshold := by
  unfold zigLogapiEnabled
  by_cases h : threshold ≤ level
  · have h' : ¬ level < threshold := by omega
    simp [h, h']
  · have h' : level < threshold := by omega
    simp [h, h']

/-- `ziglogapi_default_terminal_mode` after environment lookup and ASCII
    lowercasing: empty `NO_COLOR` absent, and `TERM == "dumb"` disables color. -/
def zigLogapiTerminalMode (noColor term : Str) : Int :=
  if noColor = [] then
    if term = S "dumb" then 0 else 1
  else 0

/-- `ziglogapi_default_log_file_terminal`: terminal mode is nonzero. -/
def zigLogapiFileTerminal (noColor term : Str) : Bool :=
  zigLogapiTerminalMode noColor term ≠ 0

theorem zigLogapi_terminalMode_zero_iff (noColor term : Str) :
    zigLogapiTerminalMode noColor term = 0 ↔
      noColor ≠ [] ∨ (noColor = [] ∧ term = S "dumb") := by
  unfold zigLogapiTerminalMode
  by_cases h : noColor = []
  · rw [ite_eq_left h]
    by_cases ht : term = S "dumb"
    · rw [ite_eq_left ht]
      simp [h, ht]
    · rw [ite_eq_right ht]
      simp [h, ht]
  · rw [ite_eq_right h]
    simp [h]

theorem zigLogapi_fileTerminal_iff (noColor term : Str) :
    zigLogapiFileTerminal noColor term = true ↔
      noColor = [] ∧ term ≠ S "dumb" := by
  unfold zigLogapiFileTerminal zigLogapiTerminalMode
  by_cases h : noColor = []
  · rw [ite_eq_left h]
    by_cases ht : term = S "dumb"
    · rw [ite_eq_left ht]
      simp [h, ht]
    · rw [ite_eq_right ht]
      simp [h, ht]
  · rw [ite_eq_right h]
    simp [h]

/-! ## zigtzapi — TZif flags and timetype-name identity -/

def zigTzapiIsDst (flags : Nat) : Bool :=
  decide ((flags &&& 1) ≠ 0)

def zigTzapiIsStd (flags : Nat) : Bool :=
  decide ((flags &&& 2) ≠ 0)

def zigTzapiIsUt (flags : Nat) : Bool :=
  decide ((flags &&& 4) ≠ 0)

/-- Reconstruct the low three TZif flag bits from the three indicators. -/
def zigTzapiFlagsOf (dst std ut : Bool) : Nat :=
  (if dst then 1 else 0) + (if std then 2 else 0) + (if ut then 4 else 0)

def zigTzapiTimetypeName (name : Str) : Str := name

theorem zigTzapi_timetypeName_id (name : Str) :
    zigTzapiTimetypeName name = name := rfl

theorem zigTzapi_flagsOf_spec (dst std ut : Bool) :
    zigTzapiFlagsOf dst std ut < 8 ∧
      (zigTzapiFlagsOf dst std ut = 0 ↔
        dst = false ∧ std = false ∧ ut = false) := by
  cases dst <;> cases std <;> cases ut <;> decide

theorem zigTzapi_flagsOf_injective (dst std ut dst' std' ut' : Bool)
    (h : zigTzapiFlagsOf dst std ut = zigTzapiFlagsOf dst' std' ut') :
    dst = dst' ∧ std = std' ∧ ut = ut' := by
  cases dst <;> cases std <;> cases ut <;>
    cases dst' <;> cases std' <;> cases ut' <;>
    simp_all [zigTzapiFlagsOf]

theorem zigTzapi_highBits_examples :
    zigTzapiIsDst 8 = false ∧ zigTzapiIsStd 8 = false ∧
    zigTzapiIsUt 8 = false ∧ zigTzapiIsDst 9 = true ∧
    zigTzapiIsStd 10 = true ∧ zigTzapiIsUt 12 = true ∧
    zigTzapiIsDst 255 = true ∧ zigTzapiIsStd 255 = true ∧
    zigTzapiIsUt 255 = true ∧ zigTzapiIsDst 256 = false := by
  decide

/-! ## zigatomicapi — CAS-loop outcome contracts -/

/-- Result shape matching X `Result<T, Error>` for atomic helpers; error codes
    are abstract problem identifiers. -/
inductive AtomicRes (α : Type) where
  | ok (value : α)
  | err (code : Int)

/-- One-attempt-at-a-time model of `zigatomicapi_rmw`: load, apply transform,
    compare-exchange, return the old value on success and retry on CAS
    failure.  Fuel bounds the number of attempts. -/
def zigAtomicRmw (transform : Int → Int) (fuel : Nat)
    (load : Int → AtomicRes Int)
    (cas : Int → Int → Int → AtomicRes (Int × Bool))
    (atom : Int) : AtomicRes Int :=
  match fuel with
  | 0 => .err (-1)
  | fuel + 1 =>
      match load atom with
      | .err code => .err code
      | .ok old =>
          let desired := transform old
          match cas atom old desired with
          | .err code => .err code
          | .ok result =>
              if result.2 then .ok old
              else zigAtomicRmw transform fuel load cas result.1

/-- `zigatomicapi_fetch_max` fast-path/CAS shape. -/
def zigAtomicFetchMax (value : Int) (fuel : Nat)
    (load : Int → AtomicRes Int)
    (cas : Int → Int → Int → AtomicRes (Int × Bool))
    (atom : Int) : AtomicRes Int :=
  match fuel with
  | 0 => .err (-1)
  | fuel + 1 =>
      match load atom with
      | .err code => .err code
      | .ok old =>
          if old ≥ value then .ok old
          else
            match cas atom old value with
            | .err code => .err code
            | .ok result =>
                if result.2 then .ok old
                else zigAtomicFetchMax value fuel load cas result.1

/-- `zigatomicapi_fetch_min` fast-path/CAS shape. -/
def zigAtomicFetchMin (value : Int) (fuel : Nat)
    (load : Int → AtomicRes Int)
    (cas : Int → Int → Int → AtomicRes (Int × Bool))
    (atom : Int) : AtomicRes Int :=
  match fuel with
  | 0 => .err (-1)
  | fuel + 1 =>
      match load atom with
      | .err code => .err code
      | .ok old =>
          if old ≤ value then .ok old
          else
            match cas atom old value with
            | .err code => .err code
            | .ok result =>
                if result.2 then .ok old
                else zigAtomicFetchMin value fuel load cas result.1

theorem zigAtomic_rmw_first_success (transform : Int → Int) (fuel : Nat)
    (load : Int → AtomicRes Int)
    (cas : Int → Int → Int → AtomicRes (Int × Bool))
    (atom old atom' : Int)
    (hload : load atom = .ok old)
    (hcas : cas atom old (transform old) = .ok (atom', true)) :
    zigAtomicRmw transform (fuel + 1) load cas atom = .ok old := by
  simp [zigAtomicRmw, hload, hcas]

theorem zigAtomic_rmw_errors (transform : Int → Int) (fuel : Nat)
    (load : Int → AtomicRes Int)
    (cas : Int → Int → Int → AtomicRes (Int × Bool))
    (atom old code : Int)
    (hload : load atom = .ok old) :
    (load atom = .err code →
        zigAtomicRmw transform (fuel + 1) load cas atom = .err code) ∧
    (cas atom old (transform old) = .err code →
        zigAtomicRmw transform (fuel + 1) load cas atom = .err code) := by
  constructor
  · intro h
    simp [zigAtomicRmw, h]
  · intro h
    simp [zigAtomicRmw, hload, h]

theorem zigAtomic_rmw_retry (transform : Int → Int) (fuel : Nat)
    (load : Int → AtomicRes Int)
    (cas : Int → Int → Int → AtomicRes (Int × Bool))
    (atom old atom' : Int)
    (hload : load atom = .ok old)
    (hcas : cas atom old (transform old) = .ok (atom', false)) :
    zigAtomicRmw transform (fuel + 1 + 1) load cas atom =
      zigAtomicRmw transform (fuel + 1) load cas atom' := by
  simp [zigAtomicRmw, hload, hcas]

theorem zigAtomic_fetchMaxMin_fast (fuel : Nat)
    (load : Int → AtomicRes Int)
    (cas : Int → Int → Int → AtomicRes (Int × Bool))
    (atom value old : Int)
    (hload : load atom = .ok old) :
    (old ≥ value →
        zigAtomicFetchMax value (fuel + 1) load cas atom = .ok old) ∧
    (old ≤ value →
        zigAtomicFetchMin value (fuel + 1) load cas atom = .ok old) := by
  constructor
  · intro h
    simp [zigAtomicFetchMax, hload, h]
  · intro h
    simp [zigAtomicFetchMin, hload, h]

/-! ## zigcapi — stat conversion, birthtime and libc requirement -/

structure ZigCStat where
  dev : Int
  ino : Int
  mode : Int
  nlink : Int
  size : Int
  atim : Int
  mtim : Int
  ctim : Int
  birthtim : Int
  uid : Int
  gid : Int
  rdev : Int
  blksize : Int
  blocks : Int

def zigCapiModeOfFiletype (filetype : Int) : Int :=
  if filetype = 1 then 24576
  else if filetype = 2 then 8192
  else if filetype = 3 then 16384
  else if filetype = 4 then 32768
  else if filetype = 5 then 49152
  else if filetype = 6 then 4096
  else if filetype = 7 then 40960
  else 0

def zigCapiStatFromFilestat (dev ino filetype nlink size atim mtim ctim : Int) :
    ZigCStat :=
  { dev := dev, ino := ino, mode := zigCapiModeOfFiletype filetype,
    nlink := nlink, size := size, atim := atim, mtim := mtim, ctim := ctim,
    birthtim := 0, uid := 0, gid := 0, rdev := 0, blksize := 0, blocks := 0 }

def zigCapiStatBirthtime (st : ZigCStat) : Int :=
  if st.birthtim ≠ 0 then st.birthtim else st.ctim

def zigCapiRequiresLibc (isWindows isMacos : Bool) : Bool :=
  isWindows || isMacos

def zigCapiTargetRequiresLibc (isWindows isMacos : Bool) : Bool :=
  zigCapiRequiresLibc isWindows isMacos

theorem zigCapi_statFromFilestat_fields
    (dev ino filetype nlink size atim mtim ctim : Int) :
    let st := zigCapiStatFromFilestat dev ino filetype nlink size atim mtim ctim
    st.dev = dev ∧ st.ino = ino ∧ st.mode = zigCapiModeOfFiletype filetype ∧
    st.nlink = nlink ∧ st.size = size ∧ st.atim = atim ∧
    st.mtim = mtim ∧ st.ctim = ctim ∧ st.birthtim = 0 ∧
    st.uid = 0 ∧ st.gid = 0 ∧ st.rdev = 0 ∧
    st.blksize = 0 ∧ st.blocks = 0 := by
  simp [zigCapiStatFromFilestat]

theorem zigCapi_statFromFilestat_mode_indep
    (dev₁ dev₂ ino₁ ino₂ filetype nlink₁ nlink₂ size₁ size₂
     atim₁ atim₂ mtim₁ mtim₂ ctim₁ ctim₂ : Int) :
    (zigCapiStatFromFilestat dev₁ ino₁ filetype nlink₁ size₁ atim₁ mtim₁ ctim₁).mode =
      zigCapiModeOfFiletype filetype ∧
    (zigCapiStatFromFilestat dev₁ ino₁ filetype nlink₁ size₁ atim₁ mtim₁ ctim₁).mode =
      (zigCapiStatFromFilestat dev₂ ino₂ filetype nlink₂ size₂
        atim₂ mtim₂ ctim₂).mode := by
  simp [zigCapiStatFromFilestat]

theorem zigCapi_statBirthtime_of_stat
    (dev ino filetype nlink size atim mtim ctim : Int) :
    zigCapiStatBirthtime
      (zigCapiStatFromFilestat dev ino filetype nlink size atim mtim ctim) =
      ctim := by
  simp [zigCapiStatBirthtime, zigCapiStatFromFilestat]

theorem zigCapi_targetRequiresLibc_iff (isWindows isMacos : Bool) :
    zigCapiTargetRequiresLibc isWindows isMacos = true ↔
      isWindows = true ∨ isMacos = true := by
  unfold zigCapiTargetRequiresLibc zigCapiRequiresLibc
  cases isWindows <;> cases isMacos <;> simp

/-! ## zigzoir — record accessors, signed range access and no-op helpers -/

structure ZigZoirCompileError where
  notes : List Str

structure ZigZoirNodeIndex where
  value : Int

structure ZigZoirRange where
  start : Int
  endIndex : Int

def zigZoirCompileErrorGetNotes (e : ZigZoirCompileError) : List Str := e.notes
def zigZoirNodeIndexGet (idx : ZigZoirNodeIndex) : Int := idx.value
def zigZoirNodeIndexGetAstNode (idx : ZigZoirNodeIndex) : Int := idx.value

/-- Source `zigzoir_range_at`: negative and zero indices select `start`,
    positive indices select `end` (`endIndex`). -/
def zigZoirRangeAt (r : ZigZoirRange) (index : Int) : Int :=
  if index < 0 then r.start else if index = 0 then r.start else r.endIndex

def zigZoirNullTerminatedStringGet (text : Str) : Str := text
def zigZoirDeinit : Unit := ()
def zigZoirHasCompileErrors (flag : Bool) : Bool := flag

theorem zigZoir_rangeAt_spec (r : ZigZoirRange) (index : Int) :
    zigZoirRangeAt r index = if index ≤ 0 then r.start else r.endIndex := by
  unfold zigZoirRangeAt
  by_cases hneg : index < 0
  · rw [ite_eq_left hneg, ite_eq_left (by omega)]
  · rw [ite_eq_right hneg]
    by_cases hz : index = 0
    · rw [ite_eq_left hz, ite_eq_left (by omega)]
    · rw [ite_eq_right hz, ite_eq_right (by omega)]

theorem zigZoir_nodeIndex_getters (idx : ZigZoirNodeIndex) :
    zigZoirNodeIndexGet idx = idx.value ∧
    zigZoirNodeIndexGetAstNode idx = idx.value := by
  simp [zigZoirNodeIndexGet, zigZoirNodeIndexGetAstNode]

theorem zigZoir_compileError_notes (e : ZigZoirCompileError) :
    zigZoirCompileErrorGetNotes e = e.notes := rfl

theorem zigZoir_identityHelpers (text : Str) (flag : Bool) :
    zigZoirNullTerminatedStringGet text = text ∧
    zigZoirHasCompileErrors flag = flag ∧
    zigZoirDeinit = () := by
  simp [zigZoirNullTerminatedStringGet, zigZoirHasCompileErrors, zigZoirDeinit]

/-! ## zcryptoalg — cert-pool rescan counting and deinit helpers -/

structure CertPool where
  certs : List Nat

def zigCryptoBundleDeinit (_ : CertPool) : CertPool :=
  { certs := [] }

def zigCryptoChainDeinit (_ : List Nat) : List Nat := []

/-- Abstract view of `x509.cert_pool_append_certs_from_pem`: a parsed PEM text
    yields a list of certificates appended to the pool, and the added count is
    that list's length.  The actual X.509 decoding is an external boundary. -/
def pemFlat (parse : Str → List Nat) (pems : List Str) : List Nat :=
  pems.flatMap parse

def pemCounts (parse : Str → List Nat) (pems : List Str) : List Nat :=
  pems.map (fun p => (parse p).length)

def zigCryptoRescan (parse : Str → List Nat) (pool : CertPool)
    (pems : List Str) : CertPool × Nat :=
  ({ certs := pool.certs ++ pemFlat parse pems },
   (pemCounts parse pems).sum)

theorem zigCrypto_deinit_empty (pool : CertPool) (chain : List Nat) :
    zigCryptoBundleDeinit pool = { certs := [] } ∧
    zigCryptoChainDeinit chain = [] := by
  simp [zigCryptoBundleDeinit, zigCryptoChainDeinit]

theorem zigCrypto_rescan_nil (parse : Str → List Nat) (pool : CertPool) :
    zigCryptoRescan parse pool [] = (pool, 0) := by
  simp [zigCryptoRescan, pemFlat, pemCounts]

theorem zigCrypto_rescan_cons (parse : Str → List Nat) (pool : CertPool)
    (p : Str) (ps : List Str) :
    zigCryptoRescan parse pool (p :: ps) =
      ({ certs := pool.certs ++ parse p ++ pemFlat parse ps },
       (parse p).length + (pemCounts parse ps).sum) := by
  simp [zigCryptoRescan, pemFlat, pemCounts]

theorem zigCrypto_rescan_added_eq (parse : Str → List Nat) (pool : CertPool)
    (pems : List Str) :
    (zigCryptoRescan parse pool pems).2 = (pemFlat parse pems).length := by
  have hsum : ∀ ps : List Str,
      (pemCounts parse ps).sum = (pemFlat parse ps).length := by
    intro ps
    induction ps with
    | nil => simp [pemCounts, pemFlat]
    | cons p ps ih =>
        simp [pemCounts, pemFlat, List.length_append]
  unfold zigCryptoRescan
  exact hsum pems

/-! ## zighashapi — logical shifts, Adler-32 packing and u64 loads -/

def zigHashMaskPow (n : Nat) : Nat := (1 <<< n) - 1

/-- `zighashapi_shr_logical64` on nonnegative values (source's `bits <= 0`
    branch is the identity; here `bits = 0` is identity). -/
def zigHashShrLogical64 (value bits : Nat) : Nat :=
  if bits = 0 then value
  else if 64 ≤ bits then 0
  else (value >>> bits) &&& zigHashMaskPow (64 - bits)

theorem zigHash_shrLogical64_formula (value bits : Nat)
    (h1 : 1 ≤ bits) (h2 : bits < 64) :
    zigHashShrLogical64 value bits = value / 2 ^ bits % 2 ^ (64 - bits) := by
  unfold zigHashShrLogical64
  have hne : ¬ bits = 0 := by omega
  have hnot : ¬ 64 ≤ bits := by omega
  rw [ite_eq_right hne, ite_eq_right hnot]
  have hmask : zigHashMaskPow (64 - bits) = 2 ^ (64 - bits) - 1 := by
    unfold zigHashMaskPow
    rw [Nat.shiftLeft_eq]
    simp
  rw [hmask, Nat.and_two_pow_sub_one_eq_mod, Nat.shiftRight_eq_div_pow]

/-- Adler-32 initial low field with the `state = 0` seed special case. -/
def zigHashAdlerA (state : Nat) : Nat :=
  let a := state &&& 65535
  if a = 0 ∧ state = 0 then 1 else a

def zigHashAdlerB (state : Nat) : Nat :=
  (state >>> 16) &&& 65535

def zigHashAdlerAux (a b : Nat) : List Nat → Nat × Nat
  | [] => (a, b)
  | v :: vs =>
      let a' := (a + (v &&& 255)) % 65521
      let b' := (b + a') % 65521
      zigHashAdlerAux a' b' vs

/-- `zighashapi_adler_update` packing `(b << 16) | a` as arithmetic
    `b * 65536 + a` (equal whenever `a < 65536`, which the source guarantees). -/
def zigHashAdlerUpdate (state : Nat) (data : Bytes) : Nat :=
  let r := zigHashAdlerAux (zigHashAdlerA state) (zigHashAdlerB state) data
  r.2 * 65536 + r.1

theorem zigHash_adlerUpdate_bound (state : Nat) (data : Bytes) :
    zigHashAdlerUpdate state data < 2 ^ 32 := by
  have haux : ∀ (a b : Nat) (xs : List Nat),
      a ≤ 65535 → b ≤ 65535 →
      (zigHashAdlerAux a b xs).1 ≤ 65535 ∧
      (zigHashAdlerAux a b xs).2 ≤ 65535 := by
    intro a b xs
    induction xs generalizing a b with
    | nil => intro ha hb; exact ⟨ha, hb⟩
    | cons v vs ih =>
        intro ha hb
        have ha' : (a + (v &&& 255)) % 65521 < 65521 := Nat.mod_lt _ (by decide)
        have hb' : (b + (a + (v &&& 255)) % 65521) % 65521 < 65521 :=
          Nat.mod_lt _ (by decide)
        simp only [zigHashAdlerAux]
        exact ih _ _ (by omega) (by omega)
  have ha0 : zigHashAdlerA state ≤ 65535 := by
    unfold zigHashAdlerA
    dsimp only
    by_cases h : (state &&& 65535) = 0 ∧ state = 0
    · rw [ite_eq_left h]
      decide
    · rw [ite_eq_right h]
      exact Nat.and_le_right
  have hb0 : zigHashAdlerB state ≤ 65535 := by
    unfold zigHashAdlerB
    exact Nat.and_le_right
  let r := zigHashAdlerAux (zigHashAdlerA state) (zigHashAdlerB state) data
  have hr := haux _ _ data ha0 hb0
  have hupper : r.2 * 65536 + r.1 ≤ 65535 * 65536 + 65535 :=
    Nat.add_le_add (Nat.mul_le_mul_right 65536 hr.2) hr.1
  have hconst : 65535 * 65536 + 65535 < 2 ^ 32 := by decide
  unfold zigHashAdlerUpdate
  dsimp only
  exact Nat.lt_of_le_of_lt hupper hconst

theorem zigHash_adlerUpdate_nonempty_components (state : Nat) (v : Nat)
    (vs : List Nat) :
    let r := zigHashAdlerAux (zigHashAdlerA state) (zigHashAdlerB state) (v :: vs)
    zigHashAdlerUpdate state (v :: vs) = r.2 * 65536 + r.1 ∧
    r.1 < 65521 ∧ r.2 < 65521 := by
  have haux : ∀ (a b : Nat) (xs : List Nat),
      a < 65521 → b < 65521 →
      (zigHashAdlerAux a b xs).1 < 65521 ∧
      (zigHashAdlerAux a b xs).2 < 65521 := by
    intro a b xs
    induction xs generalizing a b with
    | nil => intro ha hb; exact ⟨ha, hb⟩
    | cons v vs ih =>
        intro ha hb
        have ha' : (a + (v &&& 255)) % 65521 < 65521 := Nat.mod_lt _ (by decide)
        have hb' : (b + (a + (v &&& 255)) % 65521) % 65521 < 65521 :=
          Nat.mod_lt _ (by decide)
        simp only [zigHashAdlerAux]
        exact ih _ _ ha' hb'
  let a0 := (zigHashAdlerA state + (v &&& 255)) % 65521
  let b0 := (zigHashAdlerB state + a0) % 65521
  have ha0 : a0 < 65521 := Nat.mod_lt _ (by decide)
  have hb0 : b0 < 65521 := Nat.mod_lt _ (by decide)
  have hred : zigHashAdlerAux (zigHashAdlerA state) (zigHashAdlerB state)
      (v :: vs) = zigHashAdlerAux a0 b0 vs := rfl
  have hr := haux a0 b0 vs ha0 hb0
  refine ⟨?_, ?_, ?_⟩
  · simp [zigHashAdlerUpdate]
  · rw [hred]; exact hr.1
  · rw [hred]; exact hr.2

def zigHashLoadByte (data : Bytes) (i : Int) : Nat :=
  match atI data i with
  | some v => v
  | none => 0

/-- Little-endian eight-byte load (source loop over `i = 0..7` accumulating
    `byte * (1 << (8*i))`). -/
def zigHashLoadU64Le (data : Bytes) (offset : Int) : Nat :=
  zigHashLoadByte data offset +
  zigHashLoadByte data (offset + 1) * 256 +
  zigHashLoadByte data (offset + 2) * 65536 +
  zigHashLoadByte data (offset + 3) * 16777216 +
  zigHashLoadByte data (offset + 4) * 4294967296 +
  zigHashLoadByte data (offset + 5) * 1099511627776 +
  zigHashLoadByte data (offset + 6) * 281474976710656 +
  zigHashLoadByte data (offset + 7) * 72057594037927936

theorem zigHash_loadU64Le_spec (offset : Int) :
    zigHashLoadU64Le [] offset = 0 ∧
    zigHashLoadU64Le [1, 2, 3, 4] 0 = 67305985 ∧
    zigHashLoadU64Le [8] 0 = 8 ∧
    zigHashLoadU64Le [8] 1 = 0 ∧
    zigHashLoadU64Le [8] (-8) = 0 ∧
    zigHashLoadU64Le [255] (-1) = 65280 := by
  have hnil : ∀ j : Int, zigHashLoadByte [] j = 0 := by
    intro j
    unfold zigHashLoadByte
    have hout : atI ([] : Bytes) j = none := by
      unfold atI
      by_cases hj : j < 0
      · rw [ite_eq_left hj]
      · rw [ite_eq_right hj]
        have hlen : ([] : List Nat).length ≤ j.toNat := by simp
        rw [List.getElem?_eq_none hlen]
    rw [hout]
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide⟩
  unfold zigHashLoadU64Le
  rw [hnil offset, hnil (offset + 1), hnil (offset + 2), hnil (offset + 3),
      hnil (offset + 4), hnil (offset + 5), hnil (offset + 6), hnil (offset + 7)]

/-! ## zigfmtapi — signed-index parser edges and error payloads -/

structure FmtError where
  kind : Str
  message : Str

inductive FmtRes (α : Type) where
  | ok (value : α)
  | err (problem : FmtError)

def fmtInvalid {α : Type} (message : Str) : FmtRes α :=
  .err { kind := S "invalid_input", message := message }

def zigFmtAPIArgNext (index count : Int) : Option Int :=
  if index < 0 ∨ count ≤ index then none else some index

theorem zigFmtAPI_argNext_spec (index count : Int) :
    zigFmtAPIArgNext index count =
      (if 0 ≤ index ∧ index < count then some index else none) ∧
    ((zigFmtAPIArgNext index count).isSome = true ↔
      0 ≤ index ∧ index < count) := by
  unfold zigFmtAPIArgNext
  by_cases h : index < 0 ∨ count ≤ index
  · have h' : ¬ (0 ≤ index ∧ index < count) := by omega
    rw [ite_eq_left h]
    simp [h']
  · have h' : 0 ≤ index ∧ index < count := by omega
    rw [ite_eq_right h]
    simp [h']

def fmtDigitsFrom (text : Str) : Nat → Nat → Nat → Nat × Nat
  | 0, i, value => (value, i)
  | fuel + 1, i, value =>
      if i < text.length ∧ 48 ≤ text.getD i 0 ∧ text.getD i 0 ≤ 57 then
        fmtDigitsFrom text fuel (i + 1) (value * 10 + (text.getD i 0 - 48))
      else (value, i)

def zigFmtAPIParserNumber (text : Str) (index : Int) : FmtRes (Int × Int) :=
  if index < 0 ∨ (text.length : Int) ≤ index then
    fmtInvalid (S "expected number")
  else
    let start := index.toNat
    let r := fmtDigitsFrom text (text.length - start + 1) start 0
    if r.2 = start then fmtInvalid (S "expected number")
    else .ok ((r.1 : Int), (r.2 : Int))

theorem zigFmtAPI_parserNumber_errors (text : Str) :
    (∀ index : Int, index < 0 →
      zigFmtAPIParserNumber text index = fmtInvalid (S "expected number")) ∧
    (∀ index : Int, (text.length : Int) ≤ index →
      zigFmtAPIParserNumber text index = fmtInvalid (S "expected number")) ∧
    (∀ i : Nat, i < text.length →
      ¬ (48 ≤ text.getD i 0 ∧ text.getD i 0 ≤ 57) →
      zigFmtAPIParserNumber text (i : Int) = fmtInvalid (S "expected number")) := by
  refine ⟨?_, ?_, ?_⟩
  · intro index h
    unfold zigFmtAPIParserNumber
    rw [ite_eq_left (Or.inl h)]
  · intro index h
    unfold zigFmtAPIParserNumber
    rw [ite_eq_left (Or.inr h)]
  · intro i hi hdigit
    unfold zigFmtAPIParserNumber
    have hneg : ¬ ((i : Int) < 0) := by omega
    have hle : ¬ (text.length : Int) ≤ (i : Int) := by
      have hlt : (i : Int) < (text.length : Int) := Int.ofNat_lt.mpr hi
      omega
    rw [ite_eq_right (by simp [hneg, hle])]
    dsimp only
    have hstart : ((i : Int).toNat) = i := Int.toNat_natCast i
    rw [hstart]
    have hcond : ¬ (i < text.length ∧ 48 ≤ text.getD i 0 ∧
        text.getD i 0 ≤ 57) := by
      intro hc
      exact hdigit ⟨hc.2.1, hc.2.2⟩
    have hfuel : text.length - i + 1 = (text.length - i) + 1 := by omega
    have hr : fmtDigitsFrom text (text.length - i + 1) i 0 = (0, i) := by
      rw [hfuel]
      simp only [fmtDigitsFrom]
      rw [ite_eq_right hcond]
    simp [hr]

def fmtCharInN (ch : Nat) : List Nat → Bool
  | [] => false
  | x :: xs => if x = ch then true else fmtCharInN ch xs

def fmtUntilGo (text stop : Str) (start : Nat) : Nat → Nat → Str × Nat
  | 0, i => ((text.drop start).take (i - start), i)
  | fuel + 1, i =>
      if i < text.length then
        if fmtCharInN (text.getD i 0) stop then
          ((text.drop start).take (i - start), i)
        else fmtUntilGo text stop start fuel (i + 1)
      else ((text.drop start).take (i - start), i)

def zigFmtAPIParserUntil (text stop : Str) (index : Int) : Str × Int :=
  if index < 0 then ([], 0)
  else if (text.length : Int) < index then ([], (text.length : Int))
  else
    let start := index.toNat
    let r := fmtUntilGo text stop start (text.length - start + 1) start
    (r.1, (r.2 : Int))

theorem zigFmtAPI_parserUntil_edges (text stop : Str) :
    (∀ index : Int, index < 0 →
      zigFmtAPIParserUntil text stop index = ([], 0)) ∧
    (∀ index : Int, (text.length : Int) < index →
      zigFmtAPIParserUntil text stop index = ([], (text.length : Int))) := by
  constructor
  · intro index h
    unfold zigFmtAPIParserUntil
    rw [ite_eq_left h]
  · intro index h
    unfold zigFmtAPIParserUntil
    have hn : ¬ index < 0 := by omega
    rw [ite_eq_right hn, ite_eq_left h]

def zigFmtAPIParserSpecifier (text : Str) (index : Int) : FmtRes (Str × Int) :=
  if index < 0 ∨ (text.length : Int) ≤ index then
    fmtInvalid (S "expected specifier")
  else if text.getD index.toNat 0 ≠ 123 then
    fmtInvalid (S "expected opening brace")
  else
    let start := index.toNat + 1
    let r := fmtUntilGo text [125] start (text.length - start + 1) start
    if r.2 ≥ text.length then
      fmtInvalid (S "unterminated specifier")
    else
      .ok (r.1, ((r.2 + 1 : Nat) : Int))

theorem zigFmtAPI_specifier_errors (text : Str) :
    (∀ index : Int, (index < 0 ∨ (text.length : Int) ≤ index) →
      zigFmtAPIParserSpecifier text index =
        fmtInvalid (S "expected specifier")) ∧
    (∀ i : Nat, i < text.length → text.getD i 0 ≠ 123 →
      zigFmtAPIParserSpecifier text (i : Int) =
        fmtInvalid (S "expected opening brace")) ∧
    (∀ i : Nat, i < text.length → text.getD i 0 = 123 →
      (∀ j : Nat, i + 1 ≤ j → j < text.length → text.getD j 0 ≠ 125) →
      zigFmtAPIParserSpecifier text (i : Int) =
        fmtInvalid (S "unterminated specifier")) := by
  refine ⟨?_, ?_, ?_⟩
  · intro index h
    unfold zigFmtAPIParserSpecifier
    rw [ite_eq_left h]
  · intro i hi hbrace
    unfold zigFmtAPIParserSpecifier
    have hcond : ¬ ((i : Int) < 0 ∨ (text.length : Int) ≤ (i : Int)) := by
      have hlt : (i : Int) < (text.length : Int) := Int.ofNat_lt.mpr hi
      omega
    rw [ite_eq_right hcond]
    have hto : (i : Int).toNat = i := Int.toNat_natCast i
    rw [hto]
    rw [ite_eq_left hbrace]
  · intro i hi hbrace hno
    unfold zigFmtAPIParserSpecifier
    have hcond : ¬ ((i : Int) < 0 ∨ (text.length : Int) ≤ (i : Int)) := by
      have hlt : (i : Int) < (text.length : Int) := Int.ofNat_lt.mpr hi
      omega
    rw [ite_eq_right hcond]
    have hto : (i : Int).toNat = i := Int.toNat_natCast i
    rw [hto]
    have hnot : ¬ text.getD i 0 ≠ 123 := fun h => h hbrace
    rw [ite_eq_right hnot]
    dsimp only
    have hscan : ∀ (fuel j : Nat), i + 1 ≤ j → j ≤ text.length →
        text.length - j < fuel →
        fmtUntilGo text [125] (i + 1) fuel j =
          ((text.drop (i + 1)).take (text.length - (i + 1)), text.length) := by
      intro fuel
      induction fuel with
      | zero => intro j _ _ hlt; omega
      | succ fuel ih =>
          intro j hstart hle hlt
          by_cases hj : j < text.length
          · have hch : text.getD j 0 ≠ 125 := hno j hstart hj
            have hcond : ¬ (125 = text.getD j 0) := fun h => hch h.symm
            have hmem : fmtCharInN (text.getD j 0) [125] = false := by
              simp only [fmtCharInN]
              rw [ite_eq_right hcond]
            rw [fmtUntilGo, ite_eq_left hj,
              ite_eq_right (by rw [hmem]; decide)]
            exact ih (j + 1) (by omega) (by omega) (by omega)
          · have hjeq : j = text.length := by omega
            rw [fmtUntilGo, ite_eq_right (by omega : ¬ j < text.length)]
            rw [hjeq]
    have hr := hscan (text.length - (i + 1) + 1) (i + 1) (by omega) (by omega)
      (by omega)
    rw [hr]
    rw [ite_eq_left (Nat.le_refl text.length)]

/-! ## zhttpalg — send-file outcomes and response error overwrite -/

structure HttpError where
  kind : Str
  message : Str

def zigHttpIfLimit (len limit : Int) : Int :=
  if limit < 0 then len
  else if limit < len then limit
  else len

def zigHttpSendNone (data : Bytes) (limit : Int) :
    Except HttpError (Bytes × Int) :=
  let take := zigHttpIfLimit (data.length : Int) limit
  if take = 0 then
    .error { kind := S "io_failure", message := S "EndOfStream" }
  else
    .ok (data.take take.toNat, take)

theorem zigHttp_sendNone_none_iff (data : Bytes) (limit : Int) :
    zigHttpSendNone data limit =
      .error { kind := S "io_failure", message := S "EndOfStream" } ↔
      zigHttpIfLimit (data.length : Int) limit = 0 := by
  unfold zigHttpSendNone
  by_cases h : zigHttpIfLimit (data.length : Int) limit = 0
  · rw [ite_eq_left h]
    simp [h]
  · rw [ite_eq_right h]
    simp [h]

theorem zigHttp_sendNone_success (data : Bytes) (limit : Int)
    (h : zigHttpIfLimit (data.length : Int) limit ≠ 0) :
    zigHttpSendNone data limit =
      .ok (data.take (zigHttpIfLimit (data.length : Int) limit).toNat,
           zigHttpIfLimit (data.length : Int) limit) := by
  unfold zigHttpSendNone
  rw [ite_eq_right h]

def zigHttpChunkedFrame (hexText : Str) (chunk : Bytes) : Str :=
  hexText ++ [13, 10] ++ chunk ++ [13, 10]

def zigHttpSendChunked (hexOf : Nat → Str) (data : Bytes) (limit : Int) :
    Option (Str × Nat) :=
  let take := zigHttpIfLimit (data.length : Int) limit
  if take = 0 then none
  else
    let chunk := data.take take.toNat
    some (zigHttpChunkedFrame (hexOf take.toNat) chunk, take.toNat)

theorem zigHttp_sendChunked_some_spec (hexOf : Nat → Str) (data : Bytes)
    (limit : Int)
    (h : zigHttpIfLimit (data.length : Int) limit ≠ 0) :
    zigHttpSendChunked hexOf data limit =
      some (zigHttpChunkedFrame (hexOf (zigHttpIfLimit (data.length : Int) limit).toNat)
              (data.take (zigHttpIfLimit (data.length : Int) limit).toNat),
            (zigHttpIfLimit (data.length : Int) limit).toNat) ∧
    (zigHttpChunkedFrame (hexOf (zigHttpIfLimit (data.length : Int) limit).toNat)
              (data.take (zigHttpIfLimit (data.length : Int) limit).toNat)).length =
      (hexOf (zigHttpIfLimit (data.length : Int) limit).toNat).length +
      (data.take (zigHttpIfLimit (data.length : Int) limit).toNat).length + 4 := by
  constructor
  · unfold zigHttpSendChunked
    rw [ite_eq_right h]
  · simp [zigHttpChunkedFrame]
    omega

structure ZigHttpResponse where
  statusCode : Int
  bodyErr : Option Nat

def zigHttpResponseNew (status : Int) : ZigHttpResponse :=
  { statusCode := status, bodyErr := none }

def zigHttpResponseSetBodyErr (resp : ZigHttpResponse) (problem : Nat) :
    ZigHttpResponse :=
  { resp with bodyErr := some problem }

def zigHttpResponseBodyErr (resp : ZigHttpResponse) : Option Nat :=
  resp.bodyErr

theorem zigHttp_responseSetBodyErr_overwrite (resp : ZigHttpResponse)
    (e₁ e₂ : Nat) :
    (zigHttpResponseSetBodyErr (zigHttpResponseSetBodyErr resp e₁) e₂).statusCode =
      resp.statusCode ∧
    zigHttpResponseBodyErr
      (zigHttpResponseSetBodyErr (zigHttpResponseSetBodyErr resp e₁) e₂) =
      some e₂ := by
  simp [zigHttpResponseSetBodyErr, zigHttpResponseBodyErr]

/-! ## zigjsonapi — line-start column diagnostic and JSON emission helpers -/

def zigJsonapiLastLineStartAux : Nat → Nat → List Nat → Nat
  | _, ls, [] => ls
  | idx, ls, c :: cs =>
      zigJsonapiLastLineStartAux (idx + 1)
        (if c = 10 then idx + 1 else ls) cs

def zigJsonapiLastLineStart (xs : List Nat) : Nat :=
  zigJsonapiLastLineStartAux 0 0 xs

/-- Source `zigjsonapi_column_at`: negative offsets yield 1; otherwise scan
    up to `min length offset` characters for the last newline and return
    `offset - lineStart + 1` (notably independent of clamping in the result). -/
def zigJsonapiColumnAt (text : Str) (offset : Int) : Int :=
  if offset < 0 then 1
  else
    let k := Nat.min text.length offset.toNat
    offset - (zigJsonapiLastLineStart (text.take k) : Int) + 1

theorem zigJsonapi_columnAt_negative (text : Str) (offset : Int)
    (h : offset < 0) :
    zigJsonapiColumnAt text offset = 1 := by
  unfold zigJsonapiColumnAt
  rw [ite_eq_left h]

theorem zigJsonapi_columnAt_noNewline (text : Str)
    (hno : ∀ c ∈ text, c ≠ 10) (offset : Int) (h0 : 0 ≤ offset) :
    zigJsonapiColumnAt text offset = offset + 1 := by
  unfold zigJsonapiColumnAt
  have hnot : ¬ offset < 0 := by omega
  rw [ite_eq_right hnot]
  dsimp only
  have hscan : ∀ (xs : List Nat) (idx ls : Nat), ls = 0 →
      (∀ c ∈ xs, c ≠ 10) →
      zigJsonapiLastLineStartAux idx ls xs = 0 := by
    intro xs
    induction xs with
    | nil => intro idx ls hls _; simp [zigJsonapiLastLineStartAux, hls]
    | cons c cs ih =>
        intro idx ls hls hc
        have hc' : c ≠ 10 := hc c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ 10 := by
          intro x hx
          exact hc x (by simp [hx])
        simp only [zigJsonapiLastLineStartAux]
        rw [ite_eq_right hc']
        exact ih (idx + 1) ls hls hcs
  have hls : zigJsonapiLastLineStart
      (text.take (Nat.min text.length offset.toNat)) = 0 := by
    unfold zigJsonapiLastLineStart
    exact hscan _ 0 0 rfl (by
      intro c hc
      exact hno c (List.mem_of_mem_take hc))
  rw [hls]
  simp

/-- `zigjsonapi_begin_object` etc. after X string-literal brace evaluation:
    `"{{"` is the one-character string `{` and `"}}"` is `}`. -/
def zigJsonapiBeginObject : Str := S "{"
def zigJsonapiEndObject : Str := S "}"
def zigJsonapiBeginArray : Str := S "["
def zigJsonapiEndArray : Str := S "]"

theorem zigJsonapi_tokens :
    zigJsonapiBeginObject = [123] ∧
    zigJsonapiEndObject = [125] ∧
    zigJsonapiBeginArray = [91] ∧
    zigJsonapiEndArray = [93] := by
  decide

/-- Model of `zigjsonapi_object_field` with JSON quoting and stringification
    abstracted by parameters; the source emits `"null"` when encoding fails. -/
def zigJsonapiObjectField (quote : Str → Str)
    (stringify : Str → Option Str) (name value : Str) : Str :=
  quote name ++ [58] ++
    match stringify value with
    | some rendered => rendered
    | none => S "null"

theorem zigJsonapi_objectField_spec (quote : Str → Str)
    (stringify : Str → Option Str) (name value : Str) :
    (∀ rendered : Str, stringify value = some rendered →
      zigJsonapiObjectField quote stringify name value =
        quote name ++ [58] ++ rendered) ∧
    (stringify value = none →
      zigJsonapiObjectField quote stringify name value =
        quote name ++ [58] ++ S "null") := by
  constructor
  · intro rendered h
    simp [zigJsonapiObjectField, h]
  · intro h
    simp [zigJsonapiObjectField, h]

/-! ## ziglit — literal error formatting, string and number literal parsing -/

structure LitError where
  kind : Str
  offset : Nat
  message : Str

structure ParsedCharLiteral where
  success : Bool
  code : Int
  error : LitError

structure StringLitResult where
  success : Bool
  value : Str
  error : LitError

structure NumberLitResult where
  tag : Str
  base : Int
  intValue : Int
  floatValue : Float
  error : LitError

inductive LitRes (α : Type) where
  | ok (value : α)
  | err (problem : LitError)

/-- Public `LitError` constructor: `message` mirrors `kind`. -/
def litError (kind : Str) (offset : Nat) : LitError :=
  { kind := kind, offset := offset, message := kind }

def ziglitErrorOffset (error : LitError) : Nat := error.offset

/-- Decimal model of `format.integer` for the nonnegative offsets carried by
    `LitError`. -/
def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

def ziglitErrorFormat (error : LitError) : Str :=
  error.message ++ S " at " ++ decNat error.offset

/-- Compact boolean matcher used to state concrete parser results. -/
def stringOutcomeMatches (r : StringLitResult) (success : Bool) (value : Str)
    (kind : Str) (offset : Nat) : Bool :=
  r.success == success && r.value == value &&
    r.error.kind == kind && r.error.offset == offset &&
    r.error.message == kind

def numberOutcomeMatches (r : NumberLitResult) (tag : Str) (base : Int)
    (intValue : Int) (kind : Str) (offset : Nat) : Bool :=
  r.tag == tag && r.base == base && r.intValue == intValue &&
    r.error.kind == kind && r.error.offset == offset &&
    r.error.message == kind

def zigLitHexValue (c : Nat) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then Int.ofNat (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then Int.ofNat (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then Int.ofNat (c - 55)
  else -1

def zigLitValidScalar (cp : Nat) : Bool :=
  decide (cp ≤ 1114111 ∧ ¬ (55296 ≤ cp ∧ cp ≤ 57343))

/-- Scan the body of `\u{...}` starting at `j`; returns the code point and
    the next index after `}`. -/
def zigLitScanUnicode (text : Str) (limit : Nat) :
    Nat → Nat → Nat → Nat → LitRes (Nat × Nat)
  | 0, j, _, _ => .err (litError (S "expected_rbrace") j)
  | fuel + 1, j, cp, digits =>
      if j ≥ limit then
        .err (litError (S "expected_rbrace") j)
      else if text.getD j 0 = 125 then
        if digits = 0 then .err (litError (S "expected_rbrace") j)
        else .ok (cp, j + 1)
      else
        let hv := zigLitHexValue (text.getD j 0)
        if hv < 0 then
          .err (litError (S "expected_hex_digit_or_rbrace") j)
        else
          zigLitScanUnicode text limit fuel (j + 1)
            (cp * 16 + hv.toNat) (digits + 1)

/-- Fuel-bounded model of `ziglit_parse_write`'s body loop.  The starting
    fuel `limit + 1` is sufficient because the index advances at least one
    per outer step. -/
def zigLitParseWriteGo (text : Str) (limit : Nat) :
    Nat → Nat → Str → LitRes Str
  | 0, _, acc => .ok acc
  | fuel + 1, i, acc =>
      if i ≥ limit then .ok acc
      else
        let code := text.getD i 0
        if code = 10 then
          .err (litError (S "invalid_character") i)
        else if code = 92 then
          if i + 1 ≥ limit then
            .err (litError (S "invalid_escape_character") i)
          else
            let next := text.getD (i + 1) 0
            if next = 110 then
              zigLitParseWriteGo text limit fuel (i + 2) (acc ++ [10])
            else if next = 114 then
              zigLitParseWriteGo text limit fuel (i + 2) (acc ++ [13])
            else if next = 116 then
              zigLitParseWriteGo text limit fuel (i + 2) (acc ++ [9])
            else if next = 92 then
              zigLitParseWriteGo text limit fuel (i + 2) (acc ++ [92])
            else if next = 39 then
              zigLitParseWriteGo text limit fuel (i + 2) (acc ++ [39])
            else if next = 34 then
              zigLitParseWriteGo text limit fuel (i + 2) (acc ++ [34])
            else if next = 120 then
              if i + 3 ≥ limit then
                .err (litError (S "expected_hex_digit") (i + 2))
              else
                let hi := zigLitHexValue (text.getD (i + 2) 0)
                let lo := zigLitHexValue (text.getD (i + 3) 0)
                if hi < 0 ∨ lo < 0 then
                  .err (litError (S "expected_hex_digit") (i + 2))
                else
                  zigLitParseWriteGo text limit fuel (i + 4)
                    (acc ++ [hi.toNat * 16 + lo.toNat])
            else if next = 117 then
              if i + 2 ≥ limit ∨ text.getD (i + 2) 0 ≠ 123 then
                .err (litError (S "expected_lbrace") (i + 2))
              else
                match zigLitScanUnicode text limit (limit + 1) (i + 3) 0 0 with
                | .err e => .err e
                | .ok res =>
                    if zigLitValidScalar res.1 then
                      zigLitParseWriteGo text limit fuel res.2 (acc ++ [res.1])
                    else
                      .err (litError (S "invalid_unicode_codepoint") (i + 2))
            else
              .err (litError (S "invalid_escape_character") (i + 1))
        else
          zigLitParseWriteGo text limit fuel (i + 1) (acc ++ [code])

def ziglitParseWrite (text : Str) : StringLitResult :=
  if text.length < 2 ∨ text.getD 0 0 ≠ 34 ∨
      text.getD (text.length - 1) 0 ≠ 34 then
    { success := false, value := [],
      error := litError (S "invalid_character") 0 }
  else
    let limit := text.length - 1
    match zigLitParseWriteGo text limit (limit + 1) 1 [] with
    | .ok value =>
        { success := true, value := value, error := litError (S "") 0 }
    | .err problem =>
        { success := false, value := [], error := problem }

/-- Wrapper shape of `ziglit_parse_char_literal` with `zigsrc.parse_char_literal`
    abstracted as a parameter. -/
def ziglitParseCharLiteralWith (parse : Str → LitRes Nat) (text : Str) :
    ParsedCharLiteral :=
  match parse text with
  | .ok ch =>
      { success := true, code := Int.ofNat ch, error := litError (S "") 0 }
  | .err _ =>
      { success := false, code := 0,
        error := litError (S "invalid_char_literal") 0 }

def ziglitDigitValue (code base : Nat) : Int :=
  if 48 ≤ code ∧ code ≤ 57 then
    let v := code - 48
    if v < base then Int.ofNat v else -1
  else if 97 ≤ code ∧ code ≤ 102 then
    let v := code - 87
    if v < base then Int.ofNat v else -1
  else if 65 ≤ code ∧ code ≤ 70 then
    let v := code - 55
    if v < base then Int.ofNat v else -1
  else -1

inductive NumPrefixOut where
  | start (base start : Nat)
  | fail (base : Nat) (problem : LitError)

/-- Prefix handling of `ziglit_parse_number_literal`: empty input, leading
    digit check, base prefixes, uppercase-base rejection, leading-zero rule
    and two-character base-only rejection. -/
def ziglitNumberPrefix (text : Str) : NumPrefixOut :=
  let n := text.length
  if n = 0 then
    .fail 10 (litError (S "invalid_character") 0)
  else
    let c0 := text.getD 0 0
    if c0 < 48 ∨ c0 > 57 then
      .fail 10 (litError (S "invalid_character") 0)
    else if n ≥ 2 ∧ c0 = 48 then
      let c1 := text.getD 1 0
      if c1 = 98 then
        if n = 2 then .fail 2 (litError (S "digit_after_base") 2)
        else .start 2 2
      else if c1 = 111 then
        if n = 2 then .fail 8 (litError (S "digit_after_base") 2)
        else .start 8 2
      else if c1 = 120 then
        if n = 2 then .fail 16 (litError (S "digit_after_base") 2)
        else .start 16 2
      else if c1 = 66 ∨ c1 = 79 ∨ c1 = 88 then
        .fail 10 (litError (S "upper_case_base") 1)
      else if c1 ≠ 46 ∧ c1 ≠ 101 ∧ c1 ≠ 69 then
        .fail 10 (litError (S "leading_zero") 0)
      else .start 10 0
    else .start 10 0

structure NumState where
  base : Nat
  i : Nat
  value : Nat
  overflow : Bool
  floatMode : Bool
  period : Bool
  exponent : Bool
  underscore : Bool
  special : Bool

inductive NumLoopOut where
  | fin (state : NumState)
  | fail (base : Nat) (problem : LitError)

/-- Number-literal body loop mirroring the source's flag state machine. -/
def zigLitNumberLoop (parseFloat : Str → LitRes Float) (text : Str) :
    Nat → NumState → NumLoopOut
  | 0, st => .fin st
  | fuel + 1, st =>
      if st.i ≥ text.length then .fin st
      else
        let ch := text.getD st.i 0
        if ch = 95 then
          if st.i = 2 ∧ st.base ≠ 10 then
            .fail st.base
              (litError (S "invalid_underscore_after_special") st.i)
          else if st.special then
            .fail st.base
              (litError (S "invalid_underscore_after_special") st.i)
          else if st.underscore then
            .fail st.base (litError (S "repeated_underscore") st.i)
          else
            zigLitNumberLoop parseFloat text fuel
              { st with i := st.i + 1, underscore := true }
        else if ch = 46 then
          if st.exponent then
            .fail st.base (litError (S "period_after_exponent") st.i)
          else if st.period then
            .fail st.base (litError (S "duplicate_period") st.i)
          else if st.base = 2 ∨ st.base = 8 then
            .fail st.base (litError (S "invalid_float_base") st.i)
          else
            zigLitNumberLoop parseFloat text fuel
              { st with i := st.i + 1, period := true, floatMode := true,
                        special := true, underscore := false }
        else if ch = 112 ∨ ch = 80 ∨ ch = 101 ∨ ch = 69 then
          if st.base = 16 ∧ (ch = 101 ∨ ch = 69) then
            .fail st.base (litError (S "invalid_digit") st.i)
          else if st.base ≠ 16 ∧ (ch = 112 ∨ ch = 80) then
            .fail st.base (litError (S "invalid_digit") st.i)
          else if st.exponent then
            .fail st.base (litError (S "duplicate_exponent") st.i)
          else
            let st1 :=
              { st with i := st.i + 1, exponent := true, floatMode := true,
                        special := true, underscore := false }
            if st1.i < text.length ∧
                (text.getD st1.i 0 = 43 ∨ text.getD st1.i 0 = 45) then
              let st2 := { st1 with i := st1.i + 1 }
              if st2.i < text.length ∧ text.getD st2.i 0 = 95 then
                .fail st1.base
                  (litError (S "special_after_underscore") st2.i)
              else
                zigLitNumberLoop parseFloat text fuel st2
            else
              zigLitNumberLoop parseFloat text fuel st1
        else if ch = 43 ∨ ch = 45 then
          if st.i = 0 ∨
              (st.i > 0 ∧
                ¬ (text.getD (st.i - 1) 0 = 101 ∨
                   text.getD (st.i - 1) 0 = 69 ∨
                   text.getD (st.i - 1) 0 = 112 ∨
                   text.getD (st.i - 1) 0 = 80)) then
            .fail st.base (litError (S "invalid_exponent_sign") st.i)
          else
            zigLitNumberLoop parseFloat text fuel
              { st with i := st.i + 1, special := true, underscore := false }
        else
          let st1 := { st with special := false, underscore := false }
          if st1.exponent then
            let dv := ziglitDigitValue ch 10
            if dv < 0 then
              .fail st1.base (litError (S "invalid_digit_exponent") st1.i)
            else
              zigLitNumberLoop parseFloat text fuel
                { st1 with i := st1.i + 1 }
          else
            let dv := ziglitDigitValue ch st1.base
            if dv < 0 then
              if st1.floatMode ∧ st1.base = 10 ∧ (ch = 43 ∨ ch = 45) then
                zigLitNumberLoop parseFloat text fuel
                  { st1 with i := st1.i + 1 }
              else
                .fail st1.base (litError (S "invalid_digit") st1.i)
            else
              if st1.floatMode then
                zigLitNumberLoop parseFloat text fuel
                  { st1 with i := st1.i + 1 }
              else
                let dvN := dv.toNat
                if st1.value > (9223372036854775807 - dvN) / st1.base then
                  zigLitNumberLoop parseFloat text fuel
                    { st1 with i := st1.i + 1, overflow := true }
                else
                  zigLitNumberLoop parseFloat text fuel
                    { st1 with i := st1.i + 1,
                               value := st1.value * st1.base + dvN }

def numFailure (base : Nat) (problem : LitError) : NumberLitResult :=
  { tag := S "failure", base := Int.ofNat base, intValue := 0,
    floatValue := 0.0, error := problem }

/-- `ziglit_parse_number_literal` with `zigsrc.parse_float_literal` abstracted
    as `parseFloat`. -/
def ziglitParseNumberLiteralWith (parseFloat : Str → LitRes Float) (text : Str) :
    NumberLitResult :=
  match ziglitNumberPrefix text with
  | .fail base problem => numFailure base problem
  | .start base start =>
      let st0 : NumState :=
        { base := base, i := start, value := 0, overflow := false,
          floatMode := false, period := false, exponent := false,
          underscore := false, special := false }
      match zigLitNumberLoop parseFloat text (text.length + 1) st0 with
      | .fail base problem => numFailure base problem
      | .fin st =>
          if st.underscore then
            numFailure st.base
              (litError (S "trailing_underscore") (text.length - 1))
          else if st.floatMode then
            match parseFloat text with
            | .ok f =>
                { tag := S "float", base := Int.ofNat st.base, intValue := 0,
                  floatValue := f, error := litError (S "") 0 }
            | .err _ =>
                { tag := S "float", base := Int.ofNat st.base, intValue := 0,
                  floatValue := 0.0, error := litError (S "") 0 }
          else if st.overflow then
            { tag := S "big_int", base := Int.ofNat st.base, intValue := 0,
              floatValue := 0.0, error := litError (S "") 0 }
          else
            { tag := S "int", base := Int.ofNat st.base,
              intValue := Int.ofNat st.value, floatValue := 0.0,
              error := litError (S "") 0 }

def ziglitParseFloatModel (_ : Str) : LitRes Float :=
  .err (litError (S "") 0)

def ziglitParseNumberLiteral (text : Str) : NumberLitResult :=
  ziglitParseNumberLiteralWith ziglitParseFloatModel text

theorem zigLit_litError_fields (kind : Str) (offset : Nat) :
    (litError kind offset).kind = kind ∧
    (litError kind offset).message = kind ∧
    (litError kind offset).offset = offset ∧
    ziglitErrorOffset (litError kind offset) = offset := by
  simp [litError, ziglitErrorOffset]

theorem zigLit_errorFormat_spec (error : LitError) :
    ziglitErrorFormat error =
      error.message ++ S " at " ++ decNat error.offset ∧
    ziglitErrorFormat (litError (S "bad") 42) = S "bad at 42" := by
  constructor
  · rfl
  · decide

theorem zigLit_parseWrite_plain :
    stringOutcomeMatches (ziglitParseWrite [34, 34]) true [] [] 0 = true ∧
    stringOutcomeMatches (ziglitParseWrite [34, 97, 98, 99, 34])
      true [97, 98, 99] [] 0 = true := by
  decide

theorem zigLit_parseWrite_escapes :
    stringOutcomeMatches
      (ziglitParseWrite
        [34, 92, 110, 92, 114, 92, 116, 92, 92, 92, 39, 92, 34,
         92, 120, 52, 49, 92, 117, 123, 52, 50, 125, 34])
      true [10, 13, 9, 92, 39, 34, 65, 66] [] 0 = true := by
  decide

theorem zigLit_parseWrite_errors :
    stringOutcomeMatches (ziglitParseWrite [34]) false []
      (S "invalid_character") 0 = true ∧
    stringOutcomeMatches (ziglitParseWrite [97, 98]) false []
      (S "invalid_character") 0 = true ∧
    stringOutcomeMatches (ziglitParseWrite [34, 97, 10, 98, 34]) false []
      (S "invalid_character") 2 = true ∧
    stringOutcomeMatches (ziglitParseWrite [34, 92, 34]) false []
      (S "invalid_escape_character") 1 = true ∧
    stringOutcomeMatches (ziglitParseWrite [34, 92, 113, 34]) false []
      (S "invalid_escape_character") 2 = true ∧
    stringOutcomeMatches (ziglitParseWrite [34, 92, 120, 71, 71, 34]) false []
      (S "expected_hex_digit") 3 = true ∧
    stringOutcomeMatches (ziglitParseWrite [34, 92, 117, 97, 34]) false []
      (S "expected_lbrace") 3 = true ∧
    stringOutcomeMatches
      (ziglitParseWrite [34, 92, 117, 123, 71, 125, 34]) false []
      (S "expected_hex_digit_or_rbrace") 4 = true ∧
    stringOutcomeMatches
      (ziglitParseWrite [34, 92, 117, 123, 125, 34]) false []
      (S "expected_rbrace") 4 = true ∧
    stringOutcomeMatches
      (ziglitParseWrite
        [34, 92, 117, 123, 49, 49, 48, 48, 48, 48, 125, 34]) false []
      (S "invalid_unicode_codepoint") 3 = true ∧
    stringOutcomeMatches
      (ziglitParseWrite
        [34, 92, 117, 123, 68, 56, 48, 48, 125, 34]) false []
      (S "invalid_unicode_codepoint") 3 = true := by
  decide

theorem zigLit_parseCharLiteral_wrapper (parse : Str → LitRes Nat) (text : Str) :
    (∀ ch : Nat, parse text = .ok ch →
      (ziglitParseCharLiteralWith parse text).success = true ∧
      (ziglitParseCharLiteralWith parse text).code = Int.ofNat ch ∧
      (ziglitParseCharLiteralWith parse text).error =
        litError (S "") 0) ∧
    (∀ problem : LitError, parse text = .err problem →
      (ziglitParseCharLiteralWith parse text).success = false ∧
      (ziglitParseCharLiteralWith parse text).code = 0 ∧
      (ziglitParseCharLiteralWith parse text).error =
        litError (S "invalid_char_literal") 0) := by
  constructor
  · intro ch h
    simp [ziglitParseCharLiteralWith, h]
  · intro problem h
    simp [ziglitParseCharLiteralWith, h]

theorem zigLit_parseNumberLiteral_prefix_errors :
    numberOutcomeMatches (ziglitParseNumberLiteral []) (S "failure") 10 0
      (S "invalid_character") 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [97]) (S "failure") 10 0
      (S "invalid_character") 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 88, 49])
      (S "failure") 10 0 (S "upper_case_base") 1 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 49])
      (S "failure") 10 0 (S "leading_zero") 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 98])
      (S "failure") 2 0 (S "digit_after_base") 2 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [49, 95])
      (S "failure") 10 0 (S "trailing_underscore") 1 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [49, 95, 95, 50])
      (S "failure") 10 0 (S "repeated_underscore") 2 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 98, 95, 49])
      (S "failure") 2 0 (S "invalid_underscore_after_special") 2 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [49, 46, 46, 50])
      (S "failure") 10 0 (S "duplicate_period") 2 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 98, 49, 46, 48])
      (S "failure") 2 0 (S "invalid_float_base") 3 = true := by
  decide

theorem zigLit_parseNumberLiteral_results :
    numberOutcomeMatches (ziglitParseNumberLiteral [49, 50, 51])
      (S "int") 10 123 [] 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 98, 49, 48, 49])
      (S "int") 2 5 [] 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 111, 49, 55])
      (S "int") 8 15 [] 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48, 120, 70, 70])
      (S "int") 16 255 [] 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [49, 95, 50])
      (S "int") 10 12 [] 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [48])
      (S "int") 10 0 [] 0 = true ∧
    numberOutcomeMatches
      (ziglitParseNumberLiteral
        [57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57,
         57, 57, 57, 57])
      (S "big_int") 10 0 [] 0 = true ∧
    numberOutcomeMatches (ziglitParseNumberLiteral [49, 101, 51])
      (S "float") 10 0 [] 0 = true := by
  decide

end XDesign.Stdlib.CompatZigMoreB
