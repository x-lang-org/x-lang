/-
  XDesign.Stdlib.CompatZigMoreA
  -----------------------------
  Lean 4 models and machine-checked contracts for pure helpers in six
  `stdlib/ext/compat-zig/` modules:

    * `zheapalg.x`  — fixed-buffer ownership and allocator formatting
    * `ztimealg.x`  — epoch constants, leap years and days-per-year
    * `zrandomalg.x` — random I/O source stepping and distribution formulas
    * `zlogalg.x`   — terminal log coloring, prefix and scoped formatting
    * `zfsalg.x`    — path component iterators and Windows path kinds
    * `zfmtalg.x`   — streaming format parser, specifiers and argument state

  Conventions
  * Strings and bytes are `List Nat` of character/byte codes, matching X's
    character-as-integer view.  `S "..."` encodes ASCII string literals.
  * X `Option<T>` is modelled by Lean `Option`.
  * Mutable records/loops are modelled functionally; `Int` mirrors X
    `integer`, while nonnegative bit masks and indices use `Nat`.
  * `zfmtalg_popcount` / `used_args` are modelled on `Nat` masks: setting
    argument index 63 contributes one bit just as the source's signed
    64-bit sign-bit branch counts one.  Signed 64-bit overflow is abstracted.
  * Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
    no custom axioms, no `native_decide`.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreA

/-! ## Shared helpers -/

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- ASCII/Unicode code-unit list of a Lean string literal. -/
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

/-- `bytes.slice(data, start, stop)` (exclusive stop). -/
def sliceNat (bs : Bytes) (start stop : Nat) : Bytes :=
  (bs.drop start).take (stop - start)

theorem sliceNat_length_le (bs : Bytes) (s e : Nat) :
    (sliceNat bs s e).length ≤ e - s := by
  unfold sliceNat
  rw [List.length_take]
  exact Nat.min_le_left _ _

theorem sliceNat_zero_full (bs : Bytes) : sliceNat bs 0 bs.length = bs := by
  unfold sliceNat
  simp

/-! ## zheapalg — fixed-buffer ownership and allocator formatting -/

/-- Abstract view of `ZigHeapFixedBuffer`: only `offset` and the length of
    `buffer` are read by the `zheapalg` helpers (`last_offset`, `last_size`
    and buffer contents are not observed here). -/
structure FixedBuffer where
  offset : Int
  bufferLen : Nat

def fixedBufferOwnsPtr (heap : FixedBuffer) (offset size : Int) : Bool :=
  if offset < 0 ∨ size < 0 then false
  else decide (offset + size ≤ heap.offset ∧
    offset + size ≤ (heap.bufferLen : Int))

theorem fixedBufferOwnsPtr_iff (heap : FixedBuffer) (offset size : Int) :
    fixedBufferOwnsPtr heap offset size = true ↔
      0 ≤ offset ∧ 0 ≤ size ∧ offset + size ≤ heap.offset ∧
      offset + size ≤ (heap.bufferLen : Int) := by
  unfold fixedBufferOwnsPtr
  by_cases hneg : offset < 0 ∨ size < 0
  · rw [ite_eq_left hneg]
    simp only [Bool.false_eq_true, false_iff]
    intro h
    rcases h with ⟨h1, h2, _, _⟩
    omega
  · rw [ite_eq_right hneg]
    have h0 : 0 ≤ offset ∧ 0 ≤ size := by omega
    simp only [decide_eq_true_eq]
    constructor
    · intro h
      exact ⟨h0.1, h0.2, h.1, h.2⟩
    · intro h
      exact ⟨h.2.2.1, h.2.2.2⟩

theorem fixedBufferOwnsPtr_neg_offset (heap : FixedBuffer) (offset size : Int)
    (h : offset < 0) : fixedBufferOwnsPtr heap offset size = false := by
  unfold fixedBufferOwnsPtr
  rw [ite_eq_left (Or.inl h)]

theorem fixedBufferOwnsPtr_neg_size (heap : FixedBuffer) (offset size : Int)
    (h : size < 0) : fixedBufferOwnsPtr heap offset size = false := by
  unfold fixedBufferOwnsPtr
  rw [ite_eq_left (Or.inr h)]

theorem fixedBufferOwnsPtr_mono (small big : FixedBuffer)
    (ho : small.offset ≤ big.offset) (hb : small.bufferLen ≤ big.bufferLen)
    (offset size : Int) (h : fixedBufferOwnsPtr small offset size = true) :
    fixedBufferOwnsPtr big offset size = true := by
  rw [fixedBufferOwnsPtr_iff] at h ⊢
  rcases h with ⟨h0, h1, h2, h3⟩
  have hb' : (small.bufferLen : Int) ≤ (big.bufferLen : Int) := by
    exact_mod_cast hb
  exact ⟨h0, h1, by omega, by omega⟩

def fixedBufferOwnsSlice (heap : FixedBuffer) (offset size : Int) : Bool :=
  fixedBufferOwnsPtr heap offset size

/-- Decimal rendering of an integer as a code-unit list (`format.integer`). -/
def decInt (n : Int) : Str := (toString n).toList.map Char.toNat

/-- Abstract view of `ZigHeapArena`; only the buffer length and offset are
    read by `zheapalg_safe_allocator_format`. -/
structure HeapArena where
  bufferLen : Nat
  offset : Int

def safeAllocatorFormat (arena : HeapArena) : Str :=
  S "SafeAllocator(capacity=" ++ decInt (arena.bufferLen : Int) ++
    (S ", used=" ++ (decInt arena.offset ++ S ")"))

theorem safeAllocatorFormat_prefix (capacityLen : Nat) (used : Int) :
    (safeAllocatorFormat ⟨capacityLen, used⟩).take (S "SafeAllocator(capacity=").length =
      S "SafeAllocator(capacity=" := by
  unfold safeAllocatorFormat
  rw [List.append_assoc, List.take_left]

theorem safeAllocatorFormat_zero :
    safeAllocatorFormat ⟨0, 0⟩ = S "SafeAllocator(capacity=0, used=0)" := by
  decide

/-! ## ztimealg — epoch constants, leap years and days-per-year -/

inductive ZigTimeEpochMonth where
  | jan | feb | mar | apr | may | jun | jul | aug | sep | oct | nov | dec
  deriving DecidableEq

structure ZigTimeEpochMonthAndDay where
  month : ZigTimeEpochMonth
  day_index : Int

structure ZigTimeEpochYearAndDay where
  year : Int
  day : Int

structure ZigTimeEpochInfo where
  epoch_year : Int
  secs_per_day : Int

abbrev ZigTimeEpochYear := Int

def ZTIMEALG_POSIX : Int := 0
def ZTIMEALG_DOS : Int := 315532800
def ZTIMEALG_IOS : Int := 978307200
def ZTIMEALG_OPENVMS : Int := -3506716800
def ZTIMEALG_ZOS : Int := -2208988800
def ZTIMEALG_WINDOWS : Int := -11644473600
def ZTIMEALG_AMIGA : Int := 252460800
def ZTIMEALG_PICKOS : Int := -63244800
def ZTIMEALG_GPS : Int := 315964800
def ZTIMEALG_CLR : Int := -62135769600
def ZTIMEALG_UNIX : Int := 0
def ZTIMEALG_ANDROID : Int := 0
def ZTIMEALG_OS2 : Int := 315532800
def ZTIMEALG_BIOS : Int := 315532800
def ZTIMEALG_VFAT : Int := 315532800
def ZTIMEALG_NTFS : Int := -11644473600
def ZTIMEALG_NTP : Int := -2208988800
def ZTIMEALG_JBASE : Int := -63244800
def ZTIMEALG_AROS : Int := 252460800
def ZTIMEALG_MORPHOS : Int := 252460800
def ZTIMEALG_BREW : Int := 315964800
def ZTIMEALG_ATSC : Int := 315964800
def ZTIMEALG_GO : Int := -62135769600

def ztimealg_epoch_info : ZigTimeEpochInfo := ⟨1970, 86400⟩

def ztimealg_is_leap_year (year : Int) : Bool :=
  if year % 400 = 0 then true
  else if year % 100 = 0 then false
  else year % 4 = 0

