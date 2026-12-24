/-
  XDesign.Stdlib.SystemMoreB
  --------------------------
  Complementary Lean 4 contract models for uncovered pure slices of the
  system / Go-compatibility surface:

  * runtime_ext.x   - mem-stats snapshot copy, Pinner, cleanup marking/run,
                      type-assertion error kind, synthetic profile records;
  * goprinter.x     - line split/comment rendering, field lists, blocks,
                      clauses, switch/type-switch/for/range headers,
                      spec/gen-decl assembly, func prefix stripping,
                      declaration spacing, Fprint/Print dispatch;
  * gofstest.x      - MapFS read/readdir/stat/lstat/readlink contracts,
                      open-file read offsets, contains-text, file info and
                      Glob filtering;
  * goruntime.x     - CPU profile start/record state gates and weight laws;
  * exec_ext.x      - read-all loop accumulation/error propagation and
                      command-context guard;
  * gowinffi.x      - read helper pointer/error guards;
  * gosyswin.x      - environment block parsing/offset and gating;
  * gosyswin2.x     - registry query gate, copy clamp and capacity growth.

  Only Lean core (`Init`) is imported.  No Mathlib or other dependencies,
  no unfinished proofs, no user-declared assumptions, and no host-side
  evaluation; finite checks use kernel `decide`, conditional proofs use
  `by_cases` with `ite_eq_left`/`ite_eq_right`, and arithmetic uses `omega`.
-/
import Init

namespace XDesign.Stdlib.SystemMoreB

/-- Convert a Lean string literal to a list of character codes. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-! ## `runtime_ext.x` - memory stats, pinner, cleanup run, profile records -/

namespace RuntimeExtMoreB

abbrev Str := List Nat

structure RlError where
  kind : Nat
  message : Str
deriving DecidableEq

def reInvalidInput : Nat := 3

def reTypeAssertMsg (valueText target : Str) : Str :=
  strC "interface conversion: dynamic value " ++ valueText ++
    strC " is not " ++ target

def reTypeAssertionError (valueText target : Str) : RlError :=
  { kind := reInvalidInput, message := reTypeAssertMsg valueText target }

def reTypeAssertionErrorString (e : RlError) : Str := e.message
def reTypeAssertionRuntime (e : RlError) : Str := e.message

theorem runtimeExt_typeAssertionError_contract (valueText target : Str) :
    let e := reTypeAssertionError valueText target
    e.kind = 3 ∧
      e.message = reTypeAssertMsg valueText target ∧
      e.message =
        strC "interface conversion: dynamic value " ++ valueText ++
          strC " is not " ++ target ∧
      reTypeAssertionErrorString e = e.message ∧
      reTypeAssertionRuntime e = e.message := by
  simp [reTypeAssertionError, reTypeAssertMsg, reTypeAssertionErrorString,
    reTypeAssertionRuntime, reInvalidInput]

structure PinnerM where
  pinned : List Nat
deriving DecidableEq

def reNewPinner : PinnerM := { pinned := [] }

def rePin (p : PinnerM) (v : Nat) : PinnerM :=
  { p with pinned := p.pinned ++ [v] }

def reUnpin (_ : PinnerM) : PinnerM := { pinned := [] }

theorem runtimeExt_pinner_laws (p : PinnerM) (v w : Nat) :
    reNewPinner.pinned = [] ∧
      (rePin p v).pinned.length = p.pinned.length + 1 ∧
      v ∈ (rePin p v).pinned ∧
      (∀ x, x ∈ p.pinned → x ∈ (rePin p v).pinned) ∧
      (rePin p v).pinned.drop p.pinned.length = [v] ∧
      (rePin (rePin p v) w).pinned.length = p.pinned.length + 2 ∧
      (reUnpin (rePin p v)).pinned = [] := by
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, rfl⟩
  · simp [rePin]
  · simp [rePin]
  · intro x hx
    simp [rePin, hx]
  · simp [rePin]
  · simp [rePin]

structure GCSnapM where
  numGc : Int
  pauseTotalNs : Int
  lastGc : Int
  alloc : Int
  totalAlloc : Int
  nextGc : Int
  heapObjects : Int
  ninth : Int
deriving DecidableEq

structure MemStatsM where
  alloc : Int
  totalAlloc : Int
  sys : Int
  numGc : Int
  pauseTotalNs : Int
  lastGc : Int
  nextGc : Int
  heapObjects : Int
  heapAlloc : Int
  enableGc : Bool
  debugGc : Bool
  pauseNs : List Int
  pauseEnd : List Int

def reNewMemStats : MemStatsM :=
  { alloc := 0, totalAlloc := 0, sys := 0, numGc := 0, pauseTotalNs := 0,
    lastGc := 0, nextGc := 0, heapObjects := 0, heapAlloc := 0,
    enableGc := false, debugGc := false, pauseNs := [], pauseEnd := [] }

theorem runtimeExt_newMemStats_defaults :
    reNewMemStats.alloc = 0 ∧
      reNewMemStats.totalAlloc = 0 ∧
      reNewMemStats.sys = 0 ∧
      reNewMemStats.numGc = 0 ∧
      reNewMemStats.pauseTotalNs = 0 ∧
      reNewMemStats.lastGc = 0 ∧
      reNewMemStats.nextGc = 0 ∧
      reNewMemStats.heapObjects = 0 ∧
      reNewMemStats.heapAlloc = 0 ∧
      reNewMemStats.enableGc = false ∧
      reNewMemStats.debugGc = false ∧
      reNewMemStats.pauseNs = [] ∧
      reNewMemStats.pauseEnd = [] := by
  simp [reNewMemStats]

/-- Element-by-element copy loops used by `runtime_ext_read_mem_stats` for
    pause durations and pause end timestamps. -/
def reCopyInts (acc : List Int) : List Int → List Int
  | [] => acc
  | x :: xs => reCopyInts (acc ++ [x]) xs

theorem runtimeExt_copyPauseLoop_eq (acc xs : List Int) :
    reCopyInts acc xs = acc ++ xs := by
  induction xs generalizing acc with
  | nil => simp [reCopyInts]
  | cons x xs ih =>
      unfold reCopyInts
      rw [ih (acc ++ [x]), List.append_assoc]
      rfl

def reReadMemStats (snap : GCSnapM) (ds es : List Int) (st : MemStatsM) :
    MemStatsM :=
  { alloc := snap.alloc,
    totalAlloc := snap.totalAlloc,
    sys := st.sys,
    numGc := snap.numGc,
    pauseTotalNs := snap.pauseTotalNs,
    lastGc := snap.lastGc,
    nextGc := snap.nextGc,
    heapObjects := snap.heapObjects,
    heapAlloc := snap.alloc,
    enableGc := true,
    debugGc := st.debugGc,
    pauseNs := reCopyInts [] ds,
    pauseEnd := reCopyInts [] es }

theorem runtimeExt_readMemStats_fields (snap : GCSnapM) (ds es : List Int)
    (st : MemStatsM) :
    let r := reReadMemStats snap ds es st
    r.numGc = snap.numGc ∧
      r.pauseTotalNs = snap.pauseTotalNs ∧
      r.lastGc = snap.lastGc ∧
      r.alloc = snap.alloc ∧
      r.totalAlloc = snap.totalAlloc ∧
      r.nextGc = snap.nextGc ∧
      r.heapObjects = snap.heapObjects ∧
      r.heapAlloc = snap.alloc ∧
      r.enableGc = true ∧
      r.pauseNs = ds ∧
      r.pauseEnd = es ∧
      r.pauseNs.length = ds.length ∧
      r.pauseEnd.length = es.length ∧
      r.sys = st.sys ∧
      r.debugGc = st.debugGc := by
  simp [reReadMemStats, runtimeExt_copyPauseLoop_eq]

structure CleanupItemM where
  id : Nat
  stopped : Bool
  ran : Bool
  argTag : Nat
deriving DecidableEq

structure CleanupStateM where
  nextId : Nat
  pending : List CleanupItemM
deriving DecidableEq

def reCleanupRunnable (c : CleanupItemM) : Bool := !c.stopped && !c.ran

def reCleanupStop (c : CleanupItemM) : CleanupItemM × Bool :=
  ({ c with stopped := true }, reCleanupRunnable c)

def reCleanupMarkRan (c : CleanupItemM) : CleanupItemM :=
  { c with ran := true }

theorem runtimeExt_cleanupStop_laws (c : CleanupItemM) :
    let r := reCleanupStop c
    r.2 = reCleanupRunnable c ∧
      r.1.stopped = true ∧
      r.1.ran = c.ran ∧
      r.1.id = c.id ∧
      (reCleanupStop r.1).2 = false := by
  unfold reCleanupStop reCleanupRunnable
  by_cases hs : c.stopped = true
  · simp [hs]
  · by_cases hr : c.ran = true
    · simp [hs, hr]
    · simp [hs, hr]

theorem runtimeExt_cleanupMarkRan_laws (c : CleanupItemM) :
    (reCleanupMarkRan c).ran = true ∧
      (reCleanupMarkRan c).stopped = c.stopped ∧
      (reCleanupMarkRan c).id = c.id ∧
      (reCleanupMarkRan c).argTag = c.argTag ∧
      reCleanupRunnable (reCleanupMarkRan c) = false := by
  simp [reCleanupMarkRan, reCleanupRunnable]

def reCleanupStep (c : CleanupItemM) : Nat × CleanupItemM :=
  if reCleanupRunnable c then (1, reCleanupMarkRan c) else (0, c)

def reCleanupRunLoop : List CleanupItemM → Nat × List CleanupItemM
  | [] => (0, [])
  | c :: cs =>
      let r := reCleanupRunLoop cs
      let s := reCleanupStep c
      (s.1 + r.1, s.2 :: r.2)

def reCountRunnable : List CleanupItemM → Nat
  | [] => 0
  | c :: cs => (if reCleanupRunnable c then 1 else 0) + reCountRunnable cs

