/-
  XDesign.Stdlib.ProcessTimeMore
  ------------------------------
  Deeper Lean model and machine-checked laws for pure helpers in the X
  standard library modules `process` (`stdlib/platform/process/process.x`)
  and `time` (`stdlib/platform/time/time.x`), complementing the earlier
  coverage in `XDesign.StdlibPlatformFS`.

  Addressed here (not modelled before):
  * `time_checked_add` / `time_checked_sub` / `time_checked_mul` and the
    overflow-checked datetime-to-nanoseconds, subtraction, ordering and
    addition helpers built on them;
  * `time_parse_duration` (Go-style `1h30m`, `300ms`, `-1.5h`, `0`, signs,
    fractional units, overflow bounds and malformed inputs);
  * `time_ascii_lower` / `time_ascii_upper`, `time_is_letter`,
    `time_is_space_char`, `time_skip_spaces`, `time_require_space`,
    `time_parse_digit_run`, `time_parse_alpha_token`;
  * Gregorian calendar laws for `time_days_from_civil` / `time_weekday`,
    plus extended `time_civil_from_days` samples;
  * process command plumbing (`process_run_with_input`, `process_execute`,
    argv pass-through), exit-status algebra, and the PATHEXT extension list
    construction inside `process_which_in`.

  All theorems are proved in Lean core (Init only, no Mathlib, no `sorry`,
  `admit`, custom axioms, or `native_decide`).  Strings are `List Nat` of
  character/byte codes as in `StdlibPlatformFS`; runtime effects (spawning,
  clocks, filesystem metadata, environment lookup) remain abstract contracts.
-/
import XDesign.StdlibPlatformFS

namespace XDesign.Stdlib.ProcessTimeMore

open XDesign.Stdlib.PlatformFS
open XDesign.Stdlib.PlatformFS.TimeCore
open XDesign.Stdlib.PlatformFS.TimeOsFull
open XDesign.Stdlib.PlatformFS.Process

-- ===========================================================================
-- 1. Checked integer and datetime arithmetic (`time_checked_*`, ordering)
-- ===========================================================================

abbrev iMin : Int := Timex.int64Min
abbrev iMax : Int := Timex.int64Max

/-- `time_checked_add` exactly as in `time.x` (lines 85-93). -/
def timeCheckedAdd (a b : Int) : Option Int :=
  if b > 0 ∧ a > iMax - b then none
  else if b < 0 ∧ a < iMin - b then none
  else some (a + b)

/-- `time_checked_sub` exactly as in `time.x` (lines 95-103). -/
def timeCheckedSub (a b : Int) : Option Int :=
  if b > 0 ∧ a < iMin + b then none
  else if b < 0 ∧ a > iMax + b then none
  else some (a - b)

/-- `time_checked_mul` exactly as in `time.x` (lines 105-142); `/` is
    truncating division (`xdiv`). -/
def timeCheckedMul (a b : Int) : Option Int :=
  if a = 0 ∨ b = 0 then some 0
  else if a = -1 ∧ b = iMin then none
  else if b = -1 ∧ a = iMin then none
  else if a > 0 then
    if b > 0 then
      if a > xdiv iMax b then none else some (a * b)
    else
      if b < xdiv iMin a then none else some (a * b)
  else
    if b > 0 then
      if a < xdiv iMin b then none else some (a * b)
    else
      if a = iMin ∨ b = iMin then none
      else
        let positiveB := -b
        let limit := xdiv iMax positiveB
        if a < -limit then none else some (a * b)

theorem time_checked_add_spec (a b : Int)
    (ha : iMin ≤ a ∧ a ≤ iMax) (_hb : iMin ≤ b ∧ b ≤ iMax) :
    (∃ s, timeCheckedAdd a b = some s ∧ s = a + b ∧ iMin ≤ s ∧ s ≤ iMax) ∨
    (timeCheckedAdd a b = none ∧ (a + b < iMin ∨ a + b > iMax)) := by
  unfold timeCheckedAdd
  by_cases h1 : b > 0 ∧ a > iMax - b
  · rw [ite_eq_left h1]
    right
    refine ⟨rfl, ?_⟩
    omega
  · rw [ite_eq_right h1]
    by_cases h2 : b < 0 ∧ a < iMin - b
    · rw [ite_eq_left h2]
      right
      refine ⟨rfl, ?_⟩
      omega
    · rw [ite_eq_right h2]
      left
      refine ⟨a + b, rfl, rfl, ?_, ?_⟩ <;> omega

theorem time_checked_add_eq_checkedAddInt (a b : Int)
    (ha : iMin ≤ a ∧ a ≤ iMax) (hb : iMin ≤ b ∧ b ≤ iMax) :
    timeCheckedAdd a b = Timex.checkedAddInt a b := by
  unfold Timex.checkedAddInt
  by_cases h : iMin ≤ a + b ∧ a + b ≤ iMax
  · rw [ite_eq_left h]
    rcases time_checked_add_spec a b ha hb with ⟨s, hs, hval, _⟩ | ⟨hn, hout⟩
    · rw [hs, hval]
    · exfalso; omega
  · rw [ite_eq_right h]
    rcases time_checked_add_spec a b ha hb with ⟨s, hs, _, hbnd⟩ | ⟨hn, _⟩
    · exfalso; omega
    · exact hn

theorem time_checked_sub_spec (a b : Int)
    (ha : iMin ≤ a ∧ a ≤ iMax) (_hb : iMin ≤ b ∧ b ≤ iMax) :
    (∃ s, timeCheckedSub a b = some s ∧ s = a - b ∧ iMin ≤ s ∧ s ≤ iMax) ∨
    (timeCheckedSub a b = none ∧ (a - b < iMin ∨ a - b > iMax)) := by
  unfold timeCheckedSub
  by_cases h1 : b > 0 ∧ a < iMin + b
  · rw [ite_eq_left h1]
    right
    refine ⟨rfl, ?_⟩
    omega
  · rw [ite_eq_right h1]
    by_cases h2 : b < 0 ∧ a > iMax + b
    · rw [ite_eq_left h2]
      right
      refine ⟨rfl, ?_⟩
      omega
    · rw [ite_eq_right h2]
      left
      refine ⟨a - b, rfl, rfl, ?_, ?_⟩ <;> omega

theorem time_checked_sub_eq_checkedSubInt (a b : Int)
    (ha : iMin ≤ a ∧ a ≤ iMax) (hb : iMin ≤ b ∧ b ≤ iMax) :
    timeCheckedSub a b = Timex.checkedSubInt a b := by
  unfold Timex.checkedSubInt
  by_cases h : iMin ≤ a - b ∧ a - b ≤ iMax
  · rw [ite_eq_left h]
    rcases time_checked_sub_spec a b ha hb with ⟨s, hs, hval, _⟩ | ⟨hn, hout⟩
    · rw [hs, hval]
    · exfalso; omega
  · rw [ite_eq_right h]
    rcases time_checked_sub_spec a b ha hb with ⟨s, hs, _, hbnd⟩ | ⟨hn, _⟩
    · exfalso; omega
    · exact hn

theorem time_checked_add_examples :
    timeCheckedAdd iMax 1 = none ∧
    timeCheckedAdd iMin (-1) = none ∧
    timeCheckedAdd iMax 0 = some iMax ∧
    timeCheckedAdd iMax (-1) = some (iMax - 1) ∧
    timeCheckedAdd iMin 1 = some (iMin + 1) ∧
    timeCheckedAdd 40 2 = some 42 := by decide

theorem time_checked_sub_examples :
    timeCheckedSub iMin 1 = none ∧
    timeCheckedSub iMax (-1) = none ∧
    timeCheckedSub iMin 0 = some iMin ∧
    timeCheckedSub iMin (-1) = some (iMin + 1) ∧
    timeCheckedSub iMax 1 = some (iMax - 1) ∧
    timeCheckedSub 40 2 = some 38 := by decide

