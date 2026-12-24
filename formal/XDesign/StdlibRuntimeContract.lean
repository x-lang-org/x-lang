/-
  XDesign.Stdlib.RuntimeContract
  -------------------------------
  Lean model and machine-checked laws for the runtime error/status boundary
  shared by X's standard library `errors.from_runtime`, the runtime abort
  primitive `_runtime_fail`, and the `(found, value)` / `(status, payload)`
  unpacking helpers used by `os`, `io`, `filesystem`, and `process`.

  Source anchors
  * `stdlib/core/lang/errors.x:8-27` — `ErrorKind` and `Error` declarations.
  * `stdlib/core/lang/errors.x:65-80` — `errors_kind_code` (kind -> 0..11).
  * `stdlib/core/lang/errors.x:82-95` — `errors_kind_from_code` (0..10, else other).
  * `stdlib/core/lang/errors.x:97-101` — status convention and
    `errors_from_runtime(status, message) = errors_new(kind_from_code(status - 1),
    message)` with the default `code = 0`.
  * `compiler/lib/runtime_source.ml:4388-4425` — `x_rt_result2`, the shared
    status convention (0 success, non-zero = ErrorKind code + 1), and
    `x_rt_status_from_errno`.
  * `compiler/lib/runtime_source.ml:3477-3483` — `x_builtin_fail` (stderr
    message, `exit(1)`, unreachable `return XV_UNIT`).
  * `stdlib/core/lang/testing.x:11-13` and `stdlib/platform/io/io.x:46-103,
    142-159,190-204,276-284` — `_runtime_fail` guards and status wrappers.
  * `stdlib/platform/os/os.x:27-100`, `stdlib/platform/fs/filesystem.x:38-83,
    173-179,193-219,229-274,276-314`, `stdlib/platform/process/process.x:36-50,
    232-238` — `(found, value)` and `(status, payload)` wrapper shapes.

  Model conventions
  * Statuses are `Int` (X `integer`, signed 64-bit).  `0` is success and any
    non-zero failure status is `kindCode + 1` for statuses 1..12; statuses
    outside that range decode to `ErrorKind.other` exactly as
    `errors_kind_from_code(status - 1)` does.  In particular
    `fromRuntime 0 message` would have kind `other`; wrappers only call it on
    non-zero status.
  * `Error.code` is always `0` for `fromRuntime` because `errors_from_runtime`
    omits the optional `code` argument of `errors_new`.
  * `_runtime_fail` is represented by the two-constructor `RuntimeOutcome`:
    a normal return (`.returned value`) or an abort carrying the panic
    message (`.aborted message`).  `andThen` models statement sequencing:
    the first abort short-circuits the rest of the sequence and propagates its
    message.  The C side effects (`fflush`, stderr text, `exit(1)`) are not
    modelled.
  * `(found, value)` is unpacked into `Option`; `(status, payload)` wrappers
    split on `status == 0` and call `fromRuntime` on failure.  `wrapReadLine`
    models the three-tuple `(status, has_line, data)` form of
    `io_read_line`, with `bytes.to_string` abstracted as a conversion callback.
  * `decodeProcessStatus` models the `(kind, code, stdout, stderr)` payload
    unpacking of `process_run`: only `kind == 1` is a signal, every other kind
    is an exit code.
  * The errno-to-status table reproduces `x_rt_status_from_errno`
    (`runtime_source.ml:4403-4420`) over abstract error-class constructors;
    platform-specific numeric errno values are not assumed.
  * Pure `Result`/`Option` combinator laws already proved in
    `XDesign.Stdlib.Errors`, assertion outcomes in `XDesign.Stdlib.Testing`,
    environment lookup in `XDesign.Stdlib.OS`, and the generic
    `statusResult`/`runtimeErrKind` contracts in `XDesign.Stdlib.IOFSMore` are
    not reproved here.
-/

namespace XDesign.Stdlib.RuntimeContract

/-! ## Error kinds, errors, results, and runtime statuses -/