def ztimealg_days_in_year (year : Int) : Int :=
  if ztimealg_is_leap_year year then 366 else 365

theorem ztimealg_epoch_info_fields :
    ztimealg_epoch_info.epoch_year = 1970 ∧
    ztimealg_epoch_info.secs_per_day = 86400 := by
  decide

theorem ztimealg_is_leap_year_iff (year : Int) :
    ztimealg_is_leap_year year = true ↔
      (400 ∣ year) ∨ ((¬ (100 ∣ year)) ∧ (4 ∣ year)) := by
  unfold ztimealg_is_leap_year
  rw [Int.dvd_iff_emod_eq_zero, Int.dvd_iff_emod_eq_zero,
      Int.dvd_iff_emod_eq_zero]
  by_cases h400 : year % 400 = 0
  · rw [ite_eq_left h400]
    simp [h400]
  · rw [ite_eq_right h400]
    by_cases h100 : year % 100 = 0
    · rw [ite_eq_left h100]
      simp [h400, h100]
    · rw [ite_eq_right h100]
      simp [h400, h100]

theorem ztimealg_is_leap_year_add_400 (year : Int) :
    ztimealg_is_leap_year (year + 400) = ztimealg_is_leap_year year := by
  rw [Bool.eq_iff_iff, ztimealg_is_leap_year_iff, ztimealg_is_leap_year_iff]
  have h400 : (400 : Int) ∣ 400 := by decide
  have h100 : (100 : Int) ∣ 400 := by decide
  have h4 : (4 : Int) ∣ 400 := by decide
  have e400 : (400 ∣ year + 400) ↔ (400 ∣ year) := by
    rw [show year + 400 = 400 + year by omega]
    exact Int.dvd_add_right h400
  have e100 : (100 ∣ year + 400) ↔ (100 ∣ year) := by
    rw [show year + 400 = 400 + year by omega]
    exact Int.dvd_add_right h100
  have e4 : (4 ∣ year + 400) ↔ (4 ∣ year) := by
    rw [show year + 400 = 400 + year by omega]
    exact Int.dvd_add_right h4
  rw [e400, e100, e4]

theorem ztimealg_days_in_year_spec (year : Int) :
    (ztimealg_is_leap_year year = true → ztimealg_days_in_year year = 366) ∧
    (ztimealg_is_leap_year year = false → ztimealg_days_in_year year = 365) := by
  unfold ztimealg_days_in_year
  constructor
  · intro h
    rw [ite_eq_left h]
  · intro h
    have hnot : ¬ ztimealg_is_leap_year year = true := by
      rw [h]
      decide
    rw [ite_eq_right hnot]

theorem timeEpoch_constant_laws :
    ZTIMEALG_POSIX = 0 ∧ ZTIMEALG_UNIX = 0 ∧ ZTIMEALG_ANDROID = 0 ∧
    ZTIMEALG_DOS = 315532800 ∧ ZTIMEALG_OS2 = 315532800 ∧
    ZTIMEALG_BIOS = 315532800 ∧ ZTIMEALG_VFAT = 315532800 ∧
    ZTIMEALG_IOS = 978307200 ∧ ZTIMEALG_OPENVMS = -3506716800 ∧
    ZTIMEALG_ZOS = -2208988800 ∧ ZTIMEALG_NTP = -2208988800 ∧
    ZTIMEALG_WINDOWS = -11644473600 ∧ ZTIMEALG_NTFS = -11644473600 ∧
    ZTIMEALG_AMIGA = 252460800 ∧ ZTIMEALG_AROS = 252460800 ∧
    ZTIMEALG_MORPHOS = 252460800 ∧
    ZTIMEALG_PICKOS = -63244800 ∧ ZTIMEALG_JBASE = -63244800 ∧
    ZTIMEALG_GPS = 315964800 ∧ ZTIMEALG_BREW = 315964800 ∧
    ZTIMEALG_ATSC = 315964800 ∧
    ZTIMEALG_CLR = -62135769600 ∧ ZTIMEALG_GO = -62135769600 ∧
    ZTIMEALG_GPS = ZTIMEALG_DOS + 432000 ∧
    ZTIMEALG_ZOS = ZTIMEALG_WINDOWS + 9435484800 ∧
    ztimealg_is_leap_year 2000 = true ∧ ztimealg_is_leap_year 1900 = false ∧
    ztimealg_is_leap_year 2024 = true ∧ ztimealg_is_leap_year 2023 = false ∧
    ztimealg_days_in_year 2024 = 366 ∧ ztimealg_days_in_year 2023 = 365 := by
  decide

/-! ## zrandomalg — random source stepping and distribution helpers -/

def ZRANDOMALG_NORM_R : Rat :=
  (36541528853610088 : Rat) / 10000000000000000
def ZRANDOMALG_EXP_R : Rat :=
  (769711747013104972 : Rat) / 100000000000000000

structure ZigRandomIoSource where
  seed : Int

def zrandomalg_io_source_init (seed : Int) : ZigRandomIoSource := ⟨seed⟩
def zrandomalg_io_source_interface (source : ZigRandomIoSource) :
    ZigRandomIoSource := source

/-- Abstracted PRNG step: first component is the next `u32` value, second
    component the advanced generator state (an `Int`, mirroring `source.seed`). -/
abbrev NextFn := Int → Nat × Int

def randomFillList (next : NextFn) : Nat → Int → List Nat
  | 0, _ => []
  | n + 1, st =>
      let p := next st
      (p.1 &&& 255) :: randomFillList next n p.2

def randomSeedAfter (next : NextFn) : Nat → Int → Int
  | 0, st => st
  | n + 1, st => randomSeedAfter next n (next st).2

def randomFillListState (next : NextFn) : Nat → Int → List Nat × Int
  | 0, st => ([], st)
  | n + 1, st =>
      let p := next st
      let r := randomFillListState next n p.2
      ((p.1 &&& 255) :: r.1, r.2)

def randomIoSourceFill (next : NextFn) (source : ZigRandomIoSource)
    (buffer : Bytes) : Bytes × ZigRandomIoSource :=
  let r := randomFillListState next buffer.length source.seed
  (r.1, ⟨r.2⟩)

def normZeroSign (u x : Rat) : Rat :=
  if u < 0 then x - ZRANDOMALG_NORM_R else ZRANDOMALG_NORM_R - x

def expZeroValue (l : Rat) : Rat := ZRANDOMALG_EXP_R - l

theorem randomSeedAfter_basic (next : NextFn) :
    (∀ st : Int, randomSeedAfter next 0 st = st) ∧
    (∀ (n : Nat) (st : Int),
      randomSeedAfter next (n + 1) st =
        randomSeedAfter next n (next st).2) ∧
    (∀ (n : Nat) (st : Int),
      randomSeedAfter next n (next st).2 =
        (next (randomSeedAfter next n st)).2) := by
  constructor
  · intro st
    rfl
  constructor
  · intro n st
    rfl
  · intro n
    induction n with
    | zero =>
        intro st
        rfl
    | succ n ih =>
        intro st
        exact ih (next st).2

theorem randomSeedAfter_add (next : NextFn) (a b : Nat) (st : Int) :
    randomSeedAfter next (a + b) st =
      randomSeedAfter next b (randomSeedAfter next a st) := by
  have hstep := (randomSeedAfter_basic next).2.2
  induction b generalizing st with
  | zero =>
      simp [randomSeedAfter]
  | succ b ih =>
      rw [Nat.add_succ]
      change randomSeedAfter next (a + b) (next st).2 =
        randomSeedAfter next (b + 1) (randomSeedAfter next a st)
      rw [ih (next st).2]
      rw [hstep a st]
      change randomSeedAfter next b (next (randomSeedAfter next a st)).2 =
        randomSeedAfter next b (next (randomSeedAfter next a st)).2
      rfl

theorem randomFillList_spec (next : NextFn) :
    ∀ (n : Nat) (st : Int),
      (randomFillList next n st).length = n ∧
      (∀ b, b ∈ randomFillList next n st → b < 256) := by
  intro n
  induction n with
  | zero =>
      intro st
      constructor
      · rfl
      · intro b hb
        simp [randomFillList] at hb
  | succ n ih =>
      intro st
      constructor
      · show (((next st).1 &&& 255) :: randomFillList next n (next st).2).length =
          n + 1
        rw [List.length_cons, (ih (next st).2).1]
      · intro b hb
        have hb' : b ∈ ((next st).1 &&& 255) :: randomFillList next n (next st).2 := hb
        rcases List.mem_cons.mp hb' with rfl | hb'
        · have hle : (next st).1 &&& 255 ≤ 255 := Nat.and_le_right
          omega
        · exact (ih (next st).2).2 b hb'