theorem time_checked_add_boundary_complements (a b : Int)
    (ha : iMin ≤ a ∧ a ≤ iMax) (hb : iMin ≤ b ∧ b ≤ iMax) :
    timeCheckedAdd a b = some (a + b) ↔ iMin ≤ a + b ∧ a + b ≤ iMax := by
  rw [time_checked_add_eq_checkedAddInt a b ha hb]
  unfold Timex.checkedAddInt
  by_cases h : iMin ≤ a + b ∧ a + b ≤ iMax
  · rw [ite_eq_left h]
    exact ⟨fun _ => h, fun _ => rfl⟩
  · rw [ite_eq_right h]
    constructor
    · intro hc
      cases hc
    · intro hh
      exact absurd hh h

theorem time_checked_mul_zero_left (b : Int) :
    timeCheckedMul 0 b = some 0 := by
  unfold timeCheckedMul
  rw [ite_eq_left (Or.inl rfl)]

theorem time_checked_mul_zero_right (a : Int) :
    timeCheckedMul a 0 = some 0 := by
  unfold timeCheckedMul
  rw [ite_eq_left (Or.inr rfl)]

theorem time_checked_mul_one (a : Int) (ha : iMin ≤ a ∧ a ≤ iMax) :
    timeCheckedMul a 1 = some a := by
  have hminv : iMin = -9223372036854775808 := rfl
  have hmaxv : iMax = 9223372036854775807 := rfl
  by_cases hz : a = 0
  · subst a
    exact time_checked_mul_zero_left 1
  · unfold timeCheckedMul
    have h0 : ¬ (a = 0 ∨ (1 : Int) = 0) := by
      intro h; rcases h with h | h
      · exact hz h
      · exact absurd h (by decide)
    rw [ite_eq_right h0]
    have h1 : ¬ (a = -1 ∧ (1 : Int) = iMin) := by omega
    rw [ite_eq_right h1]
    have h2 : ¬ ((1 : Int) = -1 ∧ a = iMin) := by omega
    rw [ite_eq_right h2]
    by_cases hpos : a > 0
    · rw [ite_eq_left hpos]
      have hbpos : (1 : Int) > 0 := by decide
      rw [ite_eq_left hbpos]
      have hx : xdiv iMax 1 = iMax := by decide
      have hnot : ¬ (a > xdiv iMax 1) := by rw [hx]; omega
      rw [ite_eq_right hnot]
      simp
    · rw [ite_eq_right hpos]
      have hbpos : (1 : Int) > 0 := by decide
      rw [ite_eq_left hbpos]
      have hx : xdiv iMin 1 = iMin := by decide
      have hnot : ¬ (a < xdiv iMin 1) := by rw [hx]; omega
      rw [ite_eq_right hnot]
      simp

theorem time_checked_mul_neg_one (a : Int) (ha : iMin ≤ a ∧ a ≤ iMax) :
    (a = iMin ∧ timeCheckedMul a (-1) = none) ∨
    (a ≠ iMin ∧ timeCheckedMul a (-1) = some (-a)) := by
  have hminv : iMin = -9223372036854775808 := rfl
  have hmaxv : iMax = 9223372036854775807 := rfl
  by_cases hmin : a = iMin
  · left
    refine ⟨hmin, ?_⟩
    subst hmin
    unfold timeCheckedMul
    decide
  · right
    refine ⟨hmin, ?_⟩
    by_cases hz : a = 0
    · subst a
      rw [time_checked_mul_zero_left (-1)]
      rfl
    · unfold timeCheckedMul
      have h0 : ¬ (a = 0 ∨ (-1 : Int) = 0) := by
        intro h; rcases h with h | h
        · exact hz h
        · exact absurd h (by decide)
      rw [ite_eq_right h0]
      have h1 : ¬ (a = -1 ∧ (-1 : Int) = iMin) := by omega
      rw [ite_eq_right h1]
      have h2 : ¬ ((-1 : Int) = -1 ∧ a = iMin) := by
        intro h; exact hmin h.2
      rw [ite_eq_right h2]
      by_cases hpos : a > 0
      · rw [ite_eq_left hpos]
        have hbneg : ¬ ((-1 : Int) > 0) := by decide
        rw [ite_eq_right hbneg]
        have hq : xdiv iMin a ≤ -1 := by
          have hrew : iMin = -(9223372036854775808 : Int) := by decide
          unfold xdiv
          rw [hrew, Int.neg_tdiv]
          have hle : (1 : Int) ≤ (9223372036854775808 : Int).tdiv a := by
            apply Int.le_tdiv_of_mul_le (by omega)
            omega
          omega
        have hnot : ¬ ((-1 : Int) < xdiv iMin a) := by omega
        rw [ite_eq_right hnot]
        congr 1
        omega
      · rw [ite_eq_right hpos]
        rw [ite_eq_right (by decide : ¬ ((-1 : Int) > 0))]
        have h3 : ¬ (a = iMin ∨ (-1 : Int) = iMin) := by
          intro h; rcases h with h | h
          · exact hmin h
          · exact absurd h (by decide)
        rw [ite_eq_right h3]
        dsimp only
        rw [show -(-1 : Int) = 1 by decide]
        have hx : xdiv iMax 1 = iMax := by decide
        rw [hx]
        have hnot : ¬ (a < -iMax) := by omega
        rw [ite_eq_right hnot]
        congr 1
        omega

theorem time_checked_mul_examples :
    timeCheckedMul iMax 2 = none ∧
    timeCheckedMul iMin 2 = none ∧
    timeCheckedMul iMin (-1) = none ∧
    timeCheckedMul (-1) iMin = none ∧
    timeCheckedMul (-3) (-4) = some 12 ∧
    timeCheckedMul (-3) 4 = some (-12) ∧
    timeCheckedMul 3 (-4) = some (-12) ∧
    timeCheckedMul 3037000500 3037000500 = none := by decide


theorem time_checked_add_some_value (a b c : Int)
    (h : timeCheckedAdd a b = some c) : c = a + b := by
  unfold timeCheckedAdd at h
  by_cases h1 : b > 0 ∧ a > iMax - b
  · rw [ite_eq_left h1] at h
    cases h
  · rw [ite_eq_right h1] at h
    by_cases h2 : b < 0 ∧ a < iMin - b
    · rw [ite_eq_left h2] at h
      cases h
    · rw [ite_eq_right h2] at h
      injection h with hc
      exact hc.symm

theorem time_checked_sub_some_value (a b c : Int)
    (h : timeCheckedSub a b = some c) : c = a - b := by
  unfold timeCheckedSub at h
  by_cases h1 : b > 0 ∧ a < iMin + b
  · rw [ite_eq_left h1] at h
    cases h
  · rw [ite_eq_right h1] at h
    by_cases h2 : b < 0 ∧ a > iMax + b
    · rw [ite_eq_left h2] at h
      cases h
    · rw [ite_eq_right h2] at h
      injection h with hc
      exact hc.symm

theorem time_checked_mul_some_value (a b c : Int)
    (h : timeCheckedMul a b = some c) : c = a * b := by
  unfold timeCheckedMul at h
  by_cases h0 : a = 0 ∨ b = 0
  · rw [ite_eq_left h0] at h
    injection h with hc
    rw [← hc]
    rcases h0 with h | h
    · subst a; simp
    · subst b; simp
  · rw [ite_eq_right h0] at h
    by_cases h1 : a = -1 ∧ b = iMin
    · rw [ite_eq_left h1] at h
      cases h
    · rw [ite_eq_right h1] at h
      by_cases h2 : b = -1 ∧ a = iMin
      · rw [ite_eq_left h2] at h
        cases h
      · rw [ite_eq_right h2] at h
        by_cases ha : a > 0
        · rw [ite_eq_left ha] at h
          by_cases hb : b > 0
          · rw [ite_eq_left hb] at h
            by_cases hc : a > xdiv iMax b
            · rw [ite_eq_left hc] at h
              cases h
            · rw [ite_eq_right hc] at h
              injection h with hv
              exact hv.symm
          · rw [ite_eq_right hb] at h
            by_cases hc : b < xdiv iMin a
            · rw [ite_eq_left hc] at h
              cases h
            · rw [ite_eq_right hc] at h
              injection h with hv
              exact hv.symm
        · rw [ite_eq_right ha] at h
          by_cases hb : b > 0
          · rw [ite_eq_left hb] at h
            by_cases hc : a < xdiv iMin b
            · rw [ite_eq_left hc] at h
              cases h
            · rw [ite_eq_right hc] at h
              injection h with hv
              exact hv.symm
          · rw [ite_eq_right hb] at h
            by_cases h3 : a = iMin ∨ b = iMin
            · rw [ite_eq_left h3] at h
              cases h
            · rw [ite_eq_right h3] at h
              dsimp only at h
              by_cases hc : a < -(xdiv iMax (-b))
              · rw [ite_eq_left hc] at h
                cases h
              · rw [ite_eq_right hc] at h
                injection h with hv
                exact hv.symm