/-- `choice ErrorKind` (`errors.x:8-21`) in declaration order. -/
inductive ErrorKind where
  | not_found
  | permission_denied
  | already_exists
  | invalid_input
  | invalid_data
  | out_of_range
  | unsupported
  | interrupted
  | would_block
  | io_failure
  | invalid_state
  | other
  deriving Repr, DecidableEq

/-- `record Error { kind, message, code }` (`errors.x:23-27`). -/
structure Error where
  kind : ErrorKind
  message : String
  code : Int := 0
  deriving Repr, DecidableEq

/-- `choice Result<T, E>` (`errors.x:34-37`). -/
inductive Result (α : Type) (ε : Type) where
  | ok (value : α)
  | error (problem : ε)
  deriving Repr, DecidableEq

/-- `errors_new` (`errors.x:39-41`). -/
def errorsNew (kind : ErrorKind) (message : String) (code : Int := 0) : Error :=
  { kind := kind, message := message, code := code }

/-- `errors_kind_code` (`errors.x:65-80`). -/
def kindCode : ErrorKind → Int
  | .not_found => 0
  | .permission_denied => 1
  | .already_exists => 2
  | .invalid_input => 3
  | .invalid_data => 4
  | .out_of_range => 5
  | .unsupported => 6
  | .interrupted => 7
  | .would_block => 8
  | .io_failure => 9
  | .invalid_state => 10
  | .other => 11

/-- `errors_kind_from_code` (`errors.x:82-95`). -/
def kindFromCode (code : Int) : ErrorKind :=
  if code = 0 then .not_found
  else if code = 1 then .permission_denied
  else if code = 2 then .already_exists
  else if code = 3 then .invalid_input
  else if code = 4 then .invalid_data
  else if code = 5 then .out_of_range
  else if code = 6 then .unsupported
  else if code = 7 then .interrupted
  else if code = 8 then .would_block
  else if code = 9 then .io_failure
  else if code = 10 then .invalid_state
  else .other

/-- `errors_kind_from_code(status - 1)`, specialised to the runtime status
domain.  Defined directly so the twelve failure statuses are explicit. -/
def statusToKind (status : Int) : ErrorKind :=
  if status = 1 then .not_found
  else if status = 2 then .permission_denied
  else if status = 3 then .already_exists
  else if status = 4 then .invalid_input
  else if status = 5 then .invalid_data
  else if status = 6 then .out_of_range
  else if status = 7 then .unsupported
  else if status = 8 then .interrupted
  else if status = 9 then .would_block
  else if status = 10 then .io_failure
  else if status = 11 then .invalid_state
  else .other

/-- Failure status convention: `errors_kind_code(kind) + 1` (`errors.x:97-98`). -/
def statusOfKind (kind : ErrorKind) : Int := kindCode kind + 1

/-- Runtime status constants (`errors.x:97-101`, `runtime_source.ml:4401-4402`). -/
def statusSuccess : Int := 0
def statusNotFound : Int := 1
def statusPermissionDenied : Int := 2
def statusAlreadyExists : Int := 3
def statusInvalidInput : Int := 4
def statusInvalidData : Int := 5
def statusOutOfRange : Int := 6
def statusUnsupported : Int := 7
def statusInterrupted : Int := 8
def statusWouldBlock : Int := 9
def statusIoFailure : Int := 10
def statusInvalidState : Int := 11
def statusOther : Int := 12

/-- `errors_from_runtime` (`errors.x:99-101`): message is carried verbatim and
`code` remains the `errors_new` default `0`. -/
def fromRuntime (status : Int) (message : String) : Error :=
  errorsNew (statusToKind status) message

/-! ### Status mapping laws -/

theorem statusToKind_known_low :
    statusToKind statusNotFound = .not_found ∧
    statusToKind statusPermissionDenied = .permission_denied ∧
    statusToKind statusAlreadyExists = .already_exists ∧
    statusToKind statusInvalidInput = .invalid_input ∧
    statusToKind statusInvalidData = .invalid_data ∧
    statusToKind statusOutOfRange = .out_of_range := by
  decide