theorem runtimeExt_cleanupRunLocals_laws (pending : List CleanupItemM) :
    let out := reCleanupRunLoop pending
    out.1 = reCountRunnable pending ∧
      out.2.length = pending.length ∧
      out.2.map (fun c => c.id) = pending.map (fun c => c.id) ∧
      (∀ c ∈ out.2, c.ran = true ∨ c.stopped = true) := by
  have hcountStep : ∀ c : CleanupItemM,
      (reCleanupStep c).1 = (if reCleanupRunnable c then 1 else 0) := by
    intro x
    unfold reCleanupStep
    by_cases h : reCleanupRunnable x = true
    · rw [ite_eq_left h]
      simp [h]
    · rw [ite_eq_right h]
      have hf : reCleanupRunnable x = false := by
        cases hb : reCleanupRunnable x <;> simp_all
      simp [hf]
  have hidStep : ∀ c : CleanupItemM, (reCleanupStep c).2.id = c.id := by
    intro x
    unfold reCleanupStep
    by_cases h : reCleanupRunnable x = true
    · rw [ite_eq_left h]
      rfl
    · rw [ite_eq_right h]
  have hpropStep : ∀ c : CleanupItemM,
      (reCleanupRunnable c = true → (reCleanupStep c).2.ran = true) ∧
      (reCleanupRunnable c = false →
        (reCleanupStep c).2.ran = true ∨ (reCleanupStep c).2.stopped = true) := by
    intro x
    constructor
    · intro h
      unfold reCleanupStep
      rw [ite_eq_left h]
      simp [reCleanupMarkRan]
    · intro hf
      unfold reCleanupStep
      have hnot : ¬ reCleanupRunnable x = true := by simp [hf]
      rw [ite_eq_right hnot]
      unfold reCleanupRunnable at hf
      by_cases hs : x.stopped = true
      · exact Or.inr hs
      · by_cases hr : x.ran = true
        · exact Or.inl hr
        · have hs' : x.stopped = false := by cases h : x.stopped <;> simp_all
          have hr' : x.ran = false := by cases h : x.ran <;> simp_all
          simp [hs', hr'] at hf
  induction pending with
  | nil =>
      simp [reCleanupRunLoop, reCountRunnable]
  | cons c cs ih =>
      rcases ih with ⟨ihc, ihl, ihi, ihp⟩
      dsimp only [reCleanupRunLoop, reCountRunnable]
      refine ⟨?_, ?_, ?_, ?_⟩
      · rw [hcountStep c, ihc]
      · simp [ihl]
      · simp only [List.map_cons]
        rw [hidStep c, ihi]
      · intro x hx
        simp only [List.mem_cons] at hx
        rcases hx with hx | hx
        · subst hx
          unfold reCleanupRunnable at *
          by_cases h : (!c.stopped && !c.ran) = true
          · exact Or.inl ((hpropStep c).1 h)
          · have hf : (!c.stopped && !c.ran) = false := by
              cases hb : (!c.stopped && !c.ran) <;> simp_all
            rcases (hpropStep c).2 hf with h1 | h2
            · exact Or.inl h1
            · exact Or.inr h2
        · exact ihp x hx

def reRunCleanupsState (st : CleanupStateM) : CleanupStateM × Nat :=
  ({ nextId := st.nextId, pending := [] }, (reCleanupRunLoop st.pending).1)

theorem runtimeExt_runCleanupsState_laws (st : CleanupStateM) :
    (reRunCleanupsState st).1.pending = [] ∧
      (reRunCleanupsState st).1.nextId = st.nextId ∧
      (reRunCleanupsState st).2 = reCountRunnable st.pending ∧
      (reRunCleanupsState (reRunCleanupsState st).1).2 = 0 := by
  have h := runtimeExt_cleanupRunLocals_laws st.pending
  simp [reRunCleanupsState, h.1, reCleanupRunLoop]

structure MemProfileRecordM where
  allocBytes : Int
  allocObjects : Int
  freeBytes : Int
  freeObjects : Int
  stack0 : List Int

def reInUseBytes (r : MemProfileRecordM) : Int :=
  r.allocBytes - r.freeBytes

def reInUseObjects (r : MemProfileRecordM) : Int :=
  r.allocObjects - r.freeObjects

def reMemProfile (snap : GCSnapM) : List MemProfileRecordM :=
  [{ allocBytes := snap.totalAlloc, allocObjects := snap.heapObjects,
     freeBytes := 0, freeObjects := 0, stack0 := [snap.ninth] }]

structure StackRecordM where
  stack0 : List Int

def reCurrentThreadStack (tid : Int) (snap : GCSnapM) : List Int :=
  [tid, snap.heapObjects, snap.alloc]

def reThreadCreateProfile (tid : Int) (snap : GCSnapM) : List StackRecordM :=
  [{ stack0 := [snap.ninth, tid] }]

def reGoroutineProfile (tid : Int) (snap : GCSnapM) : List StackRecordM :=
  [{ stack0 := reCurrentThreadStack tid snap }]

def reGomaxprocsValue (tid avail : Int) : List Int := [tid, avail]

theorem runtimeExt_memProfile_laws (snap : GCSnapM) :
    let out := reMemProfile snap
    out.length = 1 ∧
      (∀ r ∈ out,
        r.allocBytes = snap.totalAlloc ∧
          r.allocObjects = snap.heapObjects ∧
          r.freeBytes = 0 ∧
          r.freeObjects = 0 ∧
          r.stack0 = [snap.ninth] ∧
          reInUseBytes r = snap.totalAlloc ∧
          reInUseObjects r = snap.heapObjects) ∧
      reMemProfile snap = reMemProfile snap := by
  simp [reMemProfile, reInUseBytes, reInUseObjects]

theorem runtimeExt_profileContainers_laws (tid avail : Int) (snap : GCSnapM) :
    reCurrentThreadStack tid snap = [tid, snap.heapObjects, snap.alloc] ∧
      reGomaxprocsValue tid avail = [tid, avail] ∧
      (reThreadCreateProfile tid snap).length = 1 ∧
      (reThreadCreateProfile tid snap).head? = some { stack0 := [snap.ninth, tid] } ∧
      (reGoroutineProfile tid snap).head? =
        some { stack0 := [tid, snap.heapObjects, snap.alloc] } := by
  simp [reCurrentThreadStack, reGomaxprocsValue, reThreadCreateProfile,
    reGoroutineProfile]

end RuntimeExtMoreB


/-! ## `goprinter.x` - comments, blocks, clauses, headers, declarations, Fprint -/

namespace GoPrinterMoreB

abbrev Str := List Nat

def gpModeUsesSpaces (mode : Nat) : Bool := (mode &&& 4) ≠ 0

structure GpConfig where
  mode : Nat
  tabwidth : Nat
  indent : Nat
deriving DecidableEq

def gpDefaultConfig : GpConfig := { mode := 0, tabwidth := 8, indent := 0 }

def gpRepeat (s : Str) : Nat → Str
  | 0 => []
  | n + 1 => s ++ gpRepeat s n

def gpUnit (c : GpConfig) : Str :=
  if c.tabwidth = 0 then
    (if gpModeUsesSpaces c.mode then List.replicate 8 32 else [9])
  else if gpModeUsesSpaces c.mode then
    List.replicate c.tabwidth 32
  else [9]

def gpIndent (c : GpConfig) (level : Nat) : Str :=
  gpRepeat (gpUnit c) level ++ List.replicate c.indent 32

def gpSplitLinesAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = 10 then cur.reverse :: gpSplitLinesAux [] cs
      else gpSplitLinesAux (c :: cur) cs

def gpSplitLines (s : Str) : List Str := gpSplitLinesAux [] s

theorem goprinterSplitLines_no_newline (s : Str) (h : 10 ∉ s) :
    gpSplitLines s = [s] := by
  have haux : ∀ (cur rest : Str), 10 ∉ rest →
      gpSplitLinesAux cur rest = [cur.reverse ++ rest] := by
    intro cur rest
    induction rest generalizing cur with
    | nil => intro _; simp [gpSplitLinesAux]
    | cons c cs ih =>
        intro hmem
        have hc : c ≠ 10 := by
          intro hceq
          exact hmem (by simp [hceq])
        have hcs : 10 ∉ cs := fun hx => hmem (by simp [hx])
        unfold gpSplitLinesAux
        rw [ite_eq_right hc]
        rw [ih (c :: cur) hcs]
        simp [List.reverse_cons, List.append_assoc]
  unfold gpSplitLines
  rw [haux [] s h]
  simp

def gpJoinLines (pre : Str) : List Str → Str
  | [] => []
  | l :: ls => pre ++ l ++ [10] ++ gpJoinLines pre ls

def gpCommentLines (cfg : GpConfig) (level : Nat) (text : Str) : Str :=
  gpJoinLines (gpIndent cfg level) (gpSplitLines text)

theorem goprinterCommentLines_single (cfg : GpConfig) (level : Nat) (text : Str)
    (h : 10 ∉ text) :
    gpCommentLines cfg level text = gpIndent cfg level ++ text ++ [10] := by
  unfold gpCommentLines
  rw [goprinterSplitLines_no_newline text h]
  simp [gpJoinLines]

theorem goprinterCommentLines_example :
    gpCommentLines (gpDefaultConfig) 0 (strC "a\nb") = strC "a\nb\n" ∧
      gpCommentLines (gpDefaultConfig) 0 (strC "a\n") = strC "a\n\n" := by
  decide

def gpCommentGroup (cfg : GpConfig) (level : Nat) : List Str → Str
  | [] => []
  | g :: gs => gpCommentLines cfg level g ++ gpCommentGroup cfg level gs

