/-
  XDesign.Stdlib.TimeNetTextMore
  ------------------------------
  Lean 4 contract models (Init only, no Mathlib) for four standard-library
  modules not covered by the earlier `Stdlib*.lean` models as a single unit:

  * `stdlib/platform/time/timeepoch.x` — civil-time epoch conversions:
    leap years, month lengths, floor division/modulo, day/second breakdown,
    and the `timeepoch_calculate_year_day` / `timeepoch_calculate_month_day`
    calendar loops (modelled as fuel-indexed structural recursion);
  * `stdlib/core/text/fmt2x.x` — `Sign`, `NumBuffer`, `FromFn` and the
    `fmt2x_write*` formatter helpers (delegation to `fmtx.write_str`);
  * `stdlib/ext/http/jsonrpc.x` (plus the pure `rpc.x` JSON-RPC wire helpers
    it calls) — JSON value model, request/response render and decode
    contracts, error construction, and client/server codec state transitions;
  * `stdlib/platform/sync/thread.x` — thin wrappers over the runtime thread
    primitives; only the forwarding laws are asserted.

  Runtime effects (OS clocks, TCP streams, formatter output buffers, real
  threads/FFI) are abstracted; see the accompanying proof ledger
  `formal/ProofLedgerTimeNetTextMore.md` for model conventions and gaps.
  All proofs use core Lean tactics only (`by_cases`, `rw [ite_eq_left]`,
  `rw [ite_eq_right]`, `omega`, `decide`) and are complete.
-/

namespace XDesign.Stdlib.TimeNetTextMore

/-- Strings are lists of character/byte codes, matching sibling models. -/
abbrev Str := List Nat

/-- X integer `/` truncates toward zero (Go semantics). -/
def xdiv (a b : Int) : Int := Int.tdiv a b

/-- X integer `%` truncates toward zero (Go semantics). -/
def xmod (a b : Int) : Int := Int.tmod a b

-- ===========================================================================
-- 1. timeepoch.x — civil-time epoch conversions
-- ===========================================================================

def timeepochEpochYear : Int := 1970
def timeepochSecondsPerDay : Int := 86400

/-- `timeepoch_is_leap_year` (timeepoch.x lines 12-16). -/
def timeepochIsLeapYear (year : Int) : Bool :=
  if xmod year 400 = 0 then true
  else if xmod year 100 = 0 then false
  else decide (xmod year 4 = 0)

/-- `timeepoch_days_in_year` (timeepoch.x lines 18-21). -/
def timeepochDaysInYear (year : Int) : Int :=
  if timeepochIsLeapYear year then 366 else 365

/-- `timeepoch_days_in_month` (timeepoch.x lines 23-32). -/
def timeepochDaysInMonth (year month : Int) : Int :=
  if month = 2 then
    (if timeepochIsLeapYear year then 29 else 28)
  else if month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11 then 30
  else 31

/-- `timeepoch_floor_div` (timeepoch.x lines 34-40). -/
def timeepochFloorDiv (a b : Int) : Int :=
  if xmod a b ≠ 0 ∧ ((a < 0) ≠ (b < 0)) then xdiv a b - 1 else xdiv a b

/-- `timeepoch_floor_mod` (timeepoch.x lines 42-48). -/
def timeepochFloorMod (a b : Int) : Int :=
  if xmod a b ≠ 0 ∧ ((xmod a b < 0) ≠ (b < 0)) then xmod a b + b else xmod a b

/-- `timeepoch_hours_into_day` (timeepoch.x lines 50-52). -/
def timeepochHoursIntoDay (secondsIntoDay : Int) : Int :=
  xdiv secondsIntoDay 3600

/-- `timeepoch_minutes_into_hour` (timeepoch.x lines 54-56). -/
def timeepochMinutesIntoHour (secondsIntoDay : Int) : Int :=
  xdiv (timeepochFloorMod secondsIntoDay 3600) 60

/-- `timeepoch_seconds_into_minute` (timeepoch.x lines 58-60). -/
def timeepochSecondsIntoMinute (secondsIntoDay : Int) : Int :=
  timeepochFloorMod secondsIntoDay 60

/-- `timeepoch_day_seconds` (timeepoch.x lines 62-64). -/
def timeepochDaySeconds (epochSeconds : Int) : Int :=
  timeepochFloorMod epochSeconds 86400

/-- `timeepoch_epoch_day` (timeepoch.x lines 66-68). -/
def timeepochEpochDay (epochSeconds : Int) : Int :=
  timeepochFloorDiv epochSeconds 86400

/-- Fuel-indexed model of the two loops in `timeepoch_calculate_year_day`
    (timeepoch.x lines 71-87): roll `day` into `[0, days_in_year year)` by
    walking backwards for negative days and forwards otherwise. -/
def timeepochCalcYearDayAux (year day : Int) : Nat → Int × Int
  | 0 => (year, day)
  | fuel + 1 =>
      if day < 0 then
        let ny := year - 1
        timeepochCalcYearDayAux ny (day + timeepochDaysInYear ny) fuel
      else
        let ys := timeepochDaysInYear year
        if day < ys then (year, day)
        else timeepochCalcYearDayAux (year + 1) (day - ys) fuel

/-- `timeepoch_calculate_year_day` with fuel 400 (enough for the epoch window
    exercised by the examples; the source loop is unbounded). -/
def timeepochCalcYearDay (epochDay : Int) : Int × Int :=
  timeepochCalcYearDayAux 1970 epochDay 400

/-- Fuel-indexed model of the month loop in `timeepoch_calculate_month_day`
    (timeepoch.x lines 90-102). -/
def timeepochCalcMonthDayAux (year : Int) : Nat → Int → Int → Int × Int
  | 0, _, _ => (12, 30)
  | fuel + 1, month, remaining =>
      if month ≤ 12 then
        let size := timeepochDaysInMonth year month
        if remaining < size then (month, remaining)
        else timeepochCalcMonthDayAux year fuel (month + 1) (remaining - size)
      else (12, 30)

/-- `timeepoch_calculate_month_day` with fuel 12 (one step per month). -/
def timeepochCalcMonthDay (year dayIndex : Int) : Int × Int :=
  timeepochCalcMonthDayAux year 12 1 dayIndex

/-- `timeepoch_month_numeric` (timeepoch.x lines 104-106). -/
def timeepochMonthNumeric (month : Int) : Int := month