theorem randomFillListState_spec (next : NextFn) (n : Nat) (st : Int) :
    (randomFillListState next n st).1 = randomFillList next n st ∧
    (randomFillListState next n st).2 = randomSeedAfter next n st := by
  constructor
  · induction n generalizing st with
    | zero => rfl
    | succ n ih =>
        show ((next st).1 &&& 255) ::
            (randomFillListState next n (next st).2).1 =
          ((next st).1 &&& 255) :: randomFillList next n (next st).2
        rw [ih (next st).2]
  · induction n generalizing st with
    | zero => rfl
    | succ n ih =>
        exact ih (next st).2

theorem randomIoSourceFill_spec (next : NextFn) (source : ZigRandomIoSource)
    (buffer : Bytes) :
    (randomIoSourceFill next source buffer).1 =
      randomFillList next buffer.length source.seed ∧
    (randomIoSourceFill next source buffer).1.length = buffer.length ∧
    (randomIoSourceFill next source buffer).2.seed =
      randomSeedAfter next buffer.length source.seed := by
  unfold randomIoSourceFill
  have hs := randomFillListState_spec next buffer.length source.seed
  constructor
  · exact hs.1
  constructor
  · rw [hs.1]
    exact (randomFillList_spec next buffer.length source.seed).1
  · exact hs.2

theorem randomHelper_laws (u x l : Rat) :
    (u < 0 → normZeroSign u x = x - ZRANDOMALG_NORM_R) ∧
    (¬ u < 0 → normZeroSign u x = ZRANDOMALG_NORM_R - x) ∧
    expZeroValue l = ZRANDOMALG_EXP_R - l ∧
    expZeroValue l + l = ZRANDOMALG_EXP_R ∧
    (∀ seed : Int, (zrandomalg_io_source_init seed).seed = seed) ∧
    (∀ s : ZigRandomIoSource, zrandomalg_io_source_interface s = s) := by
  constructor
  · intro h
    unfold normZeroSign
    rw [ite_eq_left h]
  constructor
  · intro h
    unfold normZeroSign
    rw [ite_eq_right h]
  constructor
  · rfl
  constructor
  · rw [show expZeroValue l = ZRANDOMALG_EXP_R - l from rfl]
    exact Rat.sub_add_cancel
  constructor
  · intro seed
    rfl
  · intro s
    rfl

/-! ## zlogalg — terminal log formatting -/

def logEsc : Str := [27, 91]
def logReset : Str := [27, 91, 48, 109]

def logColorOf (level : Str) : Str :=
  if level = S "error" then logEsc ++ [51, 49, 109]
  else if level = S "warn" then logEsc ++ [51, 51, 109]
  else if level = S "info" then logEsc ++ [51, 50, 109]
  else if level = S "debug" then logEsc ++ [51, 53, 109]
  else logEsc ++ [48, 109]

def logPrefix (scope : Str) : Str :=
  if scope.length ≠ 0 ∧ scope ≠ S "default" then
    S "(" ++ scope ++ S "): "
  else []

def defaultLogFileTerminal (level scope message : Str) : Str :=
  (logColorOf level ++ level ++ logReset ++ S ": " ++ logPrefix scope ++
    message) ++ [10]

def defaultTerminalMode (isWindows : Bool) : Str :=
  if isWindows then S "windows" else S "ansi"

structure ZigLogScoped where
  scope : Str

def zlogalg_scoped (scope : Str) : ZigLogScoped := ⟨scope⟩

def scopedLog (entry : ZigLogScoped) (level message : Str) : Str :=
  decInt (message.length : Int) ++
    (S ":" ++ ((S "(" ++ entry.scope ++ S "): ") ++
      (level ++ (S ":" ++ message))))

theorem logColorOf_levels :
    logColorOf (S "error") = [27, 91, 51, 49, 109] ∧
    logColorOf (S "warn") = [27, 91, 51, 51, 109] ∧
    logColorOf (S "info") = [27, 91, 51, 50, 109] ∧
    logColorOf (S "debug") = [27, 91, 51, 53, 109] := by
  decide

theorem logColorOf_other (level : Str)
    (h1 : level ≠ S "error") (h2 : level ≠ S "warn")
    (h3 : level ≠ S "info") (h4 : level ≠ S "debug") :
    logColorOf level = logEsc ++ [48, 109] := by
  unfold logColorOf
  rw [ite_eq_right h1]
  rw [ite_eq_right h2]
  rw [ite_eq_right h3]
  rw [ite_eq_right h4]

theorem logPrefix_degenerate :
    logPrefix (S "default") = [] ∧ logPrefix [] = [] := by
  constructor
  · unfold logPrefix
    simp
  · unfold logPrefix
    simp

theorem logPrefix_scope (scope : Str) (h1 : scope.length ≠ 0)
    (h2 : scope ≠ S "default") :
    logPrefix scope = S "(" ++ scope ++ S "): " := by
  unfold logPrefix
  rw [ite_eq_left (show scope.length ≠ 0 ∧ scope ≠ S "default" from ⟨h1, h2⟩)]

theorem defaultLogFileTerminal_suffix (level scope message : Str) :
    ∃ pre : Str, defaultLogFileTerminal level scope message =
      pre ++ (message ++ [10]) := by
  refine ⟨logColorOf level ++ level ++ logReset ++ S ": " ++ logPrefix scope, ?_⟩
  unfold defaultLogFileTerminal
  rw [List.append_assoc]

theorem defaultTerminalMode_spec :
    defaultTerminalMode true = S "windows" ∧
    defaultTerminalMode false = S "ansi" := by
  decide

theorem scopedLog_laws (entry : ZigLogScoped) (level message : Str) :
    scopedLog entry level message =
      decInt (message.length : Int) ++
        (S ":" ++ ((S "(" ++ entry.scope ++ S "): ") ++
          (level ++ (S ":" ++ message)))) ∧
    (scopedLog entry level message).take
        (decInt (message.length : Int)).length =
      decInt (message.length : Int) := by
  constructor
  · rfl
  · unfold scopedLog
    exact List.take_left

/-! ## zfsalg — path component iterators and Windows path kinds -/

structure ZigWindowsPath2 where
  value : Str
  kind : Str

structure ZigPathComponentIterator where
  components : List Str
  index : Int

/-- The source takes a path string and calls `path.components(value)`; the
    model takes the resulting component list as its input boundary. -/
def fsComponentIteratorNew (components : List Str) : ZigPathComponentIterator :=
  ⟨components, 0⟩

def fsPeekNext (it : ZigPathComponentIterator) : Option Str :=
  if it.index < 0 ∨ (it.components.length : Int) ≤ it.index then none
  else it.components[it.index.toNat]?

def fsPeekPrevious (it : ZigPathComponentIterator) : Option Str :=
  if it.index ≤ 0 ∨ (it.components.length : Int) < it.index then none
  else it.components[(it.index - 1).toNat]?

def fsPrevious (it : ZigPathComponentIterator) :
    Option Str × ZigPathComponentIterator :=
  if it.index ≤ 0 ∨ (it.components.length : Int) < it.index then (none, it)
  else
    let ni := it.index - 1
    (it.components[ni.toNat]?, ⟨it.components, ni⟩)

def isAsciiLetter (c : Nat) : Bool :=
  decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))

def isWinSep (c : Nat) : Bool := decide (c = 92 ∨ c = 47)

def getWin32PathType (value : Str) : Str :=
  if value.length = 0 then S "relative"
  else if value.take 2 = [92, 92] then S "unc_absolute"
  else if 2 ≤ value.length ∧ value.getD 1 0 = 58 ∧
      isAsciiLetter (value.getD 0 0) then
    if isWinSep (value.getD 2 0) then S "drive_absolute"
    else S "drive_relative"
  else if value.getD 0 0 = 92 ∨ value.getD 0 0 = 47 then S "rooted"
  else S "relative"

