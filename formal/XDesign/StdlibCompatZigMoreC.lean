/-
  XDesign.Stdlib.CompatZigMoreC
  -----------------------------
  Lean 4 models and machine-checked contracts for pure helpers in eleven
  `stdlib/ext/compat-zig/` modules:

    * `zigprogress.x`    — progress node helpers, constants and escape cleanup
    * `zigzonapi.x`      — ZON identifier quoting, string escaping, containers
    * `zflatealg.x`      — deflate bit-writer buffering, flush and block padding
    * `zigplan9api.x`    — Plan 9 errno strings, fd2path and result wrappers
    * `zmiscalg.x`       — URI path normalization (dotted segments, slashes)
    * `zbitset.x`        — `set_range_value` slice updates and read-back
    * `zenumsalg.x`      — enum array/iterator/map and bounded-multiset generics
    * `ziguniapi.x`      — UTF-16 surrogate laws, scalar validity and decoding
    * `ziglang.x`        — endianness, calling-convention and type-tag contracts
    * `zigcompressapi.x` — trailing-root trimming, zip64 thresholds, byte reads
    * `ziguefiapi.x`     — UEFI time conversion, memory-type format, EDID slices

  Conventions
  * Strings and bytes are `List Nat` of character/byte codes, matching X's
    character-as-integer view.  `S "..."` encodes ASCII/Unicode string
    literals as code-unit lists.
  * X `integer` is Lean `Int`; nonnegative indices/masks use `Nat`.
  * X `Result<T, Error>` is modelled by the local `XRes` inductive, carrying
    either a payload or an error message code-unit list.
  * Mutable records/loops are modelled functionally.
  * Existing proofs in `StdlibZigAlg.lean` / `StdlibZigDecl1.lean` /
    `StdlibZigDecl2.lean` treat many of these modules at declaration level.
    This file is self-contained and focuses on additional pure contracts
    (e.g. `set_range_value`, URI normalization, time conversion, escape
    cleanup and streaming-writer laws) not asserted there.
  * Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
    no custom axioms, no `native_decide`.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreC

/-! ## Shared helpers -/

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- ASCII/Unicode code-unit list of a Lean string literal. -/
def S (s : String) : Str := s.toList.map Char.toNat

/-- Safe list lookup with an `Int` index: negative or out-of-range yields
    `none`. -/
def atI {α : Type} (xs : List α) (i : Int) : Option α :=
  if i < 0 then none else xs[i.toNat]?

/-- Decimal rendering of an integer as a code-unit list
    (model of `format.integer(value)` for base 10). -/
def decInt (n : Int) : Str := (toString n).toList.map Char.toNat

/-- Result wrapper carrying either a payload or an error message. -/
inductive XRes (α : Type) where
  | ok : α → XRes α
  | err : Str → XRes α

def sliceNat (bs : Bytes) (start stop : Nat) : Bytes :=
  (bs.drop start).take (stop - start)

/-! ## zigprogress — progress node helpers, constants and escape cleanup -/

inductive ProgStatus where
  | working | success | failure | failureWorking
  deriving DecidableEq

structure ProgNode where
  index : Int
  completed : Int
  estimated : Int
  name : Str
  ipcFile : Int
  ipcIndex : Int
  status : Str
  deriving DecidableEq

def progMaxNameLen : Int := 120
def progMaxPacketLen : Int := 16384
def progHaveIpc : Bool := true

def progNodeMaxNameLen : Int := 120
def progMaxPacketLenFn : Int := 16384

def progNodeNone : ProgNode :=
  ⟨255, 0, 0, [], 0, 0, S "working"⟩

def progNodeStart (name : Str) (estimated : Int) : ProgNode :=
  ⟨0, 0, estimated, name, 0, 0, S "working"⟩

def progStatusName : ProgStatus → Str
  | .working => S "working"
  | .success => S "success"
  | .failure => S "failure"
  | .failureWorking => S "failure_working"

/-- Drop CSI parameter bytes up to and including the first final byte in
    64..126 (`zigprogress_clear_written_with_escape_codes` inner loop). -/
def progDropCsiParams : List Nat → List Nat
  | [] => []
  | c :: rest =>
      if 64 ≤ c ∧ c ≤ 126 then rest else progDropCsiParams rest

/-- Fuel-indexed model of `zigprogress_clear_written_with_escape_codes`.
    Removes `ESC [` CSI sequences and rewrites CR (13) to LF (10). -/
def progClearAux : Nat → List Nat → List Nat
  | 0, _ => []
  | _ + 1, [] => []
  | f + 1, 27 :: 91 :: rest => progClearAux f (progDropCsiParams rest)
  | f + 1, 13 :: rest => 10 :: progClearAux f rest
  | f + 1, c :: rest => c :: progClearAux f rest

def progClearEscapes (xs : Str) : Str :=
  progClearAux (xs.length + 1) xs

theorem progressConstants_spec :
    progMaxNameLen = 120 ∧ progNodeMaxNameLen = 120 ∧
    progMaxPacketLen = 16384 ∧ progMaxPacketLenFn = 16384 ∧
    progHaveIpc = true ∧ progNodeNone.index = 255 ∧
    progNodeNone.completed = 0 ∧ progNodeNone.estimated = 0 ∧
    progNodeNone.name = [] ∧ progNodeNone.ipcFile = 0 ∧
    progNodeNone.ipcIndex = 0 ∧ progNodeNone.status = S "working" := by
  decide

theorem progressStart_spec (name : Str) (estimated : Int) :
    (progNodeStart name estimated).index = 0 ∧
    (progNodeStart name estimated).completed = 0 ∧
    (progNodeStart name estimated).estimated = estimated ∧
    (progNodeStart name estimated).name = name ∧
    (progNodeStart name estimated).ipcFile = 0 ∧
    (progNodeStart name estimated).ipcIndex = 0 ∧
    (progNodeStart name estimated).status = S "working" := by
  simp [progNodeStart]

theorem progressClearAux_no_cr (fuel : Nat) (xs : List Nat) :
    ∀ c ∈ progClearAux fuel xs, c ≠ 13 := by
  induction fuel generalizing xs with
  | zero =>
      intro c hc
      simp [progClearAux] at hc
  | succ f ih =>
      intro c hc
      cases xs with
      | nil => simp [progClearAux] at hc
      | cons a rest =>
          by_cases h27 : a = 27
          · subst h27
            cases rest with
            | nil =>
                simp [progClearAux] at hc
                rcases hc with hc | hc
                · omega
                · exact ih [] c hc
            | cons b bs =>
                by_cases h91 : b = 91
                · subst h91
                  simp [progClearAux] at hc
                  exact ih (progDropCsiParams bs) c hc
                · simp [progClearAux, h91] at hc
                  rcases hc with hc | hc
                  · omega
                  · exact ih (b :: bs) c hc
          · by_cases h13 : a = 13
            · subst h13
              simp [progClearAux] at hc
              rcases hc with hc | hc
              · omega
              · exact ih rest c hc
            · simp [progClearAux, h27] at hc
              rcases hc with hc | hc
              · subst hc; exact h13
              · exact ih rest c hc

theorem progressClearEscapes_no_cr (xs : Str) :
    ∀ c ∈ progClearEscapes xs, c ≠ 13 :=
  progressClearAux_no_cr (xs.length + 1) xs

theorem progressClearEscapes_length_le (xs : Str) :
    (progClearEscapes xs).length ≤ xs.length := by
  have hdrop : ∀ ys : List Nat, (progDropCsiParams ys).length ≤ ys.length := by
    intro ys
    induction ys with
    | nil => simp [progDropCsiParams]
    | cons c rest ih =>
        unfold progDropCsiParams
        by_cases h : 64 ≤ c ∧ c ≤ 126
        · rw [ite_eq_left h]
          simp only [List.length_cons]
          omega
        · rw [ite_eq_right h]
          simp only [List.length_cons]
          omega
  have hnil : ∀ f : Nat, progClearAux f [] = [] := by
    intro f
    cases f with
    | zero => rfl
    | succ f => rfl
  have haux : ∀ (fuel : Nat) (ys : List Nat),
      (progClearAux fuel ys).length ≤ ys.length := by
    intro fuel
    induction fuel with
    | zero => intro ys; simp [progClearAux]
    | succ f ih =>
        intro ys
        cases ys with
        | nil => rw [hnil]; simp
        | cons a rest =>
            by_cases h27 : a = 27
            · subst h27
              cases rest with
              | nil =>
                  simp [progClearAux, hnil]
              | cons b bs =>
                  by_cases h91 : b = 91
                  · subst h91
                    simp [progClearAux]
                    have h1 := ih (progDropCsiParams bs)
                    have h2 := hdrop bs
                    omega
                  · simp [progClearAux, h91]
                    have h1 := ih (b :: bs)
                    omega
            · by_cases h13 : a = 13
              · subst h13
                simp [progClearAux]
                have h1 := ih rest
                omega
              · simp [progClearAux, h27]
                have h1 := ih rest
                omega
  unfold progClearEscapes
  exact haux (xs.length + 1) xs

/-! ## zigzonapi — ZON identifier quoting, escaping and field builders -/

def zonIsLetter (c : Nat) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) ∨ decide (97 ≤ c ∧ c ≤ 122) ∨ decide (c = 95)

def zonIsDigit (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57)

def zonIdentRestOk : Str → Bool
  | [] => true
  | c :: rest => (zonIsLetter c || zonIsDigit c) && zonIdentRestOk rest

def zonValidIdent : Str → Bool
  | [] => false
  | c :: rest => zonIsLetter c && zonIdentRestOk rest

