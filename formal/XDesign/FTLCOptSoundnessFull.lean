/-
  XDesign.FTLCOptSoundnessFull
  -----------------------------
  Round 4 formal alignment of the X IR optimization pipeline with the real
  stage0 (`compiler/lib/ir/xir_opt.ml`) and stage1 (`stage1_opt.x`) passes.

  The model covers all nine production passes:

    1. nop_elim
    2. unreachable_elim
    3. fallthrough_jump
    4. local_const_fold
    5. simplify_branches
    6. dead_pure (backward liveness DCE)
    7. copy_prop
    8. cse
    9. licm (with loop-invariance and no-heap-write preconditions)

  It also formalises the `where` generic constraint solver of
  `compiler/lib/lower.ml` / `interface_check.ml` (type parameter binding,
  bound satisfaction, substitution, and the seven call-site families).

  Only Lean core Init is used.  No sorry, admit, custom axiom or native_decide.
-/

import XDesign.FTLCPipelineSoundness

namespace XDesign.FTLCFull

open Classical

/-! ## Values, environments, memory and states -/

abbrev Val := Int
abbrev Env := Nat → Int
abbrev Mem := Nat → Int

def setEnv (e : Env) (x : Nat) (v : Int) : Env :=
  fun y => if y = x then v else e y

@[simp] theorem setEnv_same (e : Env) (x : Nat) (v : Int) :
    setEnv e x v x = v := by
  simp [setEnv]

theorem setEnv_other {e : Env} {x y : Nat} {v : Int} (h : y ≠ x) :
    setEnv e x v y = e y := by
  simp [setEnv, h]

theorem setEnv_idem (e : Env) (x : Nat) (v : Int) :
    setEnv (setEnv e x v) x v = setEnv e x v := by
  funext y
  by_cases h : y = x <;> simp [setEnv, h]

theorem setEnv_swap {e : Env} {x y : Nat} {v w : Int} (h : x ≠ y) :
    setEnv (setEnv e x v) y w = setEnv (setEnv e y w) x v := by
  funext z
  by_cases hz1 : z = x
  · subst hz1
    simp [setEnv, h]
  · by_cases hz2 : z = y
    · subst hz2
      simp [setEnv, hz1, h]
    · simp [setEnv, hz1, hz2]

set_option linter.unusedVariables false

structure State where
  env : Env
  mem : Mem
  trace : List Int

def State.setMem (st : State) (a : Nat) (v : Int) : State :=
  { st with mem := fun y => if y = a then v else st.mem y }

@[simp] theorem State.setMem_same (st : State) (a : Nat) (v : Int) :
    (st.setMem a v).mem a = v := by
  simp [State.setMem]

theorem State.setMem_other {st : State} {a b : Nat} {v : Int} (h : b ≠ a) :
    (st.setMem a v).mem b = st.mem b := by
  simp [State.setMem, h]

/-! ## Instruction set of the optimised IR -/

inductive UOp where
  | neg
  | inv
  | notb
  deriving DecidableEq, Repr

def UOp.eval : UOp → Int → Int
  | .neg, v => -v
  | .inv, v => -v - 1
  | .notb, v => if v = 0 then 1 else 0

inductive BinOp where
  | add
  | sub
  | mul
  | band
  | bor
  | bxor
  | eq
  | ne
  | lt
  | le
  | gt
  | ge
  deriving DecidableEq, Repr

def BinOp.eval : BinOp → Int → Int → Int
  | .add, a, b => a + b
  | .sub, a, b => a - b
  | .mul, a, b => a * b
  | .band, a, b => Int.ofNat (Nat.land a.toNat b.toNat)
  | .bor, a, b => Int.ofNat (Nat.lor a.toNat b.toNat)
  | .bxor, a, b => Int.ofNat (Nat.xor a.toNat b.toNat)
  | .eq, a, b => if a = b then 1 else 0
  | .ne, a, b => if a ≠ b then 1 else 0
  | .lt, a, b => if a < b then 1 else 0
  | .le, a, b => if a ≤ b then 1 else 0
  | .gt, a, b => if a > b then 1 else 0
  | .ge, a, b => if a ≥ b then 1 else 0

inductive RInstr where
  | nop
  | const (d : Nat) (v : Int)
  | move (d s : Nat)
  | unary (d : Nat) (op : UOp) (a : Nat)
  | binary (d : Nat) (op : BinOp) (a b : Nat)
  | length (d : Nat) (o : Nat)
  | store (o : Nat) (v : Nat)
  | call (d : Nat) (f : Nat) (args : List Nat)
  | emit (v : Nat)
  deriving DecidableEq, Repr

def RInstr.uses : RInstr → List Nat
  | .nop => []
  | .const _ _ => []
  | .move _ s => [s]
  | .unary _ _ a => [a]
  | .binary _ _ a b => [a, b]
  | .length _ o => [o]
  | .store _ v => [v]
  | .call _ f args => f :: args
  | .emit v => [v]

def RInstr.def? : RInstr → Option Nat
  | .nop => none
  | .const d _ => some d
  | .move d _ => some d
  | .unary d _ _ => some d
  | .binary d _ _ _ => some d
  | .length d _ => some d
  | .store _ _ => none
  | .call d _ _ => some d
  | .emit _ => none

def RInstr.defs (i : RInstr) : List Nat :=
  match i.def? with
  | some d => [d]
  | none => []

def RInstr.isPureDef : RInstr → Bool
  | .const _ _ => true
  | .move _ _ => true
  | .unary _ _ _ => true
  | .binary _ _ _ _ => true
  | .length _ _ => true
  | _ => false

def RInstr.isHeapWrite : RInstr → Bool
  | .store _ _ => true
  | .call _ _ _ => true
  | _ => false

def RInstr.isHoistPure : RInstr → Bool
  | .const _ _ => true
  | .move _ _ => true
  | .unary _ _ _ => true
  | .binary _ _ _ _ => true
  | .length _ _ => true
  | _ => false

def RInstr.run (st : State) : RInstr → State
  | .nop => st
  | .const d v => { st with env := setEnv st.env d v }
  | .move d s => { st with env := setEnv st.env d (st.env s) }
  | .unary d op a => { st with env := setEnv st.env d (op.eval (st.env a)) }
  | .binary d op a b =>
      { st with env := setEnv st.env d (op.eval (st.env a) (st.env b)) }
  | .length d o => { st with env := setEnv st.env d (st.mem (st.env o).toNat) }
  | .store o v => st.setMem o (st.env v)
  | .call d f args =>
      let r := args.foldl (fun acc s => acc + st.env s) (st.env f)
      { st with env := setEnv st.env d r }
  | .emit v => { st with trace := st.trace ++ [st.env v] }

def execR (st : State) : List RInstr → State
  | [] => st
  | i :: rest => execR (i.run st) rest

theorem execR_append (st : State) (xs ys : List RInstr) :
    execR st (xs ++ ys) = execR (execR st xs) ys := by
  induction xs generalizing st with
  | nil => rfl
  | cons x rest ih =>
      simp only [List.cons_append, execR]
      exact ih (x.run st)

theorem execR_one (st : State) (i : RInstr) :
    execR st [i] = i.run st := rfl

def usesOf (xs : List RInstr) : List Nat := xs.flatMap RInstr.uses
def defsOf (xs : List RInstr) : List Nat := xs.flatMap RInstr.defs

theorem mem_usesOf {x : Nat} {xs : List RInstr} :
    x ∈ usesOf xs ↔ ∃ i ∈ xs, x ∈ i.uses := by
  simp [usesOf]

theorem mem_defsOf {x : Nat} {xs : List RInstr} :
    x ∈ defsOf xs ↔ ∃ i ∈ xs, x ∈ i.defs := by
  simp [defsOf]

theorem mem_usesOf_cons_head {i : RInstr} {rest : List RInstr} {x : Nat}
    (h : x ∈ i.uses) : x ∈ usesOf (i :: rest) := by
  apply mem_usesOf.mpr
  exact ⟨i, by simp, h⟩

theorem mem_usesOf_cons_tail {i : RInstr} {rest : List RInstr} {x : Nat}
    (h : x ∈ usesOf rest) : x ∈ usesOf (i :: rest) := by
  rcases mem_usesOf.mp h with ⟨j, hj, hxj⟩
  apply mem_usesOf.mpr
  exact ⟨j, List.mem_cons_of_mem i hj, hxj⟩

def countDef : List RInstr → Nat → Nat
  | [], _ => 0
  | i :: rest, d =>
      (if i.def? = some d then 1 else 0) + countDef rest d

theorem countDef_pos_of_mem {xs : List RInstr} {i : RInstr} {d : Nat}
    (hi : i ∈ xs) (hdef : i.def? = some d) : 0 < countDef xs d := by
  induction xs with
  | nil => simp at hi
  | cons x rest ih =>
      simp only [countDef]
      rcases List.mem_cons.mp hi with rfl | hrest
      · have h1 : (if i.def? = some d then 1 else 0) = 1 := by simp [hdef]
        rw [h1]
        omega
      · have hpos := ih hrest
        omega

theorem countDef_append (xs ys : List RInstr) (d : Nat) :
    countDef (xs ++ ys) d = countDef xs d + countDef ys d := by
  induction xs with
  | nil => simp [countDef]
  | cons x rest ih =>
      simp only [List.cons_append, countDef, ih]
      omega

theorem countDef_nil (d : Nat) : countDef [] d = 0 := rfl

/-! ## Operators used by the `where` solver are kept in a separate section below -/

/-! ## Block CFG programs and operational semantics -/

inductive RTerm where
  | jump (l : Nat)
  | branch (c : Nat) (t f : Nat)
  | ret (v : Nat)
  | fallthrough
  | halt
  deriving DecidableEq, Repr

def RTerm.uses : RTerm → List Nat
  | .jump _ => []
  | .branch c _ _ => [c]
  | .ret v => [v]
  | .fallthrough => []
  | .halt => []

inductive ROutcome where
  | ret (v : Int)
  | goto (l : Nat)
  | stop
  deriving DecidableEq, Repr

def RTerm.outcome (next : Option Nat) (env : Env) : RTerm → ROutcome
  | .jump l => .goto l
  | .branch c t f => .goto (if env c ≠ 0 then t else f)
  | .ret v => .ret (env v)
  | .fallthrough =>
      match next with
      | some l => .goto l
      | none => .stop
  | .halt => .stop

structure RBlock where
  label : Nat
  instrs : List RInstr
  term : RTerm
  deriving DecidableEq, Repr

structure RProgram where
  blocks : List RBlock
  entry : Nat
  deriving DecidableEq, Repr

def rFindBlock? : List RBlock → Nat → Option RBlock
  | [], _ => none
  | b :: bs, l => if b.label = l then some b else rFindBlock? bs l

def rNextAfter? : List RBlock → Nat → Option RBlock
  | [], _ => none
  | [_], _ => none
  | b :: c :: rest, l =>
      if b.label = l then some c else rNextAfter? (c :: rest) l

def rNextLabelAfter (bs : List RBlock) (l : Nat) : Option Nat :=
  (rNextAfter? bs l).map RBlock.label

def rSuccLabels (p : RProgram) (b : RBlock) : List Nat :=
  match b.term with
  | .jump l => [l]
  | .branch _ t f => [t, f]
  | .ret _ => []
  | .fallthrough =>
      match rNextAfter? p.blocks b.label with
      | some c => [c.label]
      | none => []
  | .halt => []

def RLabelsUnique (p : RProgram) : Prop :=
  (p.blocks.map RBlock.label).Nodup

theorem rFindBlock?_label {bs : List RBlock} {l : Nat} {b : RBlock}
    (h : rFindBlock? bs l = some b) : b.label = l := by
  induction bs with
  | nil => simp [rFindBlock?] at h
  | cons x xs ih =>
      simp only [rFindBlock?] at h
      split at h
      · injection h with hb; subst hb; assumption
      · exact ih h

theorem rFindBlock?_mem {bs : List RBlock} {l : Nat} {b : RBlock}
    (h : rFindBlock? bs l = some b) : b ∈ bs := by
  induction bs with
  | nil => simp [rFindBlock?] at h
  | cons x xs ih =>
      simp only [rFindBlock?] at h
      split at h
      · injection h with hb; subst hb; simp
      · exact List.mem_cons_of_mem x (ih h)

theorem rFindBlock?_eq_some_of_mem_nodup {bs : List RBlock} {b : RBlock}
    (hn : (bs.map RBlock.label).Nodup) (hm : b ∈ bs) :
    rFindBlock? bs b.label = some b := by
  induction bs with
  | nil => simp at hm
  | cons x xs ih =>
      have hnd : x.label ∉ xs.map RBlock.label ∧ (xs.map RBlock.label).Nodup := by
        simpa using hn
      rw [rFindBlock?]
      by_cases hx : x.label = b.label
      · have hxb : x = b := by
          cases hm with
          | head => rfl
          | tail _ hmem =>
              exfalso
              apply hnd.1
              have hbmap : b.label ∈ xs.map RBlock.label := List.mem_map_of_mem hmem
              simpa [hx] using hbmap
        subst hxb
        simp
      · have hmem : b ∈ xs := by
          cases hm with
          | head => exact False.elim (hx rfl)
          | tail _ hmem => exact hmem
        have hfind := ih hnd.2 hmem
        simp [hx, hfind]