theorem goprinterCommentGroup_laws (cfg : GpConfig) (level : Nat)
    (g : Str) (gs : List Str) :
    gpCommentGroup cfg level [] = [] ∧
      gpCommentGroup cfg level (g :: gs) =
        gpCommentLines cfg level g ++ gpCommentGroup cfg level gs ∧
      gpCommentGroup cfg level [g] = gpCommentLines cfg level g := by
  simp [gpCommentGroup]

def gpOptDoc (cfg : GpConfig) (level : Nat) : Option (List Str) → Str
  | none => []
  | some g => gpCommentGroup cfg level g

def gpOptExpr (render : Nat → Str) : Option Nat → Str
  | none => []
  | some n => render n

theorem goprinterOpt_laws (cfg : GpConfig) (level : Nat)
    (render : Nat → Str) (g : List Str) (n : Nat) :
    gpOptDoc cfg level none = [] ∧
      gpOptDoc cfg level (some g) = gpCommentGroup cfg level g ∧
      gpOptExpr render none = [] ∧
      gpOptExpr render (some n) = render n := by
  simp [gpOptDoc, gpOptExpr]

def gpJoinSep (sep : Str) : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ sep ++ gpJoinSep sep xs

def gpFieldText (names : List Str) (typ : Str) : Str :=
  match names with
  | [] => typ
  | _ => gpJoinSep (strC ", ") names ++ [32] ++ typ

def gpFieldList (fields : List (List Str × Str)) : Str :=
  strC "(" ++ gpJoinSep (strC ", ")
    (fields.map (fun f => gpFieldText f.1 f.2)) ++ strC ")"

theorem goprinterFieldList_laws :
    gpFieldList [] = strC "()" ∧
      gpFieldList [([], strC "int")] = strC "(int)" ∧
      gpFieldList [([strC "a", strC "b"], strC "int")] = strC "(a, b int)" ∧
      gpFieldList [([strC "x"], strC "int"), ([strC "y"], strC "string")] =
        strC "(x int, y string)" ∧
      gpFieldList [([], strC "int"), ([strC "y", strC "z"], strC "bool")] =
        strC "(int, y, z bool)" := by
  decide

def gpBlockItems (stmtText : Nat → Str) (cfg : GpConfig) (lvl : Nat) :
    List Nat → Str
  | [] => []
  | n :: ns =>
      (if stmtText n = [] then []
       else gpIndent cfg lvl ++ stmtText n ++ [10]) ++
        gpBlockItems stmtText cfg lvl ns

def gpBlock (stmtText : Nat → Str) (cfg : GpConfig) (level : Nat)
    (stmts : List Nat) : Str :=
  strC "{\n" ++ gpBlockItems stmtText cfg (level + 1) stmts ++
    gpIndent cfg level ++ strC "}"

def gpBlockContents (stmtText : Nat → Str) (cfg : GpConfig) (level : Nat)
    (stmts : List Nat) : Str :=
  strC "{\n" ++ gpBlockItems stmtText cfg (level + 1) stmts ++
    gpIndent cfg level ++ strC "}"

theorem goprinterBlock_laws (stmtText : Nat → Str) (cfg : GpConfig) (level : Nat)
    (n : Nat) (rest : List Nat) (hnonempty : stmtText n ≠ []) :
    gpBlock stmtText cfg level [] =
      strC "{\n" ++ gpIndent cfg level ++ strC "}" ∧
      gpBlock stmtText cfg level (n :: rest) =
        strC "{\n" ++ (gpIndent cfg (level + 1) ++ stmtText n ++ [10]) ++
          gpBlockItems stmtText cfg (level + 1) rest ++
          gpIndent cfg level ++ strC "}" ∧
      gpBlock stmtText cfg level (n :: rest) =
        gpBlockContents stmtText cfg level (n :: rest) ∧
      (∀ m : Nat, stmtText m = [] →
        gpBlock stmtText cfg level (m :: rest) =
          gpBlock stmtText cfg level rest) := by
  refine ⟨?_, ?_, rfl, ?_⟩
  · simp [gpBlock, gpBlockItems]
  · simp [gpBlock, gpBlockItems, hnonempty, List.append_assoc]
  · intro m hm
    simp [gpBlock, gpBlockItems, hm]

def gpClauseBody (stmtText : Nat → Str) (cfg : GpConfig) (level : Nat) :
    List Nat → Str
  | [] => []
  | n :: ns =>
      (if stmtText n = [] then []
       else [10] ++ gpIndent cfg level ++ stmtText n) ++
        gpClauseBody stmtText cfg level ns

theorem goprinterClauseBody_laws (stmtText : Nat → Str) (cfg : GpConfig)
    (level : Nat) (n m : Nat) (rest : List Nat)
    (hnonempty : stmtText n ≠ []) (hempty : stmtText m = []) :
    gpClauseBody stmtText cfg level [] = [] ∧
      gpClauseBody stmtText cfg level (n :: rest) =
        ([10] ++ gpIndent cfg level ++ stmtText n) ++
          gpClauseBody stmtText cfg level rest ∧
      gpClauseBody stmtText cfg level (m :: rest) =
        gpClauseBody stmtText cfg level rest ∧
      gpClauseBody stmtText cfg level [n] =
        [10] ++ gpIndent cfg level ++ stmtText n := by
  refine ⟨rfl, ?_, ?_, ?_⟩
  · simp [gpClauseBody, hnonempty]
  · simp [gpClauseBody, hempty]
  · simp [gpClauseBody, hnonempty]

def gpOptInit (stmtText : Nat → Str) : Option Nat → Str
  | none => []
  | some n => stmtText n ++ strC "; "

def gpOptTag (exprText : Nat → Str) : Option Nat → Str
  | none => []
  | some n => exprText n ++ [32]

def gpSwitch (stmtText exprText : Nat → Str) (init? tag? : Option Nat)
    (body : Str) : Str :=
  strC "switch " ++ gpOptInit stmtText init? ++ gpOptTag exprText tag? ++ body

def gpTypeSwitch (stmtText : Nat → Str) (init? : Option Nat) (assign : Nat)
    (body : Str) : Str :=
  strC "switch " ++ gpOptInit stmtText init? ++ stmtText assign ++ [32] ++ body

theorem goprinterSwitch_laws (stmtText exprText : Nat → Str)
    (body : Str) (initVal tagVal assign : Nat) :
    gpSwitch stmtText exprText none none body = strC "switch " ++ body ∧
      gpSwitch stmtText exprText none (some tagVal) body =
        strC "switch " ++ exprText tagVal ++ [32] ++ body ∧
      gpSwitch stmtText exprText (some initVal) (some tagVal) body =
        strC "switch " ++ stmtText initVal ++ strC "; " ++ exprText tagVal ++
          [32] ++ body ∧
      gpSwitch stmtText exprText (some initVal) none body =
        strC "switch " ++ stmtText initVal ++ strC "; " ++ body ∧
      gpTypeSwitch stmtText none assign body =
        strC "switch " ++ stmtText assign ++ [32] ++ body ∧
      gpTypeSwitch stmtText (some initVal) assign body =
        strC "switch " ++ stmtText initVal ++ strC "; " ++ stmtText assign ++
          [32] ++ body := by
  simp [gpSwitch, gpTypeSwitch, gpOptInit, gpOptTag]

def gpOptText : Option Str → Str
  | none => []
  | some s => s

def gpFor (init? cond? post? : Option Str) (body : Str) : Str :=
  if init?.isSome || post?.isSome then
    strC "for " ++ gpOptText init? ++ strC "; " ++ gpOptText cond? ++
      strC "; " ++ gpOptText post? ++ [32] ++ body
  else if cond?.isSome then
    strC "for " ++ gpOptText cond? ++ [32] ++ body
  else
    strC "for " ++ body

theorem goprinterFor_laws (body : Str) (init? cond? post? : Option Str) :
    (init?.isSome = true ∨ post?.isSome = true →
      gpFor init? cond? post? body =
        strC "for " ++ gpOptText init? ++ strC "; " ++ gpOptText cond? ++
          strC "; " ++ gpOptText post? ++ [32] ++ body) ∧
      (init?.isSome = false → post?.isSome = false → cond?.isSome = true →
        gpFor init? cond? post? body =
          strC "for " ++ gpOptText cond? ++ [32] ++ body) ∧
      (init?.isSome = false → post?.isSome = false → cond?.isSome = false →
        gpFor init? cond? post? body = strC "for " ++ body) := by
  unfold gpFor
  refine ⟨?_, ?_, ?_⟩
  · intro h
    have hcond : (init?.isSome || post?.isSome) = true := by
      cases h with
      | inl h1 => simp [h1]
      | inr h2 => simp [h2]
    rw [ite_eq_left hcond]
  · intro hi hp hc
    have houter : ¬ ((init?.isSome || post?.isSome) = true) := by
      simp [hi, hp]
    rw [ite_eq_right houter]
    rw [ite_eq_left hc]
  · intro hi hp hc
    have houter : ¬ ((init?.isSome || post?.isSome) = true) := by
      simp [hi, hp]
    rw [ite_eq_right houter]
    rw [ite_eq_right (by simp [hc])]

def gpRange (key? value? : Option Str) (tok x body : Str) : Str :=
  strC "for " ++
    (match key? with
     | none => []
     | some k =>
         k ++ (match value? with
               | none => []
               | some v => strC ", " ++ v) ++ [32] ++ tok ++ [32]) ++
    strC "range " ++ x ++ [32] ++ body

theorem goprinterRange_laws (k v tok x body : Str) :
    gpRange none none tok x body =
        strC "for " ++ strC "range " ++ x ++ [32] ++ body ∧
      gpRange none (some v) tok x body =
        strC "for " ++ strC "range " ++ x ++ [32] ++ body ∧
      gpRange (some k) none tok x body =
        strC "for " ++ k ++ [32] ++ tok ++ [32] ++ strC "range " ++ x ++
          [32] ++ body ∧
      gpRange (some k) (some v) tok x body =
        strC "for " ++ k ++ strC ", " ++ v ++ [32] ++ tok ++ [32] ++
          strC "range " ++ x ++ [32] ++ body := by
  simp [gpRange]