def zonEscapeScalar (c : Nat) : Str :=
  if c = 92 then [92, 92]
  else if c = 34 then [92, 34]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else [c]

/-- Single-pass model of the sequential `strings_replace` escapes in
    `zigzonapi_string` (including `{{` / `}}` look-ahead pairs). -/
def zonEscapeAux : Str → Str
  | [] => []
  | 123 :: 123 :: rest => [92, 123, 123] ++ zonEscapeAux rest
  | 125 :: 125 :: rest => [92, 125, 125] ++ zonEscapeAux rest
  | c :: rest => zonEscapeScalar c ++ zonEscapeAux rest

def zonString (text : Str) : Str :=
  [34] ++ zonEscapeAux text ++ [34]

def zonIdent (text : Str) : Str :=
  if zonValidIdent text = true then text else zonString text

def zonFieldPrefix (name : Str) : Str :=
  zonIdent name ++ [32, 61, 32]

def zonField (name value : Str) : Str :=
  zonFieldPrefix name ++ value

def zonStructOpen : Str := S ".{{"
def zonTupleOpen : Str := S ".{{"
def zonCloseContainer : Str := S "}}"

/-- Model of `zigzonapi_code_point` with the UTF-8 encoder supplied as a
    parameter boundary (`utf8_encode_scalar` is external to this module). -/
def zonCodePointWith (enc : Int → Str) (code : Int) : Str :=
  if code < 0 ∨ 1114111 < code then zonString []
  else [39] ++ enc code ++ [39]

theorem zonIdent_spec (text : Str) :
    (zonValidIdent text = true → zonIdent text = text) ∧
    (zonValidIdent text = false → zonIdent text = zonString text) := by
  unfold zonIdent
  by_cases h : zonValidIdent text = true
  · constructor
    · intro _; rw [ite_eq_left h]
    · intro hf; exact absurd hf (by rw [h]; decide)
  · have hf : zonValidIdent text = false := by
      cases hv : zonValidIdent text with
      | false => rfl
      | true => exact absurd hv h
    constructor
    · intro ht; exact absurd ht h
    · intro _; rw [ite_eq_right h]

theorem zonString_framed (text : Str) :
    (∃ mid : Str, zonString text = 34 :: mid ++ [34]) ∧
    zonString [] = [34, 34] := by
  constructor
  · refine ⟨zonEscapeAux text, ?_⟩
    unfold zonString
    simp
  · decide

abbrev zonCtrlFree (b : Nat) : Prop := b ≠ 10 ∧ b ≠ 13 ∧ b ≠ 9

theorem zonEscapeAux_no_ctrl (xs : Str) :
    ∀ b ∈ zonEscapeAux xs, b ≠ 10 ∧ b ≠ 13 ∧ b ≠ 9 := by
  have hsafeList : ∀ l : List Nat,
      l.all (fun b => decide (zonCtrlFree b)) = true → ∀ b ∈ l, zonCtrlFree b := by
    intro l hl b hb
    have h := List.all_eq_true.mp hl b hb
    simpa [zonCtrlFree] using h
  have hscalar : ∀ c : Nat, ∀ b ∈ zonEscapeScalar c, zonCtrlFree b := by
    intro c b hb
    unfold zonEscapeScalar at hb
    by_cases h92 : c = 92
    · rw [ite_eq_left h92] at hb
      exact hsafeList [92, 92] (by decide) b hb
    · rw [ite_eq_right h92] at hb
      by_cases h34 : c = 34
      · rw [ite_eq_left h34] at hb
        exact hsafeList [92, 34] (by decide) b hb
      · rw [ite_eq_right h34] at hb
        by_cases h10 : c = 10
        · rw [ite_eq_left h10] at hb
          exact hsafeList [92, 110] (by decide) b hb
        · rw [ite_eq_right h10] at hb
          by_cases h13 : c = 13
          · rw [ite_eq_left h13] at hb
            exact hsafeList [92, 114] (by decide) b hb
          · rw [ite_eq_right h13] at hb
            by_cases h9 : c = 9
            · rw [ite_eq_left h9] at hb
              exact hsafeList [92, 116] (by decide) b hb
            · rw [ite_eq_right h9] at hb
              have hbc : b = c := by
                simpa using hb
              subst hbc
              exact ⟨h10, h13, h9⟩
  have hlitA : ∀ b ∈ ([92, 123, 123] : List Nat), zonCtrlFree b :=
    hsafeList [92, 123, 123] (by decide)
  have hlitB : ∀ b ∈ ([92, 125, 125] : List Nat), zonCtrlFree b :=
    hsafeList [92, 125, 125] (by decide)
  suffices h : ∀ (n : Nat) (ys : Str), ys.length ≤ n →
      ∀ b ∈ zonEscapeAux ys, zonCtrlFree b from
    h xs.length xs (Nat.le_refl _)
  intro n
  induction n with
  | zero =>
      intro ys hlen b hb
      cases ys with
      | nil => simp [zonEscapeAux] at hb
      | cons c cs => simp at hlen
  | succ n ih =>
      intro ys hlen b hb
      cases ys with
      | nil => simp [zonEscapeAux] at hb
      | cons c rest =>
          by_cases hc : c = 123
          · subst hc
            cases rest with
            | nil =>
                simp [zonEscapeAux] at hb
                exact hscalar 123 b hb
            | cons d ds =>
                by_cases hd : d = 123
                · subst hd
                  simp [zonEscapeAux] at hb
                  rcases hb with hb | hb
                  · subst b; decide
                  · rcases hb with hb | hb
                    · subst b; decide
                    · exact ih ds (by simp at hlen; omega) b hb
                · simp [zonEscapeAux, hd] at hb
                  rcases hb with hb | hb
                  · exact hscalar 123 b hb
                  · exact ih (d :: ds) (by simp at hlen; omega) b hb
          · by_cases hc2 : c = 125
            · subst hc2
              cases rest with
              | nil =>
                  simp [zonEscapeAux] at hb
                  exact hscalar 125 b hb
              | cons d ds =>
                  by_cases hd : d = 125
                  · subst hd
                    simp [zonEscapeAux] at hb
                    rcases hb with hb | hb
                    · subst b; decide
                    · rcases hb with hb | hb
                      · subst b; decide
                      · exact ih ds (by simp at hlen; omega) b hb
                  · simp [zonEscapeAux, hd] at hb
                    rcases hb with hb | hb
                    · exact hscalar 125 b hb
                    · exact ih (d :: ds) (by simp at hlen; omega) b hb
            · simp [zonEscapeAux, hc, hc2] at hb
              rcases hb with hb | hb
              · exact hscalar c b hb
              · exact ih rest (by simp at hlen; omega) b hb

theorem zonField_spec (name value : Str) :
    zonFieldPrefix name = zonIdent name ++ [32, 61, 32] ∧
    zonField name value = zonFieldPrefix name ++ value := by
  constructor <;> rfl

theorem zonContainer_constants :
    zonStructOpen = S ".{{" ∧ zonTupleOpen = S ".{{" ∧
    zonCloseContainer = S "}}" ∧
    zonStructOpen = zonTupleOpen ∧ zonStructOpen ≠ zonCloseContainer := by
  decide

theorem zonCodePointWith_spec (enc : Int → Str) (code : Int) :
    (code < 0 ∨ 1114111 < code → zonCodePointWith enc code = zonString []) ∧
    (0 ≤ code → code ≤ 1114111 →
      zonCodePointWith enc code = [39] ++ enc code ++ [39]) := by
  unfold zonCodePointWith
  constructor
  · intro h
    rw [ite_eq_left h]
  · intro h0 h1
    have hnot : ¬ (code < 0 ∨ 1114111 < code) := by omega
    rw [ite_eq_right hnot]

/-! ## zflatealg — deflate bit-writer buffering, flush and block padding -/

structure FlateWriter where
  data : Bytes
  buffered : Nat
  buffered_n : Nat

def flateNew : FlateWriter := ⟨[], 0, 0⟩

def flateWriteBitsAux : Nat → FlateWriter → Nat → Nat → FlateWriter
  | 0, w, _, _ => w
  | g + 1, w, bits, remaining =>
      if 0 < remaining then
        let space := 8 - w.buffered_n
        let take := if remaining < space then remaining else space
        let mask := (1 <<< take) - 1
        let buf := w.buffered ||| ((bits &&& mask) <<< w.buffered_n)
        let n' := w.buffered_n + take
        let bits' := bits >>> take
        let rem' := remaining - take
        if n' = 8 then
          flateWriteBitsAux g ⟨w.data ++ [buf &&& 255], 0, 0⟩ bits' rem'
        else
          flateWriteBitsAux g ⟨w.data, buf, n'⟩ bits' rem'
      else w

def flateWriteBits (w : FlateWriter) (bits n : Nat) : FlateWriter :=
  flateWriteBitsAux 64 w (bits &&& ((1 <<< n) - 1)) n

def flateWriteBitsN (w : FlateWriter) (bits n : Nat) : FlateWriter :=
  if n = 0 then w
  else if n ≤ 56 then flateWriteBits w bits n
  else
    let low := flateWriteBits w (bits &&& 0xffffffff) 32
    flateWriteBits low (bits >>> 32) (n - 32)

def flateByteAlign (w : FlateWriter) : FlateWriter :=
  if w.buffered_n ≠ 0 then ⟨w.data ++ [w.buffered &&& 255], 0, 0⟩
  else ⟨w.data, 0, 0⟩

