/-
  XDesign.FTLCPipelineSoundness
  ------------------------------
  Formal model of an FTLC-style multi-level IR pipeline
  (HIR -> MIR -> SSA -> LIR -> XIR) and the six core optimization passes:

    * nop_elim
    * unreachable_elim
    * fallthrough_jump
    * local_const_fold
    * simplify_branches
    * dead_pure

  The executable core is a block CFG with slot environment `Nat -> Int`.
  The proofs establish:
    * semantic preservation for each pass and for their composition;
    * determinism of the evaluator and of the optimizer transforms;
    * semantic preservation for every level lowering, ending at XIR.

  Only Lean core Init is used.  No sorry, admit, custom axiom or native_decide.
-/

namespace XDesign.FTLC

/-! ## Core values, environments and expressions -/

abbrev Val := Int
abbrev Env := List (Nat × Int)

def lookup : Env → Nat → Int
  | [], _ => 0
  | (k, v) :: rest, x => if k = x then v else lookup rest x

def set (env : Env) (x : Nat) (v : Int) : Env := (x, v) :: env

theorem lookup_set_same (env : Env) (x : Nat) (v : Int) :
    lookup (set env x v) x = v := by
  simp [lookup, set]

theorem lookup_set_other (env : Env) (x y : Nat) (v : Int) (h : y ≠ x) :
    lookup (set env x v) y = lookup env y := by
  have hxy : x ≠ y := fun h' => h h'.symm
  simp [lookup, set, hxy]

inductive Expr where
  | const : Int → Expr
  | var : Nat → Expr
  | add : Expr → Expr → Expr
  | sub : Expr → Expr → Expr
  | mul : Expr → Expr → Expr
  | eq : Expr → Expr → Expr
  | lt : Expr → Expr → Expr
  | not : Expr → Expr
  | and : Expr → Expr → Expr
  | or : Expr → Expr → Expr
  deriving DecidableEq, Repr

def eval (env : Env) : Expr → Int
  | .const n => n
  | .var x => lookup env x
  | .add a b => eval env a + eval env b
  | .sub a b => eval env a - eval env b
  | .mul a b => eval env a * eval env b
  | .eq a b => if eval env a = eval env b then 1 else 0
  | .lt a b => if eval env a < eval env b then 1 else 0
  | .not a => if eval env a = 0 then 1 else 0
  | .and a b => if eval env a = 0 then 0 else (if eval env b = 0 then 0 else 1)
  | .or a b => if eval env a = 0 then (if eval env b = 0 then 0 else 1) else 1

def Expr.simplify : Expr → Expr
  | .const n => .const n
  | .var x => .var x
  | .add a b =>
      match a.simplify, b.simplify with
      | .const x, .const y => .const (x + y)
      | a', b' => .add a' b'
  | .sub a b =>
      match a.simplify, b.simplify with
      | .const x, .const y => .const (x - y)
      | a', b' => .sub a' b'
  | .mul a b =>
      match a.simplify, b.simplify with
      | .const x, .const y => .const (x * y)
      | a', b' => .mul a' b'
  | .eq a b =>
      match a.simplify, b.simplify with
      | .const x, .const y => .const (if x = y then 1 else 0)
      | a', b' => .eq a' b'
  | .lt a b =>
      match a.simplify, b.simplify with
      | .const x, .const y => .const (if x < y then 1 else 0)
      | a', b' => .lt a' b'
  | .not a =>
      match a.simplify with
      | .const x => .const (if x = 0 then 1 else 0)
      | a' => .not a'
  | .and a b =>
      match a.simplify, b.simplify with
      | .const x, .const y => .const (if x = 0 then 0 else (if y = 0 then 0 else 1))
      | a', b' => .and a' b'
  | .or a b =>
      match a.simplify, b.simplify with
      | .const x, .const y => .const (if x = 0 then (if y = 0 then 0 else 1) else 1)
      | a', b' => .or a' b'

theorem eval_simplify (env : Env) (e : Expr) :
    eval env e.simplify = eval env e := by
  induction e with
  | const n => rfl
  | var x => rfl
  | add a b iha ihb =>
      change eval env (match a.simplify, b.simplify with
          | .const x, .const y => .const (x + y)
          | a', b' => .add a' b') = eval env a + eval env b
      rw [← iha, ← ihb]
      cases h1 : a.simplify <;> cases h2 : b.simplify <;>
        simp [eval, h1, h2] <;> try rfl
  | sub a b iha ihb =>
      change eval env (match a.simplify, b.simplify with
          | .const x, .const y => .const (x - y)
          | a', b' => .sub a' b') = eval env a - eval env b
      rw [← iha, ← ihb]
      cases h1 : a.simplify <;> cases h2 : b.simplify <;>
        simp [eval, h1, h2] <;> try rfl
  | mul a b iha ihb =>
      change eval env (match a.simplify, b.simplify with
          | .const x, .const y => .const (x * y)
          | a', b' => .mul a' b') = eval env a * eval env b
      rw [← iha, ← ihb]
      cases h1 : a.simplify <;> cases h2 : b.simplify <;>
        simp [eval, h1, h2] <;> try rfl
  | eq a b iha ihb =>
      change eval env (match a.simplify, b.simplify with
          | .const x, .const y => .const (if x = y then 1 else 0)
          | a', b' => .eq a' b') =
        if eval env a = eval env b then 1 else 0
      rw [← iha, ← ihb]
      cases h1 : a.simplify <;> cases h2 : b.simplify <;>
        simp [eval, h1, h2] <;> try rfl
  | lt a b iha ihb =>
      change eval env (match a.simplify, b.simplify with
          | .const x, .const y => .const (if x < y then 1 else 0)
          | a', b' => .lt a' b') =
        if eval env a < eval env b then 1 else 0
      rw [← iha, ← ihb]
      cases h1 : a.simplify <;> cases h2 : b.simplify <;>
        simp [eval, h1, h2] <;> try rfl
  | not a iha =>
      change eval env (match a.simplify with
          | .const x => .const (if x = 0 then 1 else 0)
          | a' => .not a') = (if eval env a = 0 then 1 else 0)
      rw [← iha]
      cases h1 : a.simplify <;> simp [eval, h1] <;> try rfl
  | and a b iha ihb =>
      change eval env (match a.simplify, b.simplify with
          | .const x, .const y => .const (if x = 0 then 0 else (if y = 0 then 0 else 1))
          | a', b' => .and a' b') =
        (if eval env a = 0 then 0 else (if eval env b = 0 then 0 else 1))
      rw [← iha, ← ihb]
      cases h1 : a.simplify <;> cases h2 : b.simplify <;>
        simp [eval, h1, h2] <;> try rfl
  | or a b iha ihb =>
      change eval env (match a.simplify, b.simplify with
          | .const x, .const y => .const (if x = 0 then (if y = 0 then 0 else 1) else 1)
          | a', b' => .or a' b') =
        (if eval env a = 0 then (if eval env b = 0 then 0 else 1) else 1)
      rw [← iha, ← ihb]
      cases h1 : a.simplify <;> cases h2 : b.simplify <;>
        simp [eval, h1, h2] <;> try rfl

def Expr.uses : Expr → List Nat
  | .const _ => []
  | .var x => [x]
  | .add a b => a.uses ++ b.uses
  | .sub a b => a.uses ++ b.uses
  | .mul a b => a.uses ++ b.uses
  | .eq a b => a.uses ++ b.uses
  | .lt a b => a.uses ++ b.uses
  | .not a => a.uses
  | .and a b => a.uses ++ b.uses
  | .or a b => a.uses ++ b.uses

theorem eval_congr {env1 env2 : Env} {e : Expr}
    (h : ∀ x ∈ e.uses, lookup env1 x = lookup env2 x) :
    eval env1 e = eval env2 e := by
  induction e with
  | const n => rfl
  | var x => exact h x (by simp [Expr.uses])
  | add a b iha ihb =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      have hb : ∀ x ∈ b.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha, ihb hb]
  | sub a b iha ihb =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      have hb : ∀ x ∈ b.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha, ihb hb]
  | mul a b iha ihb =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      have hb : ∀ x ∈ b.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha, ihb hb]
  | eq a b iha ihb =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      have hb : ∀ x ∈ b.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha, ihb hb]
  | lt a b iha ihb =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      have hb : ∀ x ∈ b.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha, ihb hb]
  | not a iha =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha]
  | and a b iha ihb =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      have hb : ∀ x ∈ b.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha, ihb hb]
  | or a b iha ihb =>
      have ha : ∀ x ∈ a.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      have hb : ∀ x ∈ b.uses, lookup env1 x = lookup env2 x :=
        fun x hx => h x (by simp [Expr.uses, hx])
      simp [eval, iha ha, ihb hb]

/-! ## Core CFG instructions, terminators and blocks -/

inductive Instr where
  | nop
  | assign : Nat → Expr → Instr
  | emit : Expr → Instr
  deriving DecidableEq, Repr

def Instr.reads : Instr → List Nat
  | .nop => []
  | .assign _ e => e.uses
  | .emit e => e.uses

inductive Term where
  | jump : Nat → Term
  | branch : Expr → Nat → Nat → Term
  | ret : Expr → Term
  | fallthrough : Term
  | halt : Term
  deriving DecidableEq, Repr

def Term.reads : Term → List Nat
  | .jump _ => []
  | .branch c _ _ => c.uses
  | .ret e => e.uses
  | .fallthrough => []
  | .halt => []

structure Block where
  label : Nat
  instrs : List Instr
  term : Term
  deriving DecidableEq, Repr

structure Program where
  blocks : List Block
  entry : Nat
  deriving DecidableEq, Repr

def findBlock? : List Block → Nat → Option Block
  | [], _ => none
  | b :: bs, l => if b.label = l then some b else findBlock? bs l

def nextAfter? : List Block → Nat → Option Block
  | [], _ => none
  | [_], _ => none
  | b :: c :: rest, l =>
      if b.label = l then some c else nextAfter? (c :: rest) l