inductive GpSpecNode where
  | importSpec (alias : Option Str) (path : Str)
  | valueSpec (body : Str)
  | typeSpec (body : Str)
  | other (expr : Str)

def gpImportSpec (alias : Option Str) (path : Str) : Str :=
  match alias with
  | none => path
  | some name => name ++ [32] ++ path

def gpSpecText (cfg : GpConfig) (level : Nat) (doc? : Option (List Str)) :
    GpSpecNode → Str
  | .importSpec alias path =>
      gpOptDoc cfg level doc? ++ gpIndent cfg level ++ gpImportSpec alias path ++ [10]
  | .valueSpec body =>
      gpOptDoc cfg level doc? ++ gpIndent cfg level ++ body ++ [10]
  | .typeSpec body =>
      gpOptDoc cfg level doc? ++ gpIndent cfg level ++ body ++ [10]
  | .other expr => gpIndent cfg level ++ expr ++ [10]

theorem goprinterSpec_laws (cfg : GpConfig) (level : Nat)
    (doc? : Option (List Str)) (alias : Option Str) (path body expr : Str) :
    (gpSpecText cfg level doc? (.importSpec alias path) =
        gpOptDoc cfg level doc? ++ gpIndent cfg level ++ gpImportSpec alias path ++ [10]) ∧
      (gpSpecText cfg level doc? (.valueSpec body) =
        gpOptDoc cfg level doc? ++ gpIndent cfg level ++ body ++ [10]) ∧
      (gpSpecText cfg level doc? (.typeSpec body) =
        gpOptDoc cfg level doc? ++ gpIndent cfg level ++ body ++ [10]) ∧
      (gpSpecText cfg level doc? (.other expr) =
        gpIndent cfg level ++ expr ++ [10]) := by
  simp [gpSpecText, gpImportSpec]

def gpConcatMap (f : Nat → Str) : List Nat → Str
  | [] => []
  | n :: ns => f n ++ gpConcatMap f ns

def gpGenDecl (doc? : Option Str) (keyword : Str) (lparen : Bool)
    (specs : List Nat) (specAt inlineAt : Nat → Str) (cfg : GpConfig)
    (level : Nat) : Str :=
  let doc := match doc? with
    | none => []
    | some d => d
  if lparen then
    doc ++ gpIndent cfg level ++ keyword ++ strC " (\n" ++
      gpConcatMap specAt specs ++ gpIndent cfg level ++ strC ")"
  else
    match specs with
    | [] => doc ++ gpIndent cfg level ++ keyword
    | n :: _ => doc ++ gpIndent cfg level ++ keyword ++ [32] ++ inlineAt n

theorem goprinterGenDecl_laws (doc? : Option Str) (keyword : Str)
    (n : Nat) (rest : List Nat) (specAt inlineAt : Nat → Str)
    (cfg : GpConfig) (level : Nat) :
    let doc := match doc? with
      | none => []
      | some d => d
    gpGenDecl doc? keyword true (n :: rest) specAt inlineAt cfg level =
      doc ++ gpIndent cfg level ++ keyword ++ strC " (\n" ++
        gpConcatMap specAt (n :: rest) ++ gpIndent cfg level ++ strC ")" ∧
      gpGenDecl doc? keyword false [] specAt inlineAt cfg level =
        doc ++ gpIndent cfg level ++ keyword ∧
      gpGenDecl doc? keyword false (n :: rest) specAt inlineAt cfg level =
        doc ++ gpIndent cfg level ++ keyword ++ [32] ++ inlineAt n := by
  simp [gpGenDecl]

def gpFuncPrefix : Str := strC "func"

def gpHasFuncPrefix (s : Str) : Bool := decide (s.take 4 = gpFuncPrefix)

def gpStripFunc (s : Str) : Str :=
  if gpHasFuncPrefix s then s.drop 4 else s

theorem goprinterStripFunc_laws (s : Str) :
    (gpHasFuncPrefix s = true → gpStripFunc s = s.drop 4) ∧
      (gpHasFuncPrefix s = false → gpStripFunc s = s) ∧
      (gpStripFunc s).length ≤ s.length ∧
      gpStripFunc (strC "func(a int)") = strC "(a int)" ∧
      gpStripFunc (strC "func") = [] ∧
      gpStripFunc (strC "f") = strC "f" := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide⟩
  · intro h
    unfold gpStripFunc
    rw [ite_eq_left h]
  · intro h
    unfold gpStripFunc
    rw [ite_eq_right (by simp [h])]
  · unfold gpStripFunc
    by_cases h : gpHasFuncPrefix s = true
    · rw [ite_eq_left h, List.length_drop]
      omega
    · have hf : gpHasFuncPrefix s = false := by
        cases hb : gpHasFuncPrefix s <;> simp_all
      rw [ite_eq_right (by simp [hf])]
      exact Nat.le_refl _

def gpEndsNewline (s : Str) : Bool := decide (s.getLast? = some 10)

def gpAppendDecl (out printed : Str) : Str :=
  if printed = [] then out
  else out ++ [10] ++ printed ++ (if gpEndsNewline printed then [] else [10])

theorem goprinterFileAppend_laws (out printed : Str) :
    (printed = [] → gpAppendDecl out printed = out) ∧
      (printed ≠ [] → gpEndsNewline printed = true →
        gpAppendDecl out printed = out ++ [10] ++ printed) ∧
      (printed ≠ [] → gpEndsNewline printed = false →
        gpAppendDecl out printed = out ++ [10] ++ printed ++ [10]) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold gpAppendDecl
    rw [ite_eq_left h]
  · intro hne hnl
    unfold gpAppendDecl
    rw [ite_eq_right hne]
    rw [ite_eq_left hnl]
    simp
  · intro hne hnl
    unfold gpAppendDecl
    rw [ite_eq_right hne]
    have hnot : ¬ gpEndsNewline printed = true := by simp [hnl]
    rw [ite_eq_right hnot]

def gpFileHeader (cfg : GpConfig) (level : Nat) (doc? : Option (List Str))
    (pkg : Str) : Str :=
  gpOptDoc cfg level doc? ++ gpIndent cfg level ++ strC "package " ++ pkg ++ [10]

def gpDeclsAppend (out : Str) : List Str → Str
  | [] => out
  | d :: ds => gpDeclsAppend (gpAppendDecl out d) ds

def gpFileWith (cfg : GpConfig) (level : Nat) (doc? : Option (List Str))
    (pkg : Str) (decls : List Str) : Str :=
  gpFileHeader cfg level doc? pkg ++ gpDeclsAppend [] decls

theorem goprinterFileWith_laws (cfg : GpConfig) (level : Nat)
    (doc? : Option (List Str)) (pkg d : Str) (ds : List Str) (g : List Str) :
    gpFileWith cfg level doc? pkg [] = gpFileHeader cfg level doc? pkg ∧
      gpFileWith cfg level doc? pkg (d :: ds) =
        gpFileHeader cfg level doc? pkg ++
          gpDeclsAppend (gpAppendDecl [] d) ds ∧
      gpFileHeader cfg level none pkg =
        gpIndent cfg level ++ strC "package " ++ pkg ++ [10] ∧
      gpFileHeader cfg level (some g) pkg =
        gpCommentGroup cfg level g ++ gpIndent cfg level ++ strC "package " ++
          pkg ++ [10] := by
  simp [gpFileWith, gpFileHeader, gpDeclsAppend, gpOptDoc]

inductive GpNodeM where
  | file (x : Nat)
  | funcDecl (x : Nat)
  | genDecl (x : Nat)
  | other (x : Nat)

def gpFprint (fileR funcR genR stmtR : GpConfig → Nat → Nat → Str)
    (cfg : GpConfig) : GpNodeM → Str
  | .file x => fileR cfg x 0
  | .funcDecl x => funcR cfg x 0
  | .genDecl x => genR cfg x 0
  | .other x => stmtR cfg x 0

def gpPrint (fileR funcR genR stmtR : GpConfig → Nat → Nat → Str)
    (node : GpNodeM) : Str :=
  gpFprint fileR funcR genR stmtR gpDefaultConfig node

theorem goprinterFprint_laws (fileR funcR genR stmtR : GpConfig → Nat → Nat → Str)
    (cfg : GpConfig) (x : Nat) :
    gpFprint fileR funcR genR stmtR cfg (.file x) = fileR cfg x 0 ∧
      gpFprint fileR funcR genR stmtR cfg (.funcDecl x) = funcR cfg x 0 ∧
      gpFprint fileR funcR genR stmtR cfg (.genDecl x) = genR cfg x 0 ∧
      gpFprint fileR funcR genR stmtR cfg (.other x) = stmtR cfg x 0 ∧
      gpPrint fileR funcR genR stmtR (.file x) =
        fileR gpDefaultConfig x 0 := by
  simp [gpFprint, gpPrint]

end GoPrinterMoreB


/-! ## `gofstest.x` - MapFS read/stat contracts and pure helpers -/

namespace GoFstestMoreB

abbrev Str := List Nat

structure GFMapFile where
  data : List Nat
  mode : Nat
  modTime : Int
  sysTag : Nat
deriving DecidableEq

structure GFMapFS where
  files : List (Str × GFMapFile)
deriving DecidableEq

structure GFFileInfo where
  name : Str
  size : Nat
  mode : Nat
  modTime : Int
  sysTag : Nat
  isDir : Bool
deriving DecidableEq

structure GFOpenFileM where
  name : Str
  data : List Nat
  isDir : Bool
  offset : Nat
deriving DecidableEq

structure GFError where
  kind : Nat
  message : Str
deriving DecidableEq

def gfModeDir : Nat := 2147483648
def gfModeSymlink : Nat := 134217728
def gfDefaultDirMode : Nat := 2147484013