def flateBlockHeaderInt (final : Bool) (kind : Nat) : Nat :=
  ((kind &&& 3) <<< 1) ||| (if final then 1 else 0)

def flateByteAlignBlocks (w : FlateWriter) : FlateWriter :=
  if w.buffered_n = 0 then w
  else if (w.buffered_n &&& 1) = 0 then
    let splat := (8 - w.buffered_n) >>> 1
    let bits := splat * 10
    let pattern := flateBlockHeaderInt false 1
    let splatted := (((pattern <<< 20) ||| (pattern <<< 10)) ||| pattern) >>>
      (30 - bits)
    flateWriteBits w splatted bits
  else
    let w1 := flateWriteBits w 0 3
    let w2 := flateByteAlign w1
    ⟨w2.data ++ [0, 0, 255, 255], 0, 0⟩

def flateFinish (w : FlateWriter) : FlateWriter :=
  flateByteAlignBlocks w

def flateHuffmanFinish (w : FlateWriter) : FlateWriter :=
  flateByteAlign (flateByteAlignBlocks w)

theorem flateWriteBits_small (w : FlateWriter) (bits : Nat) {n : Nat}
    (hn0 : 0 < n) (hn8 : n < 8)
    (hb : w.buffered = 0) (hbn : w.buffered_n = 0) :
    flateWriteBits w bits n = ⟨w.data, bits &&& ((1 <<< n) - 1), n⟩ := by
  rcases w with ⟨data, buffered, bn⟩
  simp only at hb hbn
  subst bn
  subst buffered
  have auxZero : ∀ (g : Nat) (w : FlateWriter) (b : Nat),
      flateWriteBitsAux g w b 0 = w := by
    intro g
    cases g with
    | zero => intro w b; rfl
    | succ g =>
        intro w b
        simp only [flateWriteBitsAux, Nat.not_lt_zero, ite_false]
  unfold flateWriteBits
  unfold flateWriteBitsAux
  rw [ite_eq_left hn0]
  dsimp only
  have hlt : n < 8 - 0 := by omega
  rw [ite_eq_left hlt]
  have hbuf : (0 : Nat) ||| (((bits &&& ((1 <<< n) - 1)) &&&
      ((1 <<< (if n < 8 - 0 then n else 8 - 0)) - 1)) <<< 0) =
      bits &&& ((1 <<< n) - 1) := by
    rw [ite_eq_left hlt, Nat.and_assoc, Nat.and_self]
    simp
  have hcond8 : ¬ (0 + n = 8) := by omega
  rw [ite_eq_right hcond8]
  simp only [Nat.zero_or, Nat.and_assoc, Nat.and_self]
  have hrem : n - n = 0 := by omega
  rw [hrem]
  rw [auxZero]
  congr 1
  omega

theorem flateWriteBits8_emits (w : FlateWriter) (bits : Nat)
    (hb : w.buffered = 0) (hbn : w.buffered_n = 0) :
    flateWriteBits w bits 8 = ⟨w.data ++ [bits &&& 255], 0, 0⟩ := by
  rcases w with ⟨data, buffered, bn⟩
  simp only at hb hbn
  subst bn
  subst buffered
  have auxZero : ∀ (g : Nat) (w : FlateWriter) (b : Nat),
      flateWriteBitsAux g w b 0 = w := by
    intro g
    cases g with
    | zero => intro w b; rfl
    | succ g =>
        intro w b
        simp only [flateWriteBitsAux, Nat.not_lt_zero, ite_false]
  unfold flateWriteBits
  have hm8 : (1 <<< 8) - 1 = 255 := by decide
  rw [hm8]
  unfold flateWriteBitsAux
  rw [ite_eq_left (show 0 < 8 by decide)]
  dsimp only
  simp only [Nat.sub_zero]
  rw [ite_eq_right (by decide : ¬ (8:Nat) < 8)]
  rw [ite_eq_left rfl]
  rw [hm8]
  have hbuf : (0 : Nat) ||| (((bits &&& 255) &&& 255) <<< 0) = bits &&& 255 := by
    rw [Nat.and_assoc, Nat.and_self]
    simp
  rw [hbuf]
  simp only [Nat.and_assoc, Nat.and_self]
  rw [auxZero]

theorem flateByteAlignBlocks_zero (w : FlateWriter) (h : w.buffered_n = 0) :
    flateByteAlignBlocks w = w := by
  unfold flateByteAlignBlocks
  rw [ite_eq_left h]

theorem flateByteAlignBlocks_odd (w : FlateWriter)
    (hodd : w.buffered_n &&& 1 = 1) (hlt : w.buffered_n < 8) :
    (flateByteAlignBlocks w).buffered = 0 ∧
    (flateByteAlignBlocks w).buffered_n = 0 ∧
    ∃ mid : Bytes, (flateByteAlignBlocks w).data =
      w.data ++ [w.buffered &&& 255] ++ mid ++ [0, 0, 255, 255] := by
  have auxZero : ∀ (g : Nat) (w : FlateWriter) (b : Nat),
      flateWriteBitsAux g w b 0 = w := by
    intro g
    cases g with
    | zero => intro w b; rfl
    | succ g =>
        intro w b
        simp only [flateWriteBitsAux, Nat.not_lt_zero, ite_false]
  have h1 : ∀ (data : Bytes) (buffered : Nat),
      flateWriteBits ⟨data, buffered, 1⟩ 0 3 = ⟨data, buffered, 4⟩ := by
    intro data buffered
    unfold flateWriteBits
    have hm3 : (1 <<< 3) - 1 = 7 := by decide
    rw [hm3]
    unfold flateWriteBitsAux
    rw [ite_eq_left (show 0 < 3 by decide)]
    dsimp only
    have h71 : (8:Nat) - 1 = 7 := by decide
    simp only [h71]
    rw [ite_eq_left (by decide : (3:Nat) < 7)]
    rw [ite_eq_right (by decide : ¬ (1 + 3) = 8)]
    rw [hm3]
    have hbuf : buffered ||| (((0 &&& 7) &&& 7) <<< 1) = buffered := by
      have h0 : ((0 : Nat) &&& 7) &&& 7 = 0 := by decide
      rw [h0]; simp
    rw [hbuf]
    rw [show 3 - 3 = 0 by decide]
    rw [show 1 + 3 = 4 by decide]
    rw [auxZero]
  have h3 : ∀ (data : Bytes) (buffered : Nat),
      flateWriteBits ⟨data, buffered, 3⟩ 0 3 = ⟨data, buffered, 6⟩ := by
    intro data buffered
    unfold flateWriteBits
    have hm3 : (1 <<< 3) - 1 = 7 := by decide
    rw [hm3]
    unfold flateWriteBitsAux
    rw [ite_eq_left (show 0 < 3 by decide)]
    dsimp only
    have hsub : (8:Nat) - 3 = 5 := by decide
    simp only [hsub]
    rw [ite_eq_left (by decide : (3:Nat) < 5)]
    rw [ite_eq_right (by decide : ¬ (3 + 3) = 8)]
    rw [hm3]
    have hbuf : buffered ||| (((0 &&& 7) &&& 7) <<< 3) = buffered := by
      have h0 : ((0 : Nat) &&& 7) &&& 7 = 0 := by decide
      rw [h0]; simp
    rw [hbuf]
    rw [show 3 - 3 = 0 by decide]
    rw [show 3 + 3 = 6 by decide]
    rw [auxZero]
  have h5 : ∀ (data : Bytes) (buffered : Nat),
      flateWriteBits ⟨data, buffered, 5⟩ 0 3 =
        ⟨data ++ [buffered &&& 255], 0, 0⟩ := by
    intro data buffered
    unfold flateWriteBits
    have hm3 : (1 <<< 3) - 1 = 7 := by decide
    rw [hm3]
    unfold flateWriteBitsAux
    rw [ite_eq_left (show 0 < 3 by decide)]
    dsimp only
    have hsub : (8:Nat) - 5 = 3 := by decide
    simp only [hsub]
    rw [ite_eq_right (by decide : ¬ (3:Nat) < 3)]
    rw [hm3]
    have hbuf : buffered ||| (((0 &&& 7) &&& 7) <<< 5) = buffered := by
      have h0 : ((0 : Nat) &&& 7) &&& 7 = 0 := by decide
      rw [h0]; simp
    rw [hbuf]
    rw [show 5 + 3 = 8 by decide]
    rw [ite_eq_left rfl]
    rw [show 3 - 3 = 0 by decide]
    rw [show (0 : Nat) &&& 7 = 0 by decide]
    rw [show (0 : Nat) >>> 3 = 0 by decide]
    rw [auxZero]
  have h7 : ∀ (data : Bytes) (buffered : Nat),
      flateWriteBits ⟨data, buffered, 7⟩ 0 3 =
        ⟨data ++ [buffered &&& 255], 0, 2⟩ := by
    intro data buffered
    unfold flateWriteBits
    have hm3 : (1 <<< 3) - 1 = 7 := by decide
    rw [hm3]
    unfold flateWriteBitsAux
    rw [ite_eq_left (show 0 < 3 by decide)]
    dsimp only
    have hsub : (8:Nat) - 7 = 1 := by decide
    simp only [hsub]
    rw [ite_eq_right (by decide : ¬ (3:Nat) < 1)]
    have hm1 : (1 <<< 1) - 1 = 1 := by decide
    rw [hm1]
    have hbuf : buffered ||| (((0 &&& 7) &&& 1) <<< 7) = buffered := by
      have h0 : ((0 : Nat) &&& 7) &&& 1 = 0 := by decide
      rw [h0]; simp
    rw [hbuf]
    rw [show 7 + 1 = 8 by decide]
    rw [ite_eq_left rfl]
    rw [show 3 - 1 = 2 by decide]
    rw [show ((0 : Nat) &&& 7) >>> 1 = 0 by decide]
    unfold flateWriteBitsAux
    rw [ite_eq_left (show 0 < 2 by decide)]
    dsimp only
    have hsub0 : (8:Nat) - 0 = 8 := by decide
    simp only [hsub0]
    rw [ite_eq_left (by decide : (2:Nat) < 8)]
    rw [show (1 <<< 2) - 1 = 3 by decide]
    have hbuf2 : (0 : Nat) ||| (((0 : Nat) &&& 3) <<< 0) = 0 := by decide
    rw [hbuf2]
    rw [ite_eq_right (by decide : ¬ (0 + 2) = 8)]
    rw [show 2 - 2 = 0 by decide]
    rw [show (0 : Nat) >>> 2 = 0 by decide]
    rw [show 0 + 2 = 2 by decide]
    rw [auxZero]
  have hcases : w.buffered_n = 1 ∨ w.buffered_n = 3 ∨
      w.buffered_n = 5 ∨ w.buffered_n = 7 := by
    by_cases a : w.buffered_n = 0 ∨ w.buffered_n = 2 ∨
        w.buffered_n = 4 ∨ w.buffered_n = 6 ∨ w.buffered_n ≥ 8
    · rcases a with h | h | h | h | h
      · rw [h] at hodd; simp at hodd
      · rw [h] at hodd; simp at hodd
      · rw [h] at hodd; simp at hodd
      · rw [h] at hodd; simp at hodd
      · omega
    · by_cases b1 : w.buffered_n = 1
      · exact Or.inl b1
      · by_cases b3 : w.buffered_n = 3
        · exact Or.inr (Or.inl b3)
        · by_cases b5 : w.buffered_n = 5
          · exact Or.inr (Or.inr (Or.inl b5))
          · right; right; right
            omega
  rcases w with ⟨data, buffered, bn⟩
  simp only at hodd hlt hcases
  rcases hcases with h1' | h3' | h5' | h7'
  · subst h1'
    unfold flateByteAlignBlocks
    rw [ite_eq_right (by decide : ¬ (1:Nat) = 0)]
    rw [ite_eq_right (by decide : ¬ ((1:Nat) &&& 1) = 0)]
    dsimp only
    rw [h1 data buffered]
    unfold flateByteAlign
    rw [ite_eq_left (by decide : ¬ (4:Nat) = 0)]
    refine ⟨rfl, rfl, [], ?_⟩
    simp
  · subst h3'
    unfold flateByteAlignBlocks
    rw [ite_eq_right (by decide : ¬ (3:Nat) = 0)]
    rw [ite_eq_right (by decide : ¬ ((3:Nat) &&& 1) = 0)]
    dsimp only
    rw [h3 data buffered]
    unfold flateByteAlign
    rw [ite_eq_left (by decide : ¬ (6:Nat) = 0)]
    refine ⟨rfl, rfl, [], ?_⟩
    simp
  · subst h5'
    unfold flateByteAlignBlocks
    rw [ite_eq_right (by decide : ¬ (5:Nat) = 0)]
    rw [ite_eq_right (by decide : ¬ ((5:Nat) &&& 1) = 0)]
    dsimp only
    rw [h5 data buffered]
    unfold flateByteAlign
    rw [ite_eq_right (by decide : ¬ (0:Nat) ≠ 0)]
    refine ⟨rfl, rfl, [], ?_⟩
    simp
  · subst h7'
    unfold flateByteAlignBlocks
    rw [ite_eq_right (by decide : ¬ (7:Nat) = 0)]
    rw [ite_eq_right (by decide : ¬ ((7:Nat) &&& 1) = 0)]
    dsimp only
    rw [h7 data buffered]
    unfold flateByteAlign
    rw [ite_eq_left (by decide : ¬ (2:Nat) = 0)]
    refine ⟨rfl, rfl, [0], ?_⟩
    simp


