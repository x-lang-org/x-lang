/-
  XDesign.Stdlib.SysDebugMore
  ---------------------------
  Lean 4 models and machine-checked laws for the pure portions of ten
  extended standard library modules in `stdlib/ext/system/` and
  `stdlib/ext/debug/`:

  * `stdlib/ext/system/binmax.x`      (binary field sizes/encoders/decoders,
                                       writer/reader state, append)
  * `stdlib/ext/system/buildinfo.x`   (Go build-info magic scan, ULEB128 and
                                       uvarint sizes, tab splitter, modinfo
                                       line/replacement state, blob admission)
  * `stdlib/ext/system/rcover.x`      (uniform unsupported coverage error)
  * `stdlib/ext/system/goplugin.x`    (dlopen/dlsym/dlclose result contracts)
  * `stdlib/ext/system/synctest.x`    (real-time sleep/wait traces and test
                                       cleanup result)
  * `stdlib/ext/debug/testx.x`        (prefix/suffix assertions and error-kind
                                       assertion contract)
  * `stdlib/ext/debug/profile.x`      (runtime status decoding, sample skip
                                       and CPU delta arithmetic)
  * `stdlib/ext/debug/progressx.x`    (progress-node state transitions)
  * `stdlib/ext/debug/rmetrics.x`     (metric descriptions, GC pause bucket
                                       histogram, value read dispatch)
  * `stdlib/ext/debug/rdebug.x`       (build-info conversion/formatting, GC
                                       quantile indexing/stats, config setters,
                                       insertion sort membership)

  Conventions
  * `Bytes` and `Str` are `List Nat` of byte/character codes; `cstr` lowers
    an ASCII string literal to that representation.
  * `XRes`/`XErr` model X `Result<T, Error>` and `Error` with the source's
    `ErrorKind` numeric codes (`errors.x:65-80`).  Runtime FFI, panics,
    globals, file descriptors and allocation are abstracted as extra
    parameters or state-transition results; each such gap is listed in
    `formal/ProofLedgerSysDebugMore.md`.
  * Existing proofs in `StdlibDebugFormats.lean` (hexdump/elf/pe/macho/dwarf/
    plan9obj/objcx/stacktrace/zigdebug) and the baseline shims in
    `StdlibExtMop.lean` are not repeated; this file proves deeper
    round-trip, ordering, gating and effect-contract laws.
  * Uses only `import Init`; no Mathlib, no unfinished proofs, no
    user-declared assumptions, and no compiler-evaluation tactics.
-/
import Init

namespace XDesign.Stdlib.SysDebugMore

abbrev Bytes := List Nat
abbrev Str := List Nat

def cstr (s : String) : Str := s.toList.map (fun c => c.toNat)

/-! ## 0. Shared error model -/

/-- The twelve `ErrorKind` constructors of `stdlib/core/lang/errors.x:8-21`. -/
inductive ErrorKind where
  | notFound
  | permissionDenied
  | alreadyExists
  | invalidInput
  | invalidData
  | outOfRange
  | unsupported
  | interrupted
  | wouldBlock
  | ioFailure
  | invalidState
  | other
  deriving DecidableEq

/-- Numeric codes from `errors_kind_code` (`errors.x:65-80`). -/
def errorKindCode : ErrorKind → Nat
  | .notFound => 0
  | .permissionDenied => 1
  | .alreadyExists => 2
  | .invalidInput => 3
  | .invalidData => 4
  | .outOfRange => 5
  | .unsupported => 6
  | .interrupted => 7
  | .wouldBlock => 8
  | .ioFailure => 9
  | .invalidState => 10
  | .other => 11

/-- Inverse mapping from `errors_kind_from_code` (`errors.x:82-95`); the
    source's final fallback returns `other`. -/
def errorKindFromCode : Nat → ErrorKind
  | 0 => .notFound
  | 1 => .permissionDenied
  | 2 => .alreadyExists
  | 3 => .invalidInput
  | 4 => .invalidData
  | 5 => .outOfRange
  | 6 => .unsupported
  | 7 => .interrupted
  | 8 => .wouldBlock
  | 9 => .ioFailure
  | 10 => .invalidState
  | _ => .other

structure XErr where
  kind : ErrorKind
  message : Str
  deriving DecidableEq

abbrev XRes (α : Type) := Except XErr α

def mkErr (kind : ErrorKind) (message : Str) : XErr := { kind := kind, message := message }

def errFromRuntime (status : Nat) (message : Str) : XErr :=
  { kind := errorKindFromCode (status - 1), message := message }

theorem errorKindCode_lt_12 (k : ErrorKind) : errorKindCode k < 12 := by
  cases k <;> decide

theorem errorKindFromCode_code (k : ErrorKind) :
    errorKindFromCode (errorKindCode k) = k := by
  cases k <;> rfl

/-! ## 1. binmax.x — field codecs, width limits, writer/reader state -/

namespace Binmax

/-- Little-endian byte decomposition of `value` into `width` bytes (low byte
    first); matches the `shift += 8` branch of `binmax_append`
    (`binmax.x:49-61`). -/
def leBytes : Nat → Nat → Bytes
  | _, 0 => []
  | v, w + 1 => (v % 256) :: leBytes (v / 256) w

def binmaxEncode (big : Bool) (v w : Nat) : Bytes :=
  if big then (leBytes v w).reverse else leBytes v w

def decLEList : Bytes → Nat
  | [] => 0
  | b :: bs => (b % 256) + 256 * decLEList bs

def decBEList : Bytes → Nat
  | [] => 0
  | b :: bs => (b % 256) * 256 ^ bs.length + decBEList bs

def sliceChunk (data : Bytes) (off w : Nat) : Bytes := (data.drop off).take w

def binSmallMsg : Str := cstr "binary: buffer too small"

def binmaxDecode (big : Bool) (data : Bytes) (off w : Nat) : XRes Nat :=
  if off + w > data.length then Except.error (mkErr .invalidData binSmallMsg)
  else Except.ok (if big then decBEList (sliceChunk data off w)
                  else decLEList (sliceChunk data off w))

theorem leBytes_length (v w : Nat) : (leBytes v w).length = w := by
  induction w generalizing v with
  | zero => rfl
  | succ w ih => simp [leBytes, ih]

theorem decLEList_leBytes (v w : Nat) (hv : v < 256 ^ w) :
    decLEList (leBytes v w) = v := by
  induction w generalizing v with
  | zero =>
      have hv0 : v = 0 := by
        simp at hv
        omega
      subst hv0
      rfl
  | succ w ih =>
      have hpow : 256 ^ (w + 1) = 256 ^ w * 256 := Nat.pow_succ 256 w
      have hdiv : v / 256 < 256 ^ w := by
        rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 256)]
        rw [hpow] at hv
        exact hv
      have hmod : (v % 256) % 256 = v % 256 :=
        Nat.mod_eq_of_lt (Nat.mod_lt v (by decide))
      simp only [leBytes, decLEList, hmod]
      rw [ih (v / 256) hdiv]
      exact Nat.mod_add_div v 256

theorem decLEList_append (l1 l2 : Bytes) :
    decLEList (l1 ++ l2) = decLEList l1 + 256 ^ l1.length * decLEList l2 := by
  induction l1 with
  | nil => simp [decLEList]
  | cons b bs ih =>
      simp only [List.cons_append, decLEList, List.length_cons, ih, Nat.pow_succ]
      rw [Nat.left_distrib]
      rw [← Nat.mul_assoc 256 (256 ^ bs.length) (decLEList l2)]
      rw [Nat.mul_comm 256 (256 ^ bs.length)]
      rw [← Nat.add_assoc]

theorem decBEList_eq_decLEList_reverse (l : Bytes) :
    decBEList l = decLEList l.reverse := by
  induction l with
  | nil => rfl
  | cons b bs ih =>
      simp only [decBEList, List.reverse_cons, decLEList_append, List.length_reverse]
      rw [ih]
      have hsingle : decLEList [b] = b % 256 := by simp [decLEList]
      rw [hsingle, Nat.mul_comm (b % 256) (256 ^ bs.length), Nat.add_comm]

theorem binmaxEncode_roundtrip_le (v w : Nat) (hv : v < 256 ^ w) :
    binmaxDecode false (binmaxEncode false v w) 0 w = Except.ok v := by
  unfold binmaxDecode binmaxEncode
  simp only [Bool.false_eq_true, ite_false]
  have hlen : (leBytes v w).length = w := leBytes_length v w
  have hguard : ¬ (0 + w > (leBytes v w).length) := by rw [hlen]; omega
  simp only [hguard, ite_false]
  have hchunk : sliceChunk (leBytes v w) 0 w = leBytes v w := by
    unfold sliceChunk
    simp only [List.drop_zero]
    exact List.take_of_length_le (by rw [hlen]; omega)
  rw [hchunk, decLEList_leBytes v w hv]

theorem binmaxEncode_roundtrip_be (v w : Nat) (hv : v < 256 ^ w) :
    binmaxDecode true (binmaxEncode true v w) 0 w = Except.ok v := by
  unfold binmaxDecode binmaxEncode
  simp only [ite_true]
  have hlen : ((leBytes v w).reverse).length = w := by
    rw [List.length_reverse, leBytes_length]
  have hguard : ¬ (0 + w > ((leBytes v w).reverse).length) := by rw [hlen]; omega
  simp only [hguard, ite_false]
  have hchunk : sliceChunk ((leBytes v w).reverse) 0 w = (leBytes v w).reverse := by
    unfold sliceChunk
    simp only [List.drop_zero]
    exact List.take_of_length_le (by rw [hlen]; omega)
  rw [hchunk, decBEList_eq_decLEList_reverse, List.reverse_reverse]
  exact congrArg Except.ok (decLEList_leBytes v w hv)

theorem decLEList_lt (l : Bytes) : decLEList l < 256 ^ l.length := by
  induction l with
  | nil => simp [decLEList]
  | cons b bs ih =>
      simp only [decLEList, List.length_cons, Nat.pow_succ]
      have hb : b % 256 < 256 := Nat.mod_lt b (by decide)
      have hdec : decLEList bs + 1 ≤ 256 ^ bs.length := by omega
      have hmul : 256 * (decLEList bs + 1) ≤ 256 * (256 ^ bs.length) :=
        Nat.mul_le_mul_left 256 hdec
      rw [Nat.mul_add] at hmul
      have hmul' : 256 * decLEList bs + 256 ≤ 256 ^ bs.length * 256 := by
        rw [Nat.mul_comm (256 ^ bs.length) 256]
        simpa using hmul
      omega