mutual
  def rRunStep (fuel : Nat) (p : RProgram) (st : State) (o : ROutcome) :
      Option (List Int × Int) :=
    match o with
    | .ret v => some (st.trace, v)
    | .stop => none
    | .goto l =>
        match fuel with
        | 0 => none
        | n + 1 =>
            match rFindBlock? p.blocks l with
            | some nb => rRunFuel n p st nb
            | none => none

  def rRunFuel (fuel : Nat) (p : RProgram) (st : State) (b : RBlock) :
      Option (List Int × Int) :=
    let st' := execR st b.instrs
    rRunStep fuel p st'
      (b.term.outcome (rNextLabelAfter p.blocks b.label) st'.env)
end

def rRun (p : RProgram) (fuel : Nat) (st : State) : Option (List Int × Int) :=
  match rFindBlock? p.blocks p.entry with
  | some b => rRunFuel fuel p st b
  | none => none

/-! ## Generic block-map simulation -/

theorem rFindBlock?_map_of_label {g : RBlock → RBlock} {bs : List RBlock}
    (hg : ∀ b, (g b).label = b.label) (l : Nat) :
    rFindBlock? (bs.map g) l = (rFindBlock? bs l).map g := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      simp only [List.map, rFindBlock?]
      rw [hg b]
      by_cases h : b.label = l
      · simp [h]
      · simp [h, ih]

theorem rNextLabelAfter_map_of_label {g : RBlock → RBlock} {bs : List RBlock}
    (hg : ∀ b, (g b).label = b.label) (l : Nat) :
    rNextLabelAfter (bs.map g) l = rNextLabelAfter bs l := by
  induction bs generalizing l with
  | nil => rfl
  | cons b rest ih =>
      cases rest with
      | nil => simp [rNextLabelAfter, rNextAfter?]
      | cons c tail =>
          simp only [rNextLabelAfter, List.map, rNextAfter?]
          rw [hg b]
          by_cases h : b.label = l
          · simp [h, hg c]
          · simp only [h, ↓reduceIte]
            simpa [rNextLabelAfter, List.map] using ih l

theorem rRunFuel_map_g (fuel : Nat) (p q : RProgram) (g : RBlock → RBlock)
    (hblocks : q.blocks = p.blocks.map g)
    (hg : ∀ b, (g b).label = b.label)
    (hinstr : ∀ b st, execR st (g b).instrs = execR st b.instrs)
    (hterm : ∀ b st,
      (g b).term.outcome (rNextLabelAfter p.blocks b.label) (execR st b.instrs).env =
        b.term.outcome (rNextLabelAfter p.blocks b.label) (execR st b.instrs).env)
    (st : State) (b : RBlock)
    (hb : rFindBlock? p.blocks b.label = some b) :
    rRunFuel fuel q st (g b) = rRunFuel fuel p st b := by
  have hnaAll : ∀ b, rNextLabelAfter q.blocks (g b).label =
      rNextLabelAfter p.blocks b.label := by
    intro b
    rw [hblocks, hg]
    exact rNextLabelAfter_map_of_label hg b.label
  have hfind : ∀ l, rFindBlock? q.blocks l = (rFindBlock? p.blocks l).map g := by
    intro l
    rw [hblocks]
    exact rFindBlock?_map_of_label hg l
  induction fuel generalizing b st with
  | zero =>
      unfold rRunFuel
      dsimp only
      rw [hinstr b st, hnaAll b]
      have hst : execR st (g b).instrs = execR st b.instrs := hinstr b st
      rw [hterm b st]
      generalize b.term.outcome (rNextLabelAfter p.blocks b.label)
          (execR st b.instrs).env = o
      cases o with
      | ret v => simp [rRunStep, hst]
      | stop => simp [rRunStep, hst]
      | goto l => simp [rRunStep, hst]
  | succ n ih =>
      unfold rRunFuel
      dsimp only
      rw [hinstr b st, hnaAll b]
      have hst : execR st (g b).instrs = execR st b.instrs := hinstr b st
      rw [hterm b st]
      generalize ho : b.term.outcome (rNextLabelAfter p.blocks b.label)
          (execR st b.instrs).env = o
      cases o with
      | ret v => simp [rRunStep, hst]
      | stop => simp [rRunStep, hst]
      | goto l =>
          simp only [rRunStep, hst]
          cases hfl : rFindBlock? p.blocks l with
          | none =>
              have hq : rFindBlock? q.blocks l = none := by
                rw [hfind l]; simp [hfl]
              simp [hq, hfl]
          | some nb =>
              have hq : rFindBlock? q.blocks l = some (g nb) := by
                rw [hfind l]; simp [hfl]
              have hnb : nb.label = l := rFindBlock?_label hfl
              have hnb_self : rFindBlock? p.blocks nb.label = some nb := by
                rw [hnb]; exact hfl
              rw [hq]
              simp only [Option.some.injEq]
              exact ih (execR st b.instrs) nb hnb_self

structure RWellFormed (p : RProgram) : Prop where
  nodup : RLabelsUnique p
  entry : ∃ b ∈ p.blocks, b.label = p.entry
  targets : ∀ b ∈ p.blocks, ∀ l ∈ rSuccLabels p b, ∃ c ∈ p.blocks, c.label = l

theorem rWf_entry_exists (p : RProgram) (hwf : RWellFormed p) :
    ∃ b, rFindBlock? p.blocks p.entry = some b := by
  rcases hwf.entry with ⟨b, hb, hbl⟩
  refine ⟨b, ?_⟩
  rw [← hbl]
  exact rFindBlock?_eq_some_of_mem_nodup hwf.nodup hb

/-! ## Pass 1: nop_elim -/

def isNotNop : RInstr → Bool
  | .nop => false
  | _ => true

def nopElimBlock (b : RBlock) : RBlock :=
  { b with instrs := b.instrs.filter isNotNop }

def nopElim (p : RProgram) : RProgram :=
  { p with blocks := p.blocks.map nopElimBlock }

theorem execR_filter_nop (xs : List RInstr) (st : State) :
    execR st (xs.filter isNotNop) = execR st xs := by
  induction xs generalizing st with
  | nil => rfl
  | cons i rest ih =>
      cases i with
      | nop => simp [isNotNop, List.filter, execR, RInstr.run, ih]
      | const d v => simp [isNotNop, List.filter, execR, ih]
      | move d s => simp [isNotNop, List.filter, execR, ih]
      | unary d op a => simp [isNotNop, List.filter, execR, ih]
      | binary d op a b => simp [isNotNop, List.filter, execR, ih]
      | length d o => simp [isNotNop, List.filter, execR, ih]
      | store o v => simp [isNotNop, List.filter, execR, ih]
      | call d f args => simp [isNotNop, List.filter, execR, ih]
      | emit v => simp [isNotNop, List.filter, execR, ih]

theorem nopElim_sound (p : RProgram) (fuel : Nat) (st : State) :
    rRun (nopElim p) fuel st = rRun p fuel st := by
  unfold rRun nopElim
  rw [rFindBlock?_map_of_label (g := nopElimBlock) (fun _ => rfl) p.entry]
  cases hfind : rFindBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : rFindBlock? p.blocks b.label = some b := by
        have hbl := rFindBlock?_label hfind
        rw [hbl]; exact hfind
      exact rRunFuel_map_g fuel p { blocks := p.blocks.map nopElimBlock, entry := p.entry }
        nopElimBlock rfl (fun _ => rfl)
        (fun b st => execR_filter_nop b.instrs st)
        (fun b st => rfl) st b hb

/-! ## Pass 2: fallthrough_jump -/

def fallthroughTerm (next : Option Nat) : RTerm → RTerm
  | .jump l =>
      match next with
      | some n => if l = n then .fallthrough else .jump l
      | none => .jump l
  | t => t

theorem outcome_fallthroughTerm (next : Option Nat) (env : Env) (t : RTerm) :
    (fallthroughTerm next t).outcome next env = t.outcome next env := by
  cases t with
  | jump l =>
      cases next with
      | none => simp [fallthroughTerm, RTerm.outcome]
      | some n =>
          by_cases h : l = n
          · simp [fallthroughTerm, RTerm.outcome, h]
          · simp [fallthroughTerm, RTerm.outcome, h]
  | branch c a b => rfl
  | ret e => rfl
  | fallthrough => rfl
  | halt => rfl

def fallthroughBlock (next : Option Nat) (b : RBlock) : RBlock :=
  { b with term := fallthroughTerm next b.term }

def fallthroughBlocks : List RBlock → List RBlock
  | [] => []
  | [b] => [b]
  | b :: c :: rest =>
      fallthroughBlock (some c.label) b :: fallthroughBlocks (c :: rest)

def fallthroughJump (p : RProgram) : RProgram :=
  { p with blocks := fallthroughBlocks p.blocks }

theorem rNextAfter?_cons_of_ne {b : RBlock} {rest : List RBlock} {l : Nat}
    (h : b.label ≠ l) : rNextAfter? (b :: rest) l = rNextAfter? rest l := by
  cases rest with
  | nil => simp [rNextAfter?]
  | cons c tail => simp [rNextAfter?, h]

theorem rNextLabelAfter_cons_eq_suffix {b d : RBlock} {rest : List RBlock}
    (hn : ((b :: rest).map RBlock.label).Nodup) (hd : d ∈ rest) :
    rNextLabelAfter (b :: rest) d.label = rNextLabelAfter rest d.label := by
  have hnd := List.nodup_cons.mp hn
  have hne : b.label ≠ d.label := by
    intro heq
    apply hnd.1
    rw [heq]
    exact List.mem_map_of_mem hd
  simp only [rNextLabelAfter]
  rw [rNextAfter?_cons_of_ne hne]

theorem fallthroughTerm_none (t : RTerm) : fallthroughTerm none t = t := by
  cases t <;> rfl

theorem fallthroughBlocks_eq_map (bs : List RBlock)
    (hn : (bs.map RBlock.label).Nodup) :
    fallthroughBlocks bs =
      bs.map (fun b => fallthroughBlock (rNextLabelAfter bs b.label) b) := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      have hnb : (rest.map RBlock.label).Nodup := (List.nodup_cons.mp hn).2
      cases rest with
      | nil =>
          simp [fallthroughBlocks, fallthroughBlock, rNextLabelAfter, rNextAfter?,
            fallthroughTerm_none]
      | cons c tail =>
          have hfirst : rNextLabelAfter (b :: c :: tail) b.label = some c.label := by
            simp [rNextLabelAfter, rNextAfter?]
          have htail : ∀ d ∈ c :: tail,
              fallthroughBlock (rNextLabelAfter (b :: c :: tail) d.label) d =
                fallthroughBlock (rNextLabelAfter (c :: tail) d.label) d := by
            intro d hd
            have hnext := rNextLabelAfter_cons_eq_suffix hn hd
            simp [fallthroughBlock, hnext]
          calc
            fallthroughBlocks (b :: c :: tail)
                = fallthroughBlock (some c.label) b :: fallthroughBlocks (c :: tail) := rfl
            _ = fallthroughBlock (some c.label) b ::
                  List.map (fun d => fallthroughBlock (rNextLabelAfter (c :: tail) d.label) d)
                    (c :: tail) := by rw [ih hnb]
            _ = fallthroughBlock (some c.label) b ::
                  List.map (fun d => fallthroughBlock (rNextLabelAfter (b :: c :: tail) d.label) d)
                    (c :: tail) := by rw [XDesign.FTLC.map_congr_mem htail]
            _ = List.map (fun d => fallthroughBlock (rNextLabelAfter (b :: c :: tail) d.label) d)
                  (b :: c :: tail) := by
                  simp only [List.map]
                  rw [hfirst]

theorem rFindBlock?_fallthroughJump (p : RProgram) (hn : RLabelsUnique p) (l : Nat) :
    rFindBlock? (fallthroughJump p).blocks l =
      (rFindBlock? p.blocks l).map
        (fun b => fallthroughBlock (rNextLabelAfter p.blocks b.label) b) := by
  unfold fallthroughJump
  rw [fallthroughBlocks_eq_map p.blocks hn]
  exact rFindBlock?_map_of_label
    (fun b => by simp [fallthroughBlock]) l

theorem rNextLabelAfter_fallthroughJump (p : RProgram) (hn : RLabelsUnique p) (l : Nat) :
    rNextLabelAfter (fallthroughJump p).blocks l =
      rNextLabelAfter p.blocks l := by
  unfold fallthroughJump
  rw [fallthroughBlocks_eq_map p.blocks hn]
  exact rNextLabelAfter_map_of_label
    (fun b => by simp [fallthroughBlock]) l

def fallthroughG (p : RProgram) (b : RBlock) : RBlock :=
  fallthroughBlock (rNextLabelAfter p.blocks b.label) b

theorem fallthroughJump_sound (p : RProgram) (hn : RLabelsUnique p)
    (fuel : Nat) (st : State) :
    rRun (fallthroughJump p) fuel st = rRun p fuel st := by
  unfold rRun fallthroughJump
  change (match rFindBlock? (fallthroughBlocks p.blocks) p.entry with
      | some b => rRunFuel fuel { blocks := fallthroughBlocks p.blocks, entry := p.entry } st b
      | none => none) =
    match rFindBlock? p.blocks p.entry with
    | some b => rRunFuel fuel p st b
    | none => none
  rw [fallthroughBlocks_eq_map p.blocks hn]
  let g : RBlock → RBlock := fun b => fallthroughBlock (rNextLabelAfter p.blocks b.label) b
  change (match rFindBlock? (p.blocks.map g) p.entry with
      | some b => rRunFuel fuel { blocks := p.blocks.map g, entry := p.entry } st b
      | none => none) =
    match rFindBlock? p.blocks p.entry with
    | some b => rRunFuel fuel p st b
    | none => none
  rw [rFindBlock?_map_of_label (g := g) (fun b => by simp [g, fallthroughBlock]) p.entry]
  cases hfind : rFindBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : rFindBlock? p.blocks b.label = some b := by
        have hbl := rFindBlock?_label hfind
        rw [hbl]; exact hfind
      exact rRunFuel_map_g fuel p { blocks := p.blocks.map g, entry := p.entry } g
        rfl (fun b => by simp [g, fallthroughBlock])
        (fun b st => rfl)
        (fun b st => by
          simp only [g, fallthroughBlock]
          exact outcome_fallthroughTerm (rNextLabelAfter p.blocks b.label) (execR st b.instrs).env b.term)
        st b hb

/-! ## Pass 3: unreachable_elim -/

inductive RReachable (p : RProgram) : Nat → Prop
  | entry : RReachable p p.entry
  | step {a b : Nat} : RReachable p a →
      (∃ blk, rFindBlock? p.blocks a = some blk ∧ b ∈ rSuccLabels p blk) →
      RReachable p b

noncomputable def rKeepBlock (p : RProgram) (b : RBlock) : Bool :=
  if RReachable p b.label then true else false

theorem rKeepBlock_true_iff (p : RProgram) (b : RBlock) :
    rKeepBlock p b = true ↔ RReachable p b.label := by
  unfold rKeepBlock
  by_cases h : RReachable p b.label <;> simp [h]

noncomputable def unreachableElim (p : RProgram) : RProgram :=
  { p with blocks := p.blocks.filter (rKeepBlock p) }

theorem rFindBlock?_filter_of_nodup {bs : List RBlock} {l : Nat} {b : RBlock}
    {P : RBlock → Bool}
    (hn : (bs.map RBlock.label).Nodup)
    (hf : rFindBlock? bs l = some b) (hp : P b = true) :
    rFindBlock? (bs.filter P) l = some b := by
  induction bs with
  | nil => simp [rFindBlock?] at hf
  | cons x rest ih =>
      simp only [rFindBlock?] at hf
      have hnd := List.nodup_cons.mp hn
      by_cases hx : x.label = l
      · have hxb : x = b := by
          simp only [if_pos hx] at hf
          exact Option.some.inj hf
        subst hxb
        have hpx : P x = true := hp
        rw [List.filter_cons, if_pos hpx]
        simp [rFindBlock?, hx]
      · have hf_rest : rFindBlock? rest l = some b := by
          simpa [rFindBlock?, hx] using hf
        have ih' := ih hnd.2 hf_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          simp [rFindBlock?, hx, ih']
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem rFindBlock?_filter_none {bs : List RBlock} {l : Nat} {P : RBlock → Bool}
    (hf : rFindBlock? bs l = none) :
    rFindBlock? (bs.filter P) l = none := by
  induction bs with
  | nil => rfl
  | cons x rest ih =>
      simp only [rFindBlock?] at hf ⊢
      by_cases hx : x.label = l
      · simp [hx] at hf
      · have hf_rest : rFindBlock? rest l = none := by
          simpa [rFindBlock?, hx] using hf
        have ih' := ih hf_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          simp [rFindBlock?, hx, ih']
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem rNextAfter?_cons_of_ne' {b : RBlock} {rest : List RBlock} {l : Nat}
    (h : b.label ≠ l) : rNextAfter? (b :: rest) l = rNextAfter? rest l := by
  cases rest with
  | nil => simp [rNextAfter?]
  | cons c tail => simp [rNextAfter?, h]

theorem rNextAfter?_filter_some (bs : List RBlock) (l : Nat) (b c : RBlock)
    (P : RBlock → Bool) (hb : rFindBlock? bs l = some b)
    (hnext : rNextAfter? bs l = some c)
    (hbP : P b = true) (hcP : P c = true) :
    rNextAfter? (bs.filter P) l = some c := by
  induction bs with
  | nil => simp [rFindBlock?] at hb
  | cons x rest ih =>
      simp only [rFindBlock?] at hb
      by_cases hx : x.label = l
      · simp only [if_pos hx] at hb
        have hxb : x = b := Option.some.inj hb
        subst hxb
        cases rest with
        | nil => simp [rNextAfter?] at hnext
        | cons y tail =>
            have hstep : rNextAfter? (x :: y :: tail) l = some y := by
              simp [rNextAfter?, hx]
            rw [hstep] at hnext
            have hyc : y = c := Option.some.inj hnext
            subst hyc
            have hpx : P x = true := hbP
            have hpy : P y = true := hcP
            rw [List.filter_cons, if_pos hpx]
            simp only [List.filter_cons, if_pos hpy]
            simp [rNextAfter?, hx]
      · have hb_rest : rFindBlock? rest l = some b := by
          simpa [rFindBlock?, hx] using hb
        have hnext_rest : rNextAfter? rest l = some c := by
          cases rest with
          | nil => simp [rNextAfter?] at hnext
          | cons y tail =>
              rw [rNextAfter?_cons_of_ne' hx] at hnext
              exact hnext
        have ih' := ih hb_rest hnext_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          rw [rNextAfter?_cons_of_ne' hx]
          exact ih'
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem rNextAfter?_filter_none (bs : List RBlock) (l : Nat) (b : RBlock)
    (P : RBlock → Bool) (hb : rFindBlock? bs l = some b)
    (hnext : rNextAfter? bs l = none) (hbP : P b = true) :
    rNextAfter? (bs.filter P) l = none := by
  induction bs with
  | nil => simp [rFindBlock?] at hb
  | cons x rest ih =>
      simp only [rFindBlock?] at hb
      by_cases hx : x.label = l
      · simp only [if_pos hx] at hb
        have hxb : x = b := Option.some.inj hb
        subst hxb
        cases rest with
        | nil =>
            have hpx : P x = true := hbP
            rw [List.filter_cons, if_pos hpx]
            simp [rNextAfter?, hx]
        | cons y tail =>
            simp [rNextAfter?, hx] at hnext
      · have hb_rest : rFindBlock? rest l = some b := by
          simpa [rFindBlock?, hx] using hb
        have hnext_rest : rNextAfter? rest l = none := by
          cases rest with
          | nil => rfl
          | cons y tail =>
              simp only [rNextAfter?, if_neg hx] at hnext
              exact hnext
        have ih' := ih hb_rest hnext_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          rw [rNextAfter?_cons_of_ne' hx]
          exact ih'
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem rOutcome_goto_mem_succ (p : RProgram) (b : RBlock) (env : Env) (l : Nat)
    (h : b.term.outcome (rNextLabelAfter p.blocks b.label) env = .goto l) :
    l ∈ rSuccLabels p b := by
  cases hterm : b.term with
  | jump t =>
      rw [hterm] at h
      simp only [RTerm.outcome, ROutcome.goto.injEq] at h
      subst h
      simp [rSuccLabels, hterm]
  | branch c t f =>
      rw [hterm] at h
      simp only [RTerm.outcome, ROutcome.goto.injEq] at h
      rw [← h]
      by_cases hc : env c ≠ 0
      · simp [rSuccLabels, hterm, hc]
      · simp [rSuccLabels, hterm, hc]
  | ret e =>
      rw [hterm] at h
      simp [RTerm.outcome] at h
  | halt =>
      rw [hterm] at h
      simp [RTerm.outcome] at h
  | fallthrough =>
      rw [hterm] at h
      unfold RTerm.outcome at h
      cases hnext : rNextAfter? p.blocks b.label with
      | none =>
          simp [rNextLabelAfter, hnext] at h
      | some c =>
          simp only [rNextLabelAfter, hnext, Option.map_some] at h
          have hcl : c.label = l := by injection h
          subst hcl
          simp [rSuccLabels, hterm, hnext]

theorem rOutcome_unreachableElim_eq (p : RProgram) (b : RBlock) (env : Env)
    (hn : RLabelsUnique p)
    (hblock : rFindBlock? p.blocks b.label = some b)
    (hreach : RReachable p b.label) :
    b.term.outcome (rNextLabelAfter (unreachableElim p).blocks b.label) env =
      b.term.outcome (rNextLabelAfter p.blocks b.label) env := by
  have hkeep : rKeepBlock p b = true := (rKeepBlock_true_iff p b).mpr hreach
  cases hterm : b.term with
  | jump l => rfl
  | branch c t f => rfl
  | ret e => rfl
  | halt => rfl
  | fallthrough =>
      cases hnext : rNextAfter? p.blocks b.label with
      | none =>
          have hnf : rNextAfter? (unreachableElim p).blocks b.label = none := by
            unfold unreachableElim
            exact rNextAfter?_filter_none p.blocks b.label b (rKeepBlock p) hblock hnext hkeep
          simp [RTerm.outcome, rNextLabelAfter, hnext, hnf]
      | some c =>
          have hcl : c.label ∈ rSuccLabels p b := by
            simp [rSuccLabels, hterm, hnext]
          have hreachC : RReachable p c.label :=
            RReachable.step hreach ⟨b, hblock, hcl⟩
          have hkeepC : rKeepBlock p c = true := (rKeepBlock_true_iff p c).mpr hreachC
          have hfs : rNextAfter? (unreachableElim p).blocks b.label = some c := by
            unfold unreachableElim
            exact rNextAfter?_filter_some p.blocks b.label b c (rKeepBlock p)
              hblock hnext hkeep hkeepC
          simp [RTerm.outcome, rNextLabelAfter, hnext, hfs]

theorem rRunFuel_unreachableElim (fuel : Nat) (p : RProgram) (st : State)
    (b : RBlock) (hwf : RWellFormed p)
    (hblock : rFindBlock? p.blocks b.label = some b)
    (hreach : RReachable p b.label) :
    rRunFuel fuel (unreachableElim p) st b = rRunFuel fuel p st b := by
  induction fuel generalizing b st with
  | zero =>
      unfold rRunFuel
      dsimp only
      have hout := rOutcome_unreachableElim_eq p b (execR st b.instrs).env hwf.nodup hblock hreach
      rw [hout]
      generalize b.term.outcome (rNextLabelAfter p.blocks b.label)
          (execR st b.instrs).env = o
      cases o with
      | ret v => simp [rRunStep]
      | stop => simp [rRunStep]
      | goto l => simp [rRunStep]
  | succ n ih =>
      unfold rRunFuel
      dsimp only
      have hout := rOutcome_unreachableElim_eq p b (execR st b.instrs).env hwf.nodup hblock hreach
      rw [hout]
      generalize ho : b.term.outcome (rNextLabelAfter p.blocks b.label)
          (execR st b.instrs).env = o
      cases o with
      | ret v => simp [rRunStep]
      | stop => simp [rRunStep]
      | goto l =>
          simp only [rRunStep]
          have hmem : l ∈ rSuccLabels p b :=
            rOutcome_goto_mem_succ p b (execR st b.instrs).env l ho
          have hreachL : RReachable p l :=
            RReachable.step hreach ⟨b, hblock, hmem⟩
          cases hfl : rFindBlock? p.blocks l with
          | none =>
              have hq : rFindBlock? (unreachableElim p).blocks l = none := by
                unfold unreachableElim
                exact rFindBlock?_filter_none hfl
              rw [hq]
          | some nb =>
              have hnbl : nb.label = l := rFindBlock?_label hfl
              have hnbReach : RReachable p nb.label := by rw [hnbl]; exact hreachL
              have hkeepNb : rKeepBlock p nb = true :=
                (rKeepBlock_true_iff p nb).mpr hnbReach
              have hq : rFindBlock? (unreachableElim p).blocks l = some nb := by
                unfold unreachableElim
                exact rFindBlock?_filter_of_nodup hwf.nodup hfl hkeepNb
              have hnbSelf : rFindBlock? p.blocks nb.label = some nb := by
                rw [hnbl]; exact hfl
              rw [hq]
              exact ih (execR st b.instrs) nb hnbSelf hnbReach

theorem unreachableElim_sound (p : RProgram) (hwf : RWellFormed p)
    (fuel : Nat) (st : State) :
    rRun (unreachableElim p) fuel st = rRun p fuel st := by
  unfold rRun unreachableElim
  obtain ⟨b, hfind⟩ := rWf_entry_exists p hwf
  have hbl : b.label = p.entry := rFindBlock?_label hfind
  have hreach : RReachable p b.label := by
    rw [hbl]; exact RReachable.entry
  have hkeep : rKeepBlock p b = true := (rKeepBlock_true_iff p b).mpr hreach
  have hfindB : rFindBlock? p.blocks b.label = some b := by
    rw [hbl]; exact hfind
  have hq : rFindBlock? (p.blocks.filter (rKeepBlock p)) p.entry = some b := by
    rw [← hbl]
    exact rFindBlock?_filter_of_nodup hwf.nodup hfindB hkeep
  rw [hq, hfind]
  simp only
  exact rRunFuel_unreachableElim fuel p st b hwf hfindB hreach

/-! ## Pass 4: local_const_fold -/

abbrev ConstEnv := List (Nat × Int)

def cLookup : ConstEnv → Nat → Option Int
  | [], _ => none
  | (k, v) :: rest, x => if k = x then some v else cLookup rest x

def cKill (env : ConstEnv) (d : Nat) : ConstEnv :=
  env.filter (fun p => p.1 ≠ d)

def cSet (env : ConstEnv) (d : Nat) (v : Int) : ConstEnv :=
  (d, v) :: cKill env d

theorem cLookup_set_same (env : ConstEnv) (d : Nat) (v : Int) :
    cLookup (cSet env d v) d = some v := by
  simp [cSet, cLookup]

theorem cKill_cons (k : Nat) (w : Int) (rest : ConstEnv) (d : Nat) :
    cKill ((k, w) :: rest) d =
      if k = d then cKill rest d else (k, w) :: cKill rest d := by
  unfold cKill
  rw [List.filter_cons]
  by_cases h : k = d <;> simp [h]

theorem cLookup_kill {env : ConstEnv} {d x : Nat} (h : x ≠ d) :
    cLookup (cKill env d) x = cLookup env x := by
  induction env with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      rw [cKill_cons]
      by_cases hkd : k = d
      · subst hkd
        have hkx : k ≠ x := fun h' => h h'.symm
        simp [cLookup, hkx, ih]
      · by_cases hkx : k = x
        · subst hkx
          simp [cLookup, hkd]
        · simp [cLookup, hkd, hkx, ih]

theorem cLookup_kill_self (env : ConstEnv) (d : Nat) :
    cLookup (cKill env d) d = none := by
  induction env with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      rw [cKill_cons]
      by_cases hkd : k = d
      · subst hkd
        simp [cLookup, ih]
      · simp [cLookup, hkd, ih]