/-! ## zigplan9api — Plan 9 errno strings and fd2path -/

def plan9Errstr (code : Int) : Str :=
  if code = 0 then []
  else if code = 2 then S "file does not exist"
  else if code = 13 then S "permission denied"
  else if code = 17 then S "file already exists"
  else if code = 22 then S "invalid argument"
  else S "errno " ++ decInt code

def plan9Fd2Path (isWindows : Bool) (fd : Int) : XRes Str :=
  if isWindows then
    XRes.err (S "plan9.fd2path is unavailable on Windows")
  else
    XRes.ok (S "/proc/self/fd/" ++ decInt fd)

theorem plan9Errstr_known :
    plan9Errstr 0 = [] ∧
    plan9Errstr 2 = S "file does not exist" ∧
    plan9Errstr 13 = S "permission denied" ∧
    plan9Errstr 17 = S "file already exists" ∧
    plan9Errstr 22 = S "invalid argument" := by
  decide

theorem plan9Errstr_fallback (code : Int)
    (h0 : code ≠ 0) (h1 : code ≠ 2) (h2 : code ≠ 13)
    (h3 : code ≠ 17) (h4 : code ≠ 22) :
    plan9Errstr code = S "errno " ++ decInt code := by
  unfold plan9Errstr
  rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2,
    ite_eq_right h3, ite_eq_right h4]

theorem plan9Fd2Path_spec (fd : Int) :
    plan9Fd2Path true fd =
      XRes.err (S "plan9.fd2path is unavailable on Windows") ∧
    plan9Fd2Path false fd =
      XRes.ok (S "/proc/self/fd/" ++ decInt fd) := by
  constructor <;> simp [plan9Fd2Path]

/-! ## zmiscalg — URI path normalization -/

def splitSlashAux (cur : Str) : Str → List Str
  | [] => [cur]
  | c :: rest =>
      if c = 47 then cur :: splitSlashAux [] rest
      else splitSlashAux (cur ++ [c]) rest

def splitSlash (s : Str) : List Str := splitSlashAux [] s

def normalizeParts : List Str → List Str → List Str
  | [], stack => stack.reverse
  | part :: rest, stack =>
      if part = S ".." then
        match stack with
        | [] => normalizeParts rest []
        | _ :: tl => normalizeParts rest tl
      else if part = S "." ∨ part = [] then
        normalizeParts rest stack
      else
        normalizeParts rest (part :: stack)

def endsWithSlash (s : Str) : Bool :=
  match s.reverse with
  | 47 :: _ => true
  | _ => false

def joinStack : List Str → Str
  | [] => []
  | p :: rest => (47 :: p) ++ joinStack rest

def miscUriNormalize (path : Str) : Str :=
  let stack := normalizeParts (splitSlash path) []
  if stack.isEmpty then [47]
  else
    let out := joinStack stack
    if endsWithSlash path = true then out ++ [47] else out

theorem miscUriNormalize_examples :
    miscUriNormalize [] = [47] ∧
    miscUriNormalize [47] = [47] ∧
    miscUriNormalize (S "a") = S "/a" ∧
    miscUriNormalize (S "a/") = S "/a/" ∧
    miscUriNormalize (S "a/./b") = S "/a/b" ∧
    miscUriNormalize (S "a/../b") = S "/b" ∧
    miscUriNormalize (S "a//b/") = S "/a/b/" ∧
    miscUriNormalize (S "..") = [47] ∧
    miscUriNormalize (S "../x/..") = [47] := by
  decide

theorem normalizeParts_properties (parts stack : List Str)
    (hstack : ∀ s ∈ stack, s ≠ [] ∧ s ≠ S "." ∧ s ≠ S "..") :
    ∀ s ∈ normalizeParts parts stack, s ≠ [] ∧ s ≠ S "." ∧ s ≠ S ".." := by
  induction parts generalizing stack with
  | nil =>
      intro s hs
      simp only [normalizeParts] at hs
      exact hstack s (by simpa using hs)
  | cons part rest ih =>
      simp only [normalizeParts]
      by_cases hdotdot : part = S ".."
      · rw [ite_eq_left hdotdot]
        cases stack with
        | nil => exact ih [] (by simp)
        | cons top tl =>
            apply ih tl
            intro s hs
            apply hstack s
            simp [hs]
      · rw [ite_eq_right hdotdot]
        by_cases hdot : part = S "." ∨ part = []
        · rw [ite_eq_left hdot]
          exact ih stack hstack
        · rw [ite_eq_right hdot]
          apply ih (part :: stack)
          intro s hs
          rw [List.mem_cons] at hs
          rcases hs with rfl | hs
          · exact ⟨fun h => hdot (Or.inr h), fun h => hdot (Or.inl h), hdotdot⟩
          · exact hstack s hs

theorem miscUriNormalize_components (path : Str) :
    ∀ s ∈ normalizeParts (splitSlash path) [],
      s ≠ [] ∧ s ≠ S "." ∧ s ≠ S ".." :=
  normalizeParts_properties (splitSlash path) [] (by simp)

theorem miscUriNormalize_starts_slash (path : Str) :
    ∃ rest, miscUriNormalize path = 47 :: rest := by
  unfold miscUriNormalize
  dsimp only
  by_cases h : (normalizeParts (splitSlash path) []).isEmpty = true
  · rw [ite_eq_left h]
    exact ⟨[], rfl⟩
  · rw [ite_eq_right h]
    cases hstack : normalizeParts (splitSlash path) [] with
    | nil => simp [hstack] at h
    | cons p ps =>
        have hout : joinStack (p :: ps) = 47 :: (p ++ joinStack ps) := rfl
        by_cases hs : endsWithSlash path = true
        · rw [ite_eq_left hs, hout]
          exact ⟨(p ++ joinStack ps) ++ [47], rfl⟩
        · rw [ite_eq_right hs, hout]
          exact ⟨p ++ joinStack ps, rfl⟩