def gfKindNotFound : Nat := 0
def gfKindInvalidInput : Nat := 3
def gfKindInvalidData : Nat := 4

def gfIsDir (mode : Nat) : Bool := (mode &&& gfModeDir) ≠ 0
def gfIsSymlink (mode : Nat) : Bool := (mode &&& gfModeSymlink) ≠ 0

def gfErr (kind : Nat) (msg : Str) : GFError :=
  { kind := kind, message := msg }

def gfLookup : List (Str × GFMapFile) → Str → Option GFMapFile
  | [], _ => none
  | (k, f) :: rest, name => if k = name then some f else gfLookup rest name

def gfReadMissingMsg (name : Str) : Str :=
  strC "read " ++ name ++ strC ": file does not exist"

def gfReadIsDirMsg (name : Str) : Str :=
  strC "read " ++ name ++ strC ": is a directory"

def gfReadDirMissingMsg (name : Str) : Str :=
  strC "readdir " ++ name ++ strC ": file does not exist"

def gfReadDirNotDirMsg (name : Str) : Str :=
  strC "readdir " ++ name ++ strC ": not a directory"

def gfStatMissingMsg (name : Str) : Str :=
  strC "stat " ++ name ++ strC ": file does not exist"

def gfLstatMissingMsg (name : Str) : Str :=
  strC "lstat " ++ name ++ strC ": file does not exist"

def gfReadLinkMissingMsg (name : Str) : Str :=
  strC "readlink " ++ name ++ strC ": file does not exist"

def gfReadLinkNotSymlinkMsg (name : Str) : Str :=
  strC "readlink " ++ name ++ strC ": not a symlink"

def gfGlobSyntaxMsg (pattern : Str) : Str :=
  strC "glob " ++ pattern ++ strC ": syntax error in pattern"

def gfFileInfo (base : Str → Str) (name : Str) (f : GFMapFile) : GFFileInfo :=
  { name := base name, size := f.data.length, mode := f.mode,
    modTime := f.modTime, sysTag := f.sysTag, isDir := gfIsDir f.mode }

def gfSynthInfo (base : Str → Str) (name : Str) : GFFileInfo :=
  { name := base name, size := 0, mode := gfDefaultDirMode,
    modTime := 0, sysTag := 0, isDir := true }

def gfReadFile (fs : GFMapFS) (name : Str) (valid : Str → Bool)
    (resolve : Str → Option Str) : Except GFError (List Nat) :=
  if valid name = false then
    .error (gfErr gfKindNotFound (gfReadMissingMsg name))
  else
    match resolve name with
    | none => .error (gfErr gfKindNotFound (gfReadMissingMsg name))
    | some real =>
        match gfLookup fs.files real with
        | none => .error (gfErr gfKindNotFound (gfReadMissingMsg name))
        | some f =>
            if gfIsDir f.mode then
              .error (gfErr gfKindInvalidInput (gfReadIsDirMsg name))
            else .ok f.data

