/-
  XDesign.Stdlib.CompatZigMoreH
  -----------------------------
  Lean 4 models and machine-checked contracts for complementary pure subsets
  of fifteen low-coverage stdlib/ext/compat-zig modules:

    * `zalgwrap.x`     — map mutation/iteration helpers
    * `zigheapapi.x`   — arena, pool and non-last fixed-buffer free helpers
    * `zigerr.x`       — reference trace, location getters and render wrappers
    * `zjson2.x`       — alloc-next scanner wrappers and line/offset accessors
    * `zighttpapi.x`   — chunked framing, basic auth, proxy selection, eliding
    * `zunicode2.x`    — WTF-16/WTF-8 conversions, lossy UTF-8 conversion
    * `zhashalg.x`     — Adler-32 composition, CityHash seeds, hashInt period
    * `ztestalg.x`     — hash-weighted Smith variants and slice/bytes generators
    * `zigrender.x`    — init, newlines, indent/space stacks, splat into buffer
    * `zigspirv.x`     — builtin descriptors, instruction builders, bit laws
    * `zzonalg.x`      — ZON field-name/number/multiline parsing, diagnostics
    * `zlzma2alg.x`    — LZMA2 properties/control bytes and uncompressed chunks
    * `zmetaalg.x`     — exact struct-size max characterization, type-size table
    * `zigprocessapi.x`— environ put-all/format and argument/empty wrappers
    * `zigmachoapi.x`  — Int-field selector, name independence, zero section

  Conventions
  * Tag, method, key and path names use Lean `Str`/`String`; byte and code-unit
    payloads are `List Nat` (`Str := List Nat`, `Bytes := List Nat`); `S "..."`
    maps a Lean literal to code units.
  * Source `integer` values are `Int` where negative guards matter, and `Nat`
    for masks, lengths, byte values and nonnegative counters.
  * Mutable records/loops are represented functionally.  This file is
    standalone (does not import other XDesign files) and imports only core
    `Init`.
  * No `sorry`, `admit`, custom `axiom` or `native_decide`.  Concrete finite
    examples use kernel `decide`; bounds use `by_cases`/`ite_eq_left`/
    `ite_eq_right` and `omega`.  `List.set` and `split_ifs` are not used.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreH

abbrev Str := List Nat
abbrev Bytes := List Nat

def S (s : String) : Str := s.toList.map Char.toNat

/-! ## zalgwrap.x — association-map mutation helpers -/

/-- Map representation for `{K: V}` with string keys and `Nat` values: the
    iteration order is the list order. -/
abbrev AlgMap := List (Str × Nat)

def algMapGet? : AlgMap → Str → Option Nat
  | [], _ => none
  | (k, v) :: rest, key => if k = key then some v else algMapGet? rest key