theorem statusToKind_known_high :
    statusToKind statusUnsupported = .unsupported ∧
    statusToKind statusInterrupted = .interrupted ∧
    statusToKind statusWouldBlock = .would_block ∧
    statusToKind statusIoFailure = .io_failure ∧
    statusToKind statusInvalidState = .invalid_state ∧
    statusToKind statusOther = .other := by
  decide

theorem statusToKind_zero : statusToKind statusSuccess = .other := by
  decide

theorem statusToKind_outside (status : Int)
    (h : status ≤ statusSuccess ∨ statusOther < status) :
    statusToKind status = .other := by
  unfold statusToKind
  unfold statusSuccess statusOther at h
  by_cases h1 : status = 1
  · rcases h with h | h <;> omega
  by_cases h2 : status = 2
  · rcases h with h | h <;> omega
  by_cases h3 : status = 3
  · rcases h with h | h <;> omega
  by_cases h4 : status = 4
  · rcases h with h | h <;> omega
  by_cases h5 : status = 5
  · rcases h with h | h <;> omega
  by_cases h6 : status = 6
  · rcases h with h | h <;> omega
  by_cases h7 : status = 7
  · rcases h with h | h <;> omega
  by_cases h8 : status = 8
  · rcases h with h | h <;> omega
  by_cases h9 : status = 9
  · rcases h with h | h <;> omega
  by_cases h10 : status = 10
  · rcases h with h | h <;> omega
  by_cases h11 : status = 11
  · rcases h with h | h <;> omega
  simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11]

theorem statusToKind_statusOfKind (kind : ErrorKind) :
    statusToKind (statusOfKind kind) = kind := by
  cases kind <;> decide

theorem statusOfKind_statusToKind (status : Int) :
    statusOfKind (statusToKind status) =
      if 1 ≤ status ∧ status ≤ statusOther then status else statusOther := by
  by_cases h1 : status = 1
  · subst status; decide
  by_cases h2 : status = 2
  · subst status; decide
  by_cases h3 : status = 3
  · subst status; decide
  by_cases h4 : status = 4
  · subst status; decide
  by_cases h5 : status = 5
  · subst status; decide
  by_cases h6 : status = 6
  · subst status; decide
  by_cases h7 : status = 7
  · subst status; decide
  by_cases h8 : status = 8
  · subst status; decide
  by_cases h9 : status = 9
  · subst status; decide
  by_cases h10 : status = 10
  · subst status; decide
  by_cases h11 : status = 11
  · subst status; decide
  by_cases h12 : status = 12
  · subst status; decide
  have hout : status ≤ statusSuccess ∨ statusOther < status := by
    unfold statusSuccess statusOther
    omega
  have hkind := statusToKind_outside status hout
  have hcond : ¬ (1 ≤ status ∧ status ≤ statusOther) := by
    unfold statusOther
    omega
  rw [hkind]
  simp only [statusOfKind, kindCode]
  rw [ite_eq_right hcond]
  rfl

theorem statusOfKind_range (kind : ErrorKind) :
    1 ≤ statusOfKind kind ∧ statusOfKind kind ≤ statusOther := by
  cases kind <;> decide

theorem statusOfKind_injective {a b : ErrorKind}
    (h : statusOfKind a = statusOfKind b) : a = b := by
  cases a <;> cases b <;> simp [statusOfKind, kindCode] at h ⊢

theorem statusToKind_injective_on_failures {s t : Int}
    (hs1 : 1 ≤ s) (hs2 : s ≤ statusOther)
    (ht1 : 1 ≤ t) (ht2 : t ≤ statusOther)
    (h : statusToKind s = statusToKind t) : s = t := by
  have hs := congrArg statusOfKind h
  rw [statusOfKind_statusToKind, statusOfKind_statusToKind] at hs
  have hsc : 1 ≤ s ∧ s ≤ statusOther := ⟨hs1, hs2⟩
  have htc : 1 ≤ t ∧ t ≤ statusOther := ⟨ht1, ht2⟩
  simp only [hsc, htc, and_self, ite_true] at hs
  exact hs

