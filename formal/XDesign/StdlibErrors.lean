/-
  XDesign.Stdlib.Errors
  ---------------------
  Lean model and algebraic laws for the pure parts of X's `errors` module
  (`stdlib/core/lang/errors.x`): the `Option<T>` / `Result<T, E>` combinators,
  `ErrorKind` code mapping, and the `errors_*` helpers.

  X's `Option<T>` is modelled by Lean's `Option`, X's `Result<T, E>` by the
  local `Result` inductive below (matching constructor and field names), and
  X's `ErrorKind` by the twelve-constructor `ErrorKind` inductive in source
  order.  Messages are `String`s and codes are `Int` (X integers are signed
  64-bit), but only the kind mapping is analysed arithmetically here.
-/
namespace XDesign.Stdlib.Errors

/-- X `choice Result<T, E> { ok(value: T), error(problem: E) }`. -/
inductive Result (α : Type u) (ε : Type v) where
  | ok (value : α)
  | error (problem : ε)
  deriving Repr, DecidableEq

/-- X `choice ErrorKind` in declaration order. -/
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

/-- X `record Error { kind: ErrorKind, message: string, code: integer }`. -/
structure Error where
  kind : ErrorKind
  message : String
  code : Int := 0
  deriving Repr, DecidableEq

/-- `errors_new` (`errors.x:39`). -/
def errors_new (kind : ErrorKind) (message : String) (code : Int := 0) : Error :=
  { kind := kind, message := message, code := code }

/-- `errors_kind_code` (`errors.x:65`). -/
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

/-- `errors_kind_from_code` (`errors.x:82`).  Codes outside `0..11` map to `other`. -/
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

theorem kindFromCode_kindCode (k : ErrorKind) : kindFromCode (kindCode k) = k := by
  cases k <;> rfl

theorem kindFromCode_other (code : Int) (h0 : code ≠ 0) (h1 : code ≠ 1) (h2 : code ≠ 2)
    (h3 : code ≠ 3) (h4 : code ≠ 4) (h5 : code ≠ 5) (h6 : code ≠ 6) (h7 : code ≠ 7)
    (h8 : code ≠ 8) (h9 : code ≠ 9) (h10 : code ≠ 10) :
    kindFromCode code = .other := by
  simp [kindFromCode, h0, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10]

/-- Range theorem for the decoding direction: valid codes round-trip, all others become `other`. -/
theorem kindCode_kindFromCode (code : Int) :
    kindCode (kindFromCode code) = if 0 ≤ code ∧ code ≤ 11 then code else 11 := by
  unfold kindFromCode
  by_cases h0 : code = 0
  · subst h0; simp [kindCode]
  by_cases h1 : code = 1
  · subst h1; simp [kindCode]
  by_cases h2 : code = 2
  · subst h2; simp [kindCode]
  by_cases h3 : code = 3
  · subst h3; simp [kindCode]
  by_cases h4 : code = 4
  · subst h4; simp [kindCode]
  by_cases h5 : code = 5
  · subst h5; simp [kindCode]
  by_cases h6 : code = 6
  · subst h6; simp [kindCode]
  by_cases h7 : code = 7
  · subst h7; simp [kindCode]
  by_cases h8 : code = 8
  · subst h8; simp [kindCode]
  by_cases h9 : code = 9
  · subst h9; simp [kindCode]
  by_cases h10 : code = 10
  · subst h10; simp [kindCode]
  simp only [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, kindCode, ↓reduceIte]
  by_cases h : 0 ≤ code ∧ code ≤ 11
  · simp only [h]
    omega
  · simp [h]

/-- `errors_is_ok` (`errors.x:43`). -/
def is_ok {α ε} : Result α ε → Bool
  | .ok _ => true
  | .error _ => false

/-- `errors_is_error` (`errors.x:54`). -/
def is_error {α ε} : Result α ε → Bool
  | .ok _ => false
  | .error _ => true

/-- `errors_value_or` (`errors.x:114`). -/
def value_or {α ε} (fallback : α) : Result α ε → α
  | .ok v => v
  | .error _ => fallback

/-- `errors_result_map` (`errors.x:187`). -/
def result_map {α β ε} (f : α → β) : Result α ε → Result β ε
  | .ok v => .ok (f v)
  | .error e => .error e

/-- `errors_result_map_error` (`errors.x:198`). -/
def result_map_error {α ε ζ} (f : ε → ζ) : Result α ε → Result α ζ
  | .ok v => .ok v
  | .error e => .error (f e)