theorem cLookup_set_other {env : ConstEnv} {d x : Nat} {v : Int} (h : x ≠ d) :
    cLookup (cSet env d v) x = cLookup env x := by
  have hdx : d ≠ x := fun h' => h h'.symm
  induction env with
  | nil => simp [cSet, cKill, cLookup, hdx]
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      rw [cSet, cKill_cons]
      by_cases hkd : k = d
      · subst hkd
        have hkx : k ≠ x := fun h' => h h'.symm
        simp [cLookup, hdx, hkx]
        exact cLookup_kill h
      · by_cases hkx : k = x
        · subst hkx
          simp [cLookup, hdx, hkd]
        · have hxk : x ≠ k := fun h' => hkx h'.symm
          simp [cLookup, hdx, hkd, hkx]
          exact cLookup_kill h

def CInv (cenv : ConstEnv) (st : State) : Prop :=
  ∀ x v, cLookup cenv x = some v → st.env x = v

theorem CInv_nil (st : State) : CInv [] st := by
  intro x v h; simp [cLookup] at h

theorem CInv_kill {cenv : ConstEnv} {st : State} (hinv : CInv cenv st) (d : Nat) :
    CInv (cKill cenv d) st := by
  intro x v h
  have hx : x ≠ d := by
    intro hxd
    subst hxd
    rw [cLookup_kill_self] at h
    simp at h
  rw [cLookup_kill hx] at h
  exact hinv x v h

theorem CInv_set {cenv : ConstEnv} {st : State} (hinv : CInv cenv st)
    (d : Nat) (v : Int) (hv : st.env d = v) :
    CInv (cSet cenv d v) st := by
  intro x w h
  by_cases hxd : x = d
  · subst hxd
    rw [cLookup_set_same] at h
    injection h with hw
    subst hw
    exact hv
  · rw [cLookup_set_other hxd] at h
    exact hinv x w h

theorem run_env_of_ne {i : RInstr} {st : State} {x : Nat}
    (h : i.def? ≠ some x) : (i.run st).env x = st.env x := by
  cases i with
  | nop => rfl
  | const d v =>
      have hdx : d ≠ x := fun h' => h (by rw [h']; rfl)
      have hxd : x ≠ d := fun h' => hdx h'.symm
      simp [RInstr.run, RInstr.def?, setEnv, hxd]
  | move d s =>
      have hdx : d ≠ x := fun h' => h (by rw [h']; rfl)
      have hxd : x ≠ d := fun h' => hdx h'.symm
      simp [RInstr.run, RInstr.def?, setEnv, hxd]
  | unary d op a =>
      have hdx : d ≠ x := fun h' => h (by rw [h']; rfl)
      have hxd : x ≠ d := fun h' => hdx h'.symm
      simp [RInstr.run, RInstr.def?, setEnv, hxd]
  | binary d op a b =>
      have hdx : d ≠ x := fun h' => h (by rw [h']; rfl)
      have hxd : x ≠ d := fun h' => hdx h'.symm
      simp [RInstr.run, RInstr.def?, setEnv, hxd]
  | length d o =>
      have hdx : d ≠ x := fun h' => h (by rw [h']; rfl)
      have hxd : x ≠ d := fun h' => hdx h'.symm
      simp [RInstr.run, RInstr.def?, setEnv, hxd]
  | store o v => rfl
  | call d f args =>
      have hdx : d ≠ x := fun h' => h (by rw [h']; rfl)
      have hxd : x ≠ d := fun h' => hdx h'.symm
      simp [RInstr.run, RInstr.def?, setEnv, hxd]
  | emit v => rfl

theorem CInv_kill_run {cenv : ConstEnv} {st : State} (hinv : CInv cenv st)
    {i : RInstr} {d : Nat} (hdef : i.def? = some d) :
    CInv (cKill cenv d) (i.run st) := by
  intro x v h
  have hx : x ≠ d := by
    intro hxd
    subst hxd
    rw [cLookup_kill_self] at h
    simp at h
  rw [cLookup_kill hx] at h
  have hne : i.def? ≠ some x := by
    rw [hdef]
    intro h'
    injection h' with hdx
    exact hx hdx.symm
  rw [run_env_of_ne hne]
  exact hinv x v h

theorem CInv_set_run {cenv : ConstEnv} {st : State} (hinv : CInv cenv st)
    (d : Nat) (v : Int) {i : RInstr} (hdef : i.def? = some d)
    (hv : (i.run st).env d = v) :
    CInv (cSet cenv d v) (i.run st) := by
  intro x w h
  by_cases hxd : x = d
  · subst hxd
    rw [cLookup_set_same] at h
    injection h with hw
    subst hw
    exact hv
  · rw [cLookup_set_other hxd] at h
    have hne : i.def? ≠ some x := by
      rw [hdef]
      intro h'
      injection h' with hdx
      exact hxd hdx.symm
    rw [run_env_of_ne hne]
    exact hinv x w h

def constFoldInstr (env : ConstEnv) (i : RInstr) : RInstr × ConstEnv :=
  match i with
  | .nop => (.nop, env)
  | .const d v => (.const d v, cSet env d v)
  | .move d s =>
      match cLookup env s with
      | some v => (.const d v, cSet env d v)
      | none => (.move d s, cKill env d)
  | .unary d op a =>
      match cLookup env a with
      | some v => (.const d (op.eval v), cSet env d (op.eval v))
      | none => (.unary d op a, cKill env d)
  | .binary d op a b =>
      match cLookup env a, cLookup env b with
      | some x, some y =>
          let r := op.eval x y
          (.const d r, cSet env d r)
      | _, _ => (.binary d op a b, cKill env d)
  | .length d o => (.length d o, cKill env d)
  | .store o v => (.store o v, env)
  | .call d f args => (.call d f args, cKill env d)
  | .emit v => (.emit v, env)

theorem constFoldInstr_sound (env : ConstEnv) (i : RInstr) (st : State)
    (hinv : CInv env st) :
    (constFoldInstr env i).1.run st = i.run st ∧
    CInv (constFoldInstr env i).2 ((constFoldInstr env i).1.run st) := by
  cases i with
  | nop =>
      dsimp only [constFoldInstr]
      exact ⟨rfl, hinv⟩
  | const d v =>
      dsimp only [constFoldInstr]
      refine ⟨rfl, ?_⟩
      apply CInv_set_run hinv d v (i := RInstr.const d v) rfl
      unfold RInstr.run
      simp [setEnv]
  | move d s =>
      dsimp only [constFoldInstr]
      cases h : cLookup env s with
      | none =>
          refine ⟨rfl, ?_⟩
          exact CInv_kill_run hinv (i := RInstr.move d s) rfl
      | some v =>
          have hsv : st.env s = v := hinv s v h
          refine ⟨?_, ?_⟩
          · unfold RInstr.run
            simp [setEnv, hsv]
          · apply CInv_set_run hinv d v (i := RInstr.const d v) rfl
            unfold RInstr.run
            simp [setEnv]
  | unary d op a =>
      dsimp only [constFoldInstr]
      cases h : cLookup env a with
      | none =>
          refine ⟨rfl, ?_⟩
          exact CInv_kill_run hinv (i := RInstr.unary d op a) rfl
      | some v =>
          have hav : st.env a = v := hinv a v h
          refine ⟨?_, ?_⟩
          · unfold RInstr.run
            simp [setEnv, hav]
          · apply CInv_set_run hinv d (op.eval v) (i := RInstr.const d (op.eval v)) rfl
            unfold RInstr.run
            simp [setEnv]
  | binary d op a b =>
      dsimp only [constFoldInstr]
      cases ha : cLookup env a with
      | none =>
          refine ⟨rfl, ?_⟩
          exact CInv_kill_run hinv (i := RInstr.binary d op a b) rfl
      | some x =>
          cases hb : cLookup env b with
          | none =>
              refine ⟨rfl, ?_⟩
              exact CInv_kill_run hinv (i := RInstr.binary d op a b) rfl
          | some y =>
              have hax : st.env a = x := hinv a x ha
              have hby : st.env b = y := hinv b y hb
              refine ⟨?_, ?_⟩
              · unfold RInstr.run
                simp [setEnv, hax, hby]
              · apply CInv_set_run hinv d (op.eval x y)
                  (i := RInstr.const d (op.eval x y)) rfl
                unfold RInstr.run
                simp [setEnv]
  | length d o =>
      dsimp only [constFoldInstr]
      refine ⟨rfl, ?_⟩
      exact CInv_kill_run hinv (i := RInstr.length d o) rfl
  | store o v =>
      dsimp only [constFoldInstr]
      exact ⟨rfl, hinv⟩
  | call d f args =>
      dsimp only [constFoldInstr]
      refine ⟨rfl, ?_⟩
      exact CInv_kill_run hinv (i := RInstr.call d f args) rfl
  | emit v =>
      dsimp only [constFoldInstr]
      exact ⟨rfl, hinv⟩

def constFoldList : ConstEnv → List RInstr → List RInstr × ConstEnv
  | env, [] => ([], env)
  | env, i :: rest =>
      let p := constFoldInstr env i
      let q := constFoldList p.2 rest
      (p.1 :: q.1, q.2)

theorem constFoldList_sound (env : ConstEnv) (xs : List RInstr) (st : State)
    (hinv : CInv env st) :
    execR st (constFoldList env xs).1 = execR st xs ∧
    CInv (constFoldList env xs).2 (execR st xs) := by
  induction xs generalizing env st with
  | nil => simp [constFoldList, execR, hinv]
  | cons i rest ih =>
      simp only [constFoldList]
      have hstep := constFoldInstr_sound env i st hinv
      have hrec := ih (constFoldInstr env i).2 (i.run st)
        (by rw [← hstep.1]; exact hstep.2)
      constructor
      · simp only [execR]
        rw [hstep.1]
        exact hrec.1
      · simp only [execR]
        exact hrec.2

def localConstFoldBlock (b : RBlock) : RBlock :=
  { b with instrs := (constFoldList [] b.instrs).1 }

def localConstFold (p : RProgram) : RProgram :=
  { p with blocks := p.blocks.map localConstFoldBlock }

theorem localConstFold_sound (p : RProgram) (fuel : Nat) (st : State) :
    rRun (localConstFold p) fuel st = rRun p fuel st := by
  unfold rRun localConstFold
  rw [rFindBlock?_map_of_label (g := localConstFoldBlock) (fun _ => rfl) p.entry]
  cases hfind : rFindBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : rFindBlock? p.blocks b.label = some b := by
        have hbl := rFindBlock?_label hfind
        rw [hbl]; exact hfind
      exact rRunFuel_map_g fuel p { blocks := p.blocks.map localConstFoldBlock, entry := p.entry }
        localConstFoldBlock rfl (fun _ => rfl)
        (fun b st => (constFoldList_sound [] b.instrs st (CInv_nil st)).1)
        (fun b st => rfl) st b hb

/-! ## Pass 5: simplify_branches -/

def trackConst (env : ConstEnv) (i : RInstr) : ConstEnv :=
  match i with
  | .const d v => cSet env d v
  | .move d s =>
      match cLookup env s with
      | some v => cSet env d v
      | none => cKill env d
  | _ =>
      match i.def? with
      | some d => cKill env d
      | none => env

theorem trackConst_sound (env : ConstEnv) (i : RInstr) (st : State)
    (hinv : CInv env st) : CInv (trackConst env i) (i.run st) := by
  cases i with
  | nop => exact hinv
  | const d v =>
      dsimp only [trackConst]
      apply CInv_set_run hinv d v (i := RInstr.const d v) rfl
      unfold RInstr.run
      simp [setEnv]
  | move d s =>
      dsimp only [trackConst]
      cases h : cLookup env s with
      | none =>
          exact CInv_kill_run hinv (i := RInstr.move d s) rfl
      | some v =>
          have hsv : st.env s = v := hinv s v h
          apply CInv_set_run hinv d v (i := RInstr.move d s) rfl
          unfold RInstr.run
          simp [setEnv, hsv]
  | unary d op a =>
      dsimp only [trackConst]
      exact CInv_kill_run hinv (i := RInstr.unary d op a) rfl
  | binary d op a b =>
      dsimp only [trackConst]
      exact CInv_kill_run hinv (i := RInstr.binary d op a b) rfl
  | length d o =>
      dsimp only [trackConst]
      exact CInv_kill_run hinv (i := RInstr.length d o) rfl
  | store o v =>
      dsimp only [trackConst]
      exact hinv
  | call d f args =>
      dsimp only [trackConst]
      exact CInv_kill_run hinv (i := RInstr.call d f args) rfl
  | emit v =>
      dsimp only [trackConst]
      exact hinv

def trackConstList (env : ConstEnv) (xs : List RInstr) : ConstEnv :=
  xs.foldl trackConst env

theorem trackConstList_sound (env : ConstEnv) (xs : List RInstr) (st : State)
    (hinv : CInv env st) : CInv (trackConstList env xs) (execR st xs) := by
  induction xs generalizing env st with
  | nil => exact hinv
  | cons i rest ih =>
      simp only [trackConstList, List.foldl, execR]
      exact ih (trackConst env i) (i.run st) (trackConst_sound env i st hinv)

def simplifyBranchTerm (cenv : ConstEnv) : RTerm → RTerm
  | .branch c t f =>
      match cLookup cenv c with
      | some v => if v = 0 then .jump f else .jump t
      | none => if t = f then .jump t else .branch c t f
  | t => t

theorem outcome_simplifyBranchTerm (cenv : ConstEnv) (next : Option Nat)
    (env : Env) (t : RTerm)
    (hinv : ∀ x v, cLookup cenv x = some v → env x = v) :
    (simplifyBranchTerm cenv t).outcome next env = t.outcome next env := by
  cases t with
  | jump l => rfl
  | ret v => rfl
  | fallthrough => rfl
  | halt => rfl
  | branch c a b =>
      unfold simplifyBranchTerm
      cases h : cLookup cenv c with
      | some v =>
          have hcv : env c = v := hinv c v h
          by_cases hv0 : v = 0
          · have hc0 : env c = 0 := by rw [hcv, hv0]
            simp [RTerm.outcome, h, hv0, hc0]
          · have hcne : env c ≠ 0 := by rw [hcv]; exact hv0
            simp [RTerm.outcome, h, hv0, hcne]
      | none =>
          by_cases hab : a = b
          · simp [RTerm.outcome, h, hab]
          · simp [RTerm.outcome, h, hab]

def simplifyBranchesBlock (b : RBlock) : RBlock :=
  { b with term := simplifyBranchTerm (trackConstList [] b.instrs) b.term }

def simplifyBranches (p : RProgram) : RProgram :=
  { p with blocks := p.blocks.map simplifyBranchesBlock }

theorem simplifyBranches_sound (p : RProgram) (fuel : Nat) (st : State) :
    rRun (simplifyBranches p) fuel st = rRun p fuel st := by
  unfold rRun simplifyBranches
  rw [rFindBlock?_map_of_label (g := simplifyBranchesBlock) (fun _ => rfl) p.entry]
  cases hfind : rFindBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : rFindBlock? p.blocks b.label = some b := by
        have hbl := rFindBlock?_label hfind
        rw [hbl]; exact hfind
      exact rRunFuel_map_g fuel p { blocks := p.blocks.map simplifyBranchesBlock, entry := p.entry }
        simplifyBranchesBlock rfl (fun _ => rfl)
        (fun b st => rfl)
        (fun b st => by
          simp only [simplifyBranchesBlock]
          apply outcome_simplifyBranchTerm
          intro x v h
          exact (trackConstList_sound [] b.instrs st (CInv_nil st)) x v h)
        st b hb

/-! ## Pass 6: copy_prop -/

abbrev Alias := List (Nat × Nat)

def aLookup : Alias → Nat → Option Nat
  | [], _ => none
  | (k, v) :: rest, x => if k = x then some v else aLookup rest x

def aResolve (al : Alias) (s : Nat) : Nat :=
  match aLookup al s with
  | some t => if t = s then s else t
  | none => s

def aKill (al : Alias) (d : Nat) : Alias :=
  al.filter (fun p => p.1 ≠ d ∧ p.2 ≠ d)

def aSet (al : Alias) (d s : Nat) : Alias :=
  (d, s) :: aKill al d

theorem aKill_cons (k v : Nat) (rest : Alias) (d : Nat) :
    aKill ((k, v) :: rest) d =
      if k = d ∨ v = d then aKill rest d else (k, v) :: aKill rest d := by
  unfold aKill
  rw [List.filter_cons]
  by_cases hk : k = d <;> by_cases hv : v = d <;> simp [hk, hv]

def ANodup (al : Alias) : Prop := (al.map Prod.fst).Nodup

theorem aLookup_mem_key {al : Alias} {x : Nat} {v : Nat}
    (h : aLookup al x = some v) : x ∈ al.map Prod.fst := by
  induction al with
  | nil => simp [aLookup] at h
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      simp only [aLookup] at h
      by_cases hkx : k = x
      · subst hkx
        simp
      · simp only [if_neg hkx] at h
        exact List.mem_cons_of_mem k (ih h)

theorem aLookup_of_mem_nodup {al : Alias} (hn : ANodup al) {p : Nat × Nat}
    (hp : p ∈ al) : aLookup al p.1 = some p.2 := by
  induction al with
  | nil => simp at hp
  | cons q rest ih =>
      rcases q with ⟨k, w⟩
      rcases p with ⟨x, y⟩
      have hnd := List.nodup_cons.mp hn
      simp only [List.mem_cons] at hp
      rcases hp with hq | hrest
      · cases hq
        simp [aLookup]
      · have hkx : k ≠ x := by
          intro h'
          apply hnd.1
          rw [h']
          exact List.mem_map.mpr ⟨(x, y), hrest, rfl⟩
        simp [aLookup, hkx, ih hnd.2 hrest]

theorem aKill_nodup {al : Alias} {d : Nat} (hn : ANodup al) :
    ANodup (aKill al d) := by
  induction al with
  | nil => simp [aKill, ANodup]
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      have hnd := List.nodup_cons.mp hn
      rw [aKill_cons]
      by_cases hkd : k = d ∨ w = d
      · simp only [hkd, if_true]
        exact ih hnd.2
      · simp only [hkd, if_false]
        simp only [ANodup, List.map, List.nodup_cons]
        refine ⟨?_, ih hnd.2⟩
        intro hmem
        rcases List.mem_map.mp hmem with ⟨p, hp, hpk⟩
        have hrest : p ∈ rest := by
          unfold aKill at hp
          exact (List.mem_filter.mp hp).1
        apply hnd.1
        exact List.mem_map.mpr ⟨p, hrest, hpk⟩

theorem aLookup_kill_self (al : Alias) (d : Nat) :
    aLookup (aKill al d) d = none := by
  induction al with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      rw [aKill_cons]
      by_cases hkd : k = d ∨ w = d
      · simp only [hkd, if_true]
        exact ih
      · have hk : k ≠ d := fun h' => hkd (Or.inl h')
        have hw : w ≠ d := fun h' => hkd (Or.inr h')
        simp [aLookup, hk, hw, ih]

theorem aLookup_kill {al : Alias} (hn : ANodup al) {d x : Nat} {v : Nat}
    (h : aLookup (aKill al d) x = some v) :
    x ≠ d ∧ v ≠ d ∧ aLookup al x = some v := by
  induction al with
  | nil => simp [aKill, aLookup] at h
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      have hnd := List.nodup_cons.mp hn
      rw [aKill_cons] at h
      by_cases hkd : k = d ∨ w = d
      · simp only [hkd, if_true] at h
        rcases ih hnd.2 h with ⟨hxd, hvd, hlook⟩
        have hkx : k ≠ x := by
          intro h'
          subst h'
          have hmem : k ∈ rest.map Prod.fst := aLookup_mem_key hlook
          exact hnd.1 hmem
        exact ⟨hxd, hvd, by simp [aLookup, hkx, hlook]⟩
      · have hk : k ≠ d := fun h' => hkd (Or.inl h')
        have hw : w ≠ d := fun h' => hkd (Or.inr h')
        simp only [hkd, if_false, aLookup] at h
        by_cases hkx : k = x
        · subst hkx
          simp only [if_pos rfl] at h
          injection h with hwv
          subst hwv
          exact ⟨hk, hw, by simp [aLookup]⟩
        · simp only [if_neg hkx] at h
          rcases ih hnd.2 h with ⟨hxd, hvd, hlook⟩
          exact ⟨hxd, hvd, by simp [aLookup, hkx, hlook]⟩

theorem aLookup_set_same (al : Alias) (d s : Nat) :
    aLookup (aSet al d s) d = some s := by
  simp [aSet, aLookup]

theorem aLookup_set_other {al : Alias} {d s x : Nat} (h : x ≠ d) :
    aLookup (aSet al d s) x = aLookup (aKill al d) x := by
  have hdx : d ≠ x := fun h' => h h'.symm
  simp [aSet, aLookup, hdx]

theorem aSet_nodup {al : Alias} {d s : Nat} (hn : ANodup (aKill al d)) :
    ANodup (aSet al d s) := by
  unfold aSet
  simp only [ANodup, List.map, List.nodup_cons]
  refine ⟨?_, hn⟩
  intro hmem
  rcases List.mem_map.mp hmem with ⟨p, hp, hpk⟩
  have hlook := aLookup_of_mem_nodup hn hp
  rw [hpk] at hlook
  rw [aLookup_kill_self] at hlook
  simp at hlook

