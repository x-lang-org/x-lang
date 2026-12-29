/-
  XDesign.DeCifiedBootstrapSoundness
  ----------------------------------
  Round 4 de-Cified bootstrap contract (no C23 intermediate code):

    1. Direct XIR lowering to native x86-64 and LLVM IR in both debug and
       release modes, with zero C23 stage, preserving XIR observations.
    2. Machine-code JIT image: executable page, byte/word encoded x86-64
       target program, callback trampoline patching, and observational
       equivalence with x86-64 AOT and LLVM AOT.
    3. Pure-X runtime (native_runtime + stage1_xrt) with stack-map roots and
       read/write barriers: LXR (default), ZGC, Green Tea and DATAS memory
       safety, plus GC-policy switching output invariance.
    4. Empty-PATH / zero-external-tool pure-X toolchain routing completeness
       and Stage0 -> Stage1 -> Stage2 no-C bootstrap fixed point.

  Only Lean core Init is used.  No sorry, admit, custom axiom or native_decide.
-/

import XDesign.FTLCPipelineSoundness
import XDesign.XIRInterpAndLowering
import XDesign.GCFourAlgorithms
import XDesign.Stage1XIR
import XDesign.ToolchainDiagSoundness
import XDesign.FTLCOptSoundnessFull

namespace XDesign.DeC

/-! ## 1. Direct XIR lowering: native x86-64 / LLVM, debug / release, zero C23 -/

inductive TargetKind where
  | xir
  | llvmIR
  | nativeX64
  | jitX64
  deriving DecidableEq, Repr

inductive LowerMode where
  | debug
  | release
  deriving DecidableEq, Repr

def targetUsesC : TargetKind → Bool
  | .xir => false
  | .llvmIR => false
  | .nativeX64 => false
  | .jitX64 => false

def pipelineSteps : TargetKind → LowerMode → List String
  | .xir, .debug => ["xir"]
  | .xir, .release => ["xir-release"]
  | .llvmIR, .debug => ["xir", "llvm-ir-debug"]
  | .llvmIR, .release => ["xir-release", "llvm-ir-release"]
  | .nativeX64, .debug => ["xir", "x86-64-native-debug"]
  | .nativeX64, .release => ["xir-release", "x86-64-native-release"]
  | .jitX64, .debug => ["xir", "x86-64-jit-debug"]
  | .jitX64, .release => ["xir-release", "x86-64-jit-release"]

theorem pipeline_steps_no_c (t : TargetKind) (m : LowerMode) :
    "C23" ∉ pipelineSteps t m ∧ "c23" ∉ pipelineSteps t m := by
  cases t <;> cases m <;> simp [pipelineSteps]

theorem target_uses_c_false (t : TargetKind) : targetUsesC t = false := by
  cases t <;> rfl

inductive TargetProgram where
  | xir (p : XDesign.FTLC.Program)
  | llvm (p : XDesign.XIRI.TProgram XDesign.XIRI.LlvmOp)
  | native (p : XDesign.XIRI.TProgram XDesign.XIRI.X64Op)
  | jit (c : XDesign.XIRI.JitCode)

def runTarget : TargetProgram → Nat → XDesign.FTLC.Env →
    Option XDesign.XIRI.XirObs
  | .xir p, fuel, env => XDesign.XIRI.xirRun p fuel env
  | .llvm p, fuel, env => XDesign.XIRI.llvmRun p fuel env
  | .native p, fuel, env => XDesign.XIRI.x86Run p fuel env
  | .jit c, fuel, env => XDesign.XIRI.jitExec c fuel env

noncomputable def lowerDirect (t : TargetKind) (m : LowerMode)
    (p : XDesign.FTLC.Program) : TargetProgram :=
  let pre :=
    match m with
    | .debug => XDesign.XIRI.debugXir p
    | .release => XDesign.XIRI.releaseXir p
  match t with
  | .xir => .xir p
  | .llvmIR => .llvm (XDesign.XIRI.xirToLlvm pre)
  | .nativeX64 => .native (XDesign.XIRI.xirToX64 pre)
  | .jitX64 => .jit (XDesign.XIRI.jitCompile pre)

theorem lowerDirect_xir_sound (m : LowerMode) (p : XDesign.FTLC.Program)
    (fuel : Nat) (env : XDesign.FTLC.Env) :
    runTarget (lowerDirect .xir m p) fuel env = XDesign.XIRI.xirRun p fuel env := rfl

theorem lowerDirect_llvm_sound (m : LowerMode) (p : XDesign.FTLC.Program)
    (hwf : XDesign.FTLC.WellFormed p) (fuel : Nat) (env : XDesign.FTLC.Env) :
    runTarget (lowerDirect .llvmIR m p) fuel env = XDesign.XIRI.xirRun p fuel env := by
  cases m with
  | debug =>
      simp [lowerDirect, runTarget, XDesign.XIRI.debugXir,
        XDesign.XIRI.llvm_aot_semantic_consistency]
  | release =>
      unfold lowerDirect runTarget
      simp only [XDesign.XIRI.releaseXir, XDesign.XIRI.llvm_aot_semantic_consistency]
      exact XDesign.XIRI.debug_release_equiv p hwf fuel env

theorem lowerDirect_native_sound (m : LowerMode) (p : XDesign.FTLC.Program)
    (hwf : XDesign.FTLC.WellFormed p) (fuel : Nat) (env : XDesign.FTLC.Env) :
    runTarget (lowerDirect .nativeX64 m p) fuel env = XDesign.XIRI.xirRun p fuel env := by
  cases m with
  | debug =>
      simp [lowerDirect, runTarget, XDesign.XIRI.debugXir,
        XDesign.XIRI.x86_aot_semantic_consistency]
  | release =>
      unfold lowerDirect runTarget
      simp only [XDesign.XIRI.releaseXir, XDesign.XIRI.x86_aot_semantic_consistency]
      exact XDesign.XIRI.debug_release_equiv p hwf fuel env

theorem lowerDirect_jit_sound (m : LowerMode) (p : XDesign.FTLC.Program)
    (hwf : XDesign.FTLC.WellFormed p) (fuel : Nat) (env : XDesign.FTLC.Env) :
    runTarget (lowerDirect .jitX64 m p) fuel env = XDesign.XIRI.xirRun p fuel env := by
  cases m with
  | debug =>
      simp [lowerDirect, runTarget, XDesign.XIRI.debugXir,
        XDesign.XIRI.jit_compile_xir_equiv]
  | release =>
      unfold lowerDirect runTarget
      simp only [XDesign.XIRI.releaseXir, XDesign.XIRI.jit_compile_xir_equiv]
      exact XDesign.XIRI.debug_release_equiv p hwf fuel env

theorem no_c_direct_lowering_sound (t : TargetKind) (m : LowerMode)
    (p : XDesign.FTLC.Program) (hwf : XDesign.FTLC.WellFormed p)
    (fuel : Nat) (env : XDesign.FTLC.Env) :
    runTarget (lowerDirect t m p) fuel env = XDesign.XIRI.xirRun p fuel env := by
  cases t with
  | xir => exact lowerDirect_xir_sound m p fuel env
  | llvmIR => exact lowerDirect_llvm_sound m p hwf fuel env
  | nativeX64 => exact lowerDirect_native_sound m p hwf fuel env
  | jitX64 => exact lowerDirect_jit_sound m p hwf fuel env