def nextLabelAfter (blocks : List Block) (l : Nat) : Option Nat :=
  (nextAfter? blocks l).map Block.label

theorem findBlock?_label {bs : List Block} {l : Nat} {b : Block}
    (h : findBlock? bs l = some b) : b.label = l := by
  induction bs with
  | nil => simp [findBlock?] at h
  | cons x xs ih =>
      simp only [findBlock?] at h
      split at h
      · injection h with hb; subst hb; assumption
      · exact ih h

theorem findBlock?_mem {bs : List Block} {l : Nat} {b : Block}
    (h : findBlock? bs l = some b) : b ∈ bs := by
  induction bs with
  | nil => simp [findBlock?] at h
  | cons x xs ih =>
      simp only [findBlock?] at h
      split at h
      · injection h with hb; subst hb; simp
      · exact List.mem_cons_of_mem x (ih h)

theorem findBlock?_eq_some_of_mem_nodup {bs : List Block} {b : Block}
    (hn : (bs.map Block.label).Nodup) (hm : b ∈ bs) :
    findBlock? bs b.label = some b := by
  induction bs with
  | nil => simp at hm
  | cons x xs ih =>
      have hnd : x.label ∉ xs.map Block.label ∧ (xs.map Block.label).Nodup := by
        simpa using hn
      rw [findBlock?]
      by_cases hx : x.label = b.label
      · have hxb : x = b := by
          cases hm with
          | head => rfl
          | tail _ hmem =>
              exfalso
              apply hnd.1
              have hbmap : b.label ∈ xs.map Block.label := List.mem_map_of_mem hmem
              simpa [hx] using hbmap
        subst hxb
        simp
      · have hmem : b ∈ xs := by
          cases hm with
          | head => exact False.elim (hx rfl)
          | tail _ hmem => exact hmem
        have hfind := ih hnd.2 hmem
        simp [hx, hfind]

theorem findBlock?_exists_of_mem_nodup {bs : List Block} {l : Nat}
    (hn : (bs.map Block.label).Nodup) (hmem : ∃ c ∈ bs, c.label = l) :
    ∃ b, findBlock? bs l = some b := by
  rcases hmem with ⟨c, hc, hcl⟩
  refine ⟨c, ?_⟩
  rw [← hcl]
  exact findBlock?_eq_some_of_mem_nodup hn hc

def succLabels (p : Program) (b : Block) : List Nat :=
  match b.term with
  | .jump l => [l]
  | .branch _ t f => [t, f]
  | .ret _ => []
  | .fallthrough =>
      match nextAfter? p.blocks b.label with
      | some c => [c.label]
      | none => []
  | .halt => []

def LabelsUnique (p : Program) : Prop :=
  (p.blocks.map Block.label).Nodup

structure WellFormed (p : Program) : Prop where
  nodup : LabelsUnique p
  entry : ∃ b ∈ p.blocks, b.label = p.entry
  targets : ∀ b ∈ p.blocks, ∀ l ∈ succLabels p b, ∃ c ∈ p.blocks, c.label = l

theorem wf_entry_exists (p : Program) (hwf : WellFormed p) :
    ∃ b, findBlock? p.blocks p.entry = some b := by
  rcases hwf.entry with ⟨b, hb, hbl⟩
  refine ⟨b, ?_⟩
  rw [← hbl]
  exact findBlock?_eq_some_of_mem_nodup hwf.nodup hb

/-! ## Operational semantics -/

def execInstrs : Env → List Int → List Instr → Env × List Int
  | env, tr, [] => (env, tr)
  | env, tr, .nop :: rest => execInstrs env tr rest
  | env, tr, .assign dst rhs :: rest =>
      execInstrs (set env dst (eval env rhs)) tr rest
  | env, tr, .emit e :: rest =>
      execInstrs env (tr ++ [eval env e]) rest

inductive TermOutcome where
  | ret : Int → TermOutcome
  | goto : Nat → TermOutcome
  | stop : TermOutcome
  deriving DecidableEq, Repr

def Term.outcome (next : Option Nat) (env : Env) : Term → TermOutcome
  | .jump l => .goto l
  | .branch c t f => .goto (if eval env c ≠ 0 then t else f)
  | .ret e => .ret (eval env e)
  | .fallthrough =>
      match next with
      | some l => .goto l
      | none => .stop
  | .halt => .stop

mutual
  def runStep (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
      (o : TermOutcome) : Option (List Int × Int) :=
    match o with
    | .ret v => some (tr, v)
    | .stop => none
    | .goto l =>
        match fuel with
        | 0 => none
        | n + 1 =>
            match findBlock? p.blocks l with
            | some nb => runFuel n p env tr nb
            | none => none

  def runFuel (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
      (b : Block) : Option (List Int × Int) :=
    runStep fuel p (execInstrs env tr b.instrs).1 (execInstrs env tr b.instrs).2
      (b.term.outcome (nextLabelAfter p.blocks b.label)
        (execInstrs env tr b.instrs).1)
end

def run (p : Program) (fuel : Nat) (env : Env) : Option (List Int × Int) :=
  match findBlock? p.blocks p.entry with
  | some b => runFuel fuel p env [] b
  | none => none

theorem runFuel_unique {fuel : Nat} {p : Program} {env : Env} {trace : List Int}
    {b : Block} {r1 r2 : List Int × Int}
    (h1 : runFuel fuel p env trace b = some r1)
    (h2 : runFuel fuel p env trace b = some r2) : r1 = r2 := by
  rw [h1] at h2
  injection h2

theorem run_unique {p : Program} {fuel : Nat} {env : Env}
    {r1 r2 : List Int × Int}
    (h1 : run p fuel env = some r1) (h2 : run p fuel env = some r2) : r1 = r2 := by
  unfold run at h1 h2
  split at h1
  · rename_i b hb
    split at h2
    · rename_i b2 hb2
      rw [hb] at hb2
      injection hb2 with hb_eq
      subst hb_eq
      exact runFuel_unique h1 h2
    · simp at h2
  · simp at h1


/-! ## Generic block-map lookup lemmas -/

theorem map_congr_mem {α β : Type} {f g : α → β} {xs : List α}
    (h : ∀ x ∈ xs, f x = g x) : xs.map f = xs.map g := by
  induction xs with
  | nil => rfl
  | cons x rest ih =>
      simp only [List.map]
      rw [h x (by simp)]
      have hrest : ∀ y ∈ rest, f y = g y := fun y hy => h y (by simp [hy])
      rw [ih hrest]

theorem findBlock?_map_of_label {g : Block → Block} {bs : List Block}
    (hg : ∀ b, (g b).label = b.label) (l : Nat) :
    findBlock? (bs.map g) l = (findBlock? bs l).map g := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      simp only [List.map, findBlock?]
      rw [hg b]
      by_cases h : b.label = l
      · simp [h]
      · simp [h, ih]

theorem nextLabelAfter_map_of_label {g : Block → Block} {bs : List Block}
    (hg : ∀ b, (g b).label = b.label) (l : Nat) :
    nextLabelAfter (bs.map g) l = nextLabelAfter bs l := by
  induction bs generalizing l with
  | nil => rfl
  | cons b rest ih =>
      cases rest with
      | nil =>
          simp [nextLabelAfter, nextAfter?]
      | cons c tail =>
          simp only [nextLabelAfter, List.map, nextAfter?]
          rw [hg b]
          by_cases h : b.label = l
          · simp [h, hg c]
          · simp only [h, ↓reduceIte]
            simpa [nextLabelAfter, List.map] using ih l
/-! ## Generic block-map semantic preservation -/

theorem runFuel_map_g (fuel : Nat) (p q : Program) (g : Block → Block)
    (hblocks : q.blocks = p.blocks.map g)
    (hg : ∀ b, (g b).label = b.label)
    (hinstr : ∀ b env tr,
      execInstrs env tr (g b).instrs = execInstrs env tr b.instrs)
    (hout : ∀ b env,
      (g b).term.outcome (nextLabelAfter p.blocks b.label) env =
        b.term.outcome (nextLabelAfter p.blocks b.label) env)
    (env : Env) (tr : List Int) (b : Block)
    (hb : findBlock? p.blocks b.label = some b) :
    runFuel fuel q env tr (g b) = runFuel fuel p env tr b := by
  have hnaAll : ∀ b, nextLabelAfter q.blocks (g b).label =
      nextLabelAfter p.blocks b.label := by
    intro b
    rw [hblocks, hg]
    exact nextLabelAfter_map_of_label hg b.label
  have hfind : ∀ l, findBlock? q.blocks l = (findBlock? p.blocks l).map g := by
    intro l
    rw [hblocks]
    exact findBlock?_map_of_label hg l
  induction fuel generalizing b env tr with
  | zero =>
      unfold runFuel
      rw [hinstr b env tr, hnaAll b, hout b (execInstrs env tr b.instrs).1]
      generalize b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env tr b.instrs).1 = o
      cases o with
      | ret v => simp [runStep]
      | stop => simp [runStep]
      | goto l => simp [runStep]
  | succ n ih =>
      unfold runFuel
      rw [hinstr b env tr, hnaAll b, hout b (execInstrs env tr b.instrs).1]
      generalize b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env tr b.instrs).1 = o
      cases o with
      | ret v => simp [runStep]
      | stop => simp [runStep]
      | goto l =>
          simp only [runStep]
          cases hfl : findBlock? p.blocks l with
          | none =>
              have hq : findBlock? q.blocks l = none := by rw [hfind l]; simp [hfl]
              rw [hq]
          | some nb =>
              have hq : findBlock? q.blocks l = some (g nb) := by
                rw [hfind l]; simp [hfl]
              have hnb : nb.label = l := findBlock?_label hfl
              have hnb_self : findBlock? p.blocks nb.label = some nb := by
                rw [hnb]; exact hfl
              rw [hq]
              exact ih (execInstrs env tr b.instrs).1
                (execInstrs env tr b.instrs).2 nb hnb_self

def simplifyInstr : Instr → Instr
  | .nop => .nop
  | .assign d e => .assign d e.simplify
  | .emit e => .emit e.simplify