theorem binmaxDecode_ok_lt (big : Bool) (data : Bytes) (off w v : Nat)
    (h : binmaxDecode big data off w = Except.ok v) : v < 256 ^ w := by
  unfold binmaxDecode at h
  by_cases hguard : off + w > data.length
  · simp only [hguard, ite_true] at h
    cases h
  · simp only [hguard, ite_false] at h
    have hval : (if big then decBEList (sliceChunk data off w)
                 else decLEList (sliceChunk data off w)) = v := Except.ok.inj h
    have hchunkLen : (sliceChunk data off w).length = w := by
      unfold sliceChunk
      rw [List.length_take, List.length_drop]
      omega
    rw [← hval]
    by_cases hbig : big = true
    · subst hbig
      simp only [ite_true]
      have hrev := decLEList_lt (sliceChunk data off w).reverse
      rw [List.length_reverse, hchunkLen] at hrev
      rw [decBEList_eq_decLEList_reverse]
      exact hrev
    · have hfalse : big = false := by cases big <;> simp_all
      subst hfalse
      simp only [Bool.false_eq_true, ite_false]
      have hlt := decLEList_lt (sliceChunk data off w)
      rwa [hchunkLen] at hlt

/-- Width-type limits for `binmax`'s fixed-width codes: successful decodes
    stay below `256 ^ width` for 1/2/4/8-byte fields. -/
theorem binmax_type_width_limits :
    (∀ (big : Bool) (data : Bytes) (off v : Nat),
      binmaxDecode big data off 1 = Except.ok v → v < 256) ∧
    (∀ (big : Bool) (data : Bytes) (off v : Nat),
      binmaxDecode big data off 2 = Except.ok v → v < 65536) ∧
    (∀ (big : Bool) (data : Bytes) (off v : Nat),
      binmaxDecode big data off 4 = Except.ok v → v < 4294967296) ∧
    (∀ (big : Bool) (data : Bytes) (off v : Nat),
      binmaxDecode big data off 8 = Except.ok v → v < 18446744073709551616) := by
  have h1 : (256 : Nat) = 256 ^ 1 := by decide
  have h2 : (65536 : Nat) = 256 ^ 2 := by decide
  have h4 : (4294967296 : Nat) = 256 ^ 4 := by decide
  have h8 : (18446744073709551616 : Nat) = 256 ^ 8 := by decide
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro big data off v h
    have hv := binmaxDecode_ok_lt big data off 1 v h
    omega
  · intro big data off v h
    have hv := binmaxDecode_ok_lt big data off 2 v h
    omega
  · intro big data off v h
    have hv := binmaxDecode_ok_lt big data off 4 v h
    omega
  · intro big data off v h
    have hv := binmaxDecode_ok_lt big data off 8 v h
    omega

structure BinWriter where
  big : Bool
  out : Bytes

structure BinReader where
  big : Bool
  data : Bytes
  pos : Nat

def writerWriteInt (wr : BinWriter) (value width : Nat) : XRes Unit × BinWriter :=
  (Except.ok (), { wr with out := wr.out ++ binmaxEncode wr.big value width })

def readerReadInt (rd : BinReader) (width : Nat) : XRes Nat × BinReader :=
  match binmaxDecode rd.big rd.data rd.pos width with
  | Except.ok v => (Except.ok v, { rd with pos := rd.pos + width })
  | Except.error e => (Except.error e, rd)

theorem binmaxWriterReader_spec :
    (∀ (wr : BinWriter) (value width : Nat),
      let res := writerWriteInt wr value width
      res.1 = Except.ok () ∧
      (res.2.out).length = wr.out.length + width ∧
      (res.2.out).take wr.out.length = wr.out) ∧
    (∀ (rd : BinReader) (v width : Nat) (_hv : v < 256 ^ width),
      let enc := binmaxEncode rd.big v width
      let rd0 := { rd with data := enc, pos := 0 }
      (readerReadInt rd0 width).1 = Except.ok v ∧
      (readerReadInt rd0 width).2.pos = width) := by
  have henc : ∀ (big : Bool) (v w : Nat), (binmaxEncode big v w).length = w := by
    intro big v w
    unfold binmaxEncode
    by_cases h : big = true
    · subst h
      simp only [ite_true, List.length_reverse, leBytes_length]
    · have hf : big = false := by cases big <;> simp_all
      subst hf
      simp only [Bool.false_eq_true, ite_false, leBytes_length]
  constructor
  · intro wr value width
    simp only [writerWriteInt]
    refine ⟨trivial, ?_, ?_⟩
    · rw [List.length_append, henc]
    · exact List.take_left
  · intro rd v width hv
    have hrt : binmaxDecode rd.big (binmaxEncode rd.big v width) 0 width = Except.ok v := by
      cases hbig : rd.big with
      | false => simpa [hbig] using binmaxEncode_roundtrip_le v width hv
      | true => simpa [hbig] using binmaxEncode_roundtrip_be v width hv
    simp [readerReadInt, hrt]

end Binmax

/-! ## 2. buildinfo.x — magic scan, ULEB128, tab fields, modinfo state, header gates -/

namespace Buildinfo

def biMagic : Bytes :=
  [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58]

/-- `buildinfo_bytes_match` (`buildinfo.x:103-112`). -/
def matchBytes (data : Bytes) (off : Nat) : Bytes → Bool
  | [] => true
  | p :: ps =>
      if data.getD off 0 % 256 = p then matchBytes data (off + 1) ps else false

/-- `buildinfo_find_magic` (`buildinfo.x:37-54`), with fuel bounded by
    `data.length + 1` so the scan covers every admissible offset. -/
def findMagicAux : Nat → Bytes → Nat → Int
  | 0, _, _ => -1
  | fuel + 1, data, i =>
      if i + 14 > data.length then -1
      else if matchBytes data i biMagic then (i : Int)
      else findMagicAux fuel data (i + 1)

def findMagic (data : Bytes) : Int := findMagicAux (data.length + 1) data 0

theorem matchBytes_true_iff (data : Bytes) (off : Nat) (pat : Bytes) :
    matchBytes data off pat = true ↔
      ∀ k, k < pat.length → data.getD (off + k) 0 % 256 = pat.getD k 0 := by
  induction pat generalizing off with
  | nil =>
      simp [matchBytes]
  | cons p ps ih =>
      simp only [matchBytes]
      by_cases h : data.getD off 0 % 256 = p
      · simp only [h, ite_true]
        rw [ih (off + 1)]
        constructor
        · intro hrest k hk
          cases k with
          | zero => simpa using h
          | succ k =>
              have hk' : k < ps.length := by simp at hk; omega
              have h1 := hrest k hk'
              have hidx : off + (k + 1) = (off + 1) + k := by omega
              rw [hidx]
              simpa using h1
        · intro hall k hk
          have h1 := hall (k + 1) (by simp; omega)
          have hidx : off + (k + 1) = (off + 1) + k := by omega
          have h2 : data.getD ((off + 1) + k) 0 % 256 = ps.getD k 0 := by
            rw [← hidx]
            simpa using h1
          exact h2
      · simp only [h, ite_false]
        constructor
        · intro hfalse
          cases hfalse
        · intro hall
          have h0 := hall 0 (by simp)
          simp only [Nat.add_zero] at h0
          exact absurd h0 h

theorem findMagic_sound (data : Bytes) (h : 0 ≤ findMagic data) :
    matchBytes data (findMagic data).toNat biMagic = true ∧
      (findMagic data).toNat + 14 ≤ data.length := by
  have aux : ∀ (fuel : Nat) (i : Nat) (r : Int),
      findMagicAux fuel data i = r → 0 ≤ r →
      matchBytes data r.toNat biMagic = true ∧ r.toNat + 14 ≤ data.length := by
    intro fuel
    induction fuel with
    | zero =>
        intro i r hf hr
        simp [findMagicAux] at hf
        omega
    | succ fuel ih =>
        intro i r hf hr
        unfold findMagicAux at hf
        by_cases hguard : i + 14 > data.length
        · simp only [hguard, ite_true] at hf
          omega
        · simp only [hguard, ite_false] at hf
          by_cases hm : matchBytes data i biMagic = true
          · simp only [hm, ite_true] at hf
            subst hf
            have hri : ((i : Int)).toNat = i := by simp
            rw [hri]
            exact ⟨hm, by omega⟩
          · have hmf : matchBytes data i biMagic = false := by
              cases hval : matchBytes data i biMagic <;> simp_all
            simp only [hmf] at hf
            exact ih (i + 1) r hf hr
  exact aux (data.length + 1) 0 (findMagic data) rfl h

/-- `buildinfo_split_tabs` (`buildinfo.x:85-101`): split on tab, drop CR/LF,
    and emit a final (possibly empty) field. -/
def splitTabsGo (cur : Str) : Str → List Str
  | [] => [cur]
  | c :: cs =>
      if c = 9 then cur :: splitTabsGo [] cs
      else if c = 10 ∨ c = 13 then splitTabsGo cur cs
      else splitTabsGo (cur ++ [c]) cs

def splitTabs (s : Str) : List Str := splitTabsGo [] s

theorem splitTabs_trailing_tab (s : Str) :
    splitTabs (s ++ [9]) = splitTabs s ++ [[]] := by
  have go_tab : ∀ (cur : Str) (t : Str),
      splitTabsGo cur (t ++ [9]) = splitTabsGo cur t ++ [[]] := by
    intro cur t
    induction t generalizing cur with
    | nil => simp [splitTabsGo]
    | cons c cs ih =>
        rw [List.cons_append]
        by_cases h9 : c = 9
        · subst h9
          simp only [splitTabsGo, ite_true]
          rw [ih []]
          simp [List.cons_append]
        · by_cases hnl : c = 10 ∨ c = 13
          · simp [splitTabsGo, h9, hnl, ih cur]
          · simp [splitTabsGo, h9, hnl, ih (cur ++ [c])]
  unfold splitTabs
  exact go_tab [] s

theorem splitTabs_skips_newlines (s : Str) :
    splitTabs ([10] ++ s) = splitTabs s ∧ splitTabs ([13] ++ s) = splitTabs s := by
  constructor <;> simp [splitTabs, splitTabsGo]

/-- `buildinfo_uleb128` (`buildinfo.x:56-69`) over the suffix starting at
    `off`; continuation bits consume 7 bits per byte. -/
def ulebFrom (l : Bytes) (shift value : Nat) : Nat :=
  match l with
  | [] => value
  | b :: bs =>
      let b := b % 256
      let value' := value + (b % 128) * 2 ^ shift
      if b / 128 = 0 then value' else ulebFrom bs (shift + 7) value'

def uleb128 (data : Bytes) (off : Nat) : Nat := ulebFrom (data.drop off) 0 0

theorem uleb128_one_byte (b : Nat) (hb : b < 128) :
    uleb128 [b] 0 = b := by
  have term : ∀ (x : Nat) (bs : Bytes) (shift value : Nat), x < 128 →
      ulebFrom (x :: bs) shift value = value + x * 2 ^ shift := by
    intro x bs shift value hx
    simp only [ulebFrom]
    have h1 : x % 256 = x := Nat.mod_eq_of_lt (by omega)
    have h2 : x % 128 = x := Nat.mod_eq_of_lt hx
    have h3 : x / 128 = 0 := Nat.div_eq_of_lt hx
    rw [h1, h2, h3]
    simp
  unfold uleb128
  simp only [List.drop_zero, term b [] 0 0 hb]
  simp

