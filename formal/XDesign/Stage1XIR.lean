/-
  XDesign.Stage1XIR
  -----------------
  Lean model and proofs for a representative core fragment of the stage1
  self-hosting compiler XIR in `compiler/stage1/src/stage1_xir.x` (module
  `stage1_xir`), itself a from-scratch X port of `compiler/lib/xir.ml`.

  The fragment models:
  * scalar slot kinds (`Stage1XirScalarKind`, code 0..4) and the out-of-range
    slot-kind lookup `stage1_codegen_kind_at`;
  * representative instructions: label, integer/boolean/unit constants, move,
    unary/binary operations, list construction, calls, global get/set,
    jump and conditional jumps, return and nop;
  * functions and programs with deterministic textual rendering matching
    `stage1_xir_instr_text` / `stage1_xir_dump_function` /
    `stage1_xir_dump_program` on this fragment;
  * a decidable `WellFormed` contract: slot indices in range, branch labels
    resolved in the body, and scalar-kind consistency for constants,
    moves, unary/binary operations, conditions and returns.

  Model conventions and simplifications are recorded in
  `formal/ProofLedgerStage1XIR.md`.  No Mathlib; core Init only.
-/

namespace XDesign.Stage1XIR

/-- Scalar slot kinds (`Stage1XirScalarKind`). -/
inductive ScalarKind where
  | unknown
  | int
  | float
  | bool
  | char
  deriving DecidableEq, Repr

/-- Numeric code for a scalar kind (`stage1_codegen_kind_code`). -/
def ScalarKind.code : ScalarKind → Nat
  | .unknown => 0
  | .int => 1
  | .float => 2
  | .bool => 3
  | .char => 4

theorem kindCode_bounds (k : ScalarKind) : k.code < 5 := by
  cases k <;> decide

theorem kindCode_injective : ∀ a b : ScalarKind, a.code = b.code → a = b := by
  intro a b h
  cases a <;> cases b <;> simp [ScalarKind.code] at h ⊢

/-- `stage1_codegen_kind_at`: slot-kind lookup; out of range yields `unknown`. -/
def kindAt : List ScalarKind → Nat → ScalarKind
  | [], _ => .unknown
  | k :: _, 0 => k
  | _ :: ks, i + 1 => kindAt ks i

theorem kindAt_oob (ks : List ScalarKind) (i : Nat) (h : ks.length ≤ i) :
    kindAt ks i = .unknown := by
  induction ks generalizing i with
  | nil => rfl
  | cons k ks ih =>
      cases i with
      | zero => simp at h
      | succ i => exact ih i (by simpa using h)

theorem kindAt_replicate_unknown (n i : Nat) :
    kindAt (List.replicate n ScalarKind.unknown) i = .unknown := by
  induction n generalizing i with
  | zero => cases i <;> rfl
  | succ n ih =>
      cases i with
      | zero => rfl
      | succ i => exact ih i

theorem kindAt_append (ks ys : List ScalarKind) (i : Nat) :
    kindAt (ks ++ ys) i =
      if i < ks.length then kindAt ks i else kindAt ys (i - ks.length) := by
  induction ks generalizing i with
  | nil => simp
  | cons k ks ih =>
      cases i with
      | zero => simp [kindAt]
      | succ i =>
          change kindAt (ks ++ ys) i =
            if i + 1 < (k :: ks).length then kindAt ks i
            else kindAt ys (i + 1 - (k :: ks).length)
          rw [ih]
          by_cases h : i < ks.length
          · simp [h]
          · simp [h]

theorem kindAt_append_unknown (ks : List ScalarKind) (n i : Nat) :
    kindAt (ks ++ List.replicate n ScalarKind.unknown) i = kindAt ks i := by
  rw [kindAt_append]
  by_cases h : i < ks.length
  · simp [h]
  · simp only [h, ↓reduceIte]
    rw [kindAt_replicate_unknown]
    exact (kindAt_oob ks i (Nat.le_of_not_lt h)).symm

/-- Kind compatibility: an `unknown` requirement or slot accepts anything;
otherwise the kinds must agree. -/
def KindFits (required declared : ScalarKind) : Bool :=
  decide (required = .unknown) || decide (declared = .unknown) ||
    decide (required = declared)