def simplifyTerm : Term → Term
  | .jump l => .jump l
  | .branch c t f => .branch c.simplify t f
  | .ret e => .ret e.simplify
  | .fallthrough => .fallthrough
  | .halt => .halt

def Expr.asConst? : Expr → Option Int
  | .const v => some v
  | _ => none

theorem eval_asConst (env : Env) {e : Expr} {v : Int}
    (h : e.asConst? = some v) : eval env e = v := by
  cases e <;> simp [Expr.asConst?] at h
  subst h; rfl

/-! ## Outcome lemmas for term transformations -/

theorem outcome_simplifyTerm (next : Option Nat) (env : Env) (t : Term) :
    (simplifyTerm t).outcome next env = t.outcome next env := by
  cases t with
  | jump l => rfl
  | ret e => simp [simplifyTerm, Term.outcome, eval_simplify]
  | fallthrough => rfl
  | halt => rfl
  | branch c a b => simp [simplifyTerm, Term.outcome, eval_simplify]

def simplifyBranchTerm : Term → Term
  | .branch c t f =>
      let c' := c.simplify
      match c'.asConst? with
      | some v => if v = 0 then .jump f else .jump t
      | none => if t = f then .jump t else .branch c' t f
  | t => t

theorem outcome_simplifyBranchTerm (next : Option Nat) (env : Env) (t : Term) :
    (simplifyBranchTerm t).outcome next env = t.outcome next env := by
  cases t with
  | jump l => rfl
  | ret e => rfl
  | fallthrough => rfl
  | halt => rfl
  | branch c a b =>
      unfold simplifyBranchTerm
      have hc : eval env c.simplify = eval env c := eval_simplify env c
      cases h : (c.simplify).asConst? with
      | some v =>
          have hv : eval env c = v := by
            rw [← hc]
            exact eval_asConst env h
          by_cases hv0 : v = 0
          · have hvc : eval env c = 0 := by rw [hv, hv0]
            simp [Term.outcome, h, hv, hv0, hvc]
          · have hvc : eval env c ≠ 0 := by rw [hv]; exact hv0
            simp [Term.outcome, h, hv, hv0, hvc]
      | none =>
          by_cases hab : a = b
          · simp [Term.outcome, h, hab, hc]
          · simp [Term.outcome, h, hab, hc]

def fallthroughTerm (next : Option Nat) : Term → Term
  | .jump l =>
      match next with
      | some n => if l = n then .fallthrough else .jump l
      | none => .jump l
  | t => t

theorem outcome_fallthroughTerm (next : Option Nat) (env : Env) (t : Term) :
    (fallthroughTerm next t).outcome next env = t.outcome next env := by
  cases t with
  | jump l =>
      cases next with
      | none => simp [fallthroughTerm, Term.outcome]
      | some n =>
          by_cases h : l = n
          · simp [fallthroughTerm, Term.outcome, h]
          · simp [fallthroughTerm, Term.outcome, h]
  | branch c a b => rfl
  | ret e => rfl
  | fallthrough => rfl
  | halt => rfl

/-! ## Pass 1: nop_elim -/

def isNotNop : Instr → Bool
  | .nop => false
  | _ => true

def nopElimBlock (b : Block) : Block :=
  { b with instrs := b.instrs.filter isNotNop }

def nopElim (p : Program) : Program :=
  { p with blocks := p.blocks.map nopElimBlock }

theorem execInstrs_filter_nop (xs : List Instr) (env : Env) (tr : List Int) :
    execInstrs env tr (xs.filter isNotNop) = execInstrs env tr xs := by
  induction xs generalizing env tr with
  | nil => rfl
  | cons i rest ih =>
      cases i with
      | nop => simp [isNotNop, List.filter, execInstrs, ih]
      | assign d e =>
          have hn : isNotNop (Instr.assign d e) = true := rfl
          simp [List.filter, hn, execInstrs, ih]
      | emit e =>
          have hn : isNotNop (Instr.emit e) = true := rfl
          simp [List.filter, hn, execInstrs, ih]