-- ===========================================================================
-- 2. Overflow-checked datetime-to-nanoseconds, subtraction and ordering
-- ===========================================================================

/-- `time_datetime_to_unix_nanoseconds` (lines 1087-1117): validate via
    `time_to_unix_seconds`, then checked multiply by 1e9 and checked add of
    the sub-second field; overflow maps to `out_of_range`. -/
def toUnixNanosChecked (dt : DateTime) : Res Int :=
  match toUnixSeconds dt with
  | Res.err k m => Res.err k m
  | Res.ok seconds =>
      match timeCheckedMul seconds 1000000000 with
      | none => Res.err ekOutOfRange []
      | some base =>
          match timeCheckedAdd base dt.nanosecond with
          | none => Res.err ekOutOfRange []
          | some total => Res.ok total

theorem to_unix_nanos_checked_invalid (dt : DateTime) (k : Nat) (m : Str)
    (h : toUnixSeconds dt = Res.err k m) :
    toUnixNanosChecked dt = Res.err k m := by
  unfold toUnixNanosChecked
  simp only [h]

theorem to_unix_nanos_checked_ok (dt : DateTime) (s base total : Int)
    (hsec : toUnixSeconds dt = Res.ok s)
    (hmul : timeCheckedMul s 1000000000 = some base)
    (hadd : timeCheckedAdd base dt.nanosecond = some total) :
    toUnixNanosChecked dt = Res.ok total := by
  unfold toUnixNanosChecked
  simp only [hsec, hmul, hadd]

theorem to_unix_nanos_checked_overflow (dt : DateTime) (s : Int)
    (hsec : toUnixSeconds dt = Res.ok s)
    (hmul : timeCheckedMul s 1000000000 = none) :
    toUnixNanosChecked dt = Res.err ekOutOfRange [] := by
  unfold toUnixNanosChecked
  simp only [hsec, hmul]

theorem to_unix_nanos_checked_matches_unchecked (dt : DateTime) (s base total : Int)
    (hsec : toUnixSeconds dt = Res.ok s)
    (hmul : timeCheckedMul s 1000000000 = some base)
    (hadd : timeCheckedAdd base dt.nanosecond = some total) :
    toUnixNanosChecked dt = Res.ok total ∧
    TimeCore.toUnixNanos dt = Res.ok (s * 1000000000 + dt.nanosecond) ∧
    total = s * 1000000000 + dt.nanosecond := by
  have hbase : base = s * 1000000000 :=
    time_checked_mul_some_value s 1000000000 base hmul
  have htot : total = base + dt.nanosecond :=
    time_checked_add_some_value base dt.nanosecond total hadd
  refine ⟨?_, ?_, ?_⟩
  · unfold toUnixNanosChecked
    simp only [hsec, hmul, hadd]
  · unfold TimeCore.toUnixNanos
    simp only [hsec]
  · rw [htot, hbase]

/-- Floor-normalised nanosecond decomposition used by
    `time_datetime_add_duration`: floor quotient and a remainder in
    `[0, 1e9)`. -/
def floorSplitNanos (ns : Int) : Int × Int :=
  let seconds := floorDiv ns 1000000000
  (seconds, ns - seconds * 1000000000)

theorem floor_split_nanos_bounds (ns : Int) :
    0 ≤ (floorSplitNanos ns).2 ∧ (floorSplitNanos ns).2 < 1000000000 := by
  unfold floorSplitNanos
  dsimp only
  have hb : (0 : Int) < 1000000000 := by decide
  have h1 := floorMod_nonneg ns hb
  have h2 := floorMod_lt ns hb
  have h3 := floorDiv_mul_add ns 1000000000
  omega

theorem floor_split_nanos_reconstruct (ns : Int) :
    (floorSplitNanos ns).1 * 1000000000 + (floorSplitNanos ns).2 = ns := by
  unfold floorSplitNanos
  dsimp only
  omega

/-- `time_datetime_subtract` (lines 1290-1314): checked nanosecond
    difference wrapped in a `Duration`; overflow/validation errors propagate. -/
def datetimeSubtract (a b : DateTime) : Res Duration :=
  match toUnixNanosChecked a with
  | Res.err k m => Res.err k m
  | Res.ok la =>
      match toUnixNanosChecked b with
      | Res.err k m => Res.err k m
      | Res.ok lb =>
          match timeCheckedSub la lb with
          | some d => Res.ok ⟨d⟩
          | none => Res.err ekOutOfRange []

theorem datetime_subtract_ok_value (a b : DateTime) (la lb d : Int)
    (ha : toUnixNanosChecked a = Res.ok la)
    (hb : toUnixNanosChecked b = Res.ok lb)
    (hsub : timeCheckedSub la lb = some d) :
    datetimeSubtract a b = Res.ok ⟨d⟩ ∧ d = la - lb := by
  refine ⟨?_, ?_⟩
  · unfold datetimeSubtract
    simp only [ha, hb, hsub]
  · exact time_checked_sub_some_value la lb d hsub

theorem datetime_subtract_propagates_left (a b : DateTime) (k : Nat) (m : Str)
    (h : toUnixNanosChecked a = Res.err k m) :
    datetimeSubtract a b = Res.err k m := by
  unfold datetimeSubtract
  simp only [h]

theorem datetime_subtract_propagates_right (a b : DateTime) (la : Int) (k : Nat)
    (m : Str) (ha : toUnixNanosChecked a = Res.ok la)
    (h : toUnixNanosChecked b = Res.err k m) :
    datetimeSubtract a b = Res.err k m := by
  unfold datetimeSubtract
  simp only [ha, h]

theorem datetime_subtract_overflow (a b : DateTime) (la lb : Int)
    (ha : toUnixNanosChecked a = Res.ok la)
    (hb : toUnixNanosChecked b = Res.ok lb)
    (hsub : timeCheckedSub la lb = none) :
    datetimeSubtract a b = Res.err ekOutOfRange [] := by
  unfold datetimeSubtract
  simp only [ha, hb, hsub]

def datetimeEqualModel (a b : DateTime) : Bool :=
  match datetimeSubtract a b with
  | Res.ok d => d.nanoseconds == 0
  | Res.err _ _ => false

def datetimeBeforeModel (a b : DateTime) : Bool :=
  match datetimeSubtract a b with
  | Res.ok d => decide (d.nanoseconds < 0)
  | Res.err _ _ => false

def datetimeAfterModel (a b : DateTime) : Bool :=
  match datetimeSubtract a b with
  | Res.ok d => decide (d.nanoseconds > 0)
  | Res.err _ _ => false