def AInv (al : Alias) (st : State) : Prop :=
  ANodup al ∧ ∀ k v, aLookup al k = some v → st.env k = st.env v

theorem AInv_nil (st : State) : AInv [] st := by
  refine ⟨?_, ?_⟩
  · simp [ANodup]
  · intro k v h; simp [aLookup] at h

theorem aResolve_sound {al : Alias} {st : State} (hinv : AInv al st) (s : Nat) :
    st.env s = st.env (aResolve al s) := by
  unfold aResolve
  cases h : aLookup al s with
  | none => rfl
  | some t =>
      by_cases hts : t = s
      · simp [hts]
      · simp only [hts, ↓reduceIte]
        exact hinv.2 s t h

theorem AInv_kill_run {al : Alias} {st : State} (hinv : AInv al st)
    {i : RInstr} {d : Nat} (hdef : i.def? = some d) :
    AInv (aKill al d) (i.run st) := by
  refine ⟨aKill_nodup hinv.1, ?_⟩
  intro k v h
  rcases aLookup_kill hinv.1 h with ⟨hkd, hvd, hlook⟩
  have hne : i.def? ≠ some k := by
    rw [hdef]
    intro h'
    injection h' with hdk
    exact hkd hdk.symm
  have hneV : i.def? ≠ some v := by
    rw [hdef]
    intro h'
    injection h' with hdv
    exact hvd hdv.symm
  rw [run_env_of_ne hne, run_env_of_ne hneV]
  exact hinv.2 k v hlook

theorem AInv_run_nodef {al : Alias} {st : State} (hinv : AInv al st)
    {i : RInstr} (hdef : i.def? = none) : AInv al (i.run st) := by
  refine ⟨hinv.1, ?_⟩
  intro k v h
  have hne : i.def? ≠ some k := by rw [hdef]; simp
  have hneV : i.def? ≠ some v := by rw [hdef]; simp
  rw [run_env_of_ne hne, run_env_of_ne hneV]
  exact hinv.2 k v h

def mapUses (f : Nat → Nat) : RInstr → RInstr
  | .nop => .nop
  | .const d v => .const d v
  | .move d s => .move d (f s)
  | .unary d op a => .unary d op (f a)
  | .binary d op a b => .binary d op (f a) (f b)
  | .length d o => .length d (f o)
  | .store o v => .store o (f v)
  | .call d fn args => .call d (f fn) (args.map f)
  | .emit v => .emit (f v)

theorem uses_mapUses (f : Nat → Nat) (i : RInstr) :
    (mapUses f i).uses = i.uses.map f := by
  cases i <;> simp [mapUses, RInstr.uses]

theorem def?_mapUses (f : Nat → Nat) (i : RInstr) :
    (mapUses f i).def? = i.def? := by
  cases i <;> rfl

theorem foldl_sum_congr (st : State) (f : Nat → Nat) (args : List Nat) (init : Int)
    (h : ∀ u ∈ args, st.env u = st.env (f u)) :
    args.foldl (fun acc s => acc + st.env s) init =
      (args.map f).foldl (fun acc s => acc + st.env s) init := by
  induction args generalizing init with
  | nil => rfl
  | cons a rest ih =>
      simp only [List.foldl, List.map]
      rw [h a (by simp)]
      apply ih
      intro u hu
      exact h u (by simp [hu])

theorem foldl_sum_env_congr (st1 st2 : State) (args : List Nat) (init : Int)
    (h : ∀ u ∈ args, st1.env u = st2.env u) :
    args.foldl (fun acc s => acc + st1.env s) init =
      args.foldl (fun acc s => acc + st2.env s) init := by
  induction args generalizing init with
  | nil => rfl
  | cons a rest ih =>
      simp only [List.foldl]
      rw [h a (by simp)]
      apply ih
      intro u hu
      exact h u (by simp [hu])

theorem run_mapUses (f : Nat → Nat) (i : RInstr) (st : State)
    (h : ∀ u ∈ i.uses, st.env u = st.env (f u)) :
    (mapUses f i).run st = i.run st := by
  cases i with
  | nop => rfl
  | const d v => rfl
  | move d s =>
      simp only [mapUses, RInstr.run, RInstr.uses, List.mem_singleton] at h ⊢
      rw [h s rfl]
  | unary d op a =>
      simp only [mapUses, RInstr.run, RInstr.uses, List.mem_singleton] at h ⊢
      rw [h a rfl]
  | binary d op a b =>
      simp only [mapUses, RInstr.run, RInstr.uses, List.mem_cons, List.not_mem_nil,
        or_false] at h ⊢
      rw [h a (Or.inl rfl), h b (Or.inr rfl)]
  | length d o =>
      simp only [RInstr.uses, List.mem_singleton] at h
      unfold RInstr.run
      simp only [mapUses]
      rw [h o rfl]
  | store o v =>
      simp only [mapUses, RInstr.run, RInstr.uses, List.mem_singleton] at h ⊢
      rw [h v rfl]
  | call d fn args =>
      simp only [mapUses, RInstr.uses, List.mem_cons] at h
      have hfn : st.env fn = st.env (f fn) := h fn (Or.inl rfl)
      have hargs : ∀ u ∈ args, st.env u = st.env (f u) :=
        fun u hu => h u (Or.inr hu)
      unfold RInstr.run
      simp only [mapUses]
      rw [hfn]
      have hsum := foldl_sum_congr st f args (st.env (f fn)) hargs
      rw [hsum]
  | emit v =>
      simp only [mapUses, RInstr.run, RInstr.uses, List.mem_singleton] at h ⊢
      rw [h v rfl]

def cpStep (al : Alias) (i : RInstr) : RInstr × Alias :=
  let i' := mapUses (aResolve al) i
  let al1 := match i'.def? with
    | some d => aKill al d
    | none => al
  match i' with
  | .move d s =>
      if d = s then (.nop, al1)
      else (.move d s, aSet al d s)
  | _ => (i', al1)

theorem move_self_run (st : State) (d : Nat) :
    (RInstr.move d d).run st = st := by
  unfold RInstr.run
  have henv : setEnv st.env d (st.env d) = st.env := by
    funext x
    by_cases hx : x = d <;> simp [setEnv, hx]
  cases st
  simp [henv]

theorem cpStep_sound (al : Alias) (i : RInstr) (st : State)
    (hinv : AInv al st) :
    (cpStep al i).1.run st = i.run st ∧
    AInv (cpStep al i).2 ((cpStep al i).1.run st) := by
  have huses : ∀ u ∈ i.uses, st.env u = st.env (aResolve al u) :=
    fun u _ => aResolve_sound hinv u
  have hrun : (mapUses (aResolve al) i).run st = i.run st :=
    run_mapUses (aResolve al) i st huses
  have hdef : (mapUses (aResolve al) i).def? = i.def? :=
    def?_mapUses (aResolve al) i
  unfold cpStep
  dsimp only
  cases hmap : mapUses (aResolve al) i with
  | nop =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_run_nodef hinv rfl
  | const d v =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_kill_run hinv (i := RInstr.const d v) (d := d) rfl
  | move d s =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      by_cases hds : d = s
      · subst hds
        simp only [if_true]
        have hst : i.run st = st := by
          rw [← hrun]
          exact move_self_run st d
        refine ⟨?_, ?_⟩
        · rw [hst]
          rfl
        · have hk := AInv_kill_run hinv (i := RInstr.move d d) (d := d) rfl
          rw [hrun, hst] at hk
          simpa [RInstr.run] using hk
      · simp only [hds, if_false]
        refine ⟨hrun, ?_⟩
        have hk := AInv_kill_run hinv (i := RInstr.move d s) (d := d) rfl
        refine ⟨aSet_nodup hk.1, ?_⟩
        intro k v hlook
        unfold aSet at hlook
        by_cases hkd : k = d
        · subst k
          simp only [aLookup] at hlook
          injection hlook with hsv
          rw [← hsv]
          unfold RInstr.run
          have hsd : s ≠ d := fun h' => hds h'.symm
          simp [setEnv, hsd]
        · have hdk : d ≠ k := fun h' => hkd h'.symm
          simp only [aLookup, hdk] at hlook
          exact hk.2 k v hlook
  | unary d op a =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_kill_run hinv (i := RInstr.unary d op a) (d := d) rfl
  | binary d op a b =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_kill_run hinv (i := RInstr.binary d op a b) (d := d) rfl
  | length d o =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_kill_run hinv (i := RInstr.length d o) (d := d) rfl
  | store o v =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_run_nodef hinv rfl
  | call d fn args =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_kill_run hinv (i := RInstr.call d fn args) (d := d) rfl
  | emit v =>
      rw [hmap] at hrun hdef
      dsimp only
      simp only [RInstr.def?]
      refine ⟨hrun, ?_⟩
      exact AInv_run_nodef hinv rfl

def cpList : Alias → List RInstr → List RInstr × Alias
  | al, [] => ([], al)
  | al, i :: rest =>
      let p := cpStep al i
      let q := cpList p.2 rest
      (p.1 :: q.1, q.2)

theorem cpList_sound (al : Alias) (xs : List RInstr) (st : State)
    (hinv : AInv al st) :
    execR st (cpList al xs).1 = execR st xs ∧
    AInv (cpList al xs).2 (execR st xs) := by
  induction xs generalizing al st with
  | nil => simp [cpList, execR, hinv]
  | cons i rest ih =>
      simp only [cpList]
      have hstep := cpStep_sound al i st hinv
      have hrec := ih (cpStep al i).2 (i.run st)
        (by rw [← hstep.1]; exact hstep.2)
      constructor
      · simp only [execR]
        rw [hstep.1]
        exact hrec.1
      · simp only [execR]
        exact hrec.2

def copyPropBlock (b : RBlock) : RBlock :=
  { b with instrs := (cpList [] b.instrs).1 }

def copyProp (p : RProgram) : RProgram :=
  { p with blocks := p.blocks.map copyPropBlock }

theorem copyProp_sound (p : RProgram) (fuel : Nat) (st : State) :
    rRun (copyProp p) fuel st = rRun p fuel st := by
  unfold rRun copyProp
  rw [rFindBlock?_map_of_label (g := copyPropBlock) (fun _ => rfl) p.entry]
  cases hfind : rFindBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : rFindBlock? p.blocks b.label = some b := by
        have hbl := rFindBlock?_label hfind
        rw [hbl]; exact hfind
      exact rRunFuel_map_g fuel p { blocks := p.blocks.map copyPropBlock, entry := p.entry }
        copyPropBlock rfl (fun _ => rfl)
        (fun b st => (cpList_sound [] b.instrs st (AInv_nil st)).1)
        (fun b st => rfl) st b hb

/-! ## Pass 7: cse (local common subexpression elimination) -/

inductive CKey where
  | unary (op : UOp) (a : Nat)
  | binary (op : BinOp) (a b : Nat)
  deriving DecidableEq, Repr

def CKey.uses : CKey → List Nat
  | .unary _ a => [a]
  | .binary _ a b => [a, b]

def CKey.eval (st : State) : CKey → Int
  | .unary op a => op.eval (st.env a)
  | .binary op a b => op.eval (st.env a) (st.env b)

def CKey.ofInstr : RInstr → Option (Nat × CKey)
  | .unary d op a => some (d, .unary op a)
  | .binary d op a b => some (d, .binary op a b)
  | _ => none

structure CEntry where
  key : CKey
  dst : Nat
  deriving DecidableEq, Repr

def cseKill (entries : List CEntry) (d : Nat) : List CEntry :=
  entries.filter (fun e => e.dst ≠ d ∧ d ∉ e.key.uses)

def cseFind : List CEntry → CKey → Option Nat
  | [], _ => none
  | e :: rest, k => if e.key = k then some e.dst else cseFind rest k

theorem cseFind_some_mem {entries : List CEntry} {k : CKey} {d : Nat}
    (h : cseFind entries k = some d) :
    ∃ e ∈ entries, e.key = k ∧ e.dst = d := by
  induction entries with
  | nil => simp [cseFind] at h
  | cons e rest ih =>
      simp only [cseFind] at h
      by_cases hk : e.key = k
      · simp only [hk, ↓reduceIte] at h
        injection h with hd
        exact ⟨e, by simp, hk, hd⟩
      · simp only [hk, ↓reduceIte] at h
        rcases ih h with ⟨e', he', hk', hd'⟩
        exact ⟨e', by simp [he'], hk', hd'⟩

def CseInv (entries : List CEntry) (st : State) : Prop :=
  ∀ e ∈ entries, st.env e.dst = e.key.eval st

theorem CseInv_nil (st : State) : CseInv [] st := by
  intro e he; simp at he

theorem cseKill_mem {entries : List CEntry} {d : Nat} {e : CEntry}
    (h : e ∈ cseKill entries d) :
    e ∈ entries ∧ e.dst ≠ d ∧ d ∉ e.key.uses := by
  unfold cseKill at h
  rcases List.mem_filter.mp h with ⟨hm, hp⟩
  have hp' : e.dst ≠ d ∧ d ∉ e.key.uses := by simpa using hp
  exact ⟨hm, hp'.1, hp'.2⟩

theorem CseInv_kill_st {entries : List CEntry} {st : State} (hinv : CseInv entries st)
    (d : Nat) : CseInv (cseKill entries d) st := by
  intro e he
  exact hinv e (cseKill_mem he).1

theorem CKey.eval_run_eq {key : CKey} {i : RInstr} {st : State} {d : Nat}
    (hdef : i.def? = some d) (hd : d ∉ key.uses) :
    key.eval (i.run st) = key.eval st := by
  cases key with
  | unary op a =>
      have ha : a ≠ d := by
        intro h'; apply hd; rw [h']; simp [CKey.uses]
      have hne : i.def? ≠ some a := by rw [hdef]; intro h'; injection h' with hda; exact ha hda.symm
      simp [CKey.eval, run_env_of_ne hne]
  | binary op a b =>
      have ha : a ≠ d := by
        intro h'; apply hd; rw [h']; simp [CKey.uses]
      have hb : b ≠ d := by
        intro h'; apply hd; rw [h']; simp [CKey.uses]
      have hneA : i.def? ≠ some a := by rw [hdef]; intro h'; injection h' with hda; exact ha hda.symm
      have hneB : i.def? ≠ some b := by rw [hdef]; intro h'; injection h' with hdb; exact hb hdb.symm
      simp [CKey.eval, run_env_of_ne hneA, run_env_of_ne hneB]

theorem CseInv_kill_run {entries : List CEntry} {st : State} (hinv : CseInv entries st)
    {i : RInstr} {d : Nat} (hdef : i.def? = some d) :
    CseInv (cseKill entries d) (i.run st) := by
  intro e he
  rcases cseKill_mem he with ⟨hm, hdst, huses⟩
  have hneDst : i.def? ≠ some e.dst := by
    rw [hdef]
    intro h'
    injection h' with hd
    exact hdst hd.symm
  rw [run_env_of_ne hneDst]
  rw [CKey.eval_run_eq hdef huses]
  exact hinv e hm

theorem CseInv_run_nodef {entries : List CEntry} {st : State} (hinv : CseInv entries st)
    {i : RInstr} (hdef : i.def? = none) : CseInv entries (i.run st) := by
  intro e he
  have hne : i.def? ≠ some e.dst := by rw [hdef]; simp
  rw [run_env_of_ne hne]
  have hkey : e.key.eval (i.run st) = e.key.eval st := by
    cases hk : e.key with
    | unary op a =>
        have hneA : i.def? ≠ some a := by rw [hdef]; simp
        simp [CKey.eval, run_env_of_ne hneA]
    | binary op a b =>
        have hneA : i.def? ≠ some a := by rw [hdef]; simp
        have hneB : i.def? ≠ some b := by rw [hdef]; simp
        simp [CKey.eval, run_env_of_ne hneA, run_env_of_ne hneB]
  rw [hkey]
  exact hinv e he

def cseStep (entries : List CEntry) (i : RInstr) : RInstr × List CEntry :=
  let entries1 := match i.def? with
    | some d => cseKill entries d
    | none => entries
  match CKey.ofInstr i with
  | some (d, key) =>
      match cseFind entries1 key with
      | some prev => (.move d prev, cseKill entries1 d)
      | none =>
          if d ∈ key.uses then (i, entries1)
          else (i, { key := key, dst := d } :: entries1)
  | none =>
      match i with
      | .move d _ => (i, cseKill entries1 d)
      | _ => (i, entries1)