def algMapSet : AlgMap → Str → Nat → AlgMap
  | [], key, v => [(key, v)]
  | (k, v') :: rest, key, v =>
      if k = key then (key, v) :: rest else (k, v') :: algMapSet rest key v

def algMapErase : AlgMap → Str → AlgMap
  | [], _ => []
  | (k, v') :: rest, key =>
      if k = key then algMapErase rest key else (k, v') :: algMapErase rest key

def algMapGetKey (m : AlgMap) (key : Str) : Option Str :=
  match algMapGet? m key with
  | some _ => some key
  | none => none

theorem algMapGetKey_laws (m : AlgMap) (key : Str) :
    (algMapGetKey m key = some key ↔ (algMapGet? m key).isSome = true) ∧
    (algMapGetKey m key = none ↔ algMapGet? m key = none) := by
  unfold algMapGetKey
  cases algMapGet? m key <;> simp

def algMapGetOrPut (m : AlgMap) (key : Str) (fallback : Nat) :
    AlgMap × Nat :=
  match algMapGet? m key with
  | some v => (m, v)
  | none => (algMapSet m key fallback, fallback)

def algMapSetKey (m : AlgMap) (oldKey newKey : Str) : AlgMap :=
  match algMapGet? m oldKey with
  | some v => algMapSet (algMapErase m oldKey) newKey v
  | none => m

def algMapPop : AlgMap → AlgMap × Option Nat
  | [] => ([], none)
  | (k, v) :: rest =>
      match rest with
      | [] => ([], some v)
      | _ =>
          let r := algMapPop rest
          ((k, v) :: r.1, r.2)

/-- Set then read back the same key (`zalgwrap_map_get_or_put`/`map_set_key`
    use `maps.set` followed by `maps.get`). -/
theorem algMapSet_get_self : ∀ (m : AlgMap) (key : Str) (v : Nat),
    algMapGet? (algMapSet m key v) key = some v := by
  intro m
  induction m with
  | nil =>
      intro key v
      simp [algMapSet, algMapGet?]
  | cons kv rest ih =>
      rcases kv with ⟨k, w⟩
      intro key v
      by_cases h : k = key
      · simp [algMapSet, algMapGet?, h]
      · simp [algMapSet, algMapGet?, h, ih]

/-- Writing an absent key inserts the fallback and continues with the extended
    map; an existing key is returned unchanged. -/
theorem algMapGetOrPut_absent (m : AlgMap) (key : Str) (fallback : Nat)
    (h : algMapGet? m key = none) :
    algMapGetOrPut m key fallback = (algMapSet m key fallback, fallback) ∧
    algMapGet? (algMapGetOrPut m key fallback).1 key = some fallback := by
  have hres : algMapGetOrPut m key fallback =
      (algMapSet m key fallback, fallback) := by
    simp [algMapGetOrPut, h]
  constructor
  · exact hres
  · rw [hres]
    exact algMapSet_get_self m key fallback

/-- An existing key is returned untouched with its stored value. -/
theorem algMapGetOrPut_present (m : AlgMap) (key : Str) (v fallback : Nat)
    (h : algMapGet? m key = some v) :
    algMapGetOrPut m key fallback = (m, v) := by
  simp [algMapGetOrPut, h]

/-- `map_set_key true` retargets `oldKey`'s value to `newKey` (remove then set):
    the new key receives the old value and the old key is absent. -/
theorem algMapSetKey_laws (m : AlgMap) (oldKey newKey : Str) (v : Nat)
    (h : algMapGet? m oldKey = some v) (hne : oldKey ≠ newKey) :
    algMapGet? (algMapSetKey m oldKey newKey) newKey = some v ∧
    algMapGet? (algMapSetKey m oldKey newKey) oldKey = none := by
  have erase_self : ∀ (xs : AlgMap) (k : Str),
      algMapGet? (algMapErase xs k) k = none := by
    intro xs
    induction xs with
    | nil =>
        intro k
        simp [algMapErase, algMapGet?]
    | cons kv rest ih =>
        rcases kv with ⟨k', w'⟩
        intro k
        by_cases hk : k' = k
        · rw [algMapErase.eq_2, ite_eq_left hk]
          exact ih k
        · rw [algMapErase.eq_2, ite_eq_right hk]
          rw [algMapGet?.eq_2, ite_eq_right hk]
          exact ih k
  have erase_ne : ∀ (xs : AlgMap) (k k2 : Str), k2 ≠ k →
      algMapGet? (algMapErase xs k) k2 = algMapGet? xs k2 := by
    intro xs
    induction xs with
    | nil =>
        intro k k2 _; simp [algMapErase, algMapGet?]
    | cons kv rest ih =>
        rcases kv with ⟨k', w'⟩
        intro k k2 hk2
        by_cases hk : k' = k
        · have hk2' : k' ≠ k2 := fun hh => hk2 (hh.symm.trans hk)
          rw [algMapErase.eq_2, ite_eq_left hk]
          rw [algMapGet?.eq_2, ite_eq_right hk2']
          exact ih k k2 hk2
        · rw [algMapErase.eq_2, ite_eq_right hk]
          by_cases hk2' : k' = k2
          · rw [algMapGet?.eq_2, ite_eq_left hk2']
            rw [algMapGet?.eq_2, ite_eq_left hk2']
          · rw [algMapGet?.eq_2, ite_eq_right hk2']
            rw [algMapGet?.eq_2, ite_eq_right hk2']
            exact ih k k2 hk2
  have set_ne : ∀ (xs : AlgMap) (k k2 : Str) (w : Nat), k2 ≠ k →
      algMapGet? (algMapSet xs k w) k2 = algMapGet? xs k2 := by
    intro xs
    induction xs with
    | nil =>
        intro k k2 w hk2
        have hnk : ¬ (k = k2) := fun hh => hk2 hh.symm
        rw [algMapSet.eq_1, algMapGet?.eq_2, ite_eq_right hnk]
    | cons kv rest ih =>
        rcases kv with ⟨k', w'⟩
        intro k k2 w hk2
        by_cases hk : k' = k
        · have hk2' : k' ≠ k2 := fun hh => hk2 (hh.symm.trans hk)
          have hnk : ¬ (k = k2) := fun hh => hk2 hh.symm
          rw [algMapSet.eq_2, ite_eq_left hk]
          rw [algMapGet?.eq_2, ite_eq_right hnk]
          rw [algMapGet?.eq_2, ite_eq_right hk2']
        · rw [algMapSet.eq_2, ite_eq_right hk]
          by_cases hk2' : k' = k2
          · rw [algMapGet?.eq_2, ite_eq_left hk2']
            rw [algMapGet?.eq_2, ite_eq_left hk2']
          · rw [algMapGet?.eq_2, ite_eq_right hk2']
            rw [algMapGet?.eq_2, ite_eq_right hk2']
            exact ih k k2 w hk2
  have hsetKey : algMapSetKey m oldKey newKey =
      algMapSet (algMapErase m oldKey) newKey v := by
    simp [algMapSetKey, h]
  constructor
  · rw [hsetKey]
    exact algMapSet_get_self (algMapErase m oldKey) newKey v
  · rw [hsetKey]
    rw [set_ne _ newKey oldKey v hne]
    exact erase_self m oldKey

/-- `map_pop` on an appended final entry removes that entry and returns its
    value; on the empty map it reports `none`. -/
theorem algMapPop_append_single :
    algMapPop [] = ([], none) ∧
    ∀ (m : AlgMap) (k : Str) (v : Nat),
      algMapPop (m ++ [(k, v)]) = (m, some v) := by
  refine ⟨rfl, ?_⟩
  intro m
  induction m with
  | nil => intro k v; rfl
  | cons kv rest ih =>
      rcases kv with ⟨k0, v0⟩
      intro k v
      simp [algMapPop, ih]

/-! ## zigheapapi.x — arena, pool and fixed-buffer free laws -/

def heapFixSize (size : Int) : Nat :=
  if size > 0 then size.toNat else 0

structure HeapArena where
  cap : Nat
  offset : Nat
  deriving DecidableEq, Repr

def heapArenaInit (capacity : Int) : HeapArena :=
  ⟨heapFixSize capacity, 0⟩

def heapArenaAlloc (a : HeapArena) (size : Int) :
    Option (HeapArena × Nat × Nat) :=
  if size < 0 then none
  else
    let n := size.toNat
    let newOffset := a.offset + n
    some (⟨max a.cap newOffset, newOffset⟩, a.offset, n)

def heapArenaReset (a : HeapArena) : HeapArena :=
  { a with offset := 0 }

theorem heapArenaAlloc_spec (a : HeapArena) (size : Int) :
    (heapArenaInit 0).offset = 0 ∧ (heapArenaInit 0).cap = 0 ∧
    (size < 0 → heapArenaAlloc a size = none) ∧
    (0 ≤ size →
      ∃ a' start n, heapArenaAlloc a size = some (a', start, n) ∧
        start = a.offset ∧ n = size.toNat ∧
        a'.offset = a.offset + size.toNat ∧
        a'.cap = max a.cap (a.offset + size.toNat) ∧
        a.cap ≤ a'.cap ∧ a.offset ≤ a'.offset ∧
        (heapArenaReset a').offset = 0) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · intro hneg
    unfold heapArenaAlloc
    rw [ite_eq_left hneg]
  · intro hnonneg
    refine ⟨⟨max a.cap (a.offset + size.toNat),
        a.offset + size.toNat⟩, a.offset, size.toNat, ?_, rfl, rfl, rfl, rfl,
      Nat.le_max_left _ _, Nat.le_add_right _ _, rfl⟩
    unfold heapArenaAlloc
    rw [ite_eq_right (show ¬ size < 0 by omega)]

structure HeapFixed where
  cap : Nat
  offset : Nat
  lastOffset : Nat
  lastSize : Nat
  deriving DecidableEq, Repr

def heapFixedFree (h : HeapFixed) (size : Int) : HeapFixed :=
  if size ≤ 0 then h
  else
    let s := size.toNat
    if h.lastOffset + h.lastSize = h.offset ∧ h.lastSize = s then
      { h with offset := h.lastOffset, lastSize := 0 }
    else if s ≤ h.offset then
      { h with offset := h.offset - s }
    else h

/-- Fixed-buffer free: nonpositive sizes are ignored; the last allocation branch
    rolls back to `lastOffset` and clears `lastSize`; otherwise a sufficient
    offset is decremented; underflow leaves the heap unchanged. -/
theorem heapFixedFree_spec (h : HeapFixed) (size : Int) :
    (size ≤ 0 → heapFixedFree h size = h) ∧
    (0 < size ∧ h.lastOffset + h.lastSize = h.offset ∧
        h.lastSize = size.toNat →
      (heapFixedFree h size).offset = h.lastOffset ∧
      (heapFixedFree h size).lastSize = 0) ∧
    (0 < size ∧ ¬ (h.lastOffset + h.lastSize = h.offset ∧
        h.lastSize = size.toNat) ∧ size.toNat ≤ h.offset →
      (heapFixedFree h size).offset = h.offset - size.toNat ∧
      (heapFixedFree h size).lastOffset = h.lastOffset ∧
      (heapFixedFree h size).lastSize = h.lastSize ∧
      (heapFixedFree h size).cap = h.cap) ∧
    (0 < size ∧ ¬ (h.lastOffset + h.lastSize = h.offset ∧
        h.lastSize = size.toNat) ∧ h.offset < size.toNat →
      heapFixedFree h size = h) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hs
    unfold heapFixedFree
    rw [ite_eq_left hs]
  · intro ⟨hpos, hlastEq, hlastSize⟩
    unfold heapFixedFree
    rw [ite_eq_right (show ¬ size ≤ 0 by omega)]
    rw [ite_eq_left (show h.lastOffset + h.lastSize = h.offset ∧
      h.lastSize = size.toNat from ⟨hlastEq, hlastSize⟩)]
    exact ⟨rfl, rfl⟩
  · intro ⟨hpos, hnotLast, hle⟩
    unfold heapFixedFree
    rw [ite_eq_right (show ¬ size ≤ 0 by omega)]
    rw [ite_eq_right hnotLast]
    rw [ite_eq_left hle]
    exact ⟨rfl, rfl, rfl, rfl⟩
  · intro ⟨hpos, hnotLast, hlt⟩
    unfold heapFixedFree
    rw [ite_eq_right (show ¬ size ≤ 0 by omega)]
    rw [ite_eq_right hnotLast]
    rw [ite_eq_right (show ¬ size.toNat ≤ h.offset by omega)]

structure HeapPool where
  bufferLen : Nat
  itemSize : Nat
  used : Nat
  deriving DecidableEq, Repr

def heapPoolDestroy (p : HeapPool) : HeapPool :=
  if 0 < p.used then { p with used := p.used - 1 } else p

def heapPoolAddCapacity (p : HeapPool) (additional : Int) :
    Option HeapPool :=
  if additional < 0 ∨ p.itemSize = 0 then none
  else some { p with
    bufferLen := p.bufferLen + p.itemSize * additional.toNat }

/-- Pool destroy decrements `used` when positive and preserves the buffer and
    item size; adding capacity rejects negative sizes / zero item size and
    otherwise extends the buffer by `itemSize * additional`. -/
theorem heapPool_laws (p : HeapPool) (additional : Int) :
    (0 < p.used → (heapPoolDestroy p).used = p.used - 1) ∧
    (p.used = 0 → heapPoolDestroy p = p) ∧
    (heapPoolDestroy p).used ≤ p.used ∧
    (heapPoolDestroy p).bufferLen = p.bufferLen ∧
    (heapPoolDestroy p).itemSize = p.itemSize ∧
    (additional < 0 ∨ p.itemSize = 0 → heapPoolAddCapacity p additional = none) ∧
    (¬ (additional < 0 ∨ p.itemSize = 0) →
      ∃ p', heapPoolAddCapacity p additional = some p' ∧
        p'.bufferLen = p.bufferLen + p.itemSize * additional.toNat ∧
        p.bufferLen ≤ p'.bufferLen ∧
        p'.itemSize = p.itemSize ∧ p'.used = p.used) := by
  have hdestroy_used : (heapPoolDestroy p).used =
      if 0 < p.used then p.used - 1 else p.used := by
    unfold heapPoolDestroy
    by_cases h : 0 < p.used <;> simp [h]
  have hdestroy_buf : (heapPoolDestroy p).bufferLen = p.bufferLen := by
    unfold heapPoolDestroy
    by_cases h : 0 < p.used <;> simp [h]
  have hdestroy_item : (heapPoolDestroy p).itemSize = p.itemSize := by
    unfold heapPoolDestroy
    by_cases h : 0 < p.used <;> simp [h]
  refine ⟨?_, ?_, ?_, hdestroy_buf, hdestroy_item, ?_, ?_⟩
  · intro hpos
    rw [hdestroy_used]
    rw [ite_eq_left hpos]
  · intro hzero
    unfold heapPoolDestroy
    have hnot : ¬ 0 < p.used := by omega
    rw [ite_eq_right hnot]
  · rw [hdestroy_used]
    by_cases hpos : 0 < p.used
    · rw [ite_eq_left hpos]
      omega
    · rw [ite_eq_right hpos]
      exact Nat.le_refl _
  · intro hbad
    unfold heapPoolAddCapacity
    rw [ite_eq_left hbad]
  · intro hgood
    have hbad : ¬ (additional < 0 ∨ p.itemSize = 0) := hgood
    refine ⟨{ p with bufferLen := p.bufferLen +
        p.itemSize * additional.toNat }, ?_, rfl, Nat.le_add_right _ _, rfl, rfl⟩
    unfold heapPoolAddCapacity
    rw [ite_eq_right hbad]

/-! ## zigerr.x — error traces, location getters and rendering -/

def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

structure ErrLoc where
  file : Str
  line : Nat
  column : Nat
  offset : Nat
  deriving DecidableEq, Repr

def errEmptyLoc : ErrLoc := ⟨[], 0, 0, 0⟩

structure ErrMsg where
  message : Str
  location : ErrLoc
  notes : List Str
  deriving DecidableEq, Repr

structure ErrBundle where
  messages : List ErrMsg
  strings : List Str
  deriving DecidableEq, Repr

def errRefTraceAux : Bool → List Str → Str
  | _, [] => []
  | true, e :: es => e ++ errRefTraceAux false es
  | false, e :: es => S " -> " ++ e ++ errRefTraceAux false es

def errRefTrace (entries : List Str) : Str :=
  S "note: referenced by " ++ errRefTraceAux true entries

def errWipAddRefTrace (b : ErrBundle) (entries : List Str) : ErrBundle :=
  { b with strings := b.strings ++ [errRefTrace entries] }

def errGetLocation (b : ErrBundle) (index : Int) : ErrLoc :=
  if index < 0 then errEmptyLoc
  else if (b.messages.length : Int) ≤ index then errEmptyLoc
  else
    match b.messages[index.toNat]? with
    | some m => m.location
    | none => errEmptyLoc

def errGetString (b : ErrBundle) (index : Int) : Str :=
  if index < 0 then []
  else if (b.strings.length : Int) ≤ index then []
  else b.strings.getD index.toNat []

def errNullTerminatedString (b : ErrBundle) (index : Int) : Str :=
  errGetString b index

def errHeader (loc : ErrLoc) : Str :=
  if loc.file = [] then S "error: "
  else loc.file ++ [58] ++ decNat loc.line ++ [58] ++ decNat loc.column ++
    S ": error: "

def errNotesText : List Str → Str
  | [] => []
  | n :: ns => S "note: " ++ n ++ [10] ++ errNotesText ns

def errRenderMessage (m : ErrMsg) : Str :=
  errHeader m.location ++ m.message ++ [10] ++ errNotesText m.notes

def errConcatMap {α : Type} (f : α → Str) : List α → Str
  | [] => []
  | x :: xs => f x ++ errConcatMap f xs

def errRender (b : ErrBundle) : Str :=
  errConcatMap errRenderMessage b.messages

def errRenderToStderr (b : ErrBundle) : Option Str := some (errRender b)
def errRenderToTerminal (b : ErrBundle) : Option Str := some (errRender b)
def errRenderToWriter (b : ErrBundle) : Str := errRender b
def errGetCompileLogOutput (b : ErrBundle) : Str := errRender b

theorem errRefTrace_laws (e1 e2 : Str) (rest : List Str) :
    errRefTrace [] = S "note: referenced by " ∧
    errRefTrace [e1] = S "note: referenced by " ++ e1 ∧
    errRefTrace (e1 :: e2 :: rest) =
      S "note: referenced by " ++ e1 ++ S " -> " ++ e2 ++
        errRefTraceAux false rest ∧
    errRefTraceAux false [] = [] := by
  refine ⟨?_, ?_, ?_, rfl⟩
  · simp [errRefTrace, errRefTraceAux]
  · simp [errRefTrace, errRefTraceAux]
  · simp [errRefTrace, errRefTraceAux]

theorem errAddRefTrace_laws (b : ErrBundle) (entries : List Str) :
    (errWipAddRefTrace b entries).strings =
      b.strings ++ [errRefTrace entries] ∧
    (errWipAddRefTrace b entries).strings.length = b.strings.length + 1 ∧
    (errWipAddRefTrace b entries).messages = b.messages ∧
    (∃ pre, (errWipAddRefTrace b entries).strings =
      pre ++ [errRefTrace entries]) := by
  refine ⟨rfl, ?_, rfl, ⟨b.strings, rfl⟩⟩
  simp [errWipAddRefTrace]

theorem errGetLocation_laws (b : ErrBundle) (index : Int) :
    (index < 0 ∨ (b.messages.length : Int) ≤ index →
      errGetLocation b index = errEmptyLoc) ∧
    (0 ≤ index → index < (b.messages.length : Int) →
      ∃ m, b.messages[index.toNat]? = some m ∧
        errGetLocation b index = m.location) := by
  constructor
  · intro hbad
    unfold errGetLocation
    by_cases hneg : index < 0
    · rw [ite_eq_left hneg]
    · have hle : (b.messages.length : Int) ≤ index := by
        rcases hbad with h | h
        · exact absurd h hneg
        · exact h
      rw [ite_eq_right hneg, ite_eq_left hle]
  · intro h0 hlt
    have hto : (index.toNat : Int) = index := Int.toNat_of_nonneg h0
    have hnat : index.toNat < b.messages.length := by omega
    cases hget : b.messages[index.toNat]? with
    | none =>
        have hle := List.getElem?_eq_none_iff.mp hget
        omega
    | some m =>
        refine ⟨m, rfl, ?_⟩
        unfold errGetLocation
        rw [ite_eq_right (show ¬ index < 0 by omega)]
        rw [ite_eq_right (show ¬ (b.messages.length : Int) ≤ index by omega)]
        rw [hget]

theorem errRender_laws (m : ErrMsg) (b : ErrBundle) (i : Int) :
    (m.location.file = [] → errHeader m.location = S "error: ") ∧
    (m.location.file ≠ [] → errHeader m.location =
      m.location.file ++ [58] ++ decNat m.location.line ++ [58] ++
        decNat m.location.column ++ S ": error: ") ∧
    errRenderMessage m = errHeader m.location ++ m.message ++ [10] ++
      errNotesText m.notes ∧
    errNotesText [] = [] ∧
    (∀ (n : Str) (ns : List Str),
      errNotesText (n :: ns) = S "note: " ++ n ++ [10] ++ errNotesText ns) ∧
    errRenderToStderr b = some (errRender b) ∧
    errRenderToTerminal b = some (errRender b) ∧
    errRenderToWriter b = errRender b ∧
    errGetCompileLogOutput b = errRender b ∧
    errNullTerminatedString b i = errGetString b i := by
  refine ⟨?_, ?_, rfl, rfl, ?_, rfl, rfl, rfl, rfl, rfl⟩
  · intro h; unfold errHeader; rw [ite_eq_left h]
  · intro h; unfold errHeader; rw [ite_eq_right h]
  · intro n ns; rfl

/-! ## zjson2.x — alloc-next wrappers and scanner accessors -/

structure JDecodeState where
  text : Str
  pos : Int
  deriving DecidableEq, Repr

structure JScanner where
  decode : JDecodeState
  stack : List Str
  diagnostics : Bool
  finished : Bool
  deriving DecidableEq, Repr

structure JToken where
  kind : Nat
  text : Str
  deriving DecidableEq, Repr

inductive JRes (α : Type) where
  | ok (value : α)
  | error (message : Str)
  deriving DecidableEq, Repr

def jsonNextAllocOf (raw : JRes JToken) : JRes Str :=
  match raw with
  | .ok t => .ok t.text
  | .error msg => .error msg

def jsonNextAllocStep (raw : JRes JToken × JScanner) : JRes Str × JScanner :=
  (jsonNextAllocOf raw.1, raw.2)

def jsonScannerNextAllocMax (raw : JRes JToken × JScanner) := jsonNextAllocStep raw
def jsonScannerAllocNextIntoArrayList (raw : JRes JToken × JScanner) :=
  jsonNextAllocStep raw
def jsonScannerAllocNextIntoArrayListMax (raw : JRes JToken × JScanner) :=
  jsonNextAllocStep raw

theorem jsonScannerNextAlloc_laws (kind : Nat) (text : Str) (msg : Str) :
    (∀ st, jsonNextAllocOf (.ok ⟨kind, text⟩) = .ok text ∧
      (jsonNextAllocStep (.ok ⟨kind, text⟩, st)).1 = .ok text ∧
      (jsonNextAllocStep (.ok ⟨kind, text⟩, st)).2 = st) ∧
    (∀ st, jsonNextAllocOf (.error msg) = .error msg ∧
      (jsonNextAllocStep (.error msg, st)).1 = .error msg ∧
      (jsonNextAllocStep (.error msg, st)).2 = st) := by
  constructor
  · intro st; simp [jsonNextAllocOf, jsonNextAllocStep]
  · intro st; simp [jsonNextAllocOf, jsonNextAllocStep]

theorem jsonScannerNextAlloc_wrappers_laws (raw : JRes JToken × JScanner) :
    jsonScannerNextAllocMax raw = jsonNextAllocStep raw ∧
    jsonScannerAllocNextIntoArrayList raw = jsonNextAllocStep raw ∧
    jsonScannerAllocNextIntoArrayListMax raw = jsonNextAllocStep raw := by
  simp [jsonScannerNextAllocMax, jsonScannerAllocNextIntoArrayList,
    jsonScannerAllocNextIntoArrayListMax]

def jsonLineColAux : Nat → Str → Nat → Nat → Nat × Nat
  | 0, _, line, col => (line, col)
  | _ + 1, [], line, col => (line, col)
  | k + 1, b :: bs, line, col =>
      if b = 10 then jsonLineColAux k bs (line + 1) 0
      else jsonLineColAux k bs line (col + 1)

def jsonScannerLineCol (s : JScanner) : Nat × Nat :=
  let lim : Nat := if s.decode.pos ≤ 0 then 0 else s.decode.pos.toNat
  jsonLineColAux lim s.decode.text 0 0

def jsonScannerGetByteOffset (s : JScanner) : Int := s.decode.pos
def jsonScannerGetLine (s : JScanner) : Nat := (jsonScannerLineCol s).1
def jsonScannerGetColumn (s : JScanner) : Nat := (jsonScannerLineCol s).2

theorem jsonScannerAccessor_laws (s : JScanner) :
    jsonScannerGetByteOffset s = s.decode.pos ∧
    jsonScannerGetLine s = (jsonScannerLineCol s).1 ∧
    jsonScannerGetColumn s = (jsonScannerLineCol s).2 ∧
    (s.decode.pos ≤ 0 → jsonScannerLineCol s = (0, 0)) ∧
    jsonScannerLineCol ⟨⟨[97, 10, 98], 2⟩, [], false, false⟩ = (1, 0) := by
  refine ⟨rfl, rfl, rfl, ?_, ?_⟩
  · intro h
    unfold jsonScannerLineCol
    have hlim : (if s.decode.pos ≤ 0 then (0 : Nat) else s.decode.pos.toNat) = 0 := by
      rw [ite_eq_left h]
    rw [hlim]
    rfl
  · decide

/-! ## zighttpapi.x — chunked framing, basic auth, proxy selection, eliding -/

def asciiUpperChar (c : Nat) : Nat :=
  if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

def asciiUpper (s : Str) : Str := s.map asciiUpperChar

def asciiLowerChar (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def asciiLower (s : Str) : Str := s.map asciiLowerChar

def hexDigitLower (n : Nat) : Nat :=
  if n < 10 then 48 + n else 87 + n

def hexNatAux : Nat → Nat → Str
  | 0, n => [hexDigitLower (n % 16)]
  | fuel + 1, n =>
      if n < 16 then [hexDigitLower n]
      else hexNatAux fuel (n / 16) ++ [hexDigitLower (n % 16)]

def hexNat (n : Nat) : Str := hexNatAux (n + 1) n

def httpEncodeChunked (data : Bytes) : Bytes :=
  hexNat data.length ++ [13, 10] ++ data ++ [13, 10]

def httpEndChunked : Bytes := [48, 13, 10, 13, 10]

def httpBasicAuthValueWith (encode : Str → Str) (user password : Str) : Str :=
  S "Basic " ++ encode (user ++ [58] ++ password)

def httpBasicAuthWriteWith (encode : Str → Str) (out : Bytes)
    (user password : Str) : Bytes :=
  out ++ httpBasicAuthValueWith encode user password

def httpIsEliding (method : Str) : Bool :=
  asciiUpper method = S "HEAD"

def httpProtocolFromScheme (scheme : Str) : Str := asciiLower scheme

def httpFirstNonEmpty : List Str → Str
  | [] => []
  | v :: vs => if v = [] then httpFirstNonEmpty vs else v

def httpProxyFromEnv (values : List Str) : Str := httpFirstNonEmpty values

theorem httpEncodeChunked_laws (data : Bytes) :
    httpEncodeChunked [] = httpEndChunked ∧
    (httpEncodeChunked data).length =
      (hexNat data.length).length + data.length + 4 ∧
    (∃ pre post, httpEncodeChunked data =
      pre ++ [13, 10] ++ data ++ post) ∧
    (∃ mid, httpEncodeChunked data = hexNat data.length ++ mid) ∧
    hexNat 0 = S "0" := by
  have hzero : hexNat 0 = S "0" := by decide
  have hS0 : S "0" = [48] := by decide
  refine ⟨?_, ?_, ?_, ?_, hzero⟩
  · simp [httpEncodeChunked, httpEndChunked, hzero, hS0]
  · unfold httpEncodeChunked
    simp [List.length_append]
    omega
  · refine ⟨hexNat data.length, [13, 10], rfl⟩
  · refine ⟨[13, 10] ++ data ++ [13, 10], ?_⟩
    simp [httpEncodeChunked, List.append_assoc]

theorem httpBasicAuthWith_laws (encode : Str → Str) (user password : Str)
    (out : Bytes) :
    (∃ rest, httpBasicAuthValueWith encode user password = S "Basic " ++ rest) ∧
    httpBasicAuthValueWith encode user password =
      S "Basic " ++ encode (user ++ [58] ++ password) ∧
    (httpBasicAuthValueWith encode user password).length =
      6 + (encode (user ++ [58] ++ password)).length ∧
    httpBasicAuthWriteWith encode out user password =
      out ++ httpBasicAuthValueWith encode user password ∧
    (httpBasicAuthWriteWith encode out user password).length =
      out.length + (httpBasicAuthValueWith encode user password).length := by
  have hbasic : (S "Basic ").length = 6 := by decide
  refine ⟨⟨encode (user ++ [58] ++ password), rfl⟩, rfl, ?_, rfl, ?_⟩
  · simp [httpBasicAuthValueWith, List.length_append, hbasic]
  · simp [httpBasicAuthWriteWith, List.length_append]

theorem httpProxyFromEnv_laws (xs ys : List Str) :
    httpProxyFromEnv [] = [] ∧
    (∀ (v : Str) (vs : List Str), v ≠ [] → httpProxyFromEnv (v :: vs) = v) ∧
    (∀ (v : Str) (vs : List Str), v = [] →
      httpProxyFromEnv (v :: vs) = httpProxyFromEnv vs) ∧
    (httpProxyFromEnv xs = [] ∨ httpProxyFromEnv xs ∈ xs) ∧
    (httpProxyFromEnv (xs ++ ys) =
      if httpProxyFromEnv xs = [] then httpProxyFromEnv ys
      else httpProxyFromEnv xs) := by
  have hcons : ∀ (v : Str) (vs : List Str),
      httpFirstNonEmpty (v :: vs) =
        if v = [] then httpFirstNonEmpty vs else v := fun _ _ => rfl
  have hne : ∀ (zs : List Str), httpFirstNonEmpty zs = [] ∨
      httpFirstNonEmpty zs ∈ zs := by
    intro zs
    induction zs with
    | nil => exact Or.inl rfl
    | cons v vs ih =>
        rw [hcons]
        by_cases hv : v = []
        · rw [ite_eq_left hv]
          rcases ih with hnil | hmem
          · exact Or.inl hnil
          · exact Or.inr (by simp [hmem])
        · rw [ite_eq_right hv]
          exact Or.inr (by simp)
  have happ : ∀ (zs ws : List Str), httpFirstNonEmpty (zs ++ ws) =
      if httpFirstNonEmpty zs = [] then httpFirstNonEmpty ws
      else httpFirstNonEmpty zs := by
    intro zs
    induction zs with
    | nil =>
        intro ws
        have h0 : httpFirstNonEmpty ([] : List Str) = [] := rfl
        rw [List.nil_append, h0, ite_eq_left rfl]
    | cons v vs ih =>
        intro ws
        have happend : (v :: vs) ++ ws = v :: (vs ++ ws) := rfl
        by_cases hv : v = []
        · have hleft : httpFirstNonEmpty (v :: vs) = httpFirstNonEmpty vs := by
            rw [hcons, ite_eq_left hv]
          rw [happend, hcons, ite_eq_left hv, ih ws, hleft]
        · have hleft : httpFirstNonEmpty (v :: vs) = v := by
            rw [hcons, ite_eq_right hv]
          rw [happend, hcons, ite_eq_right hv, hleft, ite_eq_right hv]
  refine ⟨rfl, ?_, ?_, ?_, ?_⟩
  · intro v vs hv
    simp [httpProxyFromEnv, hcons, hv]
  · intro v vs hv
    simp [httpProxyFromEnv, hcons, hv]
  · exact hne xs
  · exact happ xs ys

theorem httpIsEliding_laws :
    (∀ m : Str, httpIsEliding m = true ↔ asciiUpper m = S "HEAD") ∧
    httpIsEliding (S "head") = true ∧
    httpIsEliding (S "HEAD") = true ∧
    httpIsEliding (S "GET") = false ∧
    httpProtocolFromScheme (S "HTTP") = S "http" := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro m; simp [httpIsEliding]
  · decide
  · decide
  · decide
  · decide

/-! ## zunicode2.x — WTF-8/WTF-16 conversion and lossy helper models -/

def replUtf8 : Bytes := [0xef, 0xbf, 0xbd]

def wtf8DecodeOne : Bytes → Option (Nat × Bytes)
  | [] => none
  | b0 :: rest =>
      if b0 < 0x80 then
        some (b0, rest)
      else if 0xc2 ≤ b0 ∧ b0 ≤ 0xdf then
        match rest with
        | b1 :: r =>
            if 0x80 ≤ b1 ∧ b1 ≤ 0xbf then
              some (((b0 &&& 31) <<< 6) ||| (b1 &&& 63), r)
            else none
        | [] => none
      else if 0xe0 ≤ b0 ∧ b0 ≤ 0xef then
        match rest with
        | b1 :: b2 :: r =>
            if 0x80 ≤ b1 ∧ b1 ≤ 0xbf ∧ 0x80 ≤ b2 ∧ b2 ≤ 0xbf then
              let cp := ((b0 &&& 15) <<< 12) ||| ((b1 &&& 63) <<< 6) |||
                (b2 &&& 63)
              if cp < 0x800 then none else some (cp, r)
            else none
        | _ => none
      else if 0xf0 ≤ b0 ∧ b0 ≤ 0xf4 then
        match rest with
        | b1 :: b2 :: b3 :: r =>
            if 0x80 ≤ b1 ∧ b1 ≤ 0xbf ∧ 0x80 ≤ b2 ∧ b2 ≤ 0xbf ∧
                0x80 ≤ b3 ∧ b3 ≤ 0xbf then
              let cp := ((b0 &&& 7) <<< 18) ||| ((b1 &&& 63) <<< 12) |||
                ((b2 &&& 63) <<< 6) ||| (b3 &&& 63)
              if cp < 0x10000 ∨ cp > 0x10ffff then none else some (cp, r)
            else none
        | _ => none
      else none

def wtf8EncodeCp (cp : Nat) : Bytes :=
  if cp ≤ 0x7f then [cp]
  else if cp ≤ 0x7ff then
    [0xc0 ||| (cp >>> 6), 0x80 ||| (cp &&& 0x3f)]
  else if cp ≤ 0xffff then
    [0xe0 ||| (cp >>> 12), 0x80 ||| ((cp >>> 6) &&& 0x3f),
      0x80 ||| (cp &&& 0x3f)]
  else if cp ≤ 0x10ffff then
    [0xf0 ||| (cp >>> 18), 0x80 ||| ((cp >>> 12) &&& 0x3f),
      0x80 ||| ((cp >>> 6) &&& 0x3f), 0x80 ||| (cp &&& 0x3f)]
  else []

def wtf8ToUtf8LossyGo : Nat → Bytes → Bytes
  | 0, _ => []
  | _ + 1, [] => []
  | f + 1, b0 :: rest =>
      if b0 < 0x80 then
        b0 :: wtf8ToUtf8LossyGo f rest
      else
        match wtf8DecodeOne (b0 :: rest) with
        | none => replUtf8 ++ wtf8ToUtf8LossyGo f rest
        | some (cp, rem) =>
            if 0xd800 ≤ cp ∧ cp ≤ 0xdbff then
              match wtf8DecodeOne rem with
              | some (cp2, rem2) =>
                  if 0xdc00 ≤ cp2 ∧ cp2 ≤ 0xdfff then
                    let full := 0x10000 + ((cp - 0xd800) <<< 10) + (cp2 - 0xdc00)
                    wtf8EncodeCp full ++ wtf8ToUtf8LossyGo f rem2
                  else replUtf8 ++ wtf8ToUtf8LossyGo f rem
              | none => replUtf8 ++ wtf8ToUtf8LossyGo f rem
            else if 0xdc00 ≤ cp ∧ cp ≤ 0xdfff then
              replUtf8 ++ wtf8ToUtf8LossyGo f rem
            else wtf8EncodeCp cp ++ wtf8ToUtf8LossyGo f rem

def wtf8ToUtf8LossyAux (xs : Bytes) : Bytes :=
  wtf8ToUtf8LossyGo (xs.length + 1) xs

def asciiPairs : Bytes → Bytes
  | [] => []
  | b :: rest => b :: 0 :: asciiPairs rest

def wtf8ToWtf16LeGo : Nat → Bytes → Bytes
  | 0, _ => []
  | _ + 1, [] => []
  | f + 1, b0 :: rest =>
      if b0 < 0x80 then
        [b0 % 256, (b0 / 256) % 256] ++ wtf8ToWtf16LeGo f rest
      else
        match wtf8DecodeOne (b0 :: rest) with
        | none => wtf8ToWtf16LeGo f rest
        | some (cp, rem) =>
            if cp ≤ 0xffff then
              [cp % 256, (cp / 256) % 256] ++ wtf8ToWtf16LeGo f rem
            else
              let u := cp - 0x10000
              let hi := 0xd800 + (u / 1024)
              let lo := 0xdc00 + (u % 1024)
              [hi % 256, (hi / 256) % 256, lo % 256, (lo / 256) % 256] ++
                wtf8ToWtf16LeGo f rem

def wtf8ToWtf16LeAux (xs : Bytes) : Bytes :=
  wtf8ToWtf16LeGo (xs.length + 1) xs

def wtf16FirstUnit : Bytes → Option (Nat × Bytes)
  | lo :: hi :: rest => some (lo + hi * 256, rest)
  | _ => none

def wtf16LeToWtf8Go : Nat → Bytes → Bytes
  | 0, _ => []
  | f + 1, data =>
      match wtf16FirstUnit data with
      | none => []
      | some (u, rest) =>
          if 0xd800 ≤ u ∧ u ≤ 0xdbff then
            match wtf16FirstUnit rest with
            | some (u2, rest2) =>
                if 0xdc00 ≤ u2 ∧ u2 ≤ 0xdfff then
                  let cp := 0x10000 + ((u - 0xd800) <<< 10) + (u2 - 0xdc00)
                  wtf8EncodeCp cp ++ wtf16LeToWtf8Go f rest2
                else
                  wtf8EncodeCp u ++ wtf16LeToWtf8Go f rest
            | none => wtf8EncodeCp u ++ wtf16LeToWtf8Go f rest
          else
            wtf8EncodeCp u ++ wtf16LeToWtf8Go f rest

def wtf16LeToWtf8Aux (xs : Bytes) : Bytes :=
  wtf16LeToWtf8Go (xs.length + 1) xs

theorem wtf8Lossy_ascii (xs : Bytes) (h : ∀ b ∈ xs, b < 128) :
    wtf8ToUtf8LossyAux xs = xs := by
  induction xs with
  | nil => rfl
  | cons b rest ih =>
      have hb : b < 128 := h b (by simp)
      have hrest : ∀ x ∈ rest, x < 128 := by
        intro x hx; exact h x (List.mem_cons_of_mem b hx)
      unfold wtf8ToUtf8LossyAux
      have hlen : (b :: rest).length + 1 = (rest.length + 1) + 1 := by simp
      rw [hlen, wtf8ToUtf8LossyGo.eq_3, ite_eq_left hb]
      have hrec : wtf8ToUtf8LossyGo (rest.length + 1) rest = rest := by
        rw [← show wtf8ToUtf8LossyAux rest =
          wtf8ToUtf8LossyGo (rest.length + 1) rest from rfl]
        exact ih hrest
      rw [hrec]

theorem wtf8Lossy_invalid_ff :
    wtf8ToUtf8LossyAux [255] = [239, 191, 189] := by
  decide

theorem wtf8ToWtf16Le_ascii (xs : Bytes) (h : ∀ b ∈ xs, b < 128) :
    wtf8ToWtf16LeAux xs = asciiPairs xs := by
  induction xs with
  | nil => rfl
  | cons b rest ih =>
      have hb : b < 128 := h b (by simp)
      have hrest : ∀ x ∈ rest, x < 128 := by
        intro x hx; exact h x (List.mem_cons_of_mem b hx)
      unfold wtf8ToWtf16LeAux
      have hlen : (b :: rest).length + 1 = (rest.length + 1) + 1 := by simp
      rw [hlen, wtf8ToWtf16LeGo.eq_3, ite_eq_left hb]
      have hrec : wtf8ToWtf16LeGo (rest.length + 1) rest = asciiPairs rest := by
        rw [← show wtf8ToWtf16LeAux rest =
          wtf8ToWtf16LeGo (rest.length + 1) rest from rfl]
        exact ih hrest
      rw [hrec]
      have hmod : b % 256 = b := Nat.mod_eq_of_lt (by omega)
      have hdiv : b / 256 = 0 := Nat.div_eq_of_lt (by omega)
      rw [hmod, hdiv]
      rfl

theorem wtf16LeToWtf8_ascii (xs : Bytes) (h : ∀ b ∈ xs, b < 128) :
    wtf16LeToWtf8Aux (asciiPairs xs) = xs := by
  have hpair : ∀ (b : Nat) (r : Bytes),
      wtf16FirstUnit (b :: 0 :: asciiPairs r) = some (b, asciiPairs r) := by
    intro b r; simp [wtf16FirstUnit]
  have hgo : ∀ (ys : Bytes) (k : Nat), (∀ b ∈ ys, b < 128) →
      2 * ys.length ≤ k → wtf16LeToWtf8Go k (asciiPairs ys) = ys := by
    intro ys
    induction ys with
    | nil =>
        intro k _ _hk
        cases k with
        | zero => rfl
        | succ f =>
            have ha : asciiPairs ([] : Bytes) = [] := rfl
            rw [ha]
            simp [wtf16LeToWtf8Go, wtf16FirstUnit]
    | cons b rest ih =>
        intro k hk hle
        have hb : b < 128 := hk b (by simp)
        have hrest : ∀ x ∈ rest, x < 128 := by
          intro x hx; exact hk x (List.mem_cons_of_mem b hx)
        have hpairs : asciiPairs (b :: rest) = b :: 0 :: asciiPairs rest := rfl
        rw [hpairs]
        cases k with
        | zero => simp at hle
        | succ f =>
            have hkf : 2 * rest.length ≤ f := by simp at hle; omega
            rw [wtf16LeToWtf8Go.eq_2, hpair b rest]
            dsimp only
            have hnot : ¬ (0xd800 ≤ b ∧ b ≤ 0xdbff) := by omega
            rw [ite_eq_right hnot]
            have henc : wtf8EncodeCp b = [b] := by
              rw [wtf8EncodeCp.eq_1]
              have hle2 : b ≤ 0x7f := by omega
              rw [ite_eq_left hle2]
            rw [henc]
            have hrec := ih f hrest hkf
            rw [hrec]
            rfl
  have hplen : ∀ (ys : Bytes), (asciiPairs ys).length = 2 * ys.length := by
    intro ys
    induction ys with
    | nil => rfl
    | cons b r ih =>
        have hp : asciiPairs (b :: r) = b :: 0 :: asciiPairs r := rfl
        rw [hp]
        simp [ih]
        omega
  unfold wtf16LeToWtf8Aux
  rw [hplen xs]
  exact hgo xs (2 * xs.length + 1) h (Nat.le_add_right _ 1)

/-! ## zhashalg.x — Adler-32 composition, CityHash seeds, hashInt period -/

def zhAdlerGo (s1 s2 : Nat) : Bytes → Nat × Nat
  | [] => (s1, s2)
  | b :: bs =>
      let s1' := (s1 + b) % 65521
      zhAdlerGo s1' ((s2 + s1') % 65521) bs

def zhAdlerPermute (state : Nat) (input : Bytes) : Nat :=
  let s1 := state % 65536
  let s2 := (state / 65536) % 65536
  let p := zhAdlerGo s1 s2 input
  p.2 * 65536 + p.1

/-- Feeding two buffers sequentially to Adler-32 equals hashing their
    concatenation once (`zhashalg_adler32_update` composition). -/
theorem zhAdler32_append (state : Nat) (xs ys : Bytes) :
    zhAdlerPermute state (xs ++ ys) =
      zhAdlerPermute (zhAdlerPermute state xs) ys := by
  have hbounds : ∀ (s1 s2 : Nat) (bs : Bytes),
      s1 < 65536 → s2 < 65536 →
      (zhAdlerGo s1 s2 bs).1 < 65536 ∧ (zhAdlerGo s1 s2 bs).2 < 65536 := by
    intro s1 s2 bs h1 h2
    induction bs generalizing s1 s2 with
    | nil => exact ⟨h1, h2⟩
    | cons b bs ih =>
        rw [zhAdlerGo.eq_2]
        dsimp only
        have hm1 : (s1 + b) % 65521 < 65536 := by
          have := Nat.mod_lt (s1 + b) (by decide : 0 < 65521)
          omega
        have hm2 : (s2 + (s1 + b) % 65521) % 65521 < 65536 := by
          have := Nat.mod_lt (s2 + (s1 + b) % 65521) (by decide : 0 < 65521)
          omega
        exact ih _ _ hm1 hm2
  have happ : ∀ (s1 s2 : Nat) (xs : Bytes) (ys : Bytes),
      zhAdlerGo s1 s2 (xs ++ ys) =
        zhAdlerGo (zhAdlerGo s1 s2 xs).1 (zhAdlerGo s1 s2 xs).2 ys := by
    intro s1 s2 xs
    induction xs generalizing s1 s2 with
    | nil => intro ys; rfl
    | cons b xs ih =>
        intro ys
        rw [List.cons_append, zhAdlerGo.eq_2, zhAdlerGo.eq_2]
        dsimp only
        exact ih _ _ ys
  let s1 := state % 65536
  let s2 := (state / 65536) % 65536
  let p := zhAdlerGo s1 s2 xs
  have hp := hbounds s1 s2 xs
    (Nat.mod_lt state (by decide : 0 < 65536))
    (Nat.mod_lt (state / 65536) (by decide : 0 < 65536))
  have hp1 : p.1 < 65536 := hp.1
  have hp2 : p.2 < 65536 := hp.2
  have hlow : (p.2 * 65536 + p.1) % 65536 = p.1 := by
    rw [Nat.mul_comm p.2 65536, Nat.mul_add_mod]
    exact Nat.mod_eq_of_lt hp1
  have hhigh : ((p.2 * 65536 + p.1) / 65536) % 65536 = p.2 := by
    rw [Nat.mul_comm p.2 65536]
    rw [Nat.mul_add_div (m := 65536) (by decide)]
    rw [Nat.div_eq_of_lt hp1]
    rw [Nat.add_zero]
    exact Nat.mod_eq_of_lt hp2
  unfold zhAdlerPermute
  dsimp only
  rw [happ]
  have hperm : (zhAdlerGo (state % 65536) ((state / 65536) % 65536) xs).2 *
      65536 + (zhAdlerGo (state % 65536) ((state / 65536) % 65536) xs).1 =
      p.2 * 65536 + p.1 := rfl
  rw [hperm, hlow, hhigh]

/-! ### CityHash seed wrappers -/

def zhCityMod : Nat := 18446744073709551616
def zhCityK2 : Nat := 11160318154034397263

def zhCityLen16Mul (low high mul : Nat) : Nat :=
  let m := zhCityMod
  let a0 := (((low % m) ^^^ (high % m)) * (mul % m)) % m
  let a1 := (a0 ^^^ (a0 / 2 ^ 47)) % m
  let b0 := (((high % m) ^^^ a1) * (mul % m)) % m
  let b1 := (b0 ^^^ (b0 / 2 ^ 47)) % m
  (b1 * (mul % m)) % m

def zhCityLen16 (u v : Nat) : Nat :=
  zhCityLen16Mul u v 11376068507788127593

def zhCityHash64WithSeeds (h seed0 seed1 : Nat) : Nat :=
  zhCityLen16 ((h % zhCityMod + zhCityMod - seed0 % zhCityMod) % zhCityMod)
    seed1

def zhCityHash64WithSeed (h seed : Nat) : Nat :=
  zhCityHash64WithSeeds h zhCityK2 seed

/-- CityHash seed wrappers are bounded 64-bit results; the single-seed form
    instantiates the two-seed form with the standard `k2` seed. -/
theorem zhCityHashSeed_laws (h seed0 seed1 seed : Nat) :
    zhCityHash64WithSeeds h seed0 seed1 < zhCityMod ∧
    zhCityHash64WithSeed h seed = zhCityHash64WithSeeds h zhCityK2 seed ∧
    zhCityHash64WithSeeds h seed0 seed1 =
      zhCityLen16 ((h % zhCityMod + zhCityMod - seed0 % zhCityMod) %
        zhCityMod) seed1 ∧
    zhCityHash64WithSeeds 0 0 0 = 0 := by
  refine ⟨?_, rfl, rfl, by decide⟩
  unfold zhCityHash64WithSeeds
  exact Nat.mod_lt _ (by decide)

/-! ### hashInt periodicity -/

def zhU64 : Nat := 18446744073709551616
def zhHashShr (x : Nat) (k : Nat) : Nat := x / 2 ^ k
def zhHashIntC : Nat := zhU64 - 4710160504952957587

def zhHashInt (value : Nat) : Nat :=
  let x0 := value % zhU64
  let x1 := ((x0 ^^^ zhHashShr x0 32) * zhHashIntC) % zhU64
  let x2 := ((x1 ^^^ zhHashShr x1 29) * zhHashIntC) % zhU64
  let x3 := ((x2 ^^^ zhHashShr x2 32) * zhHashIntC) % zhU64
  (x3 ^^^ zhHashShr x3 29) % zhU64

/-- `hashInt` depends only on the input modulo `2^64` (`zhashalg_hash_int`
    uses `math.wrapping_mul` / logical shifts throughout). -/
theorem zhHashInt_periodic (value : Nat) :
    zhHashInt (value + zhU64) = zhHashInt value ∧
    zhHashInt (value % zhU64) = zhHashInt value := by
  have hmod : (value + zhU64) % zhU64 = value % zhU64 := by
    rw [Nat.add_mod, Nat.mod_self, Nat.add_zero, Nat.mod_mod]
  constructor
  · unfold zhHashInt
    rw [hmod]
  · unfold zhHashInt
    rw [Nat.mod_mod]

/-! ## ztestalg.x — Smith hash-weighted variants and range helpers -/

def ztNext (seed : Nat) : Nat × Nat :=
  let v := (((seed % 65536) * 32749) + 12345) % 2147483648
  (v, v)

def ztValue (seed hash : Nat) : Nat := (ztNext (seed + hash)).1

def ztValueWithHash (seed hash : Nat) : Nat × Nat :=
  ztNext (seed + hash)

def ztValueWeightedWithHash (seed hash weight : Nat) : Nat × Nat :=
  let p := ztNext (seed + hash)
  ((p.1 % 100) * weight, p.2)

def ztBoolWeighted (seed hash weight : Nat) : Bool :=
  decide (ztValue seed hash % 100 < weight)

/-- `smith_value_with_hash` returns `smith_next(seed + hash)`; the weighted
    variant multiplies `value % 100` by the weight and keeps `next`. -/
theorem testSmithValueWeighted_spec (seed hash weight : Nat) :
    ztValueWithHash seed hash = ztNext (seed + hash) ∧
    ztValueWeightedWithHash seed hash weight =
      ((ztValue seed hash % 100) * weight, (ztNext (seed + hash)).2) ∧
    (ztValueWeightedWithHash seed hash weight).1 ≤ 99 * weight ∧
    (ztValueWeightedWithHash seed hash weight).2 = (ztNext (seed + hash)).2 := by
  refine ⟨rfl, rfl, ?_, rfl⟩
  have hlt : ztValue seed hash % 100 < 100 := Nat.mod_lt _ (by decide)
  exact Nat.mul_le_mul_right weight (by omega)

/-- Hash-weighted boolean Smith helper: true exactly when `value % 100` is
    below the weight; weight 0 is always false and weight ≥ 100 always true. -/
theorem testSmithBoolWeighted_spec (seed hash weight : Nat) :
    (ztBoolWeighted seed hash weight = true ↔ ztValue seed hash % 100 < weight) ∧
    ztBoolWeighted seed hash 0 = false ∧
    (100 ≤ weight → ztBoolWeighted seed hash weight = true) := by
  refine ⟨?_, ?_, ?_⟩
  · simp [ztBoolWeighted]
  · simp [ztBoolWeighted]
  · intro h
    unfold ztBoolWeighted
    have hlt : ztValue seed hash % 100 < 100 := Nat.mod_lt _ (by decide)
    have hc : ztValue seed hash % 100 < weight := by omega
    simp [hc]

def ztRangeLess (seed hash : Nat) (limit : Int) : Nat × Nat :=
  let p := ztNext (seed + hash)
  if limit ≤ 0 then (0, p.2) else (p.1 % limit.toNat, p.2)

def ztRangeAtMost (seed hash : Nat) (limit : Int) : Nat × Nat :=
  ztRangeLess seed hash (limit + 1)

/-- `smith_value_range_less_than_with_hash` returns 0 for nonpositive limits
    and `value % limit` otherwise; `..._at_most_with_hash` delegates with
    `limit + 1`, keeping `next` unchanged and respecting the bounds. -/
theorem testSmithRange_spec (seed hash : Nat) (limit : Int) :
    (limit ≤ 0 → ztRangeLess seed hash limit = (0, (ztNext (seed + hash)).2)) ∧
    (0 < limit → (ztRangeLess seed hash limit).1 < limit.toNat) ∧
    (ztRangeLess seed hash limit).2 = (ztNext (seed + hash)).2 ∧
    ztRangeAtMost seed hash limit = ztRangeLess seed hash (limit + 1) ∧
    (0 ≤ limit → (ztRangeAtMost seed hash limit).1 ≤ limit.toNat) := by
  refine ⟨?_, ?_, ?_, rfl, ?_⟩
  · intro hle
    unfold ztRangeLess
    rw [ite_eq_left hle]
  · intro hpos
    unfold ztRangeLess
    rw [ite_eq_right (show ¬ limit ≤ 0 by omega)]
    exact Nat.mod_lt _ (by omega)
  · unfold ztRangeLess
    by_cases hle : limit ≤ 0
    · rw [ite_eq_left hle]
    · rw [ite_eq_right hle]
  · intro hnonneg
    unfold ztRangeAtMost
    have hpos : (0 : Int) < limit + 1 := by omega
    have hstep : ztRangeLess seed hash (limit + 1) =
        (((ztNext (seed + hash)).1 % (limit + 1).toNat),
          (ztNext (seed + hash)).2) := by
      unfold ztRangeLess
      rw [ite_eq_right (show ¬ (limit + 1) ≤ 0 by omega)]
    rw [hstep]
    have hlt : (ztNext (seed + hash)).1 % (limit + 1).toNat <
        (limit + 1).toNat := Nat.mod_lt _ (by omega)
    have hto : (limit + 1).toNat = limit.toNat + 1 := by
      have h1 : (limit + 1).toNat = (limit.toNat + 1) := by
        omega
      exact h1
    omega

/-! ## zigrender.x — init flags, writes, newline, and stack helpers -/

structure ZRender where
  data : Bytes
  indentStack : List Int
  spaceStack : List Int
  indentCommitting : Bool
  spaceMode : Bool
  indentDelta : Int
  newlineCount : Nat
  lastSpaceIndent : Int
  deriving DecidableEq, Repr

def zrInit (indentDelta : Int) : ZRender :=
  ⟨[], [], [], true, false, indentDelta, 0, 0⟩

def zrWriteAll (r : ZRender) (text : Bytes) : ZRender :=
  { r with data := r.data ++ text }

def zrWriteByte (r : ZRender) (byteValue : Nat) : ZRender :=
  zrWriteAll r [byteValue &&& 255]

def zrPrint (r : ZRender) (text : Bytes) : ZRender := zrWriteAll r text

def zrEnableIndentCommitting (r : ZRender) : ZRender :=
  { r with indentCommitting := true }
def zrDisableIndentCommitting (r : ZRender) : ZRender :=
  { r with indentCommitting := false }
def zrEnableSpaceMode (r : ZRender) : ZRender :=
  { r with spaceMode := true }
def zrDisableSpaceMode (r : ZRender) : ZRender :=
  { r with spaceMode := false }
def zrSetIndentDelta (r : ZRender) (delta : Int) : ZRender :=
  { r with indentDelta := delta }

def zrTopIndent (r : ZRender) : Int :=
  match r.indentStack with
  | [] => 0
  | x :: _ => x

def zrTopSpace (r : ZRender) : Int :=
  match r.spaceStack with
  | [] => 0
  | x :: _ => x

def zrPushIndent (r : ZRender) (amount : Int) : ZRender :=
  { r with indentStack := (zrTopIndent r + amount) :: r.indentStack }

def zrPopIndent (r : ZRender) : ZRender × Int :=
  match r.indentStack with
  | [] => (r, 0)
  | x :: xs => ({ r with indentStack := xs }, x)

def zrForcePushIndent (r : ZRender) (amount : Int) : ZRender :=
  { r with
    indentStack := amount :: r.indentStack
    lastSpaceIndent := Int.ofNat (r.indentStack.length + 1) }

def zrForceLastIndent (r : ZRender) (amount : Int) : ZRender :=
  match r.indentStack with
  | [] => { r with indentStack := [amount], lastSpaceIndent := 1 }
  | _ :: xs =>
      { r with
        indentStack := amount :: xs
        lastSpaceIndent := Int.ofNat (xs.length + 1) }

def zrPushSpace (r : ZRender) (amount : Int) : ZRender :=
  { r with spaceStack := (zrTopSpace r + amount) :: r.spaceStack }

def zrPopSpace (r : ZRender) : ZRender × Int :=
  match r.spaceStack with
  | [] => (r, 0)
  | x :: xs => ({ r with spaceStack := xs }, x)

def zrInsertNewline (r : ZRender) : ZRender :=
  let spaces := zrTopIndent r
  let pad : Bytes := if 0 < spaces then List.replicate spaces.toNat 32 else []
  { r with
    data := r.data ++ [10] ++ pad
    newlineCount := r.newlineCount + 1
    lastSpaceIndent := spaces }

def zrSplatByteAll (r : ZRender) (byteValue : Nat) (count : Int) : ZRender :=
  if 0 < count then
    { r with data := r.data ++
        List.replicate count.toNat (byteValue &&& 255) }
  else r

def zrIsLineOverIndented (r : ZRender) : Bool :=
  decide (r.lastSpaceIndent > r.indentDelta)

theorem zigRender_init_flags_laws (delta : Int) (r : ZRender) :
    (zrInit delta).data = [] ∧ (zrInit delta).indentStack = [] ∧
    (zrInit delta).spaceStack = [] ∧
    (zrInit delta).indentCommitting = true ∧
    (zrInit delta).spaceMode = false ∧
    (zrInit delta).indentDelta = delta ∧
    (zrInit delta).newlineCount = 0 ∧
    (zrInit delta).lastSpaceIndent = 0 ∧
    (zrEnableIndentCommitting r).indentCommitting = true ∧
    (zrDisableIndentCommitting r).indentCommitting = false ∧
    (zrEnableSpaceMode r).spaceMode = true ∧
    (zrDisableSpaceMode r).spaceMode = false ∧
    (zrSetIndentDelta r delta).indentDelta = delta ∧
    (zrEnableSpaceMode r).data = r.data ∧
    (zrSetIndentDelta r delta).indentStack = r.indentStack ∧
    (zrIsLineOverIndented r = true ↔ r.lastSpaceIndent > r.indentDelta) ∧
    (zrIsLineOverIndented (zrInit delta) = true ↔ delta < 0) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, ?_, ?_⟩
  · simp [zrIsLineOverIndented]
  · simp [zrIsLineOverIndented, zrInit]

theorem zigRender_write_splat_laws (r : ZRender) (text a b : Bytes)
    (byteValue : Nat) (count : Int) :
    (zrWriteAll r text).data = r.data ++ text ∧
    (zrWriteAll r text).data.length = r.data.length + text.length ∧
    (zrWriteAll r text).indentStack = r.indentStack ∧
    (zrWriteAll (zrWriteAll r a) b).data = (zrWriteAll r (a ++ b)).data ∧
    (zrWriteByte r byteValue).data = r.data ++ [byteValue &&& 255] ∧
    (zrWriteByte r byteValue).data.length = r.data.length + 1 ∧
    byteValue &&& 255 < 256 ∧
    zrPrint r text = zrWriteAll r text ∧
    (0 < count → ∃ tail, (zrSplatByteAll r byteValue count).data =
      r.data ++ tail ∧ tail.length = count.toNat ∧
      ∀ x ∈ tail, x < 256) ∧
    (count ≤ 0 → (zrSplatByteAll r byteValue count).data = r.data) := by
  have hand : ∀ (x y : Nat), x &&& y ≤ y := by
    intro x y; exact Nat.and_le_right
  have hbound : byteValue &&& 255 < 256 := by
    have hle := hand byteValue 255
    omega
  have hrep : ∀ (n v : Nat), v < 256 → ∀ x ∈ List.replicate n v, x < 256 := by
    intro n v hv x hx
    induction n with
    | zero => simp at hx
    | succ n ih =>
        rw [List.replicate_succ] at hx
        rcases List.mem_cons.mp hx with rfl | hmem
        · exact hv
        · exact ih hmem
  refine ⟨rfl, ?_, rfl, ?_, rfl, ?_, hbound, rfl, ?_, ?_⟩
  · simp [zrWriteAll, List.length_append]
  · simp [zrWriteAll, List.append_assoc]
  · simp [zrWriteByte, zrWriteAll]
  · intro hpos
    refine ⟨List.replicate count.toNat (byteValue &&& 255), ?_, ?_, ?_⟩
    · unfold zrSplatByteAll
      rw [ite_eq_left hpos]
    · simp
    · intro x hx
      exact hrep count.toNat (byteValue &&& 255) hbound x hx
  · intro hle
    unfold zrSplatByteAll
    rw [ite_eq_right (show ¬ 0 < count by omega)]

theorem zigRender_newline_laws (r : ZRender) :
    let spaces := zrTopIndent r
    let pad : Bytes := if 0 < spaces then List.replicate spaces.toNat 32 else []
    (zrInsertNewline r).newlineCount = r.newlineCount + 1 ∧
    (zrInsertNewline r).lastSpaceIndent = spaces ∧
    (zrInsertNewline r).data = r.data ++ [10] ++ pad ∧
    (zrInsertNewline r).data.length = r.data.length + 1 + pad.length ∧
    (r.indentStack = [] → (zrInsertNewline r).lastSpaceIndent = 0 ∧
      (zrInsertNewline r).data = r.data ++ [10]) ∧
    (r.indentStack = [] → zrTopIndent r = 0) ∧
    (r.indentStack ≠ [] → ∃ top rest, r.indentStack = top :: rest ∧
      zrTopIndent r = top) := by
  dsimp only
  refine ⟨rfl, rfl, rfl, ?_, ?_, ?_, ?_⟩
  · unfold zrInsertNewline
    simp [List.length_append]
    omega
  · intro hnil
    have htop : zrTopIndent r = 0 := by simp [zrTopIndent, hnil]
    refine ⟨htop, ?_⟩
    unfold zrInsertNewline
    simp [htop]
  · intro hnil
    simp [zrTopIndent, hnil]
  · intro hne
    cases hs : r.indentStack with
    | nil => contradiction
    | cons top rest =>
        exact ⟨top, rest, rfl, by unfold zrTopIndent; rw [hs]⟩

theorem zigRender_stack_laws (r : ZRender) (amount : Int) :
    zrTopIndent (zrPushIndent r amount) = zrTopIndent r + amount ∧
    (zrPushIndent r amount).indentStack.length = r.indentStack.length + 1 ∧
    (r.indentStack = [] → (zrPopIndent r).1 = r ∧ (zrPopIndent r).2 = 0) ∧
    (r.indentStack ≠ [] → (zrPopIndent r).2 = zrTopIndent r ∧
      ∃ top rest, r.indentStack = top :: rest ∧
        (zrPopIndent r).1.indentStack = rest) ∧
    (zrForcePushIndent r amount).indentStack = amount :: r.indentStack ∧
    (zrForcePushIndent r amount).lastSpaceIndent =
      Int.ofNat (r.indentStack.length + 1) ∧
    (zrForcePushIndent r amount).data = r.data ∧
    (r.indentStack = [] → (zrForceLastIndent r amount).indentStack = [amount] ∧
      (zrForceLastIndent r amount).lastSpaceIndent = 1) ∧
    (∀ top rest, r.indentStack = top :: rest →
      (zrForceLastIndent r amount).indentStack = amount :: rest ∧
      (zrForceLastIndent r amount).lastSpaceIndent =
        Int.ofNat (rest.length + 1)) ∧
    zrTopSpace (zrPushSpace r amount) = zrTopSpace r + amount ∧
    (zrPushSpace r amount).spaceStack.length = r.spaceStack.length + 1 ∧
    (r.spaceStack = [] → (zrPopSpace r).1 = r ∧ (zrPopSpace r).2 = 0) ∧
    (r.spaceStack ≠ [] → (zrPopSpace r).2 = zrTopSpace r ∧
      ∃ top rest, r.spaceStack = top :: rest ∧
        (zrPopSpace r).1.spaceStack = rest) := by
  refine ⟨?_, ?_, ?_, ?_, rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [zrPushIndent, zrTopIndent]
  · simp [zrPushIndent]
  · intro hnil
    have hpop : zrPopIndent r = (r, 0) := by simp [zrPopIndent, hnil]
    rw [hpop]
    exact ⟨rfl, rfl⟩
  · intro hne
    cases hs : r.indentStack with
    | nil => contradiction
    | cons top rest =>
        simp [zrPopIndent, zrTopIndent, hs]
  · intro hnil
    have hFL : zrForceLastIndent r amount =
        { r with indentStack := [amount], lastSpaceIndent := 1 } := by
      unfold zrForceLastIndent
      rw [hnil]
    rw [hFL]
    exact ⟨rfl, rfl⟩
  · intro top rest hcons
    have hFL : zrForceLastIndent r amount =
        { r with
          indentStack := amount :: rest
          lastSpaceIndent := Int.ofNat (rest.length + 1) } := by
      unfold zrForceLastIndent
      rw [hcons]
    rw [hFL]
    exact ⟨rfl, rfl⟩
  · simp [zrPushSpace, zrTopSpace]
  · simp [zrPushSpace]
  · intro hnil
    have hpop : zrPopSpace r = (r, 0) := by simp [zrPopSpace, hnil]
    rw [hpop]
    exact ⟨rfl, rfl⟩
  · intro hne
    cases hs : r.spaceStack with
    | nil => contradiction
    | cons top rest =>
        simp [zrPopSpace, zrTopSpace, hs]

/-! ## zigspirv.x — builtin descriptors, instruction builders, bit laws -/

structure ZsBuiltin where
  name : Str
  storageClass : Str
  components : Nat
  scalarType : Str
  builtinId : Nat
  deriving DecidableEq, Repr

def zsBuiltin (name storageClass : Str) (components : Nat)
    (scalarType : Str) (builtinId : Nat) : ZsBuiltin :=
  ⟨name, storageClass, components, scalarType, builtinId⟩

def zsPositionIn := zsBuiltin (S "position") (S "input") 4 (S "f32") 0
def zsPositionOut := zsBuiltin (S "position") (S "output") 4 (S "f32") 0
def zsPointSizeIn := zsBuiltin (S "point_size") (S "input") 1 (S "f32") 1
def zsPointSizeOut := zsBuiltin (S "point_size") (S "output") 1 (S "f32") 1
def zsInvocationId := zsBuiltin (S "invocation_id") (S "input") 1 (S "u32") 4424
def zsFragCoord := zsBuiltin (S "frag_coord") (S "input") 4 (S "f32") 15
def zsPointCoord := zsBuiltin (S "point_coord") (S "input") 2 (S "f32") 16
def zsFragDepth := zsBuiltin (S "frag_depth") (S "output") 1 (S "f32") 22
def zsNumWorkgroups := zsBuiltin (S "num_workgroups") (S "input") 3 (S "u32") 24
def zsWorkgroupSize := zsBuiltin (S "workgroup_size") (S "input") 3 (S "u32") 25
def zsWorkgroupId := zsBuiltin (S "workgroup_id") (S "input") 3 (S "u32") 26
def zsLocalInvocationId :=
  zsBuiltin (S "local_invocation_id") (S "input") 3 (S "u32") 27
def zsGlobalInvocationId :=
  zsBuiltin (S "global_invocation_id") (S "input") 3 (S "u32") 28
def zsVertexIndex := zsBuiltin (S "vertex_index") (S "input") 1 (S "u32") 42
def zsInstanceIndex := zsBuiltin (S "instance_index") (S "input") 1 (S "u32") 43

def zsBuiltins : List ZsBuiltin :=
  [zsPositionIn, zsPositionOut, zsPointSizeIn, zsPointSizeOut, zsInvocationId,
   zsFragCoord, zsPointCoord, zsFragDepth, zsNumWorkgroups, zsWorkgroupSize,
   zsWorkgroupId, zsLocalInvocationId, zsGlobalInvocationId, zsVertexIndex,
   zsInstanceIndex]

/-- The generic builtin constructor preserves its five fields and the 15
    declaration-table builtins match the source names, storage classes,
    component counts, scalar types and builtin IDs in order. -/
theorem zigSpirvBuiltin_laws :
    zsBuiltins.length = 15 ∧
    zsBuiltins.map (fun b => b.name) =
      [S "position", S "position", S "point_size", S "point_size",
       S "invocation_id", S "frag_coord", S "point_coord", S "frag_depth",
       S "num_workgroups", S "workgroup_size", S "workgroup_id",
       S "local_invocation_id", S "global_invocation_id", S "vertex_index",
       S "instance_index"] ∧
    zsBuiltins.map (fun b => b.storageClass) =
      [S "input", S "output", S "input", S "output", S "input", S "input",
       S "input", S "output", S "input", S "input", S "input", S "input",
       S "input", S "input", S "input"] ∧
    zsBuiltins.map (fun b => b.components) =
      [4, 4, 1, 1, 1, 4, 2, 1, 3, 3, 3, 3, 3, 1, 1] ∧
    zsBuiltins.map (fun b => b.scalarType) =
      [S "f32", S "f32", S "f32", S "f32", S "u32", S "f32", S "f32",
       S "f32", S "u32", S "u32", S "u32", S "u32", S "u32", S "u32",
       S "u32"] ∧
    zsBuiltins.map (fun b => b.builtinId) =
      [0, 0, 1, 1, 4424, 15, 16, 22, 24, 25, 26, 27, 28, 42, 43] ∧
    zsBuiltin (S "x") (S "input") 2 (S "u32") 7 =
      ⟨S "x", S "input", 2, S "u32", 7⟩ := by
  decide

structure ZsInstruction where
  opcode : Nat
  name : Str
  executionScope : Str
  memoryScope : Str
  semanticsBits : Nat
  operands : List Nat
  sym : Str
  deriving DecidableEq, Repr

def zsSpecConstant (defaultValue specId : Nat) : ZsInstruction :=
  ⟨50, S "OpSpecConstant", S "constant", S "none", 0, [defaultValue, specId], []⟩

def zsImageSampleImplicitLod (imageRef coordinate : Nat) : ZsInstruction :=
  ⟨87, S "OpImageSampleImplicitLod", S "shader", S "image", 0,
    [imageRef, coordinate], []⟩

def zsImageQuerySize (imageRef : Nat) : ZsInstruction :=
  ⟨104, S "OpImageQuerySize", S "shader", S "image", 0, [imageRef], []⟩

def zsImageWrite (imageRef coordinate texel : Nat) : ZsInstruction :=
  ⟨99, S "OpImageWrite", S "shader", S "image", 0,
    [imageRef, coordinate, texel], []⟩

def zsSetMeshOutputs (vertexCount primitiveCount : Nat) : ZsInstruction :=
  ⟨5296, S "OpSetMeshOutputsEXT", S "mesh", S "output", 0,
    [vertexCount, primitiveCount], []⟩

/-- Symbolic SPIR-V instruction builders keep their fixed opcode, name,
    execution/memory scope, zero semantics bits, operand order and empty
    symbol fields. -/
theorem zigSpirvInstructionBuilders_laws (d s i c t v p : Nat) :
    (zsSpecConstant d s).opcode = 50 ∧
    (zsSpecConstant d s).name = S "OpSpecConstant" ∧
    (zsSpecConstant d s).executionScope = S "constant" ∧
    (zsSpecConstant d s).memoryScope = S "none" ∧
    (zsSpecConstant d s).semanticsBits = 0 ∧
    (zsSpecConstant d s).operands = [d, s] ∧
    (zsSpecConstant d s).sym = [] ∧
    (zsImageSampleImplicitLod i c).opcode = 87 ∧
    (zsImageSampleImplicitLod i c).name = S "OpImageSampleImplicitLod" ∧
    (zsImageSampleImplicitLod i c).operands = [i, c] ∧
    (zsImageQuerySize i).opcode = 104 ∧
    (zsImageQuerySize i).name = S "OpImageQuerySize" ∧
    (zsImageQuerySize i).operands = [i] ∧
    (zsImageWrite i c t).opcode = 99 ∧
    (zsImageWrite i c t).name = S "OpImageWrite" ∧
    (zsImageWrite i c t).operands = [i, c, t] ∧
    (zsSetMeshOutputs v p).opcode = 5296 ∧
    (zsSetMeshOutputs v p).name = S "OpSetMeshOutputsEXT" ∧
    (zsSetMeshOutputs v p).executionScope = S "mesh" ∧
    (zsSetMeshOutputs v p).memoryScope = S "output" ∧
    (zsSetMeshOutputs v p).operands = [v, p] ∧
    (zsSpecConstant d s).opcode ≠ (zsImageWrite i c t).opcode ∧
    (zsImageSampleImplicitLod i c).opcode ≠ (zsImageQuerySize i).opcode := by
  simp [zsSpecConstant, zsImageSampleImplicitLod, zsImageQuerySize,
    zsImageWrite, zsSetMeshOutputs]

structure ZsSemantics where
  acquire : Bool
  release : Bool
  acquireRelease : Bool
  sequentiallyConsistent : Bool
  uniformMemory : Bool
  subgroupMemory : Bool
  workgroupMemory : Bool
  crossWorkgroupMemory : Bool
  atomicCounterMemory : Bool
  imageMemory : Bool
  outputMemory : Bool
  makeAvailable : Bool
  makeVisible : Bool
  volatileMemory : Bool
  deriving DecidableEq, Repr

def zsSemantics (acquire release acquireRelease sequentiallyConsistent
    uniformMemory subgroupMemory workgroupMemory crossWorkgroupMemory
    atomicCounterMemory imageMemory outputMemory makeAvailable makeVisible
    volatileMemory : Bool) : ZsSemantics :=
  ⟨acquire, release, acquireRelease, sequentiallyConsistent, uniformMemory,
   subgroupMemory, workgroupMemory, crossWorkgroupMemory, atomicCounterMemory,
   imageMemory, outputMemory, makeAvailable, makeVisible, volatileMemory⟩

def zsSemanticsBits (sem : ZsSemantics) : Nat :=
  (if sem.acquire then 2 else 0) |||
  (if sem.release then 4 else 0) |||
  (if sem.acquireRelease then 8 else 0) |||
  (if sem.sequentiallyConsistent then 16 else 0) |||
  (if sem.uniformMemory then 64 else 0) |||
  (if sem.subgroupMemory then 128 else 0) |||
  (if sem.workgroupMemory then 256 else 0) |||
  (if sem.crossWorkgroupMemory then 512 else 0) |||
  (if sem.atomicCounterMemory then 1024 else 0) |||
  (if sem.imageMemory then 2048 else 0) |||
  (if sem.outputMemory then 4096 else 0) |||
  (if sem.makeAvailable then 8192 else 0) |||
  (if sem.makeVisible then 16384 else 0) |||
  (if sem.volatileMemory then 32768 else 0)

def zsSemFromBit (i : Nat) : ZsSemantics :=
  zsSemantics (decide (i = 0)) (decide (i = 1)) (decide (i = 2))
    (decide (i = 3)) (decide (i = 4)) (decide (i = 5)) (decide (i = 6))
    (decide (i = 7)) (decide (i = 8)) (decide (i = 9)) (decide (i = 10))
    (decide (i = 11)) (decide (i = 12)) (decide (i = 13))

/-- Every single enabled memory-semantics field sets its own bit weight;
    unused bit positions 0 and 5 remain clear. -/
theorem zigSpirvSemanticsSingle_laws :
    zsSemanticsBits (zsSemFromBit 0) = 2 ∧
    zsSemanticsBits (zsSemFromBit 1) = 4 ∧
    zsSemanticsBits (zsSemFromBit 2) = 8 ∧
    zsSemanticsBits (zsSemFromBit 3) = 16 ∧
    zsSemanticsBits (zsSemFromBit 4) = 64 ∧
    zsSemanticsBits (zsSemFromBit 5) = 128 ∧
    zsSemanticsBits (zsSemFromBit 6) = 256 ∧
    zsSemanticsBits (zsSemFromBit 7) = 512 ∧
    zsSemanticsBits (zsSemFromBit 8) = 1024 ∧
    zsSemanticsBits (zsSemFromBit 9) = 2048 ∧
    zsSemanticsBits (zsSemFromBit 10) = 4096 ∧
    zsSemanticsBits (zsSemFromBit 11) = 8192 ∧
    zsSemanticsBits (zsSemFromBit 12) = 16384 ∧
    zsSemanticsBits (zsSemFromBit 13) = 32768 ∧
    zsSemanticsBits (zsSemFromBit 14) = 0 ∧
    (∀ i, zsSemanticsBits (zsSemFromBit i) < 65536) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, ?_⟩
  intro i
  by_cases h0 : i = 0
  · subst i; decide
  by_cases h1 : i = 1
  · subst i; decide
  by_cases h2 : i = 2
  · subst i; decide
  by_cases h3 : i = 3
  · subst i; decide
  by_cases h4 : i = 4
  · subst i; decide
  by_cases h5 : i = 5
  · subst i; decide
  by_cases h6 : i = 6
  · subst i; decide
  by_cases h7 : i = 7
  · subst i; decide
  by_cases h8 : i = 8
  · subst i; decide
  by_cases h9 : i = 9
  · subst i; decide
  by_cases h10 : i = 10
  · subst i; decide
  by_cases h11 : i = 11
  · subst i; decide
  by_cases h12 : i = 12
  · subst i; decide
  by_cases h13 : i = 13
  · subst i; decide
  · unfold zsSemanticsBits zsSemFromBit zsSemantics
    simp [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13]

/-! ## zzonalg.x — ZON field-name/number/multiline parsing helpers -/

inductive ZonTag where
  | stringLiteral
  | identifier
  | period
  | minus
  | plus
  | numberLiteral
  | multilineLine
  | eof
  | other
  deriving DecidableEq, Repr

structure ZonTok where
  tag : ZonTag
  text : Str
  deriving DecidableEq, Repr

structure ZonParser where
  source : Str
  tokens : List ZonTok
  index : Nat
  deriving DecidableEq, Repr

def zonParserOf (source : Str) (tokens : List ZonTok) : ZonParser :=
  ⟨source, tokens, 0⟩

def zonEofTok : ZonTok := ⟨.eof, []⟩

def zonTokAt (p : ZonParser) : ZonTok :=
  p.tokens.getD p.index zonEofTok

def zonAdvance (p : ZonParser) : ZonParser :=
  if p.index < p.tokens.length then { p with index := p.index + 1 } else p

inductive ZonRes (α : Type) where
  | ok (value : α)
  | error (message : Str)
  deriving DecidableEq, Repr

def zonFieldName (decode : Str → Str) (p : ZonParser) :
    ZonRes Str × ZonParser :=
  let p1 := if (zonTokAt p).tag = .period then zonAdvance p else p
  let t := zonTokAt p1
  match t.tag with
  | .stringLiteral => (ZonRes.ok (decode t.text), zonAdvance p1)
  | .identifier => (ZonRes.ok t.text, zonAdvance p1)
  | _ => (ZonRes.error (S "expected ZON field name"), p1)

/-- Field names accept an optional leading period, then either a decoded
    string literal or an identifier; missing/mismatched tokens yield the
    source error message and leave the parser after the optional period. -/
theorem zzonParseFieldName_laws (decode : Str → Str) (src raw name : Str)
    (rest : List ZonTok) :
    let tstr := { tag := ZonTag.stringLiteral, text := raw }
    let tid := { tag := ZonTag.identifier, text := name }
    let tdot := { tag := ZonTag.period, text := S "." }
    zonFieldName decode (zonParserOf src (tstr :: rest)) =
      (ZonRes.ok (decode raw), ⟨src, tstr :: rest, 1⟩) ∧
    zonFieldName decode (zonParserOf src (tdot :: tstr :: rest)) =
      (ZonRes.ok (decode raw), ⟨src, tdot :: tstr :: rest, 2⟩) ∧
    zonFieldName decode (zonParserOf src (tid :: rest)) =
      (ZonRes.ok name, ⟨src, tid :: rest, 1⟩) ∧
    zonFieldName decode (zonParserOf src []) =
      (ZonRes.error (S "expected ZON field name"), zonParserOf src []) ∧
    zonFieldName decode (zonParserOf src ({ tag := .other, text := [] } :: rest)) =
      (ZonRes.error (S "expected ZON field name"),
        zonParserOf src ({ tag := .other, text := [] } :: rest)) := by
  dsimp only
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;>
    simp [zonFieldName, zonAdvance, zonTokAt, zonParserOf, zonEofTok]

def zonNumber (p : ZonParser) : ZonRes Str × ZonParser :=
  let t0 := zonTokAt p
  let hasSign := t0.tag = .minus ∨ t0.tag = .plus
  let prefSign : Str := if hasSign then t0.text else []
  let p1 := if hasSign then zonAdvance p else p
  let t1 := zonTokAt p1
  if t1.tag = .numberLiteral then
    (ZonRes.ok (prefSign ++ t1.text), zonAdvance p1)
  else
    (ZonRes.error (S "expected number literal"), p1)

/-- Numbers accept an optional leading sign, require a following number
    literal, concatenate the sign prefix with the literal text, and report
    the source missing-number error otherwise. -/
theorem zzonParseNumber_laws (src n : Str) :
    let tnum := { tag := ZonTag.numberLiteral, text := n }
    let tminus := { tag := ZonTag.minus, text := S "-" }
    let tplus := { tag := ZonTag.plus, text := S "+" }
    zonNumber (zonParserOf src [tnum]) =
      (ZonRes.ok n, ⟨src, [tnum], 1⟩) ∧
    zonNumber (zonParserOf src [tminus, tnum]) =
      (ZonRes.ok (S "-" ++ n), ⟨src, [tminus, tnum], 2⟩) ∧
    zonNumber (zonParserOf src [tplus, tnum]) =
      (ZonRes.ok (S "+" ++ n), ⟨src, [tplus, tnum], 2⟩) ∧
    zonNumber (zonParserOf src [tminus]) =
      (ZonRes.error (S "expected number literal"), ⟨src, [tminus], 1⟩) ∧
    zonNumber (zonParserOf src []) =
      (ZonRes.error (S "expected number literal"), zonParserOf src []) := by
  dsimp only
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;>
    simp [zonNumber, zonAdvance, zonTokAt, zonParserOf, zonEofTok]

/-- ZON multiline string bodies skip the two-character line prefix per line
    and join consecutive literal lines with a newline. -/
def zonDrop2 (s : Str) : Str :=
  if 2 ≤ s.length then s.drop 2 else []

def zonMultilineGo : Nat → Bool → ZonParser → Str × ZonParser
  | 0, _, p => ([], p)
  | f + 1, first, p =>
      if (zonTokAt p).tag = .multilineLine then
        let raw := (zonTokAt p).text
        let body := zonDrop2 raw
        let sep : Str := if first then [] else [10]
        let p1 := zonAdvance p
        if (zonTokAt p1).tag = .multilineLine then
          let r := zonMultilineGo f false p1
          (sep ++ body ++ r.1, r.2)
        else
          (sep ++ body, p1)
      else
        ([], p)

def zonMultiline (p : ZonParser) :
    ZonRes Str × ZonParser :=
  let r := zonMultilineGo (p.tokens.length + 1) true p
  (ZonRes.ok r.1, r.2)

theorem zzonParseMultiline_laws (src raw l1 l2 : Str) :
    let line (s : Str) : ZonTok := { tag := .multilineLine, text := s }
    zonMultiline (zonParserOf src []) =
      (ZonRes.ok [], zonParserOf src []) ∧
    zonMultiline (zonParserOf src [line raw]) =
      (ZonRes.ok (zonDrop2 raw), ⟨src, [line raw], 1⟩) ∧
    zonMultiline (zonParserOf src [line l1, line l2]) =
      (ZonRes.ok (zonDrop2 l1 ++ [10] ++ zonDrop2 l2),
        ⟨src, [line l1, line l2], 2⟩) := by
  dsimp only
  refine ⟨?_, ?_, ?_⟩ <;>
    simp [zonMultiline, zonMultilineGo, zonParserOf, zonTokAt, zonEofTok,
      zonAdvance, List.append_assoc]

/-! ## zlzma2alg.x — properties, chunk status and uncompressed chunks -/

def l2PropsDecode (props : Nat) : Option (Nat × Nat × Nat) :=
  if props < 225 then
    let lc := props % 9
    let rest := props / 9
    let lp := rest % 5
    let pb := rest / 5
    if lc + lp ≤ 4 then some (lc, lp, pb) else none
  else none

theorem lzma2PropsDecode_laws (props : Nat) :
    (225 ≤ props → l2PropsDecode props = none) ∧
    (props < 225 →
      (l2PropsDecode props =
          some (props % 9, (props / 9) % 5, (props / 9) / 5) ↔
        props % 9 + (props / 9) % 5 ≤ 4)) ∧
    (∀ lc lp pb, l2PropsDecode props = some (lc, lp, pb) →
      props < 225 ∧ lc = props % 9 ∧ lp = (props / 9) % 5 ∧
      pb = (props / 9) / 5 ∧ lc + lp ≤ 4 ∧ lc < 9 ∧ lp < 5) ∧
    l2PropsDecode 0 = some (0, 0, 0) ∧
    l2PropsDecode 1 = some (1, 0, 0) ∧
    l2PropsDecode 9 = some (0, 1, 0) ∧
    l2PropsDecode 36 = some (0, 4, 0) ∧
    l2PropsDecode 216 = some (0, 4, 4) ∧
    l2PropsDecode 224 = none ∧
    l2PropsDecode 225 = none := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  · intro h
    unfold l2PropsDecode
    rw [ite_eq_right (show ¬ props < 225 by omega)]
  · intro hlt
    unfold l2PropsDecode
    rw [ite_eq_left hlt]
    dsimp only
    by_cases hsum : props % 9 + (props / 9) % 5 ≤ 4
    · rw [ite_eq_left hsum]
      simp [hsum]
    · rw [ite_eq_right hsum]
      simp [hsum]
  · intro lc lp pb hres
    unfold l2PropsDecode at hres
    by_cases hlt : props < 225
    · rw [ite_eq_left hlt] at hres
      dsimp only at hres
      have hlc : props % 9 < 9 := Nat.mod_lt _ (by decide)
      have hlp : (props / 9) % 5 < 5 := Nat.mod_lt _ (by decide)
      by_cases hsum : props % 9 + (props / 9) % 5 ≤ 4
      · rw [ite_eq_left hsum] at hres
        simp only [Option.some.injEq, Prod.mk.injEq] at hres
        rcases hres with ⟨h1, h2, h3⟩
        subst lc
        subst lp
        subst pb
        exact ⟨hlt, rfl, rfl, rfl, hsum, hlc, hlp⟩
      · rw [ite_eq_right hsum] at hres
        simp at hres
    · rw [ite_eq_right (show ¬ props < 225 by omega)] at hres
      simp at hres

inductive L2Kind where
  | finish
  | uncompressed (resetDict : Bool)
  | compressed (resetBits : Nat)
  | invalid
  deriving DecidableEq, Repr

def l2StatusKind (status : Nat) : L2Kind :=
  if status = 0 then .finish
  else if status = 1 then .uncompressed true
  else if status = 2 then .uncompressed false
  else if 128 ≤ status then .compressed ((status / 32) % 4)
  else .invalid

def l2ResetDict (rb : Nat) : Bool := decide (rb = 3)
def l2ResetState (rb : Nat) : Bool := decide (rb ≠ 0)
def l2ResetProps (rb : Nat) : Bool := decide (2 ≤ rb)

def l2UnpackedSize (status u16 : Nat) : Nat :=
  (status % 32) * 65536 + (u16 % 65536) + 1

/-- LZMA2 control-byte classification and compressed-chunk header facts:
    control 0 finishes, 1/2 are uncompressed chunks (1 resets the dictionary),
    bytes >= 128 are compressed chunks with `(status >> 5) & 3` reset bits,
    and the unpacked-size formula is bounded by its 21-bit maximum. -/
theorem lzma2StatusKind_laws (status u16 : Nat) :
    (status = 0 → l2StatusKind status = .finish) ∧
    (status = 1 → l2StatusKind status = .uncompressed true) ∧
    (status = 2 → l2StatusKind status = .uncompressed false) ∧
    (3 ≤ status → status < 128 → l2StatusKind status = .invalid) ∧
    (128 ≤ status → l2StatusKind status = .compressed ((status / 32) % 4)) ∧
    (l2ResetDict 3 = true ∧ l2ResetState 3 = true ∧ l2ResetProps 3 = true) ∧
    (∀ rb, rb < 2 → l2ResetProps rb = false) ∧
    (∀ rb, l2ResetDict rb = true ↔ rb = 3) ∧
    (∀ rb, l2ResetProps rb = true → l2ResetState rb = true) ∧
    (u16 < 65536 → 1 ≤ l2UnpackedSize status u16 ∧
      l2UnpackedSize status u16 ≤ 2097152) ∧
    l2UnpackedSize 255 65535 = 2097152 ∧
    l2UnpackedSize 128 0 = 1 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h; unfold l2StatusKind; rw [ite_eq_left h]
  · intro h; unfold l2StatusKind
    rw [ite_eq_right (show ¬ status = 0 by omega)]
    rw [ite_eq_left h]
  · intro h; unfold l2StatusKind
    rw [ite_eq_right (show ¬ status = 0 by omega)]
    rw [ite_eq_right (show ¬ status = 1 by omega)]
    rw [ite_eq_left h]
  · intro hge hlt; unfold l2StatusKind
    rw [ite_eq_right (show ¬ status = 0 by omega)]
    rw [ite_eq_right (show ¬ status = 1 by omega)]
    rw [ite_eq_right (show ¬ status = 2 by omega)]
    rw [ite_eq_right (show ¬ 128 ≤ status by omega)]
  · intro hge; unfold l2StatusKind
    rw [ite_eq_right (show ¬ status = 0 by omega)]
    rw [ite_eq_right (show ¬ status = 1 by omega)]
    rw [ite_eq_right (show ¬ status = 2 by omega)]
    rw [ite_eq_left hge]
  · decide
  · intro rb hlt; unfold l2ResetProps
    have h : ¬ 2 ≤ rb := by omega
    simp [h]
  · intro rb; unfold l2ResetDict
    constructor
    · intro h; exact of_decide_eq_true h
    · intro h; subst rb; decide
  · intro rb h; unfold l2ResetProps at h; unfold l2ResetState
    have hge : 2 ≤ rb := of_decide_eq_true h
    have hne : rb ≠ 0 := by omega
    simp [hne]
  · intro hu
    unfold l2UnpackedSize
    have hm : status % 32 < 32 := Nat.mod_lt _ (by decide)
    have hu' : u16 % 65536 = u16 := Nat.mod_eq_of_lt hu
    rw [hu']
    have hmul : (status % 32) * 65536 ≤ 31 * 65536 :=
      Nat.mul_le_mul_right 65536 (by omega)
    constructor
    · exact Nat.le_add_left 1 ((status % 32) * 65536 + u16)
    · omega
  · decide
  · decide

def l2ReadU16BE (data : Bytes) (pos : Nat) : Nat :=
  data.getD pos 0 * 256 + data.getD (pos + 1) 0

def l2Slice (data : Bytes) (start len : Nat) : Bytes :=
  (data.drop start).take len

inductive L2Res (α : Type) where
  | ok (value : α)
  | error (message : Str)
  deriving DecidableEq, Repr

def l2UncompressedChunk (data : Bytes) (pos maxOutput outLen : Nat) :
    L2Res (Bytes × Nat × Nat) :=
  if pos + 2 > data.length then
    .error (S "LZMA2 uncompressed chunk header truncated")
  else
    let size := l2ReadU16BE data pos + 1
    let start := pos + 2
    if start + size > data.length then
      .error (S "LZMA2 uncompressed chunk data truncated")
    else if 0 < maxOutput ∧ outLen + size > maxOutput then
      .error (S "LZMA2 accumulation memory limit exceeded")
    else
      .ok (l2Slice data start size, start + size, size)

theorem lzma2UncompressedChunk_success (data : Bytes) (pos maxOutput outLen : Nat)
    (hhdr : ¬ pos + 2 > data.length)
    (hdata : ¬ pos + 2 + (l2ReadU16BE data pos + 1) > data.length)
    (hmax : ¬ (0 < maxOutput ∧
      outLen + (l2ReadU16BE data pos + 1) > maxOutput)) :
    ∃ out next n,
      l2UncompressedChunk data pos maxOutput outLen = L2Res.ok (out, next, n) ∧
      n = l2ReadU16BE data pos + 1 ∧
      next = pos + 2 + n ∧
      out = l2Slice data (pos + 2) n ∧
      out.length = n ∧
      (maxOutput = 0 ∨ outLen + n ≤ maxOutput) := by
  let size := l2ReadU16BE data pos + 1
  have hcond : l2UncompressedChunk data pos maxOutput outLen =
      L2Res.ok (l2Slice data (pos + 2) size, pos + 2 + size, size) := by
    unfold l2UncompressedChunk
    rw [ite_eq_right hhdr]
    dsimp only
    rw [ite_eq_right hdata]
    rw [ite_eq_right hmax]
  refine ⟨l2Slice data (pos + 2) size, pos + 2 + size, size, hcond, rfl, rfl,
    rfl, ?_, ?_⟩
  · unfold l2Slice
    rw [List.length_take, List.length_drop]
    have hle : pos + 2 + size ≤ data.length := by omega
    have hge : size ≤ data.length - (pos + 2) := by omega
    rw [Nat.min_eq_left hge]
  · by_cases hz : maxOutput = 0
    · exact Or.inl hz
    · right
      have hpos : 0 < maxOutput := Nat.pos_of_ne_zero hz
      have hnot : ¬ outLen + (l2ReadU16BE data pos + 1) > maxOutput :=
        fun hgt => hmax ⟨hpos, hgt⟩
      omega

theorem lzma2UncompressedChunk_errors (data : Bytes) (pos maxOutput outLen : Nat) :
    (pos + 2 > data.length →
      l2UncompressedChunk data pos maxOutput outLen =
        L2Res.error (S "LZMA2 uncompressed chunk header truncated")) ∧
    (¬ pos + 2 > data.length →
     pos + 2 + (l2ReadU16BE data pos + 1) > data.length →
      l2UncompressedChunk data pos maxOutput outLen =
        L2Res.error (S "LZMA2 uncompressed chunk data truncated")) ∧
    (¬ pos + 2 > data.length →
     ¬ pos + 2 + (l2ReadU16BE data pos + 1) > data.length →
     0 < maxOutput → outLen + (l2ReadU16BE data pos + 1) > maxOutput →
      l2UncompressedChunk data pos maxOutput outLen =
        L2Res.error (S "LZMA2 accumulation memory limit exceeded")) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold l2UncompressedChunk
    rw [ite_eq_left h]
  · intro hhdr hdata
    unfold l2UncompressedChunk
    rw [ite_eq_right hhdr]
    dsimp only
    rw [ite_eq_left hdata]
  · intro hhdr hdata hpos hgt
    unfold l2UncompressedChunk
    rw [ite_eq_right hhdr]
    dsimp only
    rw [ite_eq_right hdata]
    rw [ite_eq_left (show 0 < maxOutput ∧
      outLen + (l2ReadU16BE data pos + 1) > maxOutput from ⟨hpos, hgt⟩)]

/-! ## zmetaalg.x — struct-size least upper bound and aligned size -/

structure ZmField where
  name : Str
  typeName : Str
  offset : Int
  deriving DecidableEq, Repr

structure ZmTypeInfo where
  name : Str
  kind : Str
  alignment : Int
  size : Int
  fields : List ZmField
  deriving DecidableEq, Repr

def zmTypeSize (typeName : Str) : Int :=
  if typeName = S "u8" ∨ typeName = S "i8" ∨ typeName = S "bool" ∨
      typeName = S "boolean" ∨ typeName = S "byte" then 1
  else if typeName = S "u16" ∨ typeName = S "i16" then 2
  else if typeName = S "u32" ∨ typeName = S "i32" ∨ typeName = S "f32" ∨
      typeName = S "character" then 4
  else 8

def zmFieldEnd (f : ZmField) : Int := f.offset + zmTypeSize f.typeName

def zmStructSizeAux (acc : Int) : List ZmField → Int
  | [] => acc
  | f :: fs =>
      let acc' := if acc < zmFieldEnd f then zmFieldEnd f else acc
      zmStructSizeAux acc' fs

def zmAlignUp (size alignment : Int) : Int :=
  if alignment ≤ 1 ∨ size ≤ 0 then size
  else
    let s := size.toNat
    let a := alignment.toNat
    if s % a = 0 then size
    else Int.ofNat (s + (a - s % a))

def zmMakeStructInfo (name : Str) (alignment : Int)
    (fields : List ZmField) : ZmTypeInfo :=
  ⟨name, S "struct", alignment,
    zmAlignUp (zmStructSizeAux 0 fields) alignment, fields⟩

/-- `zmStructSizeAux` is exactly the least upper bound: it is above the
    initial accumulator and every field end, and is at most any integer that
    dominates all of them. -/
theorem metaStructSizeAux_lub (acc : Int) (fs : List ZmField) :
    acc ≤ zmStructSizeAux acc fs ∧
    (∀ f ∈ fs, zmFieldEnd f ≤ zmStructSizeAux acc fs) ∧
    (∀ k : Int, acc ≤ k → (∀ f ∈ fs, zmFieldEnd f ≤ k) →
      zmStructSizeAux acc fs ≤ k) := by
  induction fs generalizing acc with
  | nil =>
      refine ⟨Int.le_refl acc, ?_, ?_⟩
      · intro f hf; simp at hf
      · intro k hk _; exact hk
  | cons f fs ih =>
      let end1 := zmFieldEnd f
      let acc' := if acc < end1 then end1 else acc
      have hstep : acc ≤ acc' ∧ end1 ≤ acc' ∧
          (∀ k : Int, acc ≤ k → end1 ≤ k → acc' ≤ k) := by
        dsimp only [acc']
        by_cases h : acc < end1
        · rw [ite_eq_left h]
          exact ⟨by omega, Int.le_refl _, fun k _ hk => hk⟩
        · rw [ite_eq_right h]
          exact ⟨Int.le_refl _, by omega, fun k hk _ => hk⟩
      have hmain := ih acc'
      have hdef : zmStructSizeAux acc (f :: fs) = zmStructSizeAux acc' fs := by
        rw [zmStructSizeAux.eq_2]
      rw [hdef]
      refine ⟨?_, ?_, ?_⟩
      · exact Int.le_trans hstep.1 hmain.1
      · intro g hg
        rcases List.mem_cons.mp hg with rfl | hmem
        · exact Int.le_trans hstep.2.1 hmain.1
        · exact hmain.2.1 g hmem
      · intro k ha hfields
        apply hmain.2.2 k
        · exact hstep.2.2 k ha (hfields f (by simp))
        · intro g hg; exact hfields g (List.mem_cons_of_mem f hg)

/-- Aligned struct size dominates every field end (and the raw accumulated
    size), with the documented integer alignment edge cases. -/
theorem metaMakeStructSize_laws (name : Str) (alignment : Int)
    (fields : List ZmField) :
    (zmMakeStructInfo name alignment fields).size =
      zmAlignUp (zmStructSizeAux 0 fields) alignment ∧
    (zmMakeStructInfo name alignment fields).kind = S "struct" ∧
    (zmMakeStructInfo name alignment fields).name = name ∧
    (zmMakeStructInfo name alignment fields).fields = fields ∧
    zmStructSizeAux 0 fields ≤ zmAlignUp (zmStructSizeAux 0 fields) alignment ∧
    (∀ f ∈ fields,
      zmFieldEnd f ≤ zmAlignUp (zmStructSizeAux 0 fields) alignment) ∧
    zmAlignUp 0 alignment = 0 ∧
    zmAlignUp 8 8 = 8 ∧ zmAlignUp 9 8 = 16 ∧ zmAlignUp (-1) 8 = -1 := by
  have hge : ∀ size al : Int, size ≤ zmAlignUp size al := by
    intro size al
    unfold zmAlignUp
    by_cases h : al ≤ 1 ∨ size ≤ 0
    · rw [ite_eq_left h]
      exact Int.le_refl size
    · rw [ite_eq_right h]
      dsimp only
      have hpos : 0 < size := by omega
      have hsto : Int.ofNat size.toNat = size := Int.toNat_of_nonneg (by omega)
      by_cases hm : size.toNat % al.toNat = 0
      · rw [ite_eq_left hm]
        exact Int.le_refl size
      · rw [ite_eq_right hm]
        rw [← hsto]
        exact Int.ofNat_le.mpr (Nat.le_add_right size.toNat _)
  have hlub := metaStructSizeAux_lub 0 fields
  refine ⟨rfl, rfl, rfl, rfl, hge _ _, ?_, ?_, by decide, by decide, by decide⟩
  · intro f hf
    have h1 : zmFieldEnd f ≤ zmStructSizeAux 0 fields := hlub.2.1 f hf
    exact Int.le_trans h1 (hge _ _)
  · unfold zmAlignUp
    rw [ite_eq_left (Or.inr (Int.le_refl 0))]

/-! ## zigprocessapi.x — args wrappers, environment put-all and formatting -/

def zpArgsAt (args : List Str) (index : Int) : Option Str :=
  if index < 0 then none
  else if (args.length : Int) ≤ index then none
  else args[index.toNat]?

def zpArgsNext (args : List Str) (index : Int) : Option Str :=
  zpArgsAt args index

def zpArgsEmpty (args : List Str) : Bool :=
  decide (args.length = 0)

theorem procArgsWrappers_laws (args : List Str) (index : Int) :
    zpArgsNext args index = zpArgsAt args index ∧
    (zpArgsEmpty args = true ↔ args.length = 0) ∧
    (index < 0 → zpArgsAt args index = none) ∧
    ((args.length : Int) ≤ index → zpArgsAt args index = none) ∧
    (0 ≤ index → index < (args.length : Int) →
      ∃ x, args[index.toNat]? = some x ∧ zpArgsAt args index = some x) ∧
    zpArgsAt args (-1) = none := by
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_⟩
  · simp [zpArgsEmpty]
  · intro hneg; unfold zpArgsAt; rw [ite_eq_left hneg]
  · intro hle
    have hnonneg : ¬ index < 0 := by omega
    unfold zpArgsAt
    rw [ite_eq_right hnonneg, ite_eq_left hle]
  · intro h0 hlt
    have hnat : index.toNat < args.length := by
      have hto : (index.toNat : Int) = index := Int.toNat_of_nonneg h0
      omega
    cases hget : args[index.toNat]? with
    | none =>
        have hnone := List.getElem?_eq_none_iff.mp hget
        omega
    | some x =>
        refine ⟨x, rfl, ?_⟩
        unfold zpArgsAt
        rw [ite_eq_right (show ¬ index < 0 by omega)]
        rw [ite_eq_right (show ¬ (args.length : Int) ≤ index by omega)]
        exact hget
  · unfold zpArgsAt
    rw [ite_eq_left (by decide)]

abbrev ZpEnv := List (Str × Str)

def zpEnvGet : ZpEnv → Str → Option Str
  | [], _ => none
  | (k, v) :: rest, key => if k = key then some v else zpEnvGet rest key

def zpEnvSet : ZpEnv → Str → Str → ZpEnv
  | [], k, v => [(k, v)]
  | (k', v') :: rest, k, v =>
      if k' = k then (k, v) :: rest else (k', v') :: zpEnvSet rest k v

def zpEnvIsEmpty (env : ZpEnv) : Bool :=
  decide (env.length = 0)

def zpCutEq : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      if c = 61 then some ([], cs)
      else
        match zpCutEq cs with
        | some (a, b) => some (c :: a, b)
        | none => none

def zpEnvFormat (env : ZpEnv) : List Str :=
  env.map (fun kv => kv.1 ++ [61] ++ kv.2)

inductive ZpRes (α : Type) where
  | ok (value : α)
  | error (kind : Str) (message : Str)
  deriving DecidableEq, Repr

def zpPutAllAux (env : ZpEnv) : List Str → ZpRes ZpEnv
  | [] => .ok env
  | item :: rest =>
      match zpCutEq item with
      | none =>
          .error (S "invalid_input") (S "environment entry lacks equals sign")
      | some (k, v) =>
          if k = [] then
            .error (S "invalid_input") (S "invalid environment key")
          else zpPutAllAux (zpEnvSet env k v) rest

theorem procPutAll_laws (env : ZpEnv) (item k v : Str) (rest : List Str) :
    (zpPutAllAux env [] = ZpRes.ok env) ∧
    (zpCutEq item = none →
      zpPutAllAux env (item :: rest) =
        ZpRes.error (S "invalid_input")
          (S "environment entry lacks equals sign")) ∧
    (zpCutEq item = some (k, v) → k = [] →
      zpPutAllAux env (item :: rest) =
        ZpRes.error (S "invalid_input") (S "invalid environment key")) ∧
    (zpCutEq item = some (k, v) → k ≠ [] →
      zpPutAllAux env (item :: rest) = zpPutAllAux (zpEnvSet env k v) rest) ∧
    (zpCutEq item = some (k, v) → k ≠ [] → rest = [] →
      ∃ out, zpPutAllAux env [item] = ZpRes.ok out ∧
        zpEnvGet out k = some v) ∧
    (∀ e key val, zpEnvGet (zpEnvSet e key val) key = some val) := by
  have hset : ∀ (e : ZpEnv) (key val : Str),
      zpEnvGet (zpEnvSet e key val) key = some val := by
    intro e
    induction e with
    | nil => intro key val; simp [zpEnvSet, zpEnvGet]
    | cons kv tail ih =>
        rcases kv with ⟨k', v'⟩
        intro key val
        by_cases hk : k' = key
        · simp [zpEnvSet, zpEnvGet, hk]
        · simp [zpEnvSet, zpEnvGet, hk, ih]
  refine ⟨rfl, ?_, ?_, ?_, ?_, hset⟩
  · intro hc; simp [zpPutAllAux, hc]
  · intro hc hk; simp [zpPutAllAux, hc, hk]
  · intro hc hk; simp [zpPutAllAux, hc, hk]
  · intro hc hk hrest
    subst rest
    refine ⟨zpEnvSet env k v, ?_, hset env k v⟩
    simp [zpPutAllAux, hc, hk]

theorem procEnvFormat_laws (env more : ZpEnv) (key v : Str) (rest : ZpEnv) :
    zpEnvFormat [] = [] ∧
    zpEnvFormat (env ++ more) = zpEnvFormat env ++ zpEnvFormat more ∧
    (zpEnvFormat env).length = env.length ∧
    (∀ x ∈ zpEnvFormat env, ∃ kv ∈ env, x = kv.1 ++ [61] ++ kv.2) ∧
    zpEnvGet [] key = none ∧
    zpEnvGet ((key, v) :: rest) key = some v ∧
    (zpEnvGet env key = some v → ∃ kv ∈ env, kv.1 = key) ∧
    (zpEnvIsEmpty env = true ↔ env.length = 0) := by
  have hget_some : ∀ (e : ZpEnv) (k val : Str),
      zpEnvGet e k = some val → ∃ kv ∈ e, kv.1 = k := by
    intro e
    induction e with
    | nil =>
        intro k val h; simp [zpEnvGet] at h
    | cons kv tail ih =>
        rcases kv with ⟨k', v'⟩
        intro k val h
        by_cases hk : k' = k
        · refine ⟨(k', v'), by simp, hk⟩
        · have htail : zpEnvGet tail k = some val := by
            simpa [zpEnvGet, hk] using h
          obtain ⟨w, hw, hwk⟩ := ih k val htail
          exact ⟨w, List.mem_cons_of_mem (k', v') hw, hwk⟩
  refine ⟨rfl, ?_, ?_, ?_, rfl, ?_, hget_some env key v, ?_⟩
  · simp [zpEnvFormat, List.map_append]
  · simp [zpEnvFormat]
  · intro x hx
    rw [zpEnvFormat] at hx
    rw [List.mem_map] at hx
    rcases hx with ⟨kv, hkv, rfl⟩
    exact ⟨kv, hkv, rfl⟩
  · simp [zpEnvGet]
  · simp [zpEnvIsEmpty]

/-! ## zigmachoapi.x — Mach-O section Int-field projection -/

structure ZMachSection where
  sectname : Str
  segname : Str
  addr : Nat
  size : Nat
  offset : Nat
  align : Nat
  reloff : Nat
  nreloc : Nat
  flags : Nat
  deriving DecidableEq, Repr

def zMachoSecField (s : ZMachSection) (field : Int) : Nat :=
  if field = 0 then s.addr
  else if field = 1 then s.size
  else if field = 2 then s.offset
  else if field = 3 then s.align
  else if field = 4 then s.reloff
  else if field = 5 then s.nreloc
  else if field = 6 then s.flags
  else 0

theorem machoSectionField_laws (s : ZMachSection) (field : Int) :
    zMachoSecField s 0 = s.addr ∧
    zMachoSecField s 1 = s.size ∧
    zMachoSecField s 2 = s.offset ∧
    zMachoSecField s 3 = s.align ∧
    zMachoSecField s 4 = s.reloff ∧
    zMachoSecField s 5 = s.nreloc ∧
    zMachoSecField s 6 = s.flags ∧
    (field < 0 → zMachoSecField s field = 0) ∧
    (7 ≤ field → zMachoSecField s field = 0) ∧
    (∀ a b : Str,
      zMachoSecField { s with sectname := a, segname := b } field =
        zMachoSecField s field) ∧
    zMachoSecField ⟨[], [], 0, 0, 0, 0, 0, 0, 0⟩ field = 0 := by
  refine ⟨by simp [zMachoSecField], by simp [zMachoSecField],
    by simp [zMachoSecField], by simp [zMachoSecField],
    by simp [zMachoSecField], by simp [zMachoSecField],
    by simp [zMachoSecField], ?_, ?_, ?_, ?_⟩
  · intro hneg
    have h0 : field ≠ 0 := by omega
    have h1 : field ≠ 1 := by omega
    have h2 : field ≠ 2 := by omega
    have h3 : field ≠ 3 := by omega
    have h4 : field ≠ 4 := by omega
    have h5 : field ≠ 5 := by omega
    have h6 : field ≠ 6 := by omega
    simp [zMachoSecField, h0, h1, h2, h3, h4, h5, h6]
  · intro hge
    have h0 : field ≠ 0 := by omega
    have h1 : field ≠ 1 := by omega
    have h2 : field ≠ 2 := by omega
    have h3 : field ≠ 3 := by omega
    have h4 : field ≠ 4 := by omega
    have h5 : field ≠ 5 := by omega
    have h6 : field ≠ 6 := by omega
    simp [zMachoSecField, h0, h1, h2, h3, h4, h5, h6]
  · intro a b
    unfold zMachoSecField
    rfl
  · unfold zMachoSecField
    by_cases h0 : field = 0
    · rw [ite_eq_left h0]
    · rw [ite_eq_right h0]
      by_cases h1 : field = 1
      · rw [ite_eq_left h1]
      · rw [ite_eq_right h1]
        by_cases h2 : field = 2
        · rw [ite_eq_left h2]
        · rw [ite_eq_right h2]
          by_cases h3 : field = 3
          · rw [ite_eq_left h3]
          · rw [ite_eq_right h3]
            by_cases h4 : field = 4
            · rw [ite_eq_left h4]
            · rw [ite_eq_right h4]
              by_cases h5 : field = 5
              · rw [ite_eq_left h5]
              · rw [ite_eq_right h5]
                by_cases h6 : field = 6
                · rw [ite_eq_left h6]
                · rw [ite_eq_right h6]

end XDesign.Stdlib.CompatZigMoreH