theorem runFuel_nopElim (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
    (b : Block) (hb : findBlock? p.blocks b.label = some b) :
    runFuel fuel (nopElim p) env tr (nopElimBlock b) =
      runFuel fuel p env tr b := by
  exact runFuel_map_g fuel p (nopElim p) nopElimBlock rfl
    (fun _ => rfl)
    (fun b env tr => execInstrs_filter_nop b.instrs env tr)
    (fun b env => rfl)
    env tr b hb

theorem nopElim_sound (p : Program) (fuel : Nat) (env : Env) :
    run (nopElim p) fuel env = run p fuel env := by
  unfold run nopElim
  rw [findBlock?_map_of_label (g := nopElimBlock) (fun _ => rfl) p.entry]
  cases hfind : findBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : findBlock? p.blocks b.label = some b := by
        have hbl := findBlock?_label hfind
        rw [hbl]; exact hfind
      exact runFuel_nopElim fuel p env [] b hb

/-! ## Pass 2: local_const_fold -/

def localConstFoldBlock (b : Block) : Block :=
  { b with instrs := b.instrs.map simplifyInstr, term := simplifyTerm b.term }

def localConstFold (p : Program) : Program :=
  { p with blocks := p.blocks.map localConstFoldBlock }

theorem execInstrs_map_simplify (xs : List Instr) (env : Env) (tr : List Int) :
    execInstrs env tr (xs.map simplifyInstr) =
      execInstrs env tr xs := by
  induction xs generalizing env tr with
  | nil => rfl
  | cons i rest ih =>
      cases i with
      | nop => simp [simplifyInstr, execInstrs, ih]
      | assign d e =>
          simp [simplifyInstr, execInstrs, eval_simplify, ih]
      | emit e =>
          simp [simplifyInstr, execInstrs, eval_simplify, ih]

theorem runFuel_localConstFold (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
    (b : Block) (hb : findBlock? p.blocks b.label = some b) :
    runFuel fuel (localConstFold p) env tr (localConstFoldBlock b) =
      runFuel fuel p env tr b := by
  exact runFuel_map_g fuel p (localConstFold p) localConstFoldBlock rfl
    (fun _ => rfl)
    (fun b env tr => execInstrs_map_simplify b.instrs env tr)
    (fun b env => outcome_simplifyTerm (nextLabelAfter p.blocks b.label) env b.term)
    env tr b hb

theorem localConstFold_sound (p : Program) (fuel : Nat) (env : Env) :
    run (localConstFold p) fuel env = run p fuel env := by
  unfold run localConstFold
  rw [findBlock?_map_of_label (g := localConstFoldBlock) (fun _ => rfl) p.entry]
  cases hfind : findBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : findBlock? p.blocks b.label = some b := by
        have hbl := findBlock?_label hfind
        rw [hbl]; exact hfind
      exact runFuel_localConstFold fuel p env [] b hb

/-! ## Pass 3: simplify_branches -/

def simplifyBranchesBlock (b : Block) : Block :=
  { b with term := simplifyBranchTerm b.term }

def simplifyBranches (p : Program) : Program :=
  { p with blocks := p.blocks.map simplifyBranchesBlock }

theorem runFuel_simplifyBranches (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
    (b : Block) (hb : findBlock? p.blocks b.label = some b) :
    runFuel fuel (simplifyBranches p) env tr (simplifyBranchesBlock b) =
      runFuel fuel p env tr b := by
  exact runFuel_map_g fuel p (simplifyBranches p) simplifyBranchesBlock rfl
    (fun _ => rfl)
    (fun b env tr => rfl)
    (fun b env => outcome_simplifyBranchTerm (nextLabelAfter p.blocks b.label) env b.term)
    env tr b hb

theorem simplifyBranches_sound (p : Program) (fuel : Nat) (env : Env) :
    run (simplifyBranches p) fuel env = run p fuel env := by
  unfold run simplifyBranches
  rw [findBlock?_map_of_label (g := simplifyBranchesBlock) (fun _ => rfl) p.entry]
  cases hfind : findBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : findBlock? p.blocks b.label = some b := by
        have hbl := findBlock?_label hfind
        rw [hbl]; exact hfind
      exact runFuel_simplifyBranches fuel p env [] b hb

/-! ## Pass 4: fallthrough_jump -/

def fallthroughBlock (next : Option Nat) (b : Block) : Block :=
  { b with term := fallthroughTerm next b.term }

def fallthroughBlocks : List Block → List Block
  | [] => []
  | [b] => [b]
  | b :: c :: rest =>
      fallthroughBlock (some c.label) b :: fallthroughBlocks (c :: rest)

def fallthroughJump (p : Program) : Program :=
  { p with blocks := fallthroughBlocks p.blocks }

theorem nextAfter?_cons_of_ne {b : Block} {rest : List Block} {l : Nat}
    (h : b.label ≠ l) : nextAfter? (b :: rest) l = nextAfter? rest l := by
  cases rest with
  | nil => simp [nextAfter?]
  | cons c tail => simp [nextAfter?, h]

theorem nextLabelAfter_cons_eq_suffix {b d : Block} {rest : List Block}
    (hn : ((b :: rest).map Block.label).Nodup) (hd : d ∈ rest) :
    nextLabelAfter (b :: rest) d.label = nextLabelAfter rest d.label := by
  have hnd := List.nodup_cons.mp hn
  have hne : b.label ≠ d.label := by
    intro heq
    apply hnd.1
    rw [heq]
    exact List.mem_map_of_mem hd
  simp only [nextLabelAfter]
  rw [nextAfter?_cons_of_ne hne]

theorem fallthroughTerm_none (t : Term) : fallthroughTerm none t = t := by
  cases t <;> rfl

theorem fallthroughBlocks_eq_map (bs : List Block)
    (hn : (bs.map Block.label).Nodup) :
    fallthroughBlocks bs =
      bs.map (fun b => fallthroughBlock (nextLabelAfter bs b.label) b) := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      have hnb : (rest.map Block.label).Nodup := (List.nodup_cons.mp hn).2
      cases rest with
      | nil =>
          simp [fallthroughBlocks, fallthroughBlock, nextLabelAfter, nextAfter?,
            fallthroughTerm_none]
      | cons c tail =>
          have hfirst : nextLabelAfter (b :: c :: tail) b.label = some c.label := by
            simp [nextLabelAfter, nextAfter?]
          have htail : ∀ d ∈ c :: tail,
              fallthroughBlock (nextLabelAfter (b :: c :: tail) d.label) d =
                fallthroughBlock (nextLabelAfter (c :: tail) d.label) d := by
            intro d hd
            have hnext := nextLabelAfter_cons_eq_suffix hn hd
            simp [fallthroughBlock, hnext]
          calc
            fallthroughBlocks (b :: c :: tail)
                = fallthroughBlock (some c.label) b :: fallthroughBlocks (c :: tail) := rfl
            _ = fallthroughBlock (some c.label) b ::
                  List.map (fun d => fallthroughBlock (nextLabelAfter (c :: tail) d.label) d)
                    (c :: tail) := by rw [ih hnb]
            _ = fallthroughBlock (some c.label) b ::
                  List.map (fun d => fallthroughBlock (nextLabelAfter (b :: c :: tail) d.label) d)
                    (c :: tail) := by rw [map_congr_mem htail]
            _ = List.map (fun d => fallthroughBlock (nextLabelAfter (b :: c :: tail) d.label) d)
                  (b :: c :: tail) := by
                  simp only [List.map]
                  rw [hfirst]

theorem findBlock?_fallthroughJump (p : Program) (hn : LabelsUnique p) (l : Nat) :
    findBlock? (fallthroughJump p).blocks l =
      (findBlock? p.blocks l).map
        (fun b => fallthroughBlock (nextLabelAfter p.blocks b.label) b) := by
  unfold fallthroughJump
  rw [fallthroughBlocks_eq_map p.blocks hn]
  exact findBlock?_map_of_label
    (fun b => by simp [fallthroughBlock]) l

theorem nextLabelAfter_fallthroughJump (p : Program) (hn : LabelsUnique p) (l : Nat) :
    nextLabelAfter (fallthroughJump p).blocks l =
      nextLabelAfter p.blocks l := by
  unfold fallthroughJump
  rw [fallthroughBlocks_eq_map p.blocks hn]
  exact nextLabelAfter_map_of_label
    (fun b => by simp [fallthroughBlock]) l

def fallthroughG (p : Program) (b : Block) : Block :=
  fallthroughBlock (nextLabelAfter p.blocks b.label) b

theorem runFuel_fallthroughJump (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
    (b : Block) (hn : LabelsUnique p)
    (hb : findBlock? p.blocks b.label = some b) :
    runFuel fuel (fallthroughJump p) env tr (fallthroughG p b) =
      runFuel fuel p env tr b := by
  have hblocks : (fallthroughJump p).blocks = p.blocks.map (fallthroughG p) := by
    unfold fallthroughJump fallthroughG
    exact fallthroughBlocks_eq_map p.blocks hn
  exact runFuel_map_g fuel p (fallthroughJump p) (fallthroughG p) hblocks
    (fun b => by simp [fallthroughG, fallthroughBlock])
    (fun b env tr => rfl)
    (fun b env => by
      simp only [fallthroughG, fallthroughBlock]
      exact outcome_fallthroughTerm (nextLabelAfter p.blocks b.label) env b.term)
    env tr b hb

theorem fallthroughJump_sound (p : Program) (hn : LabelsUnique p)
    (fuel : Nat) (env : Env) :
    run (fallthroughJump p) fuel env = run p fuel env := by
  unfold run fallthroughJump
  change (match findBlock? (fallthroughBlocks p.blocks) p.entry with
      | some b => runFuel fuel { blocks := fallthroughBlocks p.blocks, entry := p.entry } env [] b
      | none => none) =
    match findBlock? p.blocks p.entry with
    | some b => runFuel fuel p env [] b
    | none => none
  rw [fallthroughBlocks_eq_map p.blocks hn]
  let g : Block → Block := fun b => fallthroughBlock (nextLabelAfter p.blocks b.label) b
  change (match findBlock? (p.blocks.map g) p.entry with
      | some b => runFuel fuel { blocks := p.blocks.map g, entry := p.entry } env [] b
      | none => none) =
    match findBlock? p.blocks p.entry with
    | some b => runFuel fuel p env [] b
    | none => none
  rw [findBlock?_map_of_label (g := g) (fun b => by simp [g, fallthroughBlock]) p.entry]
  cases hfind : findBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : findBlock? p.blocks b.label = some b := by
        have hbl := findBlock?_label hfind
        rw [hbl]; exact hfind
      -- g b is fallthroughG p b
      exact runFuel_map_g fuel p { blocks := p.blocks.map g, entry := p.entry } g
        rfl (fun b => by simp [g, fallthroughBlock])
        (fun b env tr => rfl)
        (fun b env => by
          simp only [g, fallthroughBlock]
          exact outcome_fallthroughTerm (nextLabelAfter p.blocks b.label) env b.term)
        env [] b hb


/-! ## Pass 5: unreachable_elim -/

open Classical

inductive Reachable (p : Program) : Nat → Prop
  | entry : Reachable p p.entry
  | step {a b : Nat} : Reachable p a →
      (∃ blk, findBlock? p.blocks a = some blk ∧ b ∈ succLabels p blk) →
      Reachable p b

noncomputable def keepBlock (p : Program) (b : Block) : Bool :=
  if Reachable p b.label then true else false

theorem keepBlock_true_iff (p : Program) (b : Block) :
    keepBlock p b = true ↔ Reachable p b.label := by
  unfold keepBlock
  by_cases h : Reachable p b.label <;> simp [h]

noncomputable def unreachableElim (p : Program) : Program :=
  { p with blocks := p.blocks.filter (keepBlock p) }

theorem findBlock?_filter_of_nodup {bs : List Block} {l : Nat} {b : Block}
    {P : Block → Bool}
    (hn : (bs.map Block.label).Nodup)
    (hf : findBlock? bs l = some b) (hp : P b = true) :
    findBlock? (bs.filter P) l = some b := by
  induction bs with
  | nil => simp [findBlock?] at hf
  | cons x rest ih =>
      simp only [findBlock?] at hf
      have hnd := List.nodup_cons.mp hn
      by_cases hx : x.label = l
      · have hxb : x = b := by
          simp only [if_pos hx] at hf
          exact Option.some.inj hf
        subst hxb
        have hpx : P x = true := hp
        rw [List.filter_cons, if_pos hpx]
        simp [findBlock?, hx]
      · have hf_rest : findBlock? rest l = some b := by
          simpa [findBlock?, hx] using hf
        have ih' := ih hnd.2 hf_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          simp [findBlock?, hx, ih']
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem findBlock?_filter_none {bs : List Block} {l : Nat} {P : Block → Bool}
    (hf : findBlock? bs l = none) :
    findBlock? (bs.filter P) l = none := by
  induction bs with
  | nil => rfl
  | cons x rest ih =>
      simp only [findBlock?] at hf ⊢
      by_cases hx : x.label = l
      · simp [hx] at hf
      · have hf_rest : findBlock? rest l = none := by
          simpa [findBlock?, hx] using hf
        have ih' := ih hf_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          simp [findBlock?, hx, ih']
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem nextAfter?_cons_of_ne' {b : Block} {rest : List Block} {l : Nat}
    (h : b.label ≠ l) : nextAfter? (b :: rest) l = nextAfter? rest l := by
  cases rest with
  | nil => simp [nextAfter?]
  | cons c tail => simp [nextAfter?, h]

theorem nextAfter?_filter_some (bs : List Block) (l : Nat) (b c : Block)
    (P : Block → Bool) (hb : findBlock? bs l = some b)
    (hnext : nextAfter? bs l = some c)
    (hbP : P b = true) (hcP : P c = true) :
    nextAfter? (bs.filter P) l = some c := by
  induction bs with
  | nil => simp [findBlock?] at hb
  | cons x rest ih =>
      simp only [findBlock?] at hb
      by_cases hx : x.label = l
      · simp only [if_pos hx] at hb
        have hxb : x = b := Option.some.inj hb
        subst hxb
        cases rest with
        | nil => simp [nextAfter?] at hnext
        | cons y tail =>
            have hstep : nextAfter? (x :: y :: tail) l = some y := by
              simp [nextAfter?, hx]
            rw [hstep] at hnext
            have hyc : y = c := Option.some.inj hnext
            subst hyc
            have hpx : P x = true := hbP
            have hpy : P y = true := hcP
            rw [List.filter_cons, if_pos hpx]
            simp only [List.filter_cons, if_pos hpy]
            simp [nextAfter?, hx]
      · have hb_rest : findBlock? rest l = some b := by
          simpa [findBlock?, hx] using hb
        have hnext_rest : nextAfter? rest l = some c := by
          cases rest with
          | nil => simp [nextAfter?] at hnext
          | cons y tail =>
              rw [nextAfter?_cons_of_ne' hx] at hnext
              exact hnext
        have ih' := ih hb_rest hnext_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          rw [nextAfter?_cons_of_ne' hx]
          exact ih'
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem nextAfter?_filter_none (bs : List Block) (l : Nat) (b : Block)
    (P : Block → Bool) (hb : findBlock? bs l = some b)
    (hnext : nextAfter? bs l = none) (hbP : P b = true) :
    nextAfter? (bs.filter P) l = none := by
  induction bs with
  | nil => simp [findBlock?] at hb
  | cons x rest ih =>
      simp only [findBlock?] at hb
      by_cases hx : x.label = l
      · simp only [if_pos hx] at hb
        have hxb : x = b := Option.some.inj hb
        subst hxb
        cases rest with
        | nil =>
            have hpx : P x = true := hbP
            rw [List.filter_cons, if_pos hpx]
            simp [nextAfter?, hx]
        | cons y tail =>
            simp [nextAfter?, hx] at hnext
      · have hb_rest : findBlock? rest l = some b := by
          simpa [findBlock?, hx] using hb
        have hnext_rest : nextAfter? rest l = none := by
          cases rest with
          | nil => rfl
          | cons y tail =>
              simp only [nextAfter?, if_neg hx] at hnext
              exact hnext
        have ih' := ih hb_rest hnext_rest
        by_cases hpx : P x = true
        · rw [List.filter_cons, if_pos hpx]
          rw [nextAfter?_cons_of_ne' hx]
          exact ih'
        · have hpxf : P x = false := by
            cases h : P x <;> simp_all
          rw [List.filter_cons, if_neg hpx]
          exact ih'

theorem nodup_map_filter (bs : List Block) (P : Block → Bool)
    (hn : (bs.map Block.label).Nodup) :
    ((bs.filter P).map Block.label).Nodup := by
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

theorem outcome_goto_mem_succ (p : Program) (b : Block) (env : Env) (l : Nat)
    (h : b.term.outcome (nextLabelAfter p.blocks b.label) env = .goto l) :
    l ∈ succLabels p b := by
  cases hterm : b.term with
  | jump t =>
      rw [hterm] at h
      simp only [Term.outcome, TermOutcome.goto.injEq] at h
      subst h
      simp [succLabels, hterm]
  | branch c t f =>
      rw [hterm] at h
      simp only [Term.outcome, TermOutcome.goto.injEq] at h
      rw [← h]
      by_cases hc : eval env c ≠ 0
      · simp [succLabels, hterm, hc]
      · simp [succLabels, hterm, hc]
  | ret e =>
      rw [hterm] at h
      simp [Term.outcome] at h
  | halt =>
      rw [hterm] at h
      simp [Term.outcome] at h
  | fallthrough =>
      rw [hterm] at h
      unfold Term.outcome at h
      cases hnext : nextAfter? p.blocks b.label with
      | none =>
          simp [nextLabelAfter, hnext] at h
      | some c =>
          simp only [nextLabelAfter, hnext, Option.map_some] at h
          have hcl : c.label = l := by injection h
          subst hcl
          simp [succLabels, hterm, hnext]

theorem outcome_unreachableElim_eq (p : Program) (b : Block) (env : Env)
    (hn : LabelsUnique p)
    (hblock : findBlock? p.blocks b.label = some b)
    (hreach : Reachable p b.label) :
    b.term.outcome (nextLabelAfter (unreachableElim p).blocks b.label) env =
      b.term.outcome (nextLabelAfter p.blocks b.label) env := by
  have hkeep : keepBlock p b = true := (keepBlock_true_iff p b).mpr hreach
  cases hterm : b.term with
  | jump l => rfl
  | branch c t f => rfl
  | ret e => rfl
  | halt => rfl
  | fallthrough =>
      cases hnext : nextAfter? p.blocks b.label with
      | none =>
          have hnf : nextAfter? (unreachableElim p).blocks b.label = none := by
            unfold unreachableElim
            exact nextAfter?_filter_none p.blocks b.label b (keepBlock p) hblock hnext hkeep
          simp [Term.outcome, nextLabelAfter, hnext, hnf]
      | some c =>
          have hcl : c.label ∈ succLabels p b := by
            simp [succLabels, hterm, hnext]
          have hreachC : Reachable p c.label :=
            Reachable.step hreach ⟨b, hblock, hcl⟩
          have hkeepC : keepBlock p c = true := (keepBlock_true_iff p c).mpr hreachC
          have hfs : nextAfter? (unreachableElim p).blocks b.label = some c := by
            unfold unreachableElim
            exact nextAfter?_filter_some p.blocks b.label b c (keepBlock p)
              hblock hnext hkeep hkeepC
          simp [Term.outcome, nextLabelAfter, hnext, hfs]

theorem runFuel_unreachableElim (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
    (b : Block) (hwf : WellFormed p)
    (hblock : findBlock? p.blocks b.label = some b)
    (hreach : Reachable p b.label) :
    runFuel fuel (unreachableElim p) env tr b =
      runFuel fuel p env tr b := by
  induction fuel generalizing b env tr with
  | zero =>
      unfold runFuel
      have hout := outcome_unreachableElim_eq p b (execInstrs env tr b.instrs).1 hwf.nodup hblock hreach
      rw [hout]
      generalize b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env tr b.instrs).1 = o
      cases o with
      | ret v => simp [runStep]
      | stop => simp [runStep]
      | goto l => simp [runStep]
  | succ n ih =>
      unfold runFuel
      have hout := outcome_unreachableElim_eq p b (execInstrs env tr b.instrs).1 hwf.nodup hblock hreach
      rw [hout]
      generalize ho : b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env tr b.instrs).1 = o
      cases o with
      | ret v => simp [runStep]
      | stop => simp [runStep]
      | goto l =>
          simp only [runStep]
          have hmem : l ∈ succLabels p b :=
            outcome_goto_mem_succ p b
              (execInstrs env tr b.instrs).1 l ho
          have hreachL : Reachable p l :=
            Reachable.step hreach ⟨b, hblock, hmem⟩
          cases hfl : findBlock? p.blocks l with
          | none =>
              have hq : findBlock? (unreachableElim p).blocks l = none := by
                unfold unreachableElim
                exact findBlock?_filter_none hfl
              rw [hq]
          | some nb =>
              have hnbl : nb.label = l := findBlock?_label hfl
              have hnbReach : Reachable p nb.label := by rw [hnbl]; exact hreachL
              have hkeepNb : keepBlock p nb = true :=
                (keepBlock_true_iff p nb).mpr hnbReach
              have hq : findBlock? (unreachableElim p).blocks l = some nb := by
                unfold unreachableElim
                exact findBlock?_filter_of_nodup hwf.nodup hfl hkeepNb
              have hnbSelf : findBlock? p.blocks nb.label = some nb := by
                rw [hnbl]; exact hfl
              rw [hq]
              exact ih (execInstrs env tr b.instrs).1
                (execInstrs env tr b.instrs).2 nb hnbSelf hnbReach

theorem unreachableElim_sound (p : Program) (hwf : WellFormed p)
    (fuel : Nat) (env : Env) :
    run (unreachableElim p) fuel env = run p fuel env := by
  unfold run unreachableElim
  obtain ⟨b, hfind⟩ := wf_entry_exists p hwf
  have hbl : b.label = p.entry := findBlock?_label hfind
  have hreach : Reachable p b.label := by
    rw [hbl]; exact Reachable.entry
  have hkeep : keepBlock p b = true := (keepBlock_true_iff p b).mpr hreach
  have hfindB : findBlock? p.blocks b.label = some b := by
    rw [hbl]; exact hfind
  have hq : findBlock? (p.blocks.filter (keepBlock p)) p.entry = some b := by
    rw [← hbl]
    exact findBlock?_filter_of_nodup hwf.nodup hfindB hkeep
  rw [hq, hfind]
  simp only
  exact runFuel_unreachableElim fuel p env [] b hwf hfindB hreach

theorem LabelsUnique_unreachableElim (p : Program) (hn : LabelsUnique p) :
    LabelsUnique (unreachableElim p) := by
  unfold LabelsUnique unreachableElim
  exact nodup_map_filter p.blocks (keepBlock p) hn



/-! ## Pass 6: dead_pure -/

def AgreeOn (s : List Nat) (env1 env2 : Env) : Prop :=
  ∀ x ∈ s, lookup env1 x = lookup env2 x

theorem AgreeOn.refl (s : List Nat) (env : Env) : AgreeOn s env env :=
  fun _ _ => rfl

theorem agree_set_both {s : List Nat} {env1 env2 : Env} {d : Nat} {v : Int}
    (h : AgreeOn s env1 env2) :
    AgreeOn s (set env1 d v) (set env2 d v) := by
  intro x hx
  by_cases hxd : x = d
  · subst x
    simp [lookup_set_same]
  · rw [lookup_set_other env1 d x v hxd,
      lookup_set_other env2 d x v hxd]
    exact h x hx

theorem agree_set_other_right {s : List Nat} {env1 env2 : Env} {d : Nat} {v : Int}
    (h : AgreeOn s env1 env2) (hd : d ∉ s) :
    AgreeOn s env1 (set env2 d v) := by
  intro x hx
  have hxd : x ≠ d := fun h' => hd (h' ▸ hx)
  rw [lookup_set_other env2 d x v hxd]
  exact h x hx

def Block.reads (b : Block) : List Nat :=
  b.instrs.flatMap Instr.reads ++ b.term.reads

def Program.reads (p : Program) : List Nat :=
  p.blocks.flatMap Block.reads

theorem reads_in_program {p : Program} {b : Block} {i : Instr} {x : Nat}
    (hb : b ∈ p.blocks) (hi : i ∈ b.instrs) (hx : x ∈ i.reads) :
    x ∈ Program.reads p := by
  have hbReads : x ∈ Block.reads b := by
    simp only [Block.reads]
    exact List.mem_append.mpr (Or.inl (List.mem_flatMap.mpr ⟨i, hi, hx⟩))
  exact List.mem_flatMap.mpr ⟨b, hb, hbReads⟩

theorem term_reads_in_program {p : Program} {b : Block} {x : Nat}
    (hb : b ∈ p.blocks) (hx : x ∈ b.term.reads) :
    x ∈ Program.reads p := by
  have hbReads : x ∈ Block.reads b := by
    simp only [Block.reads]
    exact List.mem_append.mpr (Or.inr hx)
  exact List.mem_flatMap.mpr ⟨b, hb, hbReads⟩

def keepAssign (s : List Nat) : Instr → Bool
  | .assign d _ => decide (d ∈ s)
  | _ => true

theorem execInstrs_dead (s : List Nat) (xs : List Instr)
    (env1 env2 : Env) (tr : List Int)
    (hagree : AgreeOn s env1 env2)
    (hreads : ∀ i ∈ xs, ∀ x ∈ i.reads, x ∈ s) :
    (execInstrs env1 tr (xs.filter (keepAssign s))).2 =
        (execInstrs env2 tr xs).2 ∧
      AgreeOn s (execInstrs env1 tr (xs.filter (keepAssign s))).1
        (execInstrs env2 tr xs).1 := by
  induction xs generalizing env1 env2 tr with
  | nil =>
      simp only [List.filter, execInstrs]
      refine ⟨?_, hagree⟩
      trivial
  | cons i rest ih =>
      have hreads_head : ∀ x ∈ i.reads, x ∈ s :=
        fun x hx => hreads i (by simp) x hx
      have hreads_rest : ∀ j ∈ rest, ∀ x ∈ j.reads, x ∈ s :=
        fun j hj x hx => hreads j (by simp [hj]) x hx
      cases i with
      | nop =>
          have hk : keepAssign s .nop = true := rfl
          rw [List.filter_cons, if_pos hk]
          simp only [execInstrs]
          exact ih env1 env2 tr hagree hreads_rest
      | emit e =>
          have hk : keepAssign s (.emit e) = true := rfl
          have heq : eval env1 e = eval env2 e := by
            apply eval_congr
            intro x hx
            exact hagree x (hreads_head x hx)
          rw [List.filter_cons, if_pos hk]
          simp only [execInstrs]
          rw [heq]
          simpa only [execInstrs] using
            ih env1 env2 (tr ++ [eval env2 e]) hagree hreads_rest
      | assign d e =>
          have heq : eval env1 e = eval env2 e := by
            apply eval_congr
            intro x hx
            exact hagree x (hreads_head x hx)
          by_cases hd : d ∈ s
          · have hk : keepAssign s (.assign d e) = true := by
              simp [keepAssign, hd]
            rw [List.filter_cons, if_pos hk]
            simp only [execInstrs]
            rw [heq]
            have hagree' : AgreeOn s (set env1 d (eval env2 e))
                (set env2 d (eval env2 e)) :=
              agree_set_both hagree
            simpa only [execInstrs] using
              ih (set env1 d (eval env2 e)) (set env2 d (eval env2 e)) tr
                hagree' hreads_rest
          · have hk : keepAssign s (.assign d e) = false := by
              have hfalse : decide (d ∈ s) = false := by simp [hd]
              simp [keepAssign, hfalse]
            rw [List.filter_cons]
            have hknot : ¬ keepAssign s (.assign d e) = true := by simp [hk]
            rw [if_neg hknot]
            simp only [execInstrs]
            have hagree' : AgreeOn s env1 (set env2 d (eval env2 e)) :=
              agree_set_other_right hagree hd
            simpa only [execInstrs] using
              ih env1 (set env2 d (eval env2 e)) tr hagree' hreads_rest

def deadPureBlock (s : List Nat) (b : Block) : Block :=
  { b with instrs := b.instrs.filter (keepAssign s) }

def deadPure (p : Program) : Program :=
  { p with blocks := p.blocks.map (deadPureBlock (Program.reads p)) }

theorem findBlock?_deadPure (p : Program) (l : Nat) :
    findBlock? (deadPure p).blocks l =
      (findBlock? p.blocks l).map (deadPureBlock (Program.reads p)) := by
  unfold deadPure
  exact findBlock?_map_of_label (g := deadPureBlock (Program.reads p)) (fun _ => rfl) l

theorem nextLabelAfter_deadPure (p : Program) (l : Nat) :
    nextLabelAfter (deadPure p).blocks l = nextLabelAfter p.blocks l := by
  unfold deadPure
  exact nextLabelAfter_map_of_label (g := deadPureBlock (Program.reads p)) (fun _ => rfl) l

theorem term_outcome_congr (p : Program) (b : Block) (env1 env2 : Env)
    (hb : b ∈ p.blocks)
    (hagree : AgreeOn (Program.reads p) env1 env2) :
    b.term.outcome (nextLabelAfter p.blocks b.label) env1 =
      b.term.outcome (nextLabelAfter p.blocks b.label) env2 := by
  cases hterm : b.term with
  | jump l => rfl
  | ret e =>
      simp only [Term.outcome]
      have heq : eval env1 e = eval env2 e := by
        apply eval_congr
        intro x hx
        exact hagree x (term_reads_in_program hb (by simpa [hterm, Term.reads] using hx))
      rw [heq]
  | branch c t f =>
      simp only [Term.outcome]
      have heq : eval env1 c = eval env2 c := by
        apply eval_congr
        intro x hx
        exact hagree x (term_reads_in_program hb (by simpa [hterm, Term.reads] using hx))
      rw [heq]
  | fallthrough => rfl
  | halt => rfl

theorem runFuel_deadPure_agree (fuel : Nat) (p : Program)
    (env1 env2 : Env) (tr : List Int) (b : Block)
    (hagree : AgreeOn (Program.reads p) env1 env2)
    (hb : findBlock? p.blocks b.label = some b) :
    runFuel fuel (deadPure p) env1 tr (deadPureBlock (Program.reads p) b) =
      runFuel fuel p env2 tr b := by
  induction fuel generalizing b env1 env2 tr with
  | zero =>
      have hbmem : b ∈ p.blocks := findBlock?_mem hb
      have hreadsBlock : ∀ i ∈ b.instrs, ∀ x ∈ i.reads, x ∈ Program.reads p :=
        fun i hi x hx => reads_in_program hbmem hi hx
      have hexec := execInstrs_dead (Program.reads p) b.instrs env1 env2 tr
        hagree hreadsBlock
      have htrace : (execInstrs env1 tr
            (b.instrs.filter (keepAssign (Program.reads p)))).2 =
          (execInstrs env2 tr b.instrs).2 := hexec.1
      have hagree' : AgreeOn (Program.reads p)
          (execInstrs env1 tr
            (b.instrs.filter (keepAssign (Program.reads p)))).1
          (execInstrs env2 tr b.instrs).1 := hexec.2
      have hout : (deadPureBlock (Program.reads p) b).term.outcome
            (nextLabelAfter p.blocks b.label)
            (execInstrs env1 tr
              (b.instrs.filter (keepAssign (Program.reads p)))).1 =
          b.term.outcome (nextLabelAfter p.blocks b.label)
            (execInstrs env2 tr b.instrs).1 := by
        have hterm : (deadPureBlock (Program.reads p) b).term = b.term := rfl
        rw [hterm]
        exact term_outcome_congr p b _ _ hbmem hagree'
      unfold runFuel
      change runStep 0 (deadPure p)
          (execInstrs env1 tr (b.instrs.filter (keepAssign (Program.reads p)))).1
          (execInstrs env1 tr (b.instrs.filter (keepAssign (Program.reads p)))).2
          ((deadPureBlock (Program.reads p) b).term.outcome
            (nextLabelAfter (deadPure p).blocks b.label)
            (execInstrs env1 tr (b.instrs.filter (keepAssign (Program.reads p)))).1) =
        runStep 0 p
          (execInstrs env2 tr b.instrs).1 (execInstrs env2 tr b.instrs).2
          (b.term.outcome (nextLabelAfter p.blocks b.label)
            (execInstrs env2 tr b.instrs).1)
      rw [nextLabelAfter_deadPure, hout]
      generalize b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env2 tr b.instrs).1 = o
      cases o with
      | ret v => simp [runStep, htrace]
      | stop => simp [runStep]
      | goto l => simp [runStep]
  | succ n ih =>
      have hbmem : b ∈ p.blocks := findBlock?_mem hb
      have hreadsBlock : ∀ i ∈ b.instrs, ∀ x ∈ i.reads, x ∈ Program.reads p :=
        fun i hi x hx => reads_in_program hbmem hi hx
      have hexec := execInstrs_dead (Program.reads p) b.instrs env1 env2 tr
        hagree hreadsBlock
      have htrace : (execInstrs env1 tr
            (b.instrs.filter (keepAssign (Program.reads p)))).2 =
          (execInstrs env2 tr b.instrs).2 := hexec.1
      have hagree' : AgreeOn (Program.reads p)
          (execInstrs env1 tr
            (b.instrs.filter (keepAssign (Program.reads p)))).1
          (execInstrs env2 tr b.instrs).1 := hexec.2
      have hout : (deadPureBlock (Program.reads p) b).term.outcome
            (nextLabelAfter p.blocks b.label)
            (execInstrs env1 tr
              (b.instrs.filter (keepAssign (Program.reads p)))).1 =
          b.term.outcome (nextLabelAfter p.blocks b.label)
            (execInstrs env2 tr b.instrs).1 := by
        have hterm : (deadPureBlock (Program.reads p) b).term = b.term := rfl
        rw [hterm]
        exact term_outcome_congr p b _ _ hbmem hagree'
      unfold runFuel
      change runStep (n + 1) (deadPure p)
          (execInstrs env1 tr (b.instrs.filter (keepAssign (Program.reads p)))).1
          (execInstrs env1 tr (b.instrs.filter (keepAssign (Program.reads p)))).2
          ((deadPureBlock (Program.reads p) b).term.outcome
            (nextLabelAfter (deadPure p).blocks b.label)
            (execInstrs env1 tr (b.instrs.filter (keepAssign (Program.reads p)))).1) =
        runStep (n + 1) p
          (execInstrs env2 tr b.instrs).1 (execInstrs env2 tr b.instrs).2
          (b.term.outcome (nextLabelAfter p.blocks b.label)
            (execInstrs env2 tr b.instrs).1)
      rw [nextLabelAfter_deadPure, hout]
      generalize ho : b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env2 tr b.instrs).1 = o
      cases o with
      | ret v => simp [runStep, htrace]
      | stop => simp [runStep]
      | goto l =>
          simp only [runStep]
          cases hfl : findBlock? p.blocks l with
          | none =>
              have hq : findBlock? (deadPure p).blocks l = none := by
                rw [findBlock?_deadPure]
                simp [hfl]
              rw [hq]
          | some nb =>
              have hq : findBlock? (deadPure p).blocks l =
                  some (deadPureBlock (Program.reads p) nb) := by
                rw [findBlock?_deadPure]
                simp [hfl]
              have hnbl : nb.label = l := findBlock?_label hfl
              have hnbSelf : findBlock? p.blocks nb.label = some nb := by
                rw [hnbl]; exact hfl
              rw [hq, ← htrace]
              exact ih (execInstrs env1 tr
                  (b.instrs.filter (keepAssign (Program.reads p)))).1
                (execInstrs env2 tr b.instrs).1
                (execInstrs env1 tr
                  (b.instrs.filter (keepAssign (Program.reads p)))).2
                nb hagree' hnbSelf