theorem cseStep_sound (entries : List CEntry) (i : RInstr) (st : State)
    (hinv : CseInv entries st) :
    (cseStep entries i).1.run st = i.run st ∧
    CseInv (cseStep entries i).2 ((cseStep entries i).1.run st) := by
  cases i with
  | nop =>
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      exact ⟨rfl, hinv⟩
  | const d v =>
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      exact ⟨rfl, CseInv_kill_run hinv (i := RInstr.const d v) (d := d) rfl⟩
  | move d s =>
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      exact ⟨rfl, CseInv_kill_run (CseInv_kill_st hinv d) (i := RInstr.move d s) (d := d) rfl⟩
  | length d o =>
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      exact ⟨rfl, CseInv_kill_run hinv (i := RInstr.length d o) (d := d) rfl⟩
  | store o v =>
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      exact ⟨rfl, CseInv_run_nodef hinv rfl⟩
  | call d f args =>
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      exact ⟨rfl, CseInv_kill_run hinv (i := RInstr.call d f args) (d := d) rfl⟩
  | emit v =>
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      exact ⟨rfl, CseInv_run_nodef hinv rfl⟩
  | unary d op a =>
      unfold cseStep
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      cases hfind : cseFind (cseKill entries d) (.unary op a) with
      | some prev =>
          simp only
          have hmem := cseFind_some_mem hfind
          rcases hmem with ⟨e, he, hkeye, hdste⟩
          have hval : st.env prev = (CKey.unary op a).eval st := by
            rw [← hdste, ← hkeye]
            exact CseInv_kill_st hinv d e he
          refine ⟨?_, ?_⟩
          · unfold RInstr.run
            simp [setEnv, hval, CKey.eval]
          · exact CseInv_kill_run (CseInv_kill_st hinv d)
              (i := RInstr.move d prev) (d := d) rfl
      | none =>
          by_cases huses : d ∈ (CKey.unary op a).uses
          · simp only [huses, if_true]
            exact ⟨trivial, CseInv_kill_run hinv (i := RInstr.unary d op a) (d := d) rfl⟩
          · simp only [huses, if_false]
            have ha : a ≠ d := by
              intro h'
              apply huses
              rw [h']
              simp [CKey.uses]
            have hne : (RInstr.unary d op a).def? ≠ some a := by
              simp [RInstr.def?]
              exact fun h' => ha h'.symm
            refine ⟨trivial, ?_⟩
            intro e he
            rcases List.mem_cons.mp he with rfl | hrest
            · simp [CKey.eval, RInstr.run, setEnv, ha]
            · exact CseInv_kill_run hinv (i := RInstr.unary d op a) (d := d) rfl e hrest
  | binary d op a b =>
      unfold cseStep
      dsimp only [cseStep, RInstr.def?, CKey.ofInstr]
      cases hfind : cseFind (cseKill entries d) (.binary op a b) with
      | some prev =>
          simp only
          have hmem := cseFind_some_mem hfind
          rcases hmem with ⟨e, he, hkeye, hdste⟩
          have hval : st.env prev = (CKey.binary op a b).eval st := by
            rw [← hdste, ← hkeye]
            exact CseInv_kill_st hinv d e he
          refine ⟨?_, ?_⟩
          · unfold RInstr.run
            simp [setEnv, hval, CKey.eval]
          · exact CseInv_kill_run (CseInv_kill_st hinv d)
              (i := RInstr.move d prev) (d := d) rfl
      | none =>
          by_cases huses : d ∈ (CKey.binary op a b).uses
          · simp only [huses, if_true]
            exact ⟨trivial, CseInv_kill_run hinv (i := RInstr.binary d op a b) (d := d) rfl⟩
          · simp only [huses, if_false]
            have ha : a ≠ d := by
              intro h'
              apply huses
              rw [h']
              simp [CKey.uses]
            have hb : b ≠ d := by
              intro h'
              apply huses
              rw [h']
              simp [CKey.uses]
            refine ⟨trivial, ?_⟩
            intro e he
            rcases List.mem_cons.mp he with rfl | hrest
            · simp only [CKey.eval, RInstr.run, setEnv]
              simp [setEnv, ha, hb]
            · exact CseInv_kill_run hinv (i := RInstr.binary d op a b) (d := d) rfl e hrest

def cseList : List CEntry → List RInstr → List RInstr × List CEntry
  | entries, [] => ([], entries)
  | entries, i :: rest =>
      let p := cseStep entries i
      let q := cseList p.2 rest
      (p.1 :: q.1, q.2)

theorem cseList_sound (entries : List CEntry) (xs : List RInstr) (st : State)
    (hinv : CseInv entries st) :
    execR st (cseList entries xs).1 = execR st xs ∧
    CseInv (cseList entries xs).2 (execR st xs) := by
  induction xs generalizing entries st with
  | nil => simp [cseList, execR, hinv]
  | cons i rest ih =>
      simp only [cseList]
      have hstep := cseStep_sound entries i st hinv
      have hrec := ih (cseStep entries i).2 (i.run st)
        (by rw [← hstep.1]; exact hstep.2)
      constructor
      · simp only [execR]
        rw [hstep.1]
        exact hrec.1
      · simp only [execR]
        exact hrec.2

def cseBlock (b : RBlock) : RBlock :=
  { b with instrs := (cseList [] b.instrs).1 }

def cse (p : RProgram) : RProgram :=
  { p with blocks := p.blocks.map cseBlock }

theorem cse_sound (p : RProgram) (fuel : Nat) (st : State) :
    rRun (cse p) fuel st = rRun p fuel st := by
  unfold rRun cse
  rw [rFindBlock?_map_of_label (g := cseBlock) (fun _ => rfl) p.entry]
  cases hfind : rFindBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : rFindBlock? p.blocks b.label = some b := by
        have hbl := rFindBlock?_label hfind
        rw [hbl]; exact hfind
      exact rRunFuel_map_g fuel p { blocks := p.blocks.map cseBlock, entry := p.entry }
        cseBlock rfl (fun _ => rfl)
        (fun b st => (cseList_sound [] b.instrs st (CseInv_nil st)).1)
        (fun b st => rfl) st b hb

/-! ## Pass 8: dead_pure (backward liveness DCE) -/

def AgreeLive (live : List Nat) (st1 st2 : State) : Prop :=
  st1.mem = st2.mem ∧ st1.trace = st2.trace ∧
  ∀ x ∈ live, st1.env x = st2.env x

def liveInAfter (i : RInstr) (live : List Nat) : List Nat :=
  i.uses ++ (match i.def? with
    | some d => live.filter (fun x => x ≠ d)
    | none => live)

def dceScan : List RInstr → List Nat → List RInstr × List Nat
  | [], live => ([], live)
  | i :: rest, live =>
      let p := dceScan rest live
      match i.isPureDef, i.def? with
      | true, some d =>
          if d ∈ p.2 then (i :: p.1, liveInAfter i p.2) else p
      | _, _ => (i :: p.1, liveInAfter i p.2)

theorem mem_liveInAfter_uses {i : RInstr} {live : List Nat} {x : Nat}
    (hx : x ∈ i.uses) : x ∈ liveInAfter i live := by
  simp only [liveInAfter]
  exact List.mem_append.mpr (Or.inl hx)

theorem mem_liveInAfter_of_def {i : RInstr} {live : List Nat} {d x : Nat}
    (hdef : i.def? = some d) (hx : x ∈ live) (hxd : x ≠ d) :
    x ∈ liveInAfter i live := by
  simp only [liveInAfter, hdef]
  apply List.mem_append.mpr
  right
  exact List.mem_filter.mpr ⟨hx, by simpa using hxd⟩

theorem mem_liveInAfter_no_def {i : RInstr} {live : List Nat} {x : Nat}
    (hdef : i.def? = none) (hx : x ∈ live) : x ∈ liveInAfter i live := by
  simp only [liveInAfter, hdef]
  exact List.mem_append.mpr (Or.inr hx)

theorem pureDef_run_mem (i : RInstr) (st : State)
    (hp : i.isPureDef = true) : (i.run st).mem = st.mem := by
  cases i <;> simp_all [RInstr.isPureDef, RInstr.run]

theorem pureDef_run_trace (i : RInstr) (st : State)
    (hp : i.isPureDef = true) : (i.run st).trace = st.trace := by
  cases i <;> simp_all [RInstr.isPureDef, RInstr.run]

theorem pureDef_run_env_def (i : RInstr) (st1 st2 : State) {d : Nat}
    (hp : i.isPureDef = true) (hdef : i.def? = some d)
    (hmem : st1.mem = st2.mem)
    (huses : ∀ u ∈ i.uses, st1.env u = st2.env u) :
    (i.run st1).env d = (i.run st2).env d ∧
    ∀ x, x ≠ d → (i.run st1).env x = st1.env x := by
  cases i with
  | nop => simp [RInstr.isPureDef] at hp
  | const d' v =>
      have hd : d' = d := by injection hdef
      subst hd
      refine ⟨?_, ?_⟩
      · simp [RInstr.run, setEnv]
      · intro x hx; simp [RInstr.run, setEnv, hx]
  | move d' s =>
      have hd : d' = d := by injection hdef
      subst hd
      have hs : s ∈ (RInstr.move d' s).uses := by simp [RInstr.uses]
      have h1 : st1.env s = st2.env s := huses s hs
      refine ⟨?_, ?_⟩
      · simp [RInstr.run, setEnv, h1]
      · intro x hx; simp [RInstr.run, setEnv, hx]
  | unary d' op a =>
      have hd : d' = d := by injection hdef
      subst hd
      have ha : a ∈ (RInstr.unary d' op a).uses := by simp [RInstr.uses]
      have h1 : st1.env a = st2.env a := huses a ha
      refine ⟨?_, ?_⟩
      · simp [RInstr.run, setEnv, h1]
      · intro x hx; simp [RInstr.run, setEnv, hx]
  | binary d' op a b =>
      have hd : d' = d := by injection hdef
      subst hd
      have ha : a ∈ (RInstr.binary d' op a b).uses := by simp [RInstr.uses]
      have hb : b ∈ (RInstr.binary d' op a b).uses := by simp [RInstr.uses]
      have h1 : st1.env a = st2.env a := huses a ha
      have h2 : st1.env b = st2.env b := huses b hb
      refine ⟨?_, ?_⟩
      · simp [RInstr.run, setEnv, h1, h2]
      · intro x hx; simp [RInstr.run, setEnv, hx]
  | length d' o =>
      have hd : d' = d := by injection hdef
      subst hd
      have ho : o ∈ (RInstr.length d' o).uses := by simp [RInstr.uses]
      have h1 : st1.env o = st2.env o := huses o ho
      refine ⟨?_, ?_⟩
      · simp [RInstr.run, setEnv, h1, hmem]
      · intro x hx; simp [RInstr.run, setEnv, hx]
  | store o v => simp [RInstr.isPureDef] at hp
  | call d' f args => simp [RInstr.isPureDef] at hp
  | emit v => simp [RInstr.isPureDef] at hp

theorem pure_drop_agree (i : RInstr) (live : List Nat) (st1 st2 : State) {d : Nat}
    (hp : i.isPureDef = true) (hdef : i.def? = some d) (hd : d ∉ live)
    (h : AgreeLive live st1 st2) :
    AgreeLive live st1 (RInstr.run st2 i) := by
  have hmem : (RInstr.run st2 i).mem = st2.mem := pureDef_run_mem i st2 hp
  have htr : (RInstr.run st2 i).trace = st2.trace := pureDef_run_trace i st2 hp
  refine ⟨by rw [hmem]; exact h.1, by rw [htr]; exact h.2.1, ?_⟩
  intro x hx
  have hxd : x ≠ d := fun hx' => hd (hx' ▸ hx)
  have hother : (RInstr.run st2 i).env x = st2.env x := by
    -- every pure def changes only d
    cases i <;> simp_all [RInstr.isPureDef, RInstr.def?, RInstr.run, setEnv, hxd]
  rw [hother]
  exact h.2.2 x hx

theorem step_agree_live (i : RInstr) (live : List Nat) (st1 st2 : State)
    (h : AgreeLive (liveInAfter i live) st1 st2) :
    AgreeLive live (RInstr.run st1 i) (RInstr.run st2 i) := by
  have hm : st1.mem = st2.mem := h.1
  have ht : st1.trace = st2.trace := h.2.1
  have huses : ∀ u ∈ i.uses, st1.env u = st2.env u :=
    fun u hu => h.2.2 u (mem_liveInAfter_uses hu)
  cases i with
  | nop =>
      have h' : AgreeLive live st1 st2 := by
        simpa [liveInAfter, RInstr.uses, RInstr.def?] using h
      simpa [RInstr.run] using h'
  | const d v =>
      refine ⟨by simp [RInstr.run, hm], by simp [RInstr.run, ht], ?_⟩
      intro x hx
      by_cases hxd : x = d
      · subst hxd
        simp [RInstr.run, setEnv]
      · have hmemIn : x ∈ liveInAfter (RInstr.const d v) live :=
          mem_liveInAfter_of_def (i := RInstr.const d v) (hdef := rfl) hx hxd
        have hag := h.2.2 x hmemIn
        simp [RInstr.run, setEnv, hxd, hag]
  | move d s =>
      refine ⟨by simp [RInstr.run, hm], by simp [RInstr.run, ht], ?_⟩
      intro x hx
      by_cases hxd : x = d
      · subst hxd
        have hs : st1.env s = st2.env s :=
          huses s (by simp [RInstr.uses])
        simp [RInstr.run, setEnv, hs]
      · have hmemIn : x ∈ liveInAfter (RInstr.move d s) live :=
          mem_liveInAfter_of_def (i := RInstr.move d s) (hdef := rfl) hx hxd
        have hag := h.2.2 x hmemIn
        simp [RInstr.run, setEnv, hxd, hag]
  | unary d op a =>
      refine ⟨by simp [RInstr.run, hm], by simp [RInstr.run, ht], ?_⟩
      intro x hx
      by_cases hxd : x = d
      · subst hxd
        have ha : st1.env a = st2.env a :=
          huses a (by simp [RInstr.uses])
        simp [RInstr.run, setEnv, ha]
      · have hmemIn : x ∈ liveInAfter (RInstr.unary d op a) live :=
          mem_liveInAfter_of_def (i := RInstr.unary d op a) (hdef := rfl) hx hxd
        have hag := h.2.2 x hmemIn
        simp [RInstr.run, setEnv, hxd, hag]
  | binary d op a b =>
      refine ⟨by simp [RInstr.run, hm], by simp [RInstr.run, ht], ?_⟩
      intro x hx
      by_cases hxd : x = d
      · subst hxd
        have ha : st1.env a = st2.env a :=
          huses a (by simp [RInstr.uses])
        have hb : st1.env b = st2.env b :=
          huses b (by simp [RInstr.uses])
        simp [RInstr.run, setEnv, ha, hb]
      · have hmemIn : x ∈ liveInAfter (RInstr.binary d op a b) live :=
          mem_liveInAfter_of_def (i := RInstr.binary d op a b) (hdef := rfl) hx hxd
        have hag := h.2.2 x hmemIn
        simp [RInstr.run, setEnv, hxd, hag]
  | length d o =>
      refine ⟨by simp [RInstr.run, hm], by simp [RInstr.run, ht], ?_⟩
      intro x hx
      by_cases hxd : x = d
      · subst hxd
        have ho : st1.env o = st2.env o :=
          huses o (by simp [RInstr.uses])
        simp [RInstr.run, setEnv, ho, hm]
      · have hmemIn : x ∈ liveInAfter (RInstr.length d o) live :=
          mem_liveInAfter_of_def (i := RInstr.length d o) (hdef := rfl) hx hxd
        have hag := h.2.2 x hmemIn
        simp [RInstr.run, setEnv, hxd, hag]
  | store o v =>
      have hv : st1.env v = st2.env v := huses v (by simp [RInstr.uses])
      refine ⟨?_, ?_, ?_⟩
      · simp [RInstr.run, State.setMem, hm, hv]
      · simp [RInstr.run, State.setMem, ht]
      · intro x hx
        have hmemIn : x ∈ liveInAfter (RInstr.store o v) live :=
          mem_liveInAfter_no_def (i := RInstr.store o v) rfl hx
        exact h.2.2 x hmemIn
  | call d f args =>
      have hfn : st1.env f = st2.env f := huses f (by simp [RInstr.uses])
      have hargs : ∀ u ∈ args, st1.env u = st2.env u := by
        intro u hu; exact huses u (by simp [RInstr.uses, hu])
      have hsum : args.foldl (fun acc s => acc + st1.env s) (st1.env f) =
          args.foldl (fun acc s => acc + st2.env s) (st2.env f) := by
        rw [hfn]
        exact foldl_sum_env_congr st1 st2 args (st2.env f) hargs
      refine ⟨by simp [RInstr.run, hm], by simp [RInstr.run, ht], ?_⟩
      intro x hx
      by_cases hxd : x = d
      · subst hxd
        simp [RInstr.run, setEnv, hsum]
      · have hmemIn : x ∈ liveInAfter (RInstr.call d f args) live :=
          mem_liveInAfter_of_def (i := RInstr.call d f args) (hdef := rfl) hx hxd
        have hag := h.2.2 x hmemIn
        simp [RInstr.run, setEnv, hxd, hag]
  | emit v =>
      have hv : st1.env v = st2.env v := huses v (by simp [RInstr.uses])
      refine ⟨by simp [RInstr.run, hm], ?_, ?_⟩
      · simp [RInstr.run, ht, hv]
      · intro x hx
        have hmemIn : x ∈ liveInAfter (RInstr.emit v) live :=
          mem_liveInAfter_no_def (i := RInstr.emit v) rfl hx
        exact h.2.2 x hmemIn

theorem dceScan_sound (xs : List RInstr) (liveOut : List Nat)
    (st1 st2 : State)
    (h : AgreeLive (dceScan xs liveOut).2 st1 st2) :
    AgreeLive liveOut (execR st1 (dceScan xs liveOut).1) (execR st2 xs) := by
  induction xs generalizing liveOut st1 st2 with
  | nil =>
      simp only [dceScan, execR]
      exact h
  | cons i rest ih =>
      cases i with
      | nop =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          simp only [List.flatMap, RInstr.uses, List.append_nil] at h ⊢
          exact ih liveOut _ _ h
      | const d v =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          by_cases hd : d ∈ (dceScan rest liveOut).2
          · simp only [hd, if_true] at h ⊢
            exact ih liveOut _ _ (step_agree_live (RInstr.const d v)
              (dceScan rest liveOut).2 st1 st2 h)
          · simp only [hd, if_false] at h ⊢
            have hpost := pure_drop_agree (RInstr.const d v) (dceScan rest liveOut).2
              st1 st2 (by simp [RInstr.isPureDef]) (by simp [RInstr.def?]) hd h
            exact ih liveOut st1 _ hpost
      | move d s =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          by_cases hd : d ∈ (dceScan rest liveOut).2
          · simp only [hd, if_true] at h ⊢
            exact ih liveOut _ _ (step_agree_live (RInstr.move d s)
              (dceScan rest liveOut).2 st1 st2 h)
          · simp only [hd, if_false] at h ⊢
            have hpost := pure_drop_agree (RInstr.move d s) (dceScan rest liveOut).2
              st1 st2 (by simp [RInstr.isPureDef]) (by simp [RInstr.def?]) hd h
            exact ih liveOut st1 _ hpost
      | unary d op a =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          by_cases hd : d ∈ (dceScan rest liveOut).2
          · simp only [hd, if_true] at h ⊢
            exact ih liveOut _ _ (step_agree_live (RInstr.unary d op a)
              (dceScan rest liveOut).2 st1 st2 h)
          · simp only [hd, if_false] at h ⊢
            have hpost := pure_drop_agree (RInstr.unary d op a) (dceScan rest liveOut).2
              st1 st2 (by simp [RInstr.isPureDef]) (by simp [RInstr.def?]) hd h
            exact ih liveOut st1 _ hpost
      | binary d op a b =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          by_cases hd : d ∈ (dceScan rest liveOut).2
          · simp only [hd, if_true] at h ⊢
            exact ih liveOut _ _ (step_agree_live (RInstr.binary d op a b)
              (dceScan rest liveOut).2 st1 st2 h)
          · simp only [hd, if_false] at h ⊢
            have hpost := pure_drop_agree (RInstr.binary d op a b) (dceScan rest liveOut).2
              st1 st2 (by simp [RInstr.isPureDef]) (by simp [RInstr.def?]) hd h
            exact ih liveOut st1 _ hpost
      | length d o =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          by_cases hd : d ∈ (dceScan rest liveOut).2
          · simp only [hd, if_true] at h ⊢
            exact ih liveOut _ _ (step_agree_live (RInstr.length d o)
              (dceScan rest liveOut).2 st1 st2 h)
          · simp only [hd, if_false] at h ⊢
            have hpost := pure_drop_agree (RInstr.length d o) (dceScan rest liveOut).2
              st1 st2 (by simp [RInstr.isPureDef]) (by simp [RInstr.def?]) hd h
            exact ih liveOut st1 _ hpost
      | store o v =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          exact ih liveOut _ _ (step_agree_live (RInstr.store o v)
            (dceScan rest liveOut).2 st1 st2 h)
      | call d f args =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          exact ih liveOut _ _ (step_agree_live (RInstr.call d f args)
            (dceScan rest liveOut).2 st1 st2 h)
      | emit v =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at h ⊢
          exact ih liveOut _ _ (step_agree_live (RInstr.emit v)
            (dceScan rest liveOut).2 st1 st2 h)

/-! ## Program-level DCE with conservative cross-block live set -/

def allReads (p : RProgram) : List Nat :=
  p.blocks.flatMap (fun b => usesOf b.instrs ++ b.term.uses)

def deadPureBlock (live : List Nat) (b : RBlock) : RBlock :=
  { b with instrs := (dceScan b.instrs live).1 }

def deadPure (p : RProgram) : RProgram :=
  { p with blocks := p.blocks.map (deadPureBlock (allReads p)) }

theorem mem_usesOf_iff {x : Nat} {xs : List RInstr} :
    x ∈ usesOf xs ↔ ∃ i ∈ xs, x ∈ i.uses := by
  simp [usesOf]

theorem mem_allReads_instr {p : RProgram} {b : RBlock} {i : RInstr} {x : Nat}
    (hb : b ∈ p.blocks) (hi : i ∈ b.instrs) (hx : x ∈ i.uses) :
    x ∈ allReads p := by
  unfold allReads
  apply List.mem_flatMap.mpr
  refine ⟨b, hb, ?_⟩
  exact List.mem_append.mpr (Or.inl (List.mem_flatMap.mpr ⟨i, hi, hx⟩))

theorem mem_allReads_term {p : RProgram} {b : RBlock} {x : Nat}
    (hb : b ∈ p.blocks) (hx : x ∈ b.term.uses) :
    x ∈ allReads p := by
  unfold allReads
  apply List.mem_flatMap.mpr
  refine ⟨b, hb, ?_⟩
  exact List.mem_append.mpr (Or.inr hx)

theorem mem_usesOf_of_mem {xs : List RInstr} {x : Nat} :
    x ∈ usesOf xs → ∃ i ∈ xs, x ∈ i.uses := by
  intro hx
  rcases List.mem_flatMap.mp hx with ⟨i, hi, hxi⟩
  exact ⟨i, hi, hxi⟩

theorem mem_liveInAfter_iff {i : RInstr} {live : List Nat} {x : Nat} :
    x ∈ liveInAfter i live → x ∈ i.uses ∨ x ∈ live := by
  intro hx
  cases hd : i.def? with
  | none =>
      simp only [liveInAfter, hd] at hx
      rcases List.mem_append.mp hx with h1 | h2
      · exact Or.inl h1
      · exact Or.inr h2
  | some d =>
      simp only [liveInAfter, hd] at hx
      rcases List.mem_append.mp hx with h1 | h2
      · exact Or.inl h1
      · exact Or.inr (List.mem_filter.mp h2).1

theorem mem_dceScan_liveIn {xs : List RInstr} {live : List Nat} {x : Nat}
    (hx : x ∈ (dceScan xs live).2) : x ∈ live ∨ x ∈ usesOf xs := by
  induction xs generalizing live with
  | nil => simp [dceScan] at hx; exact Or.inl hx
  | cons i rest ih =>
      cases i with
      | const d v =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          by_cases hd : d ∈ (dceScan rest live).2
          · simp only [hd, if_true] at hx
            rcases mem_liveInAfter_iff hx with h1 | h2
            · exfalso; simpa [RInstr.uses] using h1
            · rcases ih h2 with h3 | h4
              · exact Or.inl h3
              · right; exact mem_usesOf_cons_tail h4
          · simp only [hd, if_false] at hx
            rcases ih hx with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | move d s =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          by_cases hd : d ∈ (dceScan rest live).2
          · simp only [hd, if_true] at hx
            rcases mem_liveInAfter_iff hx with h1 | h2
            · right; exact mem_usesOf_cons_head h1
            · rcases ih h2 with h3 | h4
              · exact Or.inl h3
              · right; exact mem_usesOf_cons_tail h4
          · simp only [hd, if_false] at hx
            rcases ih hx with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | unary d op a =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          by_cases hd : d ∈ (dceScan rest live).2
          · simp only [hd, if_true] at hx
            rcases mem_liveInAfter_iff hx with h1 | h2
            · right; exact mem_usesOf_cons_head h1
            · rcases ih h2 with h3 | h4
              · exact Or.inl h3
              · right; exact mem_usesOf_cons_tail h4
          · simp only [hd, if_false] at hx
            rcases ih hx with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | binary d op a b =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          by_cases hd : d ∈ (dceScan rest live).2
          · simp only [hd, if_true] at hx
            rcases mem_liveInAfter_iff hx with h1 | h2
            · right; exact mem_usesOf_cons_head h1
            · rcases ih h2 with h3 | h4
              · exact Or.inl h3
              · right; exact mem_usesOf_cons_tail h4
          · simp only [hd, if_false] at hx
            rcases ih hx with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | length d o =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          by_cases hd : d ∈ (dceScan rest live).2
          · simp only [hd, if_true] at hx
            rcases mem_liveInAfter_iff hx with h1 | h2
            · right; exact mem_usesOf_cons_head h1
            · rcases ih h2 with h3 | h4
              · exact Or.inl h3
              · right; exact mem_usesOf_cons_tail h4
          · simp only [hd, if_false] at hx
            rcases ih hx with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | store o v =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          rcases mem_liveInAfter_iff hx with h1 | h2
          · right; exact mem_usesOf_cons_head h1
          · rcases ih h2 with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | call d f args =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          rcases mem_liveInAfter_iff hx with h1 | h2
          · right; exact mem_usesOf_cons_head h1
          · rcases ih h2 with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | emit v =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          rcases mem_liveInAfter_iff hx with h1 | h2
          · right; exact mem_usesOf_cons_head h1
          · rcases ih h2 with h3 | h4
            · exact Or.inl h3
            · right; exact mem_usesOf_cons_tail h4
      | nop =>
          dsimp only [dceScan, RInstr.isPureDef, RInstr.def?, liveInAfter] at hx
          simp only [List.flatMap, RInstr.uses, List.append_nil] at hx
          rcases ih hx with h3 | h4
          · exact Or.inl h3
          · right; exact mem_usesOf_cons_tail h4

theorem term_outcome_agree (t : RTerm) (next : Option Nat) (st1 st2 : State)
    (h : AgreeLive t.uses st1 st2) :
    t.outcome next st1.env = t.outcome next st2.env := by
  cases t with
  | jump l => rfl
  | branch c a b =>
      have hc : st1.env c = st2.env c := h.2.2 c (by simp [RTerm.uses])
      simp [RTerm.outcome, hc]
  | ret v =>
      have hv : st1.env v = st2.env v := h.2.2 v (by simp [RTerm.uses])
      simp [RTerm.outcome, hv]
  | fallthrough => rfl
  | halt => rfl

theorem rRunFuel_map_deadPure (fuel : Nat) (p : RProgram) (st1 st2 : State)
    (hagree : AgreeLive (allReads p) st1 st2) :
    ∀ (b : RBlock), rFindBlock? p.blocks b.label = some b →
      rRunFuel fuel { blocks := p.blocks.map (deadPureBlock (allReads p)), entry := p.entry }
          st1 (deadPureBlock (allReads p) b) =
        rRunFuel fuel p st2 b := by
  revert st1 st2
  induction fuel with
  | zero =>
      intro st1 st2 hagree b hb
      have hbmem : b ∈ p.blocks := rFindBlock?_mem hb
      unfold rRunFuel
      dsimp only
      have hliveIn : AgreeLive (dceScan b.instrs (allReads p)).2 st1 st2 := by
        refine ⟨hagree.1, hagree.2.1, ?_⟩
        intro x hx
        rcases mem_dceScan_liveIn hx with hxLive | hxUses
        · exact hagree.2.2 x hxLive
        · rcases mem_usesOf_of_mem hxUses with ⟨i, hi, hxi⟩
          exact hagree.2.2 x (mem_allReads_instr hbmem hi hxi)
      have hsnd := dceScan_sound b.instrs (allReads p) st1 st2 hliveIn
      have hsndBlock : AgreeLive (allReads p)
          (execR st1 (deadPureBlock (allReads p) b).instrs) (execR st2 b.instrs) := hsnd
      have hsort : AgreeLive b.term.uses
          (execR st1 (deadPureBlock (allReads p) b).instrs)
          (execR st2 b.instrs) := by
        refine ⟨hsndBlock.1, hsndBlock.2.1, ?_⟩
        intro x hx
        exact hsndBlock.2.2 x (mem_allReads_term hbmem hx)
      have hout := term_outcome_agree b.term (rNextLabelAfter p.blocks b.label)
        (execR st1 (deadPureBlock (allReads p) b).instrs) (execR st2 b.instrs) hsort
      have hnext : rNextLabelAfter
          (p.blocks.map (deadPureBlock (allReads p)))
          (deadPureBlock (allReads p) b).label =
          rNextLabelAfter p.blocks b.label := by
        rw [show (deadPureBlock (allReads p) b).label = b.label from rfl]
        exact rNextLabelAfter_map_of_label (g := deadPureBlock (allReads p))
          (fun _ => rfl) b.label
      rw [hnext, show (deadPureBlock (allReads p) b).term = b.term from rfl]
      rw [hout]
      have htrace := hsndBlock.2.1
      generalize b.term.outcome (rNextLabelAfter p.blocks b.label) (execR st2 b.instrs).env = o
      cases o with
      | ret v => simp [rRunStep, htrace]
      | stop => simp [rRunStep]
      | goto l => simp [rRunStep]
  | succ n ih =>
      intro st1 st2 hagree b hb
      have hbmem : b ∈ p.blocks := rFindBlock?_mem hb
      unfold rRunFuel
      dsimp only
      have hliveIn : AgreeLive (dceScan b.instrs (allReads p)).2 st1 st2 := by
        refine ⟨hagree.1, hagree.2.1, ?_⟩
        intro x hx
        rcases mem_dceScan_liveIn hx with hxLive | hxUses
        · exact hagree.2.2 x hxLive
        · rcases mem_usesOf_of_mem hxUses with ⟨i, hi, hxi⟩
          exact hagree.2.2 x (mem_allReads_instr hbmem hi hxi)
      have hsnd := dceScan_sound b.instrs (allReads p) st1 st2 hliveIn
      have hsndBlock : AgreeLive (allReads p)
          (execR st1 (deadPureBlock (allReads p) b).instrs) (execR st2 b.instrs) := hsnd
      have hsort : AgreeLive b.term.uses
          (execR st1 (deadPureBlock (allReads p) b).instrs)
          (execR st2 b.instrs) := by
        refine ⟨hsndBlock.1, hsndBlock.2.1, ?_⟩
        intro x hx
        exact hsndBlock.2.2 x (mem_allReads_term hbmem hx)
      have hout := term_outcome_agree b.term (rNextLabelAfter p.blocks b.label)
        (execR st1 (deadPureBlock (allReads p) b).instrs) (execR st2 b.instrs) hsort
      have hnext : rNextLabelAfter
          (p.blocks.map (deadPureBlock (allReads p)))
          (deadPureBlock (allReads p) b).label =
          rNextLabelAfter p.blocks b.label := by
        rw [show (deadPureBlock (allReads p) b).label = b.label from rfl]
        exact rNextLabelAfter_map_of_label (g := deadPureBlock (allReads p))
          (fun _ => rfl) b.label
      rw [hnext, show (deadPureBlock (allReads p) b).term = b.term from rfl]
      rw [hout]
      generalize ho : b.term.outcome (rNextLabelAfter p.blocks b.label)
          (execR st2 b.instrs).env = o
      cases o with
      | ret v => simp [rRunStep, hsndBlock.2.1]
      | stop => simp [rRunStep]
      | goto l =>
          simp only [rRunStep]
          have hb1 : rFindBlock? (p.blocks.map (deadPureBlock (allReads p))) l =
              (rFindBlock? p.blocks l).map (deadPureBlock (allReads p)) :=
            rFindBlock?_map_of_label (g := deadPureBlock (allReads p)) (fun _ => rfl) l
          cases hfl : rFindBlock? p.blocks l with
          | none =>
              have hq : rFindBlock? (p.blocks.map (deadPureBlock (allReads p))) l = none := by
                rw [hb1]; simp [hfl]
              simp [hq, hfl]
          | some nb =>
              have hq : rFindBlock? (p.blocks.map (deadPureBlock (allReads p))) l =
                  some (deadPureBlock (allReads p) nb) := by
                rw [hb1]; simp [hfl]
              have hnbl : nb.label = l := rFindBlock?_label hfl
              have hnb : rFindBlock? p.blocks nb.label = some nb := by
                rw [hnbl]; exact hfl
              have hnextAgree : AgreeLive (allReads p)
                  (execR st1 (deadPureBlock (allReads p) b).instrs)
                  (execR st2 b.instrs) := hsndBlock
              simp only [hq, hfl, Option.some.injEq]
              exact ih (execR st1 (deadPureBlock (allReads p) b).instrs) (execR st2 b.instrs) hnextAgree nb hnb

theorem deadPure_sound (p : RProgram) (fuel : Nat) (st : State) :
    rRun (deadPure p) fuel st = rRun p fuel st := by
  unfold rRun deadPure
  rw [rFindBlock?_map_of_label (g := deadPureBlock (allReads p)) (fun _ => rfl) p.entry]
  cases hfind : rFindBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : rFindBlock? p.blocks b.label = some b := by
        have hbl := rFindBlock?_label hfind
        rw [hbl]; exact hfind
      have hagree : AgreeLive (allReads p) st st := ⟨rfl, rfl, fun _ _ => rfl⟩
      exact rRunFuel_map_deadPure fuel p st st hagree b hb

/-! ## Pass 9: licm (loop-invariant code motion) -/

structure LoopProgram where
  pre : List RInstr
  body : List RInstr
  cond : Nat

def LoopPureBody (body : List RInstr) : Prop :=
  ∀ i ∈ body, i.isPureDef = true ∨ i = .nop

def LoopNoHeapWrite (body : List RInstr) : Prop :=
  ∀ i ∈ body, i.isHeapWrite = false

def runLoop (fuel : Nat) (st : State) (body : List RInstr) (cond : Nat) : State :=
  match fuel with
  | 0 => st
  | n + 1 =>
      let st' := execR st body
      if st'.env cond = 0 then st' else runLoop n st' body cond

theorem State.ext {s1 s2 : State} (he : s1.env = s2.env)
    (hm : s1.mem = s2.mem) (ht : s1.trace = s2.trace) : s1 = s2 := by
  cases s1; cases s2; simp_all

theorem pureDef_run_env_other (i : RInstr) (st : State) {d x : Nat}
    (hp : i.isPureDef = true) (hdef : i.def? = some d) (hx : x ≠ d) :
    (RInstr.run st i).env x = st.env x := by
  have h := pureDef_run_env_def i st st hp hdef rfl (fun u _ => rfl)
  exact h.2 x hx

theorem pureDef_run_env_value_congr (i : RInstr) (st1 st2 : State) {d : Nat}
    (hp : i.isPureDef = true) (hdef : i.def? = some d)
    (hmem : st1.mem = st2.mem)
    (huses : ∀ u ∈ i.uses, st1.env u = st2.env u) :
    (RInstr.run st1 i).env d = (RInstr.run st2 i).env d :=
  (pureDef_run_env_def i st1 st2 hp hdef hmem huses).1

theorem pureDef_has_def (i : RInstr) (hp : i.isPureDef = true) :
    ∃ d, i.def? = some d := by
  cases i <;> simp_all [RInstr.isPureDef, RInstr.def?]

theorem execR_pure_mem (xs : List RInstr) (st : State)
    (hp : ∀ i ∈ xs, i.isPureDef = true ∨ i = .nop) :
    (execR st xs).mem = st.mem := by
  induction xs generalizing st with
  | nil => rfl
  | cons i rest ih =>
      have hi := hp i (by simp)
      have hrest : ∀ j ∈ rest, j.isPureDef = true ∨ j = .nop :=
        fun j hj => hp j (by simp [hj])
      simp only [execR]
      rw [ih (RInstr.run st i) hrest]
      cases hi with
      | inl hpd => exact pureDef_run_mem i st hpd
      | inr hn =>
          subst hn
          rfl

theorem execR_pure_trace (xs : List RInstr) (st : State)
    (hp : ∀ i ∈ xs, i.isPureDef = true ∨ i = .nop) :
    (execR st xs).trace = st.trace := by
  induction xs generalizing st with
  | nil => rfl
  | cons i rest ih =>
      have hi := hp i (by simp)
      have hrest : ∀ j ∈ rest, j.isPureDef = true ∨ j = .nop :=
        fun j hj => hp j (by simp [hj])
      simp only [execR]
      rw [ih (RInstr.run st i) hrest]
      cases hi with
      | inl hpd => exact pureDef_run_trace i st hpd
      | inr hn =>
          subst hn
          rfl

theorem execR_def_unchanged (xs : List RInstr) (st : State) {d : Nat}
    (h : ∀ i ∈ xs, i.def? ≠ some d) :
    (execR st xs).env d = st.env d := by
  induction xs generalizing st with
  | nil => rfl
  | cons i rest ih =>
      have hi : i.def? ≠ some d := h i (by simp)
      have hrest : ∀ j ∈ rest, j.def? ≠ some d := fun j hj => h j (by simp [hj])
      simp only [execR]
      rw [ih (RInstr.run st i) hrest, run_env_of_ne hi]

theorem pureDef_commute (h i : RInstr) (st : State) {d e : Nat}
    (hh : h.isPureDef = true) (hdef : h.def? = some d)
    (hi : i.isPureDef = true) (idef : i.def? = some e)
    (hdne : d ≠ e)
    (hUse : ∀ u ∈ h.uses, u ≠ e)
    (iUse : ∀ u ∈ i.uses, u ≠ d) :
    RInstr.run (RInstr.run st h) i = RInstr.run (RInstr.run st i) h := by
  have hmem : (RInstr.run st i).mem = st.mem := pureDef_run_mem i st hi
  have htr : (RInstr.run st i).trace = st.trace := pureDef_run_trace i st hi
  have hmemH : (RInstr.run st h).mem = st.mem := pureDef_run_mem h st hh
  have htrH : (RInstr.run st h).trace = st.trace := pureDef_run_trace h st hh
  have huses_i_on_h : ∀ u ∈ i.uses, (RInstr.run st h).env u = st.env u := by
    intro u hu
    exact pureDef_run_env_other h st hh hdef (iUse u hu)
  have huses_h_on_i : ∀ u ∈ h.uses, (RInstr.run st i).env u = st.env u := by
    intro u hu
    exact pureDef_run_env_other i st hi idef (hUse u hu)
  have hval_i : (RInstr.run (RInstr.run st h) i).env e =
      (RInstr.run st i).env e :=
    pureDef_run_env_value_congr i (RInstr.run st h) st hi idef hmemH huses_i_on_h
  have hval_h : (RInstr.run (RInstr.run st i) h).env d =
      (RInstr.run st h).env d :=
    pureDef_run_env_value_congr h (RInstr.run st i) st hh hdef hmem huses_h_on_i
  refine State.ext ?_ ?_ ?_
  · funext x
    by_cases hxd : x = d
    · have hneE : x ≠ e := by rw [hxd]; exact hdne
      have hleft : (RInstr.run (RInstr.run st h) i).env x =
          (RInstr.run st h).env x :=
        pureDef_run_env_other i (RInstr.run st h) hi idef hneE
      have hright : (RInstr.run (RInstr.run st i) h).env x =
          (RInstr.run st h).env x := by rw [hxd]; exact hval_h
      rw [hleft, hright]
    · by_cases hxe : x = e
      · subst hxe
        have hneD : x ≠ d := fun h' => hdne h'.symm
        have hleft : (RInstr.run (RInstr.run st h) i).env x =
            (RInstr.run st i).env x := hval_i
        have hright : (RInstr.run (RInstr.run st i) h).env x =
            (RInstr.run st i).env x :=
          pureDef_run_env_other h (RInstr.run st i) hh hdef hneD
        rw [hleft, hright]
      · have hleft : (RInstr.run (RInstr.run st h) i).env x =
            (RInstr.run st h).env x :=
          pureDef_run_env_other i (RInstr.run st h) hi idef hxe
        have hright : (RInstr.run (RInstr.run st i) h).env x =
            (RInstr.run st i).env x :=
          pureDef_run_env_other h (RInstr.run st i) hh hdef hxd
        have hmid1 : (RInstr.run st h).env x = st.env x :=
          pureDef_run_env_other h st hh hdef hxd
        have hmid2 : (RInstr.run st i).env x = st.env x :=
          pureDef_run_env_other i st hi idef hxe
        rw [hleft, hright, hmid1, hmid2]
  · calc
      (RInstr.run (RInstr.run st h) i).mem = (RInstr.run st h).mem :=
        pureDef_run_mem i (RInstr.run st h) hi
      _ = st.mem := hmemH
      _ = (RInstr.run st i).mem := hmem.symm
      _ = (RInstr.run (RInstr.run st i) h).mem :=
        (pureDef_run_mem h (RInstr.run st i) hh).symm
  · calc
      (RInstr.run (RInstr.run st h) i).trace = (RInstr.run st h).trace :=
        pureDef_run_trace i (RInstr.run st h) hi
      _ = st.trace := htrH
      _ = (RInstr.run st i).trace := htr.symm
      _ = (RInstr.run (RInstr.run st i) h).trace :=
        (pureDef_run_trace h (RInstr.run st i) hh).symm

theorem hoist_past_pfx (h : RInstr) (pfx : List RInstr) (st : State) {d : Nat}
    (hh : h.isPureDef = true) (hdef : h.def? = some d)
    (hpfxPure : ∀ i ∈ pfx, i.isPureDef = true ∨ i = .nop)
    (hpfxNoRead : d ∉ usesOf pfx)
    (hpfxNoDef : ∀ i ∈ pfx, i.def? ≠ some d)
    (husesDisj : ∀ i ∈ pfx, ∀ u ∈ h.uses,
      ∀ e, i.def? = some e → u ≠ e) :
    execR (RInstr.run st h) pfx = RInstr.run (execR st pfx) h := by
  induction pfx generalizing st with
  | nil => rfl
  | cons i rest ih =>
      have hi := hpfxPure i (by simp)
      have hrestPure : ∀ j ∈ rest, j.isPureDef = true ∨ j = .nop :=
        fun j hj => hpfxPure j (by simp [hj])
      have hrestNoRead : d ∉ usesOf rest := by
        have h := hpfxNoRead
        simp only [usesOf, List.flatMap_cons] at h
        exact fun hmem => h (List.mem_append.mpr (Or.inr hmem))
      have hrestNoDef : ∀ j ∈ rest, j.def? ≠ some d :=
        fun j hj => hpfxNoDef j (by simp [hj])
      have hrestDisj : ∀ j ∈ rest, ∀ u ∈ h.uses,
          ∀ e, j.def? = some e → u ≠ e :=
        fun j hj => husesDisj j (by simp [hj])
      have hiNoRead : ∀ u ∈ i.uses, u ≠ d := by
        intro u hu hdu
        apply hpfxNoRead
        simp only [usesOf, List.flatMap_cons]
        exact List.mem_append.mpr (Or.inl (hdu ▸ hu))
      have hiNoDef : i.def? ≠ some d := hpfxNoDef i (by simp)
      have hiDisj : ∀ u ∈ h.uses, ∀ e, i.def? = some e → u ≠ e :=
        fun u hu e he => husesDisj i (by simp) u hu e he
      have hstep : RInstr.run (RInstr.run st h) i = RInstr.run (RInstr.run st i) h := by
        cases hi with
        | inr hn =>
            subst hn
            simp [RInstr.run]
        | inl hip =>
            rcases pureDef_has_def i hip with ⟨e, hdefi⟩
            have hde : d ≠ e := by
              intro h'
              apply hiNoDef
              rw [hdefi, h']
            exact pureDef_commute h i st hh hdef hip hdefi hde
              (fun u hu => hiDisj u hu e hdefi) hiNoRead
      simp only [execR, List.cons_append]
      rw [hstep]
      have hIH := ih (RInstr.run st i) hrestPure hrestNoRead hrestNoDef hrestDisj
      exact hIH

theorem hoist_ok_of_find {allBody : List RInstr} {pfx : List RInstr}
    {i : RInstr} {suffix : List RInstr}
    (hd : pfx ++ i :: suffix = allBody)
    (hp : i.isHoistPure = true)
    (hu : ∀ u ∈ i.uses, u ∉ defsOf allBody)
    (hdef : ∃ d, i.def? = some d ∧ countDef allBody d = 1 ∧ d ∉ usesOf pfx) :
    True := trivial

def HoistOk (allBody pfx : List RInstr) (i : RInstr) : Prop :=
  i.isHoistPure = true ∧
  (∀ u ∈ i.uses, u ∉ defsOf allBody) ∧
  (∃ d, i.def? = some d ∧ countDef allBody d = 1 ∧ d ∉ usesOf pfx)

def eligibleCond (allBody : List RInstr) (defs pfx : List Nat) (i : RInstr) : Bool :=
  i.isHoistPure &&
  i.uses.all (fun u => decide (u ∉ defs)) &&
  (match i.def? with
   | some d => decide (countDef allBody d = 1) && decide (d ∉ pfx)
   | none => false)

def findEligible (allBody : List RInstr) (defs : List Nat) :
    List RInstr → List RInstr → Option (List RInstr × RInstr × List RInstr)
  | _, [] => none
  | pfx, i :: rest =>
      if eligibleCond allBody defs (usesOf pfx) i then
        some (pfx, i, rest)
      else
        findEligible allBody defs (pfx ++ [i]) rest

theorem eligibleCond_hoistOk {allBody : List RInstr}
    {pfx : List RInstr} {i : RInstr}
    (h : eligibleCond allBody (defsOf allBody) (usesOf pfx) i = true) :
    HoistOk allBody pfx i := by
  unfold eligibleCond at h
  rw [Bool.and_eq_true] at h
  rcases h with ⟨h1, h2⟩
  rw [Bool.and_eq_true] at h1
  rcases h1 with ⟨hpure, hall⟩
  have huses : ∀ u ∈ i.uses, u ∉ defsOf allBody := by
    intro u hu
    have := (List.all_eq_true.mp hall) u hu
    exact of_decide_eq_true this
  cases hdef : i.def? with
  | none =>
      simp [hdef] at h2
  | some d =>
      simp only [hdef] at h2
      rw [Bool.and_eq_true] at h2
      rcases h2 with ⟨hcount, hnotmem⟩
      have hc : countDef allBody d = 1 := of_decide_eq_true hcount
      have hn : d ∉ usesOf pfx := of_decide_eq_true hnotmem
      exact ⟨hpure, huses, d, hdef, hc, hn⟩

theorem findEligible_spec (allBody : List RInstr) :
    ∀ (accPfx rest : List RInstr) (p : List RInstr) (i : RInstr) (s : List RInstr),
      findEligible allBody (defsOf allBody) accPfx rest = some (p, i, s) →
      ∃ mid, p = accPfx ++ mid ∧ rest = mid ++ i :: s ∧
        HoistOk allBody p i := by
  intro accPfx rest
  induction rest generalizing accPfx with
  | nil =>
      intro p i s h
      simp [findEligible] at h
  | cons j rest ih =>
      intro p i s h
      unfold findEligible at h
      by_cases hc : eligibleCond allBody (defsOf allBody) (usesOf accPfx) j = true
      · rw [if_pos hc] at h
        injection h with heq
        cases heq
        exact ⟨[], by simp, rfl, eligibleCond_hoistOk hc⟩
      · have hc' : eligibleCond allBody (defsOf allBody) (usesOf accPfx) j = false := by
          cases h : eligibleCond allBody (defsOf allBody) (usesOf accPfx) j <;> simp_all
        rw [if_neg (by simp [hc'])] at h
        rcases ih (accPfx ++ [j]) p i s h with ⟨mid, hp, hrest, hok⟩
        refine ⟨j :: mid, ?_, ?_, hok⟩
        · simp [hp, List.append_assoc]
        · simp [hrest, List.cons_append, List.append_assoc]

def licmOnceBody (body : List RInstr) : List RInstr × Option RInstr :=
  match findEligible body (defsOf body) [] body with
  | some (pfx, h, suf) => (pfx ++ suf, some h)
  | none => (body, none)

theorem licmOnceBody_some_spec (body : List RInstr) (h : RInstr)
    (hs : (licmOnceBody body).2 = some h) :
    ∃ pfx suf, body = pfx ++ h :: suf ∧ (licmOnceBody body).1 = pfx ++ suf ∧
      HoistOk body pfx h := by
  cases hf : findEligible body (defsOf body) [] body with
  | none =>
      unfold licmOnceBody at hs
      rw [hf] at hs
      simp at hs
  | some x =>
      rcases x with ⟨pfx, h', suf⟩
      have h1 : (licmOnceBody body).1 = pfx ++ suf := by
        unfold licmOnceBody
        rw [hf]
      have h2 : (licmOnceBody body).2 = some h' := by
        unfold licmOnceBody
        rw [hf]
      rw [h2] at hs
      injection hs with hh
      subst hh
      have hspec := findEligible_spec body [] body pfx h' suf hf
      rcases hspec with ⟨mid, hp, hbody, hok⟩
      simp only [List.nil_append] at hp
      rw [← hp] at hbody
      exact ⟨pfx, suf, hbody, h1, hok⟩

def licmOne (lp : LoopProgram) : LoopProgram :=
  match findEligible lp.body (defsOf lp.body) [] lp.body with
  | some (pfx, h, suf) => { lp with pre := lp.pre ++ [h], body := pfx ++ suf }
  | none => lp

theorem licmOnceBody_none_spec (body : List RInstr) :
    (licmOnceBody body).2 = none → (licmOnceBody body).1 = body := by
  intro hn
  cases hf : findEligible body (defsOf body) [] body with
  | none =>
      unfold licmOnceBody
      rw [hf]
  | some x =>
      rcases x with ⟨pfx, h', suf⟩
      have h2 : (licmOnceBody body).2 = some h' := by
        unfold licmOnceBody
        rw [hf]
      rw [h2] at hn
      simp at hn

theorem isHoistPure_isPureDef {i : RInstr} (h : i.isHoistPure = true) :
    i.isPureDef = true := by
  cases i <;> simp_all [RInstr.isHoistPure, RInstr.isPureDef]


/-! ## LICM soundness proof -/

theorem countDef_eq_zero_no_def {xs : List RInstr} {d : Nat}
    (h : countDef xs d = 0) {i : RInstr} (hi : i ∈ xs) : i.def? ≠ some d := by
  intro hdef
  have hpos := countDef_pos_of_mem hi hdef
  omega

theorem countDef_one_split {pfx suf : List RInstr} {h : RInstr} {d : Nat}
    (hdef : h.def? = some d)
    (hc : countDef (pfx ++ h :: suf) d = 1) :
    countDef pfx d = 0 ∧ countDef suf d = 0 := by
  have hbody : pfx ++ h :: suf = pfx ++ (h :: suf) := rfl
  rw [hbody, countDef_append] at hc
  have hcons : countDef (h :: suf) d = 1 + countDef suf d := by
    simp [countDef, hdef]
  rw [hcons] at hc
  omega

theorem execR_uses_unchanged (xs : List RInstr) (st : State) {d : Nat}
    (h : d ∉ defsOf xs) : (execR st xs).env d = st.env d := by
  apply execR_def_unchanged
  intro i hi hdef
  apply h
  exact mem_defsOf.mpr ⟨i, hi, by simp [RInstr.defs, hdef]⟩

theorem loopPure_left {xs ys : List RInstr} (h : LoopPureBody (xs ++ ys)) :
    LoopPureBody xs := by
  intro i hi
  exact h i (List.mem_append.mpr (Or.inl hi))

theorem loopPure_right {xs ys : List RInstr} (h : LoopPureBody (xs ++ ys)) :
    LoopPureBody ys := by
  intro i hi
  exact h i (List.mem_append.mpr (Or.inr hi))

theorem loopPure_cons_left {i : RInstr} {xs : List RInstr}
    (h : LoopPureBody (i :: xs)) : i.isPureDef = true ∨ i = .nop :=
  h i (by simp)

theorem loopPure_cons_right {i : RInstr} {xs : List RInstr}
    (h : LoopPureBody (i :: xs)) : LoopPureBody xs := by
  intro j hj
  exact h j (by simp [hj])

theorem hoist_body_eq (pfx suf : List RInstr) (h : RInstr) (st : State)
    (hpure : LoopPureBody (pfx ++ h :: suf))
    (hok : HoistOk (pfx ++ h :: suf) pfx h) :
    execR st (pfx ++ h :: suf) = execR (RInstr.run st h) (pfx ++ suf) := by
  rcases hok with ⟨hhoistPure, husesDisj, d, hdef, hcount, hnoread⟩
  have hhPure : h.isPureDef = true := isHoistPure_isPureDef hhoistPure
  have hpfxPure : ∀ i ∈ pfx, i.isPureDef = true ∨ i = .nop :=
    loopPure_left hpure
  have hpurePfx : LoopPureBody pfx := loopPure_left hpure
  have hsufPure : LoopPureBody suf := loopPure_cons_right (loopPure_right hpure)
  have hcounts := countDef_one_split hdef hcount
  have hpfxNoDef : ∀ i ∈ pfx, i.def? ≠ some d := by
    intro i hi hdefi
    have hpos := countDef_pos_of_mem hi hdefi
    omega
  have hdisjPfx : ∀ i ∈ pfx, ∀ u ∈ h.uses, ∀ e, i.def? = some e → u ≠ e := by
    intro i hi u hu e he
    have hmemBody : i ∈ pfx ++ h :: suf := by
      apply List.mem_append.mpr; exact Or.inl hi
    have hmemDef : e ∈ defsOf (pfx ++ h :: suf) := by
      apply mem_defsOf.mpr
      refine ⟨i, hmemBody, ?_⟩
      simp [RInstr.defs, he]
    intro hue
    rw [← hue] at hmemDef
    exact husesDisj u hu hmemDef
  have hprefixEq := hoist_past_pfx h pfx st hhPure hdef
    hpfxPure hnoread hpfxNoDef hdisjPfx
  have hsplit : pfx ++ h :: suf = (pfx ++ [h]) ++ suf := by simp
  calc
    execR st (pfx ++ h :: suf)
        = execR (execR st (pfx ++ [h])) suf := by
          rw [hsplit, execR_append]
    _ = execR (RInstr.run (execR st pfx) h) suf := by
          rw [execR_append st pfx [h]]
          rfl
    _ = execR (execR (RInstr.run st h) pfx) suf := by
          rw [hprefixEq]
    _ = execR (RInstr.run st h) (pfx ++ suf) := by
          rw [execR_append]

theorem hoist_fixed_after_body (pfx suf : List RInstr) (h : RInstr) (st : State)
    (hpure : LoopPureBody (pfx ++ h :: suf))
    (hok : HoistOk (pfx ++ h :: suf) pfx h) :
    RInstr.run (execR st (pfx ++ h :: suf)) h =
      execR st (pfx ++ h :: suf) := by
  rcases hok with ⟨hhoistPure, husesDisj, d, hdef, hcount, hnoread⟩
  have hhPure : h.isPureDef = true := isHoistPure_isPureDef hhoistPure
  have hcounts := countDef_one_split hdef hcount
  have hmemBody : (execR st (pfx ++ h :: suf)).mem = st.mem :=
    execR_pure_mem (pfx ++ h :: suf) st hpure
  have htrBody : (execR st (pfx ++ h :: suf)).trace = st.trace :=
    execR_pure_trace (pfx ++ h :: suf) st hpure
  have hmemPfx : (execR st pfx).mem = st.mem :=
    execR_pure_mem pfx st (loopPure_left hpure)
  have hmem1 : (RInstr.run (execR st (pfx ++ h :: suf)) h).mem =
      (execR st (pfx ++ h :: suf)).mem :=
    pureDef_run_mem h (execR st (pfx ++ h :: suf)) hhPure
  have htr1 : (RInstr.run (execR st (pfx ++ h :: suf)) h).trace =
      (execR st (pfx ++ h :: suf)).trace :=
    pureDef_run_trace h (execR st (pfx ++ h :: suf)) hhPure
  have hsplit : pfx ++ h :: suf = (pfx ++ [h]) ++ suf := by simp
  have hst1_eq : execR st (pfx ++ h :: suf) =
      execR (RInstr.run (execR st pfx) h) suf := by
    rw [hsplit, execR_append]
    rw [execR_append st pfx [h]]
    rfl
  have hsufNoDef : ∀ i ∈ suf, i.def? ≠ some d := by
    intro i hi hdefi
    have hpos := countDef_pos_of_mem hi hdefi
    have hz := hcounts.2
    omega
  have hd_after : (execR st (pfx ++ h :: suf)).env d =
      (RInstr.run (execR st pfx) h).env d := by
    rw [hst1_eq]
    exact execR_def_unchanged suf (RInstr.run (execR st pfx) h) hsufNoDef
  have husesEq : ∀ u ∈ h.uses, (execR st (pfx ++ h :: suf)).env u =
      (execR st pfx).env u := by
    intro u hu
    have hueNotDef : u ∉ defsOf (pfx ++ h :: suf) := fun hmem => husesDisj u hu hmem
    have hpfxSub : u ∉ defsOf pfx := by
      intro hmem
      apply hueNotDef
      apply mem_defsOf.mpr
      rcases mem_defsOf.mp hmem with ⟨i, hi, hiu⟩
      refine ⟨i, by apply List.mem_append.mpr; exact Or.inl hi, hiu⟩
    have hst1u : (execR st (pfx ++ h :: suf)).env u = st.env u :=
      execR_uses_unchanged (pfx ++ h :: suf) st hueNotDef
    have hpreu : (execR st pfx).env u = st.env u :=
      execR_uses_unchanged pfx st hpfxSub
    rw [hst1u, hpreu]
  have hmemEq : (execR st (pfx ++ h :: suf)).mem = (execR st pfx).mem := by
    rw [hmemBody, hmemPfx]
  have hval : (RInstr.run (execR st (pfx ++ h :: suf)) h).env d =
      (RInstr.run (execR st pfx) h).env d :=
    pureDef_run_env_value_congr h (execR st (pfx ++ h :: suf)) (execR st pfx)
      hhPure hdef hmemEq husesEq
  have henvEq : (RInstr.run (execR st (pfx ++ h :: suf)) h).env =
      (execR st (pfx ++ h :: suf)).env := by
    funext x
    by_cases hxd : x = d
    · rw [hxd]
      rw [hval, ← hd_after]
    · exact pureDef_run_env_other h (execR st (pfx ++ h :: suf)) hhPure hdef hxd
  refine State.ext henvEq ?_ ?_
  · rw [hmem1]
  · rw [htr1]

theorem runLoop_hoist_eq (n : Nat) (st0 : State) (cond : Nat)
    (pfx suf : List RInstr) (h : RInstr)
    (hpure : LoopPureBody (pfx ++ h :: suf))
    (hok : HoistOk (pfx ++ h :: suf) pfx h) :
    runLoop (n + 1) (RInstr.run st0 h) (pfx ++ suf) cond =
      runLoop (n + 1) st0 (pfx ++ h :: suf) cond := by
  unfold runLoop
  dsimp only
  have hstep := hoist_body_eq pfx suf h st0 hpure hok
  have hT : execR (RInstr.run st0 h) (pfx ++ suf) =
      execR st0 (pfx ++ h :: suf) := hstep.symm
  rw [hT]
  by_cases hcond : (execR st0 (pfx ++ h :: suf)).env cond = 0
  · simp only [hcond, if_true]
  · simp only [hcond, ↓reduceIte]
    have hfix := hoist_fixed_after_body pfx suf h st0 hpure hok
    have hgen : ∀ (m : Nat) (st : State), RInstr.run st h = st →
        runLoop m st (pfx ++ suf) cond = runLoop m st (pfx ++ h :: suf) cond := by
      intro m
      induction m with
      | zero => intro st _; rfl
      | succ k ih =>
          intro st hfixSt
          unfold runLoop
          dsimp only
          have hbodyEq : execR st (pfx ++ suf) = execR st (pfx ++ h :: suf) := by
            have he := hoist_body_eq pfx suf h st hpure hok
            rw [hfixSt] at he
            exact he.symm
          rw [hbodyEq]
          by_cases hc : (execR st (pfx ++ h :: suf)).env cond = 0
          · simp only [hc, if_true]
          · simp only [hc, ↓reduceIte]
            apply ih
            exact hoist_fixed_after_body pfx suf h st hpure hok
    exact hgen n (execR st0 (pfx ++ h :: suf)) hfix

theorem licmOne_body_eq_of_some (lp : LoopProgram) (h : RInstr)
    (hs : (licmOnceBody lp.body).2 = some h) :
    (licmOne lp).pre = lp.pre ++ [h] ∧
    (licmOne lp).body = (licmOnceBody lp.body).1 := by
  cases hf : findEligible lp.body (defsOf lp.body) [] lp.body with
  | none =>
      unfold licmOnceBody at hs
      rw [hf] at hs; simp at hs
  | some x =>
      rcases x with ⟨pfx, h', suf⟩
      have h2 : (licmOnceBody lp.body).2 = some h' := by
        unfold licmOnceBody; rw [hf]
      rw [h2] at hs
      injection hs with hh
      subst hh
      constructor
      · unfold licmOne; rw [hf]
      · unfold licmOne licmOnceBody; rw [hf]

theorem licmOne_eq_of_none (lp : LoopProgram)
    (hs : (licmOnceBody lp.body).2 = none) : licmOne lp = lp := by
  cases hf : findEligible lp.body (defsOf lp.body) [] lp.body with
  | none =>
      unfold licmOne
      rw [hf]
  | some x =>
      rcases x with ⟨pfx, h', suf⟩
      have h2 : (licmOnceBody lp.body).2 = some h' := by
        unfold licmOnceBody; rw [hf]
      rw [h2] at hs; simp at hs

theorem licmOne_sound (lp : LoopProgram) (st : State) (n : Nat)
    (hpure : LoopPureBody lp.body) (hnoheap : LoopNoHeapWrite lp.body) :
    runLoop (n + 1) (execR st (licmOne lp).pre) (licmOne lp).body lp.cond =
      runLoop (n + 1) (execR st lp.pre) lp.body lp.cond := by
  cases hfind : (licmOnceBody lp.body).2 with
  | none =>
      have hl := licmOne_eq_of_none lp hfind
      rw [hl]
  | some h =>
      rcases licmOnceBody_some_spec lp.body h hfind with
        ⟨pfx, suf, hbody, hbody', hok⟩
      have hprebody := licmOne_body_eq_of_some lp h hfind
      rw [hprebody.1, hprebody.2, hbody', hbody]
      rw [execR_append st lp.pre [h]]
      change runLoop (n + 1) (RInstr.run (execR st lp.pre) h) (pfx ++ suf) lp.cond =
        runLoop (n + 1) (execR st lp.pre) (pfx ++ h :: suf) lp.cond
      exact runLoop_hoist_eq n (execR st lp.pre) lp.cond pfx suf h
        (by rw [← hbody]; exact hpure) (by rw [← hbody]; exact hok)

theorem loopPure_append_of_parts {xs ys : List RInstr}
    (hx : LoopPureBody xs) (hy : LoopPureBody ys) : LoopPureBody (xs ++ ys) := by
  intro i hi
  rcases List.mem_append.mp hi with h | h
  · exact hx i h
  · exact hy i h

theorem licmOne_preserves_pure (lp : LoopProgram) (hpure : LoopPureBody lp.body) :
    LoopPureBody (licmOne lp).body := by
  cases hf : findEligible lp.body (defsOf lp.body) [] lp.body with
  | none =>
      unfold licmOne
      rw [hf]
      exact hpure
  | some x =>
      rcases x with ⟨pfx, h, suf⟩
      unfold licmOne
      rw [hf]
      have hspec := findEligible_spec lp.body [] lp.body pfx h suf hf
      rcases hspec with ⟨mid, hp, hbody, hok⟩
      simp only [List.nil_append] at hp
      have hp' : LoopPureBody (mid ++ h :: suf) := by
        rw [← hbody]
        exact hpure
      have hleft : LoopPureBody mid := loopPure_left hp'
      have hmiddle : LoopPureBody (h :: suf) := loopPure_right hp'
      have hright : LoopPureBody suf := loopPure_cons_right hmiddle
      rw [hp]
      exact loopPure_append_of_parts hleft hright

theorem licmOne_preserves_noHeap (lp : LoopProgram) (hno : LoopNoHeapWrite lp.body) :
    LoopNoHeapWrite (licmOne lp).body := by
  cases hf : findEligible lp.body (defsOf lp.body) [] lp.body with
  | none =>
      unfold licmOne
      rw [hf]
      exact hno
  | some x =>
      rcases x with ⟨pfx, h, suf⟩
      unfold licmOne
      rw [hf]
      have hspec := findEligible_spec lp.body [] lp.body pfx h suf hf
      rcases hspec with ⟨mid, hp, hbody, hok⟩
      simp only [List.nil_append] at hp
      rw [hp]
      intro i hi
      apply hno i
      rw [hbody]
      rcases List.mem_append.mp hi with hm | hs
      · exact List.mem_append.mpr (Or.inl hm)
      · exact List.mem_append.mpr (Or.inr (List.mem_cons_of_mem h hs))

theorem licmOne_cond (lp : LoopProgram) : (licmOne lp).cond = lp.cond := by
  unfold licmOne
  cases hf : findEligible lp.body (defsOf lp.body) [] lp.body <;> rfl

def licmIter (lp : LoopProgram) : Nat → LoopProgram
  | 0 => lp
  | n + 1 => licmOne (licmIter lp n)

theorem licmIter_cond (lp : LoopProgram) : ∀ k : Nat, (licmIter lp k).cond = lp.cond := by
  intro k
  induction k with
  | zero => rfl
  | succ k ih =>
      change (licmOne (licmIter lp k)).cond = lp.cond
      rw [licmOne_cond]
      exact ih

theorem licmIter_sound (lp : LoopProgram) (st : State) (n : Nat)
    (hpure : LoopPureBody lp.body) (hno : LoopNoHeapWrite lp.body) :
    runLoop (n + 1) (execR st (licmIter lp 4).pre) (licmIter lp 4).body lp.cond =
      runLoop (n + 1) (execR st lp.pre) lp.body lp.cond := by
  have aux : ∀ (k m : Nat),
      LoopPureBody (licmIter lp k).body ∧ LoopNoHeapWrite (licmIter lp k).body ∧
      (runLoop (m + 1) (execR st (licmIter lp k).pre) (licmIter lp k).body lp.cond =
        runLoop (m + 1) (execR st lp.pre) lp.body lp.cond) := by
    intro k
    induction k with
    | zero =>
        intro m
        exact ⟨hpure, hno, rfl⟩
    | succ k ih =>
        intro m
        rcases ih m with ⟨hp, hn, heq⟩
        refine ⟨licmOne_preserves_pure (licmIter lp k) hp,
          licmOne_preserves_noHeap (licmIter lp k) hn, ?_⟩
        have hc := licmIter_cond lp k
        calc
          runLoop (m + 1) (execR st (licmOne (licmIter lp k)).pre)
              (licmOne (licmIter lp k)).body lp.cond
              = runLoop (m + 1) (execR st (licmOne (licmIter lp k)).pre)
                  (licmOne (licmIter lp k)).body (licmIter lp k).cond := by
                    rw [hc]
          _ = runLoop (m + 1) (execR st (licmIter lp k).pre)
                  (licmIter lp k).body (licmIter lp k).cond :=
                licmOne_sound (licmIter lp k) st m hp hn
          _ = runLoop (m + 1) (execR st (licmIter lp k).pre)
                  (licmIter lp k).body lp.cond := by
                    rw [hc]
          _ = runLoop (m + 1) (execR st lp.pre) lp.body lp.cond := heq
  exact (aux 4 n).2.2

/-! ## `where` generic constraint solving and type substitution -/

inductive Ty where
  | basic (name : String)
  | named (name : String) (args : List Ty)
  | list (t : Ty)
  | array (t : Ty) (n : Nat)
  | map (k v : Ty)
  | tuple (ts : List Ty)
  | union (ts : List Ty)
  | func (args : List Ty) (ret : Ty)
  | channel (t : Ty) (dir : Option String)
  | infer

def typeMentionsVarB (vars : List String) : Ty → Bool
  | .infer => true
  | .basic _ => false
  | .named name args => decide (name ∈ vars) || args.any (typeMentionsVarB vars)
  | .list t => typeMentionsVarB vars t
  | .array t _ => typeMentionsVarB vars t
  | .map k v => typeMentionsVarB vars k || typeMentionsVarB vars v
  | .tuple ts => ts.any (typeMentionsVarB vars)
  | .union ts => ts.any (typeMentionsVarB vars)
  | .func args ret => args.any (typeMentionsVarB vars) || typeMentionsVarB vars ret
  | .channel t _ => typeMentionsVarB vars t

def assocTy (bindings : List (String × Ty)) (name : String) : Option Ty :=
  match bindings with
  | [] => none
  | (k, v) :: rest => if k = name then some v else assocTy rest name

def substituteTypeVars (bindings : List (String × Ty)) : Ty → Ty
  | .basic n => .basic n
  | .infer => .infer
  | .named name args =>
      match assocTy bindings name with
      | some bound => bound
      | none => .named name (args.map (substituteTypeVars bindings))
  | .list t => .list (substituteTypeVars bindings t)
  | .array t n => .array (substituteTypeVars bindings t) n
  | .map k v => .map (substituteTypeVars bindings k) (substituteTypeVars bindings v)
  | .tuple ts => .tuple (ts.map (substituteTypeVars bindings))
  | .union ts => .union (ts.map (substituteTypeVars bindings))
  | .func args ret =>
      .func (args.map (substituteTypeVars bindings)) (substituteTypeVars bindings ret)
  | .channel t d => .channel (substituteTypeVars bindings t) d

theorem substituteTypeVars_no_bind_basic (bindings : List (String × Ty)) (n : String) :
    substituteTypeVars bindings (.basic n) = .basic n := by
  simp [substituteTypeVars]

theorem substituteTypeVars_no_bind_infer (bindings : List (String × Ty)) :
    substituteTypeVars bindings .infer = .infer := by
  simp [substituteTypeVars]

theorem substituteTypeVars_param (name : String) (bound : Ty) :
    substituteTypeVars [(name, bound)] (.named name []) = bound := by
  simp [substituteTypeVars, assocTy]

theorem substituteTypeVars_unbound_named (bindings : List (String × Ty))
    (name : String) (args : List Ty) (h : assocTy bindings name = none) :
    substituteTypeVars bindings (.named name args) =
      .named name (args.map (substituteTypeVars bindings)) := by
  simp [substituteTypeVars, h]

theorem substituteTypeVars_array (bindings : List (String × Ty)) (t : Ty) (n : Nat) :
    substituteTypeVars bindings (.array t n) =
      .array (substituteTypeVars bindings t) n := by
  simp [substituteTypeVars]

theorem substituteTypeVars_channel (bindings : List (String × Ty)) (t : Ty) (dir : Option String) :
    substituteTypeVars bindings (.channel t dir) =
      .channel (substituteTypeVars bindings t) dir := by
  simp [substituteTypeVars]

def ifaceLookup (interfaces : List (String × Bool)) (name : String) : Option Bool :=
  match interfaces with
  | [] => none
  | (k, v) :: rest => if k = name then some v else ifaceLookup rest name

def satisfiesWhereBoundB (interfaces : List (String × Bool)) (vars : List String)
    (param : String) (bound actual : Ty) : Bool :=
  if typeMentionsVarB (param :: vars) actual then true
  else
    match bound with
    | .infer => true
    | .basic b =>
        match actual with
        | .basic a => decide (a = b)
        | _ => false
    | .named iname args =>
        if args = [] then
          match ifaceLookup interfaces iname with
          | some marker =>
              match actual with
              | .named aname _ =>
                  decide (aname = iname ++ "Impl") || decide (aname = iname)
              | .basic b =>
                  marker && (decide (b = "integer") || decide (b = "float") ||
                    decide (b = "string") || decide (b = "character"))
              | _ => false
          | none => true
        else true
    | _ => true

structure WhereConstraint where
  wc_param : String
  wc_bound : Ty

structure ParamSlot where
  p_name : String
  p_type : Ty

def findArg? : List ParamSlot → List (Option Ty) → String → Option (Option Ty)
  | [], _, _ => none
  | _, [], _ => none
  | p :: prest, a :: arest, name =>
      match p.p_type with
      | .named n [] => if n = name then some a else findArg? prest arest name
      | _ => findArg? prest arest name

def concreteArg? (params : List ParamSlot) (args : List (Option Ty))
    (name : String) : Option Ty :=
  match findArg? params args name with
  | some (some actual) => some actual
  | _ => none

def constraintAccepted (interfaces : List (String × Bool)) (vars : List String)
    (wc : WhereConstraint) (params : List ParamSlot) (args : List (Option Ty)) : Bool :=
  match concreteArg? params args wc.wc_param with
  | none => true
  | some actual =>
      if typeMentionsVarB (wc.wc_param :: vars) actual then true
      else satisfiesWhereBoundB interfaces vars wc.wc_param wc.wc_bound actual

def constraintViolated (interfaces : List (String × Bool)) (vars : List String)
    (wc : WhereConstraint) (params : List ParamSlot) (args : List (Option Ty)) : Prop :=
  ∃ actual, concreteArg? params args wc.wc_param = some actual ∧
    typeMentionsVarB (wc.wc_param :: vars) actual = false ∧
    satisfiesWhereBoundB interfaces vars wc.wc_param wc.wc_bound actual = false

theorem constraintAccepted_false_iff (interfaces : List (String × Bool))
    (vars : List String) (wc : WhereConstraint) (params : List ParamSlot)
    (args : List (Option Ty)) :
    constraintAccepted interfaces vars wc params args = false ↔
      constraintViolated interfaces vars wc params args := by
  unfold constraintAccepted constraintViolated
  cases h : concreteArg? params args wc.wc_param with
  | none =>
      constructor
      · intro hf; simp [h] at hf
      · rintro ⟨a, ha, _⟩; simp at ha
  | some actual =>
      cases hb : typeMentionsVarB (wc.wc_param :: vars) actual with
      | true =>
          constructor
          · intro hf; simp [hb] at hf
          · rintro ⟨a, ha, hbf, _⟩
            injection ha with he
            subst he
            simp [hb] at hbf
      | false =>
          cases hs : satisfiesWhereBoundB interfaces vars wc.wc_param wc.wc_bound actual with
          | true =>
              constructor
              · intro hf; simp [hb, hs] at hf
              · rintro ⟨a, ha, _, hsf⟩
                injection ha with he
                subst he
                simp [hs] at hsf
          | false =>
              constructor
              · intro _; exact ⟨actual, rfl, hb, hs⟩
              · intro _
                dsimp only
                simp [hb, hs]

def solveWhere (interfaces : List (String × Bool)) (outerVars typeParams : List String)
    (whereList : List WhereConstraint) (params : List ParamSlot)
    (args : List (Option Ty)) : Bool :=
  whereList.all (fun wc =>
    constraintAccepted interfaces (outerVars ++ typeParams) wc params args)

def WhereAllOk (interfaces : List (String × Bool)) (outerVars typeParams : List String)
    (whereList : List WhereConstraint) (params : List ParamSlot)
    (args : List (Option Ty)) : Prop :=
  ∀ wc ∈ whereList, ¬ constraintViolated interfaces (outerVars ++ typeParams)
    wc params args

theorem solveWhere_accept_sound (interfaces : List (String × Bool))
    (outerVars typeParams : List String) (whereList : List WhereConstraint)
    (params : List ParamSlot) (args : List (Option Ty))
    (h : solveWhere interfaces outerVars typeParams whereList params args = true) :
    WhereAllOk interfaces outerVars typeParams whereList params args := by
  intro wc hmem hv
  have hall := (List.all_eq_true.mp h) wc hmem
  have hfalse : constraintAccepted interfaces (outerVars ++ typeParams) wc params args = false :=
    (constraintAccepted_false_iff interfaces (outerVars ++ typeParams) wc params args).mpr hv
  rw [hall] at hfalse
  simp at hfalse

theorem solveWhere_reject_complete (interfaces : List (String × Bool))
    (outerVars typeParams : List String) (whereList : List WhereConstraint)
    (params : List ParamSlot) (args : List (Option Ty))
    (h : ∃ wc ∈ whereList, constraintViolated interfaces (outerVars ++ typeParams)
      wc params args) :
    solveWhere interfaces outerVars typeParams whereList params args = false := by
  rcases h with ⟨wc, hmem, hv⟩
  have hfalse : constraintAccepted interfaces (outerVars ++ typeParams) wc params args = false :=
    (constraintAccepted_false_iff interfaces (outerVars ++ typeParams) wc params args).mpr hv
  have hex : ∃ x ∈ whereList, ¬ constraintAccepted interfaces (outerVars ++ typeParams)
      x params args = true :=
    ⟨wc, hmem, by rw [hfalse]; simp⟩
  exact (List.all_eq_false.mpr hex)

theorem satisfiesWhereBound_basic_iff (interfaces : List (String × Bool))
    (vars : List String) (param : String) (b : String) (actual : Ty)
    (hconc : typeMentionsVarB (param :: vars) actual = false) :
    satisfiesWhereBoundB interfaces vars param (.basic b) actual = true ↔
      actual = .basic b := by
  cases actual with
  | basic a =>
      simp [satisfiesWhereBoundB, hconc]
  | named _ _ => simp [satisfiesWhereBoundB, hconc]
  | list _ => simp [satisfiesWhereBoundB, hconc]
  | array _ _ => simp [satisfiesWhereBoundB, hconc]
  | map _ _ => simp [satisfiesWhereBoundB, hconc]
  | tuple _ => simp [satisfiesWhereBoundB, hconc]
  | union _ => simp [satisfiesWhereBoundB, hconc]
  | func _ _ => simp [satisfiesWhereBoundB, hconc]
  | channel _ _ => simp [satisfiesWhereBoundB, hconc]
  | infer => simp [typeMentionsVarB] at hconc

/-! ## Seven `where` call-site families (mirrors lower.ml) -/

inductive CallSiteKind where
  | functionDirect
  | recordConstructor
  | choiceVariantDirect
  | choiceVariantModuleQualified
  | moduleFunction
  | moduleRecord
  | recordMethod

def callSiteKinds : List CallSiteKind :=
  [ .functionDirect, .recordConstructor, .choiceVariantDirect,
    .choiceVariantModuleQualified, .moduleFunction, .moduleRecord, .recordMethod ]

theorem callSiteKinds_length : callSiteKinds.length = 7 := rfl

theorem callSiteKinds_complete : ∀ k : CallSiteKind, k ∈ callSiteKinds := by
  intro k
  cases k <;> simp [callSiteKinds]

def callSiteCheck (interfaces : List (String × Bool)) (outerVars typeParams : List String)
    (whereList : List WhereConstraint) (params : List ParamSlot)
    (args : List (Option Ty)) (_k : CallSiteKind) : Bool :=
  solveWhere interfaces outerVars typeParams whereList params args

theorem callSiteCheck_eq_solveWhere (interfaces : List (String × Bool))
    (outerVars typeParams : List String) (whereList : List WhereConstraint)
    (params : List ParamSlot) (args : List (Option Ty)) (k : CallSiteKind) :
    callSiteCheck interfaces outerVars typeParams whereList params args k =
      solveWhere interfaces outerVars typeParams whereList params args := rfl

theorem sevenCallSites_sound (interfaces : List (String × Bool))
    (outerVars typeParams : List String) (whereList : List WhereConstraint)
    (params : List ParamSlot) (args : List (Option Ty)) (k : CallSiteKind)
    (h : callSiteCheck interfaces outerVars typeParams whereList params args k = true) :
    WhereAllOk interfaces outerVars typeParams whereList params args := by
  exact solveWhere_accept_sound interfaces outerVars typeParams whereList params args h

/-! ## Composition of the eight CFG passes and LICM -/

theorem rLabelsUnique_map_of_label {bs : List RBlock} (g : RBlock → RBlock)
    (hg : ∀ b, (g b).label = b.label) :
    ((bs.map g).map RBlock.label).Nodup ↔ (bs.map RBlock.label).Nodup := by
  have hmap : (bs.map g).map RBlock.label = bs.map RBlock.label := by
    rw [List.map_map]
    exact XDesign.FTLC.map_congr_mem (fun b _ => hg b)
  rw [hmap]

theorem nodup_map_filter_R (bs : List RBlock) (P : RBlock → Bool)
    (hn : (bs.map RBlock.label).Nodup) :
    ((bs.filter P).map RBlock.label).Nodup := by
  induction bs with
  | nil => simp
  | cons x rest ih =>
      have hnd := List.nodup_cons.mp hn
      by_cases hpx : P x = true
      · rw [List.filter_cons, if_pos hpx]
        simp only [List.map, List.nodup_cons]
        constructor
        · intro hmem
          rcases List.mem_map.mp hmem with ⟨z, hz, hzx⟩
          have hzrest : z ∈ rest := (List.mem_filter.mp hz).1
          apply hnd.1
          rw [← hzx]
          exact List.mem_map_of_mem hzrest
        · exact ih hnd.2
      · have hpxf : P x = false := by
          cases h : P x <;> simp_all
        rw [List.filter_cons, if_neg hpx]
        exact ih hnd.2

theorem rLabelsUnique_unreachableElim (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (unreachableElim p) := by
  unfold RLabelsUnique unreachableElim
  exact nodup_map_filter_R p.blocks (rKeepBlock p) hn

theorem rLabelsUnique_localConstFold (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (localConstFold p) := by
  unfold RLabelsUnique localConstFold
  exact (rLabelsUnique_map_of_label localConstFoldBlock (fun _ => rfl)).mpr hn

theorem rLabelsUnique_copyProp (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (copyProp p) := by
  unfold RLabelsUnique copyProp
  exact (rLabelsUnique_map_of_label copyPropBlock (fun _ => rfl)).mpr hn

theorem rLabelsUnique_cse (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (cse p) := by
  unfold RLabelsUnique cse
  exact (rLabelsUnique_map_of_label cseBlock (fun _ => rfl)).mpr hn

theorem rLabelsUnique_simplifyBranches (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (simplifyBranches p) := by
  unfold RLabelsUnique simplifyBranches
  exact (rLabelsUnique_map_of_label simplifyBranchesBlock (fun _ => rfl)).mpr hn

theorem rLabelsUnique_nopElim (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (nopElim p) := by
  unfold RLabelsUnique nopElim
  exact (rLabelsUnique_map_of_label nopElimBlock (fun _ => rfl)).mpr hn

theorem rLabelsUnique_deadPure (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (deadPure p) := by
  unfold RLabelsUnique deadPure
  exact (rLabelsUnique_map_of_label (deadPureBlock (allReads p)) (fun _ => rfl)).mpr hn

theorem rLabelsUnique_fallthroughJump (p : RProgram) (hn : RLabelsUnique p) :
    RLabelsUnique (fallthroughJump p) := by
  unfold RLabelsUnique fallthroughJump
  rw [fallthroughBlocks_eq_map p.blocks hn]
  have hlabels : (p.blocks.map (fun b => fallthroughBlock (rNextLabelAfter p.blocks b.label) b)).map
      RBlock.label = p.blocks.map RBlock.label := by
    rw [List.map_map]
    exact XDesign.FTLC.map_congr_mem (fun b _ => rfl)
  rw [hlabels]
  exact hn

noncomputable def optPipelineLocal8 (p : RProgram) : RProgram :=
  let q1 := unreachableElim p
  let q2 := localConstFold q1
  let q3 := copyProp q2
  let q4 := cse q3
  let q5 := simplifyBranches q4
  let q6 := nopElim q5
  let q7 := deadPure q6
  fallthroughJump q7

theorem optPipelineLocal8_sound (p : RProgram) (hwf : RWellFormed p)
    (fuel : Nat) (st : State) :
    rRun (optPipelineLocal8 p) fuel st = rRun p fuel st := by
  unfold optPipelineLocal8
  dsimp only
  let q1 := unreachableElim p
  let q2 := localConstFold q1
  let q3 := copyProp q2
  let q4 := cse q3
  let q5 := simplifyBranches q4
  let q6 := nopElim q5
  let q7 := deadPure q6
  change rRun (fallthroughJump q7) fuel st = rRun p fuel st
  have hn0 : RLabelsUnique q1 := rLabelsUnique_unreachableElim p hwf.nodup
  have hn1 : RLabelsUnique q2 := rLabelsUnique_localConstFold q1 hn0
  have hn2 : RLabelsUnique q3 := rLabelsUnique_copyProp q2 hn1
  have hn3 : RLabelsUnique q4 := rLabelsUnique_cse q3 hn2
  have hn4 : RLabelsUnique q5 := rLabelsUnique_simplifyBranches q4 hn3
  have hn5 : RLabelsUnique q6 := rLabelsUnique_nopElim q5 hn4
  have hn6 : RLabelsUnique q7 := rLabelsUnique_deadPure q6 hn5
  exact (fallthroughJump_sound q7 hn6 fuel st).trans
    ((deadPure_sound q6 fuel st).trans
      ((nopElim_sound q5 fuel st).trans
        ((simplifyBranches_sound q4 fuel st).trans
          ((cse_sound q3 fuel st).trans
            ((copyProp_sound q2 fuel st).trans
              ((localConstFold_sound q1 fuel st).trans
                (unreachableElim_sound p hwf fuel st)))))))

def licmPass (lp : LoopProgram) : LoopProgram := licmIter lp 4

theorem licmPass_sound (lp : LoopProgram) (st : State) (n : Nat)
    (hpure : LoopPureBody lp.body) (hnoheap : LoopNoHeapWrite lp.body) :
    runLoop (n + 1) (execR st (licmPass lp).pre) (licmPass lp).body lp.cond =
      runLoop (n + 1) (execR st lp.pre) lp.body lp.cond :=
  licmIter_sound lp st n hpure hnoheap

end XDesign.FTLCFull