theorem uleb128_two_bytes (b0 b1 : Nat) (h0a : 128 ≤ b0) (h0b : b0 < 256)
    (h1 : b1 < 128) :
    uleb128 [b0, b1] 0 = (b0 - 128) + b1 * 128 := by
  have term : ∀ (x : Nat) (bs : Bytes) (shift value : Nat), x < 128 →
      ulebFrom (x :: bs) shift value = value + x * 2 ^ shift := by
    intro x bs shift value hx
    simp only [ulebFrom]
    have ha : x % 256 = x := Nat.mod_eq_of_lt (by omega)
    have hb : x % 128 = x := Nat.mod_eq_of_lt hx
    have hc : x / 128 = 0 := Nat.div_eq_of_lt hx
    rw [ha, hb, hc]
    simp
  have cont : ∀ (x : Nat) (bs : Bytes) (shift value : Nat),
      128 ≤ x → x < 256 →
      ulebFrom (x :: bs) shift value =
        ulebFrom bs (shift + 7) (value + (x - 128) * 2 ^ shift) := by
    intro x bs shift value hxa hxb
    simp only [ulebFrom]
    have ha : x % 256 = x := Nat.mod_eq_of_lt hxb
    have hb : x % 128 = x - 128 := by omega
    have hc : x / 128 = 1 := by omega
    rw [ha, hb, hc]
    simp
  unfold uleb128
  simp only [List.drop_zero]
  rw [cont b0 [b1] 0 0 h0a h0b]
  rw [term b1 [] 7 (0 + (b0 - 128) * 2 ^ 0) h1]
  simp

/-- `buildinfo_uvarint_size` (`buildinfo.x:71-83`): number of bytes scanned
    until a terminator byte or the end of the slice. -/
def uvarintSizeFrom : Bytes → Nat
  | [] => 0
  | b :: bs =>
      let b := b % 256
      if b / 128 = 0 then 1 else 1 + uvarintSizeFrom bs

def uvarintSize (data : Bytes) (off : Nat) : Nat :=
  uvarintSizeFrom (data.drop off)

theorem uvarintSize_bounds :
    (∀ l : Bytes, uvarintSizeFrom l ≤ l.length) ∧
    (∀ l : Bytes, l ≠ [] → 0 < uvarintSizeFrom l) := by
  constructor
  · intro l
    induction l with
    | nil => simp [uvarintSizeFrom]
    | cons b bs ih =>
        simp only [uvarintSizeFrom, List.length_cons]
        by_cases h : (b % 256) / 128 = 0
        · simp only [h, ite_true]; omega
        · simp only [h, ite_false]; omega
  · intro l hl
    cases l with
    | nil => exact absurd rfl hl
    | cons b bs =>
        simp only [uvarintSizeFrom]
        by_cases h : (b % 256) / 128 = 0
        · simp only [h, ite_true]; omega
        · simp only [h, ite_false]; omega

abbrev Tag := Str
def sMod : Tag := [109, 111, 100]
def sDep : Tag := [100, 101, 112]
def sArrow : Tag := [61, 62]
def sPath : Tag := [112, 97, 116, 104]
def sBuild : Tag := [98, 117, 105, 108, 100]

structure BMod where
  path : Str
  version : Str
  sum : Str
  rpath : Str
  rversion : Str
  rsum : Str
  deriving DecidableEq

structure BIState where
  path : Str
  main : BMod
  deps : List BMod
  settings : List (Str × Str)
  pending : Bool
  depIndex : Option Nat
  deriving DecidableEq

def bEmptyMod : BMod :=
  { path := [], version := [], sum := [], rpath := [], rversion := [], rsum := [] }

def biInitial : BIState :=
  { path := [], main := bEmptyMod, deps := [], settings := [], pending := false,
    depIndex := none }

def listSetAt {α : Type} : Nat → α → List α → List α
  | _, _, [] => []
  | 0, v, _ :: xs => v :: xs
  | n + 1, v, x :: xs => x :: listSetAt n v xs

def splitFirstEqAux (pre : Str) : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      if c = 61 then some (pre, cs) else splitFirstEqAux (pre ++ [c]) cs

def splitFirstEq (kv : Str) : Option (Str × Str) := splitFirstEqAux [] kv

/-- Line processor for `buildinfo_parse_modinfo` (`buildinfo.x:114-187`).
    `dep_index = -1` is represented as `none`; every other index is `some`. -/
def biProcessParts (st : BIState) : List Tag → BIState
  | [] => st
  | tag :: rest =>
      let isResetTag := tag = sMod ∨ tag = sDep ∨ tag = sArrow
      let base := if isResetTag then st else { st with pending := false, depIndex := none }
      if tag = sPath then
        match rest with
        | p :: _ => { base with path := p }
        | [] => base
      else if tag = sMod then
        match rest with
        | p :: v :: su :: _ =>
            { base with
              main := { path := p, version := v, sum := su, rpath := [], rversion := [], rsum := [] },
              pending := true, depIndex := none }
        | _ => base
      else if tag = sDep then
        match rest with
        | p :: v :: su :: _ =>
            let m : BMod :=
              { path := p, version := v, sum := su, rpath := [], rversion := [], rsum := [] }
            { base with deps := base.deps ++ [m], pending := true, depIndex := some base.deps.length }
        | _ => base
      else if tag = sArrow then
        match rest with
        | rp :: rv :: rs :: _ =>
            if base.pending then
              match base.depIndex with
              | some idx =>
                  { base with
                    deps := listSetAt idx
                      { (base.deps.getD idx bEmptyMod) with
                        rpath := rp, rversion := rv, rsum := rs }
                      base.deps,
                    pending := false, depIndex := none }
              | none =>
                  { base with
                    main := { base.main with rpath := rp, rversion := rv, rsum := rs },
                    pending := false, depIndex := none }
            else { base with pending := false, depIndex := none }
        | _ => base
      else if tag = sBuild then
        match rest with
        | kv :: _ =>
            match splitFirstEq kv with
            | some (k, v) => { base with settings := base.settings ++ [(k, v)] }
            | none => base
        | [] => base
      else base

def biProcessLine (st : BIState) (line : Str) : BIState :=
  if line = [] then st else biProcessParts st (splitTabs line)

theorem biProcessParts_path (st : BIState) (p : Str) :
    let s := biProcessParts st [sPath, p]
    s.path = p ∧ s.pending = false ∧ s.depIndex = none ∧
    s.main = st.main ∧ s.deps = st.deps ∧ s.settings = st.settings := by
  simp only [biProcessParts, sPath, sMod, sDep, sArrow, sBuild]
  refine ⟨?_, ?_, ?_, ?_, rfl, rfl⟩ <;> simp

theorem biProcessParts_mod (st : BIState) (p v su : Str) :
    let s := biProcessParts st [sMod, p, v, su]
    s.main.path = p ∧ s.main.version = v ∧ s.main.sum = su ∧
    s.main.rpath = [] ∧ s.main.rversion = [] ∧ s.main.rsum = [] ∧
    s.pending = true ∧ s.depIndex = none ∧ s.path = st.path ∧
    s.deps = st.deps ∧ s.settings = st.settings := by
  simp only [biProcessParts, sPath, sMod, sDep, sArrow, sBuild]
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_⟩ <;> simp

theorem biProcessParts_dep_arrow (st : BIState) (p v su rp rv rs : Str) :
    let s1 := biProcessParts st [sDep, p, v, su]
    let s2 := biProcessParts s1 [sArrow, rp, rv, rs]
    s2.pending = false ∧ s2.depIndex = none ∧
    s2.deps.length = st.deps.length + 1 ∧
    (s2.deps.getD st.deps.length bEmptyMod).path = p ∧
    (s2.deps.getD st.deps.length bEmptyMod).version = v ∧
    (s2.deps.getD st.deps.length bEmptyMod).sum = su ∧
    (s2.deps.getD st.deps.length bEmptyMod).rpath = rp ∧
    (s2.deps.getD st.deps.length bEmptyMod).rversion = rv ∧
    (s2.deps.getD st.deps.length bEmptyMod).rsum = rs ∧
    s2.main = st.main := by
  have hset : ∀ {α : Type} (xs : List α) (v x : α),
      listSetAt xs.length v (xs ++ [x]) = xs ++ [v] := by
    intro α xs v x
    induction xs with
    | nil => rfl
    | cons a as ih =>
        simp only [List.length_cons, List.cons_append, listSetAt, ih]
  simp [biProcessParts, sPath, sMod, sDep, sArrow, hset]

theorem biProcessParts_build (st : BIState) (k v : Str)
    (hk : ∀ c ∈ k, c ≠ 61) :
    let s := biProcessParts st [sBuild, k ++ 61 :: v]
    s.settings = st.settings ++ [(k, v)] ∧ s.pending = false ∧ s.depIndex = none ∧
    s.main = st.main ∧ s.deps = st.deps ∧ s.path = st.path := by
  have aux : ∀ (pre k v : Str), (∀ c ∈ k, c ≠ 61) →
      splitFirstEqAux pre (k ++ 61 :: v) = some (pre ++ k, v) := by
    intro pre k v hk'
    induction k generalizing pre with
    | nil => simp [splitFirstEqAux]
    | cons c cs ih =>
        have hc : c ≠ 61 := hk' c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ 61 := by
          intro x hx
          exact hk' x (by simp [hx])
        have htail : (c :: cs) ++ 61 :: v = c :: (cs ++ 61 :: v) := by simp
        rw [htail]
        simp only [splitFirstEqAux, hc, ite_false]
        rw [ih (pre ++ [c]) hcs]
        congr 2
        simp
  have hsplit : splitFirstEq (k ++ 61 :: v) = some (k, v) := by
    unfold splitFirstEq
    simpa using aux [] k v hk
  simp [biProcessParts, sPath, sMod, sDep, sArrow, sBuild, hsplit]

def biNotGoMsg : Str := cstr "buildinfo: not a Go executable"
def biTruncHeaderMsg : Str := cstr "buildinfo: truncated header"
def biPtrMsg : Str :=
  cstr "buildinfo: pointer-format build info is not supported without image base"

structure BIHeader where
  offset : Nat
  flags : Nat
  deriving DecidableEq

/-- Admission gates of `buildinfo_parse_blob` (`buildinfo.x:189-201`):
    magic search, 32-byte header window and flags bit 1 (pointer format). -/
def biAdmitHeader (data : Bytes) : XRes BIHeader :=
  let off := findMagic data
  if off < 0 then Except.error (mkErr .invalidData biNotGoMsg)
  else
    let o := off.toNat
    if o + 32 > data.length then Except.error (mkErr .invalidData biTruncHeaderMsg)
    else
      let flags := data.getD (o + 15) 0 % 256
      if flags &&& 2 = 0 then Except.error (mkErr .invalidData biPtrMsg)
      else Except.ok { offset := o, flags := flags }