theorem deadPure_sound (p : Program) (fuel : Nat) (env : Env) :
    run (deadPure p) fuel env = run p fuel env := by
  unfold run
  change (match findBlock? (deadPure p).blocks p.entry with
      | some b => runFuel fuel (deadPure p) env [] b
      | none => none) =
    match findBlock? p.blocks p.entry with
    | some b => runFuel fuel p env [] b
    | none => none
  rw [findBlock?_deadPure]
  cases hfind : findBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : findBlock? p.blocks b.label = some b := by
        have hbl := findBlock?_label hfind
        rw [hbl]; exact hfind
      exact runFuel_deadPure_agree fuel p env env [] b (AgreeOn.refl _ env) hb



/-! ## LabelsUnique preservation for the optimization passes -/

theorem map_blocks_label_eq {bs : List Block} {g : Block → Block}
    (hg : ∀ b, (g b).label = b.label) :
    (bs.map g).map Block.label = bs.map Block.label := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      simp [hg b, ih]

theorem LabelsUnique_deadPure (p : Program) (hn : LabelsUnique p) :
    LabelsUnique (deadPure p) := by
  unfold LabelsUnique deadPure
  rw [map_blocks_label_eq (g := deadPureBlock (Program.reads p)) (fun _ => rfl)]
  exact hn

