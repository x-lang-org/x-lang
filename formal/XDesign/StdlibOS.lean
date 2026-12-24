/-
  XDesign.Stdlib.OS
  -----------------
  Lean model and proofs for the process-environment and platform-description
  helpers of the X standard library module `stdlib/platform/os/os.x`
  (module `os`), one of the nineteen modules in the stage0 compiler closure.

  Model conventions
  * `Env` is an ordered list of `(name, value)` bindings, most recent first.
    This abstracts the operating-system environment block read and written by
    the `_runtime_os_environment` / `_runtime_os_set_environment` /
    `_runtime_os_remove_environment` primitives: the lookup order is the
    observable contract, not the OS-specific storage.
  * `envLookup` is `os_environment` (first binding for a name wins, or
    `none`); `envPresent` is `os_environment_present`; `envOr` is
    `os_environment_or`; `envEquals` is `os_environment_equals`.
  * `envSet` is `os_set_environment` (prepends a binding so the new value
    shadows earlier ones) and `envRemove` is `os_remove_environment`
    (drops every binding with that name).  The `Result` success/failure
    status returned by the runtime primitives is abstracted away as an
    always-succeeds model; failure paths are recorded in the ledger.
  * `Platform` mirrors the five fields of the X record `Platform`;
    `isWindows` / `isLinux` / `isMacos` / `isUnix` mirror `os_is_*`, which
    compare `name` (or `family`) against string constants.
  * Runtime values such as program name, arguments, process id, current
    working directory, executable path, available parallelism and exit are
    not modelled; they are supplied by the OS rather than computed by the
    pure X helpers.
-/

namespace XDesign.Stdlib.OS

/-- Ordered environment bindings, most recent first. -/
abbrev Env := List (String × String)

/-- `os_environment`: look up the first binding of `key`. -/
def envLookup : Env → String → Option String
  | [], _ => none
  | (name, value) :: rest, key =>
      if name = key then some value else envLookup rest key

/-- `os_environment_present`. -/
def envPresent (env : Env) (key : String) : Bool :=
  (envLookup env key).isSome

/-- `os_environment_or`. -/
def envOr (env : Env) (key fallback : String) : String :=
  (envLookup env key).getD fallback

/-- `os_environment_equals`. -/
def envEquals (env : Env) (key expected : String) : Bool :=
  match envLookup env key with
  | some value => value == expected
  | none => false

/-- `os_set_environment`: new binding shadows older bindings of the same name. -/
def envSet (env : Env) (key value : String) : Env :=
  (key, value) :: env

/-- `os_remove_environment`: drop every binding with the given name. -/
def envRemove : Env → String → Env
  | [], _ => []
  | (name, value) :: rest, key =>
      if name = key then envRemove rest key
      else (name, value) :: envRemove rest key

/-! ### Environment lookup -/

theorem envLookup_nil (key : String) : envLookup [] key = none := rfl

theorem envLookup_cons_eq {name value key : String} {rest : Env} (h : name = key) :
    envLookup ((name, value) :: rest) key = some value := by
  simp [envLookup, h]

theorem envLookup_cons_ne {name value key : String} {rest : Env} (h : name ≠ key) :
    envLookup ((name, value) :: rest) key = envLookup rest key := by
  simp [envLookup, h]

theorem envLookup_some_mem : ∀ (env : Env) (key value : String),
    envLookup env key = some value → (key, value) ∈ env
  | [], _, _, h => by simp [envLookup] at h
  | (name, v) :: rest, key, value, h => by
      unfold envLookup at h
      by_cases he : name = key
      · rw [ite_eq_left he] at h
        injection h with hv
        rw [List.mem_cons]
        exact Or.inl (Prod.ext he.symm hv.symm)
      · rw [ite_eq_right he] at h
        have ih := envLookup_some_mem rest key value h
        rw [List.mem_cons]
        exact Or.inr ih

theorem envLookup_none_iff : ∀ (env : Env) (key : String),
    envLookup env key = none ↔ ∀ value, (key, value) ∉ env
  | [], key => by simp [envLookup]
  | (name, v) :: rest, key => by
      unfold envLookup
      by_cases he : name = key
      · rw [ite_eq_left he]
        have hmem : (key, v) ∈ (name, v) :: rest :=
          List.mem_cons.mpr (Or.inl (Prod.ext he.symm rfl))
        constructor
        · intro h
          cases h
        · intro h
          exact False.elim (h v hmem)
      · rw [ite_eq_right he]
        rw [envLookup_none_iff rest key]
        constructor
        · intro h value hmem
          rw [List.mem_cons] at hmem
          rcases hmem with heq | hrest
          · exact he (congrArg Prod.fst heq).symm
          · exact h value hrest
        · intro h value hrest
          exact h value (List.mem_cons.mpr (Or.inr hrest))

/-! ### Presentation, fallback and equality -/

theorem envPresent_eq_true_iff (env : Env) (key : String) :
    envPresent env key = true ↔ ∃ value, envLookup env key = some value := by
  unfold envPresent
  rw [Option.isSome_iff_exists]

theorem envPresent_eq_false_iff (env : Env) (key : String) :
    envPresent env key = false ↔ envLookup env key = none := by
  unfold envPresent
  cases envLookup env key <;> simp

theorem envOr_some (env : Env) (key value fallback : String)
    (h : envLookup env key = some value) :
    envOr env key fallback = value := by
  simp [envOr, h]

theorem envOr_none (env : Env) (key fallback : String)
    (h : envLookup env key = none) :
    envOr env key fallback = fallback := by
  simp [envOr, h]