theorem gofstestReadFile_laws (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (resolve : Str → Option Str) (real : Str)
    (f : GFMapFile) :
    (valid name = false →
      gfReadFile fs name valid resolve =
        .error (gfErr gfKindNotFound (gfReadMissingMsg name))) ∧
      (valid name = true → resolve name = none →
        gfReadFile fs name valid resolve =
          .error (gfErr gfKindNotFound (gfReadMissingMsg name))) ∧
      (valid name = true → resolve name = some real →
        gfLookup fs.files real = none →
        gfReadFile fs name valid resolve =
          .error (gfErr gfKindNotFound (gfReadMissingMsg name))) ∧
      (valid name = true → resolve name = some real →
        gfLookup fs.files real = some f → gfIsDir f.mode = true →
        gfReadFile fs name valid resolve =
          .error (gfErr gfKindInvalidInput (gfReadIsDirMsg name))) ∧
      (valid name = true → resolve name = some real →
        gfLookup fs.files real = some f → gfIsDir f.mode = false →
        gfReadFile fs name valid resolve = .ok f.data) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro hv
    simp [gfReadFile, hv]
  · intro hv hr
    simp [gfReadFile, hv, hr]
  · intro hv hr hl
    simp [gfReadFile, hv, hr, hl]
  · intro hv hr hl hd
    simp [gfReadFile, hv, hr, hl, hd]
  · intro hv hr hl hd
    simp [gfReadFile, hv, hr, hl, hd]

def gfReadDir (fs : GFMapFS) (name : Str) (valid : Str → Bool)
    (listDir : Str → Option (List Nat)) : Except GFError (List Nat) :=
  if valid name = false then
    .error (gfErr gfKindNotFound (gfReadDirMissingMsg name))
  else
    match gfLookup fs.files name with
    | some f =>
        if gfIsDir f.mode then
          match listDir name with
          | some es => .ok es
          | none => .error (gfErr gfKindNotFound (gfReadDirMissingMsg name))
        else .error (gfErr gfKindInvalidInput (gfReadDirNotDirMsg name))
    | none =>
        match listDir name with
        | some es => .ok es
        | none => .error (gfErr gfKindNotFound (gfReadDirMissingMsg name))

theorem gofstestReadDir_laws (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (listDir : Str → Option (List Nat))
    (f : GFMapFile) (es : List Nat) :
    (valid name = false →
      gfReadDir fs name valid listDir =
        .error (gfErr gfKindNotFound (gfReadDirMissingMsg name))) ∧
      (valid name = true → gfLookup fs.files name = some f →
        gfIsDir f.mode = false →
        gfReadDir fs name valid listDir =
          .error (gfErr gfKindInvalidInput (gfReadDirNotDirMsg name))) ∧
      (valid name = true → gfLookup fs.files name = some f →
        gfIsDir f.mode = true → listDir name = none →
        gfReadDir fs name valid listDir =
          .error (gfErr gfKindNotFound (gfReadDirMissingMsg name))) ∧
      (valid name = true → gfLookup fs.files name = some f →
        gfIsDir f.mode = true → listDir name = some es →
        gfReadDir fs name valid listDir = .ok es) ∧
      (valid name = true → gfLookup fs.files name = none →
        listDir name = none →
        gfReadDir fs name valid listDir =
          .error (gfErr gfKindNotFound (gfReadDirMissingMsg name))) ∧
      (valid name = true → gfLookup fs.files name = none →
        listDir name = some es →
        gfReadDir fs name valid listDir = .ok es) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro hv; simp [gfReadDir, hv]
  · intro hv hl hd; simp [gfReadDir, hv, hl, hd]
  · intro hv hl hd hlist; simp [gfReadDir, hv, hl, hd, hlist]
  · intro hv hl hd hlist; simp [gfReadDir, hv, hl, hd, hlist]
  · intro hv hl hlist; simp [gfReadDir, hv, hl, hlist]
  · intro hv hl hlist; simp [gfReadDir, hv, hl, hlist]

def gfStat (base : Str → Str) (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (resolve : Str → Option Str)
    (childPrefix : Str → Bool) : Except GFError GFFileInfo :=
  if valid name = false then
    .error (gfErr gfKindNotFound (gfStatMissingMsg name))
  else
    match resolve name with
    | none => .error (gfErr gfKindNotFound (gfStatMissingMsg name))
    | some real =>
        match gfLookup fs.files real with
        | some f => .ok (gfFileInfo base name f)
        | none =>
            if real = [46] ∨ childPrefix real = true then
              .ok (gfSynthInfo base name)
            else .error (gfErr gfKindNotFound (gfStatMissingMsg name))

theorem gofstestStat_laws (base : Str → Str) (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (resolve : Str → Option Str)
    (childPrefix : Str → Bool) (real : Str) (f : GFMapFile) :
    (valid name = false →
      gfStat base fs name valid resolve childPrefix =
        .error (gfErr gfKindNotFound (gfStatMissingMsg name))) ∧
      (valid name = true → resolve name = none →
        gfStat base fs name valid resolve childPrefix =
          .error (gfErr gfKindNotFound (gfStatMissingMsg name))) ∧
      (valid name = true → resolve name = some real →
        gfLookup fs.files real = some f →
        gfStat base fs name valid resolve childPrefix =
          .ok (gfFileInfo base name f)) ∧
      (valid name = true → resolve name = some real →
        gfLookup fs.files real = none →
        (real = [46] ∨ childPrefix real = true) →
        gfStat base fs name valid resolve childPrefix =
          .ok (gfSynthInfo base name)) ∧
      (valid name = true → resolve name = some real →
        gfLookup fs.files real = none →
        ¬ (real = [46] ∨ childPrefix real = true) →
        gfStat base fs name valid resolve childPrefix =
          .error (gfErr gfKindNotFound (gfStatMissingMsg name))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro hv; simp [gfStat, hv]
  · intro hv hr; simp [gfStat, hv, hr]
  · intro hv hr hl; simp [gfStat, hv, hr, hl]
  · intro hv hr hl hc
    simp [gfStat, hv, hr, hl, hc]
  · intro hv hr hl hc
    simp [gfStat, hv, hr, hl, hc]

def gfLstat (base : Str → Str) (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (childPrefix : Str → Bool) : Except GFError GFFileInfo :=
  if valid name = false then
    .error (gfErr gfKindNotFound (gfLstatMissingMsg name))
  else
    match gfLookup fs.files name with
    | some f => .ok (gfFileInfo base name f)
    | none =>
        if name = [46] ∨ childPrefix name = true then
          .ok (gfSynthInfo base name)
        else .error (gfErr gfKindNotFound (gfLstatMissingMsg name))

theorem gofstestLstat_laws (base : Str → Str) (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (childPrefix : Str → Bool) (f : GFMapFile) :
    (valid name = false →
      gfLstat base fs name valid childPrefix =
        .error (gfErr gfKindNotFound (gfLstatMissingMsg name))) ∧
      (valid name = true → gfLookup fs.files name = some f →
        gfLstat base fs name valid childPrefix =
          .ok (gfFileInfo base name f)) ∧
      (valid name = true → gfLookup fs.files name = none →
        (name = [46] ∨ childPrefix name = true) →
        gfLstat base fs name valid childPrefix =
          .ok (gfSynthInfo base name)) ∧
      (valid name = true → gfLookup fs.files name = none →
        ¬ (name = [46] ∨ childPrefix name = true) →
        gfLstat base fs name valid childPrefix =
          .error (gfErr gfKindNotFound (gfLstatMissingMsg name))) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hv; simp [gfLstat, hv]
  · intro hv hl; simp [gfLstat, hv, hl]
  · intro hv hl hc
    unfold gfLstat
    rw [ite_eq_right (by simp [hv])]
    rw [hl]
    simp [hc]
  · intro hv hl hc
    unfold gfLstat
    rw [ite_eq_right (by simp [hv])]
    rw [hl]
    simp [hc]

def gfReadLink (base : Str → Str) (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (childPrefix : Str → Bool) : Except GFError Str :=
  match gfLstat base fs name valid childPrefix with
  | .error e => .error e
  | .ok info =>
      if gfIsSymlink info.mode then
        match gfLookup fs.files name with
        | some f => .ok f.data
        | none => .error (gfErr gfKindNotFound (gfReadLinkMissingMsg name))
      else .error (gfErr gfKindInvalidInput (gfReadLinkNotSymlinkMsg name))

theorem gofstestReadLink_laws (base : Str → Str) (fs : GFMapFS) (name : Str)
    (valid : Str → Bool) (childPrefix : Str → Bool)
    (e : GFError) (info : GFFileInfo) (f : GFMapFile) :
    (gfLstat base fs name valid childPrefix = .error e →
      gfReadLink base fs name valid childPrefix = .error e) ∧
      (gfLstat base fs name valid childPrefix = .ok info →
        gfIsSymlink info.mode = false →
        gfReadLink base fs name valid childPrefix =
          .error (gfErr gfKindInvalidInput (gfReadLinkNotSymlinkMsg name))) ∧
      (gfLstat base fs name valid childPrefix = .ok info →
        gfIsSymlink info.mode = true →
        gfLookup fs.files name = some f →
        gfReadLink base fs name valid childPrefix = .ok f.data) ∧
      (gfLstat base fs name valid childPrefix = .ok info →
        gfIsSymlink info.mode = true →
        gfLookup fs.files name = none →
        gfReadLink base fs name valid childPrefix =
          .error (gfErr gfKindNotFound (gfReadLinkMissingMsg name))) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hl
    unfold gfReadLink
    rw [hl]
  · intro hl hs
    unfold gfReadLink
    rw [hl]
    simp [hs]
  · intro hl hs hlook
    unfold gfReadLink
    rw [hl]
    simp [hs, hlook]
  · intro hl hs hlook
    unfold gfReadLink
    rw [hl]
    simp [hs, hlook]

def gfOpenFileRead (f : GFOpenFileM) (maxBytes : Nat) :
    Except GFError (List Nat × GFOpenFileM) :=
  if f.isDir then
    .error (gfErr gfKindInvalidInput (gfReadIsDirMsg f.name))
  else if f.offset ≥ f.data.length ∨ maxBytes = 0 then
    .ok ([], f)
  else
    let endIdx := min f.data.length (f.offset + maxBytes)
    .ok ((f.data.drop f.offset).take (endIdx - f.offset),
      { f with offset := endIdx })

theorem gofstestOpenFileRead_laws (f : GFOpenFileM) (maxBytes : Nat) :
    (f.isDir = true →
      gfOpenFileRead f maxBytes =
        .error (gfErr gfKindInvalidInput (gfReadIsDirMsg f.name))) ∧
      (f.isDir = false → f.data.length ≤ f.offset →
        gfOpenFileRead f maxBytes = .ok ([], f)) ∧
      (f.isDir = false → maxBytes = 0 →
        gfOpenFileRead f maxBytes = .ok ([], f)) ∧
      (f.isDir = false → f.offset < f.data.length → 0 < maxBytes →
        let endIdx := min f.data.length (f.offset + maxBytes)
        gfOpenFileRead f maxBytes =
          .ok ((f.data.drop f.offset).take (endIdx - f.offset),
            { f with offset := endIdx }) ∧
        endIdx ≤ f.data.length) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hd; simp [gfOpenFileRead, hd]
  · intro hd hle
    unfold gfOpenFileRead
    rw [ite_eq_right (by simp [hd])]
    rw [ite_eq_left (by omega)]
  · intro hd hmax
    unfold gfOpenFileRead
    rw [ite_eq_right (by simp [hd])]
    rw [ite_eq_left (by simp [hmax])]
  · intro hd hlt hpos
    have hoff : ¬ f.offset ≥ f.data.length := by omega
    have hmax : ¬ maxBytes = 0 := by omega
    have hor : ¬ (f.offset ≥ f.data.length ∨ maxBytes = 0) := by
      intro h; rcases h with h | h
      · exact hoff h
      · exact hmax h
    unfold gfOpenFileRead
    rw [ite_eq_right (by simp [hd])]
    rw [ite_eq_right hor]
    exact ⟨rfl, Nat.min_le_left _ _⟩

def gfContainsText : List Str → Str → Bool
  | [], _ => false
  | x :: xs, v => if x = v then true else gfContainsText xs v

theorem gofstestContainsText_iff (items : List Str) (v : Str) :
    gfContainsText items v = true ↔ v ∈ items := by
  induction items with
  | nil => simp [gfContainsText]
  | cons x xs ih =>
      unfold gfContainsText
      by_cases h : x = v
      · rw [ite_eq_left h]
        simp [h]
      · rw [ite_eq_right h, ih]
        constructor
        · intro hx; simp [hx]
        · intro hx
          rcases List.mem_cons.mp hx with hxv | hxs
          · exact absurd hxv.symm h
          · exact hxs

def gfGlob (pattern : Str) (validPattern : Bool) (names : List Str)
    (matchPath : Str → Str → Bool) : Except GFError (List Str) :=
  if validPattern = false then
    .error (gfErr gfKindInvalidInput (gfGlobSyntaxMsg pattern))
  else
    .ok (names.filter (fun n => matchPath pattern n))

theorem gofstestGlob_laws (pattern : Str) (validPattern : Bool)
    (names : List Str) (matchPath : Str → Str → Bool) :
    (validPattern = false →
      gfGlob pattern validPattern names matchPath =
        .error (gfErr gfKindInvalidInput (gfGlobSyntaxMsg pattern))) ∧
      (validPattern = true →
        gfGlob pattern validPattern names matchPath =
          .ok (names.filter (fun n => matchPath pattern n))) ∧
      (validPattern = true →
        ∀ n : Str, n ∈ names.filter (fun m => matchPath pattern m) ↔
          n ∈ names ∧ matchPath pattern n = true) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; simp [gfGlob, h]
  · intro h; simp [gfGlob, h]
  · intro _ n; exact List.mem_filter

theorem gofstestFileInfo_laws (base : Str → Str) (name : Str)
    (f : GFMapFile) :
    (gfFileInfo base name f).name = base name ∧
      (gfFileInfo base name f).size = f.data.length ∧
      (gfFileInfo base name f).mode = f.mode ∧
      (gfFileInfo base name f).modTime = f.modTime ∧
      (gfFileInfo base name f).sysTag = f.sysTag ∧
      (gfFileInfo base name f).isDir = gfIsDir f.mode ∧
      (gfSynthInfo base name).name = base name ∧
      (gfSynthInfo base name).size = 0 ∧
      (gfSynthInfo base name).mode = gfDefaultDirMode ∧
      (gfSynthInfo base name).modTime = 0 ∧
      (gfSynthInfo base name).sysTag = 0 ∧
      (gfSynthInfo base name).isDir = true := by
  simp [gfFileInfo, gfSynthInfo]

end GoFstestMoreB


/-! ## `goruntime.x` - CPU profile start/record gates and sample weights -/

namespace GoRuntimeMoreB

abbrev Str := List Nat

structure GrError where
  kind : Nat
  message : Str
deriving DecidableEq

structure GrProfileStateM where
  active : Bool
  startWall : Int
  startCpu : Int
  lastCpu : Int
  lastWall : Int
  cpuWeights : List Int
  wallWeights : List Int
deriving DecidableEq

def grAlreadyStartedMsg : Str := strC "goruntime: CPU profiling already started"
def grNotActiveMsg : Str := strC "goruntime: CPU profiling is not active"

def grProfileStart (st : GrProfileStateM) (wall cpu : Int) :
    Except GrError GrProfileStateM :=
  if st.active = true then
    .error { kind := 2, message := grAlreadyStartedMsg }
  else
    .ok { active := true, startWall := wall, startCpu := cpu,
          lastCpu := cpu, lastWall := wall, cpuWeights := [], wallWeights := [] }

theorem goruntimeProfileStart_laws (st : GrProfileStateM) (wall cpu : Int) :
    (st.active = true →
      grProfileStart st wall cpu =
        .error { kind := 2, message := grAlreadyStartedMsg }) ∧
      (st.active = false →
        grProfileStart st wall cpu =
          .ok { active := true, startWall := wall, startCpu := cpu,
                lastCpu := cpu, lastWall := wall,
                cpuWeights := [], wallWeights := [] }) := by
  refine ⟨?_, ?_⟩
  · intro h
    simp [grProfileStart, h]
  · intro h
    simp [grProfileStart, h]

def grProfileRecord (st : GrProfileStateM) (skip : Int)
    (cpuNow wallNow : Int) (runtime : Int → Except GrError Unit) :
    Except GrError GrProfileStateM :=
  if st.active = false then
    .error { kind := 10, message := grNotActiveMsg }
  else
    let effectiveSkip := if skip < 0 then 0 else skip
    match runtime effectiveSkip with
    | .error e => .error e
    | .ok _ =>
        let cw := if cpuNow - st.lastCpu < 0 then 0 else cpuNow - st.lastCpu
        let ww := if wallNow - st.lastWall <= 0 then 1 else wallNow - st.lastWall
        .ok { st with
              lastCpu := cpuNow, lastWall := wallNow,
              cpuWeights := st.cpuWeights ++ [cw],
              wallWeights := st.wallWeights ++ [ww] }

theorem goruntimeProfileRecord_laws (st : GrProfileStateM) (skip cpuNow wallNow : Int)
    (runtime : Int → Except GrError Unit) (e : GrError) (u : Unit) :
    let effSkip := if skip < 0 then 0 else skip
    let cw := if cpuNow - st.lastCpu < 0 then 0 else cpuNow - st.lastCpu
    let ww := if wallNow - st.lastWall <= 0 then 1 else wallNow - st.lastWall
    (st.active = false →
      grProfileRecord st skip cpuNow wallNow runtime =
        .error { kind := 10, message := grNotActiveMsg }) ∧
      (st.active = true → runtime effSkip = .error e →
        grProfileRecord st skip cpuNow wallNow runtime = .error e) ∧
      (st.active = true → runtime effSkip = .ok u →
        grProfileRecord st skip cpuNow wallNow runtime =
          .ok { st with
                lastCpu := cpuNow, lastWall := wallNow,
                cpuWeights := st.cpuWeights ++ [cw],
                wallWeights := st.wallWeights ++ [ww] } ∧
        0 ≤ cw ∧ 1 ≤ ww ∧
        (st.cpuWeights ++ [cw]).length = st.cpuWeights.length + 1 ∧
        (st.wallWeights ++ [ww]).length = st.wallWeights.length + 1) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [grProfileRecord, h]
  · intro h hr
    unfold grProfileRecord
    rw [ite_eq_right (by simp [h])]
    simp only [hr]
  · intro h hr
    have hcw : 0 ≤ (if cpuNow - st.lastCpu < 0 then (0 : Int) else cpuNow - st.lastCpu) := by
      by_cases hlt : cpuNow - st.lastCpu < 0
      · rw [ite_eq_left hlt]
        decide
      · rw [ite_eq_right hlt]
        omega
    have hww : 1 ≤ (if wallNow - st.lastWall <= 0 then (1 : Int) else wallNow - st.lastWall) := by
      by_cases hle : wallNow - st.lastWall <= 0
      · rw [ite_eq_left hle]
        decide
      · rw [ite_eq_right hle]
        omega
    refine ⟨?_, hcw, hww, ?_, ?_⟩
    · unfold grProfileRecord
      rw [ite_eq_right (by simp [h])]
      simp [hr]
    · simp
    · simp

end GoRuntimeMoreB

/-! ## `exec_ext.x` - read-all accumulation and command-context guard -/

namespace ExecExtMoreB

abbrev Str := List Nat

structure ExecErr where
  kind : Nat
  message : Str
deriving DecidableEq

inductive ExecReadChunk where
  | chunk (data : List Nat)
  | fail (err : ExecErr)
deriving DecidableEq

def execReadAllAux : List ExecReadChunk → List Nat → Except ExecErr (List Nat)
  | [], acc => .ok acc
  | ExecReadChunk.chunk d :: rest, acc =>
      if d = [] then .ok acc else execReadAllAux rest (acc ++ d)
  | ExecReadChunk.fail e :: _, _ => .error e

theorem execReadAll_accumulates (chunks : List (List Nat)) (acc : List Nat)
    (h : ∀ d ∈ chunks, d ≠ []) :
    execReadAllAux (chunks.map ExecReadChunk.chunk ++ [ExecReadChunk.chunk []]) acc =
      .ok (acc ++ chunks.flatten) := by
  induction chunks generalizing acc with
  | nil => simp [execReadAllAux]
  | cons d ds ih =>
      have hd : d ≠ [] := h d (by simp)
      have hds : ∀ x ∈ ds, x ≠ [] := fun x hx => h x (by simp [hx])
      have hstep : execReadAllAux
          (ExecReadChunk.chunk d ::
            (ds.map ExecReadChunk.chunk ++ [ExecReadChunk.chunk []])) acc =
          execReadAllAux (ds.map ExecReadChunk.chunk ++ [ExecReadChunk.chunk []])
            (acc ++ d) := by
        have hunfold : execReadAllAux
            (ExecReadChunk.chunk d ::
              (ds.map ExecReadChunk.chunk ++ [ExecReadChunk.chunk []])) acc =
            (if d = [] then .ok acc
             else execReadAllAux
               (ds.map ExecReadChunk.chunk ++ [ExecReadChunk.chunk []])
               (acc ++ d)) := rfl
        rw [hunfold, ite_eq_right hd]
      simp only [List.map_cons, List.cons_append]
      rw [hstep, ih (acc ++ d) hds]
      simp [List.flatten_cons, List.append_assoc]

theorem execReadAll_fail_propagates (a : List Nat) (e : ExecErr)
    (rest : List ExecReadChunk) (acc : List Nat) :
    (a ≠ [] →
      execReadAllAux (ExecReadChunk.chunk a :: ExecReadChunk.fail e :: rest) acc =
        .error e) ∧
      (a = [] →
        execReadAllAux (ExecReadChunk.chunk a :: ExecReadChunk.fail e :: rest) acc =
          .ok acc) := by
  constructor
  · intro ha
    simp [execReadAllAux, ha]
  · intro ha
    simp [execReadAllAux, ha]

def execCommandContext (ctxErr : Option ExecErr) (start : Except ExecErr Nat) :
    Except ExecErr (Nat × Bool) :=
  match ctxErr with
  | some e => .error e
  | none =>
      match start with
      | .error e => .error e
      | .ok cmd => .ok (cmd, true)

theorem execCommandContext_laws (ctxErr : Option ExecErr)
    (start : Except ExecErr Nat) (e : ExecErr) (h : Nat) :
    (ctxErr = some e → execCommandContext ctxErr start = .error e) ∧
      (ctxErr = none → start = .error e →
        execCommandContext ctxErr start = .error e) ∧
      (ctxErr = none → start = .ok h →
        execCommandContext ctxErr start = .ok (h, true)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro he; simp [execCommandContext, he]
  · intro hc hs; simp [execCommandContext, hc, hs]
  · intro hc hs; simp [execCommandContext, hc, hs]

end ExecExtMoreB

/-! ## `gowinffi.x` - read helper guards and callback status/arity -/

namespace GoWinFfiMoreB

abbrev Str := List Nat

def ffiReadCstr (ptr : Int) (runtime : Int → Str) : Str :=
  if ptr = 0 then [] else runtime ptr

def ffiReadUtf16 (ptr units : Int) (decode : Int → Int → Except Str Str) : Str :=
  if ptr = 0 ∨ units ≤ 0 then []
  else
    match decode ptr units with
    | .ok s => s
    | .error _ => []

def ffiReadUtf8 (ptr maxLen : Int) (runtime : Int → Int → Nat × Str) : Str :=
  if ptr = 0 then []
  else
    let r := runtime ptr maxLen
    if r.1 = 0 then r.2 else []

theorem gowinffiRead_guards_laws
    (cstrRuntime : Int → Str) (utf16Decode : Int → Int → Except Str Str)
    (utf8Runtime : Int → Int → Nat × Str)
    (ptr units maxLen : Int) (payload decoded err : Str) (status : Nat) :
    ffiReadCstr 0 cstrRuntime = [] ∧
      (ptr ≠ 0 → ffiReadCstr ptr cstrRuntime = cstrRuntime ptr) ∧
      (ptr = 0 ∨ units ≤ 0 → ffiReadUtf16 ptr units utf16Decode = []) ∧
      (¬ (ptr = 0 ∨ units ≤ 0) → utf16Decode ptr units = .ok decoded →
        ffiReadUtf16 ptr units utf16Decode = decoded) ∧
      (¬ (ptr = 0 ∨ units ≤ 0) → utf16Decode ptr units = .error err →
        ffiReadUtf16 ptr units utf16Decode = []) ∧
      (ptr = 0 → ffiReadUtf8 ptr maxLen utf8Runtime = []) ∧
      (ptr ≠ 0 → utf8Runtime ptr maxLen = (0, payload) →
        ffiReadUtf8 ptr maxLen utf8Runtime = payload) ∧
      (ptr ≠ 0 → status ≠ 0 → utf8Runtime ptr maxLen = (status, payload) →
        ffiReadUtf8 ptr maxLen utf8Runtime = []) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · unfold ffiReadCstr; rw [ite_eq_left rfl]
  · intro hp; unfold ffiReadCstr; rw [ite_eq_right hp]
  · intro h; unfold ffiReadUtf16; rw [ite_eq_left h]
  · intro h hd
    unfold ffiReadUtf16
    rw [ite_eq_right h]
    simp [hd]
  · intro h hd
    unfold ffiReadUtf16
    rw [ite_eq_right h]
    simp [hd]
  · intro hp; unfold ffiReadUtf8; rw [ite_eq_left hp]
  · intro hp hr
    unfold ffiReadUtf8
    rw [ite_eq_right hp]
    simp [hr]
  · intro hp hs hr
    unfold ffiReadUtf8
    rw [ite_eq_right hp]
    rw [hr]
    simp [hs]

def ffiCallbackStatus (status payload : Nat)
    (mkErr : Nat → Nat → Str) : Except Str Nat :=
  if status = 0 then .ok payload else .error (mkErr status payload)

def ffiNewCallback (arityFn : Nat → Nat → Except Str Nat) (f : Nat) :
    Except Str Nat :=
  arityFn f 4

def ffiNewCallbackCdecl (arityFn : Nat → Nat → Except Str Nat) (f : Nat) :
    Except Str Nat :=
  arityFn f 4

theorem gowinffiCallback_laws (status payload : Nat)
    (mkErr : Nat → Nat → Str) (f : Nat)
    (arityFn : Nat → Nat → Except Str Nat) :
    ffiCallbackStatus 0 payload mkErr = .ok payload ∧
      (status ≠ 0 → ffiCallbackStatus status payload mkErr = .error (mkErr status payload)) ∧
      ffiNewCallback arityFn f = arityFn f 4 ∧
      ffiNewCallbackCdecl arityFn f = arityFn f 4 := by
  refine ⟨?_, ?_, rfl, rfl⟩
  · unfold ffiCallbackStatus; rw [ite_eq_left rfl]
  · intro hs
    unfold ffiCallbackStatus
    rw [ite_eq_right hs]

end GoWinFfiMoreB

/-! ## `gosyswin.x` - startup-info gate and environment block parse -/

namespace GoSysWinMoreB

abbrev Str := List Nat

def gsStartupInfoResult (r1 errno : Nat) (info : List Nat) :
    Except Nat (List Nat) :=
  if r1 = 0 ∧ errno ≠ 0 then .error errno else .ok info

theorem gosyswinStartupInfoResult_laws (r1 errno : Nat) (info : List Nat) :
    (r1 = 0 → errno ≠ 0 →
      gsStartupInfoResult r1 errno info = .error errno) ∧
      (r1 = 0 → errno = 0 →
        gsStartupInfoResult r1 errno info = .ok info) ∧
      (r1 ≠ 0 → gsStartupInfoResult r1 errno info = .ok info) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h1 h2
    unfold gsStartupInfoResult
    rw [ite_eq_left ⟨h1, h2⟩]
  · intro h1 h2
    unfold gsStartupInfoResult
    rw [ite_eq_right (by simp [h1, h2])]
  · intro h1
    unfold gsStartupInfoResult
    rw [ite_eq_right (by simp [h1])]

def gsEnvParse : List Str → List Str
  | [] => []
  | s :: rest => if s = [] then [] else s :: gsEnvParse rest

def gsEnvOffset : List Str → Nat
  | [] => 0
  | s :: rest => if s = [] then 0 else (s.length + 1) * 2 + gsEnvOffset rest

def gsSum : List Nat → Nat
  | [] => 0
  | x :: xs => x + gsSum xs

def gsEnvTotal (es : List Str) : Nat :=
  gsSum (es.map (fun s => (s.length + 1) * 2))

theorem gosyswinEnvParse_laws (es : List Str)
    (h : ∀ s ∈ es, s ≠ []) :
    gsEnvParse (es ++ [[]]) = es ∧
      gsEnvOffset (es ++ [[]]) = gsEnvTotal es := by
  induction es with
  | nil => simp [gsEnvParse, gsEnvOffset, gsEnvTotal, gsSum]
  | cons s ss ih =>
      have hs : s ≠ [] := h s (by simp)
      have hss : ∀ x ∈ ss, x ≠ [] := fun x hx => h x (by simp [hx])
      rcases ih hss with ⟨ihp, iho⟩
      constructor
      · simp [gsEnvParse, hs, ihp]
      · simp [gsEnvOffset, hs, iho, gsEnvTotal, gsSum, List.map_cons]

def gsEnvBlockResult (block errno : Nat) (entries : List Str) :
    Except Nat (List Str) :=
  if block = 0 then .error (if errno = 0 then 1 else errno) else .ok entries

theorem gosyswinEnvBlock_gating_laws (block errno : Nat) (entries : List Str) :
    (block = 0 → errno = 0 →
      gsEnvBlockResult block errno entries = .error 1) ∧
      (block = 0 → errno ≠ 0 →
        gsEnvBlockResult block errno entries = .error errno) ∧
      (block ≠ 0 → gsEnvBlockResult block errno entries = .ok entries) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hb he
    unfold gsEnvBlockResult
    rw [ite_eq_left hb]
    simp [he]
  · intro hb he
    unfold gsEnvBlockResult
    rw [ite_eq_left hb]
    simp [he]
  · intro hb
    unfold gsEnvBlockResult
    rw [ite_eq_right hb]

end GoSysWinMoreB

/-! ## `gosyswin2.x` - registry query copy/grow and gating -/

namespace GoSysWin2MoreB

abbrev Str := List Nat

def gs2RegCapacityLimit : Nat := 67108864

def gs2ClampCopyLen (actual capacity : Nat) : Nat :=
  if actual > capacity then capacity else actual

def gs2GrowCapacity (capacity needed : Nat) : Nat :=
  if needed > capacity ∧ needed ≤ gs2RegCapacityLimit then needed
  else capacity

def gs2FinalErr (errCode : Nat) : Nat :=
  if errCode = 0 then 2 else errCode

theorem gosyswin2RegQueryCopy_laws (actual capacity needed : Nat)
    (hcap : capacity ≤ gs2RegCapacityLimit) :
    gs2ClampCopyLen actual capacity ≤ capacity ∧
      (actual ≤ capacity → gs2ClampCopyLen actual capacity = actual) ∧
      (capacity < actual → gs2ClampCopyLen actual capacity = capacity) ∧
      capacity ≤ gs2GrowCapacity capacity needed ∧
      gs2GrowCapacity capacity needed ≤ gs2RegCapacityLimit ∧
      (needed > capacity ∧ needed ≤ gs2RegCapacityLimit →
        gs2GrowCapacity capacity needed = needed) ∧
      (¬ (needed > capacity ∧ needed ≤ gs2RegCapacityLimit) →
        gs2GrowCapacity capacity needed = capacity) ∧
      (gs2GrowCapacity capacity needed = capacity ∨
        gs2GrowCapacity capacity needed = needed) := by
  unfold gs2ClampCopyLen gs2GrowCapacity
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · by_cases h : actual > capacity
    · rw [ite_eq_left h]
      exact Nat.le_refl capacity
    · rw [ite_eq_right h]
      omega
  · intro hle
    have hfalse : ¬ actual > capacity := by omega
    rw [ite_eq_right hfalse]
  · intro hgt
    rw [ite_eq_left hgt]
  · by_cases hc : needed > capacity ∧ needed ≤ gs2RegCapacityLimit
    · rw [ite_eq_left hc]
      exact Nat.le_of_lt hc.1
    · rw [ite_eq_right hc]
      exact Nat.le_refl capacity
  · by_cases hc : needed > capacity ∧ needed ≤ gs2RegCapacityLimit
    · rw [ite_eq_left hc]
      exact hc.2
    · rw [ite_eq_right hc]
      exact hcap
  · intro hc
    rw [ite_eq_left hc]
  · intro hc
    rw [ite_eq_right hc]
  · by_cases hc : needed > capacity ∧ needed ≤ gs2RegCapacityLimit
    · rw [ite_eq_left hc]
      exact Or.inr rfl
    · rw [ite_eq_right hc]
      exact Or.inl rfl

def gs2RegQueryGate (firstRc cap : Nat) : Except Nat Unit :=
  if firstRc ≠ 0 ∧ firstRc ≠ 234 then .error firstRc
  else if cap > gs2RegCapacityLimit then .error 87
  else .ok ()

theorem gosyswin2RegQueryGate_laws (firstRc cap : Nat) :
    (firstRc ≠ 0 → firstRc ≠ 234 →
      gs2RegQueryGate firstRc cap = .error firstRc) ∧
      ((firstRc = 0 ∨ firstRc = 234) → cap > gs2RegCapacityLimit →
        gs2RegQueryGate firstRc cap = .error 87) ∧
      ((firstRc = 0 ∨ firstRc = 234) → cap ≤ gs2RegCapacityLimit →
        gs2RegQueryGate firstRc cap = .ok ()) ∧
      gs2FinalErr 0 = 2 ∧
      (∀ e : Nat, e ≠ 0 → gs2FinalErr e = e ∧ 1 ≤ gs2FinalErr e) ∧
      1 ≤ gs2FinalErr 0 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h1 h2
    unfold gs2RegQueryGate
    rw [ite_eq_left ⟨h1, h2⟩]
  · intro hfirst hcap
    rcases hfirst with h0 | h234
    · subst h0
      unfold gs2RegQueryGate
      have hn1 : ¬ ((0 : Nat) ≠ 0 ∧ (0 : Nat) ≠ 234) := by simp
      rw [ite_eq_right hn1]
      unfold gs2RegCapacityLimit at hcap ⊢
      rw [ite_eq_left hcap]
    · subst h234
      unfold gs2RegQueryGate
      have hn1 : ¬ ((234 : Nat) ≠ 0 ∧ (234 : Nat) ≠ 234) := by simp
      rw [ite_eq_right hn1]
      unfold gs2RegCapacityLimit at hcap ⊢
      rw [ite_eq_left hcap]
  · intro hfirst hcap
    rcases hfirst with h0 | h234
    · subst h0
      unfold gs2RegQueryGate
      have hn1 : ¬ ((0 : Nat) ≠ 0 ∧ (0 : Nat) ≠ 234) := by simp
      rw [ite_eq_right hn1]
      unfold gs2RegCapacityLimit at hcap ⊢
      have hnot : ¬ (cap > 67108864) := by omega
      rw [ite_eq_right hnot]
    · subst h234
      unfold gs2RegQueryGate
      have hn1 : ¬ ((234 : Nat) ≠ 0 ∧ (234 : Nat) ≠ 234) := by simp
      rw [ite_eq_right hn1]
      unfold gs2RegCapacityLimit at hcap ⊢
      have hnot : ¬ (cap > 67108864) := by omega
      rw [ite_eq_right hnot]
  · unfold gs2FinalErr; rw [ite_eq_left rfl]
  · intro e he
    unfold gs2FinalErr
    rw [ite_eq_right he]
    exact ⟨rfl, by omega⟩
  · unfold gs2FinalErr; rw [ite_eq_left rfl]; omega

end GoSysWin2MoreB

end XDesign.Stdlib.SystemMoreB