def fsWindowsPath2New (value : Str) : ZigWindowsPath2 :=
  ⟨value, getWin32PathType value⟩

theorem fsComponentIteratorNew_spec (components : List Str) :
    (fsComponentIteratorNew components).components = components ∧
    (fsComponentIteratorNew components).index = 0 ∧
    (components = [] → fsPeekNext (fsComponentIteratorNew components) = none) ∧
    (∀ (c : Str) (cs : List Str), components = c :: cs →
      fsPeekNext (fsComponentIteratorNew components) = some c) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · intro h
    subst h
    unfold fsPeekNext fsComponentIteratorNew
    simp
  · intro c cs h
    subst h
    unfold fsPeekNext fsComponentIteratorNew
    simp

theorem fsPeekNext_spec (it : ZigPathComponentIterator) :
    (it.index < 0 ∨ (it.components.length : Int) ≤ it.index →
      fsPeekNext it = none) ∧
    (0 ≤ it.index → it.index < (it.components.length : Int) →
      fsPeekNext it = it.components[it.index.toNat]?) := by
  constructor
  · intro h
    unfold fsPeekNext
    rw [ite_eq_left h]
  · intro h0 h1
    unfold fsPeekNext
    have hnot : ¬ (it.index < 0 ∨ (it.components.length : Int) ≤ it.index) := by
      omega
    rw [ite_eq_right hnot]

theorem fsPeekPrevious_spec (it : ZigPathComponentIterator) :
    (it.index ≤ 0 ∨ (it.components.length : Int) < it.index →
      fsPeekPrevious it = none) ∧
    (0 < it.index → it.index ≤ (it.components.length : Int) →
      fsPeekPrevious it = it.components[(it.index - 1).toNat]?) := by
  constructor
  · intro h
    unfold fsPeekPrevious
    rw [ite_eq_left h]
  · intro h0 h1
    unfold fsPeekPrevious
    have hnot : ¬ (it.index ≤ 0 ∨ (it.components.length : Int) < it.index) := by
      omega
    rw [ite_eq_right hnot]

theorem fsPrevious_spec (it : ZigPathComponentIterator) :
    (it.index ≤ 0 ∨ (it.components.length : Int) < it.index →
      fsPrevious it = (none, it)) ∧
    (0 < it.index → it.index ≤ (it.components.length : Int) →
      fsPrevious it =
        (it.components[(it.index - 1).toNat]?,
          ⟨it.components, it.index - 1⟩)) := by
  constructor
  · intro h
    unfold fsPrevious
    rw [ite_eq_left h]
  · intro h0 h1
    unfold fsPrevious
    have hnot : ¬ (it.index ≤ 0 ∨ (it.components.length : Int) < it.index) := by
      omega
    rw [ite_eq_right hnot]

theorem fsPrevious_peekNext_eq_peekPrevious (it : ZigPathComponentIterator)
    (h0 : 0 < it.index) (h1 : it.index ≤ (it.components.length : Int)) :
    fsPeekNext (fsPrevious it).2 = fsPeekPrevious it := by
  rw [(fsPrevious_spec it).2 h0 h1]
  unfold fsPeekNext fsPeekPrevious
  have hnot1 : ¬ ((it.index - 1) < 0 ∨
      (it.components.length : Int) ≤ it.index - 1) := by omega
  have hnot2 : ¬ (it.index ≤ 0 ∨ (it.components.length : Int) < it.index) := by
    omega
  rw [ite_eq_right hnot1, ite_eq_right hnot2]

theorem getWin32PathType_basic :
    getWin32PathType [] = S "relative" ∧
    (∀ rest : Str,
      getWin32PathType (92 :: 92 :: rest) = S "unc_absolute") ∧
    (∀ rest : Str, getWin32PathType (47 :: rest) = S "rooted") ∧
    (∀ (c : Nat) (rest : Str), c ≠ 92 →
      getWin32PathType (92 :: c :: rest) = S "rooted") ∧
    getWin32PathType [92] = S "rooted" := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · unfold getWin32PathType
    rw [ite_eq_left (by decide : ([] : Str).length = 0)]
  · intro rest
    unfold getWin32PathType
    have h0 : (92 :: 92 :: rest).length ≠ 0 := by simp
    have ht : (92 :: 92 :: rest).take 2 = [92, 92] := by simp
    rw [ite_eq_right h0]
    rw [ite_eq_left (show (92 :: 92 :: rest).take 2 = [92, 92] from ht)]
  · intro rest
    cases rest with
    | nil =>
        unfold getWin32PathType
        simp [isAsciiLetter]
    | cons h t =>
        unfold getWin32PathType
        simp [isAsciiLetter]
  · intro c rest hc
    have hletter : isAsciiLetter 92 = false := by decide
    unfold getWin32PathType
    simp [hc, hletter]
  · unfold getWin32PathType
    simp [isAsciiLetter]