/-- `errors_result_and_then` (`errors.x:209`). -/
def result_and_then {α β ε} (f : α → Result β ε) : Result α ε → Result β ε
  | .ok v => f v
  | .error e => .error e

/-- `errors_result_map_or` (`errors.x:220`). -/
def result_map_or {α β ε} (fallback : β) (f : α → β) : Result α ε → β
  | .ok v => f v
  | .error _ => fallback

/-- `errors_result_err` (`errors.x:231`). -/
def result_err {α ε} : Result α ε → Option ε
  | .ok _ => none
  | .error e => some e

/-- `errors_result_ok` (`errors.x:242`). -/
def result_ok {α ε} : Result α ε → Option α
  | .ok v => some v
  | .error _ => none

/-- `errors_is_some` (`errors.x:125`). -/
def option_is_some {α} : Option α → Bool
  | some _ => true
  | none => false

/-- `errors_option_or` (`errors.x:136`). -/
def option_or {α} (fallback : α) : Option α → α
  | some v => v
  | none => fallback

/-- `errors_option_map` (`errors.x:150`). -/
def option_map {α β} (f : α → β) : Option α → Option β
  | some v => some (f v)
  | none => none

/-- `errors_option_and_then` (`errors.x:161`). -/
def option_and_then {α β} (f : α → Option β) : Option α → Option β
  | some v => f v
  | none => none

/-- `errors_option_else` (`errors.x:172`). -/
def option_else {α} (fallback : Option α) : Option α → Option α
  | some v => some v
  | none => fallback

/-- `errors_option_is_none` (`errors.x:183`). -/
def option_is_none {α} (o : Option α) : Bool := !(option_is_some o)

/-! ### Option laws -/

@[simp] theorem option_is_some_some {α} (v : α) : option_is_some (some v) = true := rfl
@[simp] theorem option_is_some_none {α} : option_is_some (none : Option α) = false := rfl

theorem option_is_none_eq_not {α} (o : Option α) :
    option_is_none o = !(option_is_some o) := rfl

theorem option_is_none_iff {α} (o : Option α) :
    option_is_none o = true ↔ o = none := by
  cases o <;> simp [option_is_none, option_is_some]

@[simp] theorem option_map_id {α} (o : Option α) : option_map id o = o := by
  cases o <;> rfl

theorem option_map_comp {α β γ} (g : β → γ) (f : α → β) (o : Option α) :
    option_map g (option_map f o) = option_map (g ∘ f) o := by
  cases o <;> rfl

@[simp] theorem option_map_some {α β} (f : α → β) (v : α) :
    option_map f (some v) = some (f v) := rfl
@[simp] theorem option_map_none {α β} (f : α → β) :
    option_map f (none : Option α) = none := rfl

@[simp] theorem option_and_then_some {α β} (f : α → Option β) (v : α) :
    option_and_then f (some v) = f v := rfl
@[simp] theorem option_and_then_none {α β} (f : α → Option β) :
    option_and_then f (none : Option α) = none := rfl

theorem option_and_then_assoc {α β γ} (f : α → Option β) (g : β → Option γ)
    (o : Option α) :
    option_and_then g (option_and_then f o) =
      option_and_then (fun a => option_and_then g (f a)) o := by
  cases o <;> rfl

@[simp] theorem option_else_some {α} (v : α) (fallback : Option α) :
    option_else fallback (some v) = some v := rfl
@[simp] theorem option_else_none {α} (fallback : Option α) :
    option_else fallback none = fallback := rfl

@[simp] theorem option_or_some {α} (v fallback : α) :
    option_or fallback (some v) = v := rfl
@[simp] theorem option_or_none {α} (fallback : α) :
    option_or fallback (none : Option α) = fallback := rfl

/-! ### Result laws -/

@[simp] theorem is_ok_ok {α ε} (v : α) : is_ok (Result.ok v : Result α ε) = true := rfl
@[simp] theorem is_ok_error {α ε} (e : ε) : is_ok (Result.error e : Result α ε) = false := rfl
@[simp] theorem is_error_ok {α ε} (v : α) : is_error (Result.ok v : Result α ε) = false := rfl
@[simp] theorem is_error_error {α ε} (e : ε) : is_error (Result.error e : Result α ε) = true := rfl

theorem is_error_eq_not_is_ok {α ε} (r : Result α ε) :
    is_error r = !(is_ok r) := by
  cases r <;> rfl

@[simp] theorem value_or_ok {α ε} (v fallback : α) :
    value_or (ε := ε) fallback (Result.ok v) = v := rfl
@[simp] theorem value_or_error {α ε} (e : ε) (fallback : α) :
    value_or (α := α) fallback (Result.error e) = fallback := rfl