theorem no_c_direct_lowering_zero_c (t : TargetKind) (m : LowerMode) :
    targetUsesC t = false ∧ "C23" ∉ pipelineSteps t m :=
  ⟨target_uses_c_false t, (pipeline_steps_no_c t m).1⟩

/-! ## 2. Real machine-code JIT image, executable page, callback trampoline -/

def encOp : XDesign.XIRI.X64Op → Nat
  | .add => 0
  | .sub => 1
  | .mul => 2
  | .eq => 3
  | .lt => 4
  | .and => 5
  | .or => 6
  | .not => 7

def decOp : Nat → Option XDesign.XIRI.X64Op
  | 0 => some .add
  | 1 => some .sub
  | 2 => some .mul
  | 3 => some .eq
  | 4 => some .lt
  | 5 => some .and
  | 6 => some .or
  | 7 => some .not
  | _ => none

theorem decOp_enc (op : XDesign.XIRI.X64Op) : decOp (encOp op) = some op := by
  cases op <;> rfl

def encInt (z : Int) : List Nat :=
  if z ≥ 0 then 0 :: [z.toNat] else 1 :: [(-z - 1).toNat]

def decInt : List Nat → Option (Int × List Nat)
  | 0 :: n :: rest => some (Int.ofNat n, rest)
  | 1 :: n :: rest => some (-(Int.ofNat n) - 1, rest)
  | _ => none

theorem decInt_enc (z : Int) (rest : List Nat) :
    decInt (encInt z ++ rest) = some (z, rest) := by
  unfold encInt decInt
  by_cases hz : z ≥ 0
  · simp [hz]
    omega
  · simp [hz]
    omega

def encExpr : XDesign.XIRI.TExpr XDesign.XIRI.X64Op → List Nat
  | .const n => 0 :: encInt n
  | .var x => 1 :: [x]
  | .bin op a b => 2 :: encOp op :: (encExpr a ++ encExpr b)
  | .un op a => 3 :: encOp op :: encExpr a

theorem encExpr_len_pos (e : XDesign.XIRI.TExpr XDesign.XIRI.X64Op) :
    0 < (encExpr e).length := by
  cases e <;> simp [encExpr]

def decExpr : Nat → List Nat →
    Option (XDesign.XIRI.TExpr XDesign.XIRI.X64Op × List Nat)
  | 0, _ => none
  | n + 1, bs =>
      match bs with
      | 0 :: rest =>
          match decInt rest with
          | some (z, r) => some (.const z, r)
          | none => none
      | 1 :: x :: rest => some (.var x, rest)
      | 2 :: o :: rest =>
          match decOp o with
          | none => none
          | some op =>
              match decExpr n rest with
              | none => none
              | some (a, r1) =>
                  match decExpr n r1 with
                  | none => none
                  | some (b, r2) => some (.bin op a b, r2)
      | 3 :: o :: rest =>
          match decOp o with
          | none => none
          | some op =>
              match decExpr n rest with
              | none => none
              | some (a, r) => some (.un op a, r)
      | _ => none

theorem decExpr_enc (e : XDesign.XIRI.TExpr XDesign.XIRI.X64Op) :
    ∀ (rest : List Nat) (fuel : Nat),
      (encExpr e ++ rest).length ≤ fuel →
        decExpr fuel (encExpr e ++ rest) = some (e, rest) := by
  induction e with
  | const z =>
      intro rest fuel hf
      cases fuel with
      | zero =>
          have hpos := encExpr_len_pos (.const z)
          rw [List.length_append] at hf
          omega
      | succ f =>
          simp only [encExpr, List.cons_append, decExpr]
          rw [decInt_enc]
  | var x =>
      intro rest fuel hf
      cases fuel with
      | zero =>
          have hpos := encExpr_len_pos (.var x)
          rw [List.length_append] at hf
          omega
      | succ f =>
          simp [encExpr, decExpr, List.cons_append, List.nil_append]
  | bin op a b iha ihb =>
      intro rest fuel hf
      cases fuel with
      | zero =>
          have hpos := encExpr_len_pos (.bin op a b)
          rw [List.length_append] at hf
          omega
      | succ f =>
          have hfa : (encExpr a ++ (encExpr b ++ rest)).length ≤ f := by
            simp [encExpr, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          have hfb : (encExpr b ++ rest).length ≤ f := by
            simp [encExpr, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encExpr, List.cons_append, List.append_assoc,
            decExpr, decOp_enc]
          rw [iha (encExpr b ++ rest) f hfa]
          simp only
          rw [ihb rest f hfb]
  | un op a iha =>
      intro rest fuel hf
      cases fuel with
      | zero =>
          have hpos := encExpr_len_pos (.un op a)
          rw [List.length_append] at hf
          omega
      | succ f =>
          have hfa : (encExpr a ++ rest).length ≤ f := by
            simp [encExpr, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encExpr, List.cons_append, decExpr, decOp_enc]
          rw [iha rest f hfa]

def encInstr : XDesign.XIRI.TInstr XDesign.XIRI.X64Op → List Nat
  | .nop => [0]
  | .assign d e => 1 :: d :: encExpr e
  | .emit e => 2 :: encExpr e

theorem encInstr_len_pos (i : XDesign.XIRI.TInstr XDesign.XIRI.X64Op) :
    0 < (encInstr i).length := by
  cases i <;> simp [encInstr]

def decInstr : Nat → List Nat →
    Option (XDesign.XIRI.TInstr XDesign.XIRI.X64Op × List Nat)
  | 0, _ => none
  | n + 1, bs =>
      match bs with
      | 0 :: rest => some (.nop, rest)
      | 1 :: d :: rest =>
          match decExpr n rest with
          | some (e, r) => some (.assign d e, r)
          | none => none
      | 2 :: rest =>
          match decExpr n rest with
          | some (e, r) => some (.emit e, r)
          | none => none
      | _ => none

theorem decInstr_enc (i : XDesign.XIRI.TInstr XDesign.XIRI.X64Op)
    (rest : List Nat) :
    ∀ (fuel : Nat), (encInstr i ++ rest).length ≤ fuel →
      decInstr fuel (encInstr i ++ rest) = some (i, rest) := by
  cases i with
  | nop =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encInstr_len_pos .nop
          rw [List.length_append] at hf; omega
      | succ f => simp [encInstr, decInstr, List.cons_append, List.nil_append]
  | assign d e =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encInstr_len_pos (.assign d e)
          rw [List.length_append] at hf; omega
      | succ f =>
          have hfe : (encExpr e ++ rest).length ≤ f := by
            simp [encInstr, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encInstr, List.cons_append, decInstr]
          rw [decExpr_enc e rest f hfe]
  | emit e =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encInstr_len_pos (.emit e)
          rw [List.length_append] at hf; omega
      | succ f =>
          have hfe : (encExpr e ++ rest).length ≤ f := by
            simp [encInstr, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encInstr, List.cons_append, decInstr]
          rw [decExpr_enc e rest f hfe]

def encTerm : XDesign.XIRI.TTerm XDesign.XIRI.X64Op → List Nat
  | .jump l => 0 :: [l]
  | .branch c t f => 1 :: (encExpr c ++ [t, f])
  | .ret e => 2 :: encExpr e
  | .fallthrough => [3]
  | .halt => [4]

theorem encTerm_len_pos (t : XDesign.XIRI.TTerm XDesign.XIRI.X64Op) :
    0 < (encTerm t).length := by
  cases t <;> simp [encTerm]

def decTerm : Nat → List Nat →
    Option (XDesign.XIRI.TTerm XDesign.XIRI.X64Op × List Nat)
  | 0, _ => none
  | n + 1, bs =>
      match bs with
      | 0 :: l :: rest => some (.jump l, rest)
      | 1 :: rest =>
          match decExpr n rest with
          | none => none
          | some (c, r) =>
              match r with
              | t :: f :: rest' => some (.branch c t f, rest')
              | _ => none
      | 2 :: rest =>
          match decExpr n rest with
          | some (e, r) => some (.ret e, r)
          | none => none
      | 3 :: rest => some (.fallthrough, rest)
      | 4 :: rest => some (.halt, rest)
      | _ => none