theorem getWin32PathType_drive :
    (∀ (c sep : Nat) (tail : Str),
      isAsciiLetter c = true → (sep = 92 ∨ sep = 47) →
      getWin32PathType (c :: 58 :: sep :: tail) = S "drive_absolute") ∧
    (∀ (c : Nat) (rest : Str),
      isAsciiLetter c = true →
      (rest = [] ∨ ∃ h t, rest = h :: t ∧ h ≠ 92 ∧ h ≠ 47) →
      getWin32PathType (c :: 58 :: rest) = S "drive_relative") := by
  constructor
  · intro c sep tail hc hsep
    have hc92 : c ≠ 92 := by
      intro h
      subst h
      have : isAsciiLetter 92 = false := by decide
      rw [this] at hc
      exact Bool.false_ne_true hc
    have hlen : ¬ (c :: 58 :: sep :: tail).length = 0 := by simp
    have htake : ¬ (c :: 58 :: sep :: tail).take 2 = [92, 92] := by
      have h : (c :: 58 :: sep :: tail).take 2 = [c, 58] := by simp
      rw [h]
      simp [hc92]
    have hcond : 2 ≤ (c :: 58 :: sep :: tail).length ∧
        (c :: 58 :: sep :: tail).getD 1 0 = 58 ∧
        isAsciiLetter ((c :: 58 :: sep :: tail).getD 0 0) = true := by
      refine ⟨by simp, by simp, ?_⟩
      simpa using hc
    have hsepcond : isWinSep ((c :: 58 :: sep :: tail).getD 2 0) = true := by
      have hget : (c :: 58 :: sep :: tail).getD 2 0 = sep := by simp
      rw [hget]
      rcases hsep with rfl | rfl <;> decide
    unfold getWin32PathType
    rw [ite_eq_right hlen, ite_eq_right htake, ite_eq_left hcond,
      ite_eq_left hsepcond]
  · intro c rest hc hrest
    have hc92 : c ≠ 92 := by
      intro h
      subst h
      have : isAsciiLetter 92 = false := by decide
      rw [this] at hc
      exact Bool.false_ne_true hc
    rcases hrest with rfl | ⟨h, t, rfl, hh1, hh2⟩
    · have hlen : ¬ (c :: 58 :: []).length = 0 := by simp
      have htake : ¬ (c :: 58 :: []).take 2 = [92, 92] := by
        have h : (c :: 58 :: []).take 2 = [c, 58] := by simp
        rw [h]
        simp [hc92]
      have hcond : 2 ≤ (c :: 58 :: []).length ∧
          (c :: 58 :: []).getD 1 0 = 58 ∧
          isAsciiLetter ((c :: 58 :: []).getD 0 0) = true := by
        refine ⟨by simp, by simp, ?_⟩
        simpa using hc
      have hsep : ¬ isWinSep ((c :: 58 :: []).getD 2 0) = true := by
        have hget : (c :: 58 :: []).getD 2 0 = 0 := by simp
        rw [hget]
        decide
      unfold getWin32PathType
      rw [ite_eq_right hlen, ite_eq_right htake, ite_eq_left hcond,
        ite_eq_right hsep]
    · have hlen : ¬ (c :: 58 :: h :: t).length = 0 := by simp
      have htake : ¬ (c :: 58 :: h :: t).take 2 = [92, 92] := by
        have h' : (c :: 58 :: h :: t).take 2 = [c, 58] := by simp
        rw [h']
        simp [hc92]
      have hcond : 2 ≤ (c :: 58 :: h :: t).length ∧
          (c :: 58 :: h :: t).getD 1 0 = 58 ∧
          isAsciiLetter ((c :: 58 :: h :: t).getD 0 0) = true := by
        refine ⟨by simp, by simp, ?_⟩
        simpa using hc
      have hsepval : isWinSep h = false := by
        unfold isWinSep
        simp [hh1, hh2]
      have hsep : ¬ isWinSep ((c :: 58 :: h :: t).getD 2 0) = true := by
        have hget : (c :: 58 :: h :: t).getD 2 0 = h := by simp
        rw [hget, hsepval]
        decide
      unfold getWin32PathType
      rw [ite_eq_right hlen, ite_eq_right htake, ite_eq_left hcond,
        ite_eq_right hsep]

theorem getWin32PathType_examples :
    getWin32PathType [] = S "relative" ∧
    getWin32PathType [92, 92, 115, 114, 118] = S "unc_absolute" ∧
    getWin32PathType [67, 58, 92, 120] = S "drive_absolute" ∧
    getWin32PathType [67, 58, 47, 120] = S "drive_absolute" ∧
    getWin32PathType [67, 58, 120] = S "drive_relative" ∧
    getWin32PathType [67, 58] = S "drive_relative" ∧
    getWin32PathType [92, 120] = S "rooted" ∧
    getWin32PathType [47, 120] = S "rooted" ∧
    getWin32PathType [120, 47, 121] = S "relative" ∧
    getWin32PathType [67, 120] = S "relative" := by
  decide

theorem fsWindowsPath2New_fields (value : Str) :
    (fsWindowsPath2New value).value = value ∧
    (fsWindowsPath2New value).kind = getWin32PathType value := by
  simp [fsWindowsPath2New]

/-! ## zfmtalg — streaming format parser, specifiers and argument state -/

structure FmtParser where
  bytes : Str
  index : Int
  deriving DecidableEq

structure FmtArgState where
  next_arg : Int
  used_args : Nat
  used_high : List Nat
  args_len : Int
  deriving DecidableEq

structure FmtSpecifier where
  kind : Str
  name : Str
  number : Nat
  deriving DecidableEq

def fmtParserNew (text : Str) : FmtParser := ⟨text, 0⟩

def fmtPeek (p : FmtParser) (offset : Int) : Option Nat :=
  atI p.bytes (p.index + offset)

def fmtMaybe (p : FmtParser) (byte : Nat) : Bool × FmtParser :=
  match fmtPeek p 0 with
  | some got =>
      if got = byte then (true, ⟨p.bytes, p.index + 1⟩)
      else (false, p)
  | none => (false, p)

def fmtNumberGo (bs : Str) (pos : Int) : Nat → Bool → Nat → Option Nat × Int
  | 0, seen, acc => (if seen then some acc else none, pos)
  | f + 1, seen, acc =>
      match atI bs pos with
      | some byte =>
          if 48 ≤ byte ∧ byte ≤ 57 then
            fmtNumberGo bs (pos + 1) f true (acc * 10 + (byte - 48))
          else
            (if seen then some acc else none, pos)
      | none => (if seen then some acc else none, pos)

def fmtParserNumber (p : FmtParser) : Option Nat × FmtParser :=
  let r := fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0
  (r.1, ⟨p.bytes, r.2⟩)

def fmtUntilAux (bs : Str) (delimiter : Nat) (start : Nat) :
    Nat → Nat → Str × Nat
  | 0, pos => (sliceNat bs start pos, bs.length)
  | f + 1, pos =>
      if pos < bs.length then
        if bs.getD pos 0 = delimiter then
          (sliceNat bs start pos, pos + 1)
        else
          fmtUntilAux bs delimiter start f (pos + 1)
      else (sliceNat bs start pos, bs.length)

def fmtParserStart (p : FmtParser) : Nat :=
  if p.index < 0 then 0 else p.index.toNat

def fmtParserUntil (p : FmtParser) (delimiter : Nat) : Str × FmtParser :=
  let start := fmtParserStart p
  let res := fmtUntilAux p.bytes delimiter start (p.bytes.length + 1) start
  (res.1, ⟨p.bytes, (res.2 : Int)⟩)

def fmtParserSpecifier (p : FmtParser) : FmtSpecifier × FmtParser × Str :=
  let r := fmtMaybe p 91
  let p1 := r.2
  if r.1 then
    let u := fmtParserUntil p1 93
    (⟨S "named", u.1, 0⟩, u.2, [])
  else
    let n := fmtParserNumber p1
    match n.1 with
    | some v => (⟨S "number", [], v⟩, n.2, [])
    | none => (⟨S "none", [], 0⟩, n.2, [])

def fmtArgStateNew (argsLen : Int) : FmtArgState :=
  ⟨0, 0, [], argsLen⟩

def fmtPopcountAux : Nat → Nat → Nat
  | 0, _ => 0
  | f + 1, v =>
      if v = 0 then 0 else fmtPopcountAux f (v &&& (v - 1)) + 1

def fmtPopcount (v : Nat) : Nat := fmtPopcountAux (v + 1) v

/-- Model of `zfmtalg_int_list_contains` (linear membership search). -/
def fmtIntListContains (items : List Nat) (target : Nat) : Bool :=
  items.contains target

def fmtArgStateUsedCount (state : FmtArgState) : Nat :=
  fmtPopcount state.used_args + state.used_high.length

def fmtArgStateHasUnused (state : FmtArgState) : Bool :=
  decide ((fmtArgStateUsedCount state : Int) ≠ state.args_len)

def fmtHighList (used_high : List Nat) (idx : Nat) : List Nat :=
  if fmtIntListContains used_high idx then used_high
  else used_high ++ [idx]

def fmtArgStateNextArg (state : FmtArgState) (argIndex : Option Int) :
    Option Int × FmtArgState :=
  let idx := match argIndex with | some i => i | none => state.next_arg
  let next := match argIndex with
    | some _ => state.next_arg
    | none => state.next_arg + 1
  if idx < 0 ∨ state.args_len ≤ idx then
    (none, ⟨next, state.used_args, state.used_high, state.args_len⟩)
  else if idx < 64 then
    (some idx, ⟨next, state.used_args ||| (1 <<< idx.toNat),
      state.used_high, state.args_len⟩)
  else
    (some idx, ⟨next, state.used_args, fmtHighList state.used_high idx.toNat,
      state.args_len⟩)

theorem fmtPeek_spec (p : FmtParser) (offset : Int) :
    ((p.index + offset < 0 ∨ (p.bytes.length : Int) ≤ p.index + offset) →
      fmtPeek p offset = none) ∧
    (0 ≤ p.index + offset → p.index + offset < (p.bytes.length : Int) →
      fmtPeek p offset = p.bytes[(p.index + offset).toNat]?) := by
  constructor
  · intro h
    unfold fmtPeek
    exact atI_out p.bytes h
  · intro h0 _h1
    unfold fmtPeek
    exact atI_of_nonneg p.bytes h0

theorem fmtMaybe_spec (p : FmtParser) (byte : Nat) :
    (fmtPeek p 0 = some byte →
      fmtMaybe p byte = (true, ⟨p.bytes, p.index + 1⟩)) ∧
    (∀ got : Nat, fmtPeek p 0 = some got → got ≠ byte →
      fmtMaybe p byte = (false, p)) ∧
    (fmtPeek p 0 = none → fmtMaybe p byte = (false, p)) := by
  constructor
  · intro h
    unfold fmtMaybe
    rw [h]
    simp
  constructor
  · intro got h hne
    unfold fmtMaybe
    rw [h]
    simp [hne]
  · intro h
    unfold fmtMaybe
    rw [h]

theorem fmtParserNumber_spec (p : FmtParser) :
    ((fmtParserNumber p).1.isSome = true ↔
      ∃ d : Nat, fmtPeek p 0 = some d ∧ 48 ≤ d ∧ d ≤ 57) ∧
    ((fmtParserNumber p).1 = none → (fmtParserNumber p).2.index = p.index) ∧
    ((∃ d : Nat, fmtPeek p 0 = some d ∧ 48 ≤ d ∧ d ≤ 57) →
      p.index < (fmtParserNumber p).2.index) := by
  have hpeek : fmtPeek p 0 = atI p.bytes p.index := by
    unfold fmtPeek
    rw [Int.add_zero]
  have hseen : ∀ (fuel : Nat) (pos : Int) (acc : Nat),
      (fmtNumberGo p.bytes pos fuel true acc).1.isSome = true ∧
      pos ≤ (fmtNumberGo p.bytes pos fuel true acc).2 := by
    intro fuel
    induction fuel with
    | zero =>
        intro pos acc
        simp [fmtNumberGo]
    | succ f ih =>
        intro pos acc
        cases hb : atI p.bytes pos with
        | none =>
            have hgo : fmtNumberGo p.bytes pos (f + 1) true acc =
                (some acc, pos) := by
              simp [fmtNumberGo, hb]
            rw [hgo]
            simp
        | some byte =>
            by_cases hdig : 48 ≤ byte ∧ byte ≤ 57
            · have hgo : fmtNumberGo p.bytes pos (f + 1) true acc =
                  fmtNumberGo p.bytes (pos + 1) f true
                    (acc * 10 + (byte - 48)) := by
                simp [fmtNumberGo, hb, hdig]
              rw [hgo]
              have hrec := ih (pos + 1) (acc * 10 + (byte - 48))
              refine ⟨hrec.1, ?_⟩
              omega
            · have hgo : fmtNumberGo p.bytes pos (f + 1) true acc =
                  (some acc, pos) := by
                simp [fmtNumberGo, hb, hdig]
              rw [hgo]
              simp
  have hiff : (fmtParserNumber p).1.isSome = true ↔
      ∃ d : Nat, fmtPeek p 0 = some d ∧ 48 ≤ d ∧ d ≤ 57 := by
    constructor
    · intro his
      cases hb : atI p.bytes p.index with
      | none =>
          have hnum : (fmtParserNumber p).1 = none := by
            unfold fmtParserNumber
            simp [fmtNumberGo, hb]
          rw [hnum] at his
          simp at his
      | some d =>
          by_cases hdig : 48 ≤ d ∧ d ≤ 57
          · refine ⟨d, ?_, hdig.1, hdig.2⟩
            rw [hpeek]
            exact hb
          · have hnum : (fmtParserNumber p).1 = none := by
              unfold fmtParserNumber
              simp [fmtNumberGo, hb, hdig]
            rw [hnum] at his
            simp at his
    · intro hex
      rcases hex with ⟨d, hd, hlo, hhi⟩
      have hb : atI p.bytes p.index = some d := by
        rw [← hpeek]
        exact hd
      have hdig : 48 ≤ d ∧ d ≤ 57 := ⟨hlo, hhi⟩
      unfold fmtParserNumber
      dsimp only
      have hgo : fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0 =
          fmtNumberGo p.bytes (p.index + 1) p.bytes.length true
            (0 * 10 + (d - 48)) := by
        simp [fmtNumberGo, hb, hdig]
      rw [hgo]
      exact (hseen p.bytes.length (p.index + 1) (0 * 10 + (d - 48))).1
  have hnone : (fmtParserNumber p).1 = none →
      (fmtParserNumber p).2.index = p.index := by
    intro hno
    cases hb : atI p.bytes p.index with
    | none =>
        unfold fmtParserNumber
        simp [fmtNumberGo, hb]
    | some d =>
        have hnd : ¬ (48 ≤ d ∧ d ≤ 57) := by
          intro hdig
          have hsome : (fmtParserNumber p).1.isSome = true :=
            hiff.mpr ⟨d, by rw [hpeek]; exact hb, hdig.1, hdig.2⟩
          rw [hno] at hsome
          simp at hsome
        unfold fmtParserNumber
        simp [fmtNumberGo, hb, hnd]
  have hprog : (∃ d : Nat, fmtPeek p 0 = some d ∧ 48 ≤ d ∧ d ≤ 57) →
      p.index < (fmtParserNumber p).2.index := by
    intro hex
    rcases hex with ⟨d, hd, hlo, hhi⟩
    have hb : atI p.bytes p.index = some d := by
      rw [← hpeek]
      exact hd
    unfold fmtParserNumber
    dsimp only
    have hgo : fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0 =
        fmtNumberGo p.bytes (p.index + 1) p.bytes.length true
          (0 * 10 + (d - 48)) := by
      simp [fmtNumberGo, hb, hlo, hhi]
    rw [hgo]
    have hrec := hseen p.bytes.length (p.index + 1) (0 * 10 + (d - 48))
    omega
  exact ⟨hiff, hnone, hprog⟩

theorem fmtParserUntil_at_delim (p : FmtParser) {delimiter : Nat}
    (h0 : 0 ≤ p.index) (h1 : p.index < (p.bytes.length : Int))
    (hget : p.bytes.getD p.index.toNat 0 = delimiter) :
    fmtParserUntil p delimiter = ([], ⟨p.bytes, p.index + 1⟩) := by
  have hto : (p.index.toNat : Int) = p.index := Int.toNat_of_nonneg h0
  have hlt : p.index.toNat < p.bytes.length := by omega
  have hstart : fmtParserStart p = p.index.toNat := by
    unfold fmtParserStart
    rw [ite_eq_right (by omega : ¬ p.index < 0)]
  have hstep : fmtUntilAux p.bytes delimiter p.index.toNat
        (p.bytes.length + 1) p.index.toNat =
      (sliceNat p.bytes p.index.toNat p.index.toNat, p.index.toNat + 1) := by
    unfold fmtUntilAux
    rw [ite_eq_left hlt, ite_eq_left hget]
  unfold fmtParserUntil
  rw [hstart]
  dsimp only
  rw [hstep]
  have hslice : sliceNat p.bytes p.index.toNat p.index.toNat = [] := by
    unfold sliceNat
    simp
  have hsucc : ((p.index.toNat + 1 : Nat) : Int) = p.index + 1 := by
    omega
  simp [hslice, hsucc]

theorem fmtParserUntil_no_delim (p : FmtParser) {delimiter : Nat}
    (h0 : 0 ≤ p.index) (h1 : p.index ≤ (p.bytes.length : Int))
    (hno : ∀ i : Nat, p.index.toNat ≤ i → i < p.bytes.length →
      p.bytes.getD i 0 ≠ delimiter) :
    fmtParserUntil p delimiter =
      (sliceNat p.bytes p.index.toNat p.bytes.length,
        ⟨p.bytes, (p.bytes.length : Int)⟩) := by
  have hto : (p.index.toNat : Int) = p.index := Int.toNat_of_nonneg h0
  have hlen : p.index.toNat ≤ p.bytes.length := by omega
  have hstart : fmtParserStart p = p.index.toNat := by
    unfold fmtParserStart
    rw [ite_eq_right (by omega : ¬ p.index < 0)]
  have haux : ∀ (fuel pos : Nat), p.index.toNat ≤ pos →
      pos ≤ p.bytes.length → p.bytes.length - pos ≤ fuel →
      (∀ i : Nat, pos ≤ i → i < p.bytes.length →
        p.bytes.getD i 0 ≠ delimiter) →
      fmtUntilAux p.bytes delimiter p.index.toNat fuel pos =
        (sliceNat p.bytes p.index.toNat p.bytes.length, p.bytes.length) := by
    intro fuel
    induction fuel with
    | zero =>
        intro pos hp1 hp2 hfuel hno'
        have hpeq : pos = p.bytes.length := by omega
        subst hpeq
        rfl
    | succ f ih =>
        intro pos hp1 hp2 hfuel hno'
        unfold fmtUntilAux
        by_cases hlt : pos < p.bytes.length
        · rw [ite_eq_left hlt]
          have hne : p.bytes.getD pos 0 ≠ delimiter :=
            hno' pos (Nat.le_refl pos) hlt
          rw [ite_eq_right hne]
          exact ih (pos + 1) (by omega) (by omega) (by omega)
            (by
              intro i hi hilt
              exact hno' i (by omega) hilt)
        · rw [ite_eq_right hlt]
          have hpeq : pos = p.bytes.length := by omega
          rw [hpeq]
  have hres := haux (p.bytes.length + 1) p.index.toNat (Nat.le_refl _)
    hlen (by omega) hno
  unfold fmtParserUntil
  rw [hstart]
  dsimp only
  rw [hres]

theorem fmtParserUntil_bounds (p : FmtParser) (delimiter : Nat)
    (h0 : 0 ≤ p.index) (h1 : p.index ≤ (p.bytes.length : Int)) :
    p.index ≤ (fmtParserUntil p delimiter).2.index ∧
    (fmtParserUntil p delimiter).2.index ≤ (p.bytes.length : Int) ∧
    (fmtParserUntil p delimiter).2.bytes = p.bytes := by
  have hto : (p.index.toNat : Int) = p.index := Int.toNat_of_nonneg h0
  have hlen : p.index.toNat ≤ p.bytes.length := by omega
  have hstart : fmtParserStart p = p.index.toNat := by
    unfold fmtParserStart
    rw [ite_eq_right (by omega : ¬ p.index < 0)]
  have haux : ∀ (fuel pos : Nat), p.index.toNat ≤ pos →
      pos ≤ p.bytes.length →
      p.index.toNat ≤ (fmtUntilAux p.bytes delimiter p.index.toNat fuel pos).2 ∧
      (fmtUntilAux p.bytes delimiter p.index.toNat fuel pos).2 ≤ p.bytes.length := by
    intro fuel
    induction fuel with
    | zero =>
        intro pos hp1 hp2
        simp only [fmtUntilAux]
        omega
    | succ f ih =>
        intro pos hp1 hp2
        unfold fmtUntilAux
        by_cases hlt : pos < p.bytes.length
        · rw [ite_eq_left hlt]
          by_cases hdel : p.bytes.getD pos 0 = delimiter
          · rw [ite_eq_left hdel]
            simp only
            omega
          · rw [ite_eq_right hdel]
            exact ih (pos + 1) (by omega) (by omega)
        · rw [ite_eq_right hlt]
          simp only
          omega
  have h := haux (p.bytes.length + 1) p.index.toNat (Nat.le_refl _) hlen
  unfold fmtParserUntil
  rw [hstart]
  dsimp only
  refine ⟨?_, ?_, rfl⟩
  · have hlow : (p.index.toNat : Int) ≤
        ((fmtUntilAux p.bytes delimiter p.index.toNat
          (p.bytes.length + 1) p.index.toNat).2 : Int) := by
      exact_mod_cast h.1
    rw [hto] at hlow
    exact hlow
  · have hhigh : ((fmtUntilAux p.bytes delimiter p.index.toNat
        (p.bytes.length + 1) p.index.toNat).2 : Int) ≤
        (p.bytes.length : Int) := by
      exact_mod_cast h.2
    exact hhigh

theorem fmtParserSpecifier_cases (p : FmtParser) :
    (fmtPeek p 0 = some 91 →
      (fmtParserSpecifier p).1.kind = S "named" ∧
      (fmtParserSpecifier p).1.number = 0 ∧
      (fmtParserSpecifier p).1.name =
        (fmtParserUntil ⟨p.bytes, p.index + 1⟩ 93).1 ∧
      (fmtParserSpecifier p).2.1 =
        (fmtParserUntil ⟨p.bytes, p.index + 1⟩ 93).2 ∧
      (fmtParserSpecifier p).2.2 = []) ∧
    (∀ d : Nat, fmtPeek p 0 = some d → 48 ≤ d ∧ d ≤ 57 →
      (fmtParserSpecifier p).1.kind = S "number" ∧
      (fmtParserSpecifier p).1.name = [] ∧
      (fmtParserSpecifier p).1.number = (fmtParserNumber p).1.getD 0 ∧
      (fmtParserSpecifier p).2.1 = (fmtParserNumber p).2 ∧
      (fmtParserSpecifier p).2.2 = []) ∧
    (fmtPeek p 0 = none →
      (fmtParserSpecifier p).1.kind = S "none" ∧
      (fmtParserSpecifier p).1.name = [] ∧
      (fmtParserSpecifier p).1.number = 0 ∧
      (fmtParserSpecifier p).2.1 = p ∧
      (fmtParserSpecifier p).2.2 = []) ∧
    (∀ d : Nat, fmtPeek p 0 = some d → d ≠ 91 →
      ¬ (48 ≤ d ∧ d ≤ 57) →
      (fmtParserSpecifier p).1.kind = S "none" ∧
      (fmtParserSpecifier p).1.name = [] ∧
      (fmtParserSpecifier p).1.number = 0 ∧
      (fmtParserSpecifier p).2.1 = p ∧
      (fmtParserSpecifier p).2.2 = []) := by
  have hparser_of_none : (fmtParserNumber p).1 = none →
      (fmtParserNumber p).2 = p := by
    intro hno
    have hidx := (fmtParserNumber_spec p).2.1 hno
    have hbytes : (fmtParserNumber p).2.bytes = p.bytes := rfl
    cases hq : (fmtParserNumber p).2 with
    | mk bytes idx =>
        rw [hq] at hidx hbytes
        simp at hidx hbytes
        rw [hbytes, hidx]
  constructor
  · intro h91
    have hm : fmtMaybe p 91 = (true, ⟨p.bytes, p.index + 1⟩) :=
      (fmtMaybe_spec p 91).1 h91
    unfold fmtParserSpecifier
    simp only [hm]
    refine ⟨rfl, rfl, rfl, rfl, rfl⟩
  constructor
  · intro d hd hdig
    have hne91 : d ≠ 91 := by omega
    have hm : fmtMaybe p 91 = (false, p) :=
      (fmtMaybe_spec p 91).2.1 d hd hne91
    have hsome : (fmtParserNumber p).1.isSome = true :=
      (fmtParserNumber_spec p).1.mpr ⟨d, hd, hdig.1, hdig.2⟩
    unfold fmtParserSpecifier
    simp only [hm, Bool.false_eq_true, ↓reduceIte]
    cases hv : (fmtParserNumber p).1 with
    | none =>
        rw [hv] at hsome
        simp at hsome
    | some v =>
        refine ⟨rfl, rfl, ?_, rfl, rfl⟩
        rfl
  constructor
  · intro hnone
    have hm : fmtMaybe p 91 = (false, p) :=
      (fmtMaybe_spec p 91).2.2 hnone
    have hno1 : (fmtParserNumber p).1 = none := by
      cases hv : (fmtParserNumber p).1 with
      | none => rfl
      | some v =>
          have hex := (fmtParserNumber_spec p).1.mp (by rw [hv]; rfl)
          rcases hex with ⟨d, hd, _⟩
          rw [hnone] at hd
          simp at hd
    have hp2 := hparser_of_none hno1
    unfold fmtParserSpecifier
    simp only [hm, hno1, Bool.false_eq_true, ↓reduceIte]
    exact ⟨trivial, trivial, trivial, hp2, trivial⟩
  · intro d hd hne91 hnd
    have hm : fmtMaybe p 91 = (false, p) :=
      (fmtMaybe_spec p 91).2.1 d hd hne91
    have hno1 : (fmtParserNumber p).1 = none := by
      cases hv : (fmtParserNumber p).1 with
      | none => rfl
      | some v =>
          have hex := (fmtParserNumber_spec p).1.mp (by rw [hv]; rfl)
          rcases hex with ⟨e, he, hlo, hhi⟩
          rw [hd] at he
          injection he with hed
          subst hed
          exfalso
          exact hnd ⟨hlo, hhi⟩
    have hp2 := hparser_of_none hno1
    unfold fmtParserSpecifier
    simp only [hm, hno1, Bool.false_eq_true, ↓reduceIte]
    exact ⟨trivial, trivial, trivial, hp2, trivial⟩

theorem fmtParserSpecifier_examples :
    (fmtParserSpecifier (fmtParserNew (S "[foo]rest"))).1.kind = S "named" ∧
    (fmtParserSpecifier (fmtParserNew (S "[foo]rest"))).1.name = S "foo" ∧
    (fmtParserSpecifier (fmtParserNew (S "[foo]rest"))).1.number = 0 ∧
    (fmtParserSpecifier (fmtParserNew (S "[foo]rest"))).2.1 =
      ⟨S "[foo]rest", 5⟩ ∧
    (fmtParserSpecifier (fmtParserNew (S "[foo]rest"))).2.2 = [] ∧
    (fmtParserSpecifier (fmtParserNew (S "12x"))).1.kind = S "number" ∧
    (fmtParserSpecifier (fmtParserNew (S "12x"))).1.name = [] ∧
    (fmtParserSpecifier (fmtParserNew (S "12x"))).1.number = 12 ∧
    (fmtParserSpecifier (fmtParserNew (S "12x"))).2.1 =
      ⟨S "12x", 2⟩ ∧
    (fmtParserSpecifier (fmtParserNew (S "12x"))).2.2 = [] ∧
    (fmtParserSpecifier (fmtParserNew (S "x"))).1.kind = S "none" ∧
    (fmtParserSpecifier (fmtParserNew (S "x"))).1.name = [] ∧
    (fmtParserSpecifier (fmtParserNew (S "x"))).1.number = 0 ∧
    (fmtParserSpecifier (fmtParserNew (S "x"))).2.1 =
      ⟨S "x", 0⟩ ∧
    (fmtParserSpecifier (fmtParserNew (S "x"))).2.2 = [] := by
  decide

theorem fmtArgStateNew_laws (argsLen : Int) :
    (fmtArgStateNew argsLen).next_arg = 0 ∧
    (fmtArgStateNew argsLen).used_args = 0 ∧
    (fmtArgStateNew argsLen).used_high = [] ∧
    (fmtArgStateNew argsLen).args_len = argsLen ∧
    fmtArgStateUsedCount (fmtArgStateNew argsLen) = 0 ∧
    (fmtArgStateHasUnused (fmtArgStateNew argsLen) = true ↔ argsLen ≠ 0) := by
  have hpop0 : fmtPopcount 0 = 0 := by decide
  have hcount : fmtArgStateUsedCount (fmtArgStateNew argsLen) = 0 := by
    unfold fmtArgStateUsedCount fmtArgStateNew
    simp [hpop0]
  refine ⟨rfl, rfl, rfl, rfl, hcount, ?_⟩
  unfold fmtArgStateHasUnused
  rw [hcount]
  simp only [Int.ofNat_zero, decide_eq_true_eq]
  constructor
  · intro h hz
    exact h hz.symm
  · intro h hz
    exact h hz.symm

theorem fmtArgStateNextArg_out (state : FmtArgState) :
    (∀ idx : Int, idx < 0 ∨ state.args_len ≤ idx →
      fmtArgStateNextArg state (some idx) =
        (none, ⟨state.next_arg, state.used_args, state.used_high,
          state.args_len⟩)) ∧
    (state.next_arg < 0 ∨ state.args_len ≤ state.next_arg →
      fmtArgStateNextArg state none =
        (none, ⟨state.next_arg + 1, state.used_args, state.used_high,
          state.args_len⟩)) := by
  constructor
  · intro idx h
    unfold fmtArgStateNextArg
    dsimp only
    rw [ite_eq_left h]
  · intro h
    unfold fmtArgStateNextArg
    dsimp only
    rw [ite_eq_left h]

theorem fmtArgStateNextArg_explicit_in_low (state : FmtArgState) {idx : Int}
    (h0 : 0 ≤ idx) (h1 : idx < state.args_len) (h64 : idx < 64) :
    (fmtArgStateNextArg state (some idx)).1 = some idx ∧
    (fmtArgStateNextArg state (some idx)).2 =
      ⟨state.next_arg, state.used_args ||| (1 <<< idx.toNat),
        state.used_high, state.args_len⟩ := by
  unfold fmtArgStateNextArg
  dsimp only
  have hnot : ¬ (idx < 0 ∨ state.args_len ≤ idx) := by omega
  rw [ite_eq_right hnot, ite_eq_left h64]
  exact ⟨rfl, rfl⟩

theorem fmtArgStateNextArg_explicit_in_high (state : FmtArgState) {idx : Int}
    (_h0 : 0 ≤ idx) (h1 : idx < state.args_len) (h64 : ¬ idx < 64) :
    (fmtArgStateNextArg state (some idx)).1 = some idx ∧
    (fmtArgStateNextArg state (some idx)).2.next_arg = state.next_arg ∧
    (fmtArgStateNextArg state (some idx)).2.used_args = state.used_args ∧
    (fmtArgStateNextArg state (some idx)).2.args_len = state.args_len ∧
    idx.toNat ∈ (fmtArgStateNextArg state (some idx)).2.used_high ∧
    (fmtArgStateNextArg state (some idx)).2.used_high.length ≤
      state.used_high.length + 1 ∧
    (idx.toNat ∈ state.used_high →
      (fmtArgStateNextArg state (some idx)).2.used_high = state.used_high) ∧
    (idx.toNat ∉ state.used_high →
      fmtArgStateUsedCount (fmtArgStateNextArg state (some idx)).2 =
        fmtArgStateUsedCount state + 1) := by
  unfold fmtArgStateNextArg
  dsimp only
  have hnot : ¬ (idx < 0 ∨ state.args_len ≤ idx) := by omega
  rw [ite_eq_right hnot, ite_eq_right h64]
  have hcont : fmtIntListContains state.used_high idx.toNat = true ↔
      idx.toNat ∈ state.used_high := by
    unfold fmtIntListContains
    exact List.contains_iff_mem
  have hmem_high : idx.toNat ∈ fmtHighList state.used_high idx.toNat := by
    unfold fmtHighList
    by_cases hm : idx.toNat ∈ state.used_high
    · rw [ite_eq_left (hcont.mpr hm)]
      exact hm
    · have hcf : fmtIntListContains state.used_high idx.toNat = false := by
        cases hv : fmtIntListContains state.used_high idx.toNat with
        | false => rfl
        | true => exact absurd (hcont.mp hv) hm
      rw [ite_eq_right (by rw [hcf]; decide)]
      exact List.mem_append.mpr (Or.inr (by simp))
  have hlen_high : (fmtHighList state.used_high idx.toNat).length ≤
      state.used_high.length + 1 := by
    unfold fmtHighList
    by_cases hm : idx.toNat ∈ state.used_high
    · rw [ite_eq_left (hcont.mpr hm)]
      omega
    · have hcf : fmtIntListContains state.used_high idx.toNat = false := by
        cases hv : fmtIntListContains state.used_high idx.toNat with
        | false => rfl
        | true => exact absurd (hcont.mp hv) hm
      rw [ite_eq_right (by rw [hcf]; decide)]
      simp
  refine ⟨rfl, rfl, rfl, rfl, hmem_high, hlen_high, ?_, ?_⟩
  · intro hm
    unfold fmtHighList
    rw [ite_eq_left (hcont.mpr hm)]
  · intro hnm
    have hcf : fmtIntListContains state.used_high idx.toNat = false := by
      cases hv : fmtIntListContains state.used_high idx.toNat with
      | false => rfl
      | true => exact absurd (hcont.mp hv) hnm
    unfold fmtHighList
    rw [ite_eq_right (by rw [hcf]; decide)]
    unfold fmtArgStateUsedCount
    rw [List.length_append]
    simp only [List.length_singleton]
    omega

theorem fmtArgStateNextArg_examples :
    (fmtArgStateNextArg (fmtArgStateNew 5) (some 3)).1 = some 3 ∧
    (fmtArgStateNextArg (fmtArgStateNew 5) (some 3)).2.used_args = 8 ∧
    fmtArgStateUsedCount (fmtArgStateNextArg (fmtArgStateNew 5) (some 3)).2 = 1 ∧
    (fmtArgStateNextArg (fmtArgStateNew 100) (some 64)).2.used_high = [64] ∧
    fmtArgStateUsedCount
      (fmtArgStateNextArg (fmtArgStateNew 100) (some 64)).2 = 1 ∧
    (fmtArgStateNextArg (fmtArgStateNew 100) (some 64)).2.next_arg = 0 ∧
    (fmtArgStateNextArg (fmtArgStateNew 3) (some 5)).1 = none ∧
    (fmtArgStateNextArg (fmtArgStateNew 2) none).1 = some 0 ∧
    (fmtArgStateNextArg (fmtArgStateNew 2) none).2.next_arg = 1 := by
  decide

end XDesign.Stdlib.CompatZigMoreA