theorem miscUriNormalize_ends_with_slash (path : Str)
    (hslash : endsWithSlash path = true) :
    ∃ pre, miscUriNormalize path = pre ++ [47] := by
  unfold miscUriNormalize
  dsimp only
  by_cases h : (normalizeParts (splitSlash path) []).isEmpty = true
  · rw [ite_eq_left h]
    exact ⟨[], rfl⟩
  · rw [ite_eq_right h]
    rw [ite_eq_left hslash]
    exact ⟨joinStack (normalizeParts (splitSlash path) []), rfl⟩

/-! ## zbitset — slice range updates and pointwise read-back -/

def bitSetSetRangeAux (bits : List Bool) (i : Nat) (start len : Int)
    (value : Bool) : List Bool :=
  match bits with
  | [] => []
  | b :: bs =>
      (if start ≤ (i : Int) ∧ (i : Int) < start + len then value else b) ::
        bitSetSetRangeAux bs (i + 1) start len value

def bitSetSetRangeValue (bits : List Bool) (start len : Int)
    (value : Bool) : List Bool :=
  bitSetSetRangeAux bits 0 start len value

theorem bitSetRangeAux_get? (bits : List Bool) (startAt : Nat)
    (start len : Int) (value : Bool) (j : Nat) :
    (bitSetSetRangeAux bits startAt start len value)[j]? =
      if j < bits.length then
        (if start ≤ ((startAt + j : Nat) : Int) ∧
            ((startAt + j : Nat) : Int) < start + len then some value
         else bits[j]?)
      else none := by
  induction bits generalizing startAt j with
  | nil => simp [bitSetSetRangeAux]
  | cons b bs ih =>
      cases j with
      | zero =>
          simp only [bitSetSetRangeAux, List.getElem?_cons_zero, Nat.add_zero,
            List.length_cons, Nat.zero_lt_succ, ite_true]
          by_cases hc : start ≤ (startAt : Int) ∧ (startAt : Int) < start + len
          · rw [ite_eq_left hc, ite_eq_left hc]
          · rw [ite_eq_right hc, ite_eq_right hc]
      | succ j =>
          have hrec := ih (startAt + 1) j
          have hnat : startAt + (j + 1) = (startAt + 1) + j := by omega
          have hcast : ((startAt + (j + 1) : Nat) : Int) =
              (((startAt + 1) + j : Nat) : Int) := by
            exact_mod_cast hnat
          simp only [bitSetSetRangeAux, List.getElem?_cons_succ, List.length_cons,
            Nat.succ_lt_succ_iff]
          rw [hrec, hcast]

theorem bitSetSetRange_length (bits : List Bool) (start len : Int) (value : Bool) :
    (bitSetSetRangeValue bits start len value).length = bits.length := by
  unfold bitSetSetRangeValue
  have haux : ∀ (bs : List Bool) (i : Nat),
      (bitSetSetRangeAux bs i start len value).length = bs.length := by
    intro bs
    induction bs with
    | nil => intro i; rfl
    | cons b bs ih =>
        intro i
        simp [bitSetSetRangeAux, ih]
  exact haux bits 0

theorem bitSetSetRange_in_interval (bits : List Bool) (start len : Int)
    (value : Bool) {i : Nat} (hi : i < bits.length)
    (hlo : start ≤ (i : Int)) (hhi : (i : Int) < start + len) :
    (bitSetSetRangeValue bits start len value)[i]? = some value := by
  unfold bitSetSetRangeValue
  rw [bitSetRangeAux_get?]
  have hcond : start ≤ ((0 + i : Nat) : Int) ∧
      ((0 + i : Nat) : Int) < start + len := by
    simp only [Nat.zero_add]
    exact ⟨hlo, hhi⟩
  rw [ite_eq_left hi, ite_eq_left hcond]

theorem bitSetSetRange_outside (bits : List Bool) (start len : Int)
    (value : Bool) :
    (∀ i : Nat, i < bits.length →
      ¬ (start ≤ (i : Int) ∧ (i : Int) < start + len) →
      (bitSetSetRangeValue bits start len value)[i]? = bits[i]?) ∧
    (∀ i : Nat, bits.length ≤ i →
      (bitSetSetRangeValue bits start len value)[i]? = none) := by
  constructor
  · intro i hi hout
    unfold bitSetSetRangeValue
    rw [bitSetRangeAux_get?]
    have hcond : ¬ (start ≤ ((0 + i : Nat) : Int) ∧
        ((0 + i : Nat) : Int) < start + len) := by
      simpa only [Nat.zero_add] using hout
    rw [ite_eq_left hi, ite_eq_right hcond]
  · intro i hi
    unfold bitSetSetRangeValue
    rw [bitSetRangeAux_get?]
    have hnot : ¬ (i < bits.length) := by omega
    rw [ite_eq_right hnot]

theorem bitSetSetRange_idempotent (bits : List Bool) (start len : Int)
    (value : Bool) :
    bitSetSetRangeValue (bitSetSetRangeValue bits start len value) start len value =
      bitSetSetRangeValue bits start len value := by
  unfold bitSetSetRangeValue
  have haux : ∀ (bs : List Bool) (i : Nat),
      bitSetSetRangeAux (bitSetSetRangeAux bs i start len value) i start len value =
        bitSetSetRangeAux bs i start len value := by
    intro bs
    induction bs with
    | nil => intro i; rfl
    | cons b bs ih =>
        intro i
        simp only [bitSetSetRangeAux]
        by_cases hc : start ≤ (i : Int) ∧ (i : Int) < start + len
        · rw [ite_eq_left hc, ite_eq_left hc]
          simp only [List.cons.injEq, true_and]
          exact ih (i + 1)
        · rw [ite_eq_right hc, ite_eq_right hc]
          simp only [List.cons.injEq, true_and]
          exact ih (i + 1)
  exact haux bits 0


/-! ## zenumsalg — enum array/iterator/map and bounded multiset generics -/

structure EnumArray (T : Type) where
  values : List T

structure EnumIterator (T : Type) where
  items : List T
  index : Int

structure EnumField (T : Type) where
  key : Int
  value : T

structure EnumMap (T : Type) where
  entries : List (EnumField T)

structure BoundedMultiset where
  keys : List Int
  counts : List Int

def enumArrayInit {T : Type} (values : List T) : EnumArray T := ⟨values⟩

def enumArrayInitDefault {T : Type} (default : T) (count : Int) : EnumArray T :=
  ⟨List.replicate (if count ≤ 0 then 0 else count.toNat) default⟩

def enumArrayInitUndefined {T : Type} : EnumArray T := ⟨[]⟩

def enumArrayGetPtr {T : Type} (arr : EnumArray T) (key : Int) : Option T :=
  if key < 0 ∨ (arr.values.length : Int) ≤ key then none
  else arr.values[key.toNat]?

def enumArrayIterator {T : Type} (arr : EnumArray T) : EnumIterator T :=
  ⟨arr.values, 0⟩

def enumIteratorNext {T : Type} (it : EnumIterator T) :
    Option T × EnumIterator T :=
  if it.index < 0 ∨ (it.items.length : Int) ≤ it.index then (none, it)
  else (it.items[it.index.toNat]?, ⟨it.items, it.index + 1⟩)