theorem KindFits_eq_true_iff (required declared : ScalarKind) :
    KindFits required declared = true ↔
      required = .unknown ∨ declared = .unknown ∨ required = declared := by
  simp [KindFits, Bool.or_eq_true, decide_eq_true_eq, or_assoc]

theorem KindFits_refl (k : ScalarKind) : KindFits k k = true := by
  rw [KindFits_eq_true_iff]
  exact Or.inr (Or.inr rfl)

theorem KindFits_comm (a b : ScalarKind) : KindFits a b = KindFits b a := by
  cases a <;> cases b <;> decide

/-- Unary operators represented by their XIR text (`i_unary`). -/
inductive UnaryOp where
  | neg
  | pos
  | bitNot
  | not
  deriving DecidableEq, Repr

/-- Binary operators represented by their XIR text (`i_binary`). -/
inductive BinOp where
  | add
  | sub
  | mul
  | div
  | mod
  | eq
  | ne
  | lt
  | le
  | gt
  | ge
  | bitAnd
  | bitOr
  | bitXor
  | shl
  | shr
  | boolAnd
  | boolOr
  deriving DecidableEq, Repr

/-- XIR textual spelling of a unary operator. -/
def UnaryOp.text : UnaryOp → String
  | .neg => "-"
  | .pos => "+"
  | .bitNot => "~"
  | .not => "not"

/-- XIR textual spelling of a binary operator. -/
def BinOp.text : BinOp → String
  | .add => "+"
  | .sub => "-"
  | .mul => "*"
  | .div => "/"
  | .mod => "%"
  | .eq => "=="
  | .ne => "!="
  | .lt => "<"
  | .le => "<="
  | .gt => ">"
  | .ge => ">="
  | .bitAnd => "&"
  | .bitOr => "|"
  | .bitXor => "^"
  | .shl => "<<"
  | .shr => ">>"
  | .boolAnd => "and"
  | .boolOr => "or"

/-- Operand kind expected by a unary operator in the modelled fragment. -/
def UnaryOp.argKind : UnaryOp → ScalarKind
  | .not => .bool
  | _ => .int

/-- Result kind produced by a unary operator in the modelled fragment. -/
def UnaryOp.resultKind : UnaryOp → ScalarKind
  | .not => .bool
  | _ => .int

/-- Operand kind expected by a binary operator in the modelled fragment. -/
def BinOp.argKind : BinOp → ScalarKind
  | .boolAnd | .boolOr => .bool
  | _ => .int

/-- Result kind produced by a binary operator in the modelled fragment. -/
def BinOp.resultKind : BinOp → ScalarKind
  | .eq | .ne | .lt | .le | .gt | .ge | .boolAnd | .boolOr => .bool
  | _ => .int

theorem unaryOp_text_injective : ∀ a b : UnaryOp, a.text = b.text → a = b := by
  intro a b h
  cases a <;> cases b <;> simp [UnaryOp.text] at h ⊢

theorem binOp_text_injective : ∀ a b : BinOp, a.text = b.text → a = b := by
  intro a b h
  cases a <;> cases b <;> simp [BinOp.text] at h ⊢

theorem binOp_resultKind_cases (op : BinOp) :
    op.resultKind = .int ∨ op.resultKind = .bool := by
  cases op <;> simp [BinOp.resultKind]

theorem binOp_argKind_cases (op : BinOp) :
    op.argKind = .int ∨ op.argKind = .bool := by
  cases op <;> simp [BinOp.argKind]

/-- Representative Stage1 XIR instructions. -/
inductive Instr where
  | label (target : Nat)
  | constInt (dst : Nat) (value : Int)
  | constBool (dst : Nat) (value : Bool)
  | constUnit (dst : Nat)
  | move (dst src : Nat)
  | unary (dst : Nat) (op : UnaryOp) (src : Nat)
  | binary (dst : Nat) (op : BinOp) (left right : Nat)
  | makeList (dst : Nat) (items : List Nat)
  | call (dst : Nat) (name : String) (args : List Nat)
  | getGlobal (dst : Nat) (name : String)
  | setGlobal (name : String) (src : Nat)
  | jump (target : Nat)
  | jumpIfFalse (src : Nat) (target : Nat)
  | jumpIfTrue (src : Nat) (target : Nat)
  | ret (value : Option Nat)
  | nop
  deriving DecidableEq, Repr