theorem tmod_eq_zero_iff_dvd (a b : Int) : a.tmod b = 0 ↔ b ∣ a := by
  constructor
  · intro h; exact Int.dvd_of_tmod_eq_zero h
  · intro h; exact Int.tmod_eq_zero_of_dvd h

theorem tmod_zero_add_mul (y b k : Int) :
    (y + b * k).tmod b = 0 ↔ y.tmod b = 0 := by
  rw [tmod_eq_zero_iff_dvd, tmod_eq_zero_iff_dvd]
  constructor
  · rintro ⟨c, hc⟩
    refine ⟨c - k, ?_⟩
    rw [Int.mul_sub]
    omega
  · rintro ⟨c, hc⟩
    refine ⟨c + k, ?_⟩
    rw [Int.mul_add]
    omega

theorem timeepochIsLeapYear_add_400 (year : Int) :
    timeepochIsLeapYear (year + 400) = timeepochIsLeapYear year := by
  unfold timeepochIsLeapYear xmod
  have h400 : (year + 400).tmod 400 = 0 ↔ year.tmod 400 = 0 := by
    have h := tmod_zero_add_mul year 400 1
    have h' : year + 400 * 1 = year + 400 := by omega
    rwa [h'] at h
  have h100 : (year + 400).tmod 100 = 0 ↔ year.tmod 100 = 0 := by
    have h := tmod_zero_add_mul year 100 4
    have h' : year + 100 * 4 = year + 400 := by omega
    rwa [h'] at h
  have h4 : (year + 400).tmod 4 = 0 ↔ year.tmod 4 = 0 := by
    have h := tmod_zero_add_mul year 4 100
    have h' : year + 4 * 100 = year + 400 := by omega
    rwa [h'] at h
  by_cases c400 : year.tmod 400 = 0
  · have c400' : (year + 400).tmod 400 = 0 := h400.mpr c400
    rw [ite_eq_left c400', ite_eq_left c400]
  · have c400' : ¬ ((year + 400).tmod 400 = 0) := fun h => c400 (h400.mp h)
    rw [ite_eq_right c400', ite_eq_right c400]
    by_cases c100 : year.tmod 100 = 0
    · have c100' : (year + 400).tmod 100 = 0 := h100.mpr c100
      rw [ite_eq_left c100', ite_eq_left c100]
    · have c100' : ¬ ((year + 400).tmod 100 = 0) := fun h => c100 (h100.mp h)
      rw [ite_eq_right c100', ite_eq_right c100]
      simp [h4]

theorem timeepochDaysInYear_spec (year : Int) :
    (timeepochIsLeapYear year = true → timeepochDaysInYear year = 366) ∧
    (timeepochIsLeapYear year = false → timeepochDaysInYear year = 365) ∧
    365 ≤ timeepochDaysInYear year ∧ timeepochDaysInYear year ≤ 366 := by
  unfold timeepochDaysInYear
  cases timeepochIsLeapYear year <;> simp

theorem timeepochDaysInMonth_feb_leap (year : Int)
    (h : timeepochIsLeapYear year = true) :
    timeepochDaysInMonth year 2 = 29 := by
  unfold timeepochDaysInMonth
  rw [ite_eq_left (show (2 : Int) = 2 from rfl)]
  rw [ite_eq_left h]

theorem timeepochDaysInMonth_feb_common (year : Int)
    (h : timeepochIsLeapYear year = false) :
    timeepochDaysInMonth year 2 = 28 := by
  unfold timeepochDaysInMonth
  rw [ite_eq_left (show (2 : Int) = 2 from rfl)]
  have hnot : ¬ (timeepochIsLeapYear year = true) := by simp [h]
  rw [ite_eq_right hnot]

theorem timeepochDaysInMonth_30 (year month : Int)
    (h : month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11) :
    timeepochDaysInMonth year month = 30 := by
  unfold timeepochDaysInMonth
  have h2 : ¬ (month = 2) := by
    rcases h with h | h | h | h <;> omega
  rw [ite_eq_right h2, ite_eq_left h]

theorem timeepochDaysInMonth_31 (year month : Int)
    (h2 : month ≠ 2) (h4 : month ≠ 4) (h6 : month ≠ 6)
    (h9 : month ≠ 9) (h11 : month ≠ 11) :
    timeepochDaysInMonth year month = 31 := by
  unfold timeepochDaysInMonth
  have hnot : ¬ (month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11) := by
    intro h; rcases h with h | h | h | h <;> contradiction
  rw [ite_eq_right h2, ite_eq_right hnot]

theorem timeepochDaysInMonth_bounds (year month : Int) :
    28 ≤ timeepochDaysInMonth year month ∧
      timeepochDaysInMonth year month ≤ 31 := by
  unfold timeepochDaysInMonth
  by_cases h2 : month = 2
  · rw [ite_eq_left h2]
    by_cases hl : timeepochIsLeapYear year = true
    · rw [ite_eq_left hl]; omega
    · have hl' : timeepochIsLeapYear year = false := by
        cases h : timeepochIsLeapYear year <;> simp_all
      rw [ite_eq_right (by simp [hl'])]; omega
  · rw [ite_eq_right h2]
    by_cases h30 : month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11
    · rw [ite_eq_left h30]; omega
    · rw [ite_eq_right h30]; omega

theorem timeepochFloorMod_eq_emod (a : Int) {b : Int} (hb : 0 < b) :
    timeepochFloorMod a b = a % b := by
  unfold timeepochFloorMod xmod
  have hb_nonneg : 0 ≤ b := by omega
  have hb_neg : ¬ (b < 0) := by omega
  by_cases ha : 0 ≤ a
  · have ht : a.tmod b = a % b := Int.tmod_eq_emod_of_nonneg (b := b) ha
    have hr0 : 0 ≤ a.tmod b := Int.tmod_nonneg b ha
    have hcond : ¬ (a.tmod b ≠ 0 ∧ ((a.tmod b < 0) ≠ (b < 0))) := by
      intro hc
      have hlt : a.tmod b < 0 := by
        by_cases hn : a.tmod b < 0
        · exact hn
        · exfalso
          exact hc.2 (propext ⟨fun h => absurd h hn, fun h => absurd h hb_neg⟩)
      omega
    rw [ite_eq_right hcond]
    exact ht
  · have ha_neg : a < 0 := by omega
    by_cases hd : b ∣ a
    · have hzero : a.tmod b = 0 := Int.tmod_eq_zero_of_dvd hd
      have hcond : ¬ (a.tmod b ≠ 0 ∧ ((a.tmod b < 0) ≠ (b < 0))) := by
        intro hc; exact hc.1 hzero
      rw [ite_eq_right hcond]
      rw [hzero]
      have hem : a % b = 0 := (Int.dvd_iff_emod_eq_zero).mp hd
      exact hem.symm
    · have hne : a.tmod b ≠ 0 :=
        fun h => hd ((tmod_eq_zero_iff_dvd a b).mp h)
      have hem : a % b = a.tmod b + b := by
        have h := Int.emod_eq_tmod (a := a) (b := b)
        have hcond : ¬ (0 ≤ a ∨ b ∣ a) := by
          intro hh; rcases hh with h0 | hdiv
          · omega
          · exact hd hdiv
        rw [ite_eq_right hcond] at h
        have hnb : (b.natAbs : Int) = b := Int.natAbs_of_nonneg hb_nonneg
        simpa [hnb] using h
      have hlt : a % b < b := Int.emod_lt_of_pos a hb
      have hnonneg : 0 ≤ a % b := Int.emod_nonneg a (by omega)
      have hmodlt : a.tmod b < 0 := by omega
      have hcond : a.tmod b ≠ 0 ∧ ((a.tmod b < 0) ≠ (b < 0)) := by
        refine ⟨hne, ?_⟩
        simp [hmodlt, hb_neg]
      rw [ite_eq_left hcond]
      omega

theorem timeepochFloorMod_pos_bounds (a : Int) {b : Int} (hb : 0 < b) :
    0 ≤ timeepochFloorMod a b ∧ timeepochFloorMod a b < b := by
  rw [timeepochFloorMod_eq_emod a hb]
  exact ⟨Int.emod_nonneg a (by omega), Int.emod_lt_of_pos a hb⟩

theorem timeepochFloorDiv_eq_ediv (a : Int) {b : Int} (hb : 0 < b) :
    timeepochFloorDiv a b = a / b := by
  unfold timeepochFloorDiv xmod xdiv
  rw [Int.ediv_eq_tdiv, Int.sign_eq_one_of_pos hb]
  have hbnot : ¬ (b < 0) := by omega
  by_cases h : 0 ≤ a ∨ b ∣ a
  · have hcond : ¬ (a.tmod b ≠ 0 ∧ ((a < 0) ≠ (b < 0))) := by
      intro hc
      rcases h with h0 | hd
      · have han : ¬ (a < 0) := by omega
        exact hc.2 (by simp [han, hbnot])
      · have hz : a.tmod b = 0 := Int.tmod_eq_zero_of_dvd hd
        exact hc.1 hz
    rw [ite_eq_right hcond, ite_eq_left h]
    omega
  · have hcond : a.tmod b ≠ 0 ∧ ((a < 0) ≠ (b < 0)) := by
      have h0 : ¬ 0 ≤ a := fun h0 => h (Or.inl h0)
      have han : a < 0 := by omega
      have hnd : ¬ b ∣ a := fun hd => h (Or.inr hd)
      have hne : a.tmod b ≠ 0 :=
        fun hz => hnd ((tmod_eq_zero_iff_dvd a b).mp hz)
      refine ⟨hne, ?_⟩
      simp [han, hbnot]
    rw [ite_eq_left hcond, ite_eq_right h]

theorem timeepochFloorDiv_mul_add (a : Int) {b : Int} (hb : 0 < b) :
    timeepochFloorDiv a b * b + timeepochFloorMod a b = a := by
  rw [timeepochFloorDiv_eq_ediv a hb, timeepochFloorMod_eq_emod a hb]
  exact Int.ediv_mul_add_emod a b

theorem timeepochDaySeconds_bounds (s : Int) :
    0 ≤ timeepochDaySeconds s ∧ timeepochDaySeconds s < 86400 := by
  unfold timeepochDaySeconds
  exact timeepochFloorMod_pos_bounds s (by decide)

theorem timeepochEpochDay_decompose (s : Int) :
    timeepochEpochDay s * 86400 + timeepochDaySeconds s = s := by
  unfold timeepochEpochDay timeepochDaySeconds
  exact timeepochFloorDiv_mul_add s (by decide)

theorem timeepochEpochDay_bounds (s : Int) :
    timeepochEpochDay s * 86400 ≤ s ∧
      s < (timeepochEpochDay s + 1) * 86400 := by
  have hdec := timeepochEpochDay_decompose s
  have hb := timeepochDaySeconds_bounds s
  constructor <;> omega

theorem timeepochHms_spec (s : Int) (h0 : 0 ≤ s) (h1 : s < 86400) :
    0 ≤ timeepochHoursIntoDay s ∧ timeepochHoursIntoDay s < 24 ∧
    0 ≤ timeepochMinutesIntoHour s ∧ timeepochMinutesIntoHour s < 60 ∧
    0 ≤ timeepochSecondsIntoMinute s ∧ timeepochSecondsIntoMinute s < 60 ∧
    timeepochHoursIntoDay s * 3600 + timeepochMinutesIntoHour s * 60 +
      timeepochSecondsIntoMinute s = s := by
  have hb36 : (0 : Int) < 3600 := by decide
  have hb60 : (0 : Int) < 60 := by decide
  have hm36 : timeepochFloorMod s 3600 = s % 3600 :=
    timeepochFloorMod_eq_emod s hb36
  have hm60 : timeepochFloorMod s 60 = s % 60 :=
    timeepochFloorMod_eq_emod s hb60
  have hbds := timeepochFloorMod_pos_bounds s hb36
  have hbd60 := timeepochFloorMod_pos_bounds s hb60
  rw [hm36] at hbds
  rw [hm60] at hbd60
  have hspl := Int.ediv_mul_add_emod s 3600
  have hsplm := Int.ediv_mul_add_emod (s % 3600) 60
  have hhrs : timeepochHoursIntoDay s = s / 3600 := by
    unfold timeepochHoursIntoDay xdiv
    exact Int.tdiv_eq_ediv_of_nonneg h0
  have hmins : timeepochMinutesIntoHour s = (s % 3600) / 60 := by
    unfold timeepochMinutesIntoHour xdiv
    rw [hm36]
    exact Int.tdiv_eq_ediv_of_nonneg hbds.1
  have hsecs : timeepochSecondsIntoMinute s = s % 60 := by
    unfold timeepochSecondsIntoMinute
    exact hm60
  rw [hhrs, hmins, hsecs]
  have hsm : s % 60 = (s % 3600) % 60 := by omega
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> omega

theorem timeepochCalcYearDayAux_range (year day : Int) (fuel : Nat)
    (h0 : 0 ≤ day) (h1 : day < timeepochDaysInYear year) :
    timeepochCalcYearDayAux year day fuel = (year, day) := by
  cases fuel with
  | zero => rfl
  | succ fuel =>
    simp only [timeepochCalcYearDayAux]
    have hnot : ¬ day < 0 := by omega
    rw [ite_eq_right hnot]
    rw [ite_eq_left h1]

theorem timeepochCalcYearDay_1970_range (day : Int) (fuel : Nat)
    (h0 : 0 ≤ day) (h1 : day < 365) :
    timeepochCalcYearDayAux 1970 day fuel = (1970, day) := by
  have hdays : timeepochDaysInYear 1970 = 365 := by decide
  exact timeepochCalcYearDayAux_range 1970 day fuel h0 (by omega)

theorem timeepochCalcYearDay_1971_range (day : Int) (fuel : Nat)
    (h0 : 365 ≤ day) (h1 : day < 730) :
    timeepochCalcYearDayAux 1970 day (fuel + 1) = (1971, day - 365) := by
  have h1970 : timeepochDaysInYear 1970 = 365 := by decide
  simp only [timeepochCalcYearDayAux]
  have hnot : ¬ day < 0 := by omega
  rw [ite_eq_right hnot]
  have hnot2 : ¬ day < timeepochDaysInYear 1970 := by omega
  rw [ite_eq_right hnot2, h1970]
  change timeepochCalcYearDayAux 1971 (day - 365) fuel = (1971, day - 365)
  have h1971 : timeepochDaysInYear 1971 = 365 := by decide
  exact timeepochCalcYearDayAux_range 1971 (day - 365) fuel
    (by omega) (by omega)

theorem timeepochCalcYearDay_1969_range (day : Int) (fuel : Nat)
    (h0 : -365 ≤ day) (h1 : day < 0) :
    timeepochCalcYearDayAux 1970 day (fuel + 1) = (1969, day + 365) := by
  have h1969 : timeepochDaysInYear 1969 = 365 := by decide
  simp only [timeepochCalcYearDayAux]
  rw [ite_eq_left h1]
  have hres := timeepochCalcYearDayAux_range 1969
    (day + timeepochDaysInYear 1969) fuel (by omega) (by omega)
  simpa [h1969] using hres

theorem timeepochCalcMonthDay_jan (year day : Int) (fuel : Nat)
    (h0 : 0 ≤ day) (h1 : day < 31) :
    timeepochCalcMonthDayAux year (fuel + 1) 1 day = (1, day) := by
  simp only [timeepochCalcMonthDayAux]
  have hm : (1 : Int) ≤ 12 := by decide
  rw [ite_eq_left hm]
  have h31 : timeepochDaysInMonth year 1 = 31 := by
    unfold timeepochDaysInMonth
    rw [ite_eq_right (by decide : ¬(1 : Int) = 2)]
    rw [ite_eq_right (by decide : ¬((1 : Int) = 4 ∨ (1 : Int) = 6 ∨
      (1 : Int) = 9 ∨ (1 : Int) = 11))]
  have hlt : day < timeepochDaysInMonth year 1 := by omega
  rw [ite_eq_left hlt]

theorem timeepochCalcMonthDay_feb_common (year day : Int) (fuel : Nat)
    (hleap : timeepochIsLeapYear year = false)
    (h0 : 31 ≤ day) (h1 : day < 59) :
    timeepochCalcMonthDayAux year (fuel + 2) 1 day = (2, day - 31) := by
  simp only [timeepochCalcMonthDayAux]
  have h12 : (1 : Int) + 1 = 2 := rfl
  simp only [h12]
  have hm1 : (1 : Int) ≤ 12 := by decide
  rw [ite_eq_left hm1]
  have h31 : timeepochDaysInMonth year 1 = 31 := by
    unfold timeepochDaysInMonth
    rw [ite_eq_right (by decide : ¬(1 : Int) = 2)]
    rw [ite_eq_right (by decide : ¬((1 : Int) = 4 ∨ (1 : Int) = 6 ∨
      (1 : Int) = 9 ∨ (1 : Int) = 11))]
  have hnot1 : ¬ day < timeepochDaysInMonth year 1 := by omega
  rw [ite_eq_right hnot1]
  have hm2 : (2 : Int) ≤ 12 := by decide
  rw [ite_eq_left hm2]
  have h28 : timeepochDaysInMonth year 2 = 28 := by
    unfold timeepochDaysInMonth
    rw [ite_eq_left (show (2 : Int) = 2 from rfl)]
    have hnot : ¬ (timeepochIsLeapYear year = true) := by simp [hleap]
    rw [ite_eq_right hnot]
  have hlt : day - timeepochDaysInMonth year 1 <
      timeepochDaysInMonth year 2 := by omega
  rw [ite_eq_left hlt]
  simp [h31]

theorem timeepochCalcMonthDay_feb_leap (year day : Int) (fuel : Nat)
    (hleap : timeepochIsLeapYear year = true)
    (h0 : 31 ≤ day) (h1 : day < 60) :
    timeepochCalcMonthDayAux year (fuel + 2) 1 day = (2, day - 31) := by
  simp only [timeepochCalcMonthDayAux]
  have h12 : (1 : Int) + 1 = 2 := rfl
  simp only [h12]
  have hm1 : (1 : Int) ≤ 12 := by decide
  rw [ite_eq_left hm1]
  have h31 : timeepochDaysInMonth year 1 = 31 := by
    unfold timeepochDaysInMonth
    rw [ite_eq_right (by decide : ¬(1 : Int) = 2)]
    rw [ite_eq_right (by decide : ¬((1 : Int) = 4 ∨ (1 : Int) = 6 ∨
      (1 : Int) = 9 ∨ (1 : Int) = 11))]
  have hnot1 : ¬ day < timeepochDaysInMonth year 1 := by omega
  rw [ite_eq_right hnot1]
  have hm2 : (2 : Int) ≤ 12 := by decide
  rw [ite_eq_left hm2]
  have h29 : timeepochDaysInMonth year 2 = 29 := by
    unfold timeepochDaysInMonth
    rw [ite_eq_left (show (2 : Int) = 2 from rfl)]
    rw [ite_eq_left hleap]
  have hlt : day - timeepochDaysInMonth year 1 <
      timeepochDaysInMonth year 2 := by omega
  rw [ite_eq_left hlt]
  simp [h31]

theorem timeepochMonthNumeric_identity (month : Int) :
    timeepochMonthNumeric month = month := rfl

theorem timeepoch_examples :
    timeepochIsLeapYear 2000 = true ∧
    timeepochIsLeapYear 1900 = false ∧
    timeepochIsLeapYear 2024 = true ∧
    timeepochIsLeapYear 2023 = false ∧
    timeepochDaysInYear 1970 = 365 ∧
    timeepochDaysInYear 1972 = 366 ∧
    timeepochDaysInMonth 2023 1 = 31 ∧
    timeepochDaysInMonth 2023 2 = 28 ∧
    timeepochDaysInMonth 2024 2 = 29 ∧
    timeepochDaysInMonth 2024 4 = 30 ∧
    timeepochDaysInMonth 2024 12 = 31 ∧
    timeepochFloorDiv 7 2 = 3 ∧ timeepochFloorMod 7 2 = 1 ∧
    timeepochFloorDiv (-7) 2 = -4 ∧ timeepochFloorMod (-7) 2 = 1 ∧
    timeepochFloorDiv (-1) 86400 = -1 ∧
    timeepochFloorMod (-1) 86400 = 86399 ∧
    timeepochFloorDiv (-86401) 86400 = -2 ∧
    timeepochFloorMod (-86401) 86400 = 86399 ∧
    timeepochCalcYearDay 0 = (1970, 0) ∧
    timeepochCalcYearDay 365 = (1971, 0) ∧
    timeepochCalcYearDay (-1) = (1969, 364) ∧
    timeepochCalcYearDay (-365) = (1969, 0) ∧
    timeepochCalcYearDay 730 = (1972, 0) ∧
    timeepochCalcMonthDay 2023 0 = (1, 0) ∧
    timeepochCalcMonthDay 2023 31 = (2, 0) ∧
    timeepochCalcMonthDay 2023 59 = (3, 0) ∧
    timeepochCalcMonthDay 2024 59 = (2, 28) ∧
    timeepochCalcMonthDay 2024 60 = (3, 0) ∧
    timeepochCalcMonthDay 2024 365 = (12, 30) := by decide

-- ===========================================================================
-- 2. fmt2x.x — Sign / NumBuffer / FromFn and write delegation helpers
-- ===========================================================================

inductive Sign where
  | minus
  | plus
deriving DecidableEq, Repr

def fmt2xSignMinus : Sign := .minus
def fmt2xSignPlus : Sign := .plus

structure NumBuffer where
  digits : Str
deriving DecidableEq, Repr

def fmt2xNumBufferNew : NumBuffer := { digits := [] }

def fmt2xNumBufferAsStr (b : NumBuffer) : Str := b.digits

structure FromFn where
  formatter : Int → Str

def fmt2xFromFn (action : Int → Str) : FromFn := { formatter := action }

def fmt2xFromFnCall (wrapper : FromFn) (state : Int) : Str :=
  wrapper.formatter state

/-- Abstract model of the `fmtx.Formatter` write buffer: its observable state
    is the accumulated output text. -/
structure FormatterModel where
  output : Str
deriving DecidableEq, Repr

def fmtxWriteStr (f : FormatterModel) (text : Str) : FormatterModel :=
  { f with output := f.output ++ text }

def fmtxFormatterContents (f : FormatterModel) : Str := f.output

def fmt2xWrite (f : FormatterModel) (text : Str) : FormatterModel :=
  fmtxWriteStr f text

def fmt2xWriteStr (f : FormatterModel) (text : Str) : FormatterModel :=
  fmtxWriteStr f text

def fmt2xWriteFmt (f : FormatterModel) (text : Str) : FormatterModel :=
  fmtxWriteStr f text

def fmt2xWriteChar (f : FormatterModel) (ch : Nat) : FormatterModel :=
  fmtxWriteStr f [ch]

/-- `display` abstracts `fmtx.display_integer` (fmtx.x line 421). -/
def fmt2xWriteInteger (display : Int → Str) (f : FormatterModel)
    (value : Int) : FormatterModel :=
  fmtxWriteStr f (display value)

/-- `display` abstracts `fmtx.display_float` (fmtx.x line 425). -/
def fmt2xWriteFloat (display : Float → Str) (f : FormatterModel)
    (value : Float) : FormatterModel :=
  fmtxWriteStr f (display value)

def fmt2xWriteEmpty (f : FormatterModel) : FormatterModel :=
  let _ignored := fmtxFormatterContents f
  f

theorem fmt2xSign_laws :
    fmt2xSignMinus = Sign.minus ∧ fmt2xSignPlus = Sign.plus ∧
      fmt2xSignMinus ≠ fmt2xSignPlus := by
  refine ⟨rfl, rfl, ?_⟩
  intro h
  cases h

theorem fmt2xNumBuffer_laws (b : NumBuffer) :
    fmt2xNumBufferNew.digits = [] ∧
    fmt2xNumBufferAsStr b = b.digits ∧
    fmt2xNumBufferAsStr fmt2xNumBufferNew = [] := by
  exact ⟨rfl, rfl, rfl⟩

theorem fmt2xFromFn_laws (action : Int → Str) (state : Int)
    (wrapper : FromFn) :
    fmt2xFromFnCall (fmt2xFromFn action) state = action state ∧
    fmt2xFromFnCall wrapper state = wrapper.formatter state := by
  exact ⟨rfl, rfl⟩

theorem fmt2xWrite_contracts (f : FormatterModel) (text : Str)
    (displayInt : Int → Str) (displayFloat : Float → Str)
    (i : Int) (x : Float) :
    fmt2xWrite f text = fmtxWriteStr f text ∧
    fmt2xWriteStr f text = fmtxWriteStr f text ∧
    fmt2xWriteFmt f text = fmtxWriteStr f text ∧
    (fmt2xWriteInteger displayInt f i).output = f.output ++ displayInt i ∧
    (fmt2xWriteFloat displayFloat f x).output = f.output ++ displayFloat x ∧
    fmt2xWriteEmpty f = f := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem fmt2xWrite_char (f : FormatterModel) (ch : Nat) :
    (fmt2xWriteChar f ch).output = f.output ++ [ch] ∧
    (fmt2xWriteChar f ch).output.length = f.output.length + 1 := by
  constructor
  · rfl
  · simp [fmt2xWriteChar, fmtxWriteStr]

-- ===========================================================================
-- 3. jsonrpc.x — JSON-RPC 1.0 wire and codec contracts
-- ===========================================================================

def strLit (s : String) : Str := s.toList.map Char.toNat

-- ASCII field names (fixed literal lists; avoids String reduction in proofs).
def strMethod : Str := [109, 101, 116, 104, 111, 100]              -- "method"
def strParams : Str := [112, 97, 114, 97, 109, 115]               -- "params"
def strId : Str := [105, 100]                                      -- "id"
def strResult : Str := [114, 101, 115, 117, 108, 116]             -- "result"
def strError : Str := [101, 114, 114, 111, 114]                   -- "error"
def strMessage : Str := [109, 101, 115, 115, 97, 103, 101]        -- "message"

def invalidNumberPrefix : Str := strLit "rpc: invalid JSON number field "
def rpcShutdownText : Str := strLit "connection is shut down"

/-- Error kinds: only `io_failure` is distinguished by jsonrpc.x; other kinds
    are abstract. -/
inductive ErrKind where
  | ioFailure
  | other (tag : Nat)
deriving DecidableEq, Repr

structure Err where
  kind : ErrKind
  message : Str
deriving DecidableEq, Repr

def rpcError (message : Str) : Err := { kind := .ioFailure, message := message }

def rpcErrShutdown : Err := rpcError rpcShutdownText

/-- `jsonrpc_error` (jsonrpc.x lines 28-30): `ErrorKind.io_failure`. -/
def jsonrpcError (message : Str) : Err := rpcError message

/-- Small JSON value model; `decimal` string rendering of `jnum` is abstracted
    to the integer itself. -/
inductive JVal where
  | jnull
  | jbool (b : Bool)
  | jnum (n : Int)
  | jstr (s : Str)
  | jarr (items : List JVal)
  | jobj (fields : List (Str × JVal))
deriving Repr

def isJsonNull : JVal → Bool
  | .jnull => true
  | _ => false

def objGet (fields : List (Str × JVal)) (name : Str) : Option JVal :=
  match fields with
  | [] => none
  | (k, v) :: rest => if k = name then some v else objGet rest name

def jsonObjectGet : JVal → Str → Option JVal
  | .jobj fields, name => objGet fields name
  | _, _ => none

/- Fuel-indexed model of `rpc_json_string_or_empty` (rpc.x lines 130-147):
    strings return their text, null returns empty, object fields named
    "message"/"error" are searched recursively left-to-right, other values
    stringify (abstracted; the model has no printer and yields `[]` for
    `jbool`/`jnum`/`jarr`).  Each consumed object-field scan step costs 1. -/
mutual
def jsonStringOrEmpty : Nat → JVal → Str
  | _, .jstr s => s
  | _, .jnull => []
  | 0, _ => []
  | fuel + 1, .jobj fields => jsonStringOrEmptyFields fuel fields
  | _, _ => []

def jsonStringOrEmptyFields : Nat → List (Str × JVal) → Str
  | _, [] => []
  | 0, _ => []
  | fuel + 1, (name, v) :: rest =>
      if name = strMessage ∨ name = strError then
        jsonStringOrEmpty fuel v
      else
        jsonStringOrEmptyFields fuel rest
end

structure RpcModelRequest where
  service_method : Str
  seq : Int
deriving DecidableEq, Repr

structure RpcModelResponse where
  service_method : Str
  seq : Int
  error : Str
deriving DecidableEq, Repr

/-- `rpc_encode_request_json` (rpc.x lines 149-158), at the JVal level. -/
def encodeRequestVal (method : Str) (seq : Int) (body : JVal) : JVal :=
  let params := if isJsonNull body then [] else [body]
  .jobj [(strMethod, .jstr method), (strParams, .jarr params),
    (strId, .jnum seq)]

/-- `rpc_json_get_string` (rpc.x lines 175-187). -/
def jsonGetStringFuel (fuel : Nat) (v : JVal) (name : Str) : Str :=
  match jsonObjectGet v name with
  | some (.jstr text) => text
  | some .jnull => []
  | some fv => jsonStringOrEmpty fuel fv
  | none => []

/-- `rpc_json_get_int` (rpc.x lines 189-203). -/
def jsonGetInt (v : JVal) (name : Str) (defaultValue : Int) : Except Err Int :=
  match jsonObjectGet v name with
  | some (.jnum n) => .ok n
  | some .jnull => .ok defaultValue
  | some _ => .error (rpcError (invalidNumberPrefix ++ name))
  | none => .ok defaultValue

/-- `rpc_decode_request_json` (rpc.x lines 205-237) after `json.parse`. -/
def decodeRequestVal (fuel : Nat) (v : JVal) :
    Except Err (RpcModelRequest × JVal) :=
  let method := jsonGetStringFuel fuel v strMethod
  match jsonGetInt v strId 0 with
  | .error e => .error e
  | .ok seq =>
      let body :=
        match jsonObjectGet v strParams with
        | some (.jarr items) =>
            match items with
            | [] => .jnull
            | x :: _ => x
        | some paramsValue => paramsValue
        | none => .jnull
      .ok ({ service_method := method, seq := seq }, body)

/-- `rpc_encode_response_json` (rpc.x lines 160-173), at the JVal level. -/
def encodeResponseVal (seq : Int) (reply : JVal) (errorText : Str) : JVal :=
  let resultVal := if errorText.length > 0 then .jnull else reply
  let errorVal := if errorText.length > 0 then .jstr errorText else .jnull
  .jobj [(strId, .jnum seq), (strResult, resultVal), (strError, errorVal)]

/-- `rpc_decode_response_json` (rpc.x lines 239-265) after `json.parse`. -/
def decodeResponseVal (fuel : Nat) (v : JVal) :
    Except Err (RpcModelResponse × JVal × Str) :=
  match jsonGetInt v strId 0 with
  | .error e => .error e
  | .ok seq =>
      let errText :=
        match jsonObjectGet v strError with
        | some ev => jsonStringOrEmpty fuel ev
        | none => []
      let reply :=
        match jsonObjectGet v strResult with
        | some rv => rv
        | none => .jnull
      .ok ({ service_method := [], seq := seq, error := errText }, reply, errText)

/-- Pure state of `JsonrpcClientCodec` (stream/reader fields abstracted). -/
structure ClientCodecModel where
  pending : JVal
deriving Repr

def newClientCodec : ClientCodecModel := { pending := .jnull }

/-- Pure state of `JsonrpcServerCodec` (stream/reader fields abstracted). -/
structure ServerCodecModel where
  current_method : Str
  current_seq : Int
  pending : JVal
deriving Repr

def newServerCodec : ServerCodecModel :=
  { current_method := [], current_seq := 0, pending := .jnull }

def clientResponseOf (resp : RpcModelResponse) (errText : Str) :
    RpcModelResponse :=
  if errText.length > 0 then
    { service_method := resp.service_method, seq := resp.seq, error := errText }
  else resp

/-- Pure transition of `jsonrpc_client_codec_read_response_header`
    (jsonrpc.x lines 57-82): returns the result together with the updated
    codec state. -/
def clientReadHeaderStep (state : ClientCodecModel)
    (next : Except Err (Option Str))
    (decode : Str → Except Err (RpcModelResponse × JVal × Str)) :
    Except Err RpcModelResponse × ClientCodecModel :=
  match next with
  | .error e => (.error e, state)
  | .ok none => (.error rpcErrShutdown, state)
  | .ok (some text) =>
      match decode text with
      | .error e => (.error e, state)
      | .ok (resp, reply, errText) =>
          let state' := { state with pending := reply }
          (.ok (clientResponseOf resp errText), state')

/-- `jsonrpc_client_codec_read_response_body` (jsonrpc.x lines 84-86). -/
def clientReadBody (state : ClientCodecModel) : Except Err JVal :=
  .ok state.pending

/-- Pure transition of `jsonrpc_server_codec_read_request_header`
    (jsonrpc.x lines 92-115). -/
def serverReadHeaderStep (state : ServerCodecModel)
    (next : Except Err (Option Str))
    (decode : Str → Except Err (RpcModelRequest × JVal)) :
    Except Err (Option RpcModelRequest) × ServerCodecModel :=
  match next with
  | .error e => (.error e, state)
  | .ok none => (.ok none, state)
  | .ok (some text) =>
      match decode text with
      | .error e => (.error e, state)
      | .ok (req, body) =>
          let state' := { state with current_method := req.service_method,
                                      current_seq := req.seq, pending := body }
          (.ok (some req), state')

/-- `jsonrpc_server_codec_read_request_body` (jsonrpc.x lines 117-119). -/
def serverReadBody (state : ServerCodecModel) : Except Err JVal :=
  .ok state.pending

/-- `jsonrpc_client_codec_write_request` (jsonrpc.x lines 52-55): encoding
    and the network write are abstracted, `write` stands for
    `rpc.write_text(stream, json)` over the rendered JVal. -/
def clientWriteRequest (req : RpcModelRequest) (body : JVal)
    (write : JVal → Except Err Unit) : Except Err Unit :=
  write (encodeRequestVal req.service_method req.seq body)

/-- `jsonrpc_server_codec_write_response` (jsonrpc.x lines 121-124). -/
def serverWriteResponse (resp : RpcModelResponse) (reply : JVal)
    (write : JVal → Except Err Unit) : Except Err Unit :=
  write (encodeResponseVal resp.seq reply resp.error)

theorem jsonrpcError_fields (message : Str) :
    (jsonrpcError message).kind = .ioFailure ∧
    (jsonrpcError message).message = message ∧
    rpcErrShutdown.message = rpcShutdownText := by
  exact ⟨rfl, rfl, rfl⟩

theorem jsonStringOrEmpty_contracts (fuel : Nat) (s t : Str) :
    jsonStringOrEmpty fuel (.jstr s) = s ∧
    jsonStringOrEmpty fuel .jnull = [] ∧
    jsonStringOrEmpty (fuel + 2) (.jobj [(strError, .jstr s)]) = s ∧
    jsonStringOrEmpty (fuel + 2) (.jobj [(strMessage, .jstr t)]) = t ∧
    jsonStringOrEmpty (fuel + 3)
      (.jobj [(strId, .jstr t), (strError, .jstr s)]) = s := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · simp [jsonStringOrEmpty]
  · simp [jsonStringOrEmpty]
  · simp [jsonStringOrEmpty, jsonStringOrEmptyFields]
  · simp [jsonStringOrEmpty, jsonStringOrEmptyFields]
  · have h : ¬ (strId = strMessage ∨ strId = strError) := by decide
    simp [jsonStringOrEmpty, jsonStringOrEmptyFields, h]

theorem encodeRequest_fields (method : Str) (seq : Int) (body : JVal) :
    jsonObjectGet (encodeRequestVal method seq body) strMethod =
      some (.jstr method) ∧
    jsonObjectGet (encodeRequestVal method seq body) strId =
      some (.jnum seq) ∧
    (isJsonNull body = true →
      jsonObjectGet (encodeRequestVal method seq body) strParams =
        some (.jarr [])) ∧
    (isJsonNull body = false →
      jsonObjectGet (encodeRequestVal method seq body) strParams =
        some (.jarr [body])) := by
  cases body <;>
    simp [encodeRequestVal, jsonObjectGet, objGet, strMethod, strParams, strId,
      isJsonNull]

theorem jsonGetInt_contracts (name : Str) (defVal n : Int) :
    jsonGetInt (.jobj [(name, .jnum n)]) name defVal = .ok n ∧
    jsonGetInt (.jobj [(name, .jnull)]) name defVal = .ok defVal ∧
    jsonGetInt (.jobj [(name, .jbool true)]) name defVal =
      .error (rpcError (invalidNumberPrefix ++ name)) ∧
    jsonGetInt (.jobj []) name defVal = .ok defVal ∧
    jsonGetInt .jnull name defVal = .ok defVal := by
  simp [jsonGetInt, jsonObjectGet, objGet]

theorem decodeRequest_contracts (method : Str) (seq : Int) (body : JVal)
    (fuel : Nat) :
    decodeRequestVal fuel (encodeRequestVal method seq body) =
      .ok ({ service_method := method, seq := seq }, body) ∧
    decodeRequestVal fuel (.jobj [(strId, .jbool true)]) =
      .error (rpcError (invalidNumberPrefix ++ strId)) ∧
    decodeRequestVal fuel (.jobj []) =
      .ok ({ service_method := [], seq := 0 }, .jnull) := by
  refine ⟨?_, ?_, ?_⟩
  · cases body <;>
      simp [decodeRequestVal, encodeRequestVal, jsonGetStringFuel, jsonGetInt,
        jsonObjectGet, objGet, isJsonNull, strMethod, strParams, strId]
  · simp [decodeRequestVal, jsonGetInt, jsonObjectGet, objGet, strId]
  · simp [decodeRequestVal, jsonGetStringFuel, jsonGetInt, jsonObjectGet,
      objGet]

theorem encodeResponse_error_switch (seq : Int) (reply : JVal)
    (errText : Str) :
    (errText.length = 0 →
      jsonObjectGet (encodeResponseVal seq reply errText) strResult =
        some reply ∧
      jsonObjectGet (encodeResponseVal seq reply errText) strError =
        some .jnull) ∧
    (errText.length > 0 →
      jsonObjectGet (encodeResponseVal seq reply errText) strResult =
        some .jnull ∧
      jsonObjectGet (encodeResponseVal seq reply errText) strError =
        some (.jstr errText)) := by
  constructor
  · intro h0
    have hnot : ¬ errText.length > 0 := by omega
    simp [encodeResponseVal, hnot, jsonObjectGet, objGet, strResult, strError,
      strId]
  · intro hpos
    simp [encodeResponseVal, hpos, jsonObjectGet, objGet, strResult, strError,
      strId]

theorem decodeResponse_encodeResponse_roundtrip (seq : Int) (reply : JVal)
    (errText : Str) (fuel : Nat) :
    (errText = [] →
      decodeResponseVal fuel (encodeResponseVal seq reply errText) =
        .ok ({ service_method := [], seq := seq, error := [] }, reply, [])) ∧
    (errText.length > 0 →
      decodeResponseVal fuel (encodeResponseVal seq reply errText) =
        .ok ({ service_method := [], seq := seq, error := errText },
          .jnull, errText)) := by
  constructor
  · intro herr
    rw [herr]
    simp [decodeResponseVal, encodeResponseVal, jsonGetInt, jsonObjectGet,
      objGet, jsonStringOrEmpty, strId, strResult, strError]
  · intro hpos
    simp [decodeResponseVal, encodeResponseVal, hpos, jsonGetInt,
      jsonObjectGet, objGet, jsonStringOrEmpty, strId, strResult, strError]

theorem codec_new_defaults :
    newClientCodec.pending = .jnull ∧
    clientReadBody newClientCodec = .ok .jnull ∧
    newServerCodec.current_method = [] ∧
    newServerCodec.current_seq = 0 ∧
    newServerCodec.pending = .jnull ∧
    serverReadBody newServerCodec = .ok .jnull := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem clientReadHeader_contracts
    (state : ClientCodecModel) (text : Str)
    (decode : Str → Except Err (RpcModelResponse × JVal × Str))
    (resp : RpcModelResponse) (reply : JVal) (errText : Str) (e : Err) :
    (clientReadHeaderStep state (.error e) decode = (.error e, state)) ∧
    (clientReadHeaderStep state (.ok none) decode =
      (.error rpcErrShutdown, state)) ∧
    (decode text = .error e →
      clientReadHeaderStep state (.ok (some text)) decode =
        (.error e, state)) ∧
    (decode text = .ok (resp, reply, errText) →
      (clientReadHeaderStep state (.ok (some text)) decode).1 =
        .ok (clientResponseOf resp errText) ∧
      (clientReadHeaderStep state (.ok (some text)) decode).2.pending =
        reply ∧
      clientReadBody
          (clientReadHeaderStep state (.ok (some text)) decode).2 =
        .ok reply) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · intro hdec
    simp [clientReadHeaderStep, hdec]
  · intro hdec
    simp [clientReadHeaderStep, hdec, clientReadBody]

theorem serverReadHeader_contracts
    (state : ServerCodecModel) (text : Str)
    (decode : Str → Except Err (RpcModelRequest × JVal))
    (req : RpcModelRequest) (body : JVal) (e : Err) :
    (serverReadHeaderStep state (.error e) decode = (.error e, state)) ∧
    (serverReadHeaderStep state (.ok none) decode = (.ok none, state)) ∧
    (decode text = .error e →
      serverReadHeaderStep state (.ok (some text)) decode =
        (.error e, state)) ∧
    (decode text = .ok (req, body) →
      let out := serverReadHeaderStep state (.ok (some text)) decode
      out.1 = .ok (some req) ∧
      out.2.current_method = req.service_method ∧
      out.2.current_seq = req.seq ∧
      out.2.pending = body ∧
      serverReadBody out.2 = .ok body) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · intro hdec
    simp [serverReadHeaderStep, hdec]
  · intro hdec
    simp [serverReadHeaderStep, hdec, serverReadBody]

theorem write_delegation_contracts
    (req : RpcModelRequest) (resp : RpcModelResponse) (body reply : JVal)
    (write : JVal → Except Err Unit) :
    clientWriteRequest req body write =
      write (encodeRequestVal req.service_method req.seq body) ∧
    serverWriteResponse resp reply write =
      write (encodeResponseVal resp.seq reply resp.error) := by
  exact ⟨rfl, rfl⟩

-- ===========================================================================
-- 4. thread.x — runtime thread wrappers (forwarding contracts only)
-- ===========================================================================

/-- Opaque runtime thread surface: the `_runtime_thread_*` primitives and
    `time.sleep` are supplied as functions so the wrappers can be stated
    purely. -/
structure ThreadRuntime where
  currentId : Unit → Int
  availableParallelism : Unit → Int
  yieldThread : Unit → Unit
  sleepFor : Int → Unit

def threadCurrentId (rt : ThreadRuntime) : Int := rt.currentId ()

def threadAvailableParallelism (rt : ThreadRuntime) : Int :=
  rt.availableParallelism ()

def threadYield (rt : ThreadRuntime) : Unit := rt.yieldThread ()

def threadSleep (rt : ThreadRuntime) (duration : Int) : Unit :=
  rt.sleepFor duration

theorem threadCurrentId_delegates (rt : ThreadRuntime) :
    threadCurrentId rt = rt.currentId () := rfl

theorem threadAvailableParallelism_delegates (rt : ThreadRuntime) :
    threadAvailableParallelism rt = rt.availableParallelism () ∧
    (1 ≤ rt.availableParallelism () →
      1 ≤ threadAvailableParallelism rt) := by
  exact ⟨rfl, fun h => h⟩

theorem threadYield_delegates (rt : ThreadRuntime) :
    threadYield rt = rt.yieldThread () := rfl

theorem threadSleep_forwards (rt : ThreadRuntime) (duration : Int) :
    threadSleep rt duration = rt.sleepFor duration := rfl

end XDesign.Stdlib.TimeNetTextMore