/-! ## `errors.from_runtime` contract -/

theorem fromRuntime_kind (status : Int) (message : String) :
    (fromRuntime status message).kind = statusToKind status := rfl

theorem fromRuntime_message (status : Int) (message : String) :
    (fromRuntime status message).message = message := rfl

theorem fromRuntime_code (status : Int) (message : String) :
    (fromRuntime status message).code = 0 := rfl

theorem fromRuntime_statusOfKind (kind : ErrorKind) (message : String) :
    fromRuntime (statusOfKind kind) message =
      { kind := kind, message := message, code := 0 } := by
  unfold fromRuntime errorsNew
  rw [statusToKind_statusOfKind]

theorem fromRuntime_zero (message : String) :
    fromRuntime statusSuccess message =
      { kind := .other, message := message, code := 0 } := by
  unfold fromRuntime errorsNew
  rw [statusToKind_zero]

/-! ## Runtime errno-to-status mapper (`runtime_source.ml:4403-4420`) -/

/-- Abstract classes for the errno cases named by `x_rt_status_from_errno`. -/
inductive ErrnoClass where
  | enoent
  | eacces
  | eperm
  | eexist
  | einval
  | erange
  | enosys
  | eintr
  | eagain
  | ewouldblock
  | other
  deriving Repr, DecidableEq

/-- Exact table of `x_rt_status_from_errno`: named errno cases map to the
failure status constants; every other errno maps to `io_failure` status 10. -/
def statusFromErrno : ErrnoClass → Int
  | .enoent => statusNotFound
  | .eacces => statusPermissionDenied
  | .eperm => statusPermissionDenied
  | .eexist => statusAlreadyExists
  | .einval => statusInvalidInput
  | .erange => statusOutOfRange
  | .enosys => statusUnsupported
  | .eintr => statusInterrupted
  | .eagain => statusWouldBlock
  | .ewouldblock => statusWouldBlock
  | .other => statusIoFailure

/-- The `ErrorKind` each errno class should decode to via `fromRuntime`. -/
def errnoKind : ErrnoClass → ErrorKind
  | .enoent => .not_found
  | .eacces => .permission_denied
  | .eperm => .permission_denied
  | .eexist => .already_exists
  | .einval => .invalid_input
  | .erange => .out_of_range
  | .enosys => .unsupported
  | .eintr => .interrupted
  | .eagain => .would_block
  | .ewouldblock => .would_block
  | .other => .io_failure

theorem statusFromErrno_table :
    statusFromErrno .enoent = 1 ∧
    statusFromErrno .eacces = 2 ∧
    statusFromErrno .eperm = 2 ∧
    statusFromErrno .eexist = 3 ∧
    statusFromErrno .einval = 4 ∧
    statusFromErrno .erange = 6 ∧
    statusFromErrno .enosys = 7 ∧
    statusFromErrno .eintr = 8 ∧
    statusFromErrno .eagain = 9 ∧
    statusFromErrno .ewouldblock = 9 ∧
    statusFromErrno .other = 10 := by
  decide

theorem statusFromErrno_range (e : ErrnoClass) :
    1 ≤ statusFromErrno e ∧ statusFromErrno e ≤ statusIoFailure := by
  cases e <;> decide

theorem statusFromErrno_kind (e : ErrnoClass) :
    statusToKind (statusFromErrno e) = errnoKind e := by
  cases e <;> decide

/-! ## `(found, value)` unpacking for Option wrappers -/

/-- `let (found, value) = ...; if found then Option.some(value) else Option.none`
as in `os_environment` (`os.x:27-33`) and `os_home_directory` (`os.x:82-88`). -/
def unpackFound {α : Type} (found : Bool) (value : α) : Option α :=
  if found = true then some value else none