@[simp] theorem result_map_id {α ε} (r : Result α ε) : result_map id r = r := by
  cases r <;> rfl

theorem result_map_comp {α β γ ε} (g : β → γ) (f : α → β) (r : Result α ε) :
    result_map g (result_map f r) = result_map (g ∘ f) r := by
  cases r <;> rfl

@[simp] theorem result_map_apply_ok {α β ε} (f : α → β) (v : α) :
    result_map f (Result.ok v : Result α ε) = Result.ok (f v) := rfl
@[simp] theorem result_map_apply_error {α β ε} (f : α → β) (e : ε) :
    result_map f (Result.error e : Result α ε) = Result.error e := rfl

@[simp] theorem result_map_error_id {α ε} (r : Result α ε) :
    result_map_error id r = r := by
  cases r <;> rfl

theorem result_map_error_comp {α ε ζ η} (g : ζ → η) (f : ε → ζ) (r : Result α ε) :
    result_map_error g (result_map_error f r) = result_map_error (g ∘ f) r := by
  cases r <;> rfl

@[simp] theorem result_map_error_apply_ok {α ε ζ} (f : ε → ζ) (v : α) :
    result_map_error f (Result.ok v : Result α ε) = Result.ok v := rfl
@[simp] theorem result_map_error_apply_error {α ε ζ} (f : ε → ζ) (e : ε) :
    result_map_error f (Result.error e : Result α ε) = Result.error (f e) := rfl

@[simp] theorem result_and_then_ok {α β ε} (f : α → Result β ε) (v : α) :
    result_and_then f (Result.ok v) = f v := rfl
@[simp] theorem result_and_then_error {α β ε} (f : α → Result β ε) (e : ε) :
    result_and_then f (Result.error e : Result α ε) = Result.error e := rfl

theorem result_and_then_assoc {α β γ ε} (f : α → Result β ε) (g : β → Result γ ε)
    (r : Result α ε) :
    result_and_then g (result_and_then f r) =
      result_and_then (fun a => result_and_then g (f a)) r := by
  cases r with
  | ok v => rfl
  | error e => rfl

@[simp] theorem result_map_or_ok {α β ε} (fallback : β) (f : α → β) (v : α) :
    result_map_or fallback f (Result.ok v : Result α ε) = f v := rfl
@[simp] theorem result_map_or_error {α β ε} (fallback : β) (f : α → β) (e : ε) :
    result_map_or fallback f (Result.error e : Result α ε) = fallback := rfl

@[simp] theorem result_ok_ok {α ε} (v : α) :
    result_ok (Result.ok v : Result α ε) = some v := rfl
@[simp] theorem result_ok_error {α ε} (e : ε) :
    result_ok (Result.error e : Result α ε) = none := rfl
@[simp] theorem result_err_ok {α ε} (v : α) :
    result_err (Result.ok v : Result α ε) = none := rfl
@[simp] theorem result_err_error {α ε} (e : ε) :
    result_err (Result.error e : Result α ε) = some e := rfl

/-- Mapping then discarding the value recovers `is_ok` (`errors_is_ok`). -/
theorem result_ok_isSome_iff_is_ok {α ε} (r : Result α ε) :
    (result_ok r).isSome = is_ok r := by
  cases r <;> rfl

/-- `kindCode` is injective on `ErrorKind` (converse of `kindFromCode_kindCode`). -/
theorem kindFromCode_kindCode_inj {k₁ k₂ : ErrorKind} (h : kindCode k₁ = kindCode k₂) : k₁ = k₂ := by
  have h1 := congrArg kindFromCode h
  simpa [kindFromCode_kindCode] using h1

/-- `errors_is_kind` (`errors.x:103`) agrees with the decoded `ErrorKind` code. -/
def is_kind {α} (r : Result α Error) (kind : ErrorKind) : Bool :=
  match r with
  | .ok _ => false
  | .error e => kindCode e.kind == kindCode kind

theorem is_kind_iff {α} (r : Result α Error) (kind : ErrorKind) :
    is_kind r kind = true ↔ ∃ e, r = .error e ∧ e.kind = kind := by
  cases r with
  | ok v => simp [is_kind]
  | error e =>
      simp only [is_kind, Bool.beq_eq_decide_eq, decide_eq_true_eq]
      constructor
      · intro h
        exact ⟨e, rfl, kindFromCode_kindCode_inj h⟩
      · rintro ⟨e', he, hk⟩
        injection he with he'
        subst he'
        subst hk
        simp

end XDesign.Stdlib.Errors