/-- Slots read by an instruction. -/
def Instr.uses : Instr → List Nat
  | .label _ => []
  | .constInt _ _ => []
  | .constBool _ _ => []
  | .constUnit _ => []
  | .move _ src => [src]
  | .unary _ _ src => [src]
  | .binary _ _ l r => [l, r]
  | .makeList _ items => items
  | .call _ _ args => args
  | .getGlobal _ _ => []
  | .setGlobal _ src => [src]
  | .jump _ => []
  | .jumpIfFalse src _ => [src]
  | .jumpIfTrue src _ => [src]
  | .ret none => []
  | .ret (some s) => [s]
  | .nop => []

/-- Slots defined (written) by an instruction. -/
def Instr.defs : Instr → List Nat
  | .label _ => []
  | .constInt dst _ => [dst]
  | .constBool dst _ => [dst]
  | .constUnit dst => [dst]
  | .move dst _ => [dst]
  | .unary dst _ _ => [dst]
  | .binary dst _ _ _ => [dst]
  | .makeList dst _ => [dst]
  | .call dst _ _ => [dst]
  | .getGlobal dst _ => [dst]
  | .setGlobal _ _ => []
  | .jump _ => []
  | .jumpIfFalse _ _ => []
  | .jumpIfTrue _ _ => []
  | .ret _ => []
  | .nop => []

/-- Branch labels referenced by an instruction. -/
def Instr.targets : Instr → List Nat
  | .jump l => [l]
  | .jumpIfFalse _ l => [l]
  | .jumpIfTrue _ l => [l]
  | _ => []

/-- Every slot read or written by `i` is below `n`. -/
def Instr.SlotsInRange (n : Nat) (i : Instr) : Prop :=
  (∀ s ∈ i.uses, s < n) ∧ (∀ s ∈ i.defs, s < n)

/-- Boolean universal bound check on a slot list. -/
def allLt (n : Nat) : List Nat → Bool
  | [] => true
  | x :: xs => decide (x < n) && allLt n xs

theorem allLt_eq_true_iff (n : Nat) (xs : List Nat) :
    allLt n xs = true ↔ ∀ x ∈ xs, x < n := by
  induction xs with
  | nil => simp [allLt]
  | cons x xs ih =>
      simp [allLt, ih, Bool.and_eq_true, decide_eq_true_eq]

/-- Decidable slot-range check for one instruction. -/
def Instr.checkSlotsInRange (n : Nat) (i : Instr) : Bool :=
  allLt n i.uses && allLt n i.defs

theorem Instr.checkSlotsInRange_eq_true_iff (n : Nat) (i : Instr) :
    i.checkSlotsInRange n = true ↔ i.SlotsInRange n := by
  simp [Instr.checkSlotsInRange, Instr.SlotsInRange, allLt_eq_true_iff,
    Bool.and_eq_true]

/-- Scalar-kind consistency check for one instruction. -/
def Instr.kindOK (ks : List ScalarKind) (retKind : ScalarKind) : Instr → Bool
  | .label _ => true
  | .constInt dst _ => KindFits .int (kindAt ks dst)
  | .constBool dst _ => KindFits .bool (kindAt ks dst)
  | .constUnit dst => decide (kindAt ks dst = .unknown)
  | .move dst src => KindFits (kindAt ks src) (kindAt ks dst)
  | .unary dst op src =>
      KindFits op.argKind (kindAt ks src) && KindFits op.resultKind (kindAt ks dst)
  | .binary dst op l r =>
      KindFits op.argKind (kindAt ks l) && KindFits op.argKind (kindAt ks r) &&
        KindFits op.resultKind (kindAt ks dst)
  | .makeList _ _ => true
  | .call _ _ _ => true
  | .getGlobal _ _ => true
  | .setGlobal _ _ => true
  | .jump _ => true
  | .jumpIfFalse src _ => KindFits .bool (kindAt ks src)
  | .jumpIfTrue src _ => KindFits .bool (kindAt ks src)
  | .ret none => true
  | .ret (some s) => KindFits retKind (kindAt ks s)
  | .nop => true