theorem unpackFound_true {α : Type} (value : α) :
    unpackFound true value = some value := by
  simp [unpackFound]

theorem unpackFound_false {α : Type} (value : α) :
    unpackFound false value = none := by
  simp [unpackFound]

theorem unpackFound_eq_some_iff {α : Type} (found : Bool) (value x : α) :
    unpackFound found value = some x ↔ found = true ∧ value = x := by
  cases found <;> simp [unpackFound]

theorem unpackFound_eq_none_iff {α : Type} (found : Bool) (value : α) :
    unpackFound found value = none ↔ found = false := by
  cases found <;> simp [unpackFound]

theorem unpackFound_isSome {α : Type} (found : Bool) (value : α) :
    (unpackFound found value).isSome = found := by
  cases found <;> simp [unpackFound]

/-! ## `(status, payload)` Result wrappers for os/io/filesystem/process -/

/-- Generic status/payload unpacker: `status == 0` yields the decoded payload,
any failure status yields `errors.from_runtime(status, err payload)`. -/
def wrapStatus {α β : Type} (ok : α → β) (err : α → String)
    (status : Int) (payload : α) : Result β Error :=
  if status = 0 then Result.ok (ok payload)
  else Result.error (fromRuntime status (err payload))

/-- Unit-returning wrappers (`os_set_environment`, `filesystem_write_bytes`,
`io_flush`, `io_close`, ...): payload is used only as the error message. -/
def wrapUnit (status : Int) (payload : String) : Result Unit Error :=
  wrapStatus (fun _ => ()) (fun msg => msg) status payload

/-- Payload-as-value wrappers (`os_current_directory`, `os_executable_path`,
`filesystem_read_bytes` when payload is abstracted to the same carrier type). -/
def wrapString (status : Int) (payload : String) : Result String Error :=
  wrapStatus id id status payload

theorem wrapStatus_ok_value {α β : Type} (ok : α → β) (err : α → String)
    (payload : α) :
    wrapStatus ok err statusSuccess payload = Result.ok (ok payload) := by
  unfold wrapStatus statusSuccess
  rw [ite_eq_left rfl]

theorem wrapStatus_ok_iff {α β : Type} (ok : α → β) (err : α → String)
    (status : Int) (payload : α) :
    (∃ v : β, wrapStatus ok err status payload = Result.ok v) ↔
      status = statusSuccess := by
  unfold wrapStatus statusSuccess
  by_cases h : status = 0
  · rw [ite_eq_left h]
    exact ⟨fun _ => h, fun _ => ⟨ok payload, rfl⟩⟩
  · rw [ite_eq_right h]
    constructor
    · rintro ⟨v, hv⟩
      cases hv
    · intro hs
      exact absurd hs h

theorem wrapStatus_error_eq {α β : Type} (ok : α → β) (err : α → String)
    (status : Int) (payload : α) (h : status ≠ 0) :
    wrapStatus ok err status payload =
      Result.error (fromRuntime status (err payload)) := by
  unfold wrapStatus
  rw [ite_eq_right h]

theorem wrapUnit_ok_iff (status : Int) (payload : String) :
    wrapUnit status payload = Result.ok () ↔ status = statusSuccess := by
  unfold wrapUnit wrapStatus statusSuccess
  by_cases h : status = 0
  · rw [ite_eq_left h]
    simp [h]
  · rw [ite_eq_right h]
    simp [h]

theorem wrapUnit_error_contract (status : Int) (payload : String)
    (h : status ≠ 0) :
    wrapUnit status payload =
      Result.error { kind := statusToKind status, message := payload, code := 0 } := by
  unfold wrapUnit wrapStatus
  rw [ite_eq_right h]
  rfl