theorem LabelsUnique_nopElim (p : Program) (hn : LabelsUnique p) :
    LabelsUnique (nopElim p) := by
  unfold LabelsUnique nopElim
  rw [map_blocks_label_eq (g := nopElimBlock) (fun _ => rfl)]
  exact hn

theorem LabelsUnique_localConstFold (p : Program) (hn : LabelsUnique p) :
    LabelsUnique (localConstFold p) := by
  unfold LabelsUnique localConstFold
  rw [map_blocks_label_eq (g := localConstFoldBlock) (fun _ => rfl)]
  exact hn

theorem LabelsUnique_simplifyBranches (p : Program) (hn : LabelsUnique p) :
    LabelsUnique (simplifyBranches p) := by
  unfold LabelsUnique simplifyBranches
  rw [map_blocks_label_eq (g := simplifyBranchesBlock) (fun _ => rfl)]
  exact hn

theorem fallthroughBlocks_label_eq (bs : List Block) :
    (fallthroughBlocks bs).map Block.label = bs.map Block.label := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      cases rest with
      | nil => rfl
      | cons c tail =>
          simp [fallthroughBlocks, fallthroughBlock, ih]

theorem LabelsUnique_fallthroughJump (p : Program) (hn : LabelsUnique p) :
    LabelsUnique (fallthroughJump p) := by
  unfold LabelsUnique fallthroughJump
  rw [fallthroughBlocks_label_eq]
  exact hn