-- ------------------------------------------------------------------ rendering

/-- `t<slot>` rendering of a slot index (`stage1_xir_slot_ref`). -/
def slotRef (i : Nat) : String := "t" ++ toString i

/-- Join strings with a separator (`[a, b, c]` -> `a<sep>b<sep>c`). -/
def joinSep (sep : String) : List String → String
  | [] => ""
  | [x] => x
  | x :: y :: rest => x ++ sep ++ joinSep sep (y :: rest)

/-- Comma-separated slot list (`stage1_xir_slot_list_text`). -/
def slotListText (items : List Nat) : String :=
  joinSep ", " (items.map slotRef)

/-- `true` / `false` rendering. -/
def boolText : Bool → String
  | true => "true"
  | false => "false"

/-- Deterministic textual rendering of an instruction (`stage1_xir_instr_text`). -/
def instrText : Instr → String
  | .label l => "L" ++ toString l ++ ":"
  | .constInt dst v => "  t" ++ toString dst ++ " = int " ++ toString v
  | .constBool dst v => "  t" ++ toString dst ++ " = " ++ boolText v
  | .constUnit dst => "  t" ++ toString dst ++ " = ()"
  | .move dst src => "  t" ++ toString dst ++ " = t" ++ toString src
  | .unary dst op src =>
      "  t" ++ toString dst ++ " = " ++ op.text ++ " t" ++ toString src
  | .binary dst op l r =>
      "  t" ++ toString dst ++ " = t" ++ toString l ++ " " ++ op.text ++
        " t" ++ toString r
  | .makeList dst items =>
      "  t" ++ toString dst ++ " = [" ++ slotListText items ++ "]"
  | .call dst name args =>
      "  t" ++ toString dst ++ " = call " ++ name ++ "(" ++ slotListText args ++ ")"
  | .getGlobal dst name => "  t" ++ toString dst ++ " = global " ++ name
  | .setGlobal name src => "  global " ++ name ++ " = t" ++ toString src
  | .jump l => "  jump L" ++ toString l
  | .jumpIfFalse src l => "  if not t" ++ toString src ++ " jump L" ++ toString l
  | .jumpIfTrue src l => "  if t" ++ toString src ++ " jump L" ++ toString l
  | .ret none => "  return"
  | .ret (some s) => "  return t" ++ toString s
  | .nop => "  nop"

/-- Render an instruction sequence one line per instruction. -/
def renderInstrs : List Instr → String
  | [] => ""
  | i :: is => instrText i ++ "\n" ++ renderInstrs is

/-- Function record (field subset of `Stage1XirFunc`). -/
structure Func where
  name : String
  params : List Nat
  nslots : Nat
  body : List Instr
  slotKinds : List ScalarKind
  retKind : ScalarKind
  deriving Repr

/-- Program record (field subset of `Stage1XirProgram`). -/
structure Program where
  functions : List Func
  initSlots : Nat
  initBody : List Instr
  mainName : String
  deriving Repr

/-- `stage1_xir_dump_function` on the modelled fragment. -/
def renderFunction (f : Func) : String :=
  "function " ++ f.name ++ "(slots=" ++ toString f.nslots ++
    ", params=[" ++ slotListText f.params ++ "]):\n" ++ renderInstrs f.body

/-- Concatenate a list of strings. -/
def concatStrings : List String → String
  | [] => ""
  | s :: ss => s ++ concatStrings ss

/-- Concatenated function dumps. -/
def renderFunctions (fs : List Func) : String :=
  concatStrings (fs.map renderFunction)

/-- `stage1_xir_dump_program` on the modelled fragment (no record/choice metadata). -/
def renderProgram (p : Program) : String :=
  "constant initialization:\n" ++ renderInstrs p.initBody ++
    renderFunctions p.functions

theorem joinSep_nil (sep : String) : joinSep sep [] = "" := rfl

theorem joinSep_singleton (sep x : String) : joinSep sep [x] = x := rfl

theorem slotListText_nil : slotListText [] = "" := rfl