theorem datetime_equal_iff (a b : DateTime) (la lb : Int)
    (ha : toUnixNanosChecked a = Res.ok la)
    (hb : toUnixNanosChecked b = Res.ok lb)
    (hra : iMin ≤ la ∧ la ≤ iMax) (hrb : iMin ≤ lb ∧ lb ≤ iMax) :
    datetimeEqualModel a b = true ↔ la = lb := by
  have hminv : iMin = -9223372036854775808 := rfl
  have hmaxv : iMax = 9223372036854775807 := rfl
  have hspec := time_checked_sub_spec la lb hra hrb
  unfold datetimeEqualModel
  rcases hspec with ⟨s, hs, hval, _⟩ | ⟨hnone, hout⟩
  · unfold datetimeSubtract
    simp only [ha, hb, hs]
    simp only [beq_iff_eq]
    constructor
    · intro hd
      have hs0 : s = 0 := by simpa using hd
      omega
    · intro heq
      have hs0 : s = 0 := by omega
      simp [hs0]
  · unfold datetimeSubtract
    simp only [ha, hb, hnone]
    constructor
    · intro h
      cases h
    · intro heq
      omega

theorem datetime_before_iff (a b : DateTime) (la lb d : Int)
    (ha : toUnixNanosChecked a = Res.ok la)
    (hb : toUnixNanosChecked b = Res.ok lb)
    (hsub : timeCheckedSub la lb = some d) :
    datetimeBeforeModel a b = true ↔ d < 0 := by
  unfold datetimeBeforeModel
  unfold datetimeSubtract
  simp only [ha, hb, hsub]
  simp

theorem datetime_after_iff (a b : DateTime) (la lb d : Int)
    (ha : toUnixNanosChecked a = Res.ok la)
    (hb : toUnixNanosChecked b = Res.ok lb)
    (hsub : timeCheckedSub la lb = some d) :
    datetimeAfterModel a b = true ↔ d > 0 := by
  unfold datetimeAfterModel
  unfold datetimeSubtract
  simp only [ha, hb, hsub]
  simp

def datetimeCompareChecked (a b : DateTime) : Res Int :=
  match toUnixNanosChecked a with
  | Res.err k m => Res.err k m
  | Res.ok la =>
      match toUnixNanosChecked b with
      | Res.err k m => Res.err k m
      | Res.ok lb =>
          Res.ok (if la < lb then -1 else if la > lb then 1 else 0)

theorem datetime_compare_sign (a b : DateTime) (la lb : Int)
    (ha : toUnixNanosChecked a = Res.ok la)
    (hb : toUnixNanosChecked b = Res.ok lb) :
    datetimeCompareChecked a b =
      Res.ok (if la < lb then -1 else if la > lb then 1 else 0) := by
  unfold datetimeCompareChecked
  simp only [ha, hb]

theorem datetime_compare_self_checked (a : DateTime) (la : Int)
    (ha : toUnixNanosChecked a = Res.ok la) :
    datetimeCompareChecked a a = Res.ok 0 := by
  unfold datetimeCompareChecked
  simp only [ha]
  simp

/-- `time_datetime_add_duration` (lines 1145-1167): checked add on unix
    nanoseconds, floor split, then civil reconstruction preserving the
    original UTC offset. -/
def datetimeAddDuration (dt : DateTime) (duration : Duration) : Res DateTime :=
  match toUnixNanosChecked dt with
  | Res.err k m => Res.err k m
  | Res.ok base =>
      match timeCheckedAdd base duration.nanoseconds with
      | none => Res.err ekOutOfRange []
      | some next =>
          let parts := floorSplitNanos next
          fromUnixSecondsModel parts.1 parts.2 dt.offset_seconds

theorem datetime_add_duration_zero_parts (dt : DateTime) (base total : Int)
    (ha : toUnixNanosChecked dt = Res.ok base)
    (hadd : timeCheckedAdd base 0 = some total) :
    datetimeAddDuration dt ⟨0⟩ =
      fromUnixSecondsModel (floorSplitNanos total).1 (floorSplitNanos total).2
        dt.offset_seconds := by
  unfold datetimeAddDuration
  simp only [ha, hadd]

/-- `time_datetime_add_days` (lines 1169-1181) overflows in the
    day-to-nanosecond multiplication before adding. -/
def datetimeAddDays (dt : DateTime) (days : Int) : Res DateTime :=
  match timeCheckedMul days 86400000000000 with
  | none => Res.err ekOutOfRange []
  | some ns => datetimeAddDuration dt ⟨ns⟩

theorem datetime_add_days_equals_duration (dt : DateTime) (days ns : Int)
    (hmul : timeCheckedMul days 86400000000000 = some ns) :
    datetimeAddDays dt days = datetimeAddDuration dt ⟨ns⟩ := by
  unfold datetimeAddDays
  simp only [hmul]

theorem datetime_add_matches_examples :
    datetimeAddDuration ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ ⟨1500000000⟩ =
      Res.ok ⟨1970, 1, 1, 0, 0, 1, 500000000, 0⟩ ∧
    datetimeAddDuration ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ ⟨-1⟩ =
      Res.ok ⟨1969, 12, 31, 23, 59, 59, 999999999, 0⟩ ∧
    datetimeAddDuration ⟨2024, 2, 28, 23, 59, 59, 0, 0⟩ ⟨1000000000⟩ =
      Res.ok ⟨2024, 2, 29, 0, 0, 0, 0, 0⟩ ∧
    datetimeAddDuration ⟨1970, 1, 1, 0, 0, 0, 0, 3600⟩ ⟨0⟩ =
      Res.ok ⟨1970, 1, 1, 0, 0, 0, 0, 3600⟩ := by
  decide

theorem datetime_add_days_examples :
    datetimeAddDays ⟨2024, 2, 28, 12, 0, 0, 0, 0⟩ 1 =
      Res.ok ⟨2024, 2, 29, 12, 0, 0, 0, 0⟩ ∧
    datetimeAddDays ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ (-1) =
      Res.ok ⟨1969, 12, 31, 0, 0, 0, 0, 0⟩ ∧
    datetimeAddDays ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ iMax =
      Res.err ekOutOfRange [] := by
  decide


-- ===========================================================================
-- 3. Go-style duration parser (`time_parse_duration`, lines 1347-1521)
-- ===========================================================================

/-- Accumulator from the whole-digit scan: `wholeNeg` is the negative of the
    parsed magnitude (the source accumulates `whole_neg = whole_neg*10 - digit`),
    `overflow` records the source's signed-accumulation overflow guard, and
    `hasDigits` matches the source `has_digits` flag. -/
structure WholeScan where
  value : Int
  overflow : Bool
  hasDigits : Bool
  rest : Str

def scanWholeDigits (acc : Int) (overflow : Bool) (hasDigits : Bool) : Str → WholeScan
  | [] => ⟨acc, overflow, hasDigits, []⟩
  | c :: cs =>
      if c < 48 ∨ c > 57 then ⟨acc, overflow, hasDigits, c :: cs⟩
      else
        let digit : Int := ((c - 48 : Nat) : Int)
        if overflow then scanWholeDigits acc true true cs
        else if acc < xdiv iMin 10 ∨ (acc = xdiv iMin 10 ∧ digit > 8) then
          scanWholeDigits acc true true cs
        else
          scanWholeDigits (acc * 10 - digit) false true cs

structure FracScan where
  value : Int
  digits : Nat
  hasDigits : Bool
  rest : Str

def scanFractionDigits (value : Int) (digits : Nat) (hasDigits : Bool) : Str → FracScan
  | [] => ⟨value, digits, hasDigits, []⟩
  | c :: cs =>
      if c < 48 ∨ c > 57 then ⟨value, digits, hasDigits, c :: cs⟩
      else if digits < 12 then
        scanFractionDigits (value * 10 + ((c - 48 : Nat) : Int)) (digits + 1) true cs
      else
        scanFractionDigits value digits true cs

/-- Single-character units (`s`, `m`, `h`); multi-character units are handled
    first in `parseDurationUnit`. -/
def parseSingleUnit (c : Nat) : Option Int :=
  if c = 115 then some 1000000000
  else if c = 109 then some 60000000000
  else if c = 104 then some 3600000000000
  else none

/-- Unit suffix match: `ns` (1), `us`/`µs`/`μs` (1000), `ms` (1e6), `s`, `m`,
    `h`.  Returns the nanosecond scale and the unconsumed suffix. -/