theorem wrapString_eq_ok_iff (status : Int) (payload v : String) :
    wrapString status payload = Result.ok v ↔
      status = statusSuccess ∧ payload = v := by
  unfold wrapString wrapStatus statusSuccess
  by_cases h : status = 0
  · rw [ite_eq_left h]
    constructor
    · intro hv
      injection hv with hpv
      exact ⟨h, hpv⟩
    · rintro ⟨_, hpv⟩
      rw [hpv]
      rfl
  · rw [ite_eq_right h]
    constructor
    · intro hv
      cases hv
    · rintro ⟨hs, _⟩
      exact absurd hs h

theorem wrapString_error_contract (status : Int) (payload : String)
    (h : status ≠ 0) :
    wrapString status payload =
      Result.error { kind := statusToKind status, message := payload, code := 0 } := by
  unfold wrapString wrapStatus
  rw [ite_eq_right h]
  rfl

/-! ## Validation-first composition and multi-field runtime wrappers -/

/-- Validation before a runtime call (`filesystem_open`, `filesystem.x:38-83`):
a validation error wins; otherwise the runtime result is returned. -/
def composeValidation {β : Type} (check : Result Unit Error)
    (runtimeResult : Result β Error) : Result β Error :=
  match check with
  | Result.ok _ => runtimeResult
  | Result.error e => Result.error e

theorem composeValidation_error {β : Type} (check : Result Unit Error)
    (e : Error) (runtimeResult : Result β Error)
    (h : check = Result.error e) :
    composeValidation check runtimeResult = Result.error e := by
  unfold composeValidation
  rw [h]

theorem composeValidation_ok {β : Type} (check : Result Unit Error)
    (runtimeResult : Result β Error) (h : check = Result.ok ()) :
    composeValidation check runtimeResult = runtimeResult := by
  unfold composeValidation
  rw [h]

/-- `io_read_line` (`io.x:142-159`) three-tuple wrapper: a non-zero status is
an error, `has_line = false` is EOF (`Option.none`), otherwise the data is
converted and a conversion error is propagated. -/
def wrapReadLine (status : Int) (hasLine : Bool) (data : String)
    (convert : String → Result String Error) : Result (Option String) Error :=
  if status ≠ 0 then Result.error (fromRuntime status data)
  else if hasLine = true then
    match convert data with
    | Result.ok text => Result.ok (some text)
    | Result.error e => Result.error e
  else Result.ok none

theorem wrapReadLine_status_error (status : Int) (hasLine : Bool)
    (data : String) (convert : String → Result String Error)
    (h : status ≠ 0) :
    wrapReadLine status hasLine data convert =
      Result.error (fromRuntime status data) := by
  unfold wrapReadLine
  rw [ite_eq_left h]

theorem wrapReadLine_eof_none (status : Int) (data : String)
    (convert : String → Result String Error)
    (hstatus : status = statusSuccess) (hline : hasLine = false) :
    wrapReadLine status hasLine data convert = Result.ok none := by
  subst status
  unfold wrapReadLine statusSuccess
  simp [hline]

theorem wrapReadLine_convert_ok (status : Int) (data text : String)
    (convert : String → Result String Error)
    (hstatus : status = statusSuccess) (hline : hasLine = true)
    (hconv : convert data = Result.ok text) :
    wrapReadLine status hasLine data convert = Result.ok (some text) := by
  subst status
  unfold wrapReadLine statusSuccess
  simp [hline, hconv]

theorem wrapReadLine_convert_error (status : Int) (data : String)
    (convert : String → Result String Error) (e : Error)
    (hstatus : status = statusSuccess) (hline : hasLine = true)
    (hconv : convert data = Result.error e) :
    wrapReadLine status hasLine data convert = Result.error e := by
  subst status
  unfold wrapReadLine statusSuccess
  simp [hline, hconv]

theorem wrapReadLine_ok_some_iff (status : Int) (hasLine : Bool)
    (data text : String) (convert : String → Result String Error) :
    wrapReadLine status hasLine data convert = Result.ok (some text) ↔
      status = statusSuccess ∧ hasLine = true ∧ convert data = Result.ok text := by
  unfold wrapReadLine statusSuccess
  by_cases hs : status = 0
  · rw [ite_eq_right (show ¬ status ≠ 0 from fun h => h hs)]
    by_cases hl : hasLine = true
    · rw [ite_eq_left hl]
      cases hc : convert data with
      | ok t => simp [hs, hl]
      | error e => simp [hs, hl]
    · rw [ite_eq_right hl]
      simp [hs, hl]
  · rw [ite_eq_left hs]
    simp [hs]