theorem instrText_binary (dst : Nat) (op : BinOp) (l r : Nat) :
    instrText (.binary dst op l r) =
      "  t" ++ toString dst ++ " = t" ++ toString l ++ " " ++ op.text ++
        " t" ++ toString r := rfl

theorem instrText_return_none : instrText (.ret none) = "  return" := rfl

theorem instrText_return_some (s : Nat) :
    instrText (.ret (some s)) = "  return t" ++ toString s := rfl

theorem renderInstrs_append (xs ys : List Instr) :
    renderInstrs (xs ++ ys) = renderInstrs xs ++ renderInstrs ys := by
  induction xs with
  | nil => simp [renderInstrs]
  | cons i is ih =>
      simp [renderInstrs, ih, String.append_assoc]

theorem renderInstrs_length_ge (xs : List Instr) :
    xs.length ≤ (renderInstrs xs).length := by
  induction xs with
  | nil => simp [renderInstrs]
  | cons i is ih =>
      rw [renderInstrs, String.length_append]
      have h1 : (instrText i ++ "\n").length = (instrText i).length + 1 := by
        rw [String.length_append]
        rfl
      rw [h1]
      simp only [List.length_cons]
      omega

theorem concatStrings_append (xs ys : List String) :
    concatStrings (xs ++ ys) = concatStrings xs ++ concatStrings ys := by
  induction xs with
  | nil => simp [concatStrings]
  | cons s ss ih =>
      simp [concatStrings, ih, String.append_assoc]

theorem renderFunctions_append (fs gs : List Func) :
    renderFunctions (fs ++ gs) = renderFunctions fs ++ renderFunctions gs := by
  simp [renderFunctions, List.map_append, concatStrings_append]

theorem renderProgram_eq (p : Program) :
    renderProgram p =
      "constant initialization:\n" ++ renderInstrs p.initBody ++
        renderFunctions p.functions := rfl

/-- Function from the xir selftest dump fixture. -/
def exampleFunc : Func :=
  { name := "main"
    params := [0, 2]
    nslots := 5
    body := [.label 0, .constInt 1 5, .ret (some 1)]
    slotKinds := [.unknown, .int, .float, .bool, .char]
    retKind := .int }

theorem renderFunction_example :
    renderFunction exampleFunc =
      "function main(slots=5, params=[t0, t2]):\nL0:\n  t1 = int 5\n  return t1\n" := by decide

-- ------------------------------------------------------------------ body analyses

/-- All branch target labels referenced in a body. -/
def targetsOf (body : List Instr) : List Nat := body.flatMap Instr.targets

/-- All label values defined in a body (source order). -/
def labelsOf : List Instr → List Nat
  | [] => []
  | .label l :: rest => l :: labelsOf rest
  | _ :: rest => labelsOf rest

theorem mem_targetsOf_iff (l : Nat) (body : List Instr) :
    l ∈ targetsOf body ↔ ∃ i ∈ body, l ∈ i.targets := by
  simp [targetsOf, List.mem_flatMap]

theorem mem_labelsOf_iff (l : Nat) (body : List Instr) :
    l ∈ labelsOf body ↔ Instr.label l ∈ body := by
  induction body with
  | nil => simp [labelsOf]
  | cons i is ih =>
      cases i <;> simp [labelsOf, ih]

theorem targetsOf_append (xs ys : List Instr) :
    targetsOf (xs ++ ys) = targetsOf xs ++ targetsOf ys := by
  simp [targetsOf, List.flatMap_append]

theorem labelsOf_append (xs ys : List Instr) :
    labelsOf (xs ++ ys) = labelsOf xs ++ labelsOf ys := by
  induction xs with
  | nil => simp [labelsOf]
  | cons i is ih =>
      cases i <;> simp [labelsOf, ih]

/-- Membership test for a natural in a list. -/
def containsNat (x : Nat) (xs : List Nat) : Bool :=
  xs.any (fun y => decide (y = x))

theorem containsNat_eq_true_iff (x : Nat) (xs : List Nat) :
    containsNat x xs = true ↔ x ∈ xs := by
  simp [containsNat, List.any_eq_true, decide_eq_true_eq]

-- ------------------------------------------------------------------ well-formedness