theorem envEquals_true_iff (env : Env) (key expected : String) :
    envEquals env key expected = true ↔ envLookup env key = some expected := by
  unfold envEquals
  cases h : envLookup env key with
  | none => simp
  | some value =>
      rw [beq_iff_eq]
      constructor
      · intro hv
        rw [hv]
      · intro hsome
        injection hsome with hval

/-! ### Setting a variable -/

theorem envLookup_set_same (env : Env) (key value : String) :
    envLookup (envSet env key value) key = some value := by
  simp [envSet, envLookup]

theorem envLookup_set_ne (env : Env) {key other : String} (value : String)
    (h : other ≠ key) :
    envLookup (envSet env key value) other = envLookup env other := by
  have hne : key ≠ other := fun hk => h hk.symm
  simp [envSet, envLookup, hne]

theorem envSet_twice_lookup (env : Env) (key v1 v2 : String) :
    envLookup (envSet (envSet env key v1) key v2) key = some v2 :=
  envLookup_set_same (envSet env key v1) key v2

theorem envPresent_set_same (env : Env) (key value : String) :
    envPresent (envSet env key value) key = true := by
  unfold envPresent
  rw [envLookup_set_same]
  rfl

theorem envOr_set_same (env : Env) (key value fallback : String) :
    envOr (envSet env key value) key fallback = value :=
  envOr_some (envSet env key value) key value fallback
    (envLookup_set_same env key value)

theorem envEquals_set_same (env : Env) (key value : String) :
    envEquals (envSet env key value) key value = true :=
  (envEquals_true_iff (envSet env key value) key value).mpr
    (envLookup_set_same env key value)

/-! ### Removing a variable -/

theorem envRemove_nil (key : String) : envRemove [] key = [] := rfl

theorem envLookup_remove_same : ∀ (env : Env) (key : String),
    envLookup (envRemove env key) key = none
  | [], _ => rfl
  | (name, v) :: rest, key => by
      unfold envRemove
      by_cases he : name = key
      · rw [ite_eq_left he]
        exact envLookup_remove_same rest key
      · rw [ite_eq_right he]
        rw [envLookup_cons_ne he]
        exact envLookup_remove_same rest key

theorem envLookup_remove_ne : ∀ (env : Env) {key other : String},
    other ≠ key →
    envLookup (envRemove env key) other = envLookup env other
  | [], _, _, _ => rfl
  | (name, v) :: rest, key, other, h => by
      unfold envRemove
      by_cases he : name = key
      · rw [ite_eq_left he]
        rw [envLookup_remove_ne rest (key := key) (other := other) h]
        have hno : name ≠ other := by
          intro hno
          exact h (hno.symm.trans he)
        rw [envLookup_cons_ne hno]
      · rw [ite_eq_right he]
        by_cases hno : name = other
        · rw [envLookup_cons_eq hno, envLookup_cons_eq hno]
        · rw [envLookup_cons_ne hno, envLookup_cons_ne hno]
          exact envLookup_remove_ne rest (key := key) (other := other) h

theorem envPresent_remove_same (env : Env) (key : String) :
    envPresent (envRemove env key) key = false := by
  unfold envPresent
  rw [envLookup_remove_same]
  rfl

theorem envRemove_set_ne (env : Env) {key other : String} (value : String)
    (h : other ≠ key) :
    envLookup (envRemove (envSet env key value) other) key = some value := by
  rw [envLookup_remove_ne (envSet env key value) (key := other) (other := key)
    (fun hk => h hk.symm)]
  exact envLookup_set_same env key value

/-! ### Platform description -/

/-- X record `Platform` (`os_platform`). -/
structure Platform where
  name : String
  architecture : String
  pointerBits : Nat
  endian : String
  family : String
  deriving Repr, DecidableEq

/-- `os_is_windows`. -/
def isWindows (p : Platform) : Bool := p.name == "windows"

/-- `os_is_linux`. -/
def isLinux (p : Platform) : Bool := p.name == "linux"

/-- `os_is_macos`. -/
def isMacos (p : Platform) : Bool := p.name == "macos"

/-- `os_is_unix`. -/
def isUnix (p : Platform) : Bool := p.family == "unix"

theorem isWindows_true_iff (p : Platform) :
    isWindows p = true ↔ p.name = "windows" := by
  unfold isWindows
  rw [beq_iff_eq]

theorem isLinux_true_iff (p : Platform) :
    isLinux p = true ↔ p.name = "linux" := by
  unfold isLinux
  rw [beq_iff_eq]

theorem isMacos_true_iff (p : Platform) :
    isMacos p = true ↔ p.name = "macos" := by
  unfold isMacos
  rw [beq_iff_eq]

theorem isUnix_true_iff (p : Platform) :
    isUnix p = true ↔ p.family = "unix" := by
  unfold isUnix
  rw [beq_iff_eq]

theorem isWindows_not_linux (p : Platform) (h : isWindows p = true) :
    isLinux p = false := by
  have hn : p.name = "windows" := (isWindows_true_iff p).mp h
  unfold isLinux
  rw [hn]
  decide

theorem isWindows_not_macos (p : Platform) (h : isWindows p = true) :
    isMacos p = false := by
  have hn : p.name = "windows" := (isWindows_true_iff p).mp h
  unfold isMacos
  rw [hn]
  decide

theorem isLinux_not_macos (p : Platform) (h : isLinux p = true) :
    isMacos p = false := by
  have hn : p.name = "linux" := (isLinux_true_iff p).mp h
  unfold isMacos
  rw [hn]
  decide

theorem isWindows_name_ne_linux (p : Platform) (h : isWindows p = true) :
    p.name ≠ "linux" := by
  intro hn
  have hw : p.name = "windows" := (isWindows_true_iff p).mp h
  rw [hn] at hw
  exact absurd hw (by decide)

end XDesign.Stdlib.OS