/-! ## Six-pass optimization pipeline -/

noncomputable def optPipeline (p : Program) : Program :=
  let p1 := unreachableElim p
  let p2 := deadPure p1
  let p3 := nopElim p2
  let p4 := localConstFold p3
  let p5 := simplifyBranches p4
  fallthroughJump p5

theorem optPipeline_sound (p : Program) (hwf : WellFormed p) (fuel : Nat) (env : Env) :
    run (optPipeline p) fuel env = run p fuel env := by
  let p1 := unreachableElim p
  let p2 := deadPure p1
  let p3 := nopElim p2
  let p4 := localConstFold p3
  let p5 := simplifyBranches p4
  have hn1 : LabelsUnique p1 := LabelsUnique_unreachableElim p hwf.nodup
  have hn2 : LabelsUnique p2 := LabelsUnique_deadPure p1 hn1
  have hn3 : LabelsUnique p3 := LabelsUnique_nopElim p2 hn2
  have hn4 : LabelsUnique p4 := LabelsUnique_localConstFold p3 hn3
  have hn5 : LabelsUnique p5 := LabelsUnique_simplifyBranches p4 hn4
  have h1 : run p1 fuel env = run p fuel env := unreachableElim_sound p hwf fuel env
  have h2 : run p2 fuel env = run p1 fuel env := deadPure_sound p1 fuel env
  have h3 : run p3 fuel env = run p2 fuel env := nopElim_sound p2 fuel env
  have h4 : run p4 fuel env = run p3 fuel env := localConstFold_sound p3 fuel env
  have h5 : run p5 fuel env = run p4 fuel env := simplifyBranches_sound p4 fuel env
  have h6 : run (fallthroughJump p5) fuel env = run p5 fuel env :=
    fallthroughJump_sound p5 hn5 fuel env
  change run (fallthroughJump p5) fuel env = run p fuel env
  rw [h6, h5, h4, h3, h2, h1]

theorem optPipeline_deterministic (p : Program) (fuel : Nat) (env : Env)
    {r1 r2 : List Int × Int}
    (h1 : run (optPipeline p) fuel env = some r1)
    (h2 : run (optPipeline p) fuel env = some r2) : r1 = r2 :=
  run_unique h1 h2

/-! ## Multi-level IR: HIR -> MIR -> SSA -> LIR -> XIR -/

/-! ### HIR -> MIR: normalize fallthrough into explicit jump/halt -/

def normalizeTerm (next : Option Nat) : Term → Term
  | .fallthrough =>
      match next with
      | some l => .jump l
      | none => .halt
  | t => t

theorem outcome_normalizeTerm (next : Option Nat) (env : Env) (t : Term) :
    (normalizeTerm next t).outcome next env = t.outcome next env := by
  cases t with
  | jump l => rfl
  | branch c a b => rfl
  | ret e => rfl
  | halt => rfl
  | fallthrough =>
      cases next with
      | none => simp [normalizeTerm, Term.outcome]
      | some l => simp [normalizeTerm, Term.outcome]

def normalizeBlockFor (p : Program) (b : Block) : Block :=
  { b with term := normalizeTerm (nextLabelAfter p.blocks b.label) b.term }

structure MirProgram where
  blocks : List Block
  entry : Nat
  deriving DecidableEq, Repr

def hirToMir (p : Program) : MirProgram :=
  { blocks := (p.blocks.map (normalizeBlockFor p)), entry := p.entry }

def mirToCore (p : MirProgram) : Program :=
  { blocks := p.blocks, entry := p.entry }

def mirRun (p : MirProgram) (fuel : Nat) (env : Env) : Option (List Int × Int) :=
  run (mirToCore p) fuel env

theorem runFuel_normalizeFallthrough (fuel : Nat) (p : Program) (env : Env)
    (tr : List Int) (b : Block) (hb : findBlock? p.blocks b.label = some b) :
    runFuel fuel { blocks := p.blocks.map (normalizeBlockFor p), entry := p.entry }
        env tr (normalizeBlockFor p b) =
      runFuel fuel p env tr b := by
  exact runFuel_map_g fuel p
    { blocks := p.blocks.map (normalizeBlockFor p), entry := p.entry }
    (normalizeBlockFor p) rfl (fun _ => rfl)
    (fun b env tr => rfl)
    (fun b env =>
      outcome_normalizeTerm (nextLabelAfter p.blocks b.label) env b.term)
    env tr b hb

theorem hirToMir_sound (p : Program) (fuel : Nat) (env : Env) :
    mirRun (hirToMir p) fuel env = run p fuel env := by
  unfold mirRun mirToCore hirToMir run
  rw [findBlock?_map_of_label (g := normalizeBlockFor p) (fun _ => rfl) p.entry]
  cases hfind : findBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      have hb : findBlock? p.blocks b.label = some b := by
        rw [findBlock?_label hfind]; exact hfind
      exact runFuel_normalizeFallthrough fuel p env [] b hb

theorem hirToMir_deterministic (p : Program) (fuel : Nat) (env : Env)
    {r1 r2 : List Int × Int}
    (h1 : mirRun (hirToMir p) fuel env = some r1)
    (h2 : mirRun (hirToMir p) fuel env = some r2) : r1 = r2 :=
  run_unique h1 h2

/-! ### MIR -> SSA: deterministic unique definition-site tagging -/

structure SsaInstr where
  mir : Instr
  defId : Nat
  deriving DecidableEq, Repr

structure SsaBlock where
  label : Nat
  instrs : List SsaInstr
  term : Term
  deriving DecidableEq, Repr

structure SsaProgram where
  blocks : List SsaBlock
  entry : Nat
  defCount : Nat
  deriving DecidableEq, Repr

def tagInstrs : Nat → List Instr → List SsaInstr × Nat
  | n, [] => ([], n)
  | n, i :: rest =>
      let r := tagInstrs (n + 1) rest
      ({ mir := i, defId := n } :: r.1, r.2)

def tagBlocks : Nat → List Block → List SsaBlock × Nat
  | n, [] => ([], n)
  | n, b :: rest =>
      let ri := tagInstrs n b.instrs
      let rb := tagBlocks ri.2 rest
      ({ label := b.label, instrs := ri.1, term := b.term } :: rb.1, rb.2)

def SsaBlock.toMir (b : SsaBlock) : Block :=
  { label := b.label, instrs := b.instrs.map SsaInstr.mir, term := b.term }

def mirToSsa (p : MirProgram) : SsaProgram :=
  let rb := tagBlocks 0 p.blocks
  { blocks := rb.1, entry := p.entry, defCount := rb.2 }

def ssaToMir (p : SsaProgram) : MirProgram :=
  { blocks := p.blocks.map SsaBlock.toMir, entry := p.entry }

def ssaRun (p : SsaProgram) (fuel : Nat) (env : Env) : Option (List Int × Int) :=
  mirRun (ssaToMir p) fuel env

theorem tagInstrs_toMir (n : Nat) (xs : List Instr) :
    ((tagInstrs n xs).1.map SsaInstr.mir) = xs := by
  induction xs generalizing n with
  | nil => rfl
  | cons i rest ih =>
      unfold tagInstrs
      dsimp only
      simp [ih (n + 1)]