/-- Well-formedness of a function body. -/
def WellFormedFunc (f : Func) : Prop :=
  (∀ s ∈ f.params, s < f.nslots) ∧
  (∀ i ∈ f.body, i.SlotsInRange f.nslots) ∧
  (∀ l ∈ targetsOf f.body, l ∈ labelsOf f.body) ∧
  (∀ i ∈ f.body, i.kindOK f.slotKinds f.retKind = true)

/-- Decidable well-formedness check for a function. -/
def wfFuncCheck (f : Func) : Bool :=
  allLt f.nslots f.params &&
  f.body.all (fun i => i.checkSlotsInRange f.nslots) &&
  (targetsOf f.body).all (fun l => containsNat l (labelsOf f.body)) &&
  f.body.all (fun i => i.kindOK f.slotKinds f.retKind)

theorem wfFuncCheck_eq_true_iff (f : Func) :
    wfFuncCheck f = true ↔ WellFormedFunc f := by
  unfold wfFuncCheck WellFormedFunc
  simp only [Bool.and_eq_true, List.all_eq_true, allLt_eq_true_iff,
    Instr.checkSlotsInRange_eq_true_iff, containsNat_eq_true_iff, and_assoc]

theorem wf_params_lt (f : Func) (h : WellFormedFunc f) {s : Nat}
    (hs : s ∈ f.params) : s < f.nslots :=
  h.1 s hs

theorem wf_uses_lt (f : Func) (h : WellFormedFunc f) {i : Instr}
    (hi : i ∈ f.body) {s : Nat} (hs : s ∈ i.uses) : s < f.nslots :=
  (h.2.1 i hi).1 s hs

theorem wf_defs_lt (f : Func) (h : WellFormedFunc f) {i : Instr}
    (hi : i ∈ f.body) {s : Nat} (hs : s ∈ i.defs) : s < f.nslots :=
  (h.2.1 i hi).2 s hs

theorem wf_target_label_in_body (f : Func) (h : WellFormedFunc f) {i : Instr}
    (hi : i ∈ f.body) {l : Nat} (hl : l ∈ i.targets) :
    Instr.label l ∈ f.body := by
  have hmem : l ∈ targetsOf f.body := (mem_targetsOf_iff l f.body).2 ⟨i, hi, hl⟩
  exact (mem_labelsOf_iff l f.body).1 (h.2.2.1 l hmem)

theorem wf_jump_label_exists (f : Func) (h : WellFormedFunc f) {l : Nat}
    (hj : Instr.jump l ∈ f.body) : Instr.label l ∈ f.body := by
  apply wf_target_label_in_body f h hj
  simp [Instr.targets]

theorem wf_constInt_kind (f : Func) (h : WellFormedFunc f) {dst : Nat}
    {v : Int} (hi : Instr.constInt dst v ∈ f.body) :
    KindFits .int (kindAt f.slotKinds dst) = true := by
  have hk := h.2.2.2 (.constInt dst v) hi
  simpa [Instr.kindOK] using hk

theorem wf_branch_cond_bool (f : Func) (h : WellFormedFunc f) {src l : Nat}
    (hi : Instr.jumpIfTrue src l ∈ f.body) :
    KindFits .bool (kindAt f.slotKinds src) = true := by
  have hk := h.2.2.2 (.jumpIfTrue src l) hi
  simpa [Instr.kindOK] using hk

theorem wf_return_kind (f : Func) (h : WellFormedFunc f) {s : Nat}
    (hi : Instr.ret (some s) ∈ f.body) :
    KindFits f.retKind (kindAt f.slotKinds s) = true := by
  have hk := h.2.2.2 (.ret (some s)) hi
  simpa [Instr.kindOK] using hk

theorem wf_binary_kind (f : Func) (h : WellFormedFunc f) {dst : Nat}
    {op : BinOp} {l r : Nat} (hi : Instr.binary dst op l r ∈ f.body) :
    KindFits op.argKind (kindAt f.slotKinds l) = true ∧
      KindFits op.argKind (kindAt f.slotKinds r) = true ∧
      KindFits op.resultKind (kindAt f.slotKinds dst) = true := by
  have hk := h.2.2.2 (.binary dst op l r) hi
  simp only [Instr.kindOK, Bool.and_eq_true] at hk
  exact ⟨hk.1.1, hk.1.2, hk.2⟩