def enumIteratorTake {T : Type} : Nat → EnumIterator T →
    List T × EnumIterator T
  | 0, it => ([], it)
  | n + 1, it =>
      match enumIteratorNext it with
      | (none, it') => ([], it')
      | (some v, it') =>
          let r := enumIteratorTake n it'
          (v :: r.1, r.2)

def enumMapInit {T : Type} (entries : List (EnumField T)) : EnumMap T :=
  ⟨entries⟩

def enumMapGet {T : Type} : List (EnumField T) → Int → Option T
  | [], _ => none
  | f :: fs, key =>
      if f.key = key then some f.value else enumMapGet fs key

def boundedMultisetInit (keys counts : List Int) : BoundedMultiset :=
  ⟨keys, counts⟩

def boundedMultisetGet : List Int → List Int → Int → Int
  | [], _, _ => 0
  | _ :: _, [], _ => 0
  | k :: ks, c :: cs, key =>
      if k = key then c else boundedMultisetGet ks cs key

theorem enumArrayInit_iterator_fields {T : Type} (values : List T) :
    (enumArrayInit values).values = values ∧
    (enumArrayInitUndefined (T := T)).values = [] ∧
    (enumArrayIterator (enumArrayInit values)).items = values ∧
    (enumArrayIterator (enumArrayInit values)).index = 0 := by
  simp [enumArrayInit, enumArrayInitUndefined, enumArrayIterator]

theorem enumIteratorTake_all {T : Type} (items : List T) :
    (enumIteratorTake items.length
        (enumArrayIterator (enumArrayInit items))).1 = items ∧
    (enumIteratorTake items.length
        (enumArrayIterator (enumArrayInit items))).2.index =
      (items.length : Int) := by
  have hgen : ∀ (n : Nat) (xs : List T) (k : Nat), k + n ≤ xs.length →
      (enumIteratorTake n ⟨xs, (k : Int)⟩).1 = (xs.drop k).take n ∧
      (enumIteratorTake n ⟨xs, (k : Int)⟩).2.index =
        ((k + n : Nat) : Int) := by
    intro n
    induction n with
    | zero =>
        intro xs k hk
        simp [enumIteratorTake]
    | succ n ih =>
        intro xs k hk
        have hklt : k < xs.length := by omega
        unfold enumIteratorTake enumIteratorNext
        dsimp only
        have hcond : ¬ ((k : Int) < 0 ∨ (xs.length : Int) ≤ (k : Int)) := by
          have hcast : (k : Int) < (xs.length : Int) := by exact_mod_cast hklt
          omega
        rw [ite_eq_right hcond]
        have hnonneg : (0 : Int) ≤ (k : Int) := by omega
        have htoInt : (((k : Int).toNat : Nat) : Int) = (k : Int) :=
          Int.toNat_of_nonneg hnonneg
        have hto : ((k : Int).toNat) = k := by exact_mod_cast htoInt
        simp only [hto]
        have hget : xs[k]? = some (xs[k]'hklt) :=
          List.getElem?_eq_getElem hklt
        rw [hget]
        dsimp only
        have hidx : ((k : Int) + 1) = ((k + 1 : Nat) : Int) := by
          omega
        rw [hidx]
        have hrec := ih xs (k + 1) (by omega)
        rw [hrec.1]
        constructor
        · rw [List.drop_eq_getElem_cons hklt, List.take_succ_cons]
        · rw [hrec.2]
          have hnat : k + (n + 1) = k + 1 + n := by omega
          exact_mod_cast hnat.symm
  have hfull := hgen items.length items 0 (by omega)
  constructor
  · simpa [enumArrayIterator, enumArrayInit] using hfull.1
  · simpa [enumArrayIterator, enumArrayInit] using hfull.2

theorem enumMapGet_cons_spec {T : Type} (f : EnumField T)
    (fs : List (EnumField T)) (key : Int) :
    (enumMapInit (f :: fs)).entries = f :: fs ∧
    (f.key = key → enumMapGet (f :: fs) key = some f.value) ∧
    (f.key ≠ key → enumMapGet (f :: fs) key = enumMapGet fs key) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro h
    simp [enumMapGet, h]
  · intro h
    simp [enumMapGet, h]

theorem enumMapGet_first_duplicate {T : Type} (k : Int) (v1 v2 : T)
    (rest : List (EnumField T)) :
    enumMapGet (EnumField.mk k v1 :: EnumField.mk k v2 :: rest) k = some v1 := by
  simp [enumMapGet]

theorem boundedMultiset_init_get_first (keys counts : List Int) :
    (boundedMultisetInit keys counts).keys = keys ∧
    (boundedMultisetInit keys counts).counts = counts ∧
    (∀ (k c : Int) (ks cs : List Int),
      boundedMultisetGet (k :: ks) (c :: cs) k = c) ∧
    (∀ (k c1 c2 : Int) (ks cs : List Int),
      boundedMultisetGet (k :: k :: ks) (c1 :: c2 :: cs) k = c1) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · intro k c ks cs
    simp [boundedMultisetGet]
  · intro k c1 c2 ks cs
    simp [boundedMultisetGet]


/-! ## ziguniapi — Unicode scalar/surrogate contracts -/

def uniIsHigh (u : Int) : Bool := decide (55296 ≤ u ∧ u ≤ 56319)
def uniIsLow (u : Int) : Bool := decide (56320 ≤ u ∧ u ≤ 57343)
def uniIsSurrogate (u : Int) : Bool := decide (55296 ≤ u ∧ u ≤ 57343)

def uniUtf16SeqLen (u : Int) : Int :=
  if uniIsHigh u = true then 2 else 1

def uniUtf8ByteSeqLen (byte : Nat) : Nat :=
  let b := byte &&& 255
  if b < 128 then 1
  else if (b &&& 224) = 192 then 2
  else if (b &&& 240) = 224 then 3
  else if (b &&& 248) = 240 then 4
  else 1

/-- Range-based reference classifier for the UTF-8 leading byte (valid on
    0..255), used to state the exact table of `uniUtf8ByteSeqLen`. -/
def uniUtf8Expected (b : Nat) : Nat :=
  if b < 128 then 1
  else if b < 192 then 1
  else if b < 224 then 2
  else if b < 240 then 3
  else if b < 248 then 4
  else 1

/-- Model of `utf8_is_valid_scalar` (delegated by
    `ziguniapi_utf8_valid_codepoint`), mirroring `stdlib/core/text/utf8.x`. -/
def uniValidScalar (code : Int) : Bool :=
  if code < 0 ∨ 1114111 < code then false
  else if 55296 ≤ code ∧ code ≤ 57343 then false
  else true

/-- Model of `utf8_encoded_length` (delegated by
    `ziguniapi_utf8_codepoint_sequence_length`). -/
def uniUtf8EncodedLength (code : Int) : Int :=
  if code < 128 then 1
  else if code < 2048 then 2
  else if code < 65536 then 3
  else 4

/-- Model of `utf8_utf16_decode_pair` (delegated by
    `ziguniapi_utf16_decode_surrogate_pair`). -/
def uniUtf16DecodePair (high low : Int) : XRes Int :=
  if ¬ (55296 ≤ high ∧ high ≤ 56319) then
    XRes.err (S "utf8.utf16_decode_pair: first unit is not a high surrogate")
  else if ¬ (56320 ≤ low ∧ low ≤ 57343) then
    XRes.err (S "utf8.utf16_decode_pair: second unit is not a low surrogate")
  else
    XRes.ok (65536 + ((high - 55296) <<< 10) + (low - 56320))

theorem uniapiSurrogate_iff (u : Int) :
    uniIsSurrogate u = true ↔
      uniIsHigh u = true ∨ uniIsLow u = true := by
  unfold uniIsSurrogate uniIsHigh uniIsLow
  simp only [decide_eq_true_eq]
  constructor
  · intro h
    by_cases hh : 55296 ≤ u ∧ u ≤ 56319
    · exact Or.inl hh
    · exact Or.inr (by omega)
  · intro h
    rcases h with h | h <;> omega

theorem uniapiSeqLen_iff (u : Int) :
    (uniUtf16SeqLen u = 2 ↔ uniIsHigh u = true) ∧
    (uniUtf16SeqLen u = 1 ↔ uniIsHigh u = false) := by
  by_cases h : uniIsHigh u = true
  · simp [uniUtf16SeqLen, h]
  · have hf : uniIsHigh u = false := by
      cases hv : uniIsHigh u with
      | false => rfl
      | true => exact absurd hv h
    simp [uniUtf16SeqLen, hf]

theorem uniapiUtf8ByteSeqLen_eq_expected (byte : Nat) (hb : byte < 256) :
    uniUtf8ByteSeqLen byte = uniUtf8Expected byte := by
  have hall : (List.range 256).all
      (fun b => uniUtf8ByteSeqLen b == uniUtf8Expected b) = true := by decide
  have hmem : byte ∈ List.range 256 := List.mem_range.mpr hb
  have h := (List.all_eq_true.mp hall) byte hmem
  simpa using h

theorem uniapiValidScalar_iff (code : Int) :
    uniValidScalar code = true ↔
      0 ≤ code ∧ code ≤ 1114111 ∧ ¬ (55296 ≤ code ∧ code ≤ 57343) := by
  unfold uniValidScalar
  by_cases hrange : code < 0 ∨ 1114111 < code
  · rw [ite_eq_left hrange]
    simp only [Bool.false_eq_true, false_iff]
    omega
  · rw [ite_eq_right hrange]
    by_cases hsur : 55296 ≤ code ∧ code ≤ 57343
    · rw [ite_eq_left hsur]
      simp only [Bool.false_eq_true, false_iff]
      intro h
      exact absurd hsur h.2.2
    · rw [ite_eq_right hsur]
      simp only [true_iff]
      omega

theorem uniapiUtf16DecodePair_spec (high low : Int) :
    (¬ (55296 ≤ high ∧ high ≤ 56319) →
      uniUtf16DecodePair high low =
        XRes.err (S "utf8.utf16_decode_pair: first unit is not a high surrogate")) ∧
    (55296 ≤ high ∧ high ≤ 56319 → ¬ (56320 ≤ low ∧ low ≤ 57343) →
      uniUtf16DecodePair high low =
        XRes.err (S "utf8.utf16_decode_pair: second unit is not a low surrogate")) ∧
    (55296 ≤ high ∧ high ≤ 56319 → 56320 ≤ low ∧ low ≤ 57343 →
      uniUtf16DecodePair high low =
        XRes.ok (65536 + ((high - 55296) <<< 10) + (low - 56320))) := by
  unfold uniUtf16DecodePair
  constructor
  · intro h
    rw [ite_eq_left h]
  constructor
  · intro hh hl
    have hnotneg : ¬ ¬ (55296 ≤ high ∧ high ≤ 56319) := fun h => h hh
    rw [ite_eq_right hnotneg, ite_eq_left hl]
  · intro hh hl
    have hnotneg : ¬ ¬ (55296 ≤ high ∧ high ≤ 56319) := fun h => h hh
    have hnotlow : ¬ ¬ (56320 ≤ low ∧ low ≤ 57343) := fun h => h hl
    rw [ite_eq_right hnotneg, ite_eq_right hnotlow]

theorem uniapiUtf8EncodedLength_spec (code : Int) :
    (code < 128 → uniUtf8EncodedLength code = 1) ∧
    (128 ≤ code → code < 2048 → uniUtf8EncodedLength code = 2) ∧
    (2048 ≤ code → code < 65536 → uniUtf8EncodedLength code = 3) ∧
    (65536 ≤ code → uniUtf8EncodedLength code = 4) := by
  unfold uniUtf8EncodedLength
  constructor
  · intro h; rw [ite_eq_left h]
  constructor
  · intro h0 h1
    have hn0 : ¬ code < 128 := by omega
    rw [ite_eq_right hn0, ite_eq_left h1]
  constructor
  · intro h0 h1
    have hn0 : ¬ code < 128 := by omega
    have hn1 : ¬ code < 2048 := by omega
    rw [ite_eq_right hn0, ite_eq_right hn1, ite_eq_left h1]
  · intro h0
    have hn0 : ¬ code < 128 := by omega
    have hn1 : ¬ code < 2048 := by omega
    have hn2 : ¬ code < 65536 := by omega
    rw [ite_eq_right hn0, ite_eq_right hn1, ite_eq_right hn2]

/-! ## ziglang — endianness, calling conventions and type descriptors -/

inductive LangEndian where
  | big | little
  deriving DecidableEq

def langEndianNative : Str := S "little"
def langEndianForeign : Str := S "big"

def langEndianTag : LangEndian → Str
  | .big => langEndianForeign
  | .little => langEndianNative

structure LangCallingConvention where
  tag : Str
  incoming_stack_alignment : Int
  deriving DecidableEq

def langCallingConvention (tag : Str) : LangCallingConvention :=
  ⟨tag, 0⟩

def langCallingConventionWithStackAlign (cc : LangCallingConvention)
    (alignment : Int) : LangCallingConvention :=
  ⟨cc.tag, alignment⟩

def langCallingConventionEql (a b : LangCallingConvention) : Bool :=
  decide (a.tag = b.tag ∧
    a.incoming_stack_alignment = b.incoming_stack_alignment)

structure LangSourceLocation where
  file : Str
  line : Int
  column : Int

def langSourceLocation (file : Str) (line column : Int) : LangSourceLocation :=
  ⟨file, line, column⟩

structure LangType where
  tag : Str
  deriving DecidableEq

structure LangTypeArray where
  elem : LangType
  len : Int
  sentinel : Option Str

structure LangTypePointer where
  size : Str
  sentinel : Option Str
  alignment : Int
  address_space : Str
  attributes : Str

structure LangTypeOptional where
  child : LangType

structure LangTypeVector where
  len : Int
  child : LangType

structure LangTypeErrorUnion where
  payload : LangType
  error_set : LangType

structure LangTypeInt where
  signedness : Str
  bits : Int

structure LangTypeFloat where
  bits : Int

def langTypeTag : LangType := ⟨S "type"⟩
def langTypeVoid : LangType := ⟨S "void"⟩
def langTypeBool : LangType := ⟨S "bool"⟩

theorem langEndian_constants :
    langEndianNative = S "little" ∧ langEndianForeign = S "big" ∧
    langEndianTag .little = langEndianNative ∧
    langEndianTag .big = langEndianForeign ∧
    langEndianNative ≠ langEndianForeign := by
  decide

theorem langSourceLocation_fields (file : Str) (line column : Int) :
    (langSourceLocation file line column).file = file ∧
    (langSourceLocation file line column).line = line ∧
    (langSourceLocation file line column).column = column := by
  simp [langSourceLocation]

theorem langCallingConvention_spec (tag : Str) (cc : LangCallingConvention)
    (alignment : Int) :
    (langCallingConvention tag).tag = tag ∧
    (langCallingConvention tag).incoming_stack_alignment = 0 ∧
    (langCallingConventionWithStackAlign cc alignment).tag = cc.tag ∧
    (langCallingConventionWithStackAlign cc alignment).incoming_stack_alignment =
      alignment ∧
    langCallingConventionWithStackAlign
        (langCallingConventionWithStackAlign cc alignment) 0 =
      langCallingConventionWithStackAlign cc 0 ∧
    langCallingConventionEql (langCallingConvention tag)
        (langCallingConvention tag) = true ∧
    langCallingConventionEql (langCallingConventionWithStackAlign cc alignment)
        (langCallingConventionWithStackAlign cc alignment) = true := by
  simp [langCallingConvention, langCallingConventionWithStackAlign,
    langCallingConventionEql]

theorem langTypeTags_and_records (elem child payload errSet : LangType)
    (len : Int) (sentinel : Option Str) :
    langTypeTag.tag = S "type" ∧ langTypeVoid.tag = S "void" ∧
    langTypeBool.tag = S "bool" ∧ langTypeTag ≠ langTypeVoid ∧
    langTypeTag ≠ langTypeBool ∧ langTypeVoid ≠ langTypeBool ∧
    (LangTypeArray.mk elem len sentinel).elem = elem ∧
    (LangTypeArray.mk elem len sentinel).len = len ∧
    (LangTypeArray.mk elem len sentinel).sentinel = sentinel ∧
    (LangTypeOptional.mk child).child = child ∧
    (LangTypeVector.mk len child).len = len ∧
    (LangTypeVector.mk len child).child = child ∧
    (LangTypeErrorUnion.mk payload errSet).payload = payload ∧
    (LangTypeErrorUnion.mk payload errSet).error_set = errSet := by
  simp [langTypeTag, langTypeVoid, langTypeBool]
  decide


/-! ## zigcompressapi — trailing-root trimming, zip64 thresholds, byte reads -/

def dropWhileCut (cutset : Str) : Str → Str
  | [] => []
  | c :: rest =>
      if c ∈ cutset then dropWhileCut cutset rest else c :: rest

def trimEndSet (cutset : Str) (s : Str) : Str :=
  (dropWhileCut cutset s.reverse).reverse

def compTarSetRoot (root : Str) : Str := trimEndSet [47, 92] root

def compZipNeedZip64 (entries size : Int) : Bool :=
  decide (entries ≥ 65535 ∨ size ≥ 4294967295)

def compByte (data : Bytes) (index : Int) : Nat :=
  (atI data index).getD 0

theorem compTarSetRoot_spec (root : Str) :
    (∃ suffix : Str,
      root = compTarSetRoot root ++ suffix ∧
      (∀ c ∈ suffix, c = 47 ∨ c = 92) ∧
      (compTarSetRoot root = [] ∨
        ∃ pre last, compTarSetRoot root = pre ++ [last] ∧
          last ≠ 47 ∧ last ≠ 92)) ∧
    compTarSetRoot (compTarSetRoot root) = compTarSetRoot root := by
  have hdropDecomp : ∀ (cutset xs : Str),
      ∃ pre : Str, xs = pre ++ dropWhileCut cutset xs ∧
        ∀ c ∈ pre, c ∈ cutset := by
    intro cutset xs
    induction xs with
    | nil => exact ⟨[], rfl, by simp⟩
    | cons c rest ih =>
        unfold dropWhileCut
        by_cases hc : c ∈ cutset
        · rw [ite_eq_left hc]
          rcases ih with ⟨pre, hrest, hpre⟩
          refine ⟨c :: pre, ?_, ?_⟩
          · rw [List.cons_append, ← hrest]
          · intro x hx
            rw [List.mem_cons] at hx
            rcases hx with rfl | hx
            · exact hc
            · exact hpre x hx
        · rw [ite_eq_right hc]
          exact ⟨[], rfl, by simp⟩
  have hdropHead : ∀ (cutset : Str) (xs : Str) (a : Nat) (t : Str),
      dropWhileCut cutset xs = a :: t → a ∉ cutset := by
    intro cutset xs
    induction xs with
    | nil =>
        intro a t h
        simp [dropWhileCut] at h
    | cons c rest ih =>
        intro a t h
        unfold dropWhileCut at h
        by_cases hc : c ∈ cutset
        · rw [ite_eq_left hc] at h
          exact ih a t h
        · rw [ite_eq_right hc] at h
          injection h with hhead
          subst hhead
          exact hc
  have hdropIdem : ∀ (cutset : Str) (xs : Str),
      dropWhileCut cutset (dropWhileCut cutset xs) =
        dropWhileCut cutset xs := by
    intro cutset xs
    induction xs with
    | nil => rfl
    | cons c rest ih =>
        have hstep : dropWhileCut cutset (c :: rest) =
            if c ∈ cutset then dropWhileCut cutset rest else c :: rest := rfl
        by_cases hc : c ∈ cutset
        · have hxs : dropWhileCut cutset (c :: rest) =
              dropWhileCut cutset rest := by
            rw [hstep, ite_eq_left hc]
          rw [hxs]
          simpa only [hxs] using ih
        · have hxs : dropWhileCut cutset (c :: rest) = c :: rest := by
            rw [hstep, ite_eq_right hc]
          rw [hxs]
          exact hxs
  have htrimIdem : ∀ (cutset s : Str),
      trimEndSet cutset (trimEndSet cutset s) = trimEndSet cutset s := by
    intro cutset s
    unfold trimEndSet
    simp only [List.reverse_reverse]
    rw [hdropIdem]
  constructor
  · let cutset : Str := [47, 92]
    let dr := dropWhileCut cutset root.reverse
    have hdec := hdropDecomp cutset root.reverse
    rcases hdec with ⟨pre, hpreEq, hpreMem⟩
    have hroot : root = dr.reverse ++ pre.reverse := by
      have hrev := congrArg List.reverse hpreEq
      simpa [List.reverse_append, dr] using hrev
    have htrim : compTarSetRoot root = dr.reverse := rfl
    refine ⟨pre.reverse, ?_, ?_, ?_⟩
    · rw [htrim, hroot]
    · intro c hc
      have hmem : c ∈ pre := by simpa using hc
      have := hpreMem c hmem
      simpa [cutset] using this
    · by_cases hdr : dr = []
      · left
        rw [htrim, hdr]
        rfl
      · right
        cases hdr' : dr with
        | nil => exact absurd hdr' hdr
        | cons a t =>
            have haNot : a ∉ cutset := hdropHead cutset root.reverse a t hdr'
            refine ⟨t.reverse, a, ?_, ?_, ?_⟩
            · rw [htrim, hdr', List.reverse_cons]
            · intro h; subst h; exact haNot (by simp [cutset])
            · intro h; subst h; exact haNot (by simp [cutset])
  · exact htrimIdem [47, 92] root

theorem compZipNeedZip64_iff (entries size : Int) :
    compZipNeedZip64 entries size = true ↔
      entries ≥ 65535 ∨ size ≥ 4294967295 := by
  unfold compZipNeedZip64
  simp only [decide_eq_true_eq]

theorem compByte_spec (data : Bytes) (index : Int) :
    (index < 0 ∨ (data.length : Int) ≤ index → compByte data index = 0) ∧
    (0 ≤ index → index < (data.length : Int) →
      compByte data index = data.getD index.toNat 0) := by
  constructor
  · intro h
    unfold compByte atI
    by_cases hneg : index < 0
    · rw [ite_eq_left hneg]
      rfl
    · have hle : data.length ≤ index.toNat := by
        have hto : (index.toNat : Int) = index :=
          Int.toNat_of_nonneg (by omega)
        omega
      rw [ite_eq_right hneg]
      rw [List.getElem?_eq_none hle]
      rfl
  · intro h0 h1
    unfold compByte atI
    have hnot : ¬ index < 0 := by omega
    rw [ite_eq_right hnot]
    rfl

/-! ## ziguefiapi — UEFI time conversion, memory types and EDID slices -/

def uefiLeapYear (year : Int) : Bool :=
  if year % 4 ≠ 0 then false
  else if year % 100 ≠ 0 then true
  else year % 400 = 0

def uefiDaysInMonth (year month : Int) : Int :=
  if month = 2 then (if uefiLeapYear year then 29 else 28)
  else if month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11 then 30
  else 31

def uefiSumYearsAux : Nat → Int → Int
  | 0, _ => 0
  | n + 1, y =>
      (365 + (if uefiLeapYear y then 1 else 0)) + uefiSumYearsAux n (y + 1)

def uefiDaysFrom1970 (year : Int) : Int :=
  if year ≤ 1970 then 0 else uefiSumYearsAux (year - 1970).toNat 1970

def uefiSumMonthsAux : Nat → Int → Int → Int → Int
  | 0, _, _, acc => acc
  | n + 1, year, m, acc =>
      uefiSumMonthsAux n year (m + 1) (acc + uefiDaysInMonth year m)

def uefiDaysBeforeMonth (year month : Int) : Int :=
  if month ≤ 1 then 0 else uefiSumMonthsAux (month - 1).toNat year 1 0

def uefiTimeToEpoch (year month day hour minute second : Int)
    (nanosecond : Int := 0) : Int :=
  let days := uefiDaysFrom1970 year + uefiDaysBeforeMonth year month + day - 1
  let seconds := days * 86400 + hour * 3600 + minute * 60 + second
  seconds * 1000000000 + nanosecond

def uefiMemoryTypeToOem (memoryType : Int) : Option Int :=
  if memoryType < 1879048192 ∨ 2147483647 < memoryType then none
  else some (memoryType - 1879048192)

def uefiMemoryTypeToVendor (memoryType : Int) : Option Int :=
  if memoryType < 2147483648 ∨ 4294967295 < memoryType then none
  else some (memoryType - 2147483648)

def uefiMemoryTypeNames : List Str :=
  [ S "reserved_memory_type", S "loader_code", S "loader_data",
    S "boot_services_code", S "boot_services_data",
    S "runtime_services_code", S "runtime_services_data",
    S "conventional_memory", S "unusable_memory",
    S "acpi_reclaim_memory", S "acpi_memory_nvs",
    S "memory_mapped_io", S "memory_mapped_io_port_space",
    S "pal_code", S "persistent_memory", S "unaccepted_memory",
    S "max_memory_type" ]

/-- Model of `ziguefiapi_memory_type_format` with the base-16 formatter
    supplied as a parameter boundary (`format.integer(value, 16)`). -/
def uefiMemoryTypeFormatWith (hex : Int → Str) (memoryType : Int) : Str :=
  match uefiMemoryTypeToOem memoryType with
  | some value => S "OEM(" ++ hex value ++ S ")"
  | none =>
      match uefiMemoryTypeToVendor memoryType with
      | some value => S "Vendor(" ++ hex value ++ S ")"
      | none =>
          if 0 ≤ memoryType ∧
              memoryType < (uefiMemoryTypeNames.length : Int) then
            (uefiMemoryTypeNames[memoryType.toNat]?).getD []
          else S "INVALID(" ++ hex memoryType ++ S ")"

def uefiEdidGet (data : Bytes) (offset length : Int) : XRes Bytes :=
  if offset < 0 ∨ length < 0 ∨ (data.length : Int) < offset + length then
    XRes.err (S "EDID override buffer too small")
  else if length < 128 then
    XRes.err (S "EDID block must be at least 128 bytes")
  else
    XRes.ok (sliceNat data offset.toNat (offset + length).toNat)

theorem uefiTimeToEpoch_spec :
    uefiTimeToEpoch 1970 1 1 0 0 0 0 = 0 ∧
    uefiTimeToEpoch 1970 1 2 0 0 0 0 = 86400000000000 ∧
    uefiTimeToEpoch 2024 3 1 0 0 0 0 - uefiTimeToEpoch 2024 2 29 0 0 0 0 =
      86400000000000 ∧
    uefiTimeToEpoch 2023 3 1 0 0 0 0 - uefiTimeToEpoch 2023 2 28 0 0 0 0 =
      86400000000000 ∧
    (∀ (year month day hour minute second n1 n2 : Int),
      uefiTimeToEpoch year month day hour minute second (n1 + n2) =
        uefiTimeToEpoch year month day hour minute second n1 + n2) := by
  refine ⟨by decide, by decide, by decide, by decide, ?_⟩
  intro year month day hour minute second n1 n2
  unfold uefiTimeToEpoch
  dsimp only
  omega

theorem uefiMemoryTypeFormat_oem_vendor (hex : Int → Str) (memoryType : Int) :
    (1879048192 ≤ memoryType → memoryType ≤ 2147483647 →
      uefiMemoryTypeFormatWith hex memoryType =
        S "OEM(" ++ hex (memoryType - 1879048192) ++ S ")") ∧
    (2147483648 ≤ memoryType → memoryType ≤ 4294967295 →
      uefiMemoryTypeFormatWith hex memoryType =
        S "Vendor(" ++ hex (memoryType - 2147483648) ++ S ")") := by
  constructor
  · intro h0 h1
    unfold uefiMemoryTypeFormatWith uefiMemoryTypeToOem
    have hoem : ¬ (memoryType < 1879048192 ∨
        2147483647 < memoryType) := by omega
    rw [ite_eq_right hoem]
  · intro h0 h1
    have hoem : memoryType < 1879048192 ∨ 2147483647 < memoryType := by omega
    unfold uefiMemoryTypeFormatWith uefiMemoryTypeToOem
    rw [ite_eq_left hoem]
    unfold uefiMemoryTypeToVendor
    have hven : ¬ (memoryType < 2147483648 ∨
        4294967295 < memoryType) := by omega
    rw [ite_eq_right hven]

theorem uefiMemoryTypeFormat_table_invalid (hex : Int → Str) :
    uefiMemoryTypeFormatWith hex 0 = S "reserved_memory_type" ∧
    uefiMemoryTypeFormatWith hex 7 = S "conventional_memory" ∧
    uefiMemoryTypeFormatWith hex 16 = S "max_memory_type" ∧
    uefiMemoryTypeFormatWith hex 17 = S "INVALID(" ++ hex 17 ++ S ")" ∧
    uefiMemoryTypeFormatWith hex (-1) = S "INVALID(" ++ hex (-1) ++ S ")" := by
  simp [uefiMemoryTypeFormatWith, uefiMemoryTypeToOem,
    uefiMemoryTypeToVendor, uefiMemoryTypeNames]

theorem uefiEdidGet_spec (data : Bytes) (offset length : Int) :
    (offset < 0 ∨ length < 0 ∨ (data.length : Int) < offset + length →
      uefiEdidGet data offset length =
        XRes.err (S "EDID override buffer too small")) ∧
    (¬ (offset < 0 ∨ length < 0 ∨ (data.length : Int) < offset + length) →
      length < 128 →
      uefiEdidGet data offset length =
        XRes.err (S "EDID block must be at least 128 bytes")) ∧
    (0 ≤ offset → 128 ≤ length → offset + length ≤ (data.length : Int) →
      uefiEdidGet data offset length =
        XRes.ok (sliceNat data offset.toNat (offset + length).toNat)) := by
  unfold uefiEdidGet
  constructor
  · intro h
    rw [ite_eq_left h]
  constructor
  · intro hnot hlen
    rw [ite_eq_right hnot, ite_eq_left hlen]
  · intro h0 hlen hbound
    have hnot : ¬ (offset < 0 ∨ length < 0 ∨
        (data.length : Int) < offset + length) := by omega
    have hn128 : ¬ length < 128 := by omega
    rw [ite_eq_right hnot, ite_eq_right hn128]

end XDesign.Stdlib.CompatZigMoreC