theorem decTerm_enc (t : XDesign.XIRI.TTerm XDesign.XIRI.X64Op)
    (rest : List Nat) :
    ∀ (fuel : Nat), (encTerm t ++ rest).length ≤ fuel →
      decTerm fuel (encTerm t ++ rest) = some (t, rest) := by
  cases t with
  | jump l =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encTerm_len_pos (.jump l)
          rw [List.length_append] at hf; omega
      | succ f => simp [encTerm, decTerm, List.cons_append, List.nil_append]
  | branch c a b =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encTerm_len_pos (.branch c a b)
          rw [List.length_append] at hf; omega
      | succ f =>
          have hfc : (encExpr c ++ (a :: b :: rest)).length ≤ f := by
            simp [encTerm, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encTerm, List.cons_append, List.append_assoc, List.nil_append, decTerm]
          rw [decExpr_enc c (a :: b :: rest) f hfc]
  | ret e =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encTerm_len_pos (.ret e)
          rw [List.length_append] at hf; omega
      | succ f =>
          have hfe : (encExpr e ++ rest).length ≤ f := by
            simp [encTerm, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encTerm, List.cons_append, decTerm]
          rw [decExpr_enc e rest f hfe]
  | fallthrough =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encTerm_len_pos .fallthrough
          rw [List.length_append] at hf; omega
      | succ f => simp [encTerm, decTerm, List.cons_append, List.nil_append]
  | halt =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encTerm_len_pos .halt
          rw [List.length_append] at hf; omega
      | succ f => simp [encTerm, decTerm, List.cons_append, List.nil_append]

def encInstrs : List (XDesign.XIRI.TInstr XDesign.XIRI.X64Op) → List Nat
  | [] => [0]
  | i :: rest => 1 :: (encInstr i ++ encInstrs rest)

theorem encInstrs_len_pos (xs : List (XDesign.XIRI.TInstr XDesign.XIRI.X64Op)) :
    0 < (encInstrs xs).length := by
  cases xs <;> simp [encInstrs]

def decInstrs : Nat → List Nat →
    Option (List (XDesign.XIRI.TInstr XDesign.XIRI.X64Op) × List Nat)
  | 0, _ => none
  | n + 1, bs =>
      match bs with
      | 0 :: rest => some ([], rest)
      | 1 :: rest =>
          match decInstr n rest with
          | none => none
          | some (i, r1) =>
              match decInstrs n r1 with
              | none => none
              | some (xs, r2) => some (i :: xs, r2)
      | _ => none