theorem Instr.kindOK_congr_kindAt {ks ks' : List ScalarKind}
    (h : ∀ s, kindAt ks' s = kindAt ks s) (retKind : ScalarKind) (i : Instr) :
    i.kindOK ks' retKind = i.kindOK ks retKind := by
  cases i <;> simp [Instr.kindOK, h]

/-- Append `extra` fresh untyped slots (and grow `nslots`). -/
def widenFunc (extra : Nat) (f : Func) : Func :=
  { f with
      nslots := f.nslots + extra
      slotKinds := f.slotKinds ++ List.replicate extra ScalarKind.unknown }

theorem WellFormedFunc_widen (extra : Nat) (f : Func)
    (h : WellFormedFunc f) : WellFormedFunc (widenFunc extra f) := by
  rcases h with ⟨hparams, hslots, hlabels, hkind⟩
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro s hs
    exact Nat.lt_of_lt_of_le (hparams s hs) (Nat.le_add_right f.nslots extra)
  · intro i hi
    have hsi := hslots i hi
    exact ⟨fun s hs => Nat.lt_of_lt_of_le (hsi.1 s hs) (Nat.le_add_right _ _),
      fun s hs => Nat.lt_of_lt_of_le (hsi.2 s hs) (Nat.le_add_right _ _)⟩
  · intro l hl
    exact hlabels l hl
  · intro i hi
    have hka : ∀ s, kindAt (f.slotKinds ++ List.replicate extra ScalarKind.unknown) s =
        kindAt f.slotKinds s :=
      fun s => kindAt_append_unknown f.slotKinds extra s
    change i.kindOK (f.slotKinds ++ List.replicate extra ScalarKind.unknown) f.retKind = true
    rw [Instr.kindOK_congr_kindAt hka]
    exact hkind i hi

theorem wfFuncCheck_widen (extra : Nat) (f : Func) (h : wfFuncCheck f = true) :
    wfFuncCheck (widenFunc extra f) = true := by
  rw [wfFuncCheck_eq_true_iff] at h ⊢
  exact WellFormedFunc_widen extra f h

theorem wfFuncCheck_example : wfFuncCheck exampleFunc = true := by decide

-- ------------------------------------------------------------------ programs

/-- Well-formedness of a program. -/
def WellFormedProgram (p : Program) : Prop :=
  (∀ f ∈ p.functions, WellFormedFunc f) ∧
  (∀ i ∈ p.initBody, i.SlotsInRange p.initSlots) ∧
  (∀ l ∈ targetsOf p.initBody, l ∈ labelsOf p.initBody) ∧
  p.mainName ∈ p.functions.map Func.name

/-- Decidable well-formedness check for a program. -/
def wfProgramCheck (p : Program) : Bool :=
  p.functions.all wfFuncCheck &&
  p.initBody.all (fun i => i.checkSlotsInRange p.initSlots) &&
  (targetsOf p.initBody).all (fun l => containsNat l (labelsOf p.initBody)) &&
  p.functions.any (fun f => decide (f.name = p.mainName))

theorem wfProgramCheck_eq_true_iff (p : Program) :
    wfProgramCheck p = true ↔ WellFormedProgram p := by
  unfold wfProgramCheck WellFormedProgram
  simp only [Bool.and_eq_true, List.all_eq_true, List.any_eq_true,
    wfFuncCheck_eq_true_iff, Instr.checkSlotsInRange_eq_true_iff,
    containsNat_eq_true_iff, decide_eq_true_eq, List.mem_map, and_assoc]

theorem wfProgram_main_exists (p : Program) (h : WellFormedProgram p) :
    ∃ f ∈ p.functions, f.name = p.mainName := by
  simpa [List.mem_map] using h.2.2.2

theorem wfProgram_init_uses_lt (p : Program) (h : WellFormedProgram p)
    {i : Instr} (hi : i ∈ p.initBody) {s : Nat} (hs : s ∈ i.uses) :
    s < p.initSlots :=
  (h.2.1 i hi).1 s hs

end XDesign.Stage1XIR
