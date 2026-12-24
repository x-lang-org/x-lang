/-
  XDesign.Stdlib.CompatGoMoreE
  ----------------------------
  Lean 4 models and machine-checked pure contracts for uncovered helper
  subsets of the Go compatibility modules under `stdlib/ext/compat-go/`
  and `stdlib/ext/system/`:

  * `goruntime.x` - profile state lifecycle, record weight clamps, frame
                    cursor laws, function file/line fallback, pprof
                    protobuf uint/bytes/packed framing, duration/period;
  * `gowinnet.x`  - service port byte swap, WSA resolution fallback code,
                    string-list cap and IP-list guard/fuel bounds;
  * `goconstant.x` - imaginary constructor fields/text, shift dispatch and
                    float64/float32 conversion error classification;
  * `gotoken.x`   - binary search over line tables/line infos, MergeLine
                    removal contract, FileSet file interval lookup;
  * `gosym.x`     - empty locals/params, function-object search and
                    FuncForSym/SymForFunc lookup contracts;
  * `gofmtx.x`    - ConvertToken dispatch, Sscanf token conversion laws and
                    append-text helper;
  * `golog.x`     - signed zero-padding of `golog_padded`;
  * `gobytesx.x`  - reader size relation and alias wrappers;
  * `gorand.x`    - exponential draw zero/negative-log branch;
  * `gowinffi.x`  - API error default/last-error classification, library
                    cache aliases and lazy proc resolution, raw-call arity
                    bucket dispatch;
  * `gosyswin.x`  - SetFileTime option-pointer selection, DuplicateHandle
                    inherit flag mapping, DeviceIoControl output guard;
  * `gosyswin2.x` - lookup/profile/token retry policies, TranslateAccountName
                    init_size ignore, token-user layout and error defaults.

  Earlier coverage in `StdlibCompatGo2`, `StdlibCompatPure`,
  `StdlibCompatGoMoreC`, `StdlibCompatGoMoreD`, `StdlibPlatformNetSync` and
  `StdlibExtMop` was inspected and is complemented rather than repeated.
  Strings/bytes are modelled as `List Nat` of code points/bytes; FFI calls,
  native memory, handles and runtime primitives are abstracted and listed
  as gaps in `formal/ProofLedgerCompatGoMoreE.lean`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`/`split_ifs`.
-/
import Init

namespace XDesign.Stdlib.CompatGoMoreE

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-! ## `goruntime.x` — profile state, frames, pprof framing -/

namespace GoRuntimeMore

structure GProfile where
  active : Bool
  startWall : Int
  startCpu : Int
  lastCpu : Int
  lastWall : Int
  cpuW : List Int
  wallW : List Int
  deriving DecidableEq, Repr

def gStateBegin (wall cpu : Int) : GProfile :=
  { active := true, startWall := wall, startCpu := cpu,
    lastCpu := cpu, lastWall := wall, cpuW := [], wallW := [] }

def gStateAddSample (s : GProfile) (cw ww cu wu : Int) : GProfile :=
  { active := s.active, startWall := s.startWall, startCpu := s.startCpu,
    lastCpu := cu, lastWall := wu, cpuW := s.cpuW ++ [cw],
    wallW := s.wallW ++ [ww] }

def gStateFinish (s : GProfile) : GProfile :=
  { active := false, startWall := s.startWall, startCpu := s.startCpu,
    lastCpu := s.lastCpu, lastWall := s.lastWall, cpuW := [], wallW := [] }

theorem goruntime_state_contract (wall cpu cw ww cu wu : Int) (s : GProfile) :
    let s0 := gStateBegin wall cpu
    s0.active = true ∧ s0.startWall = wall ∧ s0.startCpu = cpu ∧
      s0.lastCpu = cpu ∧ s0.lastWall = wall ∧
      s0.cpuW = [] ∧ s0.wallW = [] ∧
    (gStateAddSample s cw ww cu wu).active = s.active ∧
      (gStateAddSample s cw ww cu wu).startWall = s.startWall ∧
      (gStateAddSample s cw ww cu wu).startCpu = s.startCpu ∧
      (gStateAddSample s cw ww cu wu).lastCpu = cu ∧
      (gStateAddSample s cw ww cu wu).lastWall = wu ∧
      (gStateAddSample s cw ww cu wu).cpuW = s.cpuW ++ [cw] ∧
      (gStateAddSample s cw ww cu wu).wallW = s.wallW ++ [ww] ∧
    (gStateFinish (gStateAddSample s cw ww cu wu)).active = false ∧
      (gStateFinish (gStateAddSample s cw ww cu wu)).cpuW = [] ∧
      (gStateFinish (gStateAddSample s cw ww cu wu)).wallW = [] ∧
      (gStateFinish (gStateAddSample s cw ww cu wu)).startWall = s.startWall ∧
      (gStateFinish (gStateAddSample s cw ww cu wu)).lastCpu = cu ∧
      (gStateFinish (gStateAddSample s cw ww cu wu)).lastWall = wu := by
  simp [gStateBegin, gStateAddSample, gStateFinish]

/-- CPU sample weight clamp: negative elapsed becomes 0. -/
def gCpuWeight (last cpuNow : Int) : Int :=
  let d := cpuNow - last
  if d < 0 then 0 else d

/-- Wall sample weight clamp: nonpositive elapsed becomes 1. -/
def gWallWeight (last wallNow : Int) : Int :=
  let d := wallNow - last
  if d <= 0 then 1 else d

theorem goruntime_record_weight_clamps (last cpuNow wallLast wallNow : Int) :
    0 ≤ gCpuWeight last cpuNow ∧
    1 ≤ gWallWeight wallLast wallNow ∧
    gCpuWeight 100 250 = 150 ∧
    gCpuWeight 250 100 = 0 ∧
    gWallWeight 100 100 = 1 ∧
    gWallWeight 100 90 = 1 ∧
    gWallWeight 100 101 = 1 := by
  unfold gCpuWeight gWallWeight
  have h1 : 0 ≤ (if cpuNow - last < 0 then (0 : Int) else cpuNow - last) := by
    by_cases h : cpuNow - last < 0
    · rw [ite_eq_left h]; decide
    · rw [ite_eq_right h]; omega
  have h2 : 1 ≤ (if wallNow - wallLast ≤ 0 then (1 : Int) else wallNow - wallLast) := by
    by_cases h : wallNow - wallLast ≤ 0
    · rw [ite_eq_left h]; decide
    · rw [ite_eq_right h]; omega
  refine ⟨h1, h2, by decide, by decide, by decide, by decide, by decide⟩

/-- Fuel-free cursor step model for `goruntime_frames_next`. -/
def gFramesNext (pcs : List Int) (cursor : Int) : Option (Int × Int) :=
  if cursor < 0 ∨ (pcs.length : Int) ≤ cursor then none
  else some (pcs.getD cursor.toNat 0, cursor + 1)

theorem goruntime_frames_next_laws (pcs : List Int) (cursor : Int) :
    (gFramesNext pcs cursor = none ↔ cursor < 0 ∨ (pcs.length : Int) ≤ cursor) ∧
    (0 ≤ cursor → cursor < (pcs.length : Int) →
      gFramesNext pcs cursor = some (pcs.getD cursor.toNat 0, cursor + 1)) ∧
    gFramesNext [10, 20] 0 = some (10, 1) ∧
    gFramesNext [10, 20] 1 = some (20, 2) ∧
    gFramesNext [10, 20] 2 = none ∧
    gFramesNext [10, 20] (-1) = none := by
  have hiff : gFramesNext pcs cursor = none ↔
      cursor < 0 ∨ (pcs.length : Int) ≤ cursor := by
    unfold gFramesNext
    by_cases h : cursor < 0 ∨ (pcs.length : Int) ≤ cursor
    · rw [ite_eq_left h]
      constructor
      · intro _; exact h
      · intro _; rfl
    · rw [ite_eq_right h]
      constructor
      · intro hnone; exact nomatch hnone
      · intro hh; exact absurd hh h
  have hstep : 0 ≤ cursor → cursor < (pcs.length : Int) →
      gFramesNext pcs cursor = some (pcs.getD cursor.toNat 0, cursor + 1) := by
    intro h0 h1
    unfold gFramesNext
    have hnot : ¬ (cursor < 0 ∨ (pcs.length : Int) ≤ cursor) := by omega
    rw [ite_eq_right hnot]
  exact ⟨hiff, hstep, by decide, by decide, by decide, by decide⟩

/-- `goruntime_func_file_line` symbol-info fallback selection. -/
def gFuncFileLine (fbFile : List Nat) (fbLine : Int) (pc : Int)
    (infoFile : List Nat) (infoLine : Int) : List Nat × Int :=
  if pc ≠ 0 ∧ 0 < infoFile.length then (infoFile, infoLine)
  else (fbFile, fbLine)

theorem goruntime_func_file_line_contract (fbFile : List Nat) (fbLine : Int)
    (pc : Int) (infoFile : List Nat) (infoLine : Int) :
    gFuncFileLine fbFile fbLine 0 infoFile infoLine = (fbFile, fbLine) ∧
    gFuncFileLine fbFile fbLine pc [] infoLine = (fbFile, fbLine) ∧
    (pc ≠ 0 → 0 < infoFile.length →
      gFuncFileLine fbFile fbLine pc infoFile infoLine = (infoFile, infoLine)) := by
  refine ⟨?_, ?_, ?_⟩
  · unfold gFuncFileLine
    have h : ¬ ((0 : Int) ≠ 0 ∧ 0 < infoFile.length) := by
      intro hh; exact hh.1 rfl
    rw [ite_eq_right h]
  · unfold gFuncFileLine
    have h : ¬ (pc ≠ 0 ∧ 0 < ([] : List Nat).length) := by
      intro hh; exact absurd hh.2 (by decide)
    rw [ite_eq_right h]
  · intro hpc hlen
    unfold gFuncFileLine
    rw [ite_eq_left ⟨hpc, hlen⟩]

/-- Bounded protobuf varint model (same wire layout as `goruntime_pb_varint`). -/
def pbVarintAux (fuel v : Nat) : List Nat :=
  match fuel with
  | 0 => [v % 128]
  | k + 1 =>
      if v < 128 then [v]
      else ((v % 128) + 128) :: pbVarintAux k (v / 128)

def pbVarintE (v : Nat) : List Nat := pbVarintAux v v

def pbUintE (field value : Nat) : List Nat :=
  pbVarintE (field * 8) ++ pbVarintE value

def pbBytesE (field : Nat) (data : List Nat) : List Nat :=
  pbVarintE (field * 8 + 2) ++ pbVarintE data.length ++ data

theorem goruntime_pb_uint_bytes_layout (field value : Nat) (data : List Nat) :
    pbUintE field value = pbVarintE (field * 8) ++ pbVarintE value ∧
    pbBytesE field data =
      pbVarintE (field * 8 + 2) ++ pbVarintE data.length ++ data ∧
    (pbBytesE field data).length =
      (pbVarintE (field * 8 + 2)).length +
        (pbVarintE data.length).length + data.length ∧
    pbUintE 1 0 = [8, 0] ∧
    pbUintE 3 300 = [24, 172, 2] ∧
    pbBytesE 1 [5, 6] = [10, 2, 5, 6] := by
  refine ⟨rfl, rfl, ?_, by decide, by decide, by decide⟩
  simp only [pbBytesE, List.length_append]

def pbConcatVarints : List Nat → List Nat
  | [] => []
  | v :: vs => pbVarintE v ++ pbConcatVarints vs

def pbPackedE (field : Nat) (values : List Nat) : List Nat :=
  pbBytesE field (pbConcatVarints values)

theorem goruntime_pb_packed_layout (field : Nat) (values : List Nat) :
    pbPackedE field values =
      pbVarintE (field * 8 + 2) ++
        pbVarintE (pbConcatVarints values).length ++ pbConcatVarints values ∧
    pbConcatVarints [] = [] ∧
    pbConcatVarints [1, 2, 128] = [1, 2, 128, 1] ∧
    pbPackedE 1 [1, 2] = [10, 2, 1, 2] ∧
    (pbPackedE field values).drop
        ((pbVarintE (field * 8 + 2)).length +
          (pbVarintE (pbConcatVarints values).length).length) =
      pbConcatVarints values := by
  refine ⟨rfl, rfl, by decide, by decide, ?_⟩
  simp [pbPackedE, pbBytesE]

/-- Duration fallback used by `goruntime_cpu_profile_stop`. -/
def gDurationNs (wall cpu sampleCount : Int) : Int :=
  if wall > 0 then wall else if cpu > 0 then cpu else sampleCount

/-- Period computation used by `goruntime_cpu_profile_stop`. -/
def gPeriodNs (elapsed : Int) (sampleCount : Nat) : Int :=
  if elapsed > 0 then
    let p := elapsed / (sampleCount : Int)
    if p <= 0 then 1 else p
  else 10000000

theorem goruntime_profile_duration_period_positive (wall cpu sampleCount : Int)
    (hcount : 0 < sampleCount) (elapsed : Int) (n : Nat) :
    0 < gDurationNs wall cpu sampleCount ∧
    0 < gPeriodNs elapsed n ∧
    gDurationNs 50 10 5 = 50 ∧
    gDurationNs (-3) 10 5 = 10 ∧
    gDurationNs 0 0 5 = 5 ∧
    gPeriodNs 100 10 = 10 ∧
    gPeriodNs 5 10 = 1 ∧
    gPeriodNs 0 10 = 10000000 := by
  have hdur : 0 < gDurationNs wall cpu sampleCount := by
    unfold gDurationNs
    by_cases hw : wall > 0
    · rw [ite_eq_left hw]; exact hw
    · rw [ite_eq_right hw]
      by_cases hc : cpu > 0
      · rw [ite_eq_left hc]; exact hc
      · rw [ite_eq_right hc]; exact hcount
  have hper : 0 < gPeriodNs elapsed n := by
    unfold gPeriodNs
    by_cases he : elapsed > 0
    · rw [ite_eq_left he]
      by_cases hp : elapsed / (n : Int) <= 0
      · rw [ite_eq_left hp]; decide
      · rw [ite_eq_right hp]; omega
    · rw [ite_eq_right he]; decide
  refine ⟨hdur, hper, by decide, by decide, by decide,
    by decide, by decide, by decide⟩

end GoRuntimeMore

/-! ## `gowinnet.x` — service port swap, error fallback, list guards -/

namespace GoWinNetMore

/-- `getservbyname` port byte swap: `((raw & 255) << 8) | ((raw >> 8) & 255)`. -/
def servPortSwap (raw : Nat) : Nat :=
  (raw % 256) * 256 + (raw / 256) % 256

theorem gowinnet_serv_port_swap_bounds_examples (raw : Nat) :
    (raw < 65536 → servPortSwap raw < 65536) ∧
    servPortSwap 80 = 20480 ∧
    servPortSwap 4660 = 13330 ∧
    servPortSwap 0 = 0 ∧
    servPortSwap 65535 = 65535 := by
  have hb : raw < 65536 → servPortSwap raw < 65536 := by
    intro h
    unfold servPortSwap
    have h1 : raw % 256 < 256 := Nat.mod_lt _ (by decide)
    have h2 : raw / 256 < 256 := by
      apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 256)).mpr
      calc raw < 65536 := h
        _ = 256 * 256 := by decide
    have h3 : (raw / 256) % 256 = raw / 256 := Nat.mod_eq_of_lt h2
    rw [h3]
    omega
  exact ⟨hb, by decide, by decide, by decide, by decide⟩

theorem gowinnet_serv_port_swap_involutive (raw : Nat) (h : raw < 65536) :
    servPortSwap (servPortSwap raw) = raw := by
  unfold servPortSwap
  have h1 : raw % 256 < 256 := Nat.mod_lt _ (by decide)
  have h2 : raw / 256 < 256 := by
    apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 256)).mpr
    calc raw < 65536 := h
      _ = 256 * 256 := by decide
  rw [Nat.mod_eq_of_lt h2]
  have h4 : ((raw % 256) * 256 + raw / 256) % 256 = raw / 256 := by
    have hcomm : (raw % 256) * 256 + raw / 256 = 256 * (raw % 256) + raw / 256 := by
      rw [Nat.mul_comm]
    rw [hcomm, Nat.mul_add_mod, Nat.mod_eq_of_lt h2]
  have h5 : ((raw % 256) * 256 + raw / 256) / 256 = raw % 256 := by
    have hcomm : (raw % 256) * 256 + raw / 256 = 256 * (raw % 256) + raw / 256 := by
      rw [Nat.mul_comm]
    rw [hcomm, Nat.mul_add_div (by decide : 0 < 256)]
    have hdiv : raw / 256 / 256 = 0 := Nat.div_eq_of_lt h2
    rw [hdiv, Nat.add_zero]
  rw [h4, h5]
  have hdm := Nat.div_add_mod raw 256
  omega

/-- Protocol/service error fallback: zero WSA error becomes 11004. -/
def gwnResolveCode (wsa : Nat) : Nat :=
  if wsa = 0 then 11004 else wsa

theorem gowinnet_resolve_error_code_laws :
    gwnResolveCode 0 = 11004 ∧
    (∀ c : Nat, c ≠ 0 → gwnResolveCode c = c) ∧
    gwnResolveCode 11004 = 11004 ∧
    gwnResolveCode 5 = 5 := by
  refine ⟨by decide, ?_, by decide, by decide⟩
  intro c hc
  unfold gwnResolveCode
  rw [ite_eq_right hc]

/-- `gowinnet_read_string_list` capped at 64 entries, stopping at null. -/
def readStrListE : Nat → List Nat → List Nat
  | 0, _ => []
  | _, [] => []
  | k + 1, x :: rest => if x = 0 then [] else x :: readStrListE k rest

/-- `gowinnet_parse_ip_addr_list` guard at 128 nodes and self-loop break. -/
def parseIpListE (next : Nat → Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | k + 1, start =>
      if start = 0 then []
      else
        let nxt := next start
        if nxt = start then [start]
        else start :: parseIpListE next k nxt

theorem gowinnet_list_guards (items : List Nat) (next : Nat → Nat) (start : Nat) :
    (readStrListE 64 items).length ≤ 64 ∧
    readStrListE 64 (0 :: items) = [] ∧
    readStrListE 64 [5, 0, 9] = [5] ∧
    (parseIpListE next 128 start).length ≤ 128 ∧
    (start ≠ 0 → next start = start → parseIpListE next 128 start = [start]) ∧
    (start = 0 → parseIpListE next 128 start = []) := by
  have hread : ∀ (fuel : Nat) (l : List Nat), (readStrListE fuel l).length ≤ fuel := by
    intro fuel
    induction fuel with
    | zero => intro l; simp [readStrListE]
    | succ k ih =>
      intro l
      cases l with
      | nil => simp [readStrListE]
      | cons x xs =>
        unfold readStrListE
        by_cases hx : x = 0
        · rw [ite_eq_left hx]; simp
        · rw [ite_eq_right hx]
          simp only [List.length_cons]
          have := ih xs
          omega
  have hip : ∀ (fuel : Nat) (nx : Nat → Nat) (st : Nat),
      (parseIpListE nx fuel st).length ≤ fuel := by
    intro fuel
    induction fuel with
    | zero => intro nx st; simp [parseIpListE]
    | succ k ih =>
      intro nx st
      unfold parseIpListE
      by_cases hst : st = 0
      · rw [ite_eq_left hst]; simp
      · rw [ite_eq_right hst]
        by_cases hself : nx st = st
        · rw [ite_eq_left hself]; simp
        · rw [ite_eq_right hself]
          simp only [List.length_cons]
          have := ih nx (nx st)
          omega
  refine ⟨hread 64 items, ?_, by decide, hip 128 next start, ?_, ?_⟩
  · unfold readStrListE
    rw [ite_eq_left rfl]
  · intro hne hself
    unfold parseIpListE
    rw [ite_eq_right hne, ite_eq_left hself]
  · intro hzero
    unfold parseIpListE
    rw [ite_eq_left hzero]

end GoWinNetMore

/-! ## `goconstant.x` — imaginary parts, shift dispatch, float64 conversion -/

namespace GoConstantMoreE

def natDigitsE (n : Nat) : List Nat := (Nat.toDigits 10 n).map Char.toNat

def intDigitsE (z : Int) : List Nat :=
  if z < 0 then 45 :: natDigitsE z.natAbs else natDigitsE z.toNat

def ratStrE (num den : Int) : List Nat :=
  if den = 1 ∨ den = 0 then intDigitsE num
  else intDigitsE num ++ [47] ++ intDigitsE den

structure GConstE where
  kind : Nat
  num : Int
  den : Int
  reNum : Int
  reDen : Int
  imNum : Int
  imDen : Int
  text : List Nat
  bval : Bool
  deriving DecidableEq, Repr

def unknownConstE : GConstE :=
  { kind := 0, num := 0, den := 1, reNum := 0, reDen := 1,
    imNum := 0, imDen := 1, text := strC "unknown", bval := false }

def exactStringE (c : GConstE) : List Nat :=
  if c.kind = 0 then strC "unknown"
  else if c.kind = 1 then (if c.bval then strC "true" else strC "false")
  else if c.kind = 2 then c.text
  else if c.kind = 3 then intDigitsE c.num
  else if c.kind = 4 then ratStrE c.num c.den
  else
    [40] ++ ratStrE c.reNum c.reDen ++ [32, 43, 32] ++
      ratStrE c.imNum c.imDen ++ [105, 41]

def makeImagE (v : GConstE) : GConstE :=
  let r := { unknownConstE with kind := 5, imNum := v.num, imDen := v.den }
  { r with text := exactStringE r }

theorem goconstant_make_imag_contract (v : GConstE) :
    (makeImagE v).kind = 5 ∧
    (makeImagE v).num = 0 ∧
    (makeImagE v).den = 1 ∧
    (makeImagE v).reNum = 0 ∧
    (makeImagE v).reDen = 1 ∧
    (makeImagE v).imNum = v.num ∧
    (makeImagE v).imDen = v.den ∧
    (makeImagE v).text =
      [40, 48, 32, 43, 32] ++ ratStrE v.num v.den ++ [105, 41] ∧
    (makeImagE { unknownConstE with num := 3, den := 4 }).text =
      strC "(0 + 3/4i)" ∧
    (makeImagE { unknownConstE with num := -1, den := 1 }).text =
      strC "(0 + -1i)" := by
  have hrat0 : ratStrE 0 1 = [48] := by decide
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide⟩
  · simp [makeImagE, unknownConstE]
  · simp [makeImagE, unknownConstE]
  · simp [makeImagE, unknownConstE]
  · simp [makeImagE, unknownConstE]
  · simp [makeImagE, unknownConstE]
  · simp [makeImagE, unknownConstE]
  · simp [makeImagE, unknownConstE]
  · unfold makeImagE exactStringE
    simp [unknownConstE, hrat0]

/-- `goconstant_shift` kind/operator dispatch with abstract shift operations. -/
def gShiftE (shl shr : Int → Int → Int) (kind : Nat) (x : Int)
    (op : List Nat) (count : Int) : Option Int :=
  if kind ≠ 3 then none
  else if op = [60, 60] then some (shl x count)
  else if op = [62, 62] then some (shr x count)
  else none

theorem goconstant_shift_contract (shl shr : Int → Int → Int) :
    (∀ kind x op count, kind ≠ 3 →
      gShiftE shl shr kind x op count = none) ∧
    (∀ x count, gShiftE shl shr 3 x [60, 60] count = some (shl x count)) ∧
    (∀ x count, gShiftE shl shr 3 x [62, 62] count = some (shr x count)) ∧
    (∀ x count, gShiftE shl shr 3 x [43] count = none) ∧
    gShiftE (fun x c => x * 2 ^ c.toNat) (fun x c => x / 2 ^ c.toNat)
      3 5 [60, 60] 3 = some 40 ∧
    gShiftE (fun x c => x * 2 ^ c.toNat) (fun x c => x / 2 ^ c.toNat)
      3 40 [62, 62] 3 = some 5 := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide⟩
  · intro kind x op count hk
    unfold gShiftE
    rw [ite_eq_left hk]
  · intro x count
    unfold gShiftE
    rw [ite_eq_right (by decide : ¬ (3 : Nat) ≠ 3), ite_eq_left (by decide : [60, 60] = [60, 60])]
  · intro x count
    unfold gShiftE
    rw [ite_eq_right (by decide : ¬ (3 : Nat) ≠ 3)]
    rw [ite_eq_right (by decide : ¬ ([62, 62] : List Nat) = [60, 60])]
    rw [ite_eq_left (by decide : ([62, 62] : List Nat) = [62, 62])]
  · intro x count
    unfold gShiftE
    rw [ite_eq_right (by decide : ¬ (3 : Nat) ≠ 3)]
    rw [ite_eq_right (by decide : ¬ ([43] : List Nat) = [60, 60])]
    rw [ite_eq_right (by decide : ¬ ([43] : List Nat) = [62, 62])]

inductive F64Out where
  | ok (v : Int)
  | err (msg : List Nat)
  deriving DecidableEq, Repr

def float64ValE (toF : Int → Int) (kind : Nat) (num den : Int) : F64Out :=
  if kind = 3 then .ok (toF num)
  else if kind = 4 then
    let d := toF den
    if d = 0 then .err (strC "constant division by zero")
    else .ok (toF num / d)
  else .err (strC "value cannot be represented as a float64")

def float32ValE (toF : Int → Int) (kind : Nat) (num den : Int) : F64Out :=
  float64ValE toF kind num den

theorem goconstant_float64_val_contract (toF : Int → Int) (num den : Int) :
    float64ValE toF 3 num den = .ok (toF num) ∧
    (toF den = 0 →
      float64ValE toF 4 num den = .err (strC "constant division by zero")) ∧
    (toF den ≠ 0 →
      float64ValE toF 4 num den = .ok (toF num / toF den)) ∧
    (∀ k : Nat, k ≠ 3 → k ≠ 4 →
      float64ValE toF k num den =
        .err (strC "value cannot be represented as a float64")) ∧
    float32ValE toF 4 num den = float64ValE toF 4 num den := by
  refine ⟨?_, ?_, ?_, ?_, rfl⟩
  · unfold float64ValE
    rw [ite_eq_left rfl]
  · intro hd
    unfold float64ValE
    rw [ite_eq_right (by decide : ¬ (4 : Nat) = 3), ite_eq_left rfl]
    rw [ite_eq_left hd]
  · intro hd
    unfold float64ValE
    rw [ite_eq_right (by decide : ¬ (4 : Nat) = 3), ite_eq_left rfl]
    rw [ite_eq_right hd]
  · intro k h3 h4
    unfold float64ValE
    rw [ite_eq_right h3, ite_eq_right h4]

end GoConstantMoreE

/-! ## `gotoken.x` — line search, MergeLine, FileSet interval lookup -/

namespace GoTokenMoreE

def getDNat (l : List Nat) (i : Nat) : Nat := l.getD i 0

def SortedL (l : List Nat) : Prop :=
  ∀ i j, i < j → j < l.length → getDNat l i ≤ getDNat l j

/-- Binary search `gotoken_search_ints` over a sorted offset list. -/
def searchAux (l : List Nat) : Nat → Nat → Nat → Nat → Nat
  | 0, lo, _, _ => lo
  | fuel + 1, lo, hi, x =>
      if lo < hi then
        if getDNat l (lo + (hi - lo) / 2) ≤ x then
          searchAux l fuel (lo + (hi - lo) / 2 + 1) hi x
        else
          searchAux l fuel lo (lo + (hi - lo) / 2) x
      else lo

def SearchInv (l : List Nat) (x lo hi : Nat) : Prop :=
  lo ≤ hi ∧ hi ≤ l.length ∧
  (∀ i, i < lo → getDNat l i ≤ x) ∧
  (∀ i, hi ≤ i → i < l.length → x < getDNat l i)

def searchIntsE (l : List Nat) (x : Nat) : Int :=
  Int.ofNat (searchAux l l.length 0 l.length x) - 1

theorem gotoken_search_ints_spec (l : List Nat) (x : Nat) (hs : SortedL l) :
    let c := searchAux l l.length 0 l.length x
    let k := searchIntsE l x
    c ≤ l.length ∧
    (∀ i, i < c → getDNat l i ≤ x) ∧
    (∀ i, c ≤ i → i < l.length → x < getDNat l i) ∧
    k = Int.ofNat c - 1 ∧
    (c = 0 → k = -1) ∧
    (0 < c → getDNat l (c - 1) ≤ x) ∧
    (c < l.length → x < getDNat l c) := by
  have hspec : ∀ (fuel lo hi : Nat), hi - lo ≤ fuel → SearchInv l x lo hi →
      let k := searchAux l fuel lo hi x
      k ≤ l.length ∧
      (∀ i, i < k → getDNat l i ≤ x) ∧
      (∀ i, k ≤ i → i < l.length → x < getDNat l i) := by
    intro fuel
    induction fuel with
    | zero =>
      intro lo hi hfuel hinv
      unfold searchAux
      have hle : lo ≤ hi := hinv.1
      have hhi : hi ≤ l.length := hinv.2.1
      have hpre := hinv.2.2.1
      have hsuf := hinv.2.2.2
      have hlo : lo ≤ l.length := by omega
      have heq : lo = hi := by omega
      subst heq
      exact ⟨hlo, hpre, hsuf⟩
    | succ fuel ih =>
      intro lo hi hfuel hinv
      unfold searchAux
      have hle : lo ≤ hi := hinv.1
      have hhi : hi ≤ l.length := hinv.2.1
      have hpre := hinv.2.2.1
      have hsuf := hinv.2.2.2
      by_cases hlt : lo < hi
      · rw [ite_eq_left hlt]
        have hdpos : 0 < hi - lo := by omega
        have hhalf_lt : (hi - lo) / 2 < hi - lo := by omega
        have hmid_ge : lo ≤ lo + (hi - lo) / 2 := by omega
        have hmid_lt : lo + (hi - lo) / 2 < hi := by omega
        by_cases hcmp : getDNat l (lo + (hi - lo) / 2) ≤ x
        · rw [ite_eq_left hcmp]
          apply ih (lo + (hi - lo) / 2 + 1) hi
          · omega
          · refine ⟨by omega, hhi, ?_, hsuf⟩
            intro i hi'
            by_cases hilo : i < lo
            · exact hpre i hilo
            · have hile : i ≤ lo + (hi - lo) / 2 := by omega
              by_cases hieq : i = lo + (hi - lo) / 2
              · rw [hieq]; exact hcmp
              · have hilt : i < lo + (hi - lo) / 2 := by omega
                have hlen : lo + (hi - lo) / 2 < l.length := by omega
                have hs1 := hs i (lo + (hi - lo) / 2) hilt hlen
                omega
        · rw [ite_eq_right hcmp]
          have hgt : x < getDNat l (lo + (hi - lo) / 2) := by omega
          apply ih lo (lo + (hi - lo) / 2)
          · omega
          · refine ⟨hmid_ge, by omega, hpre, ?_⟩
            intro i hi' hilt
            by_cases hit : i = lo + (hi - lo) / 2
            · rw [hit]; exact hgt
            · have hltmid : lo + (hi - lo) / 2 < i := by omega
              have hlen : lo + (hi - lo) / 2 < l.length := by omega
              have hs1 := hs (lo + (hi - lo) / 2) i hltmid hilt
              omega
      · rw [ite_eq_right hlt]
        have hlo : lo ≤ l.length := by omega
        have heq : lo = hi := by omega
        subst heq
        exact ⟨hlo, hpre, hsuf⟩
  have hzero : (0 : Nat) ≤ l.length := by omega
  have hinit : SearchInv l x 0 l.length := by
    refine ⟨hzero, by omega, ?_, ?_⟩
    · intro i hi; omega
    · intro i hi hlt; omega
  have hres := hspec l.length 0 l.length (by omega) hinit
  have hc := hres.1
  have hpre := hres.2.1
  have hsuf := hres.2.2
  refine ⟨hc, hpre, hsuf, rfl, ?_, ?_, ?_⟩
  · intro hc0
    unfold searchIntsE
    rw [hc0]
    decide
  · intro hpos
    have hlt : l.length < l.length + 1 := by omega
    have hc' : 0 < searchAux l l.length 0 l.length x := hpos
    exact hpre (searchAux l l.length 0 l.length x - 1) (by omega)
  · intro hclt
    exact hsuf (searchAux l l.length 0 l.length x) (by omega) hclt

structure TokLineInfo where
  offset : Nat
  filename : List Nat
  line : Nat
  column : Nat
  deriving DecidableEq, Repr

def infoOffsets (infos : List TokLineInfo) : List Nat :=
  infos.map (fun i => i.offset)

def searchLineInfosE (infos : List TokLineInfo) (x : Nat) : Int :=
  searchIntsE (infoOffsets infos) x

theorem gotoken_search_line_infos_spec (infos : List TokLineInfo) (x : Nat)
    (hs : SortedL (infoOffsets infos)) :
    let c := searchAux (infoOffsets infos) (infoOffsets infos).length
      0 (infoOffsets infos).length x
    let k := searchLineInfosE infos x
    c ≤ (infoOffsets infos).length ∧
    (∀ i, i < c → getDNat (infoOffsets infos) i ≤ x) ∧
    (∀ i, c ≤ i → i < (infoOffsets infos).length →
      x < getDNat (infoOffsets infos) i) ∧
    k = Int.ofNat c - 1 := by
  have h := gotoken_search_ints_spec (infoOffsets infos) x hs
  exact ⟨h.1, h.2.1, h.2.2.1, h.2.2.2.1⟩

theorem gotoken_search_ints_examples :
    searchIntsE [] 5 = -1 ∧
    searchIntsE [10, 20, 20, 30] 5 = -1 ∧
    searchIntsE [10, 20, 20, 30] 10 = 0 ∧
    searchIntsE [10, 20, 20, 30] 20 = 2 ∧
    searchIntsE [10, 20, 20, 30] 25 = 2 ∧
    searchIntsE [10, 20, 20, 30] 30 = 3 ∧
    searchIntsE [10, 20, 20, 30] 99 = 3 ∧
    searchLineInfosE
      [(⟨0, strC "a", 1, 1⟩), (⟨10, strC "b", 2, 1⟩)] 5 = 0 := by
  decide

def listDropAt : List Nat → Nat → List Nat
  | [], _ => []
  | _ :: xs, 0 => xs
  | x :: xs, i + 1 => x :: listDropAt xs i

def mergeLineE (lines : List Nat) (line : Nat) : Option (List Nat) :=
  if line < 1 ∨ lines.length ≤ line then none
  else some (listDropAt lines line)

theorem gotoken_merge_line_contract (lines : List Nat) (line : Nat) :
    (line < 1 ∨ lines.length ≤ line → mergeLineE lines line = none) ∧
    (1 ≤ line → line < lines.length →
      ∃ out, mergeLineE lines line = some out ∧
        out.length = lines.length - 1 ∧
        out.take line = lines.take line ∧
        (∀ i, line ≤ i → i < out.length →
          out.getD i 0 = lines.getD (i + 1) 0)) ∧
    mergeLineE [] 1 = none ∧
    mergeLineE [0, 10, 20] 0 = none ∧
    mergeLineE [0, 10, 20] 3 = none ∧
    mergeLineE [0, 10, 20] 1 = some [0, 20] ∧
    mergeLineE [0, 10, 20] 2 = some [0, 10] := by
  have hdrop : ∀ (l : List Nat) (i : Nat), i < l.length →
      (listDropAt l i).length = l.length - 1 ∧
      (listDropAt l i).take i = l.take i ∧
      (∀ k, i ≤ k → k < (listDropAt l i).length →
        (listDropAt l i).getD k 0 = l.getD (k + 1) 0) := by
    intro l
    induction l with
    | nil => intro i hi; simp at hi
    | cons x xs ih =>
      intro i hi
      cases i with
      | zero =>
        refine ⟨rfl, rfl, ?_⟩
        intro k _ _
        simp [listDropAt]
      | succ i =>
        have hi' : i < xs.length := by simp at hi; omega
        have hrec := ih i hi'
        refine ⟨?_, ?_, ?_⟩
        · simp only [listDropAt, List.length_cons, hrec.1]
          have hpos : 0 < xs.length := by omega
          omega
        · rw [listDropAt, List.take_succ_cons, List.take_succ_cons, hrec.2.1]
        · intro k hk hklen
          cases k with
          | zero => omega
          | succ k =>
            rw [listDropAt] at hklen
            simp only [List.length_cons] at hklen
            simp only [listDropAt, List.getD_cons_succ]
            exact hrec.2.2 k (by omega) (by omega)
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide⟩
  · intro hbad
    unfold mergeLineE
    rw [ite_eq_left hbad]
  · intro h1 h2
    have hnot : ¬ (line < 1 ∨ lines.length ≤ line) := by omega
    refine ⟨listDropAt lines line, ?_, hdrop lines line h2⟩
    unfold mergeLineE
    rw [ite_eq_right hnot]

structure FsFileE where
  name : List Nat
  base : Nat
  size : Nat
  deriving DecidableEq, Repr

def fileContains (f : FsFileE) (p : Nat) : Bool :=
  decide (f.base ≤ p ∧ p ≤ f.base + f.size)

def findFileE : List FsFileE → Nat → Option FsFileE
  | [], _ => none
  | f :: rest, p => if fileContains f p = true then some f else findFileE rest p

def filesetFileE (files : List FsFileE) (p : Nat) : Option FsFileE :=
  if p = 0 then none else findFileE files p

theorem gotoken_fileset_file_contract (files : List FsFileE) (p : Nat)
    (f : FsFileE) :
    (filesetFileE files p = some f →
      f ∈ files ∧ p ≠ 0 ∧ f.base ≤ p ∧ p ≤ f.base + f.size) ∧
    (filesetFileE files p = none ↔
      p = 0 ∨ ∀ g ∈ files, ¬ (g.base ≤ p ∧ p ≤ g.base + g.size)) ∧
    filesetFileE files 0 = none ∧
    filesetFileE [⟨[97], 10, 5⟩] 15 = some ⟨[97], 10, 5⟩ ∧
    filesetFileE [⟨[97], 10, 5⟩] 16 = none ∧
    filesetFileE [⟨[97], 10, 5⟩] 9 = none := by
  have hsound : ∀ (fs : List FsFileE) (pp : Nat) (ff : FsFileE),
      findFileE fs pp = some ff → ff ∈ fs ∧ fileContains ff pp = true := by
    intro fs pp ff h
    induction fs with
    | nil => simp [findFileE] at h
    | cons y ys ihy =>
      unfold findFileE at h
      by_cases hc : fileContains y pp = true
      · rw [ite_eq_left hc] at h
        simp only [Option.some.injEq] at h
        subst h
        exact ⟨by simp, hc⟩
      · rw [ite_eq_right hc] at h
        have hrec := ihy h
        exact ⟨by simp [hrec.1], hrec.2⟩
  have hnone : ∀ (fs : List FsFileE) (pp : Nat),
      findFileE fs pp = none → ∀ g ∈ fs, fileContains g pp ≠ true := by
    intro fs pp h
    induction fs with
    | nil => intro g hg; simp at hg
    | cons y ys ihy =>
      unfold findFileE at h
      by_cases hc : fileContains y pp = true
      · rw [ite_eq_left hc] at h; simp at h
      · rw [ite_eq_right hc] at h
        intro g hg
        rcases List.mem_cons.mp hg with rfl | hmem
        · exact hc
        · exact ihy h g hmem
  have hall2none : ∀ (fs : List FsFileE) (pp : Nat),
      (∀ g ∈ fs, fileContains g pp ≠ true) → findFileE fs pp = none := by
    intro fs pp hall
    induction fs with
    | nil => rfl
    | cons y ys ihy =>
      unfold findFileE
      by_cases hc : fileContains y pp = true
      · exfalso; exact hall y (by simp) hc
      · rw [ite_eq_right hc]
        exact ihy (fun g hg => hall g (by simp [hg]))
  have hzero : filesetFileE files 0 = none := by
    unfold filesetFileE
    rw [ite_eq_left rfl]
  refine ⟨?_, ?_, hzero, by decide, by decide, by decide⟩
  · intro h
    unfold filesetFileE at h
    by_cases hp : p = 0
    · rw [ite_eq_left hp] at h; simp at h
    · rw [ite_eq_right hp] at h
      have hres : findFileE files p = some f := by simpa using h
      have hs := hsound files p f hres
      have hc : f.base ≤ p ∧ p ≤ f.base + f.size := by
        have hdec : fileContains f p = true := hs.2
        unfold fileContains at hdec
        exact of_decide_eq_true hdec
      exact ⟨hs.1, hp, hc.1, hc.2⟩
  · unfold filesetFileE
    by_cases hp : p = 0
    · rw [ite_eq_left hp]
      constructor
      · intro _; exact Or.inl hp
      · intro _; rfl
    · rw [ite_eq_right hp]
      constructor
      · intro h; right; intro g hg
        have hnf := hnone files p h g hg
        intro hprop
        apply hnf
        unfold fileContains
        simp [hprop]
      · intro h
        rcases h with h0 | hall
        · exact absurd h0 hp
        · apply hall2none
          intro g hg hc
          exact hall g hg (of_decide_eq_true hc)

end GoTokenMoreE

/-! ## `gosym.x` — empty locals/params, function object and symbol lookups -/

namespace GoSymMoreE

def funcLocalsE (_table : List Nat) (_item : List Nat) : List Nat := []

def funcParamsE (_table : List Nat) (_item : List Nat) : List Nat := []

theorem gosym_func_locals_params_empty (table item : List Nat) :
    funcLocalsE table item = [] ∧ funcParamsE table item = [] := by
  simp [funcLocalsE, funcParamsE]

def pairHas (target : Nat × List Nat) : List (Nat × List Nat) → Bool
  | [] => false
  | f :: rest =>
      if f.1 = target.1 ∧ f.2 = target.2 then true
      else pairHas target rest

def funcObjE : List (List (Nat × List Nat)) → (Nat × List Nat) →
    Option (List (Nat × List Nat))
  | [], _ => none
  | o :: rest, item =>
      if pairHas item o then some o else funcObjE rest item

theorem gosym_func_obj_contract (objs : List (List (Nat × List Nat)))
    (item : Nat × List Nat) :
    (∀ o, funcObjE objs item = some o →
      o ∈ objs ∧ ∃ f ∈ o, f.1 = item.1 ∧ f.2 = item.2) ∧
    (funcObjE objs item = none ↔
      ∀ o ∈ objs, ∀ f ∈ o, ¬ (f.1 = item.1 ∧ f.2 = item.2)) ∧
    funcObjE [] item = none ∧
    funcObjE [[(1, [97]), (2, [98])], [(3, [99])]] (2, [98]) =
      some [(1, [97]), (2, [98])] ∧
    funcObjE [[(1, [97])], [(3, [99])]] (2, [98]) = none := by
  have hhas : ∀ (t : Nat × List Nat) (l : List (Nat × List Nat)),
      pairHas t l = true ↔ ∃ f ∈ l, f.1 = t.1 ∧ f.2 = t.2 := by
    intro t l
    induction l with
    | nil => simp [pairHas]
    | cons f rest ih =>
      unfold pairHas
      by_cases hc : f.1 = t.1 ∧ f.2 = t.2
      · rw [ite_eq_left hc]
        constructor
        · intro _; exact ⟨f, by simp, hc⟩
        · intro _; rfl
      · rw [ite_eq_right hc]
        constructor
        · intro h
          rcases ih.mp h with ⟨g, hg, hgm⟩
          exact ⟨g, by simp [hg], hgm⟩
        · intro h
          rcases h with ⟨g, hg, hgm⟩
          rcases List.mem_cons.mp hg with rfl | hgmem
          · exact absurd hgm hc
          · exact ih.mpr ⟨g, hgmem, hgm⟩
  constructor
  · intro o h
    induction objs with
    | nil => simp [funcObjE] at h
    | cons y ys ihy =>
      unfold funcObjE at h
      by_cases hc : pairHas item y = true
      · rw [ite_eq_left hc] at h
        simp only [Option.some.injEq] at h
        subst h
        exact ⟨by simp, (hhas item y).mp hc⟩
      · rw [ite_eq_right hc] at h
        have hrec := ihy h
        exact ⟨by simp [hrec.1], hrec.2⟩
  constructor
  · induction objs with
    | nil => simp [funcObjE]
    | cons y ys ihy =>
      unfold funcObjE
      by_cases hc : pairHas item y = true
      · rw [ite_eq_left hc]
        constructor
        · intro h; simp at h
        · intro hall
          exfalso
          rcases (hhas item y).mp hc with ⟨f, hf, hfm⟩
          exact hall y (by simp) f hf hfm
      · rw [ite_eq_right hc]
        have hnot : ∀ f ∈ y, ¬ (f.1 = item.1 ∧ f.2 = item.2) := by
          intro f hf hfm
          exact hc ((hhas item y).mpr ⟨f, hf, hfm⟩)
        constructor
        · intro h o ho f hf hfm
          rcases List.mem_cons.mp ho with rfl | homem
          · exact hnot f hf hfm
          · exact ihy.mp h o homem f hf hfm
        · intro hall
          apply ihy.mpr
          intro o ho f hf hfm
          exact hall o (by simp [ho]) f hf hfm
  · refine ⟨rfl, by decide, by decide⟩

def findSymByName : List (Nat × List Nat) → List Nat →
    Option (Nat × List Nat)
  | [], _ => none
  | s :: rest, name =>
      if s.2 = name then some s else findSymByName rest name

def funcSymE (byAddr : Nat → Option (Nat × List Nat))
    (syms : List (Nat × List Nat)) (entry : Nat) (name : List Nat) :
    Option (Nat × List Nat) :=
  match byAddr entry with
  | some s => some s
  | none => findSymByName syms name

def findFuncForSym : List (Nat × List Nat) → (Nat × List Nat) →
    Option (Nat × List Nat)
  | [], _ => none
  | f :: rest, sym =>
      if f.1 = sym.1 ∨ f.2 = sym.2 then some f
      else findFuncForSym rest sym

def symFuncE (funcs : List (Nat × List Nat)) (sym : Nat × List Nat) :
    Option (Nat × List Nat) :=
  findFuncForSym funcs sym

theorem gosym_sym_lookup_contract
    (byAddr : Nat → Option (Nat × List Nat))
    (syms funcs : List (Nat × List Nat))
    (entry : Nat) (name : List Nat) (sym : Nat × List Nat) :
    (∀ s, byAddr entry = some s →
      funcSymE byAddr syms entry name = some s) ∧
    (byAddr entry = none →
      (∀ s, findSymByName syms name = some s → s ∈ syms ∧ s.2 = name) ∧
      (findSymByName syms name = none ↔ ∀ s ∈ syms, s.2 ≠ name)) ∧
    (∀ f, symFuncE funcs sym = some f →
      f ∈ funcs ∧ (f.1 = sym.1 ∨ f.2 = sym.2)) ∧
    (symFuncE funcs sym = none ↔
      ∀ f ∈ funcs, f.1 ≠ sym.1 ∧ f.2 ≠ sym.2) ∧
    funcSymE (fun _ => none) [(1, [97]), (2, [98])] 9 [98] =
      some (2, [98]) ∧
    symFuncE [(1, [97]), (2, [98])] (2, [0]) = some (2, [98]) ∧
    symFuncE [] sym = none := by
  have hsym : ∀ (ss : List (Nat × List Nat)) (nm : List Nat),
      (∀ s, findSymByName ss nm = some s → s ∈ ss ∧ s.2 = nm) ∧
      (findSymByName ss nm = none ↔ ∀ s ∈ ss, s.2 ≠ nm) := by
    intro ss nm
    induction ss with
    | nil => simp [findSymByName]
    | cons s rest ih =>
      unfold findSymByName
      by_cases hc : s.2 = nm
      · rw [ite_eq_left hc]
        constructor
        · intro t ht
          rw [Option.some.injEq] at ht; subst ht
          exact ⟨by simp, hc⟩
        · constructor
          · intro h; simp at h
          · intro hall; exfalso
            exact hall s (by simp) hc
      · rw [ite_eq_right hc]
        constructor
        · intro t ht
          rcases ih.1 t ht with ⟨hm, hn⟩
          exact ⟨by simp [hm], hn⟩
        · constructor
          · intro h t ht
            rcases List.mem_cons.mp ht with rfl | htm
            · exact hc
            · exact ih.2.mp h t htm
          · intro hall
            apply ih.2.mpr
            intro t ht
            exact hall t (by simp [ht])
  have hfun : ∀ (fs : List (Nat × List Nat)) (sm : Nat × List Nat),
      (∀ f, findFuncForSym fs sm = some f →
        f ∈ fs ∧ (f.1 = sm.1 ∨ f.2 = sm.2)) ∧
      (findFuncForSym fs sm = none ↔
        ∀ f ∈ fs, f.1 ≠ sm.1 ∧ f.2 ≠ sm.2) := by
    intro fs sm
    induction fs with
    | nil => simp [findFuncForSym]
    | cons f rest ih =>
      unfold findFuncForSym
      by_cases hc : f.1 = sm.1 ∨ f.2 = sm.2
      · rw [ite_eq_left hc]
        constructor
        · intro t ht
          rw [Option.some.injEq] at ht; subst ht
          exact ⟨by simp, hc⟩
        · constructor
          · intro h; simp at h
          · intro hall
            exfalso
            exact hc.elim (hall f (by simp)).1 (hall f (by simp)).2
      · rw [ite_eq_right hc]
        have hnot : f.1 ≠ sm.1 ∧ f.2 ≠ sm.2 := by
          constructor
          · intro h1; exact hc (Or.inl h1)
          · intro h2; exact hc (Or.inr h2)
        constructor
        · intro t ht
          rcases ih.1 t ht with ⟨hm, hc2⟩
          exact ⟨by simp [hm], hc2⟩
        · constructor
          · intro h t ht
            rcases List.mem_cons.mp ht with rfl | htm
            · exact hnot
            · exact ih.2.mp h t htm
          · intro hall
            apply ih.2.mpr
            intro t ht
            exact hall t (by simp [ht])
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, rfl⟩
  · intro s hs
    unfold funcSymE
    rw [hs]
  · intro hnone
    refine ⟨?_, ?_⟩
    · intro s hs
      exact (hsym syms name).1 s hs
    · constructor
      · intro h
        exact (hsym syms name).2.mp h
      · intro hall
        apply (hsym syms name).2.mpr hall
  · intro f hf
    exact (hfun funcs sym).1 f hf
  · exact (hfun funcs sym).2

end GoSymMoreE

/-! ## `gofmtx.x` — ConvertToken, Sscanf and AppendText -/

namespace GoFmtxMoreE

inductive FmtTarget where
  | intT
  | floatT
  | boolT
  | otherT
  deriving DecidableEq, Repr

inductive ConvVal where
  | intV (n : Int)
  | floatV (f : Int)
  | boolV (b : Bool)
  | strV (s : List Nat)
  deriving DecidableEq, Repr

def convTokenE (pInt : List Nat → Option Int)
    (pFloat : List Nat → Option Int) (pBool : List Nat → Option Bool)
    (quoteF : List Nat → List Nat) (token : List Nat)
    (target : FmtTarget) : Except (List Nat) ConvVal :=
  match target with
  | .intT =>
      match pInt token with
      | some n => .ok (.intV n)
      | none => .error (strC "fmt: expected integer, got " ++ quoteF token)
  | .floatT =>
      match pFloat token with
      | some f => .ok (.floatV f)
      | none => .error (strC "fmt: expected float, got " ++ quoteF token)
  | .boolT =>
      match pBool token with
      | some b => .ok (.boolV b)
      | none => .error (strC "fmt: expected bool, got " ++ quoteF token)
  | .otherT => .ok (.strV token)

theorem gofmtx_convert_token_dispatch
    (pInt : List Nat → Option Int) (pFloat : List Nat → Option Int)
    (pBool : List Nat → Option Bool) (quoteF : List Nat → List Nat)
    (token : List Nat) (n f : Int) (b : Bool) :
    (pInt token = some n →
      convTokenE pInt pFloat pBool quoteF token .intT = .ok (.intV n)) ∧
    (pInt token = none →
      convTokenE pInt pFloat pBool quoteF token .intT =
        .error (strC "fmt: expected integer, got " ++ quoteF token)) ∧
    (pFloat token = some f →
      convTokenE pInt pFloat pBool quoteF token .floatT = .ok (.floatV f)) ∧
    (pFloat token = none →
      convTokenE pInt pFloat pBool quoteF token .floatT =
        .error (strC "fmt: expected float, got " ++ quoteF token)) ∧
    (pBool token = some b →
      convTokenE pInt pFloat pBool quoteF token .boolT = .ok (.boolV b)) ∧
    (pBool token = none →
      convTokenE pInt pFloat pBool quoteF token .boolT =
        .error (strC "fmt: expected bool, got " ++ quoteF token)) ∧
    convTokenE pInt pFloat pBool quoteF token .otherT = .ok (.strV token) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, rfl⟩
  · intro h; simp [convTokenE, h]
  · intro h; simp [convTokenE, h]
  · intro h; simp [convTokenE, h]
  · intro h; simp [convTokenE, h]
  · intro h; simp [convTokenE, h]
  · intro h; simp [convTokenE, h]

def sscanLoop (conv : List Nat → FmtTarget → Except (List Nat) ConvVal) :
    List (List Nat) → List FmtTarget → Except (List Nat) (List ConvVal)
  | _, [] => .ok []
  | [], _ :: _ => .error (strC "fmt: unexpected EOF")
  | t :: ts, g :: gs =>
      match conv t g with
      | .ok v =>
          match sscanLoop conv ts gs with
          | .ok vs => .ok (v :: vs)
          | .error e => .error e
      | .error e => .error e

def sscanTokensE (conv : List Nat → FmtTarget → Except (List Nat) ConvVal)
    (tokens : List (List Nat)) (targets : List FmtTarget) :
    Except (List Nat) (List ConvVal) :=
  if tokens.length < targets.length then .error (strC "fmt: unexpected EOF")
  else sscanLoop conv (tokens.take targets.length) targets

def sscanE (scan : List Nat → List (List Nat))
    (conv : List Nat → FmtTarget → Except (List Nat) ConvVal)
    (input : List Nat) (targets : List FmtTarget) :
    Except (List Nat) (List ConvVal) :=
  sscanTokensE conv (scan input) targets

def ConvAllOk (conv : List Nat → FmtTarget → Except (List Nat) ConvVal) :
    List (List Nat) → List FmtTarget → Prop
  | _, [] => True
  | [], _ :: _ => False
  | t :: ts, g :: gs => (∃ v, conv t g = .ok v) ∧ ConvAllOk conv ts gs

theorem gofmtx_sscan_eof_error
    (scan : List Nat → List (List Nat))
    (conv : List Nat → FmtTarget → Except (List Nat) ConvVal)
    (input : List Nat) (targets : List FmtTarget)
    (hshort : (scan input).length < targets.length) :
    sscanE scan conv input targets = .error (strC "fmt: unexpected EOF") := by
  unfold sscanE sscanTokensE
  rw [ite_eq_left hshort]

theorem gofmtx_sscan_all_ok
    (scan : List Nat → List (List Nat))
    (conv : List Nat → FmtTarget → Except (List Nat) ConvVal)
    (input : List Nat) (targets : List FmtTarget)
    (hlen : targets.length ≤ (scan input).length)
    (hok : ConvAllOk conv ((scan input).take targets.length) targets) :
    ∃ out, sscanE scan conv input targets = .ok out ∧
      out.length = targets.length := by
  have hloop : ∀ (ts : List (List Nat)) (gs : List FmtTarget),
      ts.length = gs.length → ConvAllOk conv ts gs →
      ∃ vs, sscanLoop conv ts gs = .ok vs ∧ vs.length = gs.length := by
    intro ts
    induction ts with
    | nil =>
      intro gs hlen0 hc
      cases gs with
      | nil => exact ⟨[], rfl, rfl⟩
      | cons g gs' => simp [ConvAllOk] at hc
    | cons t ts iht =>
      intro gs hlen0 hc
      cases gs with
      | nil => simp at hlen0
      | cons g gs' =>
        simp only [List.length_cons, Nat.succ.injEq] at hlen0
        rcases hc with ⟨hv, hctail⟩
        rcases hv with ⟨v, hv⟩
        rcases iht gs' hlen0 hctail with ⟨vs, hvs, hlenvs⟩
        refine ⟨v :: vs, ?_, by simp [hlenvs]⟩
        unfold sscanLoop
        rw [hv]
        simp only [hvs]
  have htake : ((scan input).take targets.length).length = targets.length := by
    rw [List.length_take]
    omega
  rcases hloop ((scan input).take targets.length) targets htake hok with
    ⟨out, hout, hlenout⟩
  refine ⟨out, ?_, hlenout⟩
  unfold sscanE sscanTokensE
  rw [ite_eq_right (by omega : ¬ (scan input).length < targets.length)]
  exact hout

theorem gofmtx_sscan_head_error
    (scan : List Nat → List (List Nat))
    (conv : List Nat → FmtTarget → Except (List Nat) ConvVal)
    (input : List Nat) (targets : List FmtTarget)
    (t : List Nat) (ts : List (List Nat)) (g : FmtTarget)
    (gs : List FmtTarget) (e : List Nat)
    (htok : scan input = t :: ts) (htgt : targets = g :: gs)
    (hlen : targets.length ≤ (scan input).length)
    (hconv : conv t g = .error e) :
    sscanE scan conv input targets = .error e := by
  have hlen' : gs.length ≤ ts.length := by
    rw [htok, htgt] at hlen
    simp only [List.length_cons] at hlen
    omega
  unfold sscanE sscanTokensE
  rw [htok, htgt]
  have hshort : ¬ (t :: ts).length < (g :: gs).length := by
    simp only [List.length_cons]
    omega
  rw [ite_eq_right hshort]
  have htake : List.take (g :: gs).length (t :: ts) =
      t :: List.take gs.length ts := by
    rw [show (g :: gs).length = gs.length + 1 from rfl, List.take_succ_cons]
  rw [htake]
  unfold sscanLoop
  rw [hconv]

def appendTextE (dst text : List Nat) : List Nat := dst ++ text

theorem gofmtx_append_text_laws (dst text : List Nat) :
    (appendTextE dst text).length = dst.length + text.length ∧
    (appendTextE dst text).take dst.length = dst ∧
    (appendTextE dst text).drop dst.length = text ∧
    (∀ c, c ∈ text → c ∈ appendTextE dst text) ∧
    appendTextE [] [] = [] ∧
    appendTextE [1] [2, 3] = [1, 2, 3] := by
  refine ⟨List.length_append, List.take_left, List.drop_left, ?_, rfl, rfl⟩
  intro c hc
  exact List.mem_append_right dst hc

end GoFmtxMoreE

/-! ## `golog.x` — signed zero padding -/

namespace GoLogMoreE

def natDigitsL (n : Nat) : List Nat := (Nat.toDigits 10 n).map Char.toNat

def intDigitsL (z : Int) : List Nat :=
  if z < 0 then 45 :: natDigitsL z.natAbs else natDigitsL z.toNat

/-- `golog_padded`: `format.padded_integer(value, width, "0")`, which pads the
    decimal text (including a leading minus sign) on the left with `'0'`. -/
def gologPaddedE (value : Int) (width : Nat) : List Nat :=
  let text := intDigitsL value
  if width ≤ text.length then text
  else List.replicate (width - text.length) 48 ++ text

theorem golog_padded_contract (value : Int) (width : Nat) :
    (gologPaddedE value width).length = max width (intDigitsL value).length ∧
    (width ≤ (intDigitsL value).length →
      gologPaddedE value width = intDigitsL value) ∧
    ((intDigitsL value).length < width →
      gologPaddedE value width =
        List.replicate (width - (intDigitsL value).length) 48 ++
          intDigitsL value) ∧
    (∀ c ∈ intDigitsL value, c ∈ gologPaddedE value width) ∧
    gologPaddedE 42 5 = [48, 48, 48, 52, 50] ∧
    gologPaddedE (-7) 4 = [48, 48, 45, 55] ∧
    gologPaddedE 42 2 = [52, 50] ∧
    gologPaddedE 0 3 = [48, 48, 48] := by
  have hlen : (gologPaddedE value width).length =
      max width (intDigitsL value).length := by
    unfold gologPaddedE
    by_cases h : width ≤ (intDigitsL value).length
    · rw [ite_eq_left h]
      rw [Nat.max_eq_right h]
    · rw [ite_eq_right h]
      simp only [List.length_append, List.length_replicate]
      rw [Nat.max_eq_left (by omega : (intDigitsL value).length ≤ width)]
      omega
  have hshort : width ≤ (intDigitsL value).length →
      gologPaddedE value width = intDigitsL value := by
    intro h
    unfold gologPaddedE
    rw [ite_eq_left h]
  have hlong : (intDigitsL value).length < width →
      gologPaddedE value width =
        List.replicate (width - (intDigitsL value).length) 48 ++
          intDigitsL value := by
    intro h
    have hnot : ¬ width ≤ (intDigitsL value).length := by omega
    unfold gologPaddedE
    rw [ite_eq_right hnot]
  have hmem : ∀ c ∈ intDigitsL value, c ∈ gologPaddedE value width := by
    intro c hc
    by_cases h : width ≤ (intDigitsL value).length
    · rw [hshort h]; exact hc
    · have hgt : (intDigitsL value).length < width := by omega
      rw [hlong hgt]
      exact List.mem_append_right _ hc
  exact ⟨hlen, hshort, hlong, hmem, by decide, by decide, by decide, by decide⟩

end GoLogMoreE

/-! ## `gobytesx.x` — reader size and remaining-length relation -/

namespace GoBytesXMoreE

def readerSizeE (size : Nat) : Nat := size

/-- `bytes.Reader.Len`: remaining bytes, saturating at zero. -/
def readerLenE (size index : Nat) : Nat := size - index

theorem gobytesx_reader_size_laws (size index : Nat) :
    readerSizeE size = size ∧
    readerLenE size index ≤ readerSizeE size ∧
    (readerLenE size index = 0 ↔ size ≤ index) ∧
    (index ≤ size → readerLenE size index = size - index) ∧
    readerLenE 10 3 = 7 ∧
    readerLenE 10 10 = 0 ∧
    readerLenE 10 12 = 0 ∧
    readerSizeE 10 = 10 := by
  unfold readerSizeE readerLenE
  refine ⟨rfl, Nat.sub_le size index, ?_, fun _ => rfl, by decide, by decide, by decide, rfl⟩
  constructor
  · intro h
    exact Nat.le_of_sub_eq_zero h
  · intro h
    exact Nat.sub_eq_zero_of_le h

end GoBytesXMoreE

/-! ## `gorand.x` — exponential branch and Int31n rejection bound -/

namespace GoRandMoreE

/-- `gorand_rand_exp_float64`: `u = 0 -> 0`, else `-log(1-u)`. -/
def expFloat64E (logFn : Int → Int) (u : Int) : Int :=
  if u = 0 then 0 else - logFn (1 - u)

theorem gorand_exp_float64_contract (logFn : Int → Int) (u : Int) :
    expFloat64E logFn 0 = 0 ∧
    (u ≠ 0 → expFloat64E logFn u = - logFn (1 - u)) ∧
    expFloat64E (fun x => x) 5 = 4 := by
  refine ⟨?_, ?_, by decide⟩
  · simp [expFloat64E]
  · intro hu
    unfold expFloat64E
    rw [ite_eq_right hu]

/-- Rejection bound in the non-power-of-two `gorand_rand_int31n` loop:
    `remainder = (2147483647 % n + 1) % n`, `bound = 2147483647 - remainder`. -/
def gorandRejectBound (n : Nat) : Nat :=
  let remainder := (2147483647 % n + 1) % n
  2147483647 - remainder

theorem gorand_reject_bound_laws (n : Nat) (hn : 1 ≤ n)
    (hle : n ≤ 2147483648) :
    gorandRejectBound n + 1 = n * (2147483648 / n) ∧
    (gorandRejectBound n + 1) % n = 0 ∧
    gorandRejectBound n + 1 ≤ 2147483648 ∧
    gorandRejectBound n < 2147483648 ∧
    n ≤ gorandRejectBound n + 1 := by
  have hrem : (2147483647 % n + 1) % n = 2147483648 % n := by
    rw [Nat.add_mod]
    simp
  have hb : gorandRejectBound n = 2147483647 - 2147483648 % n := by
    unfold gorandRejectBound
    rw [hrem]
  have hdm := Nat.div_add_mod 2147483648 n
  have hmodlt : 2147483648 % n < n := Nat.mod_lt _ (by omega)
  have hsub : 2147483647 - 2147483648 % n + 1 = 2147483648 - 2147483648 % n := by omega
  have hprod : 2147483648 - 2147483648 % n = n * (2147483648 / n) := by omega
  have hdivpos : 1 ≤ 2147483648 / n := by
    apply (Nat.le_div_iff_mul_le (by omega : 0 < n)).mpr
    omega
  have hprodpos : n ≤ n * (2147483648 / n) := by
    have hm := Nat.mul_le_mul_left n hdivpos
    omega
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · omega
  · rw [show gorandRejectBound n + 1 = n * (2147483648 / n) by omega]
    exact Nat.mul_mod_right n _
  · omega
  · omega
  · omega

end GoRandMoreE

/-! ## `gowinffi.x` — error codes, library cache, lazy proc, raw-call arity -/

namespace GoWinFfiMoreE

def lowerAsciiL (l : List Nat) : List Nat :=
  l.map (fun c => if 65 ≤ c ∧ c ≤ 90 then c + 32 else c)

def libFieldLower (l : List Nat) : Option Nat :=
  if l = strC "kernel32.dll" ∨ l = strC "kernel32" then some 0
  else if l = strC "ws2_32.dll" ∨ l = strC "ws2_32" then some 1
  else if l = strC "mswsock.dll" ∨ l = strC "mswsock" then some 2
  else if l = strC "iphlpapi.dll" ∨ l = strC "iphlpapi" then some 3
  else if l = strC "crypt32.dll" ∨ l = strC "crypt32" then some 4
  else if l = strC "advapi32.dll" ∨ l = strC "advapi32" then some 5
  else if l = strC "netapi32.dll" ∨ l = strC "netapi32" then some 6
  else if l = strC "dnsapi.dll" ∨ l = strC "dnsapi" then some 7
  else if l = strC "userenv.dll" ∨ l = strC "userenv" then some 8
  else if l = strC "shell32.dll" ∨ l = strC "shell32" then some 9
  else none

/-- Recognised DLL alias field (`none` means not in the named cache). -/
def libFieldE (lib : List Nat) : Option Nat :=
  libFieldLower (lowerAsciiL lib)

def canonicalLibNameE : Nat → List Nat
  | 0 => strC "kernel32.dll"
  | 1 => strC "ws2_32.dll"
  | 2 => strC "mswsock.dll"
  | 3 => strC "iphlpapi.dll"
  | 4 => strC "crypt32.dll"
  | 5 => strC "advapi32.dll"
  | 6 => strC "netapi32.dll"
  | 7 => strC "dnsapi.dll"
  | 8 => strC "userenv.dll"
  | 9 => strC "shell32.dll"
  | _ => []

/-- `gowinffi_api` lookup-failure code: zero last error becomes 127. -/
def apiErrorCodeE (status lastErr : Nat) : Nat :=
  if status = 0 then 0
  else if lastErr = 0 then 127
  else lastErr

/-- `gowinffi_last_error`: zero succeeds, nonzero yields that code. -/
def lastErrorE (code : Nat) : Except Nat Unit :=
  if code = 0 then .ok () else .error code

theorem gowinffi_error_defaults :
    (∀ status lastErr, apiErrorCodeE status lastErr = 0 ↔ status = 0) ∧
    (∀ status lastErr, status ≠ 0 → lastErr = 0 →
      apiErrorCodeE status lastErr = 127) ∧
    (∀ status lastErr, status ≠ 0 → lastErr ≠ 0 →
      apiErrorCodeE status lastErr = lastErr) ∧
    (∀ code, lastErrorE code = .ok () ↔ code = 0) ∧
    (∀ code, code ≠ 0 → lastErrorE code = .error code) ∧
    apiErrorCodeE 5 3 = 3 ∧
    apiErrorCodeE 5 0 = 127 ∧
    apiErrorCodeE 0 0 = 0 := by
  have h1 : ∀ status lastErr, apiErrorCodeE status lastErr = 0 ↔ status = 0 := by
    intro status lastErr
    unfold apiErrorCodeE
    by_cases hs : status = 0
    · rw [ite_eq_left hs]
      constructor
      · intro _; exact hs
      · intro _; rfl
    · rw [ite_eq_right hs]
      by_cases he : lastErr = 0
      · rw [ite_eq_left he]
        constructor
        · intro h; exact absurd h (by decide)
        · intro h; exact absurd h hs
      · rw [ite_eq_right he]
        constructor
        · intro h; exact absurd h he
        · intro h; exact absurd h hs
  have h2 : ∀ status lastErr, status ≠ 0 → lastErr = 0 →
      apiErrorCodeE status lastErr = 127 := by
    intro status lastErr hs he
    unfold apiErrorCodeE
    rw [ite_eq_right hs, ite_eq_left he]
  have h3 : ∀ status lastErr, status ≠ 0 → lastErr ≠ 0 →
      apiErrorCodeE status lastErr = lastErr := by
    intro status lastErr hs he
    unfold apiErrorCodeE
    rw [ite_eq_right hs, ite_eq_right he]
  have h4 : ∀ code, lastErrorE code = .ok () ↔ code = 0 := by
    intro code
    unfold lastErrorE
    by_cases hc : code = 0
    · rw [ite_eq_left hc]; simp [hc]
    · rw [ite_eq_right hc]
      constructor
      · intro h; cases h
      · intro h; exact absurd h hc
  have h5 : ∀ code, code ≠ 0 → lastErrorE code = .error code := by
    intro code hc
    unfold lastErrorE
    rw [ite_eq_right hc]
  exact ⟨h1, h2, h3, h4, h5, by decide, by decide, by decide⟩

theorem gowinffi_library_alias_classification :
    libFieldE (strC "KERNEL32.DLL") = some 0 ∧
    libFieldE (strC "kernel32") = some 0 ∧
    libFieldE (strC "WS2_32") = some 1 ∧
    libFieldE (strC "mswsock") = some 2 ∧
    libFieldE (strC "IpHlpApi.dll") = some 3 ∧
    libFieldE (strC "crypt32") = some 4 ∧
    libFieldE (strC "ADVAPI32.DLL") = some 5 ∧
    libFieldE (strC "netapi32") = some 6 ∧
    libFieldE (strC "dnsapi.dll") = some 7 ∧
    libFieldE (strC "userenv") = some 8 ∧
    libFieldE (strC "Shell32.Dll") = some 9 ∧
    libFieldE (strC "user32.dll") = none := by
  decide

structure LibStateE where
  get : Nat → Nat

def cacheSetE (st : LibStateE) (i v : Nat) : LibStateE :=
  { get := fun j => if j = i then v else st.get j }

/-- `gowinffi_library_in_state`: cached recognized DLLs avoid reloading; an
    uncached recognized DLL is loaded by its canonical `.dll` name and stored;
    unknown names load directly without touching the cache. -/
def libCacheE (st : LibStateE) (lib : List Nat)
    (load : List Nat → Nat) : Nat × Bool × LibStateE :=
  match libFieldE lib with
  | some i =>
      if st.get i = 0 then
        let v := load (canonicalLibNameE i)
        (v, true, cacheSetE st i v)
      else (st.get i, false, st)
  | none => (load lib, true, st)

theorem gowinffi_library_cache_laws (st : LibStateE) (lib : List Nat)
    (load : List Nat → Nat) (i : Nat) :
    (libFieldE lib = some i → st.get i ≠ 0 →
      libCacheE st lib load = (st.get i, false, st)) ∧
    (libFieldE lib = some i → st.get i = 0 →
      libCacheE st lib load =
        (load (canonicalLibNameE i), true,
          cacheSetE st i (load (canonicalLibNameE i)))) ∧
    (libFieldE lib = none → libCacheE st lib load = (load lib, true, st)) ∧
    (∀ j, (cacheSetE st i (load (canonicalLibNameE i))).get j =
      if j = i then load (canonicalLibNameE i) else st.get j) ∧
    canonicalLibNameE 0 = strC "kernel32.dll" ∧
    canonicalLibNameE 9 = strC "shell32.dll" := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide⟩
  · intro hf hc
    have hnot0 : ¬ st.get i = 0 := by omega
    simp [libCacheE, hf, hnot0]
  · intro hf hz
    simp [libCacheE, hf, hz]
  · intro hf
    simp [libCacheE, hf]
  · intro j
    simp [cacheSetE]

structure LazyProcE where
  dllName : List Nat
  name : List Nat
  handle : Nat
  address : Nat
  resolved : Bool
  deriving DecidableEq, Repr

/-- `gowinffi_lazy_proc_addr`: cached resolved proc wins; otherwise load (if
    handle is zero), lookup by name, and cache the resolved address. -/
def lazyProcAddrE (load : List Nat → Nat)
    (lookup : Nat → List Nat → Option Nat)
    (p : LazyProcE) : Except Nat (Nat × LazyProcE) :=
  if p.resolved ∧ p.address ≠ 0 then .ok (p.address, p)
  else
    let h := if p.handle = 0 then load p.dllName else p.handle
    match lookup h p.name with
    | some addr =>
        let p1 := if p.handle = 0 then { p with handle := h } else p
        .ok (addr, { p1 with address := addr, resolved := true })
    | none => .error 127

theorem gowinffi_lazy_proc_contract
    (load : List Nat → Nat) (lookup : Nat → List Nat → Option Nat)
    (p : LazyProcE) :
    (p.resolved = true → p.address ≠ 0 →
      lazyProcAddrE load lookup p = .ok (p.address, p)) ∧
    (¬ (p.resolved = true ∧ p.address ≠ 0) → p.handle ≠ 0 →
      (∀ addr, lookup p.handle p.name = some addr →
        lazyProcAddrE load lookup p =
          .ok (addr, { p with address := addr, resolved := true })) ∧
      (lookup p.handle p.name = none →
        lazyProcAddrE load lookup p = .error 127)) ∧
    (¬ (p.resolved = true ∧ p.address ≠ 0) → p.handle = 0 →
      (∀ addr, lookup (load p.dllName) p.name = some addr →
        lazyProcAddrE load lookup p =
          .ok (addr, { dllName := p.dllName, name := p.name,
                       handle := load p.dllName, address := addr,
                       resolved := true })) ∧
      (lookup (load p.dllName) p.name = none →
        lazyProcAddrE load lookup p = .error 127)) := by
  have hres : p.resolved = true → p.address ≠ 0 →
      lazyProcAddrE load lookup p = .ok (p.address, p) := by
    intro hr ha
    unfold lazyProcAddrE
    rw [ite_eq_left ⟨hr, ha⟩]
  have hnot : ¬ (p.resolved = true ∧ p.address ≠ 0) →
      ¬ (p.resolved ∧ p.address ≠ 0) := by
    intro hnr hc
    exact hnr ⟨hc.1, hc.2⟩
  refine ⟨hres, ?_, ?_⟩
  · intro hnr hh
    constructor
    · intro addr hlu
      have hnot' := hnot hnr
      simp [lazyProcAddrE, hnot', hh, hlu]
    · intro hlu
      have hnot' := hnot hnr
      simp [lazyProcAddrE, hnot', hh, hlu]
  · intro hnr hz
    constructor
    · intro addr hlu
      have hnot' := hnot hnr
      simp [lazyProcAddrE, hnot', hz, hlu]
    · intro hlu
      have hnot' := hnot hnr
      simp [lazyProcAddrE, hnot', hz, hlu]

/-- Raw-call arity bucket selected by `gowinffi_call_raw` (9/10/12/15/18). -/
def callRawBucketE (n : Nat) : Except Nat Nat :=
  if n > 18 then .error 87
  else if n ≤ 9 then .ok 9
  else if n ≤ 10 then .ok 10
  else if n ≤ 12 then .ok 12
  else if n ≤ 15 then .ok 15
  else .ok 18

theorem gowinffi_call_raw_arity_buckets :
    (∀ n, 18 < n → callRawBucketE n = .error 87) ∧
    (∀ n, n ≤ 9 → callRawBucketE n = .ok 9) ∧
    (∀ n, 10 ≤ n → n ≤ 10 → callRawBucketE n = .ok 10) ∧
    (∀ n, 11 ≤ n → n ≤ 12 → callRawBucketE n = .ok 12) ∧
    (∀ n, 13 ≤ n → n ≤ 15 → callRawBucketE n = .ok 15) ∧
    (∀ n, 16 ≤ n → n ≤ 18 → callRawBucketE n = .ok 18) ∧
    callRawBucketE 0 = .ok 9 ∧
    callRawBucketE 9 = .ok 9 ∧
    callRawBucketE 10 = .ok 10 ∧
    callRawBucketE 11 = .ok 12 ∧
    callRawBucketE 12 = .ok 12 ∧
    callRawBucketE 13 = .ok 15 ∧
    callRawBucketE 15 = .ok 15 ∧
    callRawBucketE 16 = .ok 18 ∧
    callRawBucketE 18 = .ok 18 ∧
    callRawBucketE 19 = .error 87 := by
  have hgt : ∀ n, 18 < n → callRawBucketE n = .error 87 := by
    intro n hn
    unfold callRawBucketE
    rw [ite_eq_left hn]
  have hle9 : ∀ n, n ≤ 9 → callRawBucketE n = .ok 9 := by
    intro n hn
    unfold callRawBucketE
    have hn18 : ¬ 18 < n := by omega
    rw [ite_eq_right hn18, ite_eq_left hn]
  have h10 : ∀ n, 10 ≤ n → n ≤ 10 → callRawBucketE n = .ok 10 := by
    intro n h1 h2
    unfold callRawBucketE
    have hn18 : ¬ 18 < n := by omega
    have hn9 : ¬ n ≤ 9 := by omega
    rw [ite_eq_right hn18, ite_eq_right hn9, ite_eq_left h2]
  have h12 : ∀ n, 11 ≤ n → n ≤ 12 → callRawBucketE n = .ok 12 := by
    intro n h1 h2
    unfold callRawBucketE
    have hn18 : ¬ 18 < n := by omega
    have hn9 : ¬ n ≤ 9 := by omega
    have hn10 : ¬ n ≤ 10 := by omega
    rw [ite_eq_right hn18, ite_eq_right hn9, ite_eq_right hn10, ite_eq_left h2]
  have h15 : ∀ n, 13 ≤ n → n ≤ 15 → callRawBucketE n = .ok 15 := by
    intro n h1 h2
    unfold callRawBucketE
    have hn18 : ¬ 18 < n := by omega
    have hn9 : ¬ n ≤ 9 := by omega
    have hn10 : ¬ n ≤ 10 := by omega
    have hn12 : ¬ n ≤ 12 := by omega
    rw [ite_eq_right hn18, ite_eq_right hn9, ite_eq_right hn10,
      ite_eq_right hn12, ite_eq_left h2]
  have h18 : ∀ n, 16 ≤ n → n ≤ 18 → callRawBucketE n = .ok 18 := by
    intro n h1 h2
    unfold callRawBucketE
    have hn18 : ¬ 18 < n := by omega
    have hn9 : ¬ n ≤ 9 := by omega
    have hn10 : ¬ n ≤ 10 := by omega
    have hn12 : ¬ n ≤ 12 := by omega
    have hn15 : ¬ n ≤ 15 := by omega
    rw [ite_eq_right hn18, ite_eq_right hn9, ite_eq_right hn10,
      ite_eq_right hn12, ite_eq_right hn15]
  refine ⟨hgt, hle9, h10, h12, h15, h18,
    by simp [callRawBucketE], by simp [callRawBucketE],
    by simp [callRawBucketE], by simp [callRawBucketE],
    by simp [callRawBucketE], by simp [callRawBucketE],
    by simp [callRawBucketE], by simp [callRawBucketE],
    by simp [callRawBucketE], by simp [callRawBucketE]⟩


end GoWinFfiMoreE

/-! ## Shared Win32 error-code fallback -/

/-- Win32 error-code fallback used by many wrappers: a zero `errno` is replaced
    by a function-specific default code. -/
def winCodeOrE (code dflt : Nat) : Nat :=
  if code = 0 then dflt else code

/-! ## `gosyswin.x` — error fallbacks, SetFileTime, DuplicateHandle, DeviceIoControl -/

namespace GoSysWinMoreE

theorem gosyswin_error_fallback_contract (code dflt : Nat) :
    winCodeOrE 0 dflt = dflt ∧
    (code ≠ 0 → winCodeOrE code dflt = code) ∧
    (dflt ≠ 0 → winCodeOrE code dflt ≠ 0) ∧
    winCodeOrE 5 6 = 5 ∧
    winCodeOrE 0 6 = 6 ∧
    winCodeOrE 0 1 = 1 ∧
    winCodeOrE 0 2 = 2 ∧
    winCodeOrE 0 18 = 18 ∧
    winCodeOrE 0 87 = 87 := by
  have h0 : winCodeOrE 0 dflt = dflt := by
    unfold winCodeOrE
    rw [ite_eq_left rfl]
  have hnz : code ≠ 0 → winCodeOrE code dflt = code := by
    intro hc
    unfold winCodeOrE
    rw [ite_eq_right hc]
  have hpos : dflt ≠ 0 → winCodeOrE code dflt ≠ 0 := by
    intro hd
    unfold winCodeOrE
    by_cases hc : code = 0
    · rw [ite_eq_left hc]; exact hd
    · rw [ite_eq_right hc]; exact hc
  exact ⟨h0, hnz, hpos, by decide, by decide, by decide, by decide, by decide, by decide⟩

/-- Option-to-pointer selection for `SetFileTime`: `some` allocates a pointer,
    `none` passes a null pointer. -/
def setFilePtrE (alloc : Nat → Nat) : Option Nat → Nat
  | some v => alloc v
  | none => 0

def setFileTimeResultE (r1 errno : Nat) : Except Nat Unit :=
  if r1 ≠ 0 then .ok ()
  else .error (winCodeOrE errno 6)

theorem gosyswin_set_file_time_laws (alloc : Nat → Nat)
    (halloc : ∀ v, alloc v ≠ 0) (c : Option Nat)
    (r1 errno : Nat) :
    (setFilePtrE alloc c = 0 ↔ c = none) ∧
    (∀ v, c = some v → setFilePtrE alloc c = alloc v ∧ setFilePtrE alloc c ≠ 0) ∧
    (setFilePtrE alloc none = 0) ∧
    (r1 ≠ 0 → setFileTimeResultE r1 errno = .ok ()) ∧
    (r1 = 0 → errno = 0 → setFileTimeResultE r1 errno = .error 6) ∧
    (r1 = 0 → errno ≠ 0 → setFileTimeResultE r1 errno = .error errno) := by
  have hptr0 : setFilePtrE alloc c = 0 ↔ c = none := by
    cases c with
    | none => simp [setFilePtrE]
    | some v =>
      simp only [setFilePtrE]
      constructor
      · intro h; exact absurd h (halloc v)
      · intro h; exact nomatch h
  refine ⟨hptr0, ?_, rfl, ?_, ?_, ?_⟩
  · intro v hv
    subst hv
    exact ⟨rfl, halloc v⟩
  · intro hr
    unfold setFileTimeResultE
    rw [ite_eq_left hr]
  · intro h0 he
    unfold setFileTimeResultE
    rw [ite_eq_right (by omega : ¬ r1 ≠ 0)]
    rw [he]
    unfold winCodeOrE
    rw [ite_eq_left rfl]
  · intro h0 he
    unfold setFileTimeResultE
    rw [ite_eq_right (by omega : ¬ r1 ≠ 0)]
    unfold winCodeOrE
    rw [ite_eq_right he]

/-- `DuplicateHandle`: `inherit_handle` maps to 1/0, and zero `r1` fails
    with `win_error_code(errno)` defaulting to 6. -/
def dupInheritE (b : Bool) : Nat := if b then 1 else 0

def dupResultE (r1 errno dupVal : Nat) : Except Nat Nat :=
  if r1 = 0 then .error (winCodeOrE errno 6) else .ok dupVal

theorem gosyswin_duplicate_handle_laws (b : Bool) (r1 errno dupVal : Nat) :
    dupInheritE true = 1 ∧
    dupInheritE false = 0 ∧
    dupInheritE b ≤ 1 ∧
    (dupInheritE b ≠ 0 ↔ b = true) ∧
    (r1 ≠ 0 → dupResultE r1 errno dupVal = .ok dupVal) ∧
    (r1 = 0 → errno = 0 → dupResultE r1 errno dupVal = .error 6) ∧
    (r1 = 0 → errno ≠ 0 → dupResultE r1 errno dupVal = .error errno) := by
  have hin : dupInheritE true = 1 ∧ dupInheritE false = 0 ∧
      dupInheritE b ≤ 1 ∧ (dupInheritE b ≠ 0 ↔ b = true) := by
    cases b <;> simp [dupInheritE]
  refine ⟨hin.1, hin.2.1, hin.2.2.1, hin.2.2.2, ?_, ?_, ?_⟩
  · intro hr
    unfold dupResultE
    rw [ite_eq_right hr]
  · intro h0 he
    unfold dupResultE
    rw [ite_eq_left h0]
    rw [he]
    unfold winCodeOrE
    rw [ite_eq_left rfl]
  · intro h0 he
    unfold dupResultE
    rw [ite_eq_left h0]
    unfold winCodeOrE
    rw [ite_eq_right he]

/-- `DeviceIoControl`: output bytes are read only when `r1 != 0` and the
    returned byte count is positive; zero `r1` fails with default errno 6. -/
def dioDataE (r1 returned : Nat) (read : Nat → List Nat) : List Nat :=
  if r1 ≠ 0 ∧ returned > 0 then read returned else []

def dioResultE (r1 returned errno : Nat) (read : Nat → List Nat) :
    Except Nat (List Nat) :=
  if r1 = 0 then .error (winCodeOrE errno 6)
  else .ok (dioDataE r1 returned read)

theorem gosyswin_device_io_control_laws (r1 returned errno : Nat)
    (read : Nat → List Nat) :
    (r1 = 0 → dioDataE r1 returned read = []) ∧
    (returned = 0 → dioDataE r1 returned read = []) ∧
    (r1 ≠ 0 → returned > 0 → dioDataE r1 returned read = read returned) ∧
    (r1 = 0 →
      dioResultE r1 returned errno read = .error (winCodeOrE errno 6)) ∧
    (r1 ≠ 0 →
      dioResultE r1 returned errno read = .ok (dioDataE r1 returned read)) := by
  have h1 : r1 = 0 → dioDataE r1 returned read = [] := by
    intro h0
    unfold dioDataE
    have hnot : ¬ (r1 ≠ 0 ∧ returned > 0) := by intro hh; exact hh.1 h0
    rw [ite_eq_right hnot]
  have h2 : returned = 0 → dioDataE r1 returned read = [] := by
    intro hz
    unfold dioDataE
    have hnot : ¬ (r1 ≠ 0 ∧ returned > 0) := by intro hh; omega
    rw [ite_eq_right hnot]
  have h3 : r1 ≠ 0 → returned > 0 → dioDataE r1 returned read = read returned := by
    intro hr hp
    unfold dioDataE
    rw [ite_eq_left ⟨hr, hp⟩]
  have h4 : r1 = 0 →
      dioResultE r1 returned errno read = .error (winCodeOrE errno 6) := by
    intro h0
    unfold dioResultE
    rw [ite_eq_left h0]
  have h5 : r1 ≠ 0 →
      dioResultE r1 returned errno read = .ok (dioDataE r1 returned read) := by
    intro hr
    unfold dioResultE
    rw [ite_eq_right (by omega : ¬ r1 = 0)]
  exact ⟨h1, h2, h3, h4, h5⟩

/-- `GetProcessTimes` reads four 8-byte FILETIMEs from a 32-byte buffer. -/
def processTimesFieldsE : List (Nat × Nat) :=
  [(0, 8), (8, 8), (16, 8), (24, 8)]

theorem gosyswin_process_times_layout_laws :
    processTimesFieldsE = [(0, 8), (8, 8), (16, 8), (24, 8)] ∧
    processTimesFieldsE.map (fun f => f.1) = [0, 8, 16, 24] ∧
    processTimesFieldsE.length = 4 ∧
    (∀ f ∈ processTimesFieldsE, f.2 = 8 ∧ f.1 + f.2 ≤ 32) := by
  refine ⟨rfl, rfl, rfl, ?_⟩
  intro f hf
  simp [processTimesFieldsE] at hf
  rcases hf with rfl | rfl | rfl | rfl <;> decide

end GoSysWinMoreE

/-! ## `gosyswin2.x` — retry policies, token sizes, wrapper and layout laws -/

namespace GoSysWin2MoreE

/-- TranslateName/GetUserNameEx retry decision: at most 4 attempts and only
    on ERROR_INSUFFICIENT_BUFFER (122) or ERROR_MORE_DATA (234). -/
def nameRetryE (attemptBefore errno : Nat) : Bool :=
  decide (attemptBefore + 1 < 4) ∧ (errno = 122 ∨ errno = 234)

/-- GetUserProfileDirectory retry decision: at most 5 attempts and only on
    ERROR_INSUFFICIENT_BUFFER (122). -/
def profileRetryE (attemptBefore errno : Nat) : Bool :=
  decide (attemptBefore + 1 < 5) ∧ errno = 122

theorem gosyswin2_name_retry_laws :
    (∀ a, a < 3 → nameRetryE a 122 = true ∧ nameRetryE a 234 = true) ∧
    nameRetryE 2 234 = true ∧
    (∀ a, 3 ≤ a → nameRetryE a 122 = false) ∧
    nameRetryE 3 122 = false ∧
    (∀ a e, e ≠ 122 → e ≠ 234 → nameRetryE a e = false) ∧
    (∀ e, nameRetryE 0 e = true ↔ (e = 122 ∨ e = 234)) := by
  have h1 : ∀ a, a < 3 → nameRetryE a 122 = true ∧ nameRetryE a 234 = true := by
    intro a ha
    have hlt : a + 1 < 4 := by omega
    simp [nameRetryE, hlt]
  have h3 : ∀ a, 3 ≤ a → nameRetryE a 122 = false := by
    intro a ha
    have hge : ¬ a + 1 < 4 := by omega
    simp [nameRetryE, hge]
  have h4 : ∀ a e, e ≠ 122 → e ≠ 234 → nameRetryE a e = false := by
    intro a e h122 h234
    simp [nameRetryE, h122, h234]
  have hiff : ∀ e, nameRetryE 0 e = true ↔ (e = 122 ∨ e = 234) := by
    intro e
    unfold nameRetryE
    simp
  exact ⟨h1, by decide, h3, by decide, h4, hiff⟩

theorem gosyswin2_profile_retry_laws :
    (∀ a, a < 4 → profileRetryE a 122 = true) ∧
    profileRetryE 3 122 = true ∧
    profileRetryE 4 122 = false ∧
    (∀ a, 4 ≤ a → profileRetryE a 122 = false) ∧
    (∀ a, profileRetryE a 234 = false) ∧
    (∀ a e, profileRetryE a e = true ↔ a + 1 < 5 ∧ e = 122) := by
  have h1 : ∀ a, a < 4 → profileRetryE a 122 = true := by
    intro a ha
    have hlt : a + 1 < 5 := by omega
    simp [profileRetryE, hlt]
  have h4 : ∀ a, 4 ≤ a → profileRetryE a 122 = false := by
    intro a ha
    have hge : ¬ a + 1 < 5 := by omega
    simp [profileRetryE, hge]
  have h234 : ∀ a, profileRetryE a 234 = false := by
    intro a; simp [profileRetryE]
  have hiff : ∀ a e, profileRetryE a e = true ↔ a + 1 < 5 ∧ e = 122 := by
    intro a e
    unfold profileRetryE
    by_cases h : a + 1 < 5
    · simp [h]
    · simp [h]
  exact ⟨h1, by decide, by decide, h4, h234, hiff⟩

/-- `gosyswin2_token_information_native` result size clamp: positive
    returned sizes within capacity are kept, otherwise capacity is used. -/
def tokenInfoSizeE (capacity returned : Nat) : Nat :=
  if returned > 0 ∧ returned ≤ capacity then returned else capacity

theorem gosyswin2_token_info_size_laws (capacity returned : Nat) :
    tokenInfoSizeE capacity returned ≤ capacity ∧
    (returned > 0 → returned ≤ capacity →
      tokenInfoSizeE capacity returned = returned) ∧
    (returned = 0 ∨ capacity < returned →
      tokenInfoSizeE capacity returned = capacity) ∧
    tokenInfoSizeE 256 0 = 256 ∧
    tokenInfoSizeE 256 64 = 64 ∧
    tokenInfoSizeE 256 256 = 256 ∧
    tokenInfoSizeE 256 300 = 256 := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · unfold tokenInfoSizeE
    by_cases h : returned > 0 ∧ returned ≤ capacity
    · rw [ite_eq_left h]; exact h.2
    · rw [ite_eq_right h]; exact Nat.le_refl capacity
  · intro h1 h2
    unfold tokenInfoSizeE
    rw [ite_eq_left ⟨h1, h2⟩]
  · intro h
    unfold tokenInfoSizeE
    have hn : ¬ (returned > 0 ∧ returned ≤ capacity) := by
      rcases h with h0 | hgt
      · omega
      · omega
    rw [ite_eq_right hn]

/-- Error classification for `ConvertStringSidToSidW` and
    `ConvertSidToStringSidW`: failure with zero errno becomes code 1337. -/
def sidConvertResultE (ok : Bool) (errno : Nat) : Except Nat Unit :=
  if ok then .ok () else .error (winCodeOrE errno 1337)

theorem gosyswin2_convert_sid_error_laws (errno : Nat) :
    (∀ e, sidConvertResultE true e = .ok ()) ∧
    sidConvertResultE false 0 = .error 1337 ∧
    (errno ≠ 0 → sidConvertResultE false errno = .error errno) ∧
    winCodeOrE 0 1337 = 1337 ∧
    (∀ c, c ≠ 0 → winCodeOrE c 1337 = c) := by
  have hok : ∀ e, sidConvertResultE true e = .ok () := by
    intro e; simp [sidConvertResultE]
  have hz : sidConvertResultE false 0 = .error 1337 := by
    simp [sidConvertResultE, winCodeOrE]
  have hnz : errno ≠ 0 → sidConvertResultE false errno = .error errno := by
    intro he
    simp [sidConvertResultE, winCodeOrE, he]
  have hd0 : winCodeOrE 0 1337 = 1337 := by
    unfold winCodeOrE; rw [ite_eq_left rfl]
  have hdn : ∀ c, c ≠ 0 → winCodeOrE c 1337 = c := by
    intro c hc
    unfold winCodeOrE; rw [ite_eq_right hc]
  exact ⟨hok, hz, hnz, hd0, hdn⟩

/-- `gosyswin2_translate_account_name` ignores its `init_size` parameter and
    delegates directly to `gosyswin2_translate_name`. -/
def translateAccountNameE
    (translateName : List Nat → Nat → Nat → Option (List Nat))
    (username : List Nat) (fromFmt toFmt _initSize : Nat) :
    Option (List Nat) :=
  translateName username fromFmt toFmt

theorem gosyswin2_translate_account_name_ignores_init_size
    (tr : List Nat → Nat → Nat → Option (List Nat))
    (username : List Nat) (fromFmt toFmt s1 s2 : Nat) :
    translateAccountNameE tr username fromFmt toFmt s1 =
      translateAccountNameE tr username fromFmt toFmt s2 ∧
    translateAccountNameE tr username fromFmt toFmt s1 =
      tr username fromFmt toFmt := by
  simp [translateAccountNameE]

/-- `TokenUser == 1` and `TokenPrimaryGroup == 5`, with the SID pointer at
    offset 0 and attributes at offset 8 of the TOKEN_USER buffer. -/
def tokenUserClassE : Nat := 1
def tokenPrimaryGroupClassE : Nat := 5

def tokenUserE (readPtr : Nat → Nat → Nat) (readU32 : Nat → Nat → Nat)
    (sidOf : Nat → Nat) (buffer : Nat) : Nat × Nat :=
  (sidOf (readPtr buffer 0), readU32 buffer 8)

def tokenPrimaryGroupE (readPtr : Nat → Nat → Nat) (sidOf : Nat → Nat)
    (buffer : Nat) : Nat :=
  sidOf (readPtr buffer 0)

theorem gosyswin2_token_user_layout_laws
    (readPtr : Nat → Nat → Nat) (readU32 : Nat → Nat → Nat)
    (sidOf : Nat → Nat) (buffer : Nat) :
    tokenUserClassE = 1 ∧
    tokenPrimaryGroupClassE = 5 ∧
    (tokenUserE readPtr readU32 sidOf buffer).1 = sidOf (readPtr buffer 0) ∧
    (tokenUserE readPtr readU32 sidOf buffer).2 = readU32 buffer 8 ∧
    tokenPrimaryGroupE readPtr sidOf buffer = sidOf (readPtr buffer 0) ∧
    0 + 8 ≤ 12 ∧ 8 + 4 ≤ 12 := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, by decide, by decide⟩

end GoSysWin2MoreE

end XDesign.Stdlib.CompatGoMoreE