/-- `process_run` (`process.x:36-50`) payload unpacking: `kind == 1` is a
signal, every other kind (including 0) is an exit status. -/
inductive ProcessStatus where
  | exited (code : Int)
  | signaled (signal : Int)
  deriving Repr, DecidableEq

def decodeProcessStatus (kind code : Int) : ProcessStatus :=
  if kind = 1 then ProcessStatus.signaled code else ProcessStatus.exited code

theorem decodeProcessStatus_kind_one (code : Int) :
    decodeProcessStatus 1 code = ProcessStatus.signaled code := by
  simp [decodeProcessStatus]

theorem decodeProcessStatus_not_one (kind code : Int) (h : kind ≠ 1) :
    decodeProcessStatus kind code = ProcessStatus.exited code := by
  unfold decodeProcessStatus
  rw [ite_eq_right h]

/-! ## Runtime abort outcome for `_runtime_fail` -/

/-- Observable result of executing a runtime primitive: normal return or an
abort carrying the `_runtime_fail` message. -/
inductive RuntimeOutcome (α : Type) where
  | returned (value : α)
  | aborted (message : String)
  deriving Repr, DecidableEq

/-- `_runtime_fail(message)` (`runtime_source.ml:3477-3483`). -/
def runtimeFail {α : Type} (message : String) : RuntimeOutcome α :=
  .aborted message

/-- Statement sequencing: an abort short-circuits everything that follows. -/
def andThen {α β : Type} (outcome : RuntimeOutcome α)
    (next : α → RuntimeOutcome β) : RuntimeOutcome β :=
  match outcome with
  | .returned value => next value
  | .aborted message => .aborted message

/-- The positive-capacity guard used by `io_buffered_reader`,
`io_buffered_read`, and `io_buffered_writer`
(`io.x:190-204,276-284`): non-positive input aborts via `_runtime_fail`. -/
def positiveGuard (n : Int) (message : String) : RuntimeOutcome Unit :=
  if n ≤ 0 then .aborted message else .returned ()

/-- `testing_fail` (`testing.x:11-13`) calls `_runtime_fail(message)`. -/
def testingFail (message : String) : RuntimeOutcome Unit :=
  runtimeFail message

theorem runtimeFail_never_returned {α : Type} (message : String) (value : α) :
    runtimeFail message ≠ RuntimeOutcome.returned value := by
  intro h
  cases h

theorem andThen_returned {α β : Type} (value : α)
    (next : α → RuntimeOutcome β) :
    andThen (.returned value) next = next value := rfl

theorem andThen_aborted {α β : Type} (message : String)
    (next : α → RuntimeOutcome β) :
    andThen (.aborted message) next = .aborted message := rfl

theorem andThen_assoc {α β γ : Type} (outcome : RuntimeOutcome α)
    (f : α → RuntimeOutcome β) (g : β → RuntimeOutcome γ) :
    andThen (andThen outcome f) g =
      andThen outcome (fun value => andThen (f value) g) := by
  cases outcome with
  | returned value => rfl
  | aborted message => rfl

theorem positiveGuard_laws (n : Int) (message : String) :
    (n ≤ 0 → positiveGuard n message = .aborted message) ∧
    (0 < n → positiveGuard n message = .returned ()) := by
  constructor
  · intro h
    unfold positiveGuard
    rw [ite_eq_left h]
  · intro h
    unfold positiveGuard
    have hnot : ¬ n ≤ 0 := by omega
    rw [ite_eq_right hnot]

theorem testingFail_aborts (message : String) :
    testingFail message = .aborted message := rfl

end XDesign.Stdlib.RuntimeContract