theorem tagBlocks_toMir (n : Nat) (bs : List Block) :
    (tagBlocks n bs).1.map SsaBlock.toMir = bs := by
  induction bs generalizing n with
  | nil => rfl
  | cons b rest ih =>
      unfold tagBlocks
      dsimp only
      simp [SsaBlock.toMir, tagInstrs_toMir n b.instrs, ih]

theorem ssaToMir_mirToSsa (p : MirProgram) :
    ssaToMir (mirToSsa p) = p := by
  cases p with
  | mk blocks entry =>
      simp [ssaToMir, mirToSsa, tagBlocks_toMir 0 blocks]

theorem mirToSsa_sound (p : MirProgram) (fuel : Nat) (env : Env) :
    ssaRun (mirToSsa p) fuel env = mirRun p fuel env := by
  unfold ssaRun
  rw [ssaToMir_mirToSsa]

theorem mirToSsa_deterministic (p : MirProgram) (fuel : Nat) (env : Env)
    {r1 r2 : List Int × Int}
    (h1 : ssaRun (mirToSsa p) fuel env = some r1)
    (h2 : ssaRun (mirToSsa p) fuel env = some r2) : r1 = r2 :=
  run_unique h1 h2

theorem tagInstrs_next (n : Nat) (xs : List Instr) :
    (tagInstrs n xs).2 = n + xs.length := by
  induction xs generalizing n with
  | nil => rfl
  | cons i rest ih =>
      unfold tagInstrs
      dsimp only
      rw [ih (n + 1), List.length_cons]
      omega

theorem tagInstrs_ids_bounds (n : Nat) (xs : List Instr) (d : Nat)
    (h : d ∈ (tagInstrs n xs).1.map SsaInstr.defId) :
    n ≤ d ∧ d < (tagInstrs n xs).2 := by
  induction xs generalizing n with
  | nil => simp [tagInstrs] at h
  | cons i rest ih =>
      unfold tagInstrs at h ⊢
      dsimp only at h ⊢
      simp only [List.map, List.mem_cons] at h
      rcases h with rfl | htail
      · rw [tagInstrs_next]
        omega
      · have hb := ih (n + 1) htail
        rw [tagInstrs_next] at hb ⊢
        omega

theorem tagInstrs_ids_nodup (n : Nat) (xs : List Instr) :
    ((tagInstrs n xs).1.map SsaInstr.defId).Nodup := by
  induction xs generalizing n with
  | nil => simp [tagInstrs]
  | cons i rest ih =>
      unfold tagInstrs
      dsimp only
      rw [List.map, List.nodup_cons]
      constructor
      · intro hmem
        have hb := tagInstrs_ids_bounds (n + 1) rest n hmem
        omega
      · exact ih (n + 1)

/-! ### SSA -> LIR: explicit LIR instruction syntax -/

inductive LirInstr where
  | nop
  | assign : Nat → Expr → LirInstr
  | emit : Expr → LirInstr
  deriving DecidableEq, Repr

structure LirBlock where
  label : Nat
  instrs : List LirInstr
  term : Term
  deriving DecidableEq, Repr

structure LirProgram where
  blocks : List LirBlock
  entry : Nat
  deriving DecidableEq, Repr

def LirInstr.ofInstr : Instr → LirInstr
  | .nop => .nop
  | .assign d e => .assign d e
  | .emit e => .emit e

def LirInstr.toInstr : LirInstr → Instr
  | .nop => .nop
  | .assign d e => .assign d e
  | .emit e => .emit e

theorem LirInstr.toInstr_ofInstr (i : Instr) :
    LirInstr.toInstr (LirInstr.ofInstr i) = i := by
  cases i <;> rfl

def SsaBlock.toLir (b : SsaBlock) : LirBlock :=
  { label := b.label, instrs := b.instrs.map (fun i => LirInstr.ofInstr i.mir), term := b.term }

def ssaToLir (p : SsaProgram) : LirProgram :=
  { blocks := p.blocks.map SsaBlock.toLir, entry := p.entry }

def LirBlock.toCore (b : LirBlock) : Block :=
  { label := b.label, instrs := b.instrs.map LirInstr.toInstr, term := b.term }

def lirToCore (p : LirProgram) : Program :=
  { blocks := p.blocks.map LirBlock.toCore, entry := p.entry }

def lirRun (p : LirProgram) (fuel : Nat) (env : Env) : Option (List Int × Int) :=
  run (lirToCore p) fuel env

theorem LirBlock_toCore_toLir (b : SsaBlock) :
    (SsaBlock.toLir b).toCore = b.toMir := by
  cases b with
  | mk label instrs term =>
      simp only [SsaBlock.toLir, LirBlock.toCore, SsaBlock.toMir]
      congr 1
      induction instrs with
      | nil => rfl
      | cons i rest ih =>
          simp only [List.map, List.map_map]
          simp [Function.comp_def, LirInstr.toInstr_ofInstr, ih]

theorem lirToCore_ssaToLir (p : SsaProgram) :
    lirToCore (ssaToLir p) = mirToCore (ssaToMir p) := by
  cases p with
  | mk blocks entry defCount =>
      simp only [lirToCore, ssaToLir, mirToCore, ssaToMir]
      congr 1
      rw [List.map_map]
      congr 1
      funext b
      exact LirBlock_toCore_toLir b

theorem ssaToLir_sound (p : SsaProgram) (fuel : Nat) (env : Env) :
    lirRun (ssaToLir p) fuel env = ssaRun p fuel env := by
  unfold lirRun ssaRun mirRun
  rw [lirToCore_ssaToLir]

theorem ssaToLir_deterministic (p : SsaProgram) (fuel : Nat) (env : Env)
    {r1 r2 : List Int × Int}
    (h1 : lirRun (ssaToLir p) fuel env = some r1)
    (h2 : lirRun (ssaToLir p) fuel env = some r2) : r1 = r2 :=
  run_unique h1 h2

/-! ### LIR -> XIR: tagged instruction encoding -/

inductive XirInstr where
  | mk : Nat → Nat → Expr → XirInstr
  deriving DecidableEq, Repr

def LirInstr.encode : LirInstr → XirInstr
  | .nop => .mk 0 0 (.const 0)
  | .assign d e => .mk 1 d e
  | .emit e => .mk 2 0 e

def XirInstr.decode : XirInstr → LirInstr
  | .mk 0 _ _ => .nop
  | .mk 1 d e => .assign d e
  | .mk 2 _ e => .emit e
  | .mk _ _ _ => .nop

theorem XirInstr.decode_encode (i : LirInstr) :
    XirInstr.decode (LirInstr.encode i) = i := by
  cases i <;> rfl

structure XirBlock where
  label : Nat
  instrs : List XirInstr
  term : Term
  deriving DecidableEq, Repr

structure XirProgram where
  blocks : List XirBlock
  entry : Nat
  deriving DecidableEq, Repr

def LirBlock.toXir (b : LirBlock) : XirBlock :=
  { label := b.label, instrs := b.instrs.map LirInstr.encode, term := b.term }

def lirToXir (p : LirProgram) : XirProgram :=
  { blocks := p.blocks.map LirBlock.toXir, entry := p.entry }

def XirBlock.toLir (b : XirBlock) : LirBlock :=
  { label := b.label, instrs := b.instrs.map XirInstr.decode, term := b.term }

def xirToLir (p : XirProgram) : LirProgram :=
  { blocks := p.blocks.map XirBlock.toLir, entry := p.entry }

def xirRun (p : XirProgram) (fuel : Nat) (env : Env) : Option (List Int × Int) :=
  lirRun (xirToLir p) fuel env

theorem XirBlock_toLir_toXir (b : LirBlock) :
    (LirBlock.toXir b).toLir = b := by
  cases b with
  | mk label instrs term =>
      simp only [LirBlock.toXir, XirBlock.toLir]
      congr 1
      induction instrs with
      | nil => rfl
      | cons i rest ih =>
          simp only [List.map, List.map_map]
          simp [Function.comp_def, XirInstr.decode_encode, ih]

theorem xirToLir_lirToXir (p : LirProgram) :
    xirToLir (lirToXir p) = p := by
  cases p with
  | mk blocks entry =>
      simp only [xirToLir, lirToXir]
      congr 1
      simp only [List.map_map]
      change blocks.map (fun b : LirBlock => (LirBlock.toXir b).toLir) = blocks
      induction blocks with
      | nil => rfl
      | cons b rest ihb =>
          simp only [List.map]
          rw [XirBlock_toLir_toXir b, ihb]

theorem lirToXir_sound (p : LirProgram) (fuel : Nat) (env : Env) :
    xirRun (lirToXir p) fuel env = lirRun p fuel env := by
  unfold xirRun
  rw [xirToLir_lirToXir]

theorem lirToXir_deterministic (p : LirProgram) (fuel : Nat) (env : Env)
    {r1 r2 : List Int × Int}
    (h1 : xirRun (lirToXir p) fuel env = some r1)
    (h2 : xirRun (lirToXir p) fuel env = some r2) : r1 = r2 :=
  run_unique h1 h2

/-! ## Combined FTLC lowering chain and Debug/Release equivalence -/

def hirToXir (p : Program) : XirProgram :=
  lirToXir (ssaToLir (mirToSsa (hirToMir p)))

def hirToXirRun (p : Program) (fuel : Nat) (env : Env) : Option (List Int × Int) :=
  xirRun (hirToXir p) fuel env

theorem hirToXir_sound (p : Program) (fuel : Nat) (env : Env) :
    hirToXirRun p fuel env = run p fuel env := by
  unfold hirToXirRun hirToXir
  rw [lirToXir_sound, ssaToLir_sound, mirToSsa_sound, hirToMir_sound]

theorem debug_release_xir_equiv (p : Program) (hwf : WellFormed p)
    (fuel : Nat) (env : Env) :
    hirToXirRun (optPipeline p) fuel env = run p fuel env := by
  rw [hirToXir_sound, optPipeline_sound p hwf]


end XDesign.FTLC