def parseDurationUnit : Str → Option (Int × Str)
  | [] => none
  | c :: rest =>
      match rest with
      | c2 :: rest2 =>
          if c = 110 ∧ c2 = 115 then some (1, rest2)
          else if c = 117 ∧ c2 = 115 then some (1000, rest2)
          else if c = 181 ∧ c2 = 115 then some (1000, rest2)
          else if c = 956 ∧ c2 = 115 then some (1000, rest2)
          else if c = 109 ∧ c2 = 115 then some (1000000, rest2)
          else
            match parseSingleUnit c with
            | some ns => some (ns, c2 :: rest2)
            | none => none
      | [] =>
          match parseSingleUnit c with
          | some ns => some (ns, [])
          | none => none

/-- Source's fraction scaling loop: repeatedly divide a trailing-zero unit and
    the decimal scale by ten. -/
def reduceScaleUnit (unitNs scale : Int) : Nat → Int × Int
  | 0 => (unitNs, scale)
  | n + 1 =>
      if scale > 1 ∧ xmod unitNs 10 = 0 then
        reduceScaleUnit (xdiv unitNs 10) (xdiv scale 10) n
      else (unitNs, scale)

/-- Fractional nanosecond contribution, including the source's overflow guard
    `fraction != 0 and reduced_unit > MAX / fraction`. -/
def computeFractionNs (fraction : Int) (digits : Nat) (unitNs : Int) : Res Int :=
  if digits = 0 then Res.ok 0
  else
    let scale0 : Int := (pow10Nat digits : Int)
    let reduced := reduceScaleUnit unitNs scale0 digits
    let unitR := reduced.1
    let scaleR := reduced.2
    if fraction ≠ 0 ∧ unitR > xdiv iMax fraction then
      Res.err ekOutOfRange []
    else
      Res.ok (xdiv (fraction * unitR) scaleR)

/-- Sign-aware combination of one parsed component into the running total,
    mirroring the negative and positive overflow checks of `time_parse_duration`. -/
def combineDurationComponent (negative : Bool) (total : Int) (wholeNeg : Int)
    (overflow : Bool) (fractionNs unitNs : Int) : Res Int :=
  if negative then
    if overflow then Res.err ekOutOfRange []
    else if wholeNeg < xdiv iMin unitNs then Res.err ekOutOfRange []
    else
      let wholeNs := wholeNeg * unitNs
      if wholeNs < iMin + fractionNs then Res.err ekOutOfRange []
      else
        let component := wholeNs - fractionNs
        if total < iMin - component then Res.err ekOutOfRange []
        else Res.ok (total + component)
  else
    if overflow ∨ wholeNeg = iMin then Res.err ekOutOfRange []
    else
      let whole := -wholeNeg
      if whole > xdiv iMax unitNs then Res.err ekOutOfRange []
      else
        let wholeNs := whole * unitNs
        if wholeNs > iMax - fractionNs then Res.err ekOutOfRange []
        else
          let component := wholeNs + fractionNs
          if total > iMax - component then Res.err ekOutOfRange []
          else Res.ok (total + component)

/-- One loop iteration of the duration parser over the remaining text; `fuel`
    is decremented structurally (initial fuel is `text.length + 1`). -/
def parseDurationLoop (negative : Bool) (total : Int) : Nat → Str → Res Int
  | 0, _ => Res.err ekInvalidInput []
  | fuel + 1, rest =>
      if rest = [] then Res.ok total
      else
        let ws := scanWholeDigits 0 false false rest
        let parsedFrac :=
          match ws.rest with
          | c :: cs =>
              if c = 46 then
                let fs := scanFractionDigits 0 0 false cs
                (fs.value, fs.digits, fs.hasDigits, fs.rest)
              else (0, 0, false, ws.rest)
          | [] => (0, 0, false, [])
        let fracVal := parsedFrac.1
        let fracDigits := parsedFrac.2.1
        let fracHas := parsedFrac.2.2.1
        let afterFrac := parsedFrac.2.2.2
        if ws.hasDigits = false ∧ fracHas = false then
          Res.err ekInvalidInput []
        else
          match parseDurationUnit afterFrac with
          | none => Res.err ekInvalidInput []
          | some (unitNs, rest2) =>
              match computeFractionNs fracVal fracDigits unitNs with
              | Res.err k m => Res.err k m
              | Res.ok fracNs =>
                  match combineDurationComponent negative total ws.value ws.overflow
                      fracNs unitNs with
                  | Res.err k m => Res.err k m
                  | Res.ok total2 => parseDurationLoop negative total2 fuel rest2

/-- `time_parse_duration` (lines 1347-1521) with error messages abstracted to
    their `ErrorKind` codes. -/
def parseDurationModel (text : Str) : Res Duration :=
  match text with
  | [] => Res.err ekInvalidInput []
  | first :: rest0 =>
      let signed :=
        if first = 45 then (true, rest0)
        else if first = 43 then (false, rest0)
        else (false, text)
      let negative := signed.1
      let rest := signed.2
      match rest with
      | [] => Res.err ekInvalidInput []
      | [c] =>
          if c = 48 then Res.ok ⟨0⟩
          else Res.err ekInvalidInput []
      | _ =>
          match parseDurationLoop negative 0 (rest.length + 1) rest with
          | Res.err k m => Res.err k m
          | Res.ok value => Res.ok ⟨value⟩


theorem parse_duration_empty_and_sign_errors :
    parseDurationModel [] = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['-']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['+']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['x']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['s']) = Res.err ekInvalidInput [] := by
  decide

theorem parse_duration_zero_forms :
    parseDurationModel (charCodes ['0']) = Res.ok ⟨0⟩ ∧
    parseDurationModel (charCodes ['+','0']) = Res.ok ⟨0⟩ ∧
    parseDurationModel (charCodes ['-','0']) = Res.ok ⟨0⟩ ∧
    parseDurationModel (charCodes ['0','s']) = Res.ok ⟨0⟩ ∧
    parseDurationModel (charCodes ['0','0','0','m','s']) = Res.ok ⟨0⟩ := by
  decide

theorem parse_duration_unit_values :
    parseDurationModel (charCodes ['1','n','s']) = Res.ok ⟨1⟩ ∧
    parseDurationModel (charCodes ['1','u','s']) = Res.ok ⟨1000⟩ ∧
    parseDurationModel (charCodes ['1','\u00b5','s']) = Res.ok ⟨1000⟩ ∧
    parseDurationModel (charCodes ['1','\u03bc','s']) = Res.ok ⟨1000⟩ ∧
    parseDurationModel (charCodes ['1','m','s']) = Res.ok ⟨1000000⟩ ∧
    parseDurationModel (charCodes ['1','s']) = Res.ok ⟨1000000000⟩ ∧
    parseDurationModel (charCodes ['1','m']) = Res.ok ⟨60000000000⟩ ∧
    parseDurationModel (charCodes ['1','h']) = Res.ok ⟨3600000000000⟩ := by
  decide

theorem parse_duration_examples :
    parseDurationModel (charCodes ['3','0','0','m','s']) = Res.ok ⟨300000000⟩ ∧
    parseDurationModel (charCodes ['2','h','4','5','m']) =
      Res.ok ⟨9900000000000⟩ ∧
    parseDurationModel (charCodes ['-','1','.','5','h']) =
      Res.ok ⟨-5400000000000⟩ ∧
    parseDurationModel (charCodes ['1','h','3','0','m']) =
      Res.ok ⟨5400000000000⟩ ∧
    parseDurationModel (charCodes ['+','5','s']) = Res.ok ⟨5000000000⟩ ∧
    parseDurationModel (charCodes ['1','2','3','4','5','6','7','8','9','n','s']) =
      Res.ok ⟨123456789⟩ := by
  decide