theorem biAdmitHeader_spec :
    (∀ data : Bytes, findMagic data < 0 →
      biAdmitHeader data = Except.error (mkErr .invalidData biNotGoMsg)) ∧
    (∀ (data : Bytes) (off : Nat), findMagic data = (off : Int) →
      off + 32 > data.length →
      biAdmitHeader data = Except.error (mkErr .invalidData biTruncHeaderMsg)) ∧
    (∀ (data : Bytes) (off : Nat), findMagic data = (off : Int) →
      off + 32 ≤ data.length →
      (data.getD (off + 15) 0 % 256) &&& 2 = 0 →
      biAdmitHeader data = Except.error (mkErr .invalidData biPtrMsg)) ∧
    (∀ (data : Bytes) (off : Nat), findMagic data = (off : Int) →
      off + 32 ≤ data.length →
      (data.getD (off + 15) 0 % 256) &&& 2 ≠ 0 →
      biAdmitHeader data = Except.ok
        { offset := off, flags := data.getD (off + 15) 0 % 256 }) := by
  constructor
  · intro data h
    simp [biAdmitHeader, h]
  · constructor
    · intro data off h htrunc
      have hnotneg : ¬ (off : Int) < 0 := by omega
      simp [biAdmitHeader, h, hnotneg, htrunc]
    · constructor
      · intro data off h hfit hflags
        have htoNat : (off : Int).toNat = off := by simp
        have hnotneg : ¬ (off : Int) < 0 := by omega
        have hnotgt : ¬ off + 32 > data.length := by omega
        simp only [biAdmitHeader, h, htoNat, hnotneg, hnotgt, hflags, ite_false, ite_true]
      · intro data off h hfit hflags
        have htoNat : (off : Int).toNat = off := by simp
        have hnotneg : ¬ (off : Int) < 0 := by omega
        have hnotgt : ¬ off + 32 > data.length := by omega
        simp only [biAdmitHeader, h, htoNat, hnotneg, hnotgt, hflags, ite_false]

end Buildinfo

/-! ## 3. rcover.x — uniform coverage-unsupported error -/

namespace Rcover

def rcoverMsg : Str :=
  cstr "runtime/coverage: program not built with -cover (no coverage data available)"

def rcoverNoDataError : XErr := mkErr .unsupported rcoverMsg

def clearCounters : XRes Unit := Except.error rcoverNoDataError
def writeCounters (_handle : Nat) : XRes Unit := Except.error rcoverNoDataError
def writeCountersDir (_dir : Str) : XRes Unit := Except.error rcoverNoDataError
def writeMeta (_handle : Nat) : XRes Unit := Except.error rcoverNoDataError
def writeMetaDir (_dir : Str) : XRes Unit := Except.error rcoverNoDataError

theorem rcover_spec :
    clearCounters = Except.error rcoverNoDataError ∧
    (∀ h, writeCounters h = Except.error rcoverNoDataError) ∧
    (∀ d, writeCountersDir d = Except.error rcoverNoDataError) ∧
    (∀ h, writeMeta h = Except.error rcoverNoDataError) ∧
    (∀ d, writeMetaDir d = Except.error rcoverNoDataError) ∧
    rcoverNoDataError.kind = ErrorKind.unsupported ∧
    errorKindCode rcoverNoDataError.kind = 6 ∧
    rcoverMsg.length > 0 := by
  exact ⟨rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl,
    rfl, rfl, by decide⟩

end Rcover

/-! ## 4. goplugin.x — dynamic-loading result and call contracts -/

namespace Goplugin

structure GoPlugin where
  handle : Nat
  path : Str
  deriving DecidableEq

structure GoPluginSymbol where
  address : Nat
  deriving DecidableEq

def openErrorPrefix : Str := cstr "plugin.Open(\""
def openErrorSuffix : Str := cstr "\"): cannot open shared object"
def lookupClosedMsg : Str := cstr "plugin: plugin is closed"
def lookupMissingPrefix : Str := cstr "plugin: symbol "
def lookupMissingSuffix : Str := cstr " not found in plugin "
def closeFailPrefix : Str := cstr "plugin: failed to close "

def pluginOpenErrorMsg (path : Str) : Str :=
  openErrorPrefix ++ path ++ openErrorSuffix

def lookupMissingMsg (path name : Str) : Str :=
  lookupMissingPrefix ++ name ++ lookupMissingSuffix ++ path

def closeFailMsg (path : Str) : Str := closeFailPrefix ++ path

/-- `goplugin_open` (`goplugin.x:28-36`), returning the result and the number
    of `dlopen` runtime calls (always one). -/
def gopluginOpen (dlopen : Str → Nat) (path : Str) : XRes GoPlugin × Nat :=
  let h := dlopen path
  if h = 0 then
    (Except.error (mkErr .notFound (pluginOpenErrorMsg path)), 1)
  else
    (Except.ok { handle := h, path := path }, 1)

/-- `goplugin_lookup` (`goplugin.x:38-51`), returning the result and the
    number of `dlsym` calls (zero exactly for a closed handle). -/
def gopluginLookup (dlsym : Nat → Str → Nat) (p : GoPlugin) (name : Str) :
    XRes GoPluginSymbol × Nat :=
  if p.handle = 0 then
    (Except.error (mkErr .invalidState lookupClosedMsg), 0)
  else
    let addr := dlsym p.handle name
    if addr = 0 then
      (Except.error (mkErr .notFound (lookupMissingMsg p.path name)), 1)
    else
      (Except.ok { address := addr }, 1)

/-- `goplugin_close` (`goplugin.x:53-64`), returning the result and the
    number of `dlclose` calls (zero for an already-closed handle). -/
def gopluginClose (dlclose : Nat → Nat) (p : GoPlugin) : XRes Unit × Nat :=
  if p.handle = 0 then (Except.ok (), 0)
  else
    let status := dlclose p.handle
    if status = 0 then (Except.ok (), 1)
    else (Except.error (mkErr .other (closeFailMsg p.path)), 1)

theorem goplugin_open_spec :
    (∀ (dlopen : Str → Nat) (path : Str), (gopluginOpen dlopen path).2 = 1) ∧
    (∀ (dlopen : Str → Nat) (path : Str), dlopen path = 0 →
      (gopluginOpen dlopen path).1 =
        Except.error (mkErr .notFound (pluginOpenErrorMsg path))) ∧
    (∀ (dlopen : Str → Nat) (path : Str), dlopen path ≠ 0 →
      (gopluginOpen dlopen path).1 =
        Except.ok { handle := dlopen path, path := path }) ∧
    (∀ path : Str, (pluginOpenErrorMsg path).length = path.length + 42) ∧
    errorKindCode ErrorKind.notFound = 0 ∧
    errorKindCode ErrorKind.invalidState = 10 ∧
    errorKindCode ErrorKind.other = 11 := by
  refine ⟨?_, ?_, ?_, ?_, rfl, rfl, rfl⟩
  · intro dlopen path
    unfold gopluginOpen
    by_cases h : dlopen path = 0 <;> simp [h]
  · intro dlopen path h
    simp [gopluginOpen, h]
  · intro dlopen path h
    have hne : dlopen path ≠ 0 := h
    simp [gopluginOpen, hne]
  · intro path
    unfold pluginOpenErrorMsg openErrorPrefix openErrorSuffix
    have hp : (cstr "plugin.Open(\"").length = 13 := by decide
    have hs : (cstr "\"): cannot open shared object").length = 29 := by decide
    simp only [List.length_append, hp, hs]
    omega