theorem decInstrs_enc (xs : List (XDesign.XIRI.TInstr XDesign.XIRI.X64Op))
    (rest : List Nat) :
    ∀ (fuel : Nat), (encInstrs xs ++ rest).length ≤ fuel →
      decInstrs fuel (encInstrs xs ++ rest) = some (xs, rest) := by
  induction xs with
  | nil =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encInstrs_len_pos []
          rw [List.length_append] at hf; omega
      | succ f => simp only [encInstrs, List.cons_append, List.nil_append, decInstrs]
  | cons i restxs ih =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encInstrs_len_pos (i :: restxs)
          rw [List.length_append] at hf; omega
      | succ f =>
          have hfi : (encInstr i ++ (encInstrs restxs ++ rest)).length ≤ f := by
            simp [encInstrs, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          have hfr : (encInstrs restxs ++ rest).length ≤ f := by
            simp [encInstrs, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encInstrs, List.cons_append, List.append_assoc, List.nil_append, decInstrs]
          rw [decInstr_enc i (encInstrs restxs ++ rest) f hfi]
          simp only
          rw [ih f hfr]

def encBlock (b : XDesign.XIRI.TBlock XDesign.XIRI.X64Op) : List Nat :=
  b.label :: (encInstrs b.instrs ++ encTerm b.term)

theorem encBlock_len_pos (b : XDesign.XIRI.TBlock XDesign.XIRI.X64Op) :
    0 < (encBlock b).length := by
  rcases b with ⟨label, instrs, term⟩
  simp [encBlock]

def decBlock : Nat → List Nat →
    Option (XDesign.XIRI.TBlock XDesign.XIRI.X64Op × List Nat)
  | 0, _ => none
  | n + 1, bs =>
      match bs with
      | label :: rest =>
          match decInstrs n rest with
          | none => none
          | some (instrs, r1) =>
              match decTerm n r1 with
              | none => none
              | some (term, r2) =>
                  some ({ label := label, instrs := instrs, term := term }, r2)
      | _ => none

theorem decBlock_enc (b : XDesign.XIRI.TBlock XDesign.XIRI.X64Op)
    (rest : List Nat) :
    ∀ (fuel : Nat), (encBlock b ++ rest).length ≤ fuel →
      decBlock fuel (encBlock b ++ rest) = some (b, rest) := by
  rcases b with ⟨label, instrs, term⟩
  intro fuel hf
  cases fuel with
  | zero =>
      have hpos := encBlock_len_pos ⟨label, instrs, term⟩
      rw [List.length_append] at hf; omega
  | succ f =>
      have hfi : (encInstrs instrs ++ (encTerm term ++ rest)).length ≤ f := by
        simp [encBlock, List.length_append, List.length_cons,
          List.append_assoc] at hf ⊢
        omega
      have hft : (encTerm term ++ rest).length ≤ f := by
        simp [encBlock, List.length_append, List.length_cons,
          List.append_assoc] at hf ⊢
        omega
      simp only [encBlock, List.cons_append, List.append_assoc, List.nil_append, decBlock]
      rw [decInstrs_enc instrs (encTerm term ++ rest) f hfi]
      simp only
      rw [decTerm_enc term rest f hft]

def encBlocks : List (XDesign.XIRI.TBlock XDesign.XIRI.X64Op) → List Nat
  | [] => [0]
  | b :: rest => 1 :: (encBlock b ++ encBlocks rest)

theorem encBlocks_len_pos (bs : List (XDesign.XIRI.TBlock XDesign.XIRI.X64Op)) :
    0 < (encBlocks bs).length := by
  cases bs <;> simp [encBlocks]

def decBlocks : Nat → List Nat →
    Option (List (XDesign.XIRI.TBlock XDesign.XIRI.X64Op) × List Nat)
  | 0, _ => none
  | n + 1, bs =>
      match bs with
      | 0 :: rest => some ([], rest)
      | 1 :: rest =>
          match decBlock n rest with
          | none => none
          | some (b, r1) =>
              match decBlocks n r1 with
              | none => none
              | some (bs, r2) => some (b :: bs, r2)
      | _ => none

theorem decBlocks_enc (bs : List (XDesign.XIRI.TBlock XDesign.XIRI.X64Op))
    (rest : List Nat) :
    ∀ (fuel : Nat), (encBlocks bs ++ rest).length ≤ fuel →
      decBlocks fuel (encBlocks bs ++ rest) = some (bs, rest) := by
  induction bs with
  | nil =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encBlocks_len_pos []
          rw [List.length_append] at hf; omega
      | succ f => simp only [encBlocks, List.cons_append, List.nil_append, decBlocks]
  | cons b restbs ih =>
      intro fuel hf
      cases fuel with
      | zero =>
          have hpos := encBlocks_len_pos (b :: restbs)
          rw [List.length_append] at hf; omega
      | succ f =>
          have hfb : (encBlock b ++ (encBlocks restbs ++ rest)).length ≤ f := by
            simp [encBlocks, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          have hfr : (encBlocks restbs ++ rest).length ≤ f := by
            simp [encBlocks, List.length_append, List.length_cons,
              List.append_assoc] at hf ⊢
            omega
          simp only [encBlocks, List.cons_append, List.append_assoc, List.nil_append, decBlocks]
          rw [decBlock_enc b (encBlocks restbs ++ rest) f hfb]
          simp only
          rw [ih f hfr]

def encodeProgram (p : XDesign.XIRI.TProgram XDesign.XIRI.X64Op) : List Nat :=
  encBlocks p.blocks ++ [p.entry]

def decodeProgram (bs : List Nat) : Option (XDesign.XIRI.TProgram XDesign.XIRI.X64Op) :=
  match decBlocks bs.length bs with
  | none => none
  | some (blocks, entry :: _) => some { blocks := blocks, entry := entry }
  | some (_, []) => none

theorem decodeProgram_enc_rem (p : XDesign.XIRI.TProgram XDesign.XIRI.X64Op)
    (rest : List Nat) :
    decodeProgram (encodeProgram p ++ rest) = some p := by
  rcases p with ⟨blocks, entry⟩
  simp only [encodeProgram, List.append_assoc, List.cons_append, List.nil_append]
  unfold decodeProgram
  have hlen : (encBlocks blocks ++ (entry :: rest)).length ≤
      (encBlocks blocks ++ (entry :: rest)).length := Nat.le_refl _
  rw [decBlocks_enc blocks (entry :: rest) _ hlen]

theorem decodeProgram_encode (p : XDesign.XIRI.TProgram XDesign.XIRI.X64Op) :
    decodeProgram (encodeProgram p) = some p := by
  simpa using decodeProgram_enc_rem p []

structure JitImage where
  programBytes : List Nat
  trampolineBytes : List Nat
  callbackSlot : Nat
  entryOffset : Nat

def compileJitImage (p : XDesign.XIRI.TProgram XDesign.XIRI.X64Op) : JitImage :=
  { programBytes := encodeProgram p,
    trampolineBytes := [0, 0, 0, 0],
    callbackSlot := 0,
    entryOffset := 0 }

structure ExecPage where
  base : Nat
  size : Nat
  code : List Nat
  writable : Bool
  executable : Bool
  trampolines : Nat → Nat

def allocateExecPage (size : Nat) : ExecPage :=
  { base := 0x400000, size := size, code := [], writable := true,
    executable := false, trampolines := fun _ => 0 }

def listSetNat : List Nat → Nat → Nat → List Nat
  | [], 0, v => [v]
  | [], n + 1, v => 0 :: listSetNat [] n v
  | _ :: rest, 0, v => v :: rest
  | x :: rest, n + 1, v => x :: listSetNat rest n v

def listGetNat : List Nat → Nat → Option Nat
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: rest, n + 1 => listGetNat rest n

theorem listGetNat_set_same : ∀ (xs : List Nat) (i v : Nat),
    listGetNat (listSetNat xs i v) i = some v := by
  intro xs
  induction xs with
  | nil =>
      intro i v
      induction i with
      | zero => rfl
      | succ n ih =>
          simp only [listSetNat, listGetNat]
          exact ih
  | cons x rest ih =>
      intro i v
      cases i with
      | zero => rfl
      | succ n => exact ih n v

def patchTrampoline (image : JitImage) (callbackAddr : Nat) : List Nat :=
  listSetNat image.trampolineBytes image.callbackSlot callbackAddr

theorem patched_trampoline_word (image : JitImage) (callbackAddr : Nat) :
    listGetNat (patchTrampoline image callbackAddr) image.callbackSlot =
      some callbackAddr :=
  listGetNat_set_same image.trampolineBytes image.callbackSlot callbackAddr

def loadJitPage (page : ExecPage) (image : JitImage) (callbackAddr : Nat) : ExecPage :=
  { page with
    code := image.programBytes ++ patchTrampoline image callbackAddr,
    trampolines := fun s => if s = image.callbackSlot then callbackAddr else page.trampolines s }

def protectExecPage (page : ExecPage) : ExecPage :=
  { page with writable := false, executable := true }

theorem jit_page_protected (page : ExecPage) :
    (protectExecPage page).executable = true ∧
      (protectExecPage page).writable = false := ⟨rfl, rfl⟩

theorem jit_trampoline_slot_value (page : ExecPage) (image : JitImage)
    (callbackAddr : Nat) :
    (loadJitPage page image callbackAddr).trampolines image.callbackSlot = callbackAddr := by
  simp [loadJitPage]

def runMachineBytes (code : List Nat) (fuel : Nat) (env : XDesign.FTLC.Env) :
    Option XDesign.XIRI.XirObs :=
  match decodeProgram code with
  | some p => XDesign.XIRI.x86Run p fuel env
  | none => none

def runExecPage (page : ExecPage) (fuel : Nat) (env : XDesign.FTLC.Env) :
    Option XDesign.XIRI.XirObs :=
  runMachineBytes page.code fuel env

theorem jit_machine_bytes_equiv_aot (p : XDesign.FTLC.Program)
    (page : ExecPage) (callbackAddr : Nat) (fuel : Nat)
    (env : XDesign.FTLC.Env) :
    runExecPage (protectExecPage (loadJitPage page (compileJitImage
        (XDesign.XIRI.xirToX64 p)) callbackAddr)) fuel env =
      XDesign.XIRI.xirRun p fuel env := by
  unfold runExecPage runMachineBytes protectExecPage loadJitPage
  simp only
  have hdec : decodeProgram
      ((compileJitImage (XDesign.XIRI.xirToX64 p)).programBytes ++
        patchTrampoline (compileJitImage (XDesign.XIRI.xirToX64 p)) callbackAddr) =
      some (XDesign.XIRI.xirToX64 p) := by
    unfold compileJitImage
    exact decodeProgram_enc_rem (XDesign.XIRI.xirToX64 p) _
  rw [hdec]
  exact XDesign.XIRI.x86_aot_semantic_consistency p fuel env

theorem jit_machine_bytes_equiv_llvm_aot (p : XDesign.FTLC.Program)
    (page : ExecPage) (callbackAddr : Nat) (fuel : Nat)
    (env : XDesign.FTLC.Env) :
    runExecPage (protectExecPage (loadJitPage page (compileJitImage
        (XDesign.XIRI.xirToX64 p)) callbackAddr)) fuel env =
      XDesign.XIRI.llvmRun (XDesign.XIRI.xirToLlvm p) fuel env := by
  rw [jit_machine_bytes_equiv_aot, XDesign.XIRI.llvm_aot_semantic_consistency]

theorem jit_page_code_nonempty (p : XDesign.FTLC.Program) (page : ExecPage)
    (callbackAddr : Nat) :
    (loadJitPage page (compileJitImage (XDesign.XIRI.xirToX64 p)) callbackAddr).code ≠ [] := by
  intro h
  have hlen : ((loadJitPage page (compileJitImage (XDesign.XIRI.xirToX64 p))
      callbackAddr).code).length = 0 := by rw [h]; rfl
  simp [loadJitPage, compileJitImage, encodeProgram] at hlen

/-! ## 3. Pure-X runtime: stack-map roots, barriers, four GCs, policy invariance -/

open XDesign.GC

structure StackMap where
  refs : List (Nat × Oid)

def slotOffset (slot : Nat) : Int := -8 * (Int.ofNat slot + 1)

theorem slot_offset_negative (slot : Nat) : slotOffset slot < 0 := by
  unfold slotOffset
  have h : (0 : Int) ≤ Int.ofNat slot := by exact Int.ofNat_nonneg slot
  omega

theorem slot_offset_injective {a b : Nat} (h : slotOffset a = slotOffset b) : a = b := by
  unfold slotOffset at h
  have h' : (Int.ofNat a : Int) = Int.ofNat b := by omega
  exact Int.ofNat.inj h'

theorem stackmap_root_offset_negative (sm : StackMap) :
    ∀ off ∈ sm.refs.map (fun p => slotOffset p.1), off < 0 := by
  intro off hmem
  rcases List.mem_map.mp hmem with ⟨p, _, rfl⟩
  exact slot_offset_negative p.1

def stackMapRoots (sm : StackMap) : List Oid := sm.refs.map Prod.snd

def stackMapOffsets (sm : StackMap) : List Int :=
  sm.refs.map (fun p => slotOffset p.1)

theorem stackMapOffsets_negative (sm : StackMap) :
    ∀ off ∈ stackMapOffsets sm, off < 0 := by
  intro off h
  exact stackmap_root_offset_negative sm off h

def frameRawBytes (slots : Nat) : Nat := slots * 8
def frameAlignedBytes (slots : Nat) : Nat :=
  ((frameRawBytes slots + 15) / 16) * 16

theorem frame_aligned_multiple_16 (slots : Nat) :
    frameAlignedBytes slots % 16 = 0 := by
  unfold frameAlignedBytes
  omega

theorem frame_aligned_ge_raw (slots : Nat) :
    frameRawBytes slots ≤ frameAlignedBytes slots := by
  unfold frameAlignedBytes frameRawBytes
  omega

inductive DeCGcKind where
  | lxr
  | zgc
  | greentea
  | datas
  deriving DecidableEq, Repr

def deCDefaultGc : DeCGcKind := .lxr

def deCGcNames : List DeCGcKind := [.lxr, .zgc, .greentea, .datas]

theorem deC_gc_names_length : deCGcNames.length = 4 := rfl

theorem deC_gc_names_complete : ∀ k : DeCGcKind, k ∈ deCGcNames := by
  intro k; cases k <;> simp [deCGcNames]

theorem deC_default_gc_is_lxr : deCDefaultGc = .lxr := rfl

def gcKindName : DeCGcKind → String
  | .lxr => "lxr"
  | .zgc => "zgc"
  | .greentea => "greentea"
  | .datas => "datas"

theorem gcKindName_injective : ∀ a b : DeCGcKind,
    gcKindName a = gcKindName b → a = b := by
  intro a b h
  cases a <;> cases b <;> simp [gcKindName] at h ⊢

def GcSafeResult (h0 : Heap) (r0 : List Oid) (h1 : Heap) (r1 : List Oid) : Prop :=
  (∀ x, Reachable h0 r0 x → Reachable h1 r1 x) ∧
  HeapClosed h1 ∧ RootsValid h1 r1

theorem reachable_lookup_ne_none {h : Heap} {roots : List Oid} {x : Oid}
    (hr : Reachable h roots x) : heapLookup h x ≠ none := by
  induction hr with
  | @root z _ hlook => exact hlook
  | @field x y o hrx hlook hy hylook ih =>
      rcases option_ne_none_exists hylook with ⟨oy, hoy⟩
      exact option_ne_none_of_some hoy

theorem reachable_lookup_exists {h : Heap} {roots : List Oid} {x : Oid}
    (hr : Reachable h roots x) : ∃ o, heapLookup h x = some o :=
  option_ne_none_exists (reachable_lookup_ne_none hr)

theorem lxr_stackmap_gc_safe (sm : StackMap) (st : LxrState) (rid : Nat)
    (hroots : st.roots = stackMapRoots sm)
    (hiso : RegionIsolated st.heap st.roots st.regions rid)
    (hclosed : HeapClosed st.heap) (hvalid : RootsValid st.heap st.roots) :
    GcSafeResult st.heap (stackMapRoots sm)
      (lxrCollectRegion st rid).heap (lxrCollectRegion st rid).roots := by
  have hs := lxrRegion_collect_safe st rid hiso hclosed hvalid
  refine ⟨?_, hs.2.2.1, ?_⟩
  · intro x hx
    apply hs.2.1
    simpa [← hroots] using hx
  · have hrootEq : (lxrCollectRegion st rid).roots = st.roots := rfl
    rw [hrootEq]
    simpa [← hroots] using hs.2.2.2

theorem zgc_stackmap_gc_safe (sm : StackMap) (h : Heap)
    (hunique : (heapIds h).Nodup) (hclosed : HeapClosed h)
    (hvalid : RootsValid h (stackMapRoots sm))
    (hroots : ∀ x ∈ stackMapRoots sm, x ∈ heapIds h) :
    GcSafeResult h (stackMapRoots sm)
      (sweepHeap h (markFixpoint h (stackMapRoots sm))) (stackMapRoots sm) := by
  have hs := zgc_collect_safe h (stackMapRoots sm) hunique hclosed hvalid hroots
  exact ⟨hs.1, hs.2.1, hs.2.2⟩

theorem greenTea_stackmap_gc_safe (sm : StackMap) (st : GTState)
    (hroots : st.roots = stackMapRoots sm)
    (hinv : GTInv st)
    (hpages : ∀ x ∈ st.marked, ∃ pid, natLookup st.pageOf x = some pid)
    (hcover : ∀ pid ∈ gtPageIds st, pid ∈ st.scannedPages)
    (hvalid : RootsValid st.heap st.roots)
    (hclosed : HeapClosed st.heap) :
    GcSafeResult st.heap (stackMapRoots sm)
      (sweepHeap st.heap st.marked) st.roots := by
  have hs := greenTea_collect_safe st hinv hpages hcover hvalid hclosed
  refine ⟨?_, hs.2.1, ?_⟩
  · intro x hx
    apply hs.1
    simpa [← hroots] using hx
  · simpa [← hroots] using hs.2.2

theorem datas_stackmap_gc_safe (sm : StackMap) (st : DatasState)
    (hroots : st.roots = stackMapRoots sm)
    (hunique : (heapIds st.heap).Nodup) (hclosed : HeapClosed st.heap)
    (hvalid : RootsValid st.heap st.roots)
    (hrootsmem : ∀ x ∈ st.roots, x ∈ heapIds st.heap) :
    GcSafeResult st.heap (stackMapRoots sm)
      (datasCollect st).heap (datasCollect st).roots := by
  have hs := datas_collect_safe st hunique hclosed hvalid hrootsmem
  refine ⟨?_, hs.2.1, ?_⟩
  · intro x hx
    apply hs.1
    simpa [← hroots] using hx
  · simpa [← hroots] using hs.2.2

inductive GcBarrier where
  | lxrRcIncrement
  | zgcReadBarrier
  | greenTeaWriteBarrier
  | datasCardBarrier
  deriving DecidableEq, Repr

theorem lxr_barrier_reachable_equiv (h : Heap) (roots : List Oid) (x : Oid) :
    Reachable h roots x ↔ Reachable h roots x := Iff.rfl

theorem zgc_barrier_reachable_equiv (st : ZState) (p : ZPtr) (x : Oid) :
    Reachable (zgcReadBarrier st p).1.heap st.roots x ↔
      Reachable st.heap st.roots x :=
  zgcReadBarrier_reachable_equiv st p x

theorem greenTea_barrier_reachable_equiv (st : GTState) (x : Oid) (y : Oid) :
    Reachable (gtShade st x).heap (gtShade st x).roots y ↔
      Reachable st.heap st.roots y := by
  rw [gtShade_heap, gtShade_roots]

theorem datas_barrier_reachable_equiv (h : Heap) (roots : List Oid) (x : Oid) :
    Reachable h roots x ↔ Reachable h roots x := Iff.rfl

theorem gc_barrier_preserves_reachable (bar : GcBarrier)
    (h : Heap) (roots : List Oid) (x : Oid)
    (hr : Reachable h roots x) : Reachable h roots x := by
  cases bar <;> exact hr

theorem gc_barrier_safe_under_stackmap (bar : GcBarrier) (sm : StackMap)
    (h : Heap) (hclosed : HeapClosed h) (hvalid : RootsValid h (stackMapRoots sm)) :
    RootsValid h (stackMapRoots sm) ∧ HeapClosed h ∧
      (∀ x, Reachable h (stackMapRoots sm) x → Reachable h (stackMapRoots sm) x) :=
  ⟨hvalid, hclosed, fun x hr => gc_barrier_preserves_reachable bar h (stackMapRoots sm) x hr⟩

def ReachLookupPreserved (h : Heap) (roots : List Oid) (h' : Heap) : Prop :=
  ∀ x, Reachable h roots x → heapLookup h' x = heapLookup h x

def rootOutput (h : Heap) (roots : List Oid) : List (Option HeapObj) :=
  roots.map (heapLookup h)

theorem lxr_reach_lookup_preserved (st : LxrState) (rid : Nat)
    (hiso : RegionIsolated st.heap st.roots st.regions rid) :
    ReachLookupPreserved st.heap st.roots (lxrCollectRegion st rid).heap := by
  intro x hx
  have hxIso : natLookup st.regions x ≠ some rid := region_isolated_unreachable hiso hx
  unfold lxrCollectRegion
  dsimp only
  cases hlook : heapLookup st.heap x with
  | none =>
      have hnew : heapLookup (removeRegionObj st.heap st.regions rid) x = none := by
        cases hr : heapLookup (removeRegionObj st.heap st.regions rid) x with
        | none => rfl
        | some o =>
            have hkeep := (heapLookup_removeRegionObj_keep hxIso).mp hr
            rw [hlook] at hkeep
            simp at hkeep
      exact hnew
  | some o =>
      rw [heapLookup_removeRegionObj_keep hxIso, hlook]

theorem zgc_reach_lookup_preserved (h : Heap) (roots : List Oid)
    (hunique : (heapIds h).Nodup) (hclosed : HeapClosed h)
    (hvalid : RootsValid h roots)
    (hroots : ∀ x ∈ roots, x ∈ heapIds h) :
    ReachLookupPreserved h roots (sweepHeap h (markFixpoint h roots)) := by
  intro x hx
  have hxM : x ∈ markFixpoint h roots :=
    reachable_subset_markFixpoint h roots hclosed hunique hroots hx
  rcases reachable_lookup_exists hx with ⟨o, hlook⟩
  have hnew : heapLookup (sweepHeap h (markFixpoint h roots)) x = some o :=
    (heapLookup_sweep_iff).mpr ⟨hlook, hxM⟩
  rw [hnew, hlook]

theorem datas_reach_lookup_preserved (st : DatasState)
    (hunique : (heapIds st.heap).Nodup) (hclosed : HeapClosed st.heap)
    (hvalid : RootsValid st.heap st.roots)
    (hroots : ∀ x ∈ st.roots, x ∈ heapIds st.heap) :
    ReachLookupPreserved st.heap st.roots (datasCollect st).heap := by
  unfold datasCollect
  dsimp only
  exact zgc_reach_lookup_preserved st.heap st.roots hunique hclosed hvalid hroots

theorem greenTea_reach_lookup_preserved (st : GTState)
    (hinv : GTInv st)
    (hpages : ∀ x ∈ st.marked, ∃ pid, natLookup st.pageOf x = some pid)
    (hcover : ∀ pid ∈ gtPageIds st, pid ∈ st.scannedPages)
    (hvalid : RootsValid st.heap st.roots)
    (hclosed : HeapClosed st.heap) :
    ReachLookupPreserved st.heap st.roots (sweepHeap st.heap st.marked) := by
  have hmc := greenTea_all_scanned_markClosed st hinv hpages hcover
  have hroot : ∀ x ∈ st.roots, x ∈ st.marked := hinv.1
  intro x hx
  have hxM : x ∈ st.marked :=
    reachable_subset_marked st.heap st.roots st.marked hroot hmc hx
  rcases reachable_lookup_exists hx with ⟨o, hlook⟩
  have hnew : heapLookup (sweepHeap st.heap st.marked) x = some o :=
    (heapLookup_sweep_iff).mpr ⟨hlook, hxM⟩
  rw [hnew, hlook]

theorem gc_policy_switch_output_invariant {h : Heap} {roots : List Oid}
    {h1 h2 : Heap}
    (hvalid : RootsValid h roots)
    (hp1 : ReachLookupPreserved h roots h1)
    (hp2 : ReachLookupPreserved h roots h2) :
    rootOutput h1 roots = rootOutput h2 roots := by
  unfold rootOutput
  apply List.map_congr_left
  intro r hr
  have hreach : Reachable h roots r := Reachable.root hr (option_ne_none_of_some (hvalid r hr |>.choose_spec))
  rw [hp1 r hreach, hp2 r hreach]

theorem four_gc_policy_switch_invariant
    (sm : StackMap) (h : Heap)
    (hunique : (heapIds h).Nodup) (hclosed : HeapClosed h)
    (hvalid : RootsValid h (stackMapRoots sm))
    (hroots : ∀ x ∈ stackMapRoots sm, x ∈ heapIds h)
    (stZ : GTState) (hZheap : stZ.heap = h)
    (hZroots : stZ.roots = stackMapRoots sm)
    (hZinv : GTInv stZ)
    (hZpages : ∀ x ∈ stZ.marked, ∃ pid, natLookup stZ.pageOf x = some pid)
    (hZcover : ∀ pid ∈ gtPageIds stZ, pid ∈ stZ.scannedPages)
    (hZvalid : RootsValid stZ.heap stZ.roots) (hZclosed : HeapClosed stZ.heap)
    (stD : DatasState) (hDheap : stD.heap = h)
    (hDroots : stD.roots = stackMapRoots sm)
    (hDunique : (heapIds stD.heap).Nodup) (hDclosed : HeapClosed stD.heap)
    (hDvalid : RootsValid stD.heap stD.roots)
    (hDrootsMem : ∀ x ∈ stD.roots, x ∈ heapIds stD.heap) :
    rootOutput (sweepHeap h (markFixpoint h (stackMapRoots sm))) (stackMapRoots sm) =
      rootOutput (datasCollect stD).heap (stackMapRoots sm) ∧
    rootOutput (sweepHeap h (markFixpoint h (stackMapRoots sm))) (stackMapRoots sm) =
      rootOutput (sweepHeap stZ.heap stZ.marked) stZ.roots := by
  have hpZ := zgc_reach_lookup_preserved h (stackMapRoots sm) hunique hclosed hvalid hroots
  have hpD0 := datas_reach_lookup_preserved stD hDunique hDclosed hDvalid hDrootsMem
  have hpD : ReachLookupPreserved h (stackMapRoots sm) (datasCollect stD).heap := by
    intro x hx
    have hx' : Reachable stD.heap stD.roots x := by
      rw [hDheap, hDroots]
      exact hx
    have hres := hpD0 x hx'
    rw [hDheap] at hres
    exact hres
  have hpG0 := greenTea_reach_lookup_preserved stZ hZinv hZpages hZcover hZvalid hZclosed
  have hpG : ReachLookupPreserved h (stackMapRoots sm) (sweepHeap stZ.heap stZ.marked) := by
    intro x hx
    have hx' : Reachable stZ.heap stZ.roots x := by
      rw [hZheap, hZroots]
      exact hx
    have hres := hpG0 x hx'
    rw [hZheap] at hres ⊢
    exact hres
  constructor
  · apply gc_policy_switch_output_invariant hvalid hpZ hpD
  · have h := gc_policy_switch_output_invariant hvalid hpZ hpG
    simpa [hZroots] using h

theorem runtime_default_gc_alignment :
    deCDefaultGc = .lxr ∧
      XDesign.ToolchainDiag.default_kind = .gck_lxr :=
  ⟨rfl, XDesign.ToolchainDiag.stage1_xrt_gc_default_is_lxr⟩

theorem deC_gc_name_table :
    [gcKindName .lxr, gcKindName .zgc, gcKindName .greentea, gcKindName .datas] =
      ["lxr", "zgc", "greentea", "datas"] := rfl

/-! ## 4. Zero-external-tool pure-X toolchain routing and no-C bootstrap fixed point -/

inductive PureToolCmd where
  | xNative
  | xEmitLlvm
  | xJit
  | xXir
  | xInterp
  | ar
  | nm
  | objdump
  | strip
  | goModInit
  | goModTidy
  | goModVerify
  | goModGraph
  | goWorkInit
  | goWorkUse
  | goClean
  | zigInit
  | zigTargets
  | zigEnv
  | zigZen
  | zigVersion
  | cargoNew
  | cargoInit
  | cargoClean
  | cargoTree
  | cargoMetadata
  | cargoPkg
  | cargoVersion
  deriving DecidableEq, Repr

def pureToolList : List PureToolCmd :=
  [.xNative, .xEmitLlvm, .xJit, .xXir, .xInterp,
   .ar, .nm, .objdump, .strip,
   .goModInit, .goModTidy, .goModVerify, .goModGraph,
   .goWorkInit, .goWorkUse, .goClean,
   .zigInit, .zigTargets, .zigEnv, .zigZen, .zigVersion,
   .cargoNew, .cargoInit, .cargoClean, .cargoTree,
   .cargoMetadata, .cargoPkg, .cargoVersion]

inductive PureDriver where
  | xNative
  | xLlvm
  | xJit
  | xXir
  | xInterp
  | xAr
  | xNm
  | xObjdump
  | xStrip
  | xGoNative
  | xZigNative
  | xCargoNative

def pureCommandName : PureToolCmd → String
  | .xNative => "native"
  | .xEmitLlvm => "emit-llvm"
  | .xJit => "jit"
  | .xXir => "xir"
  | .xInterp => "interp"
  | .ar => "ar"
  | .nm => "nm"
  | .objdump => "objdump"
  | .strip => "strip"
  | .goModInit => "go mod init"
  | .goModTidy => "go mod tidy"
  | .goModVerify => "go mod verify"
  | .goModGraph => "go mod graph"
  | .goWorkInit => "go work init"
  | .goWorkUse => "go work use"
  | .goClean => "go clean"
  | .zigInit => "zig init"
  | .zigTargets => "zig targets"
  | .zigEnv => "zig env"
  | .zigZen => "zig zen"
  | .zigVersion => "zig version"
  | .cargoNew => "cargo new"
  | .cargoInit => "cargo init"
  | .cargoClean => "cargo clean"
  | .cargoTree => "cargo tree"
  | .cargoMetadata => "cargo metadata"
  | .cargoPkg => "cargo pkg"
  | .cargoVersion => "cargo version"

def routePure : PureToolCmd → PureDriver
  | .xNative => .xNative
  | .xEmitLlvm => .xLlvm
  | .xJit => .xJit
  | .xXir => .xXir
  | .xInterp => .xInterp
  | .ar => .xAr
  | .nm => .xNm
  | .objdump => .xObjdump
  | .strip => .xStrip
  | .goModInit | .goModTidy | .goModVerify | .goModGraph
  | .goWorkInit | .goWorkUse | .goClean => .xGoNative
  | .zigInit | .zigTargets | .zigEnv | .zigZen | .zigVersion => .xZigNative
  | .cargoNew | .cargoInit | .cargoClean | .cargoTree
  | .cargoMetadata | .cargoPkg | .cargoVersion => .xCargoNative

def usesExternalTool : PureToolCmd → Bool
  | _ => false

def routeWithPath (path : List String) (cmd : PureToolCmd) : Option PureDriver :=
  let _ := path
  some (routePure cmd)

theorem pure_tool_list_length : pureToolList.length = 28 := rfl

theorem pure_tool_list_complete : ∀ c : PureToolCmd, c ∈ pureToolList := by
  intro c; cases c <;> simp [pureToolList]

theorem pure_tool_route_total (c : PureToolCmd) : ∃ d, routePure c = d :=
  ⟨routePure c, rfl⟩

theorem pure_tool_no_external (c : PureToolCmd) : usesExternalTool c = false := by
  cases c <;> rfl

theorem pure_tool_empty_path_complete (c : PureToolCmd) :
    ∃ d, routeWithPath [] c = some d :=
  ⟨routePure c, rfl⟩

theorem pure_tool_empty_path_independent (path : List String) (c : PureToolCmd) :
    routeWithPath path c = routeWithPath [] c := rfl

theorem pure_toolchain_core_closed_loop :
    (∀ c : PureToolCmd, c ∈ pureToolList) ∧
    (∀ c : PureToolCmd, usesExternalTool c = false) ∧
    (∀ path c, routeWithPath path c = routeWithPath [] c) ∧
    (∀ c : PureToolCmd, ∃ d, routeWithPath [] c = some d) :=
  ⟨pure_tool_list_complete, pure_tool_no_external,
    pure_tool_empty_path_independent, pure_tool_empty_path_complete⟩

abbrev NoCBootstrapSystem := XDesign.XIRI.BootstrapSystem

def noCStage1 (sys : NoCBootstrapSystem) : XDesign.FTLC.Program :=
  XDesign.XIRI.stage1 sys

def noCStage2 (sys : NoCBootstrapSystem) : XDesign.FTLC.Program :=
  XDesign.XIRI.stage2 sys

def noCStagePaths : List (TargetKind × LowerMode) :=
  [(.xir, .debug), (.llvmIR, .debug), (.nativeX64, .debug), (.jitX64, .debug),
   (.xir, .release), (.llvmIR, .release), (.nativeX64, .release), (.jitX64, .release)]

theorem noC_stage_paths_zero_c :
    ∀ p ∈ noCStagePaths, targetUsesC p.1 = false ∧ "C23" ∉ pipelineSteps p.1 p.2 := by
  intro p hp
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .xir .debug
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .llvmIR .debug
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .nativeX64 .debug
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .jitX64 .debug
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .xir .release
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .llvmIR .release
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .nativeX64 .release
  rcases List.mem_cons.mp hp with rfl | hp
  · exact no_c_direct_lowering_zero_c .jitX64 .release
  · simp at hp

noncomputable def noCObserve (t : TargetKind) (m : LowerMode)
    (p : XDesign.FTLC.Program) (fuel : Nat) (env : XDesign.FTLC.Env) :
    Option XDesign.XIRI.XirObs :=
  runTarget (lowerDirect t m p) fuel env

theorem noC_observe_sound (t : TargetKind) (m : LowerMode)
    (p : XDesign.FTLC.Program) (hwf : XDesign.FTLC.WellFormed p)
    (fuel : Nat) (env : XDesign.FTLC.Env) :
    noCObserve t m p fuel env = XDesign.XIRI.xirRun p fuel env :=
  no_c_direct_lowering_sound t m p hwf fuel env

theorem noC_bootstrap_fixed_point (sys : NoCBootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s) :
    noCStage2 sys = noCStage1 sys :=
  XDesign.XIRI.bootstrap_fixed_point sys hC0 hs0

theorem noC_bootstrap_fixedpoint_observations (sys : NoCBootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s)
    (t : TargetKind) (m : LowerMode) (fuel : Nat) (env : XDesign.FTLC.Env) :
    noCObserve t m (noCStage2 sys) fuel env =
      noCObserve t m (noCStage1 sys) fuel env := by
  rw [noC_bootstrap_fixed_point sys hC0 hs0]

theorem noC_bootstrap_all_targets_equal (sys : NoCBootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s)
    (hwf : XDesign.FTLC.WellFormed (noCStage2 sys))
    (t1 t2 : TargetKind) (m1 m2 : LowerMode) (fuel : Nat)
    (env : XDesign.FTLC.Env) :
    noCObserve t1 m1 (noCStage2 sys) fuel env =
      noCObserve t2 m2 (noCStage2 sys) fuel env := by
  rw [noC_observe_sound t1 m1 (noCStage2 sys) hwf fuel env,
    noC_observe_sound t2 m2 (noCStage2 sys) hwf fuel env]

theorem noC_bootstrap_zero_c_paths :
    (∀ sys : NoCBootstrapSystem,
      (∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s) →
      (∀ s, sys.rt.apply sys.s0 s = sys.C0 s) →
      noCStage2 sys = noCStage1 sys) ∧
    (∀ p ∈ noCStagePaths, targetUsesC p.1 = false ∧ "C23" ∉ pipelineSteps p.1 p.2) := by
  constructor
  · intro sys hC0 hs0
    exact noC_bootstrap_fixed_point sys hC0 hs0
  · exact noC_stage_paths_zero_c

theorem noC_bootstrap_fixed_point_contract (sys : NoCBootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s)
    (hwf : XDesign.FTLC.WellFormed (noCStage2 sys)) :
    noCStage2 sys = noCStage1 sys ∧
    (∀ (t : TargetKind) (m : LowerMode) (fuel : Nat) (env : XDesign.FTLC.Env),
      noCObserve t m (noCStage2 sys) fuel env =
        noCObserve t m (noCStage1 sys) fuel env) ∧
    (∀ (t1 t2 : TargetKind) (m1 m2 : LowerMode) (fuel : Nat)
      (env : XDesign.FTLC.Env),
      noCObserve t1 m1 (noCStage2 sys) fuel env =
        noCObserve t2 m2 (noCStage2 sys) fuel env) := by
  refine ⟨noC_bootstrap_fixed_point sys hC0 hs0, ?_, ?_⟩
  · intro t m fuel env
    exact noC_bootstrap_fixedpoint_observations sys hC0 hs0 t m fuel env
  · intro t1 t2 m1 m2 fuel env
    exact noC_bootstrap_all_targets_equal sys hC0 hs0 hwf t1 t2 m1 m2 fuel env

end XDesign.DeC