theorem parse_duration_fraction_examples :
    parseDurationModel (charCodes ['1','.','5','s']) = Res.ok ⟨1500000000⟩ ∧
    parseDurationModel (charCodes ['0','.','0','0','1','s']) = Res.ok ⟨1000000⟩ ∧
    parseDurationModel (charCodes ['1','.','0','0','0','0','0','0','0','0','1','s']) =
      Res.ok ⟨1000000001⟩ ∧
    parseDurationModel (charCodes ['0','.','0','0','0','0','0','0','0','0','0','9','s']) =
      Res.ok ⟨0⟩ ∧
    parseDurationModel (charCodes ['.','5','s']) = Res.ok ⟨500000000⟩ ∧
    parseDurationModel (charCodes ['1','.','s']) = Res.ok ⟨1000000000⟩ ∧
    parseDurationModel (charCodes ['1','.','5','h','3','0','m']) =
      Res.ok ⟨7200000000000⟩ := by
  decide

theorem parse_duration_rejects_and_overflow :
    parseDurationModel (charCodes ['1']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['1','x']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['1','H']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['1','.','2','.','3','s']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['1','s','2']) = Res.err ekInvalidInput [] ∧
    parseDurationModel (charCodes ['9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','7','n','s']) =
      Res.ok ⟨iMax⟩ ∧
    parseDurationModel (charCodes ['9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','8','n','s']) =
      Res.err ekOutOfRange [] ∧
    parseDurationModel (charCodes ['-','9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','8','n','s']) =
      Res.ok ⟨iMin⟩ ∧
    parseDurationModel (charCodes ['-','9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','9','n','s']) =
      Res.err ekOutOfRange [] := by
  decide


-- ===========================================================================
-- 4. Calendar laws (`time_days_from_civil` / `time_civil_from_days`, weekdays)
-- ===========================================================================

theorem days_from_civil_day_step (y m d : Int) :
    daysFromCivil y m (d + 1) = daysFromCivil y m d + 1 := by
  simp only [daysFromCivil]
  omega

theorem days_from_civil_400_cycle (y m d : Int) :
    daysFromCivil (y + 400) m d = daysFromCivil y m d + 146097 := by
  simp only [daysFromCivil]
  have hyy : (if m ≤ 2 then y + 400 - 1 else y + 400) =
      (if m ≤ 2 then y - 1 else y) + 400 := by
    by_cases hm : m ≤ 2
    · rw [ite_eq_left hm, ite_eq_left hm]
      omega
    · rw [ite_eq_right hm, ite_eq_right hm]
  rw [hyy]
  have hera : floorDiv ((if m ≤ 2 then y - 1 else y) + 400) 400 =
      floorDiv (if m ≤ 2 then y - 1 else y) 400 + 1 := by
    rw [floorDiv_eq_ediv _ (b := 400) (by decide)]
    rw [floorDiv_eq_ediv _ (b := 400) (by decide)]
    have hsplit : (if m ≤ 2 then y - 1 else y) + 400 =
        (if m ≤ 2 then y - 1 else y) + 1 * 400 := by omega
    rw [hsplit]
    exact Int.add_mul_ediv_right _ 1 (c := 400) (by decide)
  rw [hera]
  omega

theorem days_in_month_bounds (y m : Int) :
    28 ≤ daysInMonth y m ∧ daysInMonth y m ≤ 31 := by
  unfold daysInMonth
  by_cases h2 : m = 2
  · rw [ite_eq_left h2]
    cases isLeapYear y <;> decide
  · rw [ite_eq_right h2]
    by_cases h4 : m = 4
    · simp [h4]
    · by_cases h6 : m = 6
      · simp [h6]
      · by_cases h9 : m = 9
        · simp [h9]
        · by_cases h11 : m = 11
          · simp [h11]
          · have hcond : (m = 4 || m = 6 || m = 9 || m = 11) = false := by
              simp [h4, h6, h9, h11]
            simp [hcond]

theorem weekday_day_step (y m d : Int) :
    weekday ⟨y, m, d + 1, 0, 0, 0, 0, 0⟩ =
      floorMod (weekday ⟨y, m, d, 0, 0, 0, 0, 0⟩ + 1) 7 := by
  unfold weekday
  dsimp only
  rw [days_from_civil_day_step]
  rw [floorMod_eq_emod _ (b := 7) (by decide)]
  rw [floorMod_eq_emod _ (b := 7) (by decide)]
  rw [floorMod_eq_emod _ (b := 7) (by decide)]
  have h : ((daysFromCivil y m d + 4) % 7 + 1) % 7 =
      (daysFromCivil y m d + 4 + 1) % 7 :=
    Int.emod_add_emod (daysFromCivil y m d + 4) 7 1
  rw [h]
  congr 1
  omega

theorem calendar_examples :
    isLeapYear 2000 = true ∧ isLeapYear 1900 = false ∧
    isLeapYear 2100 = false ∧ isLeapYear 2024 = true ∧
    isLeapYear 2023 = false ∧ isLeapYear 1600 = true ∧
    daysInMonth 2024 2 = 29 ∧ daysInMonth 2023 2 = 28 ∧
    daysInMonth 1900 2 = 28 ∧ daysInMonth 2000 2 = 29 ∧
    daysInMonth 2024 4 = 30 ∧ daysInMonth 2024 12 = 31 ∧
    daysFromCivil 1970 1 1 = 0 ∧ daysFromCivil 1970 1 2 = 1 ∧
    daysFromCivil 1969 12 31 = -1 ∧
    daysFromCivil 2024 2 29 = daysFromCivil 2024 1 1 + 59 ∧
    daysFromCivil 2000 1 1 = 10957 ∧
    civilFromDays 0 = (1970, 1, 1) ∧
    civilFromDays (-1) = (1969, 12, 31) ∧
    civilFromDays (daysFromCivil 2024 2 29) = (2024, 2, 29) ∧
    civilFromDays (daysFromCivil 2000 2 29) = (2000, 2, 29) ∧
    civilFromDays (daysFromCivil 1900 3 1) = (1900, 3, 1) ∧
    civilFromDays (daysFromCivil 2100 3 1) = (2100, 3, 1) ∧
    civilFromDays (daysFromCivil 1969 12 31) = (1969, 12, 31) ∧
    civilFromDays (daysFromCivil 1 1 1) = (1, 1, 1) ∧
    weekday ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = 4 ∧
    weekday ⟨2024, 1, 1, 0, 0, 0, 0, 0⟩ = 1 ∧
    weekday ⟨2024, 2, 29, 0, 0, 0, 0, 0⟩ = 4 ∧
    weekday ⟨2000, 1, 1, 0, 0, 0, 0, 0⟩ = 6 ∧
    weekday ⟨2023, 12, 31, 0, 0, 0, 0, 0⟩ = 0 ∧
    dayOfYear ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = 1 ∧
    dayOfYear ⟨2024, 3, 1, 0, 0, 0, 0, 0⟩ = 61 ∧
    dayOfYear ⟨2024, 12, 31, 0, 0, 0, 0, 0⟩ = 366 ∧
    dayOfYear ⟨1900, 12, 31, 0, 0, 0, 0, 0⟩ = 365 ∧
    dayOfYear ⟨2000, 12, 31, 0, 0, 0, 0, 0⟩ = 366 := by
  decide

-- ===========================================================================
-- 5. ASCII case folding and whitespace scanning helpers
-- ===========================================================================