theorem goplugin_lookup_close_spec :
    (∀ (dlsym : Nat → Str → Nat) (path name : Str),
      gopluginLookup dlsym { handle := 0, path := path } name =
        (Except.error (mkErr .invalidState lookupClosedMsg), 0)) ∧
    (∀ (dlsym : Nat → Str → Nat) (h : Nat) (path name : Str),
      h ≠ 0 → dlsym h name = 0 →
      gopluginLookup dlsym { handle := h, path := path } name =
        (Except.error (mkErr .notFound (lookupMissingMsg path name)), 1)) ∧
    (∀ (dlsym : Nat → Str → Nat) (h : Nat) (path name : Str),
      h ≠ 0 → dlsym h name ≠ 0 →
      gopluginLookup dlsym { handle := h, path := path } name =
        (Except.ok { address := dlsym h name }, 1)) ∧
    (∀ (dlclose : Nat → Nat) (path : Str),
      gopluginClose dlclose { handle := 0, path := path } = (Except.ok (), 0)) ∧
    (∀ (dlclose : Nat → Nat) (h : Nat) (path : Str),
      h ≠ 0 → dlclose h = 0 →
      gopluginClose dlclose { handle := h, path := path } = (Except.ok (), 1)) ∧
    (∀ (dlclose : Nat → Nat) (h : Nat) (path : Str),
      h ≠ 0 → dlclose h ≠ 0 →
      gopluginClose dlclose { handle := h, path := path } =
        (Except.error (mkErr .other (closeFailMsg path)), 1)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro dlsym path name
    simp [gopluginLookup]
  · intro dlsym h path name hh ha
    simp [gopluginLookup, hh, ha]
  · intro dlsym h path name hh ha
    simp [gopluginLookup, hh, ha]
  · intro dlclose path
    simp [gopluginClose]
  · intro dlclose h path hh hst
    simp [gopluginClose, hh, hst]
  · intro dlclose h path hh hst
    simp [gopluginClose, hh, hst]

end Goplugin

/-! ## 5. synctest.x — real-time sleep/wait traces and cleanup result -/

namespace Synctest

inductive RtOp where
  | sleep (ns : Nat)
  | yield
  deriving DecidableEq

def synctestSleep (duration : Nat) : List RtOp := [RtOp.sleep duration]
def synctestWait : List RtOp := [RtOp.yield, RtOp.sleep 0]

theorem synctest_rt_traces :
    (∀ d : Nat, synctestSleep d = [RtOp.sleep d] ∧
      synctestSleep d ≠ [] ∧ (synctestSleep d).length = 1) ∧
    synctestWait = [RtOp.yield, RtOp.sleep 0] ∧
    synctestWait.length = 2 ∧
    synctestWait.head? = some RtOp.yield ∧
    synctestWait.getLast? = some (RtOp.sleep 0) := by
  refine ⟨?_, rfl, rfl, rfl, rfl⟩
  intro d
  exact ⟨rfl, by simp [synctestSleep], rfl⟩

structure SyncState where
  name : Str
  failed : Bool
  deriving DecidableEq

def freshState (name : Str) : SyncState :=
  { name := name, failed := false }

def runCleanups (s : SyncState) : SyncState := s

structure TestOutcome where
  passed : Bool
  state : SyncState
  cleanupsRun : Nat
  deriving DecidableEq

/-- `synctest_test` (`synctest.x:23-28`): run `body` on a fresh state, run
    cleanups once, then report `not failed`. -/
def synctestTest (name : Str) (body cleanups : SyncState → SyncState) :
    TestOutcome :=
  let s1 := body (freshState name)
  let s2 := runCleanups (cleanups s1)
  { passed := !s2.failed, state := s2, cleanupsRun := 1 }

theorem synctest_test_spec :
    (∀ (name : Str) (body cleanups : SyncState → SyncState),
      let out := synctestTest name body cleanups
      out.passed = !(runCleanups (cleanups (body (freshState name)))).failed ∧
      out.state = runCleanups (cleanups (body (freshState name))) ∧
      out.cleanupsRun = 1) ∧
    (∀ (name : Str) (body : SyncState → SyncState),
      (synctestTest name body id).passed = !(body (freshState name)).failed) ∧
    (let failBody : SyncState → SyncState := fun s => { s with failed := true }
     let clearCleanup : SyncState → SyncState := fun s => { s with failed := false }
     (synctestTest [] failBody id).passed = false ∧
     (synctestTest [] failBody clearCleanup).passed = true ∧
     (synctestTest [] id clearCleanup).passed = true) := by
  refine ⟨?_, ?_, ?_⟩
  · intro name body cleanups
    unfold synctestTest runCleanups freshState
    exact ⟨rfl, rfl, rfl⟩
  · intro name body
    simp [synctestTest, runCleanups, freshState]
  · simp [synctestTest, runCleanups, freshState]

end Synctest

/-! ## 6. testx.x — prefix/suffix and error-kind assertions -/

namespace Testx

def isPrefix (pre text : Str) : Bool :=
  decide (text.take pre.length = pre)

def isSuffix (suf text : Str) : Bool :=
  decide (suf.length ≤ text.length ∧
    text.drop (text.length - suf.length) = suf)

theorem isPrefix_true_iff (pre text : Str) :
    isPrefix pre text = true ↔ ∃ rest, text = pre ++ rest := by
  unfold isPrefix
  rw [decide_eq_true_eq]
  constructor
  · intro htake
    refine ⟨text.drop pre.length, ?_⟩
    have hsplit := List.take_append_drop pre.length text
    rw [htake] at hsplit
    exact hsplit.symm
  · rintro ⟨rest, rfl⟩
    simp

theorem isSuffix_true_iff (suf text : Str) :
    isSuffix suf text = true ↔ ∃ pre, text = pre ++ suf := by
  unfold isSuffix
  rw [decide_eq_true_eq]
  constructor
  · rintro ⟨hlen, hdrop⟩
    refine ⟨text.take (text.length - suf.length), ?_⟩
    have hsplit := List.take_append_drop (text.length - suf.length) text
    rw [hdrop] at hsplit
    exact hsplit.symm
  · rintro ⟨pre, rfl⟩
    constructor
    · simp
    · have hlen : (pre ++ suf).length - suf.length = pre.length := by simp
      rw [hlen]
      exact List.drop_left

def okMsg : Str := cstr "expected an error result, got ok"
def mismatchPrefix : Str := cstr "error kind did not match: "

/-- `testx_expect_error` (`testx.x:24-35`): `ok` always fails; an error
    passes exactly when its kind code equals the expected code. -/
def expectErrorKind (isOk : Bool) (actual expected : Nat) (message : Str) :
    Except Str Unit :=
  if isOk then Except.error okMsg
  else if actual ≠ expected then Except.error (mismatchPrefix ++ message)
  else Except.ok ()

theorem testx_expect_error_spec :
    (∀ actual expected message,
      expectErrorKind true actual expected message = Except.error okMsg) ∧
    (∀ actual expected message, actual = expected →
      expectErrorKind false actual expected message = Except.ok ()) ∧
    (∀ actual expected message, actual ≠ expected →
      expectErrorKind false actual expected message =
        Except.error (mismatchPrefix ++ message)) ∧
    (∀ message, (mismatchPrefix ++ message).length =
      mismatchPrefix.length + message.length) ∧
    okMsg.length > 0 := by
  refine ⟨?_, ?_, ?_, ?_, by decide⟩
  · intro actual expected message
    simp [expectErrorKind]
  · intro actual expected message h
    subst h
    simp [expectErrorKind]
  · intro actual expected message h
    simp [expectErrorKind, h]
  · intro message
    rw [List.length_append]

end Testx

/-! ## 7. profile.x — status decoding, sample skip and CPU delta -/

namespace Profile

def profileDecode {α : Type} (status : Nat) (payload : α) (message : Str) :
    XRes α :=
  if status = 0 then Except.ok payload
  else Except.error (errFromRuntime status message)

theorem profileDecode_ok {α : Type} (payload : α) (message : Str) :
    profileDecode 0 payload message = Except.ok payload := by
  simp [profileDecode]

theorem profileDecode_error_kind {α : Type} (k : ErrorKind) (payload : α)
    (message : Str) :
    profileDecode (errorKindCode k + 1) payload message =
      Except.error { kind := k, message := message } := by
  have hne : errorKindCode k + 1 ≠ 0 := by omega
  simp only [profileDecode, hne, ite_false, errFromRuntime]
  have hsub : errorKindCode k + 1 - 1 = errorKindCode k := by omega
  rw [hsub, errorKindFromCode_code k]

def profileSample {α : Type} (capture : Nat → XRes α) (skip : Nat) : XRes α :=
  capture (skip + 1)

def profileCpuDelta (now before : Int) : Int := now - before

theorem profile_helper_laws :
    (∀ (capture : Nat → XRes Unit) (skip : Nat),
      profileSample capture skip = capture (skip + 1)) ∧
    (∀ (now before k : Int),
      profileCpuDelta (now + k) (before + k) = profileCpuDelta now before) ∧
    (∀ a b : Int, profileCpuDelta a b + profileCpuDelta b a = 0) ∧
    (∀ a : Int, profileCpuDelta a a = 0) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro capture skip
    rfl
  · intro now before k
    unfold profileCpuDelta
    omega
  · intro a b
    unfold profileCpuDelta
    omega
  · intro a
    unfold profileCpuDelta
    omega

end Profile

/-! ## 8. progressx.x — progress-node transition laws -/

namespace Progressx

structure ProgressNode where
  name : Str
  completed : Int
  estimatedTotal : Int
  started : Bool
  ended : Bool
  deriving DecidableEq

def newNode (name : Str) (est : Int) : ProgressNode :=
  { name := name, completed := 0, estimatedTotal := est, started := false, ended := false }

def start (n : ProgressNode) : ProgressNode := { n with started := true }
def endNode (n : ProgressNode) : ProgressNode := { n with ended := true }
def completeOne (n : ProgressNode) : ProgressNode :=
  { n with completed := n.completed + 1 }
def setName (n : ProgressNode) (name : Str) : ProgressNode := { n with name := name }
def setCompleted (n : ProgressNode) (count : Int) : ProgressNode :=
  { n with completed := count }
def setEstimated (n : ProgressNode) (count : Int) : ProgressNode :=
  { n with estimatedTotal := count }
def increaseEstimated (n : ProgressNode) (count : Int) : ProgressNode :=
  { n with estimatedTotal := n.estimatedTotal + count }

theorem progressx_start_end_laws (n : ProgressNode) :
    start (start n) = start n ∧
    endNode (endNode n) = endNode n ∧
    start (endNode n) = endNode (start n) ∧
    start (increaseEstimated n 5) = increaseEstimated (start n) 5 ∧
    endNode (setCompleted n 3) = setCompleted (endNode n) 3 := by
  simp [start, endNode, increaseEstimated, setCompleted]

theorem progressx_completeOne_laws (n : ProgressNode) (s : Str) (c : Int) :
    (completeOne n).started = n.started ∧
    (completeOne n).ended = n.ended ∧
    (completeOne n).name = n.name ∧
    (completeOne n).estimatedTotal = n.estimatedTotal ∧
    (completeOne n).completed = n.completed + 1 ∧
    completeOne (setName n s) = setName (completeOne n) s ∧
    completeOne (increaseEstimated n c) = increaseEstimated (completeOne n) c ∧
    increaseEstimated n c = setEstimated n (n.estimatedTotal + c) := by
  simp [completeOne, setName, increaseEstimated, setEstimated]

end Progressx

/-! ## 9. rmetrics.x — metric descriptions, pause buckets and value dispatch -/

namespace Rmetrics

structure MHist where
  counts : List Nat
  buckets : List Nat
  deriving DecidableEq

structure MValue where
  kind : Nat
  uintValue : Nat
  floatValue : Nat
  hist : Option MHist
  deriving DecidableEq

structure MDesc where
  name : Str
  description : Str
  kind : Nat
  cumulative : Bool
  deriving DecidableEq

def badValue : MValue := { kind := 0, uintValue := 0, floatValue := 0, hist := none }
def uintValue (v : Nat) : MValue :=
  { kind := 1, uintValue := v, floatValue := 0, hist := none }
def floatValue (v : Nat) : MValue :=
  { kind := 2, uintValue := 0, floatValue := v, hist := none }
def histogramValue (h : MHist) : MValue :=
  { kind := 3, uintValue := 0, floatValue := 0, hist := some h }

def sGcCycles : Str := cstr "/gc/cycles/total:gc-cycles"
def sGcGogc : Str := cstr "/gc/gogc:percent"
def sGcMemlimit : Str := cstr "/gc/gomemlimit:bytes"
def sHeapAllocs : Str := cstr "/gc/heap/allocs:bytes"
def sHeapLive : Str := cstr "/gc/heap/live:bytes"
def sHeapGoal : Str := cstr "/gc/heap/goal:bytes"
def sHeapObjects : Str := cstr "/gc/heap/objects:objects"
def sGcPauses : Str := cstr "/gc/pauses:seconds"
def sGomax : Str := cstr "/sched/gomaxprocs:threads"
def sMemHeapObjects : Str := cstr "/memory/classes/heap/objects:bytes"

/-- Pause bucket bounds (`rmetrics.x:109-123`), mapped from seconds to
    nanoseconds: the finite upper bounds are 100, 1000, ..., 10^9 ns. -/
inductive Bound where
  | negInf
  | finite (ns : Nat)
  | posInf
  deriving DecidableEq

def pauseBuckets : List Bound :=
  [ Bound.negInf, Bound.finite 100, Bound.finite 1000, Bound.finite 10000,
    Bound.finite 100000, Bound.finite 1000000, Bound.finite 10000000,
    Bound.finite 100000000, Bound.finite 1000000000, Bound.posInf ]

/-- First bucket index whose upper bound is strictly greater than `d` ns;
    equivalent to the source scan over `pause_buckets` for finite durations
    (`rmetrics.x:134-151`). -/
def bucketIndexFor (d : Nat) : Nat :=
  if d < 100 then 0
  else if d < 1000 then 1
  else if d < 10000 then 2
  else if d < 100000 then 3
  else if d < 1000000 then 4
  else if d < 10000000 then 5
  else if d < 100000000 then 6
  else if d < 1000000000 then 7
  else 8

def bumpAt : Nat → List Nat → List Nat
  | _, [] => []
  | 0, x :: xs => (x + 1) :: xs
  | b + 1, x :: xs => x :: bumpAt b xs

def zeros9 : List Nat := [0, 0, 0, 0, 0, 0, 0, 0, 0]

def pauseHistogramCounts (durations : List Nat) : List Nat :=
  durations.foldl (fun counts d => bumpAt (bucketIndexFor d) counts) zeros9

def listSum : List Nat → Nat
  | [] => 0
  | x :: xs => x + listSum xs

theorem pauseBuckets_bucketIndex_laws :
    pauseBuckets.length = 10 ∧
    pauseBuckets =
      [ Bound.negInf, Bound.finite 100, Bound.finite 1000, Bound.finite 10000,
        Bound.finite 100000, Bound.finite 1000000, Bound.finite 10000000,
        Bound.finite 100000000, Bound.finite 1000000000, Bound.posInf ] ∧
    (∀ d : Nat, bucketIndexFor d < 9) ∧
    (∀ d : Nat, d < 100 → bucketIndexFor d = 0) ∧
    (∀ d : Nat, 100 ≤ d → d < 1000 → bucketIndexFor d = 1) ∧
    bucketIndexFor 0 = 0 ∧
    bucketIndexFor 99 = 0 ∧
    bucketIndexFor 100 = 1 ∧
    bucketIndexFor 999 = 1 ∧
    bucketIndexFor 1000 = 2 ∧
    bucketIndexFor 999999 = 4 ∧
    bucketIndexFor 1000000 = 5 ∧
    bucketIndexFor 999999999 = 7 ∧
    bucketIndexFor 1000000000 = 8 ∧
    bucketIndexFor 5000000000 = 8 := by
  have lt9 : ∀ d : Nat, bucketIndexFor d < 9 := by
    intro d
    unfold bucketIndexFor
    by_cases h0 : d < 100
    · simp [h0]
    · simp only [h0, ite_false]
      by_cases h1 : d < 1000
      · simp [h1]
      · simp only [h1, ite_false]
        by_cases h2 : d < 10000
        · simp [h2]
        · simp only [h2, ite_false]
          by_cases h3 : d < 100000
          · simp [h3]
          · simp only [h3, ite_false]
            by_cases h4 : d < 1000000
            · simp [h4]
            · simp only [h4, ite_false]
              by_cases h5 : d < 10000000
              · simp [h5]
              · simp only [h5, ite_false]
                by_cases h6 : d < 100000000
                · simp [h6]
                · simp only [h6, ite_false]
                  by_cases h7 : d < 1000000000
                  · simp [h7]
                  · simp only [h7, ite_false]
                    omega
  have idx0 : ∀ d : Nat, d < 100 → bucketIndexFor d = 0 := by
    intro d h
    simp [bucketIndexFor, h]
  have idx1 : ∀ d : Nat, 100 ≤ d → d < 1000 → bucketIndexFor d = 1 := by
    intro d h0 h1
    have hn : ¬ d < 100 := by omega
    simp only [bucketIndexFor, hn, ite_false, h1, ite_true]
  exact ⟨rfl, rfl, lt9, idx0, idx1, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide⟩

theorem pauseHistogram_laws :
    (∀ ds : List Nat, (pauseHistogramCounts ds).length = 9) ∧
    pauseHistogramCounts [] = zeros9 ∧
    (∀ ds : List Nat, listSum (pauseHistogramCounts ds) = ds.length) ∧
    pauseHistogramCounts [0, 99, 100, 1000, 1000000000] =
      [2, 1, 1, 0, 0, 0, 0, 0, 1] := by
  have lt9 : ∀ d : Nat, bucketIndexFor d < 9 := by
    intro d
    exact (pauseBuckets_bucketIndex_laws.2.2.1 d)
  have bumpAt_length : ∀ (b : Nat) (xs : List Nat),
      (bumpAt b xs).length = xs.length := by
    intro b xs
    induction xs generalizing b with
    | nil => simp [bumpAt]
    | cons x xs ih =>
        cases b with
        | zero => rfl
        | succ b => simp [bumpAt, ih]
  have bumpAt_sum : ∀ (b : Nat) (xs : List Nat), b < xs.length →
      listSum (bumpAt b xs) = listSum xs + 1 := by
    intro b xs
    induction xs generalizing b with
    | nil => intro h; simp at h
    | cons x xs ih =>
        intro h
        cases b with
        | zero =>
            simp [bumpAt, listSum]; omega
        | succ b =>
            have hb : b < xs.length := by simp at h; omega
            simp only [bumpAt, listSum]
            rw [ih b hb]
            omega
  have lenFold : ∀ (l : List Nat) (c : List Nat), c.length = 9 →
      (l.foldl (fun counts d => bumpAt (bucketIndexFor d) counts) c).length = 9 := by
    intro l
    induction l with
    | nil => intro c hc; exact hc
    | cons d ds ih =>
        intro c hc
        simp only [List.foldl_cons]
        apply ih
        rw [bumpAt_length]
        exact hc
  have sumFold : ∀ (l : List Nat) (c : List Nat), c.length = 9 →
      listSum (l.foldl (fun counts d => bumpAt (bucketIndexFor d) counts) c) =
        listSum c + l.length := by
    intro l
    induction l with
    | nil => intro c hc; simp
    | cons d ds ih =>
        intro c hc
        simp only [List.foldl_cons, List.length_cons]
        have hlen : (bumpAt (bucketIndexFor d) c).length = 9 := by
          rw [bumpAt_length]; exact hc
        rw [ih (bumpAt (bucketIndexFor d) c) hlen]
        have hsum : listSum (bumpAt (bucketIndexFor d) c) = listSum c + 1 :=
          bumpAt_sum (bucketIndexFor d) c (by rw [hc]; exact lt9 d)
        rw [hsum]
        omega
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro ds
    unfold pauseHistogramCounts
    exact lenFold ds zeros9 rfl
  · rfl
  · intro ds
    unfold pauseHistogramCounts
    have hs := sumFold ds zeros9 rfl
    have hz : listSum zeros9 = 0 := rfl
    rw [hs, hz]
    omega
  · decide

def allDescriptions : List MDesc :=
  [ { name := sGcCycles, description := cstr "The total number of completed GC cycles.", kind := 1, cumulative := true },
    { name := sGcGogc, description := cstr "The current GC growth target percentage.", kind := 1, cumulative := false },
    { name := sGcMemlimit, description := cstr "The current soft memory limit in bytes.", kind := 1, cumulative := false },
    { name := sHeapAllocs, description := cstr "Cumulative bytes allocated for heap objects.", kind := 1, cumulative := true },
    { name := sHeapLive, description := cstr "Heap bytes occupied by live objects.", kind := 1, cumulative := false },
    { name := sHeapGoal, description := cstr "The current GC heap goal in bytes.", kind := 1, cumulative := false },
    { name := sHeapObjects, description := cstr "Number of live heap objects.", kind := 1, cumulative := false },
    { name := sGcPauses, description := cstr "Distribution of GC pause durations in seconds.", kind := 3, cumulative := true },
    { name := sGomax, description := cstr "Number of OS threads that can execute user code simultaneously.", kind := 1, cumulative := false },
    { name := sMemHeapObjects, description := cstr "Memory occupied by live and not-yet-reclaimed heap objects.", kind := 1, cumulative := false } ]

theorem allDescriptions_layout :
    allDescriptions.length = 10 ∧
    (allDescriptions.map (fun d => d.name)) =
      [sGcCycles, sGcGogc, sGcMemlimit, sHeapAllocs, sHeapLive, sHeapGoal,
        sHeapObjects, sGcPauses, sGomax, sMemHeapObjects] ∧
    (allDescriptions.map (fun d => d.kind)) = [1, 1, 1, 1, 1, 1, 1, 3, 1, 1] ∧
    (allDescriptions.map (fun d => d.cumulative)) =
      [true, false, false, true, false, false, false, true, false, false] ∧
    (allDescriptions.map (fun d => d.name)).length = 10 := by
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

end Rmetrics

namespace Rmetrics

/-- `rmetrics_read_value` (`rmetrics.x:210-248`) as a pure dispatch over the
    runtime snapshot indices, pause histogram and available parallelism. -/
def readValue (snap : Nat → Nat) (pauseHist : MHist) (gomax : Nat)
    (name : Str) : MValue :=
  if name = sGcCycles then uintValue (snap 0)
  else if name = sGcGogc then uintValue (snap 7)
  else if name = sGcMemlimit then uintValue (snap 8)
  else if name = sHeapAllocs then uintValue (snap 4)
  else if name = sHeapLive then uintValue (snap 3)
  else if name = sHeapGoal then uintValue (snap 5)
  else if name = sHeapObjects then uintValue (snap 6)
  else if name = sGcPauses then histogramValue pauseHist
  else if name = sGomax then uintValue gomax
  else if name = sMemHeapObjects then uintValue (snap 3)
  else badValue

theorem readValue_known_dispatch (snap : Nat → Nat) (pauseHist : MHist)
    (gomax : Nat) :
    readValue snap pauseHist gomax sGcCycles = uintValue (snap 0) ∧
    readValue snap pauseHist gomax sGcGogc = uintValue (snap 7) ∧
    readValue snap pauseHist gomax sGcMemlimit = uintValue (snap 8) ∧
    readValue snap pauseHist gomax sHeapAllocs = uintValue (snap 4) ∧
    readValue snap pauseHist gomax sHeapLive = uintValue (snap 3) ∧
    readValue snap pauseHist gomax sHeapGoal = uintValue (snap 5) ∧
    readValue snap pauseHist gomax sHeapObjects = uintValue (snap 6) ∧
    readValue snap pauseHist gomax sGcPauses = histogramValue pauseHist ∧
    readValue snap pauseHist gomax sGomax = uintValue gomax ∧
    readValue snap pauseHist gomax sMemHeapObjects = uintValue (snap 3) := by
  have h12 : sGcGogc ≠ sGcCycles := by decide
  have h13 : sGcMemlimit ≠ sGcCycles := by decide
  have h23 : sGcMemlimit ≠ sGcGogc := by decide
  have h14 : sHeapAllocs ≠ sGcCycles := by decide
  have h24 : sHeapAllocs ≠ sGcGogc := by decide
  have h34 : sHeapAllocs ≠ sGcMemlimit := by decide
  have h15 : sHeapLive ≠ sGcCycles := by decide
  have h25 : sHeapLive ≠ sGcGogc := by decide
  have h35 : sHeapLive ≠ sGcMemlimit := by decide
  have h45 : sHeapLive ≠ sHeapAllocs := by decide
  have h16 : sHeapGoal ≠ sGcCycles := by decide
  have h26 : sHeapGoal ≠ sGcGogc := by decide
  have h36 : sHeapGoal ≠ sGcMemlimit := by decide
  have h46 : sHeapGoal ≠ sHeapAllocs := by decide
  have h56 : sHeapGoal ≠ sHeapLive := by decide
  have h17 : sHeapObjects ≠ sGcCycles := by decide
  have h27 : sHeapObjects ≠ sGcGogc := by decide
  have h37 : sHeapObjects ≠ sGcMemlimit := by decide
  have h47 : sHeapObjects ≠ sHeapAllocs := by decide
  have h57 : sHeapObjects ≠ sHeapLive := by decide
  have h67 : sHeapObjects ≠ sHeapGoal := by decide
  have h18 : sGcPauses ≠ sGcCycles := by decide
  have h28 : sGcPauses ≠ sGcGogc := by decide
  have h38 : sGcPauses ≠ sGcMemlimit := by decide
  have h48 : sGcPauses ≠ sHeapAllocs := by decide
  have h58 : sGcPauses ≠ sHeapLive := by decide
  have h68 : sGcPauses ≠ sHeapGoal := by decide
  have h78 : sGcPauses ≠ sHeapObjects := by decide
  have h19 : sGomax ≠ sGcCycles := by decide
  have h29 : sGomax ≠ sGcGogc := by decide
  have h39 : sGomax ≠ sGcMemlimit := by decide
  have h49 : sGomax ≠ sHeapAllocs := by decide
  have h59 : sGomax ≠ sHeapLive := by decide
  have h69 : sGomax ≠ sHeapGoal := by decide
  have h79 : sGomax ≠ sHeapObjects := by decide
  have h89 : sGomax ≠ sGcPauses := by decide
  have h1a : sMemHeapObjects ≠ sGcCycles := by decide
  have h2a : sMemHeapObjects ≠ sGcGogc := by decide
  have h3a : sMemHeapObjects ≠ sGcMemlimit := by decide
  have h4a : sMemHeapObjects ≠ sHeapAllocs := by decide
  have h5a : sMemHeapObjects ≠ sHeapLive := by decide
  have h6a : sMemHeapObjects ≠ sHeapGoal := by decide
  have h7a : sMemHeapObjects ≠ sHeapObjects := by decide
  have h8a : sMemHeapObjects ≠ sGcPauses := by decide
  have h9a : sMemHeapObjects ≠ sGomax := by decide
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [readValue]
  · simp [readValue, h12]
  · simp [readValue, h13, h23]
  · simp [readValue, h14, h24, h34]
  · simp [readValue, h15, h25, h35, h45]
  · simp [readValue, h16, h26, h36, h46, h56]
  · simp [readValue, h17, h27, h37, h47, h57, h67]
  · simp [readValue, h18, h28, h38, h48, h58, h68, h78]
  · simp [readValue, h19, h29, h39, h49, h59, h69, h79, h89]
  · simp [readValue, h1a, h2a, h3a, h4a, h5a, h6a, h7a, h8a, h9a]

theorem readValue_unknown_resets (snap : Nat → Nat) (pauseHist : MHist)
    (gomax : Nat) (name : Str)
    (h1 : name ≠ sGcCycles) (h2 : name ≠ sGcGogc)
    (h3 : name ≠ sGcMemlimit) (h4 : name ≠ sHeapAllocs)
    (h5 : name ≠ sHeapLive) (h6 : name ≠ sHeapGoal)
    (h7 : name ≠ sHeapObjects) (h8 : name ≠ sGcPauses)
    (h9 : name ≠ sGomax) (h10 : name ≠ sMemHeapObjects) :
    readValue snap pauseHist gomax name = badValue := by
  simp [readValue, badValue, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10]

structure MSample where
  name : Str
  value : MValue
  deriving DecidableEq

def readSample (snap : Nat → Nat) (pauseHist : MHist) (gomax : Nat)
    (s : MSample) : MSample :=
  { name := s.name, value := readValue snap pauseHist gomax s.name }

def readSamples (snap : Nat → Nat) (pauseHist : MHist) (gomax : Nat)
    (samples : List MSample) : List MSample :=
  samples.map (readSample snap pauseHist gomax)

theorem readSamples_laws (snap : Nat → Nat) (pauseHist : MHist)
    (gomax : Nat) :
    (∀ samples : List MSample,
      (readSamples snap pauseHist gomax samples).length = samples.length ∧
      (readSamples snap pauseHist gomax samples).map (fun s => s.name) =
        samples.map (fun s => s.name) ∧
      (readSamples snap pauseHist gomax samples).map (fun s => s.value) =
        samples.map (fun s => readValue snap pauseHist gomax s.name)) := by
  intro samples
  induction samples with
  | nil => simp [readSamples]
  | cons a as ih =>
      refine ⟨?_, ?_, ?_⟩
      · simp [readSamples, List.length_map]
      · simp [readSamples, readSample, List.map_map]
      · simp [readSamples, readSample, List.map_map]

end Rmetrics

/-! ## 10. rdebug.x — build-info conversion/formatting, GC quantiles, config -/

namespace Rdebug

structure DMod where
  path : Str
  version : Str
  sum : Str
  rpath : Str
  rversion : Str
  rsum : Str
  hasReplace : Bool
  deriving DecidableEq

def emptyDMod : DMod :=
  { path := [], version := [], sum := [], rpath := [], rversion := [], rsum := [],
    hasReplace := false }

def convertModule (m : Buildinfo.BMod) : DMod :=
  { path := m.path, version := m.version, sum := m.sum,
    rpath := m.rpath, rversion := m.rversion, rsum := m.rsum,
    hasReplace := decide (m.rpath ≠ [] ∨ m.rversion ≠ [] ∨ m.rsum ≠ []) }

def moduleReplace (m : DMod) : Option DMod :=
  if m.hasReplace then
    some { path := m.rpath, version := m.rversion, sum := m.rsum,
           rpath := [], rversion := [], rsum := [], hasReplace := false }
  else none

theorem rdebug_module_laws (m : Buildinfo.BMod) :
    let d := convertModule m
    d.path = m.path ∧ d.version = m.version ∧ d.sum = m.sum ∧
    d.rpath = m.rpath ∧ d.rversion = m.rversion ∧ d.rsum = m.rsum ∧
    (d.hasReplace = true ↔ m.rpath ≠ [] ∨ m.rversion ≠ [] ∨ m.rsum ≠ []) ∧
    (d.hasReplace = true →
      ∃ r, moduleReplace d = some r ∧ r.path = m.rpath ∧ r.version = m.rversion ∧
        r.sum = m.rsum ∧ r.hasReplace = false ∧ moduleReplace r = none) ∧
    (d.hasReplace = false → moduleReplace d = none) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_⟩
  · dsimp only [convertModule]
    rw [decide_eq_true_eq]
  · intro htrue
    refine ⟨{ path := m.rpath, version := m.rversion, sum := m.rsum,
              rpath := [], rversion := [], rsum := [], hasReplace := false },
      ?_, rfl, rfl, rfl, rfl, ?_⟩
    · simp only [moduleReplace]
      rw [ite_eq_left htrue]
      rfl
    · simp [moduleReplace]
  · intro hfalse
    have h : (convertModule m).hasReplace = false := hfalse
    simp [moduleReplace, h]

def appendModule (word : Str) (m : DMod) : Str :=
  word ++ [9] ++ m.path ++ [9] ++ m.version ++
    (if m.hasReplace then
       [10, 61, 62, 9] ++ m.rpath ++ [9] ++ m.rversion ++ [9] ++ m.rsum ++ [10]
     else [9] ++ m.sum ++ [10])

theorem appendModule_format_laws (word : Str) (m : DMod) :
    (m.hasReplace = true →
      appendModule word m =
        word ++ [9] ++ m.path ++ [9] ++ m.version ++ [10, 61, 62, 9] ++
          m.rpath ++ [9] ++ m.rversion ++ [9] ++ m.rsum ++ [10]) ∧
    (m.hasReplace = false →
      appendModule word m =
        word ++ [9] ++ m.path ++ [9] ++ m.version ++ [9] ++ m.sum ++ [10]) ∧
    (appendModule word m).length =
      word.length + 2 + m.path.length + m.version.length +
        (if m.hasReplace then
           4 + m.rpath.length + 1 + m.rversion.length + 1 + m.rsum.length + 1
         else 1 + m.sum.length + 1) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [appendModule, h]
  · intro h
    simp [appendModule, h]
  · unfold appendModule
    cases h : m.hasReplace with
    | false =>
        simp only [Bool.false_eq_true, ite_false, List.length_append,
          List.length_cons, List.length_nil]
        omega
    | true =>
        simp only [ite_true, List.length_append, List.length_cons, List.length_nil]
        omega

structure DSetting where
  key : Str
  value : Str
  deriving DecidableEq

structure DBuildInfo where
  goVersion : Str
  path : Str
  main : DMod
  deps : List DMod
  settings : List DSetting
  deriving DecidableEq

def formatSettings : List DSetting → Str
  | [] => []
  | s :: ss => [98, 117, 105, 108, 100, 9] ++ s.key ++ [61] ++ s.value ++ [10] ++
      formatSettings ss

def formatDeps : List DMod → Str
  | [] => []
  | d :: ds => appendModule [100, 101, 112] d ++ formatDeps ds

def buildInfoString (info : DBuildInfo) : Str :=
  (if info.goVersion ≠ [] then [103, 111, 9] ++ info.goVersion ++ [10] else []) ++
  (if info.path ≠ [] then [112, 97, 116, 104, 9] ++ info.path ++ [10] else []) ++
  (if info.main.path ≠ [] ∨ info.main.version ≠ [] ∨ info.main.sum ≠ [] then
     appendModule [109, 111, 100] info.main else []) ++
  formatDeps info.deps ++ formatSettings info.settings

def emptyInfo : DBuildInfo :=
  { goVersion := [], path := [], main := emptyDMod, deps := [], settings := [] }

def goLine (v : Str) : Str := [103, 111, 9] ++ v ++ [10]
def buildLine (k v : Str) : Str := [98, 117, 105, 108, 100, 9] ++ k ++ [61] ++ v ++ [10]

theorem buildInfoString_laws :
    buildInfoString emptyInfo = [] ∧
    (∀ v : Str, v ≠ [] →
      buildInfoString { emptyInfo with goVersion := v } = goLine v) ∧
    (∀ k v : Str,
      buildInfoString { emptyInfo with settings := [⟨k, v⟩] } = buildLine k v) ∧
    (∀ (rp rv rs : Str),
      let main := { emptyDMod with rpath := rp, rversion := rv, rsum := rs, hasReplace := true }
      buildInfoString { emptyInfo with main := main } = []) ∧
    (∀ d : DMod, buildInfoString { emptyInfo with deps := [d] } =
      appendModule [100, 101, 112] d) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · simp [buildInfoString, emptyInfo, emptyDMod, formatDeps, formatSettings]
  · intro v hv
    simp [buildInfoString, emptyInfo, emptyDMod, formatDeps, formatSettings, goLine, hv]
  · intro k v
    simp [buildInfoString, emptyInfo, emptyDMod, formatDeps, formatSettings, buildLine]
  · intro rp rv rs
    simp [buildInfoString, emptyInfo, emptyDMod, formatDeps, formatSettings]
  · intro d
    simp [buildInfoString, emptyInfo, emptyDMod, formatDeps, formatSettings]

def quantileIndex (q n qc : Nat) : Nat :=
  if qc > 1 ∧ n > 0 then (q * (n - 1)) / (qc - 1) else 0

def insertNat (x : Nat) : List Nat → List Nat
  | [] => [x]
  | y :: ys => if x ≤ y then x :: y :: ys else y :: insertNat x ys

def sortNat : List Nat → List Nat
  | [] => []
  | x :: xs => insertNat x (sortNat xs)

theorem rdebug_quantile_sort_laws :
    (∀ q n : Nat, quantileIndex q n 0 = 0) ∧
    (∀ q n : Nat, quantileIndex q n 1 = 0) ∧
    (∀ q n qc : Nat, q < qc → 0 < n → 1 < qc → quantileIndex q n qc < n) ∧
    (∀ n qc : Nat, 1 < qc → quantileIndex 0 n qc = 0) ∧
    (∀ n qc : Nat, 1 < qc → quantileIndex (qc - 1) n qc = n - 1) ∧
    (∀ l : List Nat, (sortNat l).length = l.length) ∧
    (∀ (x : Nat) (l : List Nat), x ∈ sortNat l ↔ x ∈ l) := by
  have insert_len : ∀ (x : Nat) (l : List Nat),
      (insertNat x l).length = l.length + 1 := by
    intro x l
    induction l with
    | nil => rfl
    | cons y ys ih =>
        unfold insertNat
        by_cases h : x ≤ y <;> simp [h, ih]
  have insert_mem : ∀ (x : Nat) (l : List Nat) (y : Nat),
      y ∈ insertNat x l ↔ y = x ∨ y ∈ l := by
    intro x l
    induction l with
    | nil => intro y; simp [insertNat]
    | cons z zs ih =>
        intro y
        unfold insertNat
        by_cases h : x ≤ z
        · simp [h, List.mem_cons]
        · simp only [h, ite_false, List.mem_cons, ih y]
          constructor
          · intro hy
            rcases hy with hyz | hyx | hys
            · exact Or.inr (Or.inl hyz)
            · exact Or.inl hyx
            · exact Or.inr (Or.inr hys)
          · intro hy
            rcases hy with hyx | hyz | hys
            · exact Or.inr (Or.inl hyx)
            · exact Or.inl hyz
            · exact Or.inr (Or.inr hys)
  have sort_len : ∀ l : List Nat, (sortNat l).length = l.length := by
    intro l
    induction l with
    | nil => rfl
    | cons x xs ih =>
        simp only [sortNat, insert_len, ih, List.length_cons]
  have sort_mem : ∀ (x : Nat) (l : List Nat), x ∈ sortNat l ↔ x ∈ l := by
    intro x l
    induction l with
    | nil => simp [sortNat]
    | cons a as ih =>
        simp only [sortNat, insert_mem, List.mem_cons, ih]
  refine ⟨?_, ?_, ?_, ?_, ?_, sort_len, sort_mem⟩
  · intro q n
    simp [quantileIndex]
  · intro q n
    simp [quantileIndex]
  · intro q n qc hq hn hqc
    have hcond : qc > 1 ∧ n > 0 := ⟨hqc, hn⟩
    simp only [quantileIndex, hcond, and_self, ite_true]
    have hle : q ≤ qc - 1 := by omega
    have h1 : q * (n - 1) ≤ (qc - 1) * (n - 1) :=
      Nat.mul_le_mul_right (n - 1) hle
    have h2 : (qc - 1) * (n - 1) < (qc - 1) * n :=
      Nat.mul_lt_mul_of_pos_left (by omega : n - 1 < n) (by omega : 0 < qc - 1)
    have h3 : q * (n - 1) < n * (qc - 1) := by
      have hlt := Nat.lt_of_le_of_lt h1 h2
      rwa [Nat.mul_comm (qc - 1) n] at hlt
    exact (Nat.div_lt_iff_lt_mul (by omega : 0 < qc - 1)).2 h3
  · intro n qc hqc
    unfold quantileIndex
    by_cases hn : n > 0
    · have hcond : qc > 1 ∧ n > 0 := ⟨hqc, hn⟩
      simp [hcond]
    · simp [hn]
  · intro n qc hqc
    unfold quantileIndex
    by_cases hn : n > 0
    · have hcond : qc > 1 ∧ n > 0 := ⟨hqc, hn⟩
      simp only [hcond, and_self, ite_true]
      rw [Nat.mul_comm (qc - 1) (n - 1)]
      exact Nat.mul_div_cancel (n - 1) (by omega : 0 < qc - 1)
    · have hn0 : n = 0 := by omega
      subst hn0
      simp

end Rdebug

namespace Rdebug

structure GcStats where
  lastGcNs : Nat
  numGc : Nat
  pauseTotalNs : Nat
  pause : List Nat
  pauseEndNs : List Nat
  pauseQuantiles : List Nat
  deriving DecidableEq

def newGcStats : GcStats :=
  { lastGcNs := 0, numGc := 0, pauseTotalNs := 0,
    pause := [], pauseEndNs := [], pauseQuantiles := [] }

/-- `rdebug_read_gc_stats` (`rdebug.x:260-295`) with the snapshot indices of
    `_runtime_gc_stats`: `[num_gc, pause_total_ns, last_gc_unix_ns, ...]`,
    pauses mapped to durations/instant ns, and quantile entries computed by
    insertion-sorting the pause durations. -/
def readGcStats (snap : List Nat) (durations ends : List Nat)
    (quantileCount : Nat) : GcStats :=
  let sorted := sortNat durations
  let qs :=
    if quantileCount > 0 then
      (List.range quantileCount).map
        (fun q => sorted.getD (quantileIndex q sorted.length quantileCount) 0)
    else []
  { lastGcNs := snap.getD 2 0, numGc := snap.getD 0 0,
    pauseTotalNs := snap.getD 1 0, pause := durations, pauseEndNs := ends,
    pauseQuantiles := qs }

theorem rdebug_gc_stats_laws :
    newGcStats = { lastGcNs := 0, numGc := 0, pauseTotalNs := 0,
                   pause := [], pauseEndNs := [], pauseQuantiles := [] } ∧
    (∀ (snap durations ends : List Nat) (qc : Nat),
      let s := readGcStats snap durations ends qc
      s.numGc = snap.getD 0 0 ∧ s.pauseTotalNs = snap.getD 1 0 ∧
      s.lastGcNs = snap.getD 2 0 ∧ s.pause = durations ∧
      s.pauseEndNs = ends ∧ s.pauseQuantiles.length = qc) ∧
    (∀ (snap durations ends : List Nat),
      (readGcStats snap durations ends 0).pauseQuantiles = []) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro snap durations ends qc
    refine ⟨rfl, rfl, rfl, rfl, rfl, ?_⟩
    unfold readGcStats
    dsimp only
    by_cases hq : qc > 0
    · simp only [hq, ite_true, List.length_map, List.length_range]
    · have hqc0 : qc = 0 := by omega
      subst hqc0
      simp
  · intro snap durations ends
    unfold readGcStats
    dsimp only
    simp

structure DConfig where
  maxStack : Nat
  maxThreads : Nat
  panicOnFault : Bool
  traceback : Str
  crashOutput : Int
  deriving DecidableEq

def defaultConfig : DConfig :=
  { maxStack := 1000000000, maxThreads := 10000, panicOnFault := false,
    traceback := cstr "single", crashOutput := -1 }

def setMaxStack (c : DConfig) (v : Int) : Option (Nat × DConfig) :=
  if v < 0 then none
  else some (c.maxStack, { c with maxStack := v.toNat })

def setMaxThreads (c : DConfig) (count : Int) : Option (Nat × DConfig) :=
  if count < 1 then none
  else some (c.maxThreads, { c with maxThreads := count.toNat })

def setPanicOnFault (c : DConfig) (value : Bool) : Bool × DConfig :=
  (c.panicOnFault, { c with panicOnFault := value })

def setTraceback (c : DConfig) (level : Str) : DConfig :=
  { c with traceback := level }

structure FileRef where
  handle : Int
  closed : Bool
  deriving DecidableEq

def crashClosedMsg : Str := cstr "rdebug.set_crash_output: file is closed"

def setCrashOutput (c : DConfig) (f : FileRef) : XRes Unit × DConfig :=
  if f.closed then
    (Except.error (mkErr .invalidInput crashClosedMsg), c)
  else
    (Except.ok (), { c with crashOutput := f.handle })

theorem rdebug_config_laws :
    (∀ (c : DConfig) (v : Int),
      (0 ≤ v → setMaxStack c v = some (c.maxStack, { c with maxStack := v.toNat })) ∧
      (v < 0 → setMaxStack c v = none)) ∧
    (∀ (c : DConfig) (count : Int),
      (1 ≤ count → setMaxThreads c count =
        some (c.maxThreads, { c with maxThreads := count.toNat })) ∧
      (count < 1 → setMaxThreads c count = none)) ∧
    (∀ (c : DConfig) (value : Bool),
      setPanicOnFault c value = (c.panicOnFault, { c with panicOnFault := value })) ∧
    (∀ (c : DConfig) (level : Str),
      (setTraceback c level).traceback = level ∧
      (setTraceback c level).maxStack = c.maxStack ∧
      (setTraceback c level).maxThreads = c.maxThreads ∧
      (setTraceback c level).panicOnFault = c.panicOnFault ∧
      (setTraceback c level).crashOutput = c.crashOutput) ∧
    (∀ (c : DConfig) (f : FileRef), f.closed = true →
      setCrashOutput c f = (Except.error (mkErr .invalidInput crashClosedMsg), c)) ∧
    (∀ (c : DConfig) (f : FileRef), f.closed = false →
      setCrashOutput c f = (Except.ok (), { c with crashOutput := f.handle })) ∧
    errorKindCode ErrorKind.invalidInput = 3 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, rfl⟩
  · intro c v
    constructor
    · intro hv
      have hn : ¬ v < 0 := by omega
      simp [setMaxStack, hn]
    · intro hv
      simp [setMaxStack, hv]
  · intro c count
    constructor
    · intro hcount
      have hn : ¬ count < 1 := by omega
      simp [setMaxThreads, hn]
    · intro hcount
      simp [setMaxThreads, hcount]
  · intro c value
    rfl
  · intro c level
    exact ⟨rfl, rfl, rfl, rfl, rfl⟩
  · intro c f hclosed
    simp [setCrashOutput, hclosed]
  · intro c f hclosed
    simp [setCrashOutput, hclosed]

end Rdebug