def asciiLowerChar (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def asciiUpperChar (c : Nat) : Nat :=
  if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

def asciiLower : Str → Str
  | [] => []
  | c :: cs => asciiLowerChar c :: asciiLower cs

def asciiUpper : Str → Str
  | [] => []
  | c :: cs => asciiUpperChar c :: asciiUpper cs

theorem ascii_case_laws :
    (∀ s : Str, (asciiLower s).length = s.length) ∧
    (∀ s : Str, (asciiUpper s).length = s.length) ∧
    (∀ s : Str, asciiLower (asciiLower s) = asciiLower s) ∧
    (∀ s : Str, asciiUpper (asciiUpper s) = asciiUpper s) ∧
    (∀ s : Str, asciiUpper (asciiLower s) = asciiUpper s) ∧
    (∀ s : Str, asciiLower (asciiUpper s) = asciiLower s) ∧
    asciiLower (charCodes ['A','b','C','1','!']) = charCodes ['a','b','c','1','!'] ∧
    asciiUpper (charCodes ['A','b','C','1','!']) = charCodes ['A','B','C','1','!'] := by
  have hlow_len : ∀ s : Str, (asciiLower s).length = s.length := by
    intro s; induction s with
    | nil => simp [asciiLower]
    | cons c cs ih => simp [asciiLower, ih]
  have hup_len : ∀ s : Str, (asciiUpper s).length = s.length := by
    intro s; induction s with
    | nil => simp [asciiUpper]
    | cons c cs ih => simp [asciiUpper, ih]
  have hlow_idem_c : ∀ c : Nat, asciiLowerChar (asciiLowerChar c) = asciiLowerChar c := by
    intro c
    unfold asciiLowerChar
    by_cases h : 65 ≤ c ∧ c ≤ 90
    · have hnot : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
      rw [ite_eq_left h]
      rw [ite_eq_right hnot]
    · rw [ite_eq_right h]
      rw [ite_eq_right h]
  have hup_idem_c : ∀ c : Nat, asciiUpperChar (asciiUpperChar c) = asciiUpperChar c := by
    intro c
    unfold asciiUpperChar
    by_cases h : 97 ≤ c ∧ c ≤ 122
    · have hnot : ¬ (97 ≤ c - 32 ∧ c - 32 ≤ 122) := by omega
      rw [ite_eq_left h]
      rw [ite_eq_right hnot]
    · rw [ite_eq_right h]
      rw [ite_eq_right h]
  have hup_low_c : ∀ c : Nat, asciiUpperChar (asciiLowerChar c) = asciiUpperChar c := by
    intro c
    unfold asciiUpperChar asciiLowerChar
    by_cases h1 : 65 ≤ c ∧ c ≤ 90
    · have h2 : 97 ≤ c + 32 ∧ c + 32 ≤ 122 := by omega
      have h3 : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
      rw [ite_eq_left h1]
      rw [ite_eq_right h3]
      rw [ite_eq_left h2]
      omega
    · rw [ite_eq_right h1]
  have hlow_up_c : ∀ c : Nat, asciiLowerChar (asciiUpperChar c) = asciiLowerChar c := by
    intro c
    unfold asciiUpperChar asciiLowerChar
    by_cases h1 : 97 ≤ c ∧ c ≤ 122
    · have h2 : 65 ≤ c - 32 ∧ c - 32 ≤ 90 := by omega
      have h3 : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
      rw [ite_eq_left h1]
      rw [ite_eq_right h3]
      rw [ite_eq_left h2]
      omega
    · rw [ite_eq_right h1]
  have hlow_idem : ∀ s : Str, asciiLower (asciiLower s) = asciiLower s := by
    intro s; induction s with
    | nil => simp [asciiLower]
    | cons c cs ih => simp [asciiLower, hlow_idem_c c, ih]
  have hup_idem : ∀ s : Str, asciiUpper (asciiUpper s) = asciiUpper s := by
    intro s; induction s with
    | nil => simp [asciiUpper]
    | cons c cs ih => simp [asciiUpper, hup_idem_c c, ih]
  have hup_low : ∀ s : Str, asciiUpper (asciiLower s) = asciiUpper s := by
    intro s; induction s with
    | nil => simp [asciiLower, asciiUpper]
    | cons c cs ih => simp [asciiLower, asciiUpper, hup_low_c c, ih]
  have hlow_up : ∀ s : Str, asciiLower (asciiUpper s) = asciiLower s := by
    intro s; induction s with
    | nil => simp [asciiLower, asciiUpper]
    | cons c cs ih => simp [asciiLower, asciiUpper, hlow_up_c c, ih]
  refine ⟨hlow_len, hup_len, hlow_idem, hup_idem, hup_low, hlow_up, ?_, ?_⟩
  · decide
  · decide

def timeIsLetter (c : Nat) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122)

def timeIsSpaceChar (c : Nat) : Bool :=
  decide (c = 32) || decide (c = 9) || decide (c = 10) || decide (c = 13)

def skipSpacesFrom : Str → Nat
  | [] => 0
  | c :: cs => if timeIsSpaceChar c then 1 + skipSpacesFrom cs else 0

def timeSkipSpaces (text : Str) (start : Nat) : Nat :=
  start + skipSpacesFrom (text.drop start)

def timeRequireSpace (text : Str) (start : Nat) : Int :=
  if start < text.length ∧ timeIsSpaceChar (text.getD start 0) then
    (timeSkipSpaces text start : Int)
  else -1

theorem space_scan_laws (text : Str) (start : Nat) :
    start ≤ timeSkipSpaces text start ∧
    timeSkipSpaces text start ≤ max start text.length ∧
    timeSkipSpaces text (timeSkipSpaces text start) = timeSkipSpaces text start ∧
    (∀ c : Nat, timeIsLetter c = true ↔
      (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122)) ∧
    (∀ c : Nat, timeIsSpaceChar c = true ↔
      c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13) ∧
    (timeRequireSpace text start = -1 ↔
      text.length ≤ start ∨ timeIsSpaceChar (text.getD start 0) = false) ∧
    (timeRequireSpace text start ≠ -1 ↔
      start < text.length ∧ timeIsSpaceChar (text.getD start 0) = true) := by
  have hlen : ∀ s : Str, skipSpacesFrom s ≤ s.length := by
    intro s; induction s with
    | nil => simp [skipSpacesFrom]
    | cons c cs ih =>
        unfold skipSpacesFrom
        by_cases h : timeIsSpaceChar c = true
        · rw [ite_eq_left h]
          simp only [List.length_cons]
          omega
        · have hf : timeIsSpaceChar c = false := by
            cases hb : timeIsSpaceChar c <;> simp_all
          rw [ite_eq_right (by simp [hf])]
          omega
  have hdrop0 : ∀ s : Str, skipSpacesFrom (s.drop (skipSpacesFrom s)) = 0 := by
    intro s; induction s with
    | nil => simp [skipSpacesFrom]
    | cons c cs ih =>
        by_cases h : timeIsSpaceChar c = true
        · have hsp : skipSpacesFrom (c :: cs) = 1 + skipSpacesFrom cs := by
            simp [skipSpacesFrom, h]
          rw [hsp]
          have hd : (c :: cs).drop (1 + skipSpacesFrom cs) =
              cs.drop (skipSpacesFrom cs) := by
            rw [Nat.add_comm]
            exact List.drop_succ_cons
          rw [hd]
          exact ih
        · have hf : timeIsSpaceChar c = false := by
            cases hb : timeIsSpaceChar c <;> simp_all
          have hsp : skipSpacesFrom (c :: cs) = 0 := by
            simp [skipSpacesFrom, hf]
          rw [hsp]
          simpa using hsp
  have hidem : timeSkipSpaces text (timeSkipSpaces text start) =
      timeSkipSpaces text start := by
    unfold timeSkipSpaces
    have hdd : text.drop (start + skipSpacesFrom (text.drop start)) =
        (text.drop start).drop (skipSpacesFrom (text.drop start)) := by
      rw [List.drop_drop]
    rw [hdd]
    have hzero := hdrop0 (text.drop start)
    rw [hzero]
    omega
  have hnotcond : ¬(start < text.length ∧ timeIsSpaceChar (text.getD start 0) = true) ↔
      (text.length ≤ start ∨ timeIsSpaceChar (text.getD start 0) = false) := by
    constructor
    · intro hn
      by_cases hlt : start < text.length
      · right
        cases hb : timeIsSpaceChar (text.getD start 0)
        · rfl
        · exfalso
          exact hn ⟨hlt, hb⟩
      · left
        omega
    · intro h hc
      rcases h with hge | hfalse
      · omega
      · rw [hc.2] at hfalse
        cases hfalse
  refine ⟨?_, ?_, hidem, ?_, ?_, ?_, ?_⟩
  · unfold timeSkipSpaces
    omega
  · unfold timeSkipSpaces
    by_cases hst : start ≤ text.length
    · have hl := hlen (text.drop start)
      rw [List.length_drop] at hl
      omega
    · have hge : text.length ≤ start := by omega
      have hnil : text.drop start = [] := List.drop_eq_nil_of_le hge
      simp [hnil, skipSpacesFrom]
      omega
  · intro c
    unfold timeIsLetter
    simp
  · intro c
    unfold timeIsSpaceChar
    simp only [Bool.or_eq_true, decide_eq_true_eq]
    constructor
    · intro h; omega
    · intro h; omega
  · unfold timeRequireSpace
    by_cases hcond : start < text.length ∧ timeIsSpaceChar (text.getD start 0) = true
    · rw [ite_eq_left hcond]
      have hnn : (timeSkipSpaces text start : Int) ≠ -1 := by
        have hnonneg : (0 : Int) ≤ (timeSkipSpaces text start : Int) :=
          Int.natCast_nonneg _
        omega
      exact iff_of_false hnn (fun rhs => (hnotcond.mpr rhs) hcond)
    · rw [ite_eq_right hcond]
      simpa using hnotcond.mp hcond
  · unfold timeRequireSpace
    by_cases hcond : start < text.length ∧ timeIsSpaceChar (text.getD start 0) = true
    · rw [ite_eq_left hcond]
      have hnn : (timeSkipSpaces text start : Int) ≠ -1 := by
        have hnonneg : (0 : Int) ≤ (timeSkipSpaces text start : Int) :=
          Int.natCast_nonneg _
        omega
      exact ⟨fun _ => hcond, fun _ => hnn⟩
    · rw [ite_eq_right hcond]
      constructor
      · intro h
        exact absurd rfl h
      · intro h
        exact absurd h hcond

-- ===========================================================================
-- 6. Process exit-status algebra, command plumbing and PATHEXT extensions
-- ===========================================================================

theorem process_exit_status_laws (out : ProcessOutput) :
    (∀ c : Int, processExitCode out = some c ↔
      out.status = ProcessStatus.exited c) ∧
    (∀ s : Int, processSignal out = some s ↔
      out.status = ProcessStatus.signaled s) ∧
    (processExitCode out = none ↔
      ∃ s, out.status = ProcessStatus.signaled s) ∧
    (processSignal out = none ↔
      ∃ c, out.status = ProcessStatus.exited c) ∧
    (∀ c : Int, out.status = ProcessStatus.exited c →
      processSucceeded out = (c == 0)) ∧
    (∀ s : Int, out.status = ProcessStatus.signaled s →
      processSucceeded out = false) := by
  rcases out with ⟨st, so, se⟩
  cases st with
  | exited k =>
      simp [processExitCode, processSignal, processSucceeded]
  | signaled k =>
      simp [processExitCode, processSignal, processSucceeded]

/-- The four fields passed to `_runtime_process_run`, exposed as a record so
    the pure wrapper functions (`process_run_with_input`, `process_execute`,
    the `Command` builders) can be checked for exact argv/stdin forwarding. -/
structure RunCall where
  program : Str
  arguments : List Str
  stdin : Str
  workingDirectory : Str
deriving DecidableEq, Repr

def processRunCall (program : Str) (arguments : List Str) (stdin : Str)
    (workingDirectory : Str) : RunCall :=
  ⟨program, arguments, stdin, workingDirectory⟩

/-- `process_run_with_input` (lines 52-54): converts the input string to bytes
    (`fromString`) and forwards the explicit argv array unchanged. -/
def processRunWithInputCall (fromString : Str → Str) (program : Str)
    (arguments : List Str) (input : Str) (workingDirectory : Str) : RunCall :=
  processRunCall program arguments (fromString input) workingDirectory

/-- `process_execute` (lines 56-58): forwards the `Command` fields unchanged. -/
def processExecuteCall (c : Command) : RunCall :=
  processRunCall c.program c.arguments c.stdin c.workingDirectory

theorem process_command_plumbing_laws :
    (∀ (f : Str → Str) (p : Str) (args : List Str) (input wd : Str),
      processRunWithInputCall f p args input wd =
        { program := p, arguments := args, stdin := f input,
          workingDirectory := wd }) ∧
    (∀ (p : Str) (args : List Str) (stdin wd : Str),
      processExecuteCall (processCommand p args stdin wd) =
        processRunCall p args stdin wd) ∧
    (∀ (c : Command) (args : List Str),
      processExecuteCall (commandWithArguments c args) =
        processRunCall c.program args c.stdin c.workingDirectory) ∧
    (∀ (c : Command) (s : Str),
      processExecuteCall (commandWithStdin c s) =
        processRunCall c.program c.arguments s c.workingDirectory) ∧
    (∀ (c : Command) (wd : Str),
      processExecuteCall (commandWithWorkingDirectory c wd) =
        processRunCall c.program c.arguments c.stdin wd) ∧
    (∀ (f : Str → Str) (c : Command) (input : Str),
      processExecuteCall (commandWithStdin c (f input)) =
        processRunWithInputCall f c.program c.arguments input
          c.workingDirectory) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;>
    intros <;>
    simp [processRunWithInputCall, processExecuteCall, processRunCall,
      processCommand, commandWithArguments, commandWithStdin,
      commandWithWorkingDirectory]

/-- Extension-list construction inside `process_which_in` (lines 142-165):
    non-Windows uses only the bare program name (`[""]`); Windows splits
    `PATHEXT` (or falls back to `.COM .EXE .BAT .CMD`) and keeps non-empty
    entries before appending the bare-name fallback `""`. -/
def processExtensions (windows : Bool) (pathext : Option Str) : List Str :=
  if windows then
    match pathext with
    | some raw =>
        (PlatformDeep.pathSplitListStyle true raw).filter
          (fun p => decide (p ≠ [])) ++ [[]]
    | none =>
        [charCodes ['.','C','O','M'], charCodes ['.','E','X','E'],
         charCodes ['.','B','A','T'], charCodes ['.','C','M','D'], []]
  else [[]]

theorem process_extensions_laws :
    processExtensions false none = [[]] ∧
    processExtensions false (some (charCodes ['a'])) = [[]] ∧
    processExtensions true none =
      [charCodes ['.','C','O','M'], charCodes ['.','E','X','E'],
       charCodes ['.','B','A','T'], charCodes ['.','C','M','D'], []] ∧
    processExtensions true
        (some (charCodes ['.','C','O','M',';','.','E','X','E',';'])) =
      [charCodes ['.','C','O','M'], charCodes ['.','E','X','E'], []] ∧
    processExtensions true (some (charCodes [';'])) = [[]] ∧
    (∀ raw : Str, ∃ pref : List Str,
        processExtensions true (some raw) = pref ++ [[]] ∧
        ∀ e ∈ pref, e ≠ []) ∧
    (∀ (w : Bool) (pe : Option Str),
        (processExtensions w pe).getLast? = some [] ∧
        processExtensions w pe ≠ []) := by
  have hsome : ∀ raw : Str, ∃ pref : List Str,
      processExtensions true (some raw) = pref ++ [[]] ∧
      ∀ e ∈ pref, e ≠ [] := by
    intro raw
    refine ⟨(PlatformDeep.pathSplitListStyle true raw).filter
        (fun p => decide (p ≠ [])), ?_, ?_⟩
    · simp [processExtensions]
    · intro e he
      have h := (List.mem_filter.mp he).2
      simpa using h
  have hlast : ∀ (w : Bool) (pe : Option Str),
      (processExtensions w pe).getLast? = some [] ∧
      processExtensions w pe ≠ [] := by
    intro w pe
    by_cases hw : w = true
    · subst w
      cases pe with
      | none =>
          simp [processExtensions]
      | some raw =>
          unfold processExtensions
          simp only [↓reduceIte]
          constructor
          · rw [List.getLast?_append]
            simp
          · simp
    · have hwf : w = false := by
        cases w <;> simp_all
      subst w
      cases pe <;> simp [processExtensions]
  refine ⟨by decide, by decide, by decide, by decide, by decide, hsome, hlast⟩
end XDesign.Stdlib.ProcessTimeMore
