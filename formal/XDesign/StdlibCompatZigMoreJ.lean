/-
  XDesign.Stdlib.CompatZigMoreJ
  -----------------------------
  Complementary Lean 4 contract models for unmodeled pure function families in
  eleven stdlib/ext Zig-compatibility modules.
-/
import Init

set_option maxRecDepth 200000
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace XDesign.Stdlib.CompatZigMoreJ

abbrev Str := List Nat
abbrev Bytes := List Nat

def S (s : String) : Str := s.toList.map Char.toNat

def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

def decInt (n : Int) : Str := (toString n).toList.map Char.toNat

/-! ## Shared list helpers -/

def joinWith (sep : Str) : List Str → Str
  | [] => []
  | [x] => x
  | x :: y :: xs => x ++ sep ++ joinWith sep (y :: xs)

def listLookup {α : Type} (key : String) : List (String × α) → Option α
  | [] => none
  | (k, v) :: rest => if k = key then some v else listLookup key rest

def startsWithL : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => decide (a = b) && startsWithL as bs

/-! ## zigllvm.x — complementary pure families -/

/-- `zigllvm_hash` (`zigllvm.x:237-246`): FNV-style fold over the printed module.
    The source uses signed 64-bit `integer` arithmetic which traps on overflow;
    here the fold is modelled over unbounded `Nat` so the algebraic law is total. -/
def llvmHashInit : Nat := 1469598103934665603

def llvmHashStep (h c : Nat) : Nat := (h ^^^ c) * 1099511628211

def llvmHashFrom (h : Nat) : Str → Nat
  | [] => h
  | c :: cs => llvmHashFrom (llvmHashStep h c) cs

def zigLlvmHash (text : Str) : Nat := llvmHashFrom llvmHashInit text

theorem zigLlvmHash_laws :
    zigLlvmHash [] = llvmHashInit ∧
    (∀ (h : Nat) (xs ys : Str),
      llvmHashFrom h (xs ++ ys) = llvmHashFrom (llvmHashFrom h xs) ys) ∧
    (∀ c : Nat, llvmHashFrom 0 [c] = c * 1099511628211) ∧
    (∀ h c : Nat,
      llvmHashFrom h (c :: []) = (h ^^^ c) * 1099511628211) ∧
    zigLlvmHash [0] = llvmHashInit * 1099511628211 := by
  refine ⟨rfl, ?_, ?_, ?_, ?_⟩
  · intro h xs ys
    induction xs generalizing h with
    | nil => simp [llvmHashFrom]
    | cons c cs ih => simp [llvmHashFrom, ih]
  · intro c; simp [llvmHashFrom, llvmHashStep]
  · intro h c; simp [llvmHashFrom, llvmHashStep]
  · decide

/-- Default data-layout string produced for any target (`zigllvm.x:561-563`). -/
def zigLlvmDataLayoutStringForTarget : Str :=
  S "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-f80:128-n8:16:32:64-S128"

def zigLlvmDataLayoutIntegerSpec (bits : Int) : Str :=
  S "i" ++ decInt bits ++ S ":64"

def zigLlvmDataLayoutFloatSpec (bits : Int) : Str :=
  S "f" ++ decInt bits ++ S ":128"

def zigLlvmDataLayoutPointerSpec (addrspace : Int) : Str :=
  S "p" ++ decInt addrspace ++ S ":64:64"

def zigLlvmDataLayoutVectorSpec (bits : Int) : Str :=
  S "v" ++ decInt bits ++ S ":128"

theorem zigLlvmDataLayoutSpecs_laws :
    zigLlvmDataLayoutStringForTarget =
      S "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-f80:128-n8:16:32:64-S128" ∧
    zigLlvmDataLayoutPointerSpec 0 = S "p0:64:64" ∧
    zigLlvmDataLayoutPointerSpec 270 = S "p270:64:64" ∧
    zigLlvmDataLayoutVectorSpec 128 = S "v128:128" ∧
    zigLlvmDataLayoutVectorSpec 0 = S "v0:128" ∧
    zigLlvmDataLayoutIntegerSpec 32 = S "i32:64" ∧
    zigLlvmDataLayoutFloatSpec 80 = S "f80:128" ∧
    (zigLlvmDataLayoutPointerSpec 270).length =
      1 + (decInt 270).length + 6 ∧
    (zigLlvmDataLayoutVectorSpec 128).length =
      1 + (decInt 128).length + 4 := by
  decide

def zigLlvmJoin (operands : List Str) : Str := joinWith (S ", ") operands

def zigLlvmAttributeOp (operands : List Str) : Str := zigLlvmJoin operands

def zigLlvmCallModel (name : String) (operands : List Str) : String × List Str :=
  (name, operands)

def zigLlvmFunctionAttrsOp (_op : String) (operands : List Str) : String × List Str :=
  zigLlvmCallModel "fnAttrs" operands

/-- Source names routed through `zigllvm_attribute_op` (`zigllvm.x:584-590`). -/
def attrWrapperNames : List String :=
  ["zigllvm_Attribute_AllocSize_none", "zigllvm_Attribute_Captures_none",
   "zigllvm_Attribute_Index_fmt", "zigllvm_Attribute_Index_getKind",
   "zigllvm_Attribute_Index_toAttribute", "zigllvm_Attribute_Kind_fromString",
   "zigllvm_Attribute_Kind_len", "zigllvm_Attribute_Memory_Effect",
   "zigllvm_Attribute_UwTable_default", "zigllvm_Attribute_getKind"]

/-- Source names routed through `zigllvm_function_attrs_op` (`zigllvm.x:1200-1268`). -/
def fnAttrWrapperNames : List String :=
  ["zigllvm_FunctionAttributes_Wip", "zigllvm_FunctionAttributes_Wip_addFnAttr",
   "zigllvm_FunctionAttributes_Wip_addFnAttrIndex",
   "zigllvm_FunctionAttributes_Wip_addParamAttr",
   "zigllvm_FunctionAttributes_Wip_addParamAttrIndex",
   "zigllvm_FunctionAttributes_Wip_addRetAttr",
   "zigllvm_FunctionAttributes_Wip_addRetAttrIndex",
   "zigllvm_FunctionAttributes_Wip_deinit",
   "zigllvm_FunctionAttributes_Wip_finish",
   "zigllvm_FunctionAttributes_Wip_removeFnAttr",
   "zigllvm_FunctionAttributes_Wip_removeParamAttr",
   "zigllvm_FunctionAttributes_Wip_removeRetAttr",
   "zigllvm_FunctionAttributes_func", "zigllvm_FunctionAttributes_param",
   "zigllvm_FunctionAttributes_ret", "zigllvm_FunctionAttributes_toWip"]

def zigLlvmAttrWrapper (_name : String) (operands : List Str) : Str :=
  zigLlvmAttributeOp operands

def zigLlvmFnAttrWrapper (_name : String) (operands : List Str) : String × List Str :=
  zigLlvmFunctionAttrsOp "" operands

theorem zigLlvmAttrAndFnAttrs_laws :
    zigLlvmAttributeOp [] = [] ∧
    zigLlvmAttributeOp [S "a"] = S "a" ∧
    zigLlvmAttributeOp [S "a", S "b"] = S "a" ++ S ", " ++ S "b" ∧
    zigLlvmAttributeOp [S "a", S "b", S "c"] =
      S "a" ++ S ", " ++ S "b" ++ S ", " ++ S "c" ∧
    attrWrapperNames.length = 10 ∧
    attrWrapperNames.Nodup ∧
    "zigllvm_Attribute_Memory_Effect" ∈ attrWrapperNames ∧
    "zigllvm_Attribute_getKind" ∈ attrWrapperNames ∧
    (∀ n ∈ attrWrapperNames, ∀ ops : List Str,
      zigLlvmAttrWrapper n ops = zigLlvmJoin ops) ∧
    fnAttrWrapperNames.length = 16 ∧
    fnAttrWrapperNames.Nodup ∧
    "zigllvm_FunctionAttributes_Wip_addFnAttr" ∈ fnAttrWrapperNames ∧
    "zigllvm_FunctionAttributes_toWip" ∈ fnAttrWrapperNames ∧
    (∀ n ∈ fnAttrWrapperNames, ∀ ops : List Str,
      zigLlvmFnAttrWrapper n ops = ("fnAttrs", ops)) ∧
    (∀ ops : List Str, zigLlvmFunctionAttrsOp "any" ops = ("fnAttrs", ops)) := by
  refine ⟨rfl, rfl, rfl, rfl, (by decide), (by decide), (by decide), (by decide), ?_,
    (by decide), (by decide), (by decide), (by decide), ?_, ?_⟩
  · intro n _ ops; rfl
  · intro n _ ops; rfl
  · intro ops; rfl

def zigLlvmAlignmentToLlvm (alignment : Int) : Str :=
  S "align " ++ decInt alignment

theorem zigLlvmAlignmentToLlvm_laws :
    zigLlvmAlignmentToLlvm 0 = S "align 0" ∧
    zigLlvmAlignmentToLlvm 1 = S "align 1" ∧
    zigLlvmAlignmentToLlvm 16 = S "align 16" ∧
    zigLlvmAlignmentToLlvm (-1) = S "align -1" ∧
    (∀ a : Int, (zigLlvmAlignmentToLlvm a).length = 6 + (decInt a).length) ∧
    (∀ a : Int, startsWithL (S "align ") (zigLlvmAlignmentToLlvm a) = true) ∧
    startsWithL (S "align ") (zigLlvmAlignmentToLlvm 0) = true := by
  refine ⟨rfl, rfl, rfl, rfl, ?_, ?_, ?_⟩
  · intro a
    simp [zigLlvmAlignmentToLlvm, S]
    omega
  · intro a
    simp [startsWithL, zigLlvmAlignmentToLlvm, S]
  · decide

structure LlvmBuilderM where
  moduleName : Str
  lines : List Str
  nextValue : Nat
  deriving DecidableEq, Repr

def llvmInstrModel (b : LlvmBuilderM) (opcode : String) (operands : List Str) :
    Str × LlvmBuilderM :=
  let id := b.nextValue
  let result := S "%" ++ decNat id
  let line := S "  " ++ result ++ S " = " ++ S opcode ++ S " " ++ zigLlvmJoin operands
  (result, { b with lines := b.lines ++ [line], nextValue := id + 1 })

/-- All 46 `zigllvm_wip_*` instruction wrappers and their emitted opcodes
    (`zigllvm.x:2100-2360`). -/
def wipInstructionTable : List (String × String) :=
  [("zigllvm_wip_at", "@"), ("zigllvm_wip_alloca", "alloca"),
   ("zigllvm_wip_arg", "arg"), ("zigllvm_wip_atomicrmw", "atomicrmw"),
   ("zigllvm_wip_bin", "bin"), ("zigllvm_wip_block", "block"),
   ("zigllvm_wip_br", "br"), ("zigllvm_wip_brCond", "brCond"),
   ("zigllvm_wip_buildAggregate", "buildAggregate"),
   ("zigllvm_wip_call", "call"), ("zigllvm_wip_callAsm", "callAsm"),
   ("zigllvm_wip_callIntrinsic", "callIntrinsic"),
   ("zigllvm_wip_callIntrinsicAssumeCold", "callIntrinsicAssumeCold"),
   ("zigllvm_wip_callMemCpy", "callMemCpy"),
   ("zigllvm_wip_callMemMove", "callMemMove"),
   ("zigllvm_wip_callMemSet", "callMemSet"),
   ("zigllvm_wip_cast", "cast"), ("zigllvm_wip_cmpxchg", "cmpxchg"),
   ("zigllvm_wip_conv", "conv"), ("zigllvm_wip_debugValue", "debugValue"),
   ("zigllvm_wip_extractElement", "extractElement"),
   ("zigllvm_wip_extractValue", "extractValue"),
   ("zigllvm_wip_fcmp", "fcmp"), ("zigllvm_wip_fence", "fence"),
   ("zigllvm_wip_finish", "finish"), ("zigllvm_wip_gep", "gep"),
   ("zigllvm_wip_gepStruct", "gepStruct"), ("zigllvm_wip_icmp", "icmp"),
   ("zigllvm_wip_indirectbr", "indirectbr"),
   ("zigllvm_wip_insertElement", "insertElement"),
   ("zigllvm_wip_insertValue", "insertValue"),
   ("zigllvm_wip_load", "load"), ("zigllvm_wip_loadAtomic", "loadAtomic"),
   ("zigllvm_wip_neg", "neg"), ("zigllvm_wip_not", "not"),
   ("zigllvm_wip_phi", "phi"), ("zigllvm_wip_phiFast", "phiFast"),
   ("zigllvm_wip_ret", "ret"), ("zigllvm_wip_retVoid", "retVoid"),
   ("zigllvm_wip_select", "select"),
   ("zigllvm_wip_shuffleVector", "shuffleVector"),
   ("zigllvm_wip_splatVector", "splatVector"),
   ("zigllvm_wip_store", "store"),
   ("zigllvm_wip_storeAtomic", "storeAtomic"), ("zigllvm_wip_un", "un"),
   ("zigllvm_wip_vaArg", "vaArg")]

def wipOpcodeOf (name : String) : Option String :=
  listLookup name wipInstructionTable

def zigLlvmWipCall (name : String) (b : LlvmBuilderM) (operands : List Str) :
    Option (Str × LlvmBuilderM) :=
  match wipOpcodeOf name with
  | some op => some (llvmInstrModel b op operands)
  | none => none

def zigLlvmFirstModel (operands : List Str) (dflt : Str) : Str :=
  match operands with
  | [] => dflt
  | x :: _ => x

/-- `Alignment_*` wrappers whose body is `zigllvm_first(operands, "0")`
    (`zigllvm.x:652-700`), plus the single `"1"` default. -/
def firstZeroWrapperNames : List String :=
  ["zigllvm_Alignment_Lazy", "zigllvm_Alignment_Lazy_resolve",
   "zigllvm_Alignment_Lazy_wrap", "zigllvm_Alignment_Prefixed",
   "zigllvm_Alignment_Prefixed_format", "zigllvm_Alignment_check",
   "zigllvm_Alignment_fmt", "zigllvm_Alignment_forward",
   "zigllvm_Alignment_max", "zigllvm_Alignment_order"]

def firstOneWrapperNames : List String :=
  ["zigllvm_Alignment_toByteUnits"]

def zigLlvmFirstWrapper (name : String) (operands : List Str) : Str :=
  if name ∈ firstZeroWrapperNames then zigLlvmFirstModel operands (S "0")
  else if name ∈ firstOneWrapperNames then zigLlvmFirstModel operands (S "1")
  else []

theorem zigLlvmWrapperFamilies_laws :
    wipInstructionTable.length = 46 ∧
    (wipInstructionTable.map (fun p => p.1)).Nodup ∧
    (wipInstructionTable.map (fun p => p.2)).Nodup ∧
    wipOpcodeOf "zigllvm_wip_call" = some "call" ∧
    wipOpcodeOf "zigllvm_wip_gepStruct" = some "gepStruct" ∧
    wipOpcodeOf "zigllvm_wip_vaArg" = some "vaArg" ∧
    wipOpcodeOf "zigllvm_wip_missing" = none ∧
    zigLlvmWipCall "zigllvm_wip_ret"
        { moduleName := S "m", lines := [], nextValue := 0 } [S "i32", S "0"] =
      some (S "%0",
        { moduleName := S "m", lines := [S "  %0 = ret i32, 0"], nextValue := 1 }) ∧
    firstZeroWrapperNames.length = 10 ∧
    firstZeroWrapperNames.Nodup ∧
    firstOneWrapperNames = ["zigllvm_Alignment_toByteUnits"] ∧
    (∀ n ∈ firstZeroWrapperNames, ∀ ops : List Str,
      zigLlvmFirstWrapper n ops = zigLlvmFirstModel ops (S "0")) ∧
    (∀ ops : List Str,
      zigLlvmFirstWrapper "zigllvm_Alignment_toByteUnits" ops =
        zigLlvmFirstModel ops (S "1")) ∧
    zigLlvmFirstWrapper "zigllvm_unknown" [S "x"] = [] ∧
    zigLlvmFirstModel [S "x"] (S "0") = S "x" ∧
    zigLlvmFirstModel [] (S "0") = S "0" ∧
    zigLlvmFirstModel [] (S "1") = S "1" ∧
    (S "ok" = S "ok") ∧
    zigLlvmAlignmentToLlvm 0 = S "align 0" ∧
    zigLlvmAttributeOp [S "x", S "y"] = S "x, y" := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    ?_, by decide, by decide, by decide, ?_, ?_, ?_, rfl, rfl, rfl, rfl, rfl, ?_⟩
  · decide
  · intro n hn ops
    unfold zigLlvmFirstWrapper
    rw [ite_eq_left hn]
  · intro ops
    unfold zigLlvmFirstWrapper
    have hz : ¬ (("zigllvm_Alignment_toByteUnits" : String) ∈ firstZeroWrapperNames) := by
      decide
    have ho : ("zigllvm_Alignment_toByteUnits" : String) ∈ firstOneWrapperNames := by
      decide
    rw [ite_eq_right hz, ite_eq_left ho]
  · unfold zigLlvmFirstWrapper
    have hz : ¬ (("zigllvm_unknown" : String) ∈ firstZeroWrapperNames) := by decide
    have ho : ¬ (("zigllvm_unknown" : String) ∈ firstOneWrapperNames) := by decide
    rw [ite_eq_right hz, ite_eq_right ho]
  · decide

/-! ## zigbuild.x — complementary pure families -/

structure BuildModuleM where
  targetOs : String
  optimize : String
  systemLibraries : List String
  linkLibc : Bool
  deriving DecidableEq, Repr

structure BuildCompileStepM where
  kind : String
  linkage : String
  rootModule : BuildModuleM
  useLlvm : Bool
  strip : Bool
  bundleCompilerRt : Bool
  forceUndefined : List String
  outputPath : String
  deriving DecidableEq, Repr

def zigBuildCompileKindIsTest (kind : String) : Bool :=
  kind == "test" || kind == "test_obj"

def zigBuildCompileKindToOutputMode (kind : String) : String :=
  if kind == "lib" then "Lib" else if kind == "obj" then "Obj" else "Exe"

def zigBuildCompileIsDynamicLibrary (c : BuildCompileStepM) : Bool :=
  c.kind == "lib" && c.linkage == "dynamic"

def zigBuildCompileIsStaticLibrary (c : BuildCompileStepM) : Bool :=
  c.kind == "lib" && c.linkage != "dynamic"

def zigBuildCompileIsDll (c : BuildCompileStepM) : Bool :=
  c.kind == "lib" && c.linkage == "dynamic" && c.rootModule.targetOs == "windows"

def zigBuildCompileProducesImplib (c : BuildCompileStepM) : Bool :=
  zigBuildCompileIsDll c

def zigBuildModuleLinux : BuildModuleM :=
  { targetOs := "linux", optimize := "Debug", systemLibraries := [], linkLibc := false }

def zigBuildModuleWindows : BuildModuleM :=
  { targetOs := "windows", optimize := "Debug", systemLibraries := [], linkLibc := false }

def zigBuildTestCompile : BuildCompileStepM :=
  { kind := "exe", linkage := "", rootModule := zigBuildModuleLinux,
    useLlvm := true, strip := false, bundleCompilerRt := false,
    forceUndefined := [], outputPath := "app" }

def zigBuildTestCompileLib : BuildCompileStepM :=
  { kind := "lib", linkage := "dynamic", rootModule := zigBuildModuleWindows,
    useLlvm := true, strip := false, bundleCompilerRt := false,
    forceUndefined := [], outputPath := "app" }

theorem zigBuildCompileKind_laws :
    (∀ k : String, zigBuildCompileKindIsTest k = true ↔
      k = "test" ∨ k = "test_obj") ∧
    zigBuildCompileKindIsTest "test" = true ∧
    zigBuildCompileKindIsTest "test_obj" = true ∧
    zigBuildCompileKindIsTest "exe" = false ∧
    zigBuildCompileKindIsTest "" = false ∧
    zigBuildCompileKindToOutputMode "lib" = "Lib" ∧
    zigBuildCompileKindToOutputMode "obj" = "Obj" ∧
    zigBuildCompileKindToOutputMode "exe" = "Exe" ∧
    zigBuildCompileKindToOutputMode "test" = "Exe" ∧
    (∀ k : String, zigBuildCompileKindToOutputMode k = "Exe" ↔
      k ≠ "lib" ∧ k ≠ "obj") ∧
    zigBuildCompileIsDynamicLibrary zigBuildTestCompileLib = true ∧
    zigBuildCompileIsStaticLibrary zigBuildTestCompileLib = false ∧
    zigBuildCompileIsDll zigBuildTestCompileLib = true ∧
    zigBuildCompileProducesImplib zigBuildTestCompileLib = true ∧
    zigBuildCompileIsDll zigBuildTestCompile = false ∧
    zigBuildCompileProducesImplib zigBuildTestCompile = false ∧
    zigBuildCompileIsDynamicLibrary
        { zigBuildTestCompile with kind := "lib", linkage := "static" } = false ∧
    zigBuildCompileIsStaticLibrary
        { zigBuildTestCompile with kind := "lib", linkage := "static" } = true ∧
    (∀ c : BuildCompileStepM,
      zigBuildCompileIsDll c = true ↔
        c.kind = "lib" ∧ c.linkage = "dynamic" ∧ c.rootModule.targetOs = "windows") ∧
    (∀ c : BuildCompileStepM,
      zigBuildCompileIsDynamicLibrary c = true →
        zigBuildCompileIsStaticLibrary c = false) ∧
    (∀ c : BuildCompileStepM,
      zigBuildCompileProducesImplib c = zigBuildCompileIsDll c) := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, ?_, ?_, fun _ => rfl⟩
  · intro k
    unfold zigBuildCompileKindIsTest
    simp [Bool.or_eq_true, beq_iff_eq]
  · intro k
    unfold zigBuildCompileKindToOutputMode
    by_cases hlib : k = "lib"
    · simp [hlib]
    · by_cases hobj : k = "obj"
      · simp [hobj]
      · simp [hobj]
  · intro c
    unfold zigBuildCompileIsDll
    simp [Bool.and_eq_true, beq_iff_eq, and_assoc]
  · intro c h
    unfold zigBuildCompileIsDynamicLibrary at h
    unfold zigBuildCompileIsStaticLibrary
    simp [Bool.and_eq_true, beq_iff_eq] at h
    rcases h with ⟨hk, hl⟩
    simp [hk, hl]

def zigBuildContains (items : List String) (value : String) : Bool :=
  decide (value ∈ items)

def zigBuildCompileDependsOnSystemLibrary
    (c : BuildCompileStepM) (library : String) : Bool :=
  zigBuildContains c.rootModule.systemLibraries library ||
    (library == "c" && c.rootModule.linkLibc)

theorem zigBuildCompileDepends_laws :
    (∀ c : BuildCompileStepM, ∀ library : String,
      zigBuildCompileDependsOnSystemLibrary c library = true ↔
        (library ∈ c.rootModule.systemLibraries ∨
          (library = "c" ∧ c.rootModule.linkLibc = true))) ∧
    zigBuildCompileDependsOnSystemLibrary zigBuildTestCompile "c" = false ∧
    zigBuildCompileDependsOnSystemLibrary
        { zigBuildTestCompile with rootModule :=
          { zigBuildTestCompile.rootModule with linkLibc := true } } "c" = true ∧
    zigBuildCompileDependsOnSystemLibrary
        { zigBuildTestCompile with rootModule :=
          { zigBuildTestCompile.rootModule with systemLibraries := ["m", "pthread"] } } "m" = true ∧
    zigBuildCompileDependsOnSystemLibrary
        { zigBuildTestCompile with rootModule :=
          { zigBuildTestCompile.rootModule with systemLibraries := ["m", "pthread"] } } "pthread" = true ∧
    zigBuildCompileDependsOnSystemLibrary
        { zigBuildTestCompile with rootModule :=
          { zigBuildTestCompile.rootModule with systemLibraries := ["m", "pthread"] } } "dl" = false ∧
    zigBuildCompileDependsOnSystemLibrary
        { zigBuildTestCompile with rootModule :=
          { zigBuildTestCompile.rootModule with linkLibc := true } } "m" = false ∧
    (∀ c : BuildCompileStepM, ∀ library : String,
      library ≠ "c" → library ∉ c.rootModule.systemLibraries →
        zigBuildCompileDependsOnSystemLibrary c library = false) := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide, ?_⟩
  · intro c library
    unfold zigBuildCompileDependsOnSystemLibrary zigBuildContains
    by_cases hmem : library ∈ c.rootModule.systemLibraries
    · simp [hmem]
    · by_cases hlibc : library = "c"
      · by_cases hlink : c.rootModule.linkLibc = true
        · simp [hlibc, hlink]
        · simp [hlibc, hlink]
      · simp [hmem, hlibc]
  · intro c library hne hmem
    unfold zigBuildCompileDependsOnSystemLibrary zigBuildContains
    have hmemf : (decide (library ∈ c.rootModule.systemLibraries) : Bool) = false := by
      exact decide_eq_false hmem
    have hbeq : (library == "c") = false := by
      exact beq_false_of_ne hne
    simp [hmemf, hbeq]

structure BuildStepM where
  name : String
  done : Bool
  status : String
  deriving DecidableEq, Repr

structure BuildGraphM where
  steps : List BuildStepM
  deriving DecidableEq, Repr

def firstStepNamed : List BuildStepM → String → Option BuildStepM
  | [], _ => none
  | s :: ss, n => if s.name = n then some s else firstStepNamed ss n

def zigBuildGraphHasStep (g : BuildGraphM) (name : String) : Bool :=
  match firstStepNamed g.steps name with
  | some _ => true
  | none => false

def zigBuildGraphFindDone (g : BuildGraphM) (name : String) : Bool :=
  match firstStepNamed g.steps name with
  | some s => s.done
  | none => false

def zigBuildGraphStatusFor (g : BuildGraphM) (name : String) : String :=
  match firstStepNamed g.steps name with
  | some s => s.status
  | none => "missing"

theorem zigBuildGraphQueries_laws :
    zigBuildGraphHasStep { steps := [] } "x" = false ∧
    zigBuildGraphFindDone { steps := [] } "x" = false ∧
    zigBuildGraphStatusFor { steps := [] } "x" = "missing" ∧
    (∀ (name : String) (s : BuildStepM) (ss : List BuildStepM),
      s.name = name →
        zigBuildGraphHasStep { steps := s :: ss } name = true ∧
        zigBuildGraphFindDone { steps := s :: ss } name = s.done ∧
        zigBuildGraphStatusFor { steps := s :: ss } name = s.status) ∧
    (∀ (name : String) (s : BuildStepM) (ss : List BuildStepM),
      s.name ≠ name →
        zigBuildGraphHasStep { steps := s :: ss } name =
          zigBuildGraphHasStep { steps := ss } name ∧
        zigBuildGraphFindDone { steps := s :: ss } name =
          zigBuildGraphFindDone { steps := ss } name ∧
        zigBuildGraphStatusFor { steps := s :: ss } name =
          zigBuildGraphStatusFor { steps := ss } name) ∧
    (let g : BuildGraphM :=
      { steps := [{ name := "build", done := true, status := "success" },
                  { name := "build", done := false, status := "pending" }] }
     zigBuildGraphHasStep g "build" = true ∧
     zigBuildGraphFindDone g "build" = true ∧
     zigBuildGraphStatusFor g "build" = "success") ∧
    (let g : BuildGraphM :=
      { steps := [{ name := "a", done := false, status := "pending" },
                  { name := "b", done := true, status := "success" }] }
     zigBuildGraphFindDone g "b" = true ∧
     zigBuildGraphStatusFor g "b" = "success" ∧
     zigBuildGraphStatusFor g "c" = "missing") ∧
    (∀ (name : String) (s : BuildStepM) (ss : List BuildStepM),
      firstStepNamed (s :: ss) name =
        if s.name = name then some s else firstStepNamed ss name) := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, by decide, by decide, fun _ _ _ => rfl⟩
  · intro name s ss h
    unfold zigBuildGraphHasStep zigBuildGraphFindDone zigBuildGraphStatusFor
    simp [firstStepNamed, h]
  · intro name s ss h
    unfold zigBuildGraphHasStep zigBuildGraphFindDone zigBuildGraphStatusFor
    simp [firstStepNamed, h]

def sectionPrefix (name s : String) : Bool :=
  startsWithL (S (name ++ "=")) (S s)

def containsSectionPrefix (name : String) : List String → Bool
  | [] => false
  | e :: es => sectionPrefix name e || containsSectionPrefix name es

def replaceFirstSection (name entry : String) : List String → List String
  | [] => []
  | e :: es =>
      if sectionPrefix name e then entry :: es
      else e :: replaceFirstSection name entry es

def zigBuildObjCopyAddSection (sections : List String) (name contents : String) :
    Bool × List String :=
  if name.length = 0 then (false, sections)
  else
    let entry := name ++ "=" ++ contents
    if containsSectionPrefix name sections then
      (true, replaceFirstSection name entry sections)
    else
      (true, sections ++ [entry])

def zigBuildObjCopyUpdateSection (sections : List String) (name contents : String) :
    Bool × List String :=
  if name.length = 0 then (false, sections)
  else
    let entry := name ++ "=" ++ contents
    if containsSectionPrefix name sections then
      (true, replaceFirstSection name entry sections)
    else
      (false, sections)

theorem zigBuildObjCopySections_laws :
    zigBuildObjCopyAddSection [] "" "x" = (false, []) ∧
    zigBuildObjCopyUpdateSection [] "" "x" = (false, []) ∧
    (∀ sections : List String,
      zigBuildObjCopyAddSection sections "" "x" = (false, sections) ∧
      zigBuildObjCopyUpdateSection sections "" "x" = (false, sections)) ∧
    (∀ (entry : String) (_es : List String),
      replaceFirstSection "a" entry ([] : List String) = []) ∧
    (∀ (name entry : String) (xs : List String),
      (replaceFirstSection name entry xs).length = xs.length) ∧
    (∀ (name contents : String) (xs : List String),
      containsSectionPrefix name (replaceFirstSection name (name ++ "=" ++ contents) xs) =
        containsSectionPrefix name xs) ∧
    zigBuildObjCopyAddSection [] "a" "1" = (true, ["a=1"]) ∧
    zigBuildObjCopyAddSection ["a=1"] "a" "2" = (true, ["a=2"]) ∧
    zigBuildObjCopyAddSection ["a=1"] "b" "3" = (true, ["a=1", "b=3"]) ∧
    zigBuildObjCopyUpdateSection ["a=1"] "a" "2" = (true, ["a=2"]) ∧
    zigBuildObjCopyUpdateSection ["a=1"] "b" "3" = (false, ["a=1"]) ∧
    zigBuildObjCopyAddSection ["ab=1"] "a" "2" = (true, ["ab=1", "a=2"]) ∧
    zigBuildObjCopyUpdateSection ["ab=1"] "a" "2" = (false, ["ab=1"]) ∧
    (∀ (sections : List String) (name contents : String),
      name.length ≠ 0 → containsSectionPrefix name sections = false →
        zigBuildObjCopyAddSection sections name contents =
            (true, sections ++ [name ++ "=" ++ contents]) ∧
        zigBuildObjCopyUpdateSection sections name contents = (false, sections)) ∧
    (∀ (sections : List String) (name contents : String),
      name.length ≠ 0 → containsSectionPrefix name sections = true →
        (zigBuildObjCopyAddSection sections name contents).1 = true ∧
        (zigBuildObjCopyUpdateSection sections name contents).1 = true ∧
        (zigBuildObjCopyAddSection sections name contents).2.length = sections.length ∧
        (zigBuildObjCopyUpdateSection sections name contents).2.length = sections.length) := by
  have hsw : ∀ p q : Str, startsWithL p (p ++ q) = true := by
    intro p q
    induction p with
    | nil => rfl
    | cons a as ih => simp [startsWithL, ih]
  have hpref : ∀ (name contents : String),
      sectionPrefix name (name ++ "=" ++ contents) = true := by
    intro nm ct
    unfold sectionPrefix
    have hS : S (nm ++ "=" ++ ct) = S (nm ++ "=") ++ S ct := by
      simp [S, String.toList_append, List.map_append]
    rw [hS]
    exact hsw (S (nm ++ "=")) (S ct)
  refine ⟨by decide, by decide, ?_, fun _ _ => rfl, ?_, ?_, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, ?_, ?_⟩
  · intro sections
    simp [zigBuildObjCopyAddSection, zigBuildObjCopyUpdateSection]
  · intro name entry xs
    induction xs with
    | nil => rfl
    | cons e es ih =>
        unfold replaceFirstSection
        by_cases h : sectionPrefix name e
        · rw [ite_eq_left h]; simp
        · rw [ite_eq_right h]; simp [ih]
  · intro name contents xs
    induction xs with
    | nil => rfl
    | cons e es ih =>
        unfold containsSectionPrefix replaceFirstSection
        by_cases h : sectionPrefix name e = true
        · rw [ite_eq_left h]
          simp [containsSectionPrefix, hpref name contents, h]
        · rw [ite_eq_right h]
          simp [h, ih]
  · intro sections name contents hname hnp
    have hnpt : ¬ (containsSectionPrefix name sections = true) := by
      simp [hnp]
    constructor
    · unfold zigBuildObjCopyAddSection
      rw [ite_eq_right hname, ite_eq_right hnpt]
    · unfold zigBuildObjCopyUpdateSection
      rw [ite_eq_right hname, ite_eq_right hnpt]
  · intro sections name contents hname hcp
    have hlen : ∀ (name entry : String) (xs : List String),
        (replaceFirstSection name entry xs).length = xs.length := by
      intro nm en xs
      induction xs with
      | nil => rfl
      | cons e es ih =>
          unfold replaceFirstSection
          by_cases h : sectionPrefix nm e = true
          · rw [ite_eq_left h]; simp
          · rw [ite_eq_right h]; simp [ih]
    constructor
    · unfold zigBuildObjCopyAddSection
      rw [ite_eq_right hname, ite_eq_left hcp]
    · constructor
      · unfold zigBuildObjCopyUpdateSection
        rw [ite_eq_right hname, ite_eq_left hcp]
      · constructor
        · unfold zigBuildObjCopyAddSection
          rw [ite_eq_right hname, ite_eq_left hcp]
          exact hlen name (name ++ "=" ++ contents) sections
        · unfold zigBuildObjCopyUpdateSection
          rw [ite_eq_right hname, ite_eq_left hcp]
          exact hlen name (name ++ "=" ++ contents) sections

def zigBuildWeightsFromSlice (data : Bytes) : List Nat := data

def zigBuildWeightsToSlice (weights : List Nat) : Bytes :=
  weights.map (fun w => w % 256)

def zigBuildAbiWeightRangeAtMost (weight maximum : Nat) : Nat :=
  if maximum = 0 then 0 else weight % (maximum + 1)

def zigBuildAbiWeightRangeLessThan (weight bound : Nat) : Nat :=
  if bound = 0 then 0 else weight % bound

theorem zigBuildAbiFuzzWeights_laws :
    zigBuildWeightsFromSlice [1, 2, 255] = [1, 2, 255] ∧
    zigBuildWeightsToSlice [300, 255, 0] = [44, 255, 0] ∧
    (∀ weights : List Nat,
      (zigBuildWeightsToSlice weights).length = weights.length ∧
      (∀ b ∈ zigBuildWeightsToSlice weights, b < 256)) ∧
    (∀ weights : List Nat,
      (∀ w ∈ weights, w < 256) →
        zigBuildWeightsToSlice weights = weights) ∧
    (∀ weights : List Nat,
      zigBuildWeightsFromSlice (zigBuildWeightsToSlice weights) =
        zigBuildWeightsToSlice weights) ∧
    (∀ (weights : List Nat) (data : Bytes),
      data = zigBuildWeightsToSlice weights →
        zigBuildWeightsFromSlice data = zigBuildWeightsToSlice weights) ∧
    (∀ maximum weight : Nat,
      zigBuildAbiWeightRangeAtMost weight maximum ≤ maximum ∧
      zigBuildAbiWeightRangeAtMost weight maximum < maximum + 1) ∧
    (∀ maximum weight : Nat, maximum = 0 →
      zigBuildAbiWeightRangeAtMost weight maximum = 0) ∧
    (∀ bound weight : Nat, 0 < bound →
      zigBuildAbiWeightRangeLessThan weight bound < bound) ∧
    (∀ bound weight : Nat, bound = 0 →
      zigBuildAbiWeightRangeLessThan weight bound = 0) ∧
    zigBuildAbiWeightRangeAtMost 7 3 = 3 ∧
    zigBuildAbiWeightRangeAtMost 7 0 = 0 ∧
    zigBuildAbiWeightRangeLessThan 7 3 = 1 ∧
    zigBuildAbiWeightRangeLessThan 7 0 = 0 := by
  refine ⟨by decide, by decide, ?_, ?_, fun _ => rfl, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide⟩
  · intro weights
    constructor
    · simp [zigBuildWeightsToSlice]
    · intro b hb
      simp [zigBuildWeightsToSlice] at hb
      rcases hb with ⟨w, _hw, rfl⟩
      exact Nat.mod_lt w (by decide)
  · intro weights hw
    induction weights with
    | nil => rfl
    | cons w ws ih =>
        have hmod : w % 256 = w := Nat.mod_eq_of_lt (hw w (by simp))
        have htail : (∀ x ∈ ws, x < 256) := by
          intro x hx; exact hw x (by simp [hx])
        change (w % 256) :: zigBuildWeightsToSlice ws = w :: ws
        rw [hmod, ih htail]
  · intro weights data hd
    subst data
    rfl
  · intro maximum weight
    unfold zigBuildAbiWeightRangeAtMost
    by_cases h : maximum = 0
    · rw [ite_eq_left h]
      simp
    · rw [ite_eq_right h]
      have hpos : 0 < maximum + 1 := by omega
      have hlt := Nat.mod_lt weight hpos
      exact ⟨Nat.le_of_lt_succ hlt, hlt⟩
  · intro maximum weight h
    unfold zigBuildAbiWeightRangeAtMost
    rw [ite_eq_left h]
  · intro bound weight hb
    unfold zigBuildAbiWeightRangeLessThan
    have hne : bound ≠ 0 := by omega
    rw [ite_eq_right hne]
    exact Nat.mod_lt weight hb
  · intro bound weight h
    unfold zigBuildAbiWeightRangeLessThan
    rw [ite_eq_left h]

def zigBuildClangLanguage (language : String) : String :=
  match language with
  | "c" => "c"
  | "cpp" => "c++"
  | "objective_c" => "objective-c"
  | "objective_cpp" => "objective-c++"
  | "assembly" => "assembler"
  | "assembly_with_preprocessor" => "assembler-with-cpp"
  | other => other

theorem zigBuildModuleClangLanguage_laws :
    zigBuildClangLanguage "c" = "c" ∧
    zigBuildClangLanguage "cpp" = "c++" ∧
    zigBuildClangLanguage "objective_c" = "objective-c" ∧
    zigBuildClangLanguage "objective_cpp" = "objective-c++" ∧
    zigBuildClangLanguage "assembly" = "assembler" ∧
    zigBuildClangLanguage "assembly_with_preprocessor" = "assembler-with-cpp" ∧
    zigBuildClangLanguage "zig" = "zig" ∧
    zigBuildClangLanguage "" = "" ∧
    (∀ l : String,
      l ≠ "c" → l ≠ "cpp" → l ≠ "objective_c" → l ≠ "objective_cpp" →
      l ≠ "assembly" → l ≠ "assembly_with_preprocessor" →
        zigBuildClangLanguage l = l) ∧
    (∀ l : String, zigBuildClangLanguage (zigBuildClangLanguage l) =
      zigBuildClangLanguage l) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro l hc hcpp hoc hocpp hasm hasmpp
    unfold zigBuildClangLanguage
    simp [hc, hcpp, hoc, hocpp, hasm, hasmpp]
  · intro l
    unfold zigBuildClangLanguage
    by_cases hc : l = "c"
    · simp [hc]
    · by_cases hcpp : l = "cpp"
      · simp [hcpp]
      · by_cases hoc : l = "objective_c"
        · simp [hoc]
        · by_cases hocpp : l = "objective_cpp"
          · simp [hocpp]
          · by_cases hasm : l = "assembly"
            · simp [hasm]
            · by_cases hasmpp : l = "assembly_with_preprocessor"
              · simp [hasmpp]
              · simp [hc, hcpp, hoc, hocpp, hasm, hasmpp]

structure BuildTargetQueryM where
  arch : String
  os : String
  abi : String
  cpuModel : String
  deriving DecidableEq, Repr

def zigBuildTargetTriple (q : BuildTargetQueryM) : String :=
  q.arch ++ "-" ++ q.os ++ "-" ++ q.abi

def zigBuildOptionalStringInit (s : String) : String := s
def zigBuildOptionalStringSlice (s : String) : String := s
def zigBuildOptionalStringUnwrap (s : String) : String := s
def zigBuildStringSlice (s : String) : String := s
def zigBuildBytesSlice (b : Bytes) : Bytes := b
def zigBuildDefaultingBoolInit (b : Bool) : Bool := b
def zigBuildDefaultingBoolToBool (b : Bool) : Bool := b
def zigBuildAlignmentInit (v : Int) : Int := v
def zigBuildAlignmentToBytes (v : Int) : Int := v
def zigBuildMaxRssFromBytes (v : Int) : Int := v
def zigBuildMaxRssToBytes (v : Int) : Int := v
def zigBuildIndexUnwrap (v : Int) : Int := v
def zigBuildIndexInit (v : Int) : Int := v
def zigBuildOptionalIndexUnwrap (v : Int) : Int := v
def zigBuildTargetQueryTextInit (s : String) : String := s
def zigBuildTargetQueryTextUnwrap (s : String) : String := s
def zigBuildGeneratedFileIndexInit (v : Int) : Int := v
def zigBuildGeneratedFileIndexUnwrap (v : Int) : Int := v
def zigBuildInstallDestDirInitCustom (s : String) : String := s
def zigBuildInstallDestDirUnpack (s : String) : String := s
def zigBuildTargetQueryUnwrapTarget (q : BuildTargetQueryM) : String :=
  zigBuildTargetTriple q

def zigBuildGraphAlloc : BuildGraphM × Nat := ({ steps := [] }, 0)

structure BuildWriteFileM where
  path : String
  contents : String
  deriving DecidableEq, Repr

def zigBuildUpdateSourceBytes (step : BuildWriteFileM) (name contents : String) :
    BuildWriteFileM :=
  { step with path := name, contents := contents }

def zigBuildUpdateSourceCopy (step : BuildWriteFileM) (source dest : String) :
    BuildWriteFileM :=
  { step with path := dest, contents := source }

theorem zigBuildMiscIdentity_laws :
    (∀ s : String,
      zigBuildOptionalStringInit s = s ∧ zigBuildOptionalStringSlice s = s ∧
      zigBuildOptionalStringUnwrap s = s ∧ zigBuildStringSlice s = s ∧
      zigBuildTargetQueryTextInit s = s ∧ zigBuildTargetQueryTextUnwrap s = s ∧
      zigBuildInstallDestDirInitCustom s = s ∧
      zigBuildInstallDestDirUnpack s = s) ∧
    (∀ b : Bytes, zigBuildBytesSlice b = b) ∧
    (∀ b : Bool,
      zigBuildDefaultingBoolInit b = b ∧ zigBuildDefaultingBoolToBool b = b) ∧
    (∀ v : Int,
      zigBuildAlignmentInit v = v ∧ zigBuildAlignmentToBytes v = v ∧
      zigBuildMaxRssFromBytes v = v ∧ zigBuildMaxRssToBytes v = v ∧
      zigBuildIndexUnwrap v = v ∧ zigBuildIndexInit v = v ∧
      zigBuildOptionalIndexUnwrap v = v ∧
      zigBuildGeneratedFileIndexInit v = v ∧
      zigBuildGeneratedFileIndexUnwrap v = v) ∧
    zigBuildOptionalStringInit "abc" = "abc" ∧
    zigBuildBytesSlice [1, 2, 3] = [1, 2, 3] ∧
    zigBuildDefaultingBoolToBool true = true ∧
    zigBuildAlignmentToBytes 16 = 16 ∧
    zigBuildTargetQueryUnwrapTarget
        { arch := "x86_64", os := "linux", abi := "musl", cpuModel := "baseline" } =
      "x86_64-linux-musl" ∧
    zigBuildTargetQueryUnwrapTarget
        { arch := "aarch64", os := "macos", abi := "none", cpuModel := "baseline" } =
      "aarch64-macos-none" ∧
    zigBuildGraphAlloc.1.steps = [] ∧
    zigBuildGraphAlloc.2 = 0 ∧
    zigBuildUpdateSourceBytes { path := "old", contents := "old" } "new" "body" =
      { path := "new", contents := "body" } ∧
    zigBuildUpdateSourceCopy { path := "old", contents := "old" } "src" "dst" =
      { path := "dst", contents := "src" } := by
  refine ⟨fun _ => ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩, fun _ => rfl,
    fun _ => ⟨rfl, rfl⟩, fun _ => ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

structure BuildFindProgramM where
  name : String
  result : String
  stepName : String
  deriving DecidableEq, Repr

def zigBuildFindProgramCreate (name : String) (which : Option String) :
    BuildFindProgramM :=
  { name := name,
    result := match which with | some p => p | none => "",
    stepName := "find " ++ name }

theorem zigBuildFindProgram_laws :
    zigBuildFindProgramCreate "clang" (some "/usr/bin/clang") =
      { name := "clang", result := "/usr/bin/clang", stepName := "find clang" } ∧
    zigBuildFindProgramCreate "clang" none =
      { name := "clang", result := "", stepName := "find clang" } ∧
    zigBuildFindProgramCreate "cc" (some "") =
      { name := "cc", result := "", stepName := "find cc" } ∧
    (∀ (name : String) (which : Option String),
      (zigBuildFindProgramCreate name which).name = name ∧
      (zigBuildFindProgramCreate name which).stepName = "find " ++ name) ∧
    (∀ (name : String) (which : Option String),
      (zigBuildFindProgramCreate name which).result = "" ↔
        which = none ∨ which = some "") ∧
    (∀ (name p : String),
      (zigBuildFindProgramCreate name (some p)).result = p) := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, ?_⟩
  · intro name which; exact ⟨rfl, rfl⟩
  · intro name which
    unfold zigBuildFindProgramCreate
    cases which with
    | none => simp
    | some p =>
        by_cases hp : p = ""
        · subst p; simp
        · simp [hp]
  · intro name p; rfl

structure BuildWipM where
  data : Str
  count : Nat
  deriving DecidableEq, Repr

def zigBuildWipInitJ : BuildWipM := { data := [], count := 0 }

def zigBuildWipAddString (w : BuildWipM) (text : Str) : BuildWipM :=
  { data := w.data ++ text, count := w.count + 1 }

def zigBuildWipAddBytes (w : BuildWipM) (bytesToString : Bytes → Option Str)
    (data : Bytes) : BuildWipM :=
  match bytesToString data with
  | some s => { data := w.data ++ s, count := w.count + 1 }
  | none => { data := w.data, count := w.count + 1 }

def zigBuildWipAddStringList (w : BuildWipM) (items : List Str) : BuildWipM :=
  { data := w.data ++ joinWith (S ",") items, count := w.count + 1 }

def zigBuildWipAddOptionalString (w : BuildWipM) (text : Str) : BuildWipM :=
  zigBuildWipAddString w text

def zigBuildWipEql (a b : BuildWipM) : Bool :=
  a.data == b.data

def zigBuildWipStringSlice (w : BuildWipM) : Str := w.data

def zigBuildWipDeinit (_w : BuildWipM) : BuildWipM := { data := [], count := 0 }

theorem zigBuildWipExtras_laws :
    zigBuildWipInitJ = { data := [], count := 0 } ∧
    (∀ (w : BuildWipM) (text : Str),
      zigBuildWipAddString w text =
        { data := w.data ++ text, count := w.count + 1 }) ∧
    (∀ (w : BuildWipM) (text : Str),
      zigBuildWipAddOptionalString w text = zigBuildWipAddString w text) ∧
    (∀ (w : BuildWipM) (f : Bytes → Option Str) (data : Bytes) (out : Str),
      f data = some out →
        zigBuildWipAddBytes w f data =
          { data := w.data ++ out, count := w.count + 1 }) ∧
    (∀ (w : BuildWipM) (f : Bytes → Option Str) (data : Bytes),
      f data = none →
        zigBuildWipAddBytes w f data =
          { data := w.data, count := w.count + 1 }) ∧
    (∀ (w : BuildWipM) (items : List Str),
      (zigBuildWipAddStringList w items).data =
        w.data ++ joinWith (S ",") items ∧
      (zigBuildWipAddStringList w items).count = w.count + 1) ∧
    zigBuildWipAddStringList zigBuildWipInitJ [S "a", S "b"] =
      { data := S "a,b", count := 1 } ∧
    zigBuildWipAddStringList zigBuildWipInitJ [] = { data := [], count := 1 } ∧
    zigBuildWipAddStringList zigBuildWipInitJ [S "only"] =
      { data := S "only", count := 1 } ∧
    (∀ (w : BuildWipM) (text : Str) (b : Bytes),
      (zigBuildWipAddBytes w (fun _ => some text) b).data = w.data ++ text ∧
      (zigBuildWipAddBytes w (fun _ => some text) b).count = w.count + 1) ∧
    (∀ (a b : BuildWipM), zigBuildWipEql a b = true ↔ a.data = b.data) ∧
    (∀ a : BuildWipM, zigBuildWipEql a a = true) ∧
    (∀ w : BuildWipM, zigBuildWipStringSlice w = w.data) ∧
    (∀ w : BuildWipM, zigBuildWipDeinit w = { data := [], count := 0 }) ∧
    zigBuildWipStringSlice (zigBuildWipAddString zigBuildWipInitJ [97, 98]) =
      [97, 98] ∧
    zigBuildWipEql (zigBuildWipAddString zigBuildWipInitJ [97])
      (zigBuildWipAddString zigBuildWipInitJ [98]) = false := by
  refine ⟨rfl, fun _ _ => rfl, fun _ _ => rfl, ?_, ?_, fun _ _ => ⟨rfl, rfl⟩,
    by decide, by decide, by decide, ?_, ?_, ?_, fun _ => rfl, fun _ => rfl,
    by decide, by decide⟩
  · intro w f data out h
    unfold zigBuildWipAddBytes
    rw [h]
  · intro w f data h
    unfold zigBuildWipAddBytes
    rw [h]
  · intro w text b
    exact ⟨rfl, rfl⟩
  · intro a b
    unfold zigBuildWipEql
    simp [beq_iff_eq]
  · intro a
    unfold zigBuildWipEql
    simp

/-! ## zigtarget.x - C type matrices, feature dependencies, alias helpers -/

def ztMem (xs : List String) (s : String) : Bool := decide (s ∈ xs)

def ztCTypeAlias (t : String) : String :=
  if t = "signed char" || t = "unsigned char" then "char"
  else if t = "short int" || t = "signed short" || t = "unsigned short" then "short"
  else if t = "unsigned short int" then "ushort"
  else if t = "signed int" then "int"
  else if t = "unsigned" || t = "unsigned int" then "uint"
  else if t = "signed long" then "long"
  else if t = "unsigned long" then "ulong"
  else if t = "long long" || t = "long long int" || t = "signed long long" then "longlong"
  else if t = "unsigned long long" || t = "unsigned long long int" then "ulonglong"
  else t

def ztPtrWidth (arch : String) : Nat :=
  if arch = "avr" || arch = "msp430" || arch = "x86_16" || arch = "spork8" then 16
  else if arch = "ez80" then 24
  else if ztMem ["aarch64", "aarch64_be", "alpha", "amdgcn", "bpfeb", "bpfel",
      "hppa64", "kvx", "loongarch64", "mips64", "mips64el", "nvptx64",
      "powerpc64", "powerpc64le", "riscv64", "riscv64be", "s390x", "sparc64",
      "spirv64", "ve", "wasm64", "x86_64"] arch then 64
  else 32

def ztIsFreeOs (os : String) : Bool :=
  os = "freestanding" || os = "other" || os = "ashetos" || os = "tios"

def ztIsAppleOs (os : String) : Bool :=
  ztMem ["driverkit", "ios", "maccatalyst", "macos", "tvos", "visionos", "watchos"] os

def ztFreeLd128 (arch : String) : Bool :=
  ztMem ["alpha", "riscv32", "riscv32be", "riscv64", "riscv64be", "aarch64",
    "aarch64_be", "mips64", "mips64el", "powerpc", "powerpcle", "powerpc64",
    "powerpc64le", "s390x", "sparc", "sparc64", "wasm32", "wasm64", "loongarch32",
    "loongarch64", "ve"] arch

def ztDefLd128 (arch : String) : Bool :=
  ztMem ["aarch64", "aarch64_be", "riscv32", "riscv32be", "riscv64", "riscv64be",
    "s390x", "mips64", "mips64el", "sparc", "sparc64", "wasm32", "wasm64",
    "loongarch32", "loongarch64", "ve"] arch

def ztCTypeBitSizeNorm (arch nt os abi : String) : Nat :=
  match nt with
  | "char" => 8
  | "short" => 16
  | "ushort" => 16
  | "float" => 32
  | "longlong" => 64
  | "ulonglong" => 64
  | _ =>
      let ptr := ztPtrWidth arch
      if ztIsFreeOs os then
        if arch = "msp430" || arch = "x86_16" then
          if nt = "int" || nt = "uint" then 16
          else if nt = "long" || nt = "ulong" then 32 else 64
        else if arch = "avr" then
          if nt = "int" || nt = "uint" then 16 else 32
        else if arch = "spork8" then
          if nt = "int" || nt = "uint" then 16
          else if nt = "long" || nt = "ulong" then 32 else 64
        else if arch = "ez80" then
          if nt = "int" || nt = "uint" then 24
          else if nt = "longdouble" then 64 else 32
        else
          if nt = "int" || nt = "uint" then 32
          else if nt = "long" || nt = "ulong" then ptr
          else if nt = "double" then 64
          else if arch = "x86" || arch = "x86_64" then 80
          else if ztFreeLd128 arch then 128 else 64
      else if os = "windows" || os = "uefi" then
        if nt = "int" || nt = "uint" then 32
        else if nt = "long" || nt = "ulong" then 32
        else if nt = "double" then 64
        else if nt = "longdouble" then
          if (arch = "x86" || arch = "x86_64") && abi = "gnu" then 80 else 64
        else 64
      else if ztIsAppleOs os then
        if nt = "int" || nt = "uint" then 32
        else if nt = "long" || nt = "ulong" then
          if arch = "x86_64" then 64 else if abi = "ilp32" then 32 else 64
        else if nt = "double" then 64
        else if nt = "longdouble" then if arch = "x86_64" then 80 else 64
        else 64
      else
        if nt = "int" || nt = "uint" then 32
        else if nt = "long" || nt = "ulong" then
          if os = "plan9" then 32 else ptr
        else if nt = "double" then 64
        else if nt = "longdouble" then
          if arch = "x86" || arch = "x86_64" then
            if abi = "android" || abi = "ohos" then 64 else 80
          else if arch = "powerpc" || arch = "powerpcle" then
            if abi = "musleabi" || abi = "musleabihf" then 64
            else if os = "netbsd" || os = "openbsd" then 64 else 128
          else if arch = "powerpc64" || arch = "powerpc64le" then
            if abi = "musl" then 64
            else if os = "freebsd" || os = "openbsd" then 64 else 128
          else if arch = "alpha" then
            if os = "netbsd" || os = "openbsd" then 64 else 128
          else if ztDefLd128 arch then 128 else 64
        else 32

def ztCTypeBitSize (arch ctype os abi : String) : Nat :=
  ztCTypeBitSizeNorm arch (ztCTypeAlias ctype) os abi

def ztPow2CeilAux : Nat -> Nat -> Nat -> Nat
  | 0, pow, _ => pow
  | fuel + 1, pow, bytes =>
      if pow < bytes then ztPow2CeilAux fuel (pow * 2) bytes else pow

def ztPow2Ceil (bytes : Nat) : Nat := ztPow2CeilAux (bytes + 1) 1 bytes

def ztAlignMax (arch : String) : Nat :=
  if arch = "msp430" || arch = "x86_16" then 2
  else if ztMem ["arc", "arceb", "csky", "kalimba", "microblaze", "microblazeel",
      "or1k", "propeller", "sh", "sheb", "x86", "xcore"] arch then 4
  else if ztMem ["amdgcn", "arm", "armeb", "bpfeb", "bpfel", "hexagon", "hppa",
      "lanai", "m68k", "m88k", "mips", "mipsel", "nvptx", "nvptx64", "s390x",
      "sparc", "thumb", "thumbeb", "xtensa", "xtensaeb"] arch then 8
  else 16

def ztAlignGeneral (arch mt os abi : String) : Nat :=
  let bits := ztCTypeBitSize arch mt os abi
  let bytes := (bits + 7) / 8
  let p := ztPow2Ceil bytes
  let mx := ztAlignMax arch
  if p > mx then mx else p

def ztCTypeAlignmentWith (mt arch os abi : String) : Nat :=
  if arch = "avr" || arch = "ez80" || arch = "spork8" then 1
  else if arch = "x86" && (os = "windows" || os = "uefi") then
    if mt = "longlong" || mt = "ulonglong" || mt = "double" then 8
    else if mt = "longdouble" then if abi = "gnu" then 4 else 8
    else ztAlignGeneral arch mt os abi
  else if arch = "m68k" && (mt = "int" || mt = "uint" || mt = "long" || mt = "ulong") then 2
  else if (arch = "wasm32" || arch = "wasm64") && os = "emscripten" && mt = "longdouble" then 8
  else ztAlignGeneral arch mt os abi

def ztCTypeAlignment (arch ctype os abi : String) : Nat :=
  let mt :=
    if ctype = "long long" then "longlong"
    else if ctype = "unsigned long long" then "ulonglong"
    else ctype
  ztCTypeAlignmentWith mt arch os abi

def ztCTypeByteSize (arch ctype os abi : String) : Nat :=
  let bits := ztCTypeBitSize arch ctype os abi
  if ctype = "longdouble" then
    if bits = 32 then 4
    else if bits = 64 then 8
    else if bits = 128 then 16
    else if bits = 80 then
      let align := ztCTypeAlignment arch ctype os abi
      ((10 + align - 1) / align) * align
    else bits / 8
  else bits / 8

theorem zigTargetCTypeNorm_laws :
    ztCTypeAlias "signed char" = "char" ∧
    ztCTypeAlias "unsigned char" = "char" ∧
    ztCTypeAlias "short int" = "short" ∧
    ztCTypeAlias "signed short" = "short" ∧
    ztCTypeAlias "unsigned short" = "short" ∧
    ztCTypeAlias "unsigned short int" = "ushort" ∧
    ztCTypeAlias "signed int" = "int" ∧
    ztCTypeAlias "unsigned" = "uint" ∧
    ztCTypeAlias "unsigned int" = "uint" ∧
    ztCTypeAlias "signed long" = "long" ∧
    ztCTypeAlias "unsigned long" = "ulong" ∧
    ztCTypeAlias "long long" = "longlong" ∧
    ztCTypeAlias "long long int" = "longlong" ∧
    ztCTypeAlias "signed long long" = "longlong" ∧
    ztCTypeAlias "unsigned long long" = "ulonglong" ∧
    ztCTypeAlias "unsigned long long int" = "ulonglong" ∧
    ztCTypeAlias "char" = "char" ∧
    ztCTypeAlias "short" = "short" ∧
    ztCTypeAlias "ushort" = "ushort" ∧
    ztCTypeAlias "int" = "int" ∧
    ztCTypeAlias "uint" = "uint" ∧
    ztCTypeAlias "long" = "long" ∧
    ztCTypeAlias "ulong" = "ulong" ∧
    ztCTypeAlias "longlong" = "longlong" ∧
    ztCTypeAlias "ulonglong" = "ulonglong" ∧
    ztCTypeAlias "float" = "float" ∧
    ztCTypeAlias "double" = "double" ∧
    ztCTypeAlias "longdouble" = "longdouble" ∧
    (∀ arch ctype os abi : String,
      ztCTypeBitSize arch ctype os abi =
        ztCTypeBitSizeNorm arch (ztCTypeAlias ctype) os abi) := by
  repeat' apply And.intro
  all_goals first | (intro _ _ _ _; rfl) | decide

theorem zigTargetCTypeBitSize_laws :
    (∀ arch os abi : String, ztCTypeBitSize arch "char" os abi = 8) ∧
    (∀ arch os abi : String, ztCTypeBitSize arch "short" os abi = 16) ∧
    (∀ arch os abi : String, ztCTypeBitSize arch "ushort" os abi = 16) ∧
    (∀ arch os abi : String, ztCTypeBitSize arch "float" os abi = 32) ∧
    (∀ arch os abi : String, ztCTypeBitSize arch "longlong" os abi = 64) ∧
    (∀ arch os abi : String, ztCTypeBitSize arch "ulonglong" os abi = 64) ∧
    ztCTypeBitSize "x86_64" "long" "linux" "musl" = 64 ∧
    ztCTypeBitSize "x86_64" "long" "plan9" "musl" = 32 ∧
    ztCTypeBitSize "mips" "long" "linux" "musl" = 32 ∧
    ztCTypeBitSize "x86_64" "unsigned long" "windows" "msvc" = 32 ∧
    ztCTypeBitSize "x86_64" "long" "uefi" "gnu" = 32 ∧
    ztCTypeBitSize "x86_64" "long" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "mips" "long" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "msp430" "int" "freestanding" "none" = 16 ∧
    ztCTypeBitSize "x86_16" "int" "freestanding" "none" = 16 ∧
    ztCTypeBitSize "msp430" "long" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "msp430" "double" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "avr" "int" "freestanding" "none" = 16 ∧
    ztCTypeBitSize "avr" "long" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "avr" "double" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "avr" "longlong" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "spork8" "int" "freestanding" "none" = 16 ∧
    ztCTypeBitSize "spork8" "long" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "spork8" "double" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "ez80" "int" "freestanding" "none" = 24 ∧
    ztCTypeBitSize "ez80" "long" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "ez80" "double" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "ez80" "longlong" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "x86_64" "int" "windows" "msvc" = 32 ∧
    ztCTypeBitSize "x86_64" "longlong" "windows" "msvc" = 64 ∧
    ztCTypeBitSize "x86_64" "double" "windows" "msvc" = 64 ∧
    ztCTypeBitSize "arm" "double" "windows" "msvc" = 64 ∧
    ztCTypeBitSize "x86_64" "double" "macos" "ilp32" = 64 ∧
    ztCTypeBitSize "arm" "long" "macos" "ilp32" = 32 ∧
    ztCTypeBitSize "arm" "long" "macos" "none" = 64 ∧
    ztCTypeBitSize "x86_64" "int" "android" "android" = 32 ∧
    ztCTypeBitSize "riscv64" "long" "linux" "musl" = 64 ∧
    ztCTypeBitSize "x86" "signed char" "windows" "msvc" = 8 ∧
    ztCTypeBitSize "x86" "unsigned short int" "windows" "msvc" = 16 ∧
    ztCTypeBitSize "x86" "unsigned" "windows" "msvc" = 32 := by
  repeat' apply And.intro
  all_goals first | (intro _ _ _; rfl) | decide

theorem zigTargetCTypeLongDouble_laws :
    ztCTypeBitSize "msp430" "longdouble" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "x86_16" "longdouble" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "avr" "longdouble" "freestanding" "none" = 32 ∧
    ztCTypeBitSize "spork8" "longdouble" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "ez80" "longdouble" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "x86" "longdouble" "freestanding" "none" = 80 ∧
    ztCTypeBitSize "x86_64" "longdouble" "freestanding" "none" = 80 ∧
    ztCTypeBitSize "riscv32" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "riscv64" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "mips" "longdouble" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "mips64" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "s390x" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "aarch64" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "wasm32" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "loongarch64" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "ve" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "alpha" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "powerpc" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "sparc" "longdouble" "freestanding" "none" = 128 ∧
    ztCTypeBitSize "arm" "longdouble" "freestanding" "none" = 64 ∧
    ztCTypeBitSize "x86" "longdouble" "windows" "gnu" = 80 ∧
    ztCTypeBitSize "x86" "longdouble" "windows" "musl" = 64 ∧
    ztCTypeBitSize "x86_64" "longdouble" "windows" "gnu" = 80 ∧
    ztCTypeBitSize "arm" "longdouble" "windows" "gnu" = 64 ∧
    ztCTypeBitSize "x86_64" "longdouble" "uefi" "gnu" = 80 ∧
    ztCTypeBitSize "x86_64" "longdouble" "macos" "none" = 80 ∧
    ztCTypeBitSize "aarch64" "longdouble" "macos" "none" = 64 ∧
    ztCTypeBitSize "x86_64" "longdouble" "linux" "musl" = 80 ∧
    ztCTypeBitSize "x86" "longdouble" "linux" "android" = 64 ∧
    ztCTypeBitSize "x86" "longdouble" "linux" "ohos" = 64 ∧
    ztCTypeBitSize "x86" "longdouble" "freebsd" "none" = 80 ∧
    ztCTypeBitSize "powerpc" "longdouble" "netbsd" "gnu" = 64 ∧
    ztCTypeBitSize "powerpc" "longdouble" "openbsd" "none" = 64 ∧
    ztCTypeBitSize "powerpc" "longdouble" "linux" "musleabi" = 64 ∧
    ztCTypeBitSize "powerpc" "longdouble" "linux" "musleabihf" = 64 ∧
    ztCTypeBitSize "powerpc" "longdouble" "linux" "gnu" = 128 ∧
    ztCTypeBitSize "powerpc64" "longdouble" "linux" "musl" = 64 ∧
    ztCTypeBitSize "powerpc64" "longdouble" "freebsd" "gnu" = 64 ∧
    ztCTypeBitSize "powerpc64" "longdouble" "linux" "gnu" = 128 ∧
    ztCTypeBitSize "powerpc64" "longdouble" "openbsd" "none" = 64 ∧
    ztCTypeBitSize "alpha" "longdouble" "netbsd" "gnu" = 64 ∧
    ztCTypeBitSize "alpha" "longdouble" "openbsd" "none" = 64 ∧
    ztCTypeBitSize "alpha" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "aarch64" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "riscv32" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "mips64el" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "wasm32" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "loongarch32" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "ve" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "sparc64" "longdouble" "linux" "musl" = 128 ∧
    ztCTypeBitSize "mips" "longdouble" "linux" "musl" = 64 ∧
    ztCTypeBitSize "arm" "longdouble" "linux" "musl" = 64 ∧
    ztCTypeBitSize "x86_64" "longdouble" "plan9" "musl" = 80 ∧
    ztCTypeBitSize "powerpc" "longdouble" "freebsd" "musleabi" = 64 ∧
    ztCTypeBitSize "x86_64" "long double" "linux" "musl" = 32 := by
  repeat' apply And.intro
  all_goals decide

theorem zigTargetCTypeByteSize_laws :
    (∀ arch ctype os abi : String, ctype ≠ "longdouble" →
      ztCTypeByteSize arch ctype os abi =
        ztCTypeBitSize arch ctype os abi / 8) ∧
    ztCTypeByteSize "x86" "longdouble" "windows" "gnu" = 12 ∧
    ztCTypeByteSize "x86" "longdouble" "windows" "musl" = 8 ∧
    ztCTypeByteSize "x86_64" "longdouble" "linux" "musl" = 16 ∧
    ztCTypeByteSize "x86_64" "longdouble" "freebsd" "none" = 16 ∧
    ztCTypeByteSize "x86" "longdouble" "linux" "musl" = 12 ∧
    ztCTypeByteSize "msp430" "longdouble" "freestanding" "none" = 8 ∧
    ztCTypeByteSize "avr" "longdouble" "freestanding" "none" = 4 ∧
    ztCTypeByteSize "ez80" "longdouble" "freestanding" "none" = 8 ∧
    ztCTypeByteSize "riscv64" "longdouble" "freestanding" "none" = 16 ∧
    ztCTypeByteSize "riscv64" "longdouble" "linux" "musl" = 16 ∧
    ztCTypeByteSize "wasm32" "longdouble" "emscripten" "none" = 16 ∧
    ztCTypeByteSize "powerpc" "longdouble" "linux" "gnu" = 16 ∧
    ztCTypeByteSize "powerpc" "longdouble" "linux" "musleabi" = 8 ∧
    ztCTypeByteSize "mips" "longdouble" "linux" "musl" = 8 ∧
    ztCTypeByteSize "x86_64" "char" "linux" "musl" = 1 ∧
    ztCTypeByteSize "x86_64" "short" "linux" "musl" = 2 ∧
    ztCTypeByteSize "x86_64" "int" "linux" "musl" = 4 ∧
    ztCTypeByteSize "x86_64" "long" "linux" "musl" = 8 ∧
    ztCTypeByteSize "x86_64" "longlong" "linux" "musl" = 8 ∧
    ztCTypeByteSize "x86_64" "double" "linux" "musl" = 8 ∧
    ztCTypeByteSize "x86_64" "unsigned long long" "linux" "musl" = 8 ∧
    ztCTypeByteSize "x86_64" "long" "plan9" "musl" = 4 ∧
    ztCTypeByteSize "mips" "long" "freestanding" "none" = 4 := by
  refine ⟨?_, ?_⟩
  · intro arch ctype os abi hne
    simp [ztCTypeByteSize, hne]
  · repeat' apply And.intro
    all_goals decide

theorem zigTargetCTypeAlignment_laws :
    (∀ arch ctype os abi : String,
      1 ≤ ztCTypeAlignment arch ctype os abi ∧
      ztCTypeAlignment arch ctype os abi ≤ 16) ∧
    ztCTypeAlignment "avr" "int" "linux" "musl" = 1 ∧
    ztCTypeAlignment "ez80" "longdouble" "windows" "gnu" = 1 ∧
    ztCTypeAlignment "spork8" "longlong" "linux" "musl" = 1 ∧
    ztCTypeAlignment "x86" "long long" "windows" "gnu" = 8 ∧
    ztCTypeAlignment "x86" "unsigned long long" "windows" "gnu" = 8 ∧
    ztCTypeAlignment "x86" "double" "windows" "msvc" = 8 ∧
    ztCTypeAlignment "x86" "longdouble" "windows" "gnu" = 4 ∧
    ztCTypeAlignment "x86" "longdouble" "windows" "msvc" = 8 ∧
    ztCTypeAlignment "x86" "signed long long" "windows" "msvc" = 4 ∧
    ztCTypeAlignment "x86" "int" "linux" "musl" = 4 ∧
    ztCTypeAlignment "m68k" "int" "linux" "musl" = 2 ∧
    ztCTypeAlignment "m68k" "long" "linux" "musl" = 2 ∧
    ztCTypeAlignment "m68k" "longlong" "linux" "musl" = 8 ∧
    ztCTypeAlignment "wasm32" "longdouble" "emscripten" "none" = 8 ∧
    ztCTypeAlignment "x86_64" "char" "linux" "musl" = 1 ∧
    ztCTypeAlignment "x86_64" "short" "linux" "musl" = 2 ∧
    ztCTypeAlignment "x86_64" "int" "linux" "musl" = 4 ∧
    ztCTypeAlignment "x86_64" "long" "linux" "musl" = 8 ∧
    ztCTypeAlignment "x86_64" "longlong" "linux" "musl" = 8 ∧
    ztCTypeAlignment "x86_64" "double" "linux" "musl" = 8 ∧
    ztCTypeAlignment "x86_64" "longdouble" "linux" "musl" = 16 ∧
    ztCTypeAlignment "x86" "longdouble" "linux" "musl" = 4 ∧
    ztCTypeAlignment "msp430" "int" "freestanding" "none" = 2 ∧
    ztCTypeAlignment "msp430" "long" "freestanding" "none" = 2 ∧
    ztCTypeAlignment "arc" "longlong" "linux" "musl" = 4 ∧
    ztCTypeAlignment "arm" "longlong" "linux" "musl" = 8 ∧
    ztCTypeAlignment "mips" "longdouble" "linux" "musl" = 8 ∧
    ztCTypeAlignment "aarch64" "longdouble" "linux" "musl" = 16 ∧
    ztCTypeAlignment "x86_64" "longdouble" "windows" "gnu" = 16 ∧
    ztCTypeAlignment "x86_64" "longdouble" "macos" "none" = 16 := by
  have hpow : ∀ (fuel pow bytes : Nat), 0 < pow →
      0 < ztPow2CeilAux fuel pow bytes := by
    intro fuel
    induction fuel with
    | zero => intro pow bytes hp; exact hp
    | succ f ih =>
        intro pow bytes hp
        unfold ztPow2CeilAux
        by_cases h : pow < bytes
        · rw [ite_eq_left h]; exact ih (pow * 2) bytes (by omega)
        · rw [ite_eq_right h]; exact hp
  have hmax : ∀ arch : String,
      1 ≤ ztAlignMax arch ∧ ztAlignMax arch ≤ 16 := by
    intro arch
    unfold ztAlignMax
    by_cases h1 : arch = "msp430" || arch = "x86_16"
    · rw [ite_eq_left h1]; decide
    · rw [ite_eq_right h1]
      by_cases h2 : ztMem ["arc", "arceb", "csky", "kalimba", "microblaze",
          "microblazeel", "or1k", "propeller", "sh", "sheb", "x86", "xcore"] arch = true
      · rw [ite_eq_left h2]; decide
      · rw [ite_eq_right h2]
        by_cases h3 : ztMem ["amdgcn", "arm", "armeb", "bpfeb", "bpfel",
            "hexagon", "hppa", "lanai", "m68k", "m88k", "mips", "mipsel",
            "nvptx", "nvptx64", "s390x", "sparc", "thumb", "thumbeb",
            "xtensa", "xtensaeb"] arch = true
        · rw [ite_eq_left h3]; decide
        · rw [ite_eq_right h3]; decide
  have hgen : ∀ (arch ctype os abi : String),
      1 ≤ ztAlignGeneral arch ctype os abi ∧
      ztAlignGeneral arch ctype os abi ≤ 16 := by
    intro arch ctype os abi
    unfold ztAlignGeneral
    dsimp only
    have hp : 0 < ztPow2Ceil ((ztCTypeBitSize arch ctype os abi + 7) / 8) :=
      hpow _ 1 _ (by decide)
    have hm := hmax arch
    by_cases hgt : ztPow2Ceil ((ztCTypeBitSize arch ctype os abi + 7) / 8) >
        ztAlignMax arch
    · rw [ite_eq_left hgt]; omega
    · rw [ite_eq_right hgt]; omega
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  intro arch ctype os abi
  unfold ztCTypeAlignment
  dsimp only
  have hw : ∀ (mt arch os abi : String),
      1 ≤ ztCTypeAlignmentWith mt arch os abi ∧
      ztCTypeAlignmentWith mt arch os abi ≤ 16 := by
    intro mt arch os abi
    unfold ztCTypeAlignmentWith
    by_cases h1 : arch = "avr" || arch = "ez80" || arch = "spork8"
    · rw [ite_eq_left h1]; decide
    · rw [ite_eq_right h1]
      by_cases h2 : arch = "x86" && (os = "windows" || os = "uefi")
      · rw [ite_eq_left h2]
        by_cases h3 : mt = "longlong" || mt = "ulonglong" || mt = "double"
        · rw [ite_eq_left h3]; decide
        · rw [ite_eq_right h3]
          by_cases h4 : mt = "longdouble"
          · rw [ite_eq_left h4]
            by_cases h5 : abi = "gnu"
            · rw [ite_eq_left h5]; decide
            · rw [ite_eq_right h5]; decide
          · rw [ite_eq_right h4]; exact hgen arch mt os abi
      · rw [ite_eq_right h2]
        by_cases h3 : arch = "m68k" &&
            (mt = "int" || mt = "uint" || mt = "long" || mt = "ulong")
        · rw [ite_eq_left h3]; decide
        · rw [ite_eq_right h3]
          by_cases h4 : (arch = "wasm32" || arch = "wasm64") &&
              os = "emscripten" && mt = "longdouble"
          · rw [ite_eq_left h4]; decide
          · rw [ite_eq_right h4]; exact hgen arch mt os abi
  exact hw (if ctype = "long long" then "longlong"
    else if ctype = "unsigned long long" then "ulonglong" else ctype) arch os abi

def ztSplitColonList : List Char -> List Char × List Char
  | [] => ([], [])
  | c :: rest =>
      if c = ':' then ([], rest)
      else
        let p := ztSplitColonList rest
        (c :: p.1, p.2)

def ztSplitFirstColon (entry : String) : String × String :=
  let p := ztSplitColonList entry.toList
  (String.ofList p.1, String.ofList p.2)

def ztHasS (xs : List String) (s : String) : Bool := decide (s ∈ xs)

def ztDepTargets (deps : List String) : List String :=
  deps.map (fun e => (ztSplitFirstColon e).2)

def ztDepPass (out : List String) (deps : List String) : List String × Bool :=
  match deps with
  | [] => (out, false)
  | e :: es =>
      let split := ztSplitFirstColon e
      let trigger := ztHasS out split.1 && !ztHasS out split.2
      let out1 := if trigger then out ++ [split.2] else out
      let r := ztDepPass out1 es
      (r.1, trigger || r.2)

def ztDepClosure : Nat -> List String -> List String -> List String
  | 0, out, _ => out
  | fuel + 1, out, deps =>
      let r := ztDepPass out deps
      if r.2 then ztDepClosure fuel r.1 deps else r.1

def zigTargetFeatureDeps (features deps : List String) : List String :=
  ztDepClosure (deps.length + 1) features deps

def ztClosedB (out deps : List String) : Bool :=
  deps.all (fun e =>
    let split := ztSplitFirstColon e
    !ztHasS out split.1 || ztHasS out split.2)

theorem zigTargetFeatureDependencies_laws :
    (∀ (out deps : List String) (x : String),
      x ∈ out → x ∈ (ztDepPass out deps).1) ∧
    (∀ (out deps : List String) (x : String),
      x ∈ (ztDepPass out deps).1 → x ∈ out ∨ x ∈ ztDepTargets deps) ∧
    (∀ (fuel : Nat) (out deps : List String) (x : String),
      x ∈ out → x ∈ ztDepClosure fuel out deps) ∧
    (∀ (fuel : Nat) (out deps : List String) (x : String),
      x ∈ ztDepClosure fuel out deps → x ∈ out ∨ x ∈ ztDepTargets deps) ∧
    (∀ (out deps : List String),
      (ztDepPass out deps).2 = false → (ztDepPass out deps).1 = out) ∧
    (∀ (out deps : List String),
      (ztDepPass out deps).2 = false → ztClosedB out deps = true) ∧
    zigTargetFeatureDeps ["a"] ["a:b", "b:c"] = ["a", "b", "c"] ∧
    zigTargetFeatureDeps [] ["a:b"] = [] ∧
    zigTargetFeatureDeps ["x"] ["y:z"] = ["x"] ∧
    zigTargetFeatureDeps ["x"] ["x:x"] = ["x"] ∧
    zigTargetFeatureDeps ["a"] ["b:c", "a:b"] = ["a", "b", "c"] ∧
    zigTargetFeatureDeps ["x", "y"] ["x:y", "y:z", "z:w"] = ["x", "y", "z", "w"] ∧
    ztClosedB (zigTargetFeatureDeps ["a"] ["a:b", "b:c"]) ["a:b", "b:c"] = true ∧
    ztClosedB (zigTargetFeatureDeps ["a"] ["b:c", "a:b"]) ["b:c", "a:b"] = true ∧
    ztDepTargets ["a:b", "c:d"] = ["b", "d"] ∧
    ztSplitFirstColon "a:b:c" = ("a", "b:c") ∧
    ztSplitFirstColon "abc" = ("abc", "") := by
  have passPres : ∀ (out deps : List String) (x : String),
      x ∈ out → x ∈ (ztDepPass out deps).1 := by
    intro out deps
    induction deps generalizing out with
    | nil => intro x hx; exact hx
    | cons e es ih =>
        intro x hx
        unfold ztDepPass
        dsimp only
        by_cases ht : (ztHasS out (ztSplitFirstColon e).1 &&
            !ztHasS out (ztSplitFirstColon e).2) = true
        · rw [ite_eq_left ht]
          exact ih (out ++ [(ztSplitFirstColon e).2]) x
            (List.mem_append_left _ hx)
        · rw [ite_eq_right ht]
          exact ih out x hx
  have passVocab : ∀ (out deps : List String) (x : String),
      x ∈ (ztDepPass out deps).1 → x ∈ out ∨ x ∈ ztDepTargets deps := by
    intro out deps
    induction deps generalizing out with
    | nil => intro x hx; exact Or.inl hx
    | cons e es ih =>
        intro x hx
        unfold ztDepPass at hx
        dsimp only at hx
        by_cases ht : (ztHasS out (ztSplitFirstColon e).1 &&
            !ztHasS out (ztSplitFirstColon e).2) = true
        · rw [ite_eq_left ht] at hx
          have hp := ih (out ++ [(ztSplitFirstColon e).2]) x hx
          rcases hp with h1 | h2
          · rcases List.mem_append.mp h1 with ho | hadd
            · exact Or.inl ho
            · have hxdep : x = (ztSplitFirstColon e).2 := by
                simpa using hadd
              exact Or.inr (by
                unfold ztDepTargets
                rw [List.map_cons]
                simp [hxdep])
          · exact Or.inr (by
              unfold ztDepTargets at h2 ⊢
              rw [List.map_cons]
              exact List.mem_cons_of_mem _ h2)
        · rw [ite_eq_right ht] at hx
          have hp := ih out x hx
          rcases hp with h1 | h2
          · exact Or.inl h1
          · exact Or.inr (by
              unfold ztDepTargets at h2 ⊢
              rw [List.map_cons]
              exact List.mem_cons_of_mem _ h2)
  have closurePres : ∀ (fuel : Nat) (out deps : List String) (x : String),
      x ∈ out → x ∈ ztDepClosure fuel out deps := by
    intro fuel
    induction fuel with
    | zero => intro out deps x hx; exact hx
    | succ f ih =>
        intro out deps x hx
        unfold ztDepClosure
        dsimp only
        by_cases h : (ztDepPass out deps).2 = true
        · rw [ite_eq_left h]
          exact ih (ztDepPass out deps).1 deps x (passPres out deps x hx)
        · rw [ite_eq_right h]
          exact passPres out deps x hx
  have closureVocab : ∀ (fuel : Nat) (out deps : List String) (x : String),
      x ∈ ztDepClosure fuel out deps → x ∈ out ∨ x ∈ ztDepTargets deps := by
    intro fuel
    induction fuel with
    | zero => intro out deps x hx; exact Or.inl hx
    | succ f ih =>
        intro out deps x hx
        unfold ztDepClosure at hx
        dsimp only at hx
        by_cases h : (ztDepPass out deps).2 = true
        · rw [ite_eq_left h] at hx
          have hp := ih (ztDepPass out deps).1 deps x hx
          rcases hp with h1 | h2
          · rcases passVocab out deps x h1 with h3 | h4
            · exact Or.inl h3
            · exact Or.inr h4
          · exact Or.inr h2
        · rw [ite_eq_right h] at hx
          exact passVocab out deps x hx
  have nochangeEq : ∀ (out deps : List String),
      (ztDepPass out deps).2 = false → (ztDepPass out deps).1 = out := by
    intro out deps
    induction deps generalizing out with
    | nil => intro _; rfl
    | cons e es ih =>
        intro h
        unfold ztDepPass at h ⊢
        dsimp only at h ⊢
        cases hb : (ztHasS out (ztSplitFirstColon e).1 &&
            !ztHasS out (ztSplitFirstColon e).2) with
        | true => simp [hb] at h
        | false =>
            simp [hb] at h ⊢
            exact ih out h
  have nochangeClosed : ∀ (out deps : List String),
      (ztDepPass out deps).2 = false → ztClosedB out deps = true := by
    intro out deps
    induction deps generalizing out with
    | nil => intro _; rfl
    | cons e es ih =>
        intro h
        unfold ztDepPass at h
        dsimp only at h
        cases hb : (ztHasS out (ztSplitFirstColon e).1 &&
            !ztHasS out (ztSplitFirstColon e).2) with
        | true => simp [hb] at h
        | false =>
            have hr : (ztDepPass out es).2 = false := by
              simpa [hb] using h
            have htail : ztClosedB out es = true := ih out hr
            have hcond : (!ztHasS out (ztSplitFirstColon e).1 ||
                ztHasS out (ztSplitFirstColon e).2) = true := by
              have hfalse := hb
              cases hn : ztHasS out (ztSplitFirstColon e).1 <;>
              cases hd : ztHasS out (ztSplitFirstColon e).2 <;>
              simp_all
            unfold ztClosedB at htail ⊢
            simp only [List.all_cons] at htail ⊢
            rw [hcond]
            simp [htail]
  refine ⟨passPres, passVocab, closurePres, closureVocab, nochangeEq,
    nochangeClosed, ?_⟩
  repeat' apply And.intro
  all_goals first | decide | simp [ztSplitFirstColon, ztSplitColonList, ztDepTargets]

def ztArchTags (name : String) : List String :=
  match name with
  | "aarch64" => ["aarch64", "aarch64_be"]
  | "loongarch" => ["loongarch32", "loongarch64"]
  | "mips" => ["mips", "mipsel", "mips64", "mips64el"]
  | "mips32" => ["mips", "mipsel"]
  | "mips64" => ["mips64", "mips64el"]
  | "powerpc" => ["powerpc", "powerpcle", "powerpc64", "powerpc64le"]
  | "powerpc32" => ["powerpc", "powerpcle"]
  | "powerpc64" => ["powerpc64", "powerpc64le"]
  | "riscv" => ["riscv32", "riscv32be", "riscv64", "riscv64be"]
  | "riscv32" => ["riscv32", "riscv32be"]
  | "riscv64" => ["riscv64", "riscv64be"]
  | "sparc" => ["sparc", "sparc64"]
  | "spirv" => ["spirv32", "spirv64"]
  | _ => []

def ztArchIs (name arch : String) : Bool := ztMem (ztArchTags name) arch

def ztUpperArchAliasNames : List String :=
  ["AARCH64", "Aarch64", "LoongArch", "Loongarch", "MIPS", "MIPS32", "MIPS64",
   "Mips", "Mips32", "Mips64", "PowerPC", "PowerPC32", "PowerPC64",
   "Powerpc32", "Powerpc64", "RISCV", "Riscv", "SPARC", "Sparc", "SpirV", "Spirv"]

def ztArchAliasWrapper (upper : String) (arch : String) : Bool :=
  match upper with
  | "AARCH64" | "Aarch64" => ztArchIs "aarch64" arch
  | "LoongArch" | "Loongarch" => ztArchIs "loongarch" arch
  | "MIPS" | "Mips" => ztArchIs "mips" arch
  | "MIPS32" | "Mips32" => ztArchIs "mips32" arch
  | "MIPS64" | "Mips64" => ztArchIs "mips64" arch
  | "PowerPC" => ztArchIs "powerpc" arch
  | "PowerPC32" | "Powerpc32" => ztArchIs "powerpc32" arch
  | "PowerPC64" | "Powerpc64" => ztArchIs "powerpc64" arch
  | "RISCV" | "Riscv" => ztArchIs "riscv" arch
  | "SPARC" | "Sparc" => ztArchIs "sparc" arch
  | "SpirV" | "Spirv" => ztArchIs "spirv" arch
  | _ => false

def ztAbiIsGnu (abi : String) : Bool :=
  ztMem ["gnu", "gnuabin32", "gnuabi64", "gnueabi", "gnueabihf", "gnuf32",
    "gnusf", "gnux32"] abi

def ztAbiIsMusl (abi : String) : Bool :=
  ztMem ["musl", "muslabin32", "muslabi64", "musleabi", "musleabihf",
    "muslf32", "muslsf", "muslx32"] abi || ztMem ["ohos", "ohoseabi"] abi

def ztAbiIsAndroid (abi : String) : Bool :=
  ztMem ["android", "androideabi"] abi

def ztOsIsDarwin (os : String) : Bool :=
  ztMem ["driverkit", "ios", "maccatalyst", "macos", "tvos", "visionos", "watchos"] os

def ztIsGnuLibc (abi : String) : Bool := ztAbiIsGnu abi
def ztIsMuslLibc (abi : String) : Bool := ztAbiIsMusl abi
def ztIsBionicLibc (abi : String) : Bool := ztAbiIsAndroid abi
def ztIsWasiLibc (os : String) : Bool := os = "wasi"
def ztIsFreeBsdLibc (os : String) : Bool := os = "freebsd"
def ztIsNetBsdLibc (os : String) : Bool := os = "netbsd"
def ztIsOpenBsdLibc (os : String) : Bool := os = "openbsd"
def ztIsDarwinLibc (os : String) : Bool := ztOsIsDarwin os
def ztIsMingw (abi os : String) : Bool := os = "windows" && abi = "gnu"

def ztZigTriple (arch os abi : String) : String :=
  arch ++ "-" ++ os ++ "-" ++ abi
def ztLinuxTriple (arch abi : String) : String := arch ++ "-linux-" ++ abi
def ztLinuxTripleSimple (arch abi : String) : String := arch ++ "-linux-" ++ abi
def ztHurdTriple (arch abi : String) : String := arch ++ "-hurd-" ++ abi
def ztHurdTripleSimple (arch abi : String) : String := arch ++ "-hurd-" ++ abi

structure ZtQueryM where
  arch : String
  os : String
  abi : String
  cpuModel : String
  glibcVersion : String
  deriving DecidableEq, Repr

def ztQuerySetGnuLibcVersion (q : ZtQueryM) (v : String) : ZtQueryM :=
  { q with glibcVersion := v }
def ztQueryCpuModelEql (a b : String) : Bool := a == b
def ztQueryOsVersionEql (a b : String) : Bool := a == b
def ztQueryOsVersionEqlOpt (a b : String) : Bool := a == b

def ztArchCpuModels (allCpu : String -> List String) (arch : String) : List String :=
  allCpu arch
def ztArchAllFeatures (allFeat : String -> List String) (arch : String) : List String :=
  allFeat arch

def ztAddressSpaceContext : String := ""

structure ZtOsVersionRangeM where
  minimum : String
  maximum : String
  hasMinimum : Bool
  hasMaximum : Bool
  deriving DecidableEq, Repr

def ztOsVersionRange (minimum maximum : String) : ZtOsVersionRangeM :=
  { minimum := minimum, maximum := maximum,
    hasMinimum := minimum.length > 0, hasMaximum := maximum.length > 0 }

def ztOsVersionRangeDefaultJ : ZtOsVersionRangeM :=
  { minimum := "", maximum := "", hasMinimum := false, hasMaximum := false }

theorem zigTargetVersionAndAlias_laws :
    ztUpperArchAliasNames.length = 21 ∧
    ztUpperArchAliasNames.Nodup ∧
    "AARCH64" ∈ ztUpperArchAliasNames ∧
    "Spirv" ∈ ztUpperArchAliasNames ∧
    (∀ arch, ztArchAliasWrapper "AARCH64" arch = ztArchIs "aarch64" arch) ∧
    (∀ arch, ztArchAliasWrapper "Aarch64" arch = ztArchIs "aarch64" arch) ∧
    (∀ arch, ztArchAliasWrapper "LoongArch" arch = ztArchIs "loongarch" arch) ∧
    (∀ arch, ztArchAliasWrapper "Loongarch" arch = ztArchIs "loongarch" arch) ∧
    (∀ arch, ztArchAliasWrapper "MIPS" arch = ztArchIs "mips" arch) ∧
    (∀ arch, ztArchAliasWrapper "MIPS32" arch = ztArchIs "mips32" arch) ∧
    (∀ arch, ztArchAliasWrapper "MIPS64" arch = ztArchIs "mips64" arch) ∧
    (∀ arch, ztArchAliasWrapper "Mips" arch = ztArchIs "mips" arch) ∧
    (∀ arch, ztArchAliasWrapper "Mips32" arch = ztArchIs "mips32" arch) ∧
    (∀ arch, ztArchAliasWrapper "Mips64" arch = ztArchIs "mips64" arch) ∧
    (∀ arch, ztArchAliasWrapper "PowerPC" arch = ztArchIs "powerpc" arch) ∧
    (∀ arch, ztArchAliasWrapper "PowerPC32" arch = ztArchIs "powerpc32" arch) ∧
    (∀ arch, ztArchAliasWrapper "PowerPC64" arch = ztArchIs "powerpc64" arch) ∧
    (∀ arch, ztArchAliasWrapper "Powerpc32" arch = ztArchIs "powerpc32" arch) ∧
    (∀ arch, ztArchAliasWrapper "Powerpc64" arch = ztArchIs "powerpc64" arch) ∧
    (∀ arch, ztArchAliasWrapper "RISCV" arch = ztArchIs "riscv" arch) ∧
    (∀ arch, ztArchAliasWrapper "Riscv" arch = ztArchIs "riscv" arch) ∧
    (∀ arch, ztArchAliasWrapper "SPARC" arch = ztArchIs "sparc" arch) ∧
    (∀ arch, ztArchAliasWrapper "Sparc" arch = ztArchIs "sparc" arch) ∧
    (∀ arch, ztArchAliasWrapper "SpirV" arch = ztArchIs "spirv" arch) ∧
    (∀ arch, ztArchAliasWrapper "Spirv" arch = ztArchIs "spirv" arch) ∧
    ztArchIs "mips" "mips64el" = true ∧
    ztArchIs "mips32" "mips64el" = false ∧
    ztArchIs "powerpc" "powerpc64le" = true ∧
    ztArchIs "riscv" "riscv32be" = true ∧
    ztArchAliasWrapper "bogus" "x86_64" = false ∧
    ztIsGnuLibc "gnueabihf" = true ∧
    ztIsGnuLibc "musl" = false ∧
    ztIsMuslLibc "musleabihf" = true ∧
    ztIsMuslLibc "ohos" = true ∧
    ztIsMuslLibc "ohoseabi" = true ∧
    ztIsMuslLibc "gnu" = false ∧
    ztIsBionicLibc "androideabi" = true ∧
    ztIsBionicLibc "android" = true ∧
    ztIsDarwinLibc "watchos" = true ∧
    ztIsDarwinLibc "linux" = false ∧
    ztIsWasiLibc "wasi" = true ∧
    ztIsWasiLibc "linux" = false ∧
    ztIsFreeBsdLibc "freebsd" = true ∧
    ztIsFreeBsdLibc "netbsd" = false ∧
    ztIsNetBsdLibc "netbsd" = true ∧
    ztIsOpenBsdLibc "openbsd" = true ∧
    ztIsMingw "gnu" "windows" = true ∧
    ztIsMingw "musl" "windows" = false ∧
    ztIsMingw "gnu" "linux" = false ∧
    (∀ abi os : String,
      ztIsMingw abi os = true ↔ os = "windows" ∧ abi = "gnu") ∧
    ztZigTriple "x86_64" "linux" "gnu" = "x86_64-linux-gnu" ∧
    ztLinuxTriple "x86_64" "musl" = "x86_64-linux-musl" ∧
    ztLinuxTripleSimple "x86_64" "musl" = ztLinuxTriple "x86_64" "musl" ∧
    ztHurdTriple "i686" "gnu" = "i686-hurd-gnu" ∧
    ztHurdTripleSimple "i686" "gnu" = ztHurdTriple "i686" "gnu" ∧
    ztQuerySetGnuLibcVersion
        { arch := "x86_64", os := "linux", abi := "gnu", cpuModel := "baseline",
          glibcVersion := "" } "2.28" =
      { arch := "x86_64", os := "linux", abi := "gnu", cpuModel := "baseline",
        glibcVersion := "2.28" } ∧
    ztQuerySetGnuLibcVersion
        { arch := "x86_64", os := "linux", abi := "gnu", cpuModel := "baseline",
          glibcVersion := "2.28" } "2.39" =
      { arch := "x86_64", os := "linux", abi := "gnu", cpuModel := "baseline",
        glibcVersion := "2.39" } ∧
    ztQueryCpuModelEql "baseline" "baseline" = true ∧
    ztQueryCpuModelEql "baseline" "native" = false ∧
    ztQueryOsVersionEql "10.0" "10.0" = true ∧
    ztQueryOsVersionEqlOpt "10.0" "11.0" = false ∧
    ztArchCpuModels (fun _ => ["baseline"]) "x86_64" = ["baseline"] ∧
    ztArchAllFeatures (fun _ => ["sse2"]) "x86_64" = ["sse2"] ∧
    ztAddressSpaceContext = "" ∧
    (ztOsVersionRange "1.0" "").minimum = "1.0" ∧
    (ztOsVersionRange "1.0" "").maximum = "" ∧
    (ztOsVersionRange "1.0" "").hasMinimum = true ∧
    (ztOsVersionRange "1.0" "").hasMaximum = false ∧
    (ztOsVersionRange "" "2.0").hasMinimum = false ∧
    (ztOsVersionRange "" "2.0").hasMaximum = true ∧
    (∀ min max : String,
      (ztOsVersionRange min max).hasMinimum = decide (min.length > 0) ∧
      (ztOsVersionRange min max).hasMaximum = decide (max.length > 0)) ∧
    ztOsVersionRangeDefaultJ =
      { minimum := "", maximum := "", hasMinimum := false, hasMaximum := false } := by
  repeat' apply And.intro
  all_goals first
    | decide
    | (intro arch; rfl)
    | (intro abi os; unfold ztIsMingw; simp [beq_iff_eq])
    | (intro min max; exact ⟨rfl, rfl⟩)
    | simp [ztQuerySetGnuLibcVersion, ztQueryCpuModelEql, ztQueryOsVersionEql,
        ztQueryOsVersionEqlOpt, ztArchCpuModels, ztArchAllFeatures,
        ztAddressSpaceContext, ztOsVersionRange, ztOsVersionRangeDefaultJ,
        ztZigTriple, ztLinuxTriple, ztLinuxTripleSimple, ztHurdTriple,
        ztHurdTripleSimple]

/-! ## zigast.x - op-white predicates, skip wrapper, alias wrappers -/

def ztIsWsCode (c : Nat) : Bool :=
  c = 32 || c = 9 || c = 10 || c = 13

def ztLcmScan (n i : Nat) : List Nat -> Int
  | [] => (n : Int)
  | c :: cs =>
      if c = 10 then ((i + 1 : Nat) : Int)
      else if c = 13 && (match cs with | 10 :: _ => true | _ => false) then
        ((i + 2 : Nat) : Int)
      else if c < 32 && c != 9 then -1
      else if c = 127 then -1
      else ztLcmScan n (i + 1) cs

def ztLineCommentMatchEnd (source : Str) (pos : Nat) : Int :=
  let n := source.length
  if pos + 1 >= n then -1
  else if source.getD pos 0 != 47 || source.getD (pos + 1) 0 != 47 then -1
  else
    let start := pos + 2
    if start < n && source.getD start 0 = 47 then
      if start + 1 < n && source.getD (start + 1) 0 = 47 then
        ztLcmScan n (start + 2) (source.drop (start + 2))
      else -1
    else if start < n && source.getD start 0 = 33 then -1
    else ztLcmScan n start (source.drop start)

def ztPreOpWhiteDirect (source : Str) : Bool :=
  match source with
  | [] => false
  | c :: _ =>
      if ztIsWsCode c then true
      else if ztLineCommentMatchEnd source 0 >= 0 then true
      else false

def ztPreOpWhiteGo (source : Str) (n : Nat) : Nat -> Bool -> Nat -> Bool
  | 0, matched, _ => matched
  | fuel + 1, matched, pos =>
      if pos < n then
        if ztIsWsCode (source.getD pos 0) then
          ztPreOpWhiteGo source n fuel true (pos + 1)
        else
          let e := ztLineCommentMatchEnd source pos
          if e >= 0 then ztPreOpWhiteGo source n fuel true e.toNat
          else matched
      else matched

def ztPreOpWhite (source : Str) : Bool :=
  ztPreOpWhiteGo source source.length (source.length + 1) false 0

def ztPostOpWhite (source : Str) : Bool :=
  match source with
  | [] => false
  | c :: _ => ztIsWsCode c

def ztParseSkip (_source : Str) : Bool := true

theorem zigAstPreOpWhite_laws :
    (∀ source : Str, ztPreOpWhite source = ztPreOpWhiteDirect source) ∧
    (∀ source : Str, ztPreOpWhite source = true ↔
      ztPreOpWhiteDirect source = true) ∧
    ztPreOpWhite [] = false ∧
    ztPreOpWhite (S " ") = true ∧
    ztPreOpWhite (S "\t") = true ∧
    ztPreOpWhite (S "\n") = true ∧
    ztPreOpWhite (S "// hi") = true ∧
    ztPreOpWhite (S "// hi\nmore") = true ∧
    ztPreOpWhite (S "//! doc") = false ∧
    ztPreOpWhite (S "/// doc") = false ∧
    ztPreOpWhite (S "//// doc") = true ∧
    ztPreOpWhite (S "x") = false ∧
    ztPreOpWhite (S "x // y") = false ∧
    ztPreOpWhite (S "/**/") = false ∧
    ztPreOpWhite (S "//") = true ∧
    ztPreOpWhite (S "//\t") = true ∧
    ztPreOpWhite (S "//\r\nx") = true ∧
    ztLineCommentMatchEnd (S "// x") 0 = 4 ∧
    ztLineCommentMatchEnd (S "// x\n") 0 = 5 ∧
    ztLineCommentMatchEnd (S "// x\r\ny") 0 = 6 ∧
    ztLineCommentMatchEnd (S "//! x") 0 = -1 ∧
    ztLineCommentMatchEnd (S "/// x") 0 = -1 ∧
    ztLineCommentMatchEnd (S "//// x") 0 = 6 ∧
    ztLineCommentMatchEnd (S "// x") 1 = -1 ∧
    ztLineCommentMatchEnd (S "// x\x7f") 0 = -1 ∧
    ztLineCommentMatchEnd (S "// x\x01") 0 = -1 := by
  have goTrue : ∀ (source : Str) (n fuel : Nat) (pos : Nat),
      ztPreOpWhiteGo source n fuel true pos = true := by
    intro source n fuel
    induction fuel with
    | zero => intro pos; rfl
    | succ f ih =>
        intro pos
        unfold ztPreOpWhiteGo
        by_cases hp : pos < n
        · rw [ite_eq_left hp]
          by_cases hw : ztIsWsCode (source.getD pos 0) = true
          · rw [ite_eq_left hw]; exact ih (pos + 1)
          · rw [ite_eq_right hw]
            by_cases he : ztLineCommentMatchEnd source pos >= 0
            · rw [ite_eq_left he]; exact ih _
            · rw [ite_eq_right he]
        · rw [ite_eq_right hp]
  have firstStep : ∀ source : Str, source != [] →
      ztPreOpWhiteGo source source.length (source.length + 1) false 0 =
        ztPreOpWhiteDirect source := by
    intro source hne
    match source with
    | [] => contradiction
    | c :: cs =>
        unfold ztPreOpWhiteDirect
        unfold ztPreOpWhiteGo
        have hp : 0 < (c :: cs).length := by simp
        rw [ite_eq_left hp]
        by_cases hw : ztIsWsCode ((c :: cs).getD 0 0) = true
        · have hc : ztIsWsCode c = true := by simpa using hw
          rw [ite_eq_left hw]
          simp only [hc]
          exact goTrue (c :: cs) (c :: cs).length _ 1
        · have hc : ztIsWsCode c = false := by
            cases hb : ztIsWsCode c <;> simp_all
          rw [ite_eq_right hw]
          simp only [hc, Bool.false_eq_true, ite_false]
          by_cases he : ztLineCommentMatchEnd (c :: cs) 0 >= 0
          · simp [he]
            exact goTrue (c :: cs) (c :: cs).length (c :: cs).length _
          · simp [he]
  constructor
  · intro source
    cases source with
    | nil => rfl
    | cons c cs =>
        have hne : (c :: cs) != [] := by simp
        exact firstStep (c :: cs) hne
  constructor
  · intro source; rw [show ztPreOpWhite source = ztPreOpWhiteDirect source from
      (by cases source with | nil => rfl | cons c cs => exact firstStep (c :: cs) (by simp))]
  repeat' apply And.intro
  all_goals decide

theorem zigAstPostOpAndSkip_laws :
    ztParseSkip [] = true ∧
    (∀ source : Str, ztParseSkip source = true) ∧
    ztPostOpWhite [] = false ∧
    ztPostOpWhite (S " ") = true ∧
    ztPostOpWhite (S "\t") = true ∧
    ztPostOpWhite (S "\n") = true ∧
    ztPostOpWhite (S "\r") = true ∧
    ztPostOpWhite (S "x") = false ∧
    ztPostOpWhite (S " x") = true ∧
    ztPostOpWhite (S "\tx") = true ∧
    (∀ source : Str, ztPostOpWhite source = true ↔
      ∃ c rest, source = c :: rest ∧ ztIsWsCode c = true) := by
  refine ⟨rfl, fun _ => rfl, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, ?_⟩
  intro source
  cases source with
  | nil => simp [ztPostOpWhite]
  | cons c cs =>
      unfold ztPostOpWhite
      constructor
      · intro h; exact ⟨c, cs, rfl, h⟩
      · intro h; rcases h with ⟨c', cs', heq, hc⟩
        injection heq with hc' hrest
        subst hc'
        exact hc


def zigAstAliasNames : List String :=
  ["zigast_parsebyte_order_mark", "zigast_parsechar_char",
   "zigast_parsecontainer_doc_comment", "zigast_parsedigit",
   "zigast_parsedigit_float", "zigast_parsedigit_int", "zigast_parsedoc_comment",
   "zigast_parseend_of_word", "zigast_parseeof", "zigast_parsekeyword",
   "zigast_parseline_comment", "zigast_parseline_string",
   "zigast_parsemultibyte_utf8", "zigast_parsenewline",
   "zigast_parsenon_control_ascii", "zigast_parsenon_control_utf8",
   "zigast_parseox80_ox8F", "zigast_parseox80_ox9F", "zigast_parseox80_oxBF",
   "zigast_parseox90_0xBF", "zigast_parseoxA0_oxBF", "zigast_parseoxC2_oxDF",
   "zigast_parseoxE0", "zigast_parseoxE1_oxEC", "zigast_parseoxED",
   "zigast_parseoxEE_oxEF", "zigast_parseoxF0", "zigast_parseoxF1_oxF3",
   "zigast_parseoxF4", "zigast_parseskip_require_newline", "zigast_parsesof",
   "zigast_parsestring", "zigast_parsestring_char"]

def zigAstAliasEval (impl : String -> Str -> Bool) (range : Nat -> Nat -> Str -> Bool)
    (name : String) (s : Str) : Bool :=
  match name with
  | "zigast_parsebyte_order_mark" => impl "zigast_starts_bom" s
  | "zigast_parsechar_char" => impl "zigast_parse_char_char_impl" s
  | "zigast_parsecontainer_doc_comment" => impl "zigast_parse_container_doc_comment_impl" s
  | "zigast_parsedigit" => impl "zigast_parse_digit_impl" s
  | "zigast_parsedigit_float" => impl "zigast_parse_digit_float_impl" s
  | "zigast_parsedigit_int" => impl "zigast_parse_digit_int_impl" s
  | "zigast_parsedoc_comment" => impl "zigast_parse_doc_comment_impl" s
  | "zigast_parseend_of_word" => impl "zigast_parse_end_of_word_impl" s
  | "zigast_parseeof" => impl "zigast_parse_eof_impl" s
  | "zigast_parsekeyword" => impl "zigast_parse_keyword_impl" s
  | "zigast_parseline_comment" => impl "zigast_parse_line_comment_impl" s
  | "zigast_parseline_string" => impl "zigast_parse_line_string_impl" s
  | "zigast_parsemultibyte_utf8" => impl "zigast_parse_multibyte_utf8_impl" s
  | "zigast_parsenewline" => impl "zigast_parse_newline_impl" s
  | "zigast_parsenon_control_ascii" => impl "zigast_parse_non_control_ascii_impl" s
  | "zigast_parsenon_control_utf8" => impl "zigast_parse_non_control_utf8_impl" s
  | "zigast_parseox80_ox8F" => range 128 143 s
  | "zigast_parseox80_ox9F" => range 128 159 s
  | "zigast_parseox80_oxBF" => range 128 191 s
  | "zigast_parseox90_0xBF" => range 144 191 s
  | "zigast_parseoxA0_oxBF" => range 160 191 s
  | "zigast_parseoxC2_oxDF" => range 194 223 s
  | "zigast_parseoxE0" => range 224 224 s
  | "zigast_parseoxE1_oxEC" => range 225 236 s
  | "zigast_parseoxED" => range 237 237 s
  | "zigast_parseoxEE_oxEF" => range 238 239 s
  | "zigast_parseoxF0" => range 240 240 s
  | "zigast_parseoxF1_oxF3" => range 241 243 s
  | "zigast_parseoxF4" => range 244 244 s
  | "zigast_parseskip_require_newline" => impl "zigast_parse_skip_require_newline_impl" s
  | "zigast_parsesof" => impl "zigast_parse_sof_impl" s
  | "zigast_parsestring" => impl "zigast_parse_string_impl" s
  | "zigast_parsestring_char" => impl "zigast_parse_string_char_impl" s
  | _ => false

theorem zigAstAliasWrappers_laws :
    zigAstAliasNames.length = 33 ∧
    zigAstAliasNames.Nodup ∧
    "zigast_parsebyte_order_mark" ∈ zigAstAliasNames ∧
    "zigast_parseoxF4" ∈ zigAstAliasNames ∧
    "zigast_parsestring_char" ∈ zigAstAliasNames ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsebyte_order_mark" s = impl "zigast_starts_bom" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsechar_char" s = impl "zigast_parse_char_char_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsecontainer_doc_comment" s = impl "zigast_parse_container_doc_comment_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsedigit" s = impl "zigast_parse_digit_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsedigit_float" s = impl "zigast_parse_digit_float_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsedigit_int" s = impl "zigast_parse_digit_int_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsedoc_comment" s = impl "zigast_parse_doc_comment_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseend_of_word" s = impl "zigast_parse_end_of_word_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseeof" s = impl "zigast_parse_eof_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsekeyword" s = impl "zigast_parse_keyword_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseline_comment" s = impl "zigast_parse_line_comment_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseline_string" s = impl "zigast_parse_line_string_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsemultibyte_utf8" s = impl "zigast_parse_multibyte_utf8_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsenewline" s = impl "zigast_parse_newline_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsenon_control_ascii" s = impl "zigast_parse_non_control_ascii_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsenon_control_utf8" s = impl "zigast_parse_non_control_utf8_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseox80_ox8F" s = range 128 143 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseox80_ox9F" s = range 128 159 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseox80_oxBF" s = range 128 191 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseox90_0xBF" s = range 144 191 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxA0_oxBF" s = range 160 191 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxC2_oxDF" s = range 194 223 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxE0" s = range 224 224 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxE1_oxEC" s = range 225 236 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxED" s = range 237 237 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxEE_oxEF" s = range 238 239 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxF0" s = range 240 240 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxF1_oxF3" s = range 241 243 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseoxF4" s = range 244 244 s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parseskip_require_newline" s = impl "zigast_parse_skip_require_newline_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsesof" s = impl "zigast_parse_sof_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsestring" s = impl "zigast_parse_string_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_parsestring_char" s = impl "zigast_parse_string_char_impl" s) ∧
    (∀ impl range s, zigAstAliasEval impl range "zigast_unknown" s = false) := by
  repeat' apply And.intro
  all_goals first | decide | (intro impl range s; simp [zigAstAliasEval])


/-! ## zigdebug.x - constants, PAC stripping, panic family -/

structure DebugSourceLocationM where
  file : String
  line : Int
  column : Int
  deriving DecidableEq, Repr

structure DebugSymbolM where
  name : String
  address : Int
  size : Int
  deriving DecidableEq, Repr

structure DebugExprBuilderM where
  data : List Int
  deriving DecidableEq, Repr

def zigDebugSourceLocationInvalidJ : DebugSourceLocationM :=
  { file := "", line := 0, column := 0 }

def zigDebugSymbolUnknownJ : DebugSymbolM :=
  { name := "???", address := 0, size := 0 }

def zigDebugSymbolUnknownValueJ : DebugSymbolM := zigDebugSymbolUnknownJ

def zigDebugRuntimeSafety : Bool := true
def zigDebugFormatStackTrace (trace : String) : String := trace
def zigDebugDumpCurrentStackTrace : String := "stack trace"
def zigDebugDumpErrorReturnTrace : String := "error return trace"
def zigDebugWriteErrorReturnTrace : String := "error return trace"
def zigDebugExprBuilderNew : DebugExprBuilderM := { data := [] }
def zigDebugAssertReadableOk (_data : Bytes) : Bool := true

def zigDebugPacMask : Nat := 0x0000FFFFFFFFFFFF

def zigDebugStripPac (value : Nat) : Nat := value &&& zigDebugPacMask

def zigDebugAssertAligned (address alignment : Nat) : Bool :=
  decide (0 < alignment ∧ address % alignment = 0)

theorem zigDebugConstants_laws :
    zigDebugSourceLocationInvalidJ.file = "" ∧
    zigDebugSourceLocationInvalidJ.line = 0 ∧
    zigDebugSourceLocationInvalidJ.column = 0 ∧
    zigDebugSymbolUnknownJ.name = "???" ∧
    zigDebugSymbolUnknownJ.address = 0 ∧
    zigDebugSymbolUnknownJ.size = 0 ∧
    zigDebugSymbolUnknownValueJ = zigDebugSymbolUnknownJ ∧
    zigDebugRuntimeSafety = true ∧
    (∀ trace : String, zigDebugFormatStackTrace trace = trace) ∧
    zigDebugFormatStackTrace "boom" = "boom" ∧
    zigDebugDumpCurrentStackTrace = "stack trace" ∧
    zigDebugDumpErrorReturnTrace = "error return trace" ∧
    zigDebugWriteErrorReturnTrace = "error return trace" ∧
    zigDebugExprBuilderNew.data = [] ∧
    (∀ data : Bytes, zigDebugAssertReadableOk data = true) ∧
    zigDebugAssertReadableOk [1, 2, 3] = true ∧
    zigDebugAssertReadableOk [] = true := by
  repeat' apply And.intro
  all_goals first | decide | (intro x; rfl)

theorem zigDebugStripAndAlign_laws :
    zigDebugPacMask = 281474976710655 ∧
    zigDebugStripPac 0 = 0 ∧
    zigDebugStripPac 0x123456789ABCDEF0 = 0x56789ABCDEF0 ∧
    zigDebugStripPac 0xFFFFFFFFFFFFFFFF = 0xFFFFFFFFFFFF ∧
    zigDebugStripPac 281474976710655 = 281474976710655 ∧
    zigDebugStripPac 281474976710656 = 0 ∧
    (∀ v : Nat, zigDebugStripPac v < 281474976710656) ∧
    (∀ v : Nat, zigDebugStripPac v = v % 281474976710656) ∧
    (∀ v : Nat, zigDebugStripPac (zigDebugStripPac v) = zigDebugStripPac v) ∧
    (∀ v : Nat, zigDebugStripPac v ≤ v) ∧
    (∀ address alignment : Nat,
      zigDebugAssertAligned address alignment = true ↔
        (0 < alignment ∧ address % alignment = 0)) ∧
    zigDebugAssertAligned 8 4 = true ∧
    zigDebugAssertAligned 10 4 = false ∧
    zigDebugAssertAligned 0 1 = true ∧
    zigDebugAssertAligned 7 0 = false ∧
    zigDebugAssertAligned 0 0 = false ∧
    (∀ address : Nat, zigDebugAssertAligned address 1 = true) := by
  have hmod : ∀ v : Nat, zigDebugStripPac v = v % 281474976710656 := by
    intro v
    unfold zigDebugStripPac zigDebugPacMask
    rw [show (281474976710655 : Nat) = 2 ^ 48 - 1 from by decide,
      Nat.and_two_pow_sub_one_eq_mod]
  have hlt : 281474976710656 = 2 ^ 48 := by decide
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    ?_, hmod, ?_, ?_, ?_, by decide, by decide, by decide, by decide, by decide, ?_⟩
  · intro v
    rw [hmod v, hlt]
    exact Nat.mod_lt v (by decide)
  · intro v
    rw [hmod v, hmod (v % 281474976710656)]
    rw [hlt]
    exact Nat.mod_mod v (2 ^ 48)
  · intro v
    rw [hmod v, hlt]
    exact Nat.mod_le v (2 ^ 48)
  · intro address alignment
    unfold zigDebugAssertAligned
    simp
  · intro address
    unfold zigDebugAssertAligned
    simp [Nat.mod_one]

def zigDebugPanicCauses : List String :=
  ["call", "castToNull", "copyLenMismatch", "corruptSwitch", "divideByZero",
   "exactDivisionRemainder", "forLenMismatch", "inactiveUnionField",
   "incorrectAlignment", "integerOutOfBounds", "integerOverflow",
   "integerPartOutOfBounds", "invalidEnumValue", "invalidErrorCode",
   "loadUninstantiableType", "memcpyAlias", "noreturnReturned", "outOfBounds",
   "reachedUnreachable", "sentinelMismatch", "shiftRhsTooBig", "shlOverflow",
   "shrOverflow", "sliceCastLenRemainder", "startGreaterThanEnd",
   "unexpectedErrorCode", "unwrapError", "unwrapNull"]

def zigDebugPanicPrefix (family : String) : Option String :=
  if family = "panic" then some "panic "
  else if family = "no_panic" then some "no_panic "
  else if family = "simple_panic" then some "simple_panic "
  else none

def zigDebugPanicMessage (family cause message : String) : Option String :=
  match zigDebugPanicPrefix family with
  | some pre =>
      if cause ∈ zigDebugPanicCauses then some (pre ++ cause ++ ": " ++ message)
      else none
  | none => none

def zigDebugPanicBase (message : String) : String := "panic: " ++ message
def zigDebugPanicExtra (message : String) : String := "panic: " ++ message

theorem zigDebugPanicFamilies_laws :
    zigDebugPanicCauses.length = 28 ∧
    zigDebugPanicCauses.Nodup ∧
    "call" ∈ zigDebugPanicCauses ∧
    "divideByZero" ∈ zigDebugPanicCauses ∧
    "unwrapNull" ∈ zigDebugPanicCauses ∧
    (∀ cause message : String, cause ∈ zigDebugPanicCauses →
      zigDebugPanicMessage "panic" cause message =
        some ("panic " ++ cause ++ ": " ++ message)) ∧
    (∀ cause message : String, cause ∈ zigDebugPanicCauses →
      zigDebugPanicMessage "no_panic" cause message =
        some ("no_panic " ++ cause ++ ": " ++ message)) ∧
    (∀ cause message : String, cause ∈ zigDebugPanicCauses →
      zigDebugPanicMessage "simple_panic" cause message =
        some ("simple_panic " ++ cause ++ ": " ++ message)) ∧
    (∀ message : String,
      zigDebugPanicMessage "panic" "not_a_cause" message = none) ∧
    (∀ cause message : String,
      zigDebugPanicMessage "other" cause message = none) ∧
    zigDebugPanicMessage "panic" "call" "oops" = some "panic call: oops" ∧
    zigDebugPanicMessage "no_panic" "castToNull" "x" =
      some "no_panic castToNull: x" ∧
    zigDebugPanicMessage "simple_panic" "unwrapNull" "y" =
      some "simple_panic unwrapNull: y" ∧
    (∀ message : String,
      zigDebugPanicBase message = "panic: " ++ message ∧
      zigDebugPanicExtra message = "panic: " ++ message) ∧
    zigDebugPanicBase "boom" = "panic: boom" ∧
    zigDebugPanicExtra "boom" = "panic: boom" := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, ?_, by decide, by decide⟩
  · intro cause message h
    unfold zigDebugPanicMessage zigDebugPanicPrefix
    simp [h]
  · intro cause message h
    unfold zigDebugPanicMessage zigDebugPanicPrefix
    simp [h]
  · intro cause message h
    unfold zigDebugPanicMessage zigDebugPanicPrefix
    simp [h]
  · intro message
    unfold zigDebugPanicMessage zigDebugPanicPrefix
    have hmem : "not_a_cause" ∉ zigDebugPanicCauses := by decide
    simp [hmem]
  · intro cause message
    unfold zigDebugPanicMessage zigDebugPanicPrefix
    simp
  · intro message
    exact ⟨rfl, rfl⟩


/-! ## zigdebug2.x - coverage adapters, unwind/DWARF state, ELF/Mach-O/PDB, CPU -/

def zd2FnvStep (h c : Nat) : Nat :=
  ((h ^^^ (c &&& 255)) * 16777619) &&& 0xffffffff

-- direct FNV-1a fold with an accumulator

def zd2FnvGo (h : Nat) : Str -> Nat
  | [] => h
  | c :: cs => zd2FnvGo (zd2FnvStep h c) cs

def zd2FnvText : Str -> Nat := zd2FnvGo 2166136261

def zd2CovFileSliceEql (a b : Str) : Bool := a == b
def zd2CovFileSliceHash (a : Str) : Nat := zd2FnvText a
def zd2CovStringSliceEql (a b : Str) : Bool := a == b
def zd2CovStringSliceHash (a : Str) : Nat := zd2FnvText a

theorem zd2CoverageAdapter_laws :
    (∀ a b : Str, zd2CovFileSliceEql a b = true ↔ a = b) ∧
    (∀ a b : Str, zd2CovStringSliceEql a b = true ↔ a = b) ∧
    (∀ a : Str, zd2CovFileSliceHash a = zd2FnvText a) ∧
    (∀ a : Str, zd2CovStringSliceHash a = zd2FnvText a) ∧
    (∀ a : Str, zd2CovFileSliceEql a a = true) ∧
    (∀ a : Str, zd2CovStringSliceEql a a = true) ∧
    zd2FnvText [] = 2166136261 ∧
    zd2FnvText [0] = (2166136261 * 16777619) &&& 0xffffffff ∧
    zd2CovFileSliceEql [97] [98] = false ∧
    zd2CovFileSliceHash [] = 2166136261 ∧
    zd2CovStringSliceHash [] = 2166136261 := by
  refine ⟨?_, ?_, fun _ => rfl, fun _ => rfl, ?_, ?_, rfl, rfl, by decide,
    rfl, rfl⟩
  · intro a b; simp [zd2CovFileSliceEql, beq_iff_eq]
  · intro a b; simp [zd2CovStringSliceEql, beq_iff_eq]
  · intro a; simp [zd2CovFileSliceEql]
  · intro a; simp [zd2CovStringSliceEql]

structure ZD2UnwindStateM where
  frames : List Int
  fp : Int
  rules : List Int
  deriving DecidableEq, Repr

def zd2SelfUnwinderInit (frames : List Int) (fp : Int) : ZD2UnwindStateM :=
  { frames := frames, fp := fp, rules := [] }
def zd2SelfUnwinderDeinit (_st : ZD2UnwindStateM) : ZD2UnwindStateM :=
  { frames := [], fp := 0, rules := [] }
def zd2SelfUnwinderComputeRules (st : ZD2UnwindStateM) (rules : List Int) :
    ZD2UnwindStateM :=
  { st with rules := rules }
def zd2SelfUnwinderGetFp (st : ZD2UnwindStateM) : Int := st.fp
def zd2SelfUnwinderRegNative (reg : Int) : Int := reg

theorem zd2SelfUnwinder_laws :
    (∀ frames fp, zd2SelfUnwinderInit frames fp =
      { frames := frames, fp := fp, rules := [] }) ∧
    (∀ st, zd2SelfUnwinderDeinit st =
      { frames := [], fp := 0, rules := [] }) ∧
    (∀ st rules, zd2SelfUnwinderComputeRules st rules =
      { frames := st.frames, fp := st.fp, rules := rules }) ∧
    (∀ st, (zd2SelfUnwinderComputeRules st st.rules).rules = st.rules) ∧
    (∀ st, (zd2SelfUnwinderComputeRules st []).frames = st.frames) ∧
    (∀ st, (zd2SelfUnwinderComputeRules st []).fp = st.fp) ∧
    (∀ st, zd2SelfUnwinderGetFp st = st.fp) ∧
    (∀ reg, zd2SelfUnwinderRegNative reg = reg) ∧
    zd2SelfUnwinderInit [1, 2] 16 = { frames := [1, 2], fp := 16, rules := [] } ∧
    zd2SelfUnwinderGetFp (zd2SelfUnwinderComputeRules
      (zd2SelfUnwinderInit [1, 2] 16) [7, 8]) = 16 ∧
    zd2SelfUnwinderRegNative 3 = 3 := by
  repeat' apply And.intro
  all_goals first | rfl | (intros; rfl)

structure ZD2UnwindRowM where
  cfa : Int
  columns : List Int
  deriving DecidableEq, Repr

structure ZD2UnwindStateS where
  secData : Bytes
  ehFrameHdr : Bytes
  fdes : List Int
  sectionName : String
  deriving DecidableEq, Repr

def zd2UnwindRow (cfa : Int) (cols : List Int) : ZD2UnwindRowM :=
  { cfa := cfa, columns := cols }

def zd2UnwindInitSection (data : Bytes) (name : String) : ZD2UnwindStateS :=
  { secData := data, ehFrameHdr := [], fdes := [], sectionName := name }

def zd2UnwindInitEhFrameHdr (st : ZD2UnwindStateS) (hdr : Bytes) : ZD2UnwindStateS :=
  { st with ehFrameHdr := hdr }

def zd2UnwindDeinit (_st : ZD2UnwindStateS) : ZD2UnwindStateS :=
  { secData := [], ehFrameHdr := [], fdes := [], sectionName := "" }

def zd2UnwindPrepare (st : ZD2UnwindStateS) (entries : List Int) : ZD2UnwindStateS :=
  { st with fdes := entries }

def zd2UnwindGetFdeLookup : List Int -> Int -> Option Int
  | [], _ => none
  | a :: rest, pc =>
      if a <= pc then
        match rest with
        | [] => some a
        | b :: _ => if b > pc then some a else zd2UnwindGetFdeLookup rest pc
      else zd2UnwindGetFdeLookup rest pc

def zd2UnwindGetFde (st : ZD2UnwindStateS) (pc : Int) : Option Int :=
  zd2UnwindGetFdeLookup st.fdes pc

def zd2UnwindLookupPc (fdes : List Int) (pc : Int) : Option Int :=
  zd2UnwindGetFdeLookup fdes pc

theorem zd2UnwindState_laws :
    (∀ cfa cols, zd2UnwindRow cfa cols = { cfa := cfa, columns := cols }) ∧
    (∀ data name, zd2UnwindInitSection data name =
      { secData := data, ehFrameHdr := [], fdes := [], sectionName := name }) ∧
    (∀ st hdr, zd2UnwindInitEhFrameHdr st hdr =
      { st with ehFrameHdr := hdr }) ∧
    (∀ st, zd2UnwindDeinit st =
      { secData := [], ehFrameHdr := [], fdes := [], sectionName := "" }) ∧
    (∀ st entries, zd2UnwindPrepare st entries = { st with fdes := entries }) ∧
    (∀ st entries, (zd2UnwindPrepare st entries).secData = st.secData ∧
      (zd2UnwindPrepare st entries).ehFrameHdr = st.ehFrameHdr ∧
      (zd2UnwindPrepare st entries).sectionName = st.sectionName) ∧
    (∀ st hdr, (zd2UnwindInitEhFrameHdr st hdr).secData = st.secData ∧
      (zd2UnwindInitEhFrameHdr st hdr).fdes = st.fdes) ∧
    (∀ fdes pc, zd2UnwindLookupPc fdes pc = zd2UnwindGetFde
      { secData := [], ehFrameHdr := [], fdes := fdes, sectionName := "" } pc) ∧
    zd2UnwindLookupPc [] 0 = none ∧
    zd2UnwindLookupPc [100, 200, 300] 150 = some 100 ∧
    zd2UnwindLookupPc [100, 200, 300] 200 = some 200 ∧
    zd2UnwindLookupPc [100, 200, 300] 99 = none ∧
    zd2UnwindLookupPc [100, 200, 300] 300 = some 300 ∧
    zd2UnwindLookupPc [100, 200, 300] 1000 = some 300 ∧
    zd2UnwindLookupPc [50, 10, 30] 20 = some 10 ∧
    (∀ fdes pc, zd2UnwindLookupPc fdes pc =
      zd2UnwindGetFde { secData := [1], ehFrameHdr := [2], fdes := fdes, sectionName := "x" } pc) := by
  repeat' apply And.intro
  all_goals first
    | decide
    | (intros; rfl)
    | (intro st hdr; exact ⟨rfl, rfl⟩)
    | (intro st entries; exact ⟨rfl, rfl, rfl⟩)
    | (intro fdes pc; rfl)

structure ZD2Sym where
  name : String
  address : Int
  size : Int
  deriving DecidableEq, Repr

structure ZD2Unit where
  offset : Int
  length : Int
  version : Int
  addrSize : Int
  headerSize : Int
  deriving DecidableEq, Repr

structure ZD2DwarfState where
  opened : Bool
  version : Int
  units : List ZD2Unit
  symbols : List ZD2Sym
  sections : List Str
  cursor : Int
  deriving DecidableEq, Repr

def zd2DwarfInit : ZD2DwarfState :=
  { opened := false, version := 0, units := [], symbols := [], sections := [], cursor := 0 }

def zd2DwarfDeinit (_st : ZD2DwarfState) : ZD2DwarfState := zd2DwarfInit

def zd2DwarfReset (st : ZD2DwarfState) : ZD2DwarfState :=
  { st with cursor := 0 }

def zd2SectionFind (name : String) : List Str -> Option Str
  | [] => none
  | s :: ss =>
      if startsWithL (S (name ++ ":")) s then some (s.drop ((S name).length + 1))
      else zd2SectionFind name ss

def zd2DwarfSection (st : ZD2DwarfState) (name : String) : Option Str :=
  zd2SectionFind name st.sections

def zd2BestSymAux (addr : Int) : Int -> String -> List ZD2Sym -> Int × String
  | best, name, [] => (best, name)
  | best, name, sym :: rest =>
      if sym.address <= addr && sym.address > best then
        zd2BestSymAux addr sym.address sym.name rest
      else zd2BestSymAux addr best name rest

def zd2DwarfGetSymbolName (st : ZD2DwarfState) (addr : Int) : Option String :=
  let r := zd2BestSymAux addr (-1) "" st.symbols
  if r.1 < 0 then none else some r.2

def zd2DwarfGetLineInfo (entries : List (Int × String × Int × Int)) (addr : Int) :
    Option (String × Int × Int) :=
  match entries with
  | [] => none
  | (a, f, l, c) :: rest =>
      if a >= 0 && a <= addr && (match rest with | [] => true | (a2, _, _, _) :: _ => a2 > addr)
      then some (f, l, c)
      else zd2DwarfGetLineInfo rest addr

def zd2DwarfAddRow (rows : List ZD2UnwindRowM) (cfa : Int) (cols : List Int) :
    List ZD2UnwindRowM :=
  rows ++ [{ cfa := cfa, columns := cols }]

def zd2DwarfPopulateCache (entries : List (Int × String × Int × Int))
    (address : Int) (file : String) (line : Int) : List (Int × String × Int × Int) :=
  entries ++ [(address, file, line, 0)]

def zd2DwarfCompactReg (reg : Int) : Int := reg
def zd2DwarfInvalidDetected (flag : Bool) : Bool := flag

theorem zd2DwarfStateAndSection_laws :
    zd2DwarfInit = { opened := false, version := 0, units := [], symbols := [], sections := [], cursor := 0 } ∧
    (∀ st, zd2DwarfDeinit st = zd2DwarfInit) ∧
    (∀ st, (zd2DwarfReset st).opened = st.opened ∧
      (zd2DwarfReset st).version = st.version ∧
      (zd2DwarfReset st).units = st.units ∧
      (zd2DwarfReset st).symbols = st.symbols ∧
      (zd2DwarfReset st).sections = st.sections ∧
      (zd2DwarfReset st).cursor = 0) ∧
    zd2SectionFind ".debug_info" [] = none ∧
    zd2SectionFind ".debug_info" [S ".debug_info:abc", S ".debug_line:def"] = some (S "abc") ∧
    zd2SectionFind ".debug_line" [S ".debug_info:abc", S ".debug_line:def"] = some (S "def") ∧
    zd2SectionFind ".absent" [S ".debug_info:abc"] = none ∧
    zd2SectionFind ".debug" [S ".debug_info:abc"] = none ∧
    (zd2DwarfSection { zd2DwarfInit with sections := [S ".debug_info:abc"] } ".debug_info")
      = some (S "abc") ∧
    (∀ st addr, zd2DwarfGetSymbolName st addr = none ↔
      (zd2BestSymAux addr (-1) "" st.symbols).1 < 0) ∧
    zd2DwarfGetSymbolName { zd2DwarfInit with symbols := [{ name := "f", address := 100, size := 10 }] } 100
      = some "f" ∧
    zd2DwarfGetSymbolName { zd2DwarfInit with symbols := [{ name := "f", address := 100, size := 10 }] } 99
      = none ∧
    zd2DwarfGetSymbolName { zd2DwarfInit with symbols :=
      [{ name := "f", address := 100, size := 10 }, { name := "g", address := 200, size := 10 }] } 250
      = some "g" ∧
    zd2DwarfGetLineInfo [] 0 = none ∧
    zd2DwarfGetLineInfo [(10, "a.x", 1, 2), (20, "a.x", 3, 4)] 15 = some ("a.x", 1, 2) ∧
    zd2DwarfGetLineInfo [(10, "a.x", 1, 2), (20, "a.x", 3, 4)] 25 = some ("a.x", 3, 4) ∧
    zd2DwarfGetLineInfo [(10, "a.x", 1, 2), (20, "a.x", 3, 4)] 5 = none ∧
    (∀ rows cfa cols, (zd2DwarfAddRow rows cfa cols).length = rows.length + 1) ∧
    (∀ rows cfa cols, (zd2DwarfAddRow rows cfa cols).getLast? =
      some { cfa := cfa, columns := cols }) ∧
    (∀ entries addr file line,
      (zd2DwarfPopulateCache entries addr file line).length = entries.length + 1) ∧
    (∀ entries addr file line,
      (zd2DwarfPopulateCache entries addr file line).getLast? =
        some (addr, file, line, 0)) ∧
    (∀ reg, zd2DwarfCompactReg reg = reg) ∧
    (∀ flag, zd2DwarfInvalidDetected flag = flag) := by
  repeat' apply And.intro
  all_goals first
    | decide
    | rfl
    | (intro st; rfl)
    | (intro st; exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩)
    | (intro st addr
       unfold zd2DwarfGetSymbolName
       by_cases h : (zd2BestSymAux addr (-1) "" st.symbols).1 < 0 <;>
         simp [h])
    | (intro rows cfa cols; simp [zd2DwarfAddRow])
    | (intro rows cfa cols; simp [zd2DwarfAddRow])
    | (intro entries addr file line; simp [zd2DwarfPopulateCache])
    | (intro entries addr file line; simp [zd2DwarfPopulateCache])

structure ZD2ElfState where
  path : String
  valid : Bool
  size : Nat
  symbols : List ZD2Sym
  sections : List Str
  deriving DecidableEq, Repr

def zd2ElfDeinit (st : ZD2ElfState) : ZD2ElfState :=
  { st with valid := false, size := 0, symbols := [], sections := [] }

def zd2ElfSearchSymtab : List ZD2Sym -> Int -> Option String
  | [], _ => none
  | sym :: rest, addr =>
      if sym.address <= addr ∧ addr < sym.address + sym.size then some sym.name
      else zd2ElfSearchSymtab rest addr

def zd2ElfPathsNative : List Str := [S "/usr/lib/debug"]
def zd2ElfPathsNone : List Str := []

structure ZD2InfoState where
  dwarf : ZD2DwarfState
  loaded : Bool
  deriving DecidableEq, Repr

def zd2InfoDeinit (st : ZD2InfoState) : ZD2InfoState :=
  { dwarf := zd2DwarfDeinit st.dwarf, loaded := false }

def zd2ResolveAddr (syms : List ZD2Sym) (addr : Int) : String :=
  let r := zd2BestSymAux addr (-1) "" syms
  if r.1 < 0 then "<unknown>" else r.2

def zd2InfoResolveAddresses (st : ZD2InfoState) (addrs : List Int) : List String :=
  addrs.map (zd2ResolveAddr st.dwarf.symbols)

structure ZD2MachOState where
  path : String
  valid : Bool
  magic : Nat
  size : Nat
  symbols : List ZD2Sym
  deriving DecidableEq, Repr

def zd2MachoDeinit (st : ZD2MachOState) : ZD2MachOState :=
  { st with valid := false, magic := 0, size := 0, symbols := [] }

def zd2MachoEql (a b : ZD2MachOState) : Bool := a.path == b.path

def zd2MachoHash (st : ZD2MachOState) : Nat := zd2FnvText (S st.path)

def zd2MachoGetDwarfForAddress (st : ZD2MachOState) (addr : Int) : Option String :=
  zd2ElfSearchSymtab st.symbols addr

def zd2MachoLookupSymbolName (st : ZD2MachOState) (addr : Int) : Option String :=
  zd2ElfSearchSymtab st.symbols addr

def zd2TestSym : ZD2Sym := { name := "f", address := 100, size := 10 }

theorem zd2ElfInfoAndMacho_laws :
    zd2ElfPathsNative = [S "/usr/lib/debug"] ∧
    zd2ElfPathsNone = [] ∧
    (∀ st : ZD2ElfState, zd2ElfDeinit st =
      { st with valid := false, size := 0, symbols := [], sections := [] }) ∧
    (∀ st : ZD2ElfState, (zd2ElfDeinit st).path = st.path) ∧
    (∀ st : ZD2ElfState, (zd2ElfDeinit st).valid = false) ∧
    zd2ElfSearchSymtab [] 0 = none ∧
    (∀ sym rest addr,
      sym.address <= addr → addr < sym.address + sym.size →
        zd2ElfSearchSymtab (sym :: rest) addr = some sym.name) ∧
    (∀ sym rest addr,
      (¬ (sym.address <= addr ∧ addr < sym.address + sym.size)) →
        zd2ElfSearchSymtab (sym :: rest) addr = zd2ElfSearchSymtab rest addr) ∧
    zd2ElfSearchSymtab [zd2TestSym] 99 = none ∧
    zd2ElfSearchSymtab [zd2TestSym] 100 = some "f" ∧
    zd2ElfSearchSymtab [zd2TestSym] 109 = some "f" ∧
    zd2ElfSearchSymtab [zd2TestSym] 110 = none ∧
    zd2ElfSearchSymtab
      [{ name := "a", address := 100, size := 50 },
       { name := "b", address := 110, size := 5 }] 111 = some "a" ∧
    zd2ElfSearchSymtab
      [{ name := "a", address := 100, size := 10 },
       { name := "b", address := 110, size := 5 }] 111 = some "b" ∧
    (∀ st : ZD2InfoState,
      zd2InfoDeinit st = { dwarf := zd2DwarfDeinit st.dwarf, loaded := false }) ∧
    (∀ st : ZD2InfoState, (zd2InfoDeinit st).loaded = false) ∧
    (∀ st : ZD2InfoState, (zd2InfoDeinit st).dwarf = zd2DwarfInit) ∧
    zd2InfoResolveAddresses { dwarf := zd2DwarfInit, loaded := true } [0, 10] =
      ["<unknown>", "<unknown>"] ∧
    zd2InfoResolveAddresses
        { dwarf := { zd2DwarfInit with symbols := [zd2TestSym] }, loaded := true }
        [99, 100, 105] = ["<unknown>", "f", "f"] ∧
    (∀ st : ZD2MachOState, zd2MachoDeinit st =
      { st with valid := false, magic := 0, size := 0, symbols := [] }) ∧
    (∀ st : ZD2MachOState, (zd2MachoDeinit st).path = st.path) ∧
    (∀ st : ZD2MachOState, (zd2MachoDeinit st).valid = false ∧
      (zd2MachoDeinit st).magic = 0 ∧ (zd2MachoDeinit st).size = 0 ∧
      (zd2MachoDeinit st).symbols = []) ∧
    (∀ a b : ZD2MachOState, zd2MachoEql a b = true ↔ a.path = b.path) ∧
    (∀ st : ZD2MachOState, zd2MachoHash st = zd2FnvText (S st.path)) ∧
    (∀ st addr,
      zd2MachoGetDwarfForAddress st addr = zd2ElfSearchSymtab st.symbols addr ∧
      zd2MachoLookupSymbolName st addr = zd2ElfSearchSymtab st.symbols addr) ∧
    zd2MachoEql { path := "a", valid := true, magic := 1, size := 2, symbols := [] }
      { path := "a", valid := false, magic := 0, size := 0, symbols := [zd2TestSym] } = true ∧
    zd2MachoEql { path := "a", valid := true, magic := 1, size := 2, symbols := [] }
      { path := "b", valid := true, magic := 1, size := 2, symbols := [] } = false ∧
    zd2MachoHash { path := "a", valid := true, magic := 1, size := 2, symbols := [] } =
      zd2FnvText (S "a") ∧
    zd2MachoGetDwarfForAddress
      { path := "a", valid := true, magic := 1, size := 2, symbols := [zd2TestSym] } 100 =
      some "f" := by
  repeat' apply And.intro
  all_goals first
    | decide
    | rfl
    | (intro st; rfl)
    | (intro st; exact ⟨rfl, rfl, rfl, rfl⟩)
    | (intro sym rest addr h1 h2
       have hc : sym.address <= addr ∧ addr < sym.address + sym.size := ⟨h1, h2⟩
       simp [zd2ElfSearchSymtab, hc])
    | (intro sym rest addr hnot
       simp [zd2ElfSearchSymtab, hnot])
    | (intro st; exact ⟨rfl, rfl, rfl⟩)
    | (intro a b; unfold zd2MachoEql; simp [beq_iff_eq])
    | (intro st; rfl)
    | (intro st addr; exact ⟨rfl, rfl⟩)


structure ZD2PdbState where
  path : String
  valid : Bool
  data : Bytes
  pos : Int
  symbols : List ZD2Sym
  files : List String
  deriving DecidableEq, Repr

def zd2PdbGetSymbolName (st : ZD2PdbState) (addr : Int) : Option String :=
  zd2ElfSearchSymtab st.symbols addr

def zd2PdbParseInfoStream (st : ZD2PdbState) (data : Bytes) : ZD2PdbState :=
  { st with data := data, pos := 0 }

def zd2PdbParseDbiStream (st : ZD2PdbState) (data : Bytes) : ZD2PdbState :=
  { st with data := data, pos := 0 }

def zd2PdbParseIpiStream (st : ZD2PdbState) (data : Bytes) : ZD2PdbState :=
  { st with data := data, pos := 0 }

def zd2PdbDeinit (st : ZD2PdbState) : ZD2PdbState :=
  { path := st.path, valid := false, data := [], pos := 0, symbols := [], files := [] }

def zd2PdbModuleDeinit (st : ZD2PdbState) : ZD2PdbState := zd2PdbDeinit st

structure ZD2InlineSite where
  name : String
  file : String
  line : Int
  deriving DecidableEq, Repr

def zd2InlineSiteNext (items : List ZD2InlineSite) (index : Int) :
    Option ZD2InlineSite :=
  if index < 0 then none else items[index.toNat]?

def zd2InlineeSourceLocationNext (items : List ZD2InlineSite) (index : Int) :
    Option (String × Int) :=
  match zd2InlineSiteNext items index with
  | some site => some (site.file, site.line)
  | none => none

def zd2PdbGetInlineSiteLocation (site : ZD2InlineSite) : String × Int × Int :=
  (site.file, site.line, 0)

structure ZD2Annotation where
  offset : Int
  kind : Int
  deriving DecidableEq, Repr

structure ZD2AnnotationIter where
  items : List ZD2Annotation
  index : Nat
  deriving DecidableEq, Repr

def zd2AnnIterEmpty : ZD2AnnotationIter := { items := [], index := 0 }

def zd2AnnIterNext (it : ZD2AnnotationIter) : Option ZD2Annotation :=
  it.items[it.index]?

structure ZD2Range where
  start : Int
  end_ : Int
  deriving DecidableEq, Repr

structure ZD2RangeIter where
  ranges : List ZD2Range
  index : Nat
  deriving DecidableEq, Repr

def zd2RangeContains (r : ZD2Range) (addr : Int) : Bool :=
  decide (r.start <= addr ∧ addr < r.end_)

def zd2RangeIterInit (ranges : List ZD2Range) : ZD2RangeIter :=
  { ranges := ranges, index := 0 }

def zd2RangeIterNext (it : ZD2RangeIter) : Option ZD2Range :=
  it.ranges[it.index]?

def zd2AnnotationRangeContains (start stop addr : Int) : Bool :=
  decide (start <= addr ∧ addr < stop)

theorem zd2PdbAndIterators_laws :
    (∀ st addr, zd2PdbGetSymbolName st addr = zd2ElfSearchSymtab st.symbols addr) ∧
    zd2PdbGetSymbolName { path := "p", valid := true, data := [], pos := 0, symbols := [zd2TestSym], files := [] } 100 = some "f" ∧
    zd2PdbGetSymbolName { path := "p", valid := true, data := [], pos := 0, symbols := [zd2TestSym], files := [] } 200 = none ∧
    (∀ st data,
      zd2PdbParseInfoStream st data = { st with data := data, pos := 0 } ∧
      zd2PdbParseDbiStream st data = { st with data := data, pos := 0 } ∧
      zd2PdbParseIpiStream st data = { st with data := data, pos := 0 } ∧
      zd2PdbParseInfoStream st data = zd2PdbParseDbiStream st data ∧
      zd2PdbParseInfoStream st data = zd2PdbParseIpiStream st data) ∧
    (∀ st data,
      (zd2PdbParseInfoStream st data).data = data ∧
      (zd2PdbParseInfoStream st data).pos = 0 ∧
      (zd2PdbParseInfoStream st data).path = st.path ∧
      (zd2PdbParseInfoStream st data).valid = st.valid ∧
      (zd2PdbParseInfoStream st data).symbols = st.symbols ∧
      (zd2PdbParseInfoStream st data).files = st.files) ∧
    (∀ st, zd2PdbModuleDeinit st = zd2PdbDeinit st) ∧
    (∀ st, (zd2PdbDeinit st).path = st.path ∧ (zd2PdbDeinit st).valid = false ∧
      (zd2PdbDeinit st).data = [] ∧ (zd2PdbDeinit st).pos = 0 ∧
      (zd2PdbDeinit st).symbols = [] ∧ (zd2PdbDeinit st).files = []) ∧
    (∀ site, zd2PdbGetInlineSiteLocation site = (site.file, site.line, 0)) ∧
    zd2PdbGetInlineSiteLocation { name := "g", file := "a.x", line := 12 } =
      ("a.x", 12, 0) ∧
    zd2AnnIterEmpty = { items := [], index := 0 } ∧
    zd2AnnIterNext zd2AnnIterEmpty = none ∧
    zd2AnnIterNext { items := [{ offset := 1, kind := 2 }], index := 1 } = none ∧
    zd2AnnIterNext { items := [{ offset := 1, kind := 2 }, { offset := 3, kind := 4 }], index := 1 } = some { offset := 3, kind := 4 } ∧
    (∀ r : ZD2Range, ∀ addr : Int,
      zd2RangeContains r addr = true ↔ r.start <= addr ∧ addr < r.end_) ∧
    zd2RangeContains { start := 10, end_ := 20 } 10 = true ∧
    zd2RangeContains { start := 10, end_ := 20 } 19 = true ∧
    zd2RangeContains { start := 10, end_ := 20 } 20 = false ∧
    zd2RangeContains { start := 10, end_ := 20 } 9 = false ∧
    (∀ ranges, zd2RangeIterInit ranges = { ranges := ranges, index := 0 }) ∧
    (∀ it : ZD2RangeIter, it.index >= it.ranges.length ->
      zd2RangeIterNext it = none) ∧
    zd2RangeIterNext (zd2RangeIterInit [{ start := 1, end_ := 2 }]) =
      some { start := 1, end_ := 2 } ∧
    zd2RangeIterNext
        { ranges := [{ start := 1, end_ := 2 }], index := 1 } = none ∧
    (∀ start stop addr : Int,
      zd2AnnotationRangeContains start stop addr =
        decide (addr >= start ∧ addr < stop)) ∧
    zd2AnnotationRangeContains 0 10 5 = true ∧
    zd2AnnotationRangeContains 0 10 10 = false ∧
    zd2AnnotationRangeContains 0 10 (-1) = false ∧
    (∀ items index, index < 0 -> zd2InlineSiteNext items index = none) ∧
    (∀ items index, zd2InlineSiteNext items index =
      if index < 0 then none else items[index.toNat]?) ∧
    zd2InlineSiteNext [] 0 = none ∧
    zd2InlineSiteNext [{ name := "a", file := "f", line := 1 }] (-1) = none ∧
    zd2InlineSiteNext [{ name := "a", file := "f", line := 1 }] 0 =
      some { name := "a", file := "f", line := 1 } ∧
    zd2InlineSiteNext [{ name := "a", file := "f", line := 1 }] 1 = none ∧
    zd2InlineeSourceLocationNext
        [{ name := "a", file := "f", line := 7 }] 0 = some ("f", 7) ∧
    zd2InlineeSourceLocationNext [] 0 = none ∧
    zd2InlineeSourceLocationNext [{ name := "a", file := "f", line := 7 }] (-1) = none ∧
    (∀ items index,
      zd2InlineeSourceLocationNext items index =
        match zd2InlineSiteNext items index with
        | some site => some (site.file, site.line)
        | none => none) := by
  repeat' apply And.intro
  all_goals first
    | decide
    | rfl
    | (intro st addr; rfl)
    | (intro st data; exact ⟨rfl, rfl, rfl, rfl, rfl⟩)
    | (intro st data; exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩)
    | (intro st; rfl)
    | (intro st; exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩)
    | (intro site; rfl)
    | (intro r addr; unfold zd2RangeContains; simp)
    | (intro ranges; rfl)
    | (intro it h; unfold zd2RangeIterNext; simp; omega)
    | (intro start stop addr; rfl)
    | (intro items index h; unfold zd2InlineSiteNext; simp [h])
    | (intro items index; rfl)
    | (intro items index; rfl)

structure ZD2CpuContext where
  registers : List Int
  pointerSize : Int
  deriving DecidableEq, Repr

def zd2CpuMake (regs : List Int) (pointerSize : Int) : ZD2CpuContext :=
  { registers := regs, pointerSize := pointerSize }

def zd2CpuFromPosixSignalContext (regs : List Int) : ZD2CpuContext :=
  { registers := regs, pointerSize := 8 }

def zd2CpuFromWindowsContext (regs : List Int) : ZD2CpuContext :=
  { registers := regs, pointerSize := 8 }

def zd2CpuCurrent : ZD2CpuContext := { registers := [], pointerSize := 8 }

def zd2CpuDwarfRegisterBytes (pointerSize : Int) : Int := pointerSize

def zd2DwarfRegNumJ (arch which : String) : Int :=
  if arch = "x86_64" then
    if which = "sp" then 7 else if which = "ip" then 16 else 6
  else if arch = "aarch64" then
    if which = "sp" then 31 else if which = "ip" then 32 else 29
  else 0

def zd2DwarfFpRegNumJ : Int := zd2DwarfRegNumJ "x86_64" "fp"
def zd2DwarfIpRegNumJ : Int := zd2DwarfRegNumJ "x86_64" "ip"
def zd2DwarfSpRegNumJ : Int := zd2DwarfRegNumJ "x86_64" "sp"

theorem zd2CpuContext_laws :
    (∀ regs ps, zd2CpuMake regs ps =
      { registers := regs, pointerSize := ps }) ∧
    (∀ regs, zd2CpuFromPosixSignalContext regs =
      { registers := regs, pointerSize := 8 }) ∧
    (∀ regs, zd2CpuFromWindowsContext regs =
      { registers := regs, pointerSize := 8 }) ∧
    (∀ regs, zd2CpuFromPosixSignalContext regs =
      zd2CpuFromWindowsContext regs) ∧
    zd2CpuCurrent = { registers := [], pointerSize := 8 } ∧
    zd2CpuCurrent.registers = [] ∧
    zd2CpuCurrent.pointerSize = 8 ∧
    (∀ ps, zd2CpuDwarfRegisterBytes ps = ps) ∧
    zd2CpuDwarfRegisterBytes 8 = 8 ∧
    zd2CpuDwarfRegisterBytes 4 = 4 ∧
    zd2DwarfFpRegNumJ = 6 ∧
    zd2DwarfIpRegNumJ = 16 ∧
    zd2DwarfSpRegNumJ = 7 ∧
    zd2DwarfRegNumJ "x86_64" "fp" = 6 ∧
    zd2DwarfRegNumJ "x86_64" "ip" = 16 ∧
    zd2DwarfRegNumJ "x86_64" "sp" = 7 ∧
    zd2DwarfRegNumJ "x86_64" "other" = 6 ∧
    zd2DwarfRegNumJ "aarch64" "fp" = 29 ∧
    zd2DwarfRegNumJ "aarch64" "ip" = 32 ∧
    zd2DwarfRegNumJ "aarch64" "sp" = 31 ∧
    zd2DwarfRegNumJ "aarch64" "other" = 29 ∧
    zd2DwarfRegNumJ "riscv64" "fp" = 0 ∧
    zd2CpuMake [1, 2, 3] 8 = { registers := [1, 2, 3], pointerSize := 8 } ∧
    zd2CpuFromPosixSignalContext [4] = { registers := [4], pointerSize := 8 } := by
  repeat' apply And.intro
  all_goals first
    | decide
    | rfl
    | (intros; rfl)


/-! ## zigplatapi.x - ASCII case, path/NT, signal sets, COFF alignment, guards -/

def platAsciiUpperChar (c : Nat) : Nat :=
  if 97 <= c ∧ c <= 122 then c - 32 else c

def platAsciiLowerChar (c : Nat) : Nat :=
  if 65 <= c ∧ c <= 90 then c + 32 else c

def platAsciiUpper : Str -> Str
  | [] => []
  | c :: cs => platAsciiUpperChar c :: platAsciiUpper cs

def platAsciiLower : Str -> Str
  | [] => []
  | c :: cs => platAsciiLowerChar c :: platAsciiLower cs

def platEqlIgnoreCase (a b : Str) : Bool := platAsciiLower a == platAsciiLower b

theorem platAsciiCase_laws :
    (∀ xs : Str, (platAsciiUpper xs).length = xs.length) ∧
    (∀ xs : Str, (platAsciiLower xs).length = xs.length) ∧
    (∀ xs : Str, platAsciiUpper (platAsciiUpper xs) = platAsciiUpper xs) ∧
    (∀ xs : Str, platAsciiLower (platAsciiLower xs) = platAsciiLower xs) ∧
    (∀ xs : Str, platAsciiLower (platAsciiUpper xs) = platAsciiLower xs) ∧
    (∀ xs : Str, platAsciiUpper (platAsciiLower xs) = platAsciiUpper xs) ∧
    (∀ c : Nat, c < 65 -> platAsciiUpperChar c = c ∧ platAsciiLowerChar c = c) ∧
    (∀ c : Nat, 122 < c -> platAsciiUpperChar c = c ∧ platAsciiLowerChar c = c) ∧
    (∀ xs : Str, platEqlIgnoreCase xs xs = true) ∧
    (∀ a b : Str, platEqlIgnoreCase a b = platEqlIgnoreCase b a) ∧
    platAsciiUpper (S "aBcZ") = S "ABCZ" ∧
    platAsciiLower (S "aBcZ") = S "abcz" ∧
    platEqlIgnoreCase (S "AbC") (S "aBc") = true ∧
    platEqlIgnoreCase (S "AbC") (S "aBd") = false ∧
    platAsciiUpper (S "a1z!") = S "A1Z!" ∧
    platAsciiLower (S "A1Z!") = S "a1z!" := by
  have upHi : ∀ c : Nat, 97 ≤ c ∧ c ≤ 122 -> platAsciiUpperChar c = c - 32 := by
    intro c h; unfold platAsciiUpperChar; rw [ite_eq_left h]
  have upLo : ∀ c : Nat, ¬ (97 ≤ c ∧ c ≤ 122) -> platAsciiUpperChar c = c := by
    intro c h; unfold platAsciiUpperChar; rw [ite_eq_right h]
  have loHi : ∀ c : Nat, 65 ≤ c ∧ c ≤ 90 -> platAsciiLowerChar c = c + 32 := by
    intro c h; unfold platAsciiLowerChar; rw [ite_eq_left h]
  have loLo : ∀ c : Nat, ¬ (65 ≤ c ∧ c ≤ 90) -> platAsciiLowerChar c = c := by
    intro c h; unfold platAsciiLowerChar; rw [ite_eq_right h]
  have hup : ∀ c : Nat, platAsciiUpperChar (platAsciiUpperChar c) = platAsciiUpperChar c := by
    intro c
    by_cases h : 97 ≤ c ∧ c ≤ 122
    · have hn : ¬ (97 ≤ c - 32 ∧ c - 32 ≤ 122) := by omega
      rw [upHi c h, upLo (c - 32) hn]
    · simp [upLo c h]
  have hlo : ∀ c : Nat, platAsciiLowerChar (platAsciiLowerChar c) = platAsciiLowerChar c := by
    intro c
    by_cases h : 65 ≤ c ∧ c ≤ 90
    · have hn : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
      rw [loHi c h, loLo (c + 32) hn]
    · simp [loLo c h]
  have hlu : ∀ c : Nat, platAsciiLowerChar (platAsciiUpperChar c) = platAsciiLowerChar c := by
    intro c
    by_cases h : 97 ≤ c ∧ c ≤ 122
    · have h2 : 65 ≤ c - 32 ∧ c - 32 ≤ 90 := by omega
      have h3 : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
      rw [upHi c h, loHi (c - 32) h2, loLo c h3]
      omega
    · rw [upLo c h]
  have hul : ∀ c : Nat, platAsciiUpperChar (platAsciiLowerChar c) = platAsciiUpperChar c := by
    intro c
    by_cases h : 65 ≤ c ∧ c ≤ 90
    · have h2 : 97 ≤ c + 32 ∧ c + 32 ≤ 122 := by omega
      have h3 : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
      rw [loHi c h, upHi (c + 32) h2, upLo c h3]
      omega
    · rw [loLo c h]
  have mapUp : ∀ xs : Str, platAsciiUpper xs = xs.map platAsciiUpperChar := by
    intro xs; induction xs with
    | nil => rfl
    | cons c cs ih => simp [platAsciiUpper, ih]
  have mapLo : ∀ xs : Str, platAsciiLower xs = xs.map platAsciiLowerChar := by
    intro xs; induction xs with
    | nil => rfl
    | cons c cs ih => simp [platAsciiLower, ih]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro xs; rw [mapUp]; simp
  · intro xs; rw [mapLo]; simp
  · intro xs
    rw [mapUp, mapUp, List.map_map]
    apply List.map_congr_left
    intro c _
    exact hup c
  · intro xs
    rw [mapLo, mapLo, List.map_map]
    apply List.map_congr_left
    intro c _
    exact hlo c
  · intro xs
    rw [mapUp, mapLo, List.map_map, mapLo]
    apply List.map_congr_left
    intro c _
    exact hlu c
  · intro xs
    rw [mapLo, mapUp, List.map_map, mapUp]
    apply List.map_congr_left
    intro c _
    exact hul c
  · intro c hc
    have h1 : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
    have h2 : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
    exact ⟨upLo c h1, loLo c h2⟩
  · intro c hc
    have h1 : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
    have h2 : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
    exact ⟨upLo c h1, loLo c h2⟩
  · intro xs; unfold platEqlIgnoreCase; simp
  · intro a b
    unfold platEqlIgnoreCase
    by_cases h : platAsciiLower a = platAsciiLower b
    · rw [h]
    · have h' : platAsciiLower b ≠ platAsciiLower a := fun hh => h hh.symm
      have hb : (platAsciiLower a == platAsciiLower b) = false := by
        cases hh : (platAsciiLower a == platAsciiLower b) with
        | false => rfl
        | true => exact absurd (beq_iff_eq.mp hh) h
      have hb' : (platAsciiLower b == platAsciiLower a) = false := by
        cases hh : (platAsciiLower b == platAsciiLower a) with
        | false => rfl
        | true => exact absurd (beq_iff_eq.mp hh) h'
      rw [hb, hb']

def platToPosixChar (c : Nat) : Nat := if c = 92 then 47 else c

def platToPosixPath : Str -> Str
  | [] => []
  | c :: cs => platToPosixChar c :: platToPosixPath cs

def platStartsWith (pre s : Str) : Bool := startsWithL pre s

def platHasCommonNtPrefix (path : Str) : Bool :=
  platStartsWith (S "\\??\\") path ||
  platStartsWith (S "\\Device\\") path ||
  platStartsWith (S "\\SystemRoot\\") path

theorem platPathAndNt_laws :
    (∀ path : Str, (platToPosixPath path).length = path.length) ∧
    (∀ path : Str, 92 ∉ platToPosixPath path) ∧
    (∀ path : Str, platToPosixPath (platToPosixPath path) = platToPosixPath path) ∧
    (∀ path : Str, 92 ∉ path -> platToPosixPath path = path) ∧
    (∀ c : Nat, c = 92 -> platToPosixChar c = 47) ∧
    (∀ c : Nat, c ≠ 92 -> platToPosixChar c = c) ∧
    platToPosixPath (S "C:\\a\\b") = S "C:/a/b" ∧
    platToPosixPath (S "a/b") = S "a/b" ∧
    platToPosixPath [] = [] ∧
    (∀ path : Str, platHasCommonNtPrefix path = true ↔
      platStartsWith (S "\\??\\") path = true ∨
      platStartsWith (S "\\Device\\") path = true ∨
      platStartsWith (S "\\SystemRoot\\") path = true) ∧
    platHasCommonNtPrefix (S "\\??\\C:\\x") = true ∧
    platHasCommonNtPrefix (S "\\Device\\Harddisk0") = true ∧
    platHasCommonNtPrefix (S "\\SystemRoot\\x") = true ∧
    platHasCommonNtPrefix (S "C:\\x") = false ∧
    platHasCommonNtPrefix (S "\\foo") = false ∧
    platHasCommonNtPrefix [] = false ∧
    (∀ path : Str, platHasCommonNtPrefix path = false ->
      ¬ platStartsWith (S "\\??\\") path = true ∧
      ¬ platStartsWith (S "\\Device\\") path = true ∧
      ¬ platStartsWith (S "\\SystemRoot\\") path = true) := by
  have hmap : ∀ xs : Str, platToPosixPath xs = xs.map platToPosixChar := by
    intro xs; induction xs with
    | nil => rfl
    | cons c cs ih => simp [platToPosixPath, ih]
  have hcharIdem : ∀ c : Nat, platToPosixChar (platToPosixChar c) = platToPosixChar c := by
    intro c; unfold platToPosixChar; by_cases h : c = 92 <;> simp [h]
  have hidNo : ∀ xs : Str, 92 ∉ xs -> platToPosixPath xs = xs := by
    intro xs
    induction xs with
    | nil => intro _; rfl
    | cons c cs ih =>
        intro h
        have hc : c ≠ 92 := by intro he; apply h; simp [he]
        have hcs : 92 ∉ cs := by intro hm; apply h; simp [hm]
        simp [platToPosixPath, platToPosixChar, hc, ih hcs]
  have hno : ∀ xs : Str, 92 ∉ platToPosixPath xs := by
    intro xs
    induction xs with
    | nil => simp [platToPosixPath]
    | cons c cs ih =>
        intro h
        simp [platToPosixPath] at h
        rcases h with hc | hcs
        · unfold platToPosixChar at hc
          by_cases h92 : c = 92
          · subst c; simp at hc
          · simp [h92] at hc
            exact absurd hc.symm h92
        · exact ih hcs
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide, ?_, by decide,
    by decide, by decide, by decide, by decide, by decide, ?_⟩
  · intro path; rw [hmap]; simp
  · intro path; exact hno path
  · intro path
    rw [hmap, hmap, List.map_map]
    apply List.map_congr_left
    intro c _
    exact hcharIdem c
  · intro path hno92; exact hidNo path hno92
  · intro c hc; simp [platToPosixChar, hc]
  · intro c hc; simp [platToPosixChar, hc]
  · intro path; unfold platHasCommonNtPrefix
    simp [Bool.or_eq_true, or_assoc]
  · intro path hfalse
    unfold platHasCommonNtPrefix at hfalse
    have hnot : ¬ (platStartsWith (S "\\??\\") path = true ∨
        platStartsWith (S "\\Device\\") path = true ∨
        platStartsWith (S "\\SystemRoot\\") path = true) := by
      intro hor
      rcases hor with h | h | h
      · simp [h] at hfalse
      · simp [h] at hfalse
      · simp [h] at hfalse
    exact ⟨fun h => hnot (Or.inl h), fun h => hnot (Or.inr (Or.inl h)),
      fun h => hnot (Or.inr (Or.inr h))⟩



def platSigEmptyJ : Nat := 0
def platSigFillJ : Nat := 18446744073709551615

def platSigAddSetJ (set sig : Nat) : Nat :=
  if sig = 0 ∨ 64 < sig then set else set ||| (1 <<< (sig - 1))

def platSigDelSetJ (set sig : Nat) : Nat :=
  if sig = 0 ∨ 64 < sig then set
  else set &&& (platSigFillJ - (1 <<< (sig - 1)))

def platSigIsMemberJ (set sig : Nat) : Bool :=
  if sig = 0 ∨ 64 < sig then false
  else decide ((set &&& (1 <<< (sig - 1))) ≠ 0)

def platCoffAlignToBytesJ (alignCode : Nat) : Nat :=
  if alignCode = 0 then 0 else 1 <<< (alignCode - 1)

def platCoffAlignFromBytesAux : Nat -> Nat -> Nat -> Nat
  | 0, _, bits => bits + 1
  | fuel + 1, value, bits =>
      if value % 2 = 0 then
        platCoffAlignFromBytesAux fuel (value / 2) (bits + 1)
      else bits + 1

def platCoffAlignFromBytesJ (n : Nat) : Nat :=
  if n ≤ 1 then 1 else platCoffAlignFromBytesAux (n + 1) n 0

def platCoffAlignAlignmentJ (alignCode : Nat) : Nat :=
  platCoffAlignToBytesJ alignCode

theorem platSignalSetAndCoff_laws :
    platSigEmptyJ = 0 ∧
    platSigFillJ = 18446744073709551615 ∧
    (∀ set : Nat,
      platSigAddSetJ set 0 = set ∧ platSigDelSetJ set 0 = set ∧
      platSigIsMemberJ set 0 = false) ∧
    (∀ set : Nat,
      platSigAddSetJ set 65 = set ∧ platSigDelSetJ set 65 = set ∧
      platSigIsMemberJ set 65 = false) ∧
    (∀ set sig : Nat, sig = 0 ∨ 64 < sig ->
      platSigAddSetJ set sig = set ∧ platSigDelSetJ set sig = set ∧
      platSigIsMemberJ set sig = false) ∧
    platSigIsMemberJ platSigEmptyJ 1 = false ∧
    platSigIsMemberJ platSigEmptyJ 32 = false ∧
    platSigIsMemberJ platSigFillJ 1 = true ∧
    platSigIsMemberJ platSigFillJ 32 = true ∧
    platSigIsMemberJ platSigFillJ 64 = true ∧
    platSigAddSetJ 0 1 = 1 ∧
    platSigAddSetJ 0 2 = 2 ∧
    platSigAddSetJ 0 3 = 4 ∧
    platSigAddSetJ 0 64 = 9223372036854775808 ∧
    platSigAddSetJ 5 1 = 5 ∧
    platSigAddSetJ 5 2 = 7 ∧
    platSigIsMemberJ 4 3 = true ∧
    platSigIsMemberJ 7 2 = true ∧
    platSigIsMemberJ 7 4 = false ∧
    platSigDelSetJ 7 2 = 5 ∧
    platSigDelSetJ 4 3 = 0 ∧
    platSigDelSetJ 5 2 = 5 ∧
    platCoffAlignToBytesJ 0 = 0 ∧
    platCoffAlignToBytesJ 1 = 1 ∧
    platCoffAlignToBytesJ 2 = 2 ∧
    platCoffAlignToBytesJ 3 = 4 ∧
    platCoffAlignToBytesJ 4 = 8 ∧
    platCoffAlignToBytesJ 5 = 16 ∧
    platCoffAlignToBytesJ 10 = 512 ∧
    platCoffAlignFromBytesJ 0 = 1 ∧
    platCoffAlignFromBytesJ 1 = 1 ∧
    platCoffAlignFromBytesJ 2 = 2 ∧
    platCoffAlignFromBytesJ 3 = 1 ∧
    platCoffAlignFromBytesJ 4 = 3 ∧
    platCoffAlignFromBytesJ 6 = 2 ∧
    platCoffAlignFromBytesJ 8 = 4 ∧
    platCoffAlignFromBytesJ 16 = 5 ∧
    platCoffAlignFromBytesJ 32 = 6 ∧
    platCoffAlignFromBytesJ (platCoffAlignToBytesJ 1) = 1 ∧
    platCoffAlignFromBytesJ (platCoffAlignToBytesJ 2) = 2 ∧
    platCoffAlignFromBytesJ (platCoffAlignToBytesJ 3) = 3 ∧
    platCoffAlignFromBytesJ (platCoffAlignToBytesJ 4) = 4 ∧
    platCoffAlignFromBytesJ (platCoffAlignToBytesJ 5) = 5 ∧
    platCoffAlignFromBytesJ (platCoffAlignToBytesJ 8) = 8 ∧
    (∀ code : Nat, platCoffAlignAlignmentJ code = platCoffAlignToBytesJ code) ∧
    (∀ n : Nat, 1 ≤ platCoffAlignFromBytesJ n) := by
  have haux : ∀ (fuel value bits : Nat), 1 ≤ platCoffAlignFromBytesAux fuel value bits := by
    intro fuel
    induction fuel with
    | zero => intro value bits; simp [platCoffAlignFromBytesAux]
    | succ f ih =>
        intro value bits
        unfold platCoffAlignFromBytesAux
        by_cases h : value % 2 = 0
        · rw [ite_eq_left h]; exact ih (value / 2) (bits + 1)
        · rw [ite_eq_right h]; omega
  repeat' apply And.intro
  all_goals first
    | (intro set sig h; simp [platSigAddSetJ, platSigDelSetJ, platSigIsMemberJ, h])
    | (intro code; rfl)
    | (intro n
       unfold platCoffAlignFromBytesJ
       by_cases h : n ≤ 1
       · rw [ite_eq_left h]; omega
       · rw [ite_eq_right h]; exact haux (n + 1) n 0)
    | (intro set; simp [platSigAddSetJ, platSigDelSetJ, platSigIsMemberJ])
    | decide

structure PlatOsStat where
  atime : Int
  mtime : Int
  ctime : Int
  deriving DecidableEq, Repr

structure PlatOsDirent where
  name : String
  reclen : Int
  deriving DecidableEq, Repr

def platStatAtime (st : PlatOsStat) : Int := st.atime
def platStatMtime (st : PlatOsStat) : Int := st.mtime
def platStatCtime (st : PlatOsStat) : Int := st.ctime
def platDirentReclen (d : PlatOsDirent) : Int := d.reclen

def platCurrentProcess : Int := -1
def platCurrentThread : Int := -2
def platClockGetResNs : Int := 1
def platSigRtMin : Int := 32
def platSigRtMax : Int := 64

theorem platStatAndMisc_laws :
    (∀ st : PlatOsStat, platStatAtime st = st.atime ∧
      platStatMtime st = st.mtime ∧ platStatCtime st = st.ctime) ∧
    (∀ d : PlatOsDirent, platDirentReclen d = d.reclen) ∧
    platStatAtime { atime := 1, mtime := 2, ctime := 3 } = 1 ∧
    platStatMtime { atime := 1, mtime := 2, ctime := 3 } = 2 ∧
    platStatCtime { atime := 1, mtime := 2, ctime := 3 } = 3 ∧
    platDirentReclen { name := "x", reclen := 24 } = 24 ∧
    platCurrentProcess = -1 ∧
    platCurrentThread = -2 ∧
    platClockGetResNs = 1 ∧
    platSigRtMin = 32 ∧
    platSigRtMax = 64 ∧
    platSigRtMin ≤ platSigRtMax := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  · intro st; exact ⟨rfl, rfl, rfl⟩
  · intro d; rfl

structure PlatErr where
  kind : String
  message : String
  deriving DecidableEq, Repr

inductive PlatRes (α : Type) where
  | ok (v : α)
  | err (e : PlatErr)
  deriving DecidableEq, Repr

def platGetRandomNegErr : PlatErr :=
  { kind := "invalid_input", message := "zigplatapi.getrandom: negative length" }

def platNanosleepNegErr : PlatErr :=
  { kind := "invalid_input", message := "zigplatapi.nanosleep: negative duration" }

def platGetrandomModel (count : Int) (rt : Int -> PlatRes Bytes) : PlatRes Bytes :=
  if count < 0 then PlatRes.err platGetRandomNegErr else rt count

def platNanosleepModel (ns : Int) (rt : Int -> PlatRes Unit) : PlatRes Unit :=
  if ns < 0 then PlatRes.err platNanosleepNegErr else rt ns

def platGetrandomOk (data : Bytes) : PlatRes Bytes := PlatRes.ok data
def platNanosleepOk : PlatRes Unit := PlatRes.ok ()

theorem platGuardErrors_laws :
    platGetRandomNegErr.kind = "invalid_input" ∧
    platGetRandomNegErr.message = "zigplatapi.getrandom: negative length" ∧
    platNanosleepNegErr.kind = "invalid_input" ∧
    platNanosleepNegErr.message = "zigplatapi.nanosleep: negative duration" ∧
    (∀ (count : Int) (rt : Int -> PlatRes Bytes),
      count < 0 -> platGetrandomModel count rt = PlatRes.err platGetRandomNegErr) ∧
    (∀ (count : Int) (rt : Int -> PlatRes Bytes),
      0 ≤ count -> platGetrandomModel count rt = rt count) ∧
    (∀ (ns : Int) (rt : Int -> PlatRes Unit),
      ns < 0 -> platNanosleepModel ns rt = PlatRes.err platNanosleepNegErr) ∧
    (∀ (ns : Int) (rt : Int -> PlatRes Unit),
      0 ≤ ns -> platNanosleepModel ns rt = rt ns) ∧
    platGetrandomModel (-1) (fun _ => platGetrandomOk []) =
      PlatRes.err platGetRandomNegErr ∧
    platGetrandomModel (-100) (fun _ => platGetrandomOk []) =
      PlatRes.err platGetRandomNegErr ∧
    platGetrandomModel 0 (fun _ => platGetrandomOk []) = PlatRes.ok [] ∧
    platGetrandomModel 8 (fun _ => platGetrandomOk [1, 2]) = PlatRes.ok [1, 2] ∧
    platNanosleepModel (-1) (fun _ => platNanosleepOk) =
      PlatRes.err platNanosleepNegErr ∧
    platNanosleepModel 0 (fun _ => platNanosleepOk) = PlatRes.ok () ∧
    platNanosleepModel 100 (fun _ => platNanosleepOk) = PlatRes.ok () ∧
    (∀ (count : Int), count < 0 ->
      platGetrandomModel count (fun _ => platGetrandomOk []) =
        PlatRes.err platGetRandomNegErr) := by
  refine ⟨by decide, by decide, by decide, by decide, ?_, ?_, ?_, ?_, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, ?_⟩
  · intro count rt h
    unfold platGetrandomModel
    rw [ite_eq_left h]
  · intro count rt h
    unfold platGetrandomModel
    have hn : ¬ count < 0 := by omega
    rw [ite_eq_right hn]
  · intro ns rt h
    unfold platNanosleepModel
    rw [ite_eq_left h]
  · intro ns rt h
    unfold platNanosleepModel
    have hn : ¬ ns < 0 := by omega
    rw [ite_eq_right hn]
  · intro count h
    unfold platGetrandomModel
    rw [ite_eq_left h]


/-! ## zigiostub.x - random/async/concurrent/fail_result delegation -/

structure ZigIoErrM where
  kind : String
  message : String
  deriving DecidableEq, Repr

inductive ZigIoResM (α : Type) where
  | ok (v : α)
  | err (e : ZigIoErrM)
  deriving DecidableEq, Repr

def zgiErrorM (name : String) : ZigIoErrM :=
  { kind := "unsupported", message := "std.Io backend: " ++ name }

def zgiFailResultM (name : String) : ZigIoResM Unit :=
  ZigIoResM.err (zgiErrorM name)

def zgiRandomM (randomBytes : Int -> ZigIoResM Bytes) (count : Int) :
    ZigIoResM Bytes :=
  randomBytes count

def zgiAsyncM {γ : Type} (spawn : γ -> ZigIoResM Nat) (action : γ) :
    ZigIoResM Nat :=
  spawn action

def zgiConcurrentM {γ : Type} (spawn : γ -> ZigIoResM Nat) (action : γ) :
    ZigIoResM Nat :=
  spawn action

def zgiFailingAliasM : ZigIoResM Unit := zgiFailResultM "failing"

def zgiSpawnOk (handle : Nat) : ZigIoResM Nat := ZigIoResM.ok handle
def zgiSpawnErr : ZigIoResM Nat := ZigIoResM.err { kind := "io", message := "spawn failed" }
def zgiRandomOk (data : Bytes) : ZigIoResM Bytes := ZigIoResM.ok data
def zgiRandomErr : ZigIoResM Bytes :=
  ZigIoResM.err { kind := "io", message := "random failed" }

theorem zigIoStubDelegation_laws :
    zgiErrorM "failing" = { kind := "unsupported", message := "std.Io backend: failing" } ∧
    zgiErrorM "async" = { kind := "unsupported", message := "std.Io backend: async" } ∧
    zgiFailingAliasM = zgiFailResultM "failing" ∧
    zgiFailResultM "failing" =
      ZigIoResM.err { kind := "unsupported", message := "std.Io backend: failing" } ∧
    (∀ name : String,
      zgiFailResultM name = ZigIoResM.err (zgiErrorM name)) ∧
    (∀ name : String, ∃ e, zgiFailResultM name = ZigIoResM.err e) ∧
    (∀ name : String, ∀ v, zgiFailResultM name ≠ ZigIoResM.ok v) ∧
    (∀ (rt : Int -> ZigIoResM Bytes) (count : Int),
      zgiRandomM rt count = rt count) ∧
    zgiRandomM (fun _ => zgiRandomOk [1, 2, 3]) 3 = ZigIoResM.ok [1, 2, 3] ∧
    zgiRandomM (fun _ => zgiRandomErr) 16 = zgiRandomErr ∧
    (∀ (rt : Int -> ZigIoResM Bytes) (count : Int),
      zgiRandomM rt count = zgiRandomOk [9] -> rt count = ZigIoResM.ok [9]) ∧
    (∀ (spawn : Unit -> ZigIoResM Nat) (action : Unit),
      zgiAsyncM spawn action = spawn action ∧
      zgiConcurrentM spawn action = spawn action ∧
      zgiAsyncM spawn action = zgiConcurrentM spawn action) ∧
    zgiAsyncM (fun _ => zgiSpawnOk 7) () = ZigIoResM.ok 7 ∧
    zgiConcurrentM (fun _ => zgiSpawnOk 7) () = ZigIoResM.ok 7 ∧
    zgiAsyncM (fun _ => zgiSpawnErr) () = zgiSpawnErr ∧
    zgiConcurrentM (fun _ => zgiSpawnErr) () = zgiSpawnErr ∧
    (∀ (spawn : Unit -> ZigIoResM Nat),
      zgiAsyncM spawn () = zgiSpawnErr -> spawn () = zgiSpawnErr) := by
  repeat' apply And.intro
  all_goals first
    | decide
    | (intro name; rfl)
    | (intro name; exact ⟨zgiErrorM name, rfl⟩)
    | (intro name v; unfold zgiFailResultM; simp)
    | (intro rt count; rfl)
    | (intro rt count h; simpa [zgiRandomM, zgiRandomOk] using h)
    | (intro spawn action; exact ⟨rfl, rfl, rfl⟩)
    | (intro spawn h; simpa [zgiAsyncM] using h)


/-! ## ziglinuxapi.x - inotify name scan, SQE link-next, SQE prep/wrappers -/

def zlgTakeUntilZero : List Nat -> List Nat
  | [] => []
  | 0 :: _ => []
  | x :: xs => x :: zlgTakeUntilZero xs

def zlgInotifyName (data : Bytes) (offset : Nat) : Str :=
  zlgTakeUntilZero (data.drop offset)

theorem zigLinuxInotifyName_laws :
    (∀ xs : List Nat,
      (zlgTakeUntilZero xs).length ≤ xs.length ∧
      xs.take (zlgTakeUntilZero xs).length = zlgTakeUntilZero xs ∧
      (∀ x ∈ zlgTakeUntilZero xs, x ≠ 0) ∧
      (0 ∉ xs -> zlgTakeUntilZero xs = xs)) ∧
    zlgInotifyName [] 0 = [] ∧
    zlgInotifyName [97, 98, 0, 99] 0 = [97, 98] ∧
    zlgInotifyName [97, 98, 0, 99] 1 = [98] ∧
    zlgInotifyName [97, 98, 0, 99] 3 = [99] ∧
    zlgInotifyName [97, 98, 0, 99] 5 = [] ∧
    zlgInotifyName [0, 97] 0 = [] ∧
    zlgInotifyName [97, 98] 0 = [97, 98] ∧
    zlgInotifyName (List.replicate 16 1 ++ [97, 98, 0, 99]) 16 = [97, 98] ∧
    (∀ (data : Bytes) (offset : Nat),
      (zlgInotifyName data offset).length ≤ (data.drop offset).length ∧
      (∀ x ∈ zlgInotifyName data offset, x ≠ 0) ∧
      (data.drop offset).take (zlgInotifyName data offset).length =
        zlgInotifyName data offset) ∧
    (∀ (data : Bytes) (offset : Nat),
      offset ≥ data.length -> zlgInotifyName data offset = []) ∧
    (∀ (data : Bytes) (offset : Nat),
      0 ∉ data.drop offset -> zlgInotifyName data offset = data.drop offset) := by
  have hmain : ∀ xs : List Nat,
      (zlgTakeUntilZero xs).length ≤ xs.length ∧
      xs.take (zlgTakeUntilZero xs).length = zlgTakeUntilZero xs ∧
      (∀ x ∈ zlgTakeUntilZero xs, x ≠ 0) ∧
      (0 ∉ xs -> zlgTakeUntilZero xs = xs) := by
    intro xs
    induction xs with
    | nil => simp [zlgTakeUntilZero]
    | cons x rest ih =>
        cases x with
        | zero =>
            simp [zlgTakeUntilZero]
        | succ x' =>
            have hx0 : (x' + 1) ≠ 0 := by omega
            simp only [zlgTakeUntilZero]
            have ih' := ih
            refine ⟨?_, ?_, ?_, ?_⟩
            · simp only [List.length_cons] at ih' ⊢
              omega
            · simp only [List.length_cons] at ih' ⊢
              rw [List.take_succ_cons]
              rw [ih'.2.1]
            · intro y hy
              simp only [List.mem_cons] at hy
              rcases hy with hy | hy
              · omega
              · exact ih'.2.2.1 y hy
            · intro hno
              have hrest : 0 ∉ rest := by
                intro hm; apply hno; simp [hm]
              simp only [List.mem_cons] at hno
              have hx : (x' + 1) ≠ 0 := by omega
              rw [ih'.2.2.2 hrest]
  refine ⟨hmain, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, ?_, ?_, ?_⟩
  · intro data offset
    rcases hmain (data.drop offset) with ⟨hlen, htake, hnonzero, _⟩
    exact ⟨hlen, hnonzero, htake⟩
  · intro data offset hoff
    have dropNil : ∀ (xs : List Nat) (n : Nat), xs.length ≤ n -> xs.drop n = [] := by
      intro xs n h
      induction xs generalizing n with
      | nil => simp
      | cons x xs ih =>
          cases n with
          | zero => simp at h
          | succ n =>
              simp [List.drop]
              simpa using h
    have hnil : data.drop offset = [] := dropNil data offset hoff
    simp [zlgInotifyName, hnil, zlgTakeUntilZero]
  · intro data offset hno
    exact (hmain (data.drop offset)).2.2.2 hno

def zlgSetAtNat : List Nat -> Nat -> Nat -> List Nat
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: zlgSetAtNat xs i v

def zlgGrow64 (sqe : Bytes) : Bytes :=
  if sqe.length < 64 then sqe ++ List.replicate (64 - sqe.length) 0 else sqe

def zlgSqeSetFlags (sqe : Bytes) (flags : Nat) : Bytes :=
  zlgSetAtNat (zlgGrow64 sqe) 1 (flags &&& 255)

def zlgSqeLinkNext (sqe : Bytes) : Bytes :=
  zlgSqeSetFlags sqe (sqe.getD 1 0 ||| 4)

theorem zigLinuxSqeLinkNext_laws :
    zlgSqeLinkNext (List.replicate 64 0) =
      zlgSetAtNat (List.replicate 64 0) 1 4 ∧
    (zlgSqeLinkNext (List.replicate 64 0)).length = 64 ∧
    (zlgSqeLinkNext (List.replicate 64 0)).getD 1 0 = 4 ∧
    (zlgSqeLinkNext (List.replicate 64 0)).getD 0 0 = 0 ∧
    (zlgSqeLinkNext [1, 2, 3]).length = 64 ∧
    (zlgSqeLinkNext [1, 2, 3]).getD 0 0 = 1 ∧
    (zlgSqeLinkNext [1, 2, 3]).getD 1 0 = 6 ∧
    (zlgSqeLinkNext [1, 2, 3]).getD 2 0 = 3 ∧
    (zlgSqeLinkNext [1, 2, 3]).getD 3 0 = 0 ∧
    (zlgSqeLinkNext []).length = 64 ∧
    (zlgSqeLinkNext []).getD 1 0 = 4 ∧
    (zlgSqeLinkNext (List.replicate 64 1)).getD 1 0 = 5 ∧
    zlgSqeLinkNext (zlgSqeLinkNext (List.replicate 64 0)) =
      zlgSqeLinkNext (List.replicate 64 0) ∧
    zlgSqeLinkNext (zlgSqeLinkNext (List.replicate 64 1)) =
      zlgSqeLinkNext (List.replicate 64 1) ∧
    (∀ sqe : Bytes, 64 ≤ sqe.length ->
      (zlgSqeLinkNext sqe).length = sqe.length ∧
      (zlgSqeLinkNext sqe).getD 0 0 = sqe.getD 0 0 ∧
      (zlgSqeLinkNext sqe).getD 1 0 =
        ((sqe.getD 1 0 ||| 4) &&& 255)) ∧
    (∀ sqe : Bytes, sqe.length < 64 ->
      (zlgSqeLinkNext sqe).length = 64 ∧ 64 ≤ (zlgSqeLinkNext sqe).length) ∧
    (∀ sqe : Bytes, 64 ≤ (zlgSqeLinkNext sqe).length) := by
  have setLen : ∀ (xs : List Nat) (i v : Nat),
      (zlgSetAtNat xs i v).length = xs.length := by
    intro xs i v
    induction xs generalizing i with
    | nil => simp [zlgSetAtNat]
    | cons x xs ih =>
        cases i with
        | zero => simp [zlgSetAtNat]
        | succ i => simp [zlgSetAtNat, ih]
  have setSelf : ∀ (xs : List Nat) (i v : Nat), i < xs.length ->
      (zlgSetAtNat xs i v).getD i 0 = v := by
    intro xs i v
    induction xs generalizing i with
    | nil => intro h; simp at h
    | cons x xs ih =>
        cases i with
        | zero =>
            intro h
            simp [zlgSetAtNat]
        | succ i =>
            intro h
            simp only [List.length_cons] at h
            simp only [zlgSetAtNat]
            simpa using ih i (by omega)
  have setNe : ∀ (xs : List Nat) (i j v : Nat), j ≠ i ->
      (zlgSetAtNat xs i v).getD j 0 = xs.getD j 0 := by
    intro xs i j v
    induction xs generalizing i j with
    | nil => simp [zlgSetAtNat]
    | cons x xs ih =>
        cases i with
        | zero =>
            cases j with
            | zero => intro h; contradiction
            | succ j => intro h; simp [zlgSetAtNat]
        | succ i =>
            cases j with
            | zero => intro h; simp [zlgSetAtNat]
            | succ j =>
                intro h
                have hne : j ≠ i := by intro hh; apply h; simp [hh]
                simp only [zlgSetAtNat]
                simpa using ih i j hne
  have growLen : ∀ sqe : Bytes,
      (zlgGrow64 sqe).length = if sqe.length < 64 then 64 else sqe.length := by
    intro sqe
    unfold zlgGrow64
    by_cases h : sqe.length < 64
    · rw [ite_eq_left h, ite_eq_left h]
      simp [List.length_append, List.length_replicate]
      omega
    · rw [ite_eq_right h, ite_eq_right h]
  refine ⟨rfl, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    ?_, ?_, ?_⟩
  · intro sqe hlen
    have hgrow : zlgGrow64 sqe = sqe := by
      unfold zlgGrow64
      rw [ite_eq_right (by omega : ¬ sqe.length < 64)]
    have h1 : 1 < (zlgGrow64 sqe).length := by rw [hgrow]; omega
    have h0 : (0 : Nat) ≠ 1 := by decide
    unfold zlgSqeLinkNext zlgSqeSetFlags
    constructor
    · rw [setLen, hgrow]
    constructor
    · rw [setNe (zlgGrow64 sqe) 1 0 _ h0, hgrow]
    · rw [setSelf (zlgGrow64 sqe) 1 _ h1]
  · intro sqe hlen
    have hlen_eq : (zlgSqeLinkNext sqe).length = 64 := by
      unfold zlgSqeLinkNext zlgSqeSetFlags
      rw [setLen, growLen]
      rw [ite_eq_left hlen]
    exact ⟨hlen_eq, by omega⟩
  · intro sqe
    unfold zlgSqeLinkNext zlgSqeSetFlags
    rw [setLen, growLen]
    by_cases h : sqe.length < 64
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega


def zlgWriteLE : Nat -> Bytes -> Nat -> Nat -> Bytes
  | 0, xs, _, _ => xs
  | len + 1, xs, off, value =>
      zlgWriteLE len (zlgSetAtNat xs off (value &&& 255)) (off + 1) (value >>> 8)

def zlgSqeBase (sqe : Bytes) : Bytes :=
  (sqe.take 64) ++ List.replicate (64 - (sqe.take 64).length) 0

def zlgSqePrepO0 (opcode : Nat) (sqe : Bytes) : Bytes :=
  zlgSetAtNat (zlgSqeBase sqe) 0 (opcode &&& 255)

def zlgSqePrepO1 (a1 opcode : Nat) (sqe : Bytes) : Bytes :=
  zlgWriteLE 4 (zlgSqePrepO0 opcode sqe) 4 a1

def zlgSqePrepO2 (a2 a1 opcode : Nat) (sqe : Bytes) : Bytes :=
  zlgWriteLE 8 (zlgSqePrepO1 a1 opcode sqe) 8 a2

def zlgSqePrepO3 (a3 a2 a1 opcode : Nat) (sqe : Bytes) : Bytes :=
  zlgWriteLE 8 (zlgSqePrepO2 a2 a1 opcode sqe) 16 a3

def zlgSqePrepRaw (opcode a1 a2 a3 a4 : Nat) (sqe : Bytes) : Bytes :=
  zlgWriteLE 4 (zlgSqePrepO3 a3 a2 a1 opcode sqe) 24 a4

def zlgSqePrepTable : List (String × Nat) :=
  [
   ("ziglinuxapi_sqe_prep_accept", 13), ("ziglinuxapi_sqe_prep_accept_direct", 14),
   ("ziglinuxapi_sqe_prep_bind", 15), ("ziglinuxapi_sqe_prep_cancel", 16),
   ("ziglinuxapi_sqe_prep_cancel_fd", 17), ("ziglinuxapi_sqe_prep_close", 19),
   ("ziglinuxapi_sqe_prep_close_direct", 20), ("ziglinuxapi_sqe_prep_cmd_sock", 21),
   ("ziglinuxapi_sqe_prep_connect", 22), ("ziglinuxapi_sqe_prep_epoll_ctl", 23),
   ("ziglinuxapi_sqe_prep_fallocate", 24), ("ziglinuxapi_sqe_prep_files_update", 25),
   ("ziglinuxapi_sqe_prep_files_update_alloc", 26), ("ziglinuxapi_sqe_prep_fsync", 27),
   ("ziglinuxapi_sqe_prep_link_timeout", 28), ("ziglinuxapi_sqe_prep_linkat", 29),
   ("ziglinuxapi_sqe_prep_listen", 30), ("ziglinuxapi_sqe_prep_mkdirat", 31),
   ("ziglinuxapi_sqe_prep_multishot_accept", 32),
   ("ziglinuxapi_sqe_prep_multishot_accept_direct", 33), ("ziglinuxapi_sqe_prep_nop", 34),
   ("ziglinuxapi_sqe_prep_openat", 35), ("ziglinuxapi_sqe_prep_openat_direct", 36),
   ("ziglinuxapi_sqe_prep_poll_add", 37), ("ziglinuxapi_sqe_prep_poll_remove", 38),
   ("ziglinuxapi_sqe_prep_poll_update", 39), ("ziglinuxapi_sqe_prep_provide_buffers", 40),
   ("ziglinuxapi_sqe_prep_read", 41), ("ziglinuxapi_sqe_prep_read_fixed", 42),
   ("ziglinuxapi_sqe_prep_readv", 43), ("ziglinuxapi_sqe_prep_recv", 44),
   ("ziglinuxapi_sqe_prep_recv_multishot", 45), ("ziglinuxapi_sqe_prep_recvmsg", 46),
   ("ziglinuxapi_sqe_prep_recvmsg_multishot", 47), ("ziglinuxapi_sqe_prep_remove_buffers", 48),
   ("ziglinuxapi_sqe_prep_renameat", 49), ("ziglinuxapi_sqe_prep_rw", 50),
   ("ziglinuxapi_sqe_prep_send", 51), ("ziglinuxapi_sqe_prep_send_zc", 52),
   ("ziglinuxapi_sqe_prep_send_zc_fixed", 53), ("ziglinuxapi_sqe_prep_sendmsg", 54),
   ("ziglinuxapi_sqe_prep_sendmsg_zc", 55), ("ziglinuxapi_sqe_prep_shutdown", 56),
   ("ziglinuxapi_sqe_prep_socket", 57), ("ziglinuxapi_sqe_prep_socket_direct", 58),
   ("ziglinuxapi_sqe_prep_socket_direct_alloc", 59), ("ziglinuxapi_sqe_prep_splice", 60),
   ("ziglinuxapi_sqe_prep_statx", 61), ("ziglinuxapi_sqe_prep_symlinkat", 62),
   ("ziglinuxapi_sqe_prep_timeout", 63), ("ziglinuxapi_sqe_prep_timeout_remove", 64),
   ("ziglinuxapi_sqe_prep_unlinkat", 65), ("ziglinuxapi_sqe_prep_waitid", 66),
   ("ziglinuxapi_sqe_prep_write", 67), ("ziglinuxapi_sqe_prep_write_fixed", 68),
   ("ziglinuxapi_sqe_prep_writev", 69)
  ]


def zlgSqePrepOpcode (name : String) : Option Nat :=
  listLookup name zlgSqePrepTable

def zlgSqePrepWrapper (name : String) (sqe : Bytes) (a1 a2 a3 a4 : Nat) :
    Option Bytes :=
  match zlgSqePrepOpcode name with
  | some op => some (zlgSqePrepRaw op a1 a2 a3 a4 sqe)
  | none => none

theorem zigLinuxSqePrepWrapper_laws :
    zlgSqePrepTable.length = 56 ∧
    (zlgSqePrepTable.map (fun p => p.1)).Nodup ∧
    (zlgSqePrepTable.map (fun p => p.2)).Nodup ∧
    zlgSqePrepOpcode "ziglinuxapi_sqe_prep_accept" = some 13 ∧
    zlgSqePrepOpcode "ziglinuxapi_sqe_prep_nop" = some 34 ∧
    zlgSqePrepOpcode "ziglinuxapi_sqe_prep_writev" = some 69 ∧
    zlgSqePrepOpcode "ziglinuxapi_sqe_prep_missing" = none ∧
    (∀ (name : String) (op : Nat) (sqe : Bytes) (a1 a2 a3 a4 : Nat),
      zlgSqePrepOpcode name = some op ->
        zlgSqePrepWrapper name sqe a1 a2 a3 a4 =
          some (zlgSqePrepRaw op a1 a2 a3 a4 sqe)) ∧
    (∀ (name : String) (sqe : Bytes) (a1 a2 a3 a4 : Nat),
      zlgSqePrepOpcode name = none ->
        zlgSqePrepWrapper name sqe a1 a2 a3 a4 = none) ∧
    (∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).length = 64) ∧
    (∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 0 0 = opcode &&& 255) ∧
    (∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 4 0 = a1 &&& 255) ∧
    (∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 8 0 = a2 &&& 255) ∧
    (∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 16 0 = a3 &&& 255) ∧
    (∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 24 0 = a4 &&& 255) ∧
    (zlgSqePrepWrapper "ziglinuxapi_sqe_prep_accept" [] 1 2 3 4).isSome = true ∧
    zlgSqePrepWrapper "missing" [] 1 2 3 4 = none := by
  have setLen : ∀ (xs : List Nat) (i v : Nat),
      (zlgSetAtNat xs i v).length = xs.length := by
    intro xs i v
    induction xs generalizing i with
    | nil => simp [zlgSetAtNat]
    | cons x xs ih =>
        cases i with
        | zero => simp [zlgSetAtNat]
        | succ i => simp [zlgSetAtNat, ih]
  have setSelf : ∀ (xs : List Nat) (i v : Nat), i < xs.length ->
      (zlgSetAtNat xs i v).getD i 0 = v := by
    intro xs i v
    induction xs generalizing i with
    | nil => intro h; simp at h
    | cons x xs ih =>
        cases i with
        | zero => intro h; simp [zlgSetAtNat]
        | succ i =>
            intro h
            simp only [List.length_cons] at h
            simp only [zlgSetAtNat]
            simpa using ih i (by omega)
  have setNe : ∀ (xs : List Nat) (i j v : Nat), j ≠ i ->
      (zlgSetAtNat xs i v).getD j 0 = xs.getD j 0 := by
    intro xs i j v
    induction xs generalizing i j with
    | nil => simp [zlgSetAtNat]
    | cons x xs ih =>
        cases i with
        | zero =>
            cases j with
            | zero => intro h; contradiction
            | succ j => intro h; simp [zlgSetAtNat]
        | succ i =>
            cases j with
            | zero => intro h; simp [zlgSetAtNat]
            | succ j =>
                intro h
                have hne : j ≠ i := by intro hh; apply h; simp [hh]
                simp only [zlgSetAtNat]
                simpa using ih i j hne
  have writeLen : ∀ (len : Nat) (xs : Bytes) (off v : Nat),
      (zlgWriteLE len xs off v).length = xs.length := by
    intro len
    induction len with
    | zero => intro xs off v; rfl
    | succ l ih =>
        intro xs off v
        simp only [zlgWriteLE]
        rw [ih, setLen]
  have writeOther : ∀ (len : Nat) (xs : Bytes) (off j v : Nat),
      (j < off ∨ off + len ≤ j) ->
      (zlgWriteLE len xs off v).getD j 0 = xs.getD j 0 := by
    intro len
    induction len with
    | zero => intro xs off j v h; simp [zlgWriteLE]
    | succ l ih =>
        intro xs off j v h
        simp only [zlgWriteLE]
        have hne : j ≠ off := by omega
        rw [ih (zlgSetAtNat xs off (v &&& 255)) (off + 1) j (v >>> 8) (by omega)]
        rw [setNe xs off j _ hne]
  have writeFirst : ∀ (len : Nat) (xs : Bytes) (off v : Nat),
      1 ≤ len -> off < xs.length ->
      (zlgWriteLE len xs off v).getD off 0 = v &&& 255 := by
    intro len xs off v hlen hoff
    cases len with
    | zero => omega
    | succ l =>
        cases l with
        | zero =>
            change (zlgSetAtNat xs off (v &&& 255)).getD off 0 = v &&& 255
            exact setSelf xs off _ hoff
        | succ l' =>
            change (zlgWriteLE (l' + 1)
              (zlgSetAtNat xs off (v &&& 255)) (off + 1) (v >>> 8)).getD off 0 =
                v &&& 255
            rw [writeOther (l' + 1) (zlgSetAtNat xs off (v &&& 255)) (off + 1)
              off (v >>> 8) (by omega)]
            exact setSelf xs off _ hoff
  have baseLen : ∀ sqe : Bytes, (zlgSqeBase sqe).length = 64 := by
    intro sqe
    unfold zlgSqeBase
    rw [List.length_append, List.length_replicate]
    have hle := List.length_take_le 64 sqe
    omega
  have o0Len : ∀ opcode sqe, (zlgSqePrepO0 opcode sqe).length = 64 := by
    intro opcode sqe; unfold zlgSqePrepO0; rw [setLen, baseLen]
  have o1Len : ∀ a1 opcode sqe, (zlgSqePrepO1 a1 opcode sqe).length = 64 := by
    intro a1 opcode sqe; unfold zlgSqePrepO1; rw [writeLen, o0Len]
  have o2Len : ∀ a2 a1 opcode sqe, (zlgSqePrepO2 a2 a1 opcode sqe).length = 64 := by
    intro a2 a1 opcode sqe; unfold zlgSqePrepO2; rw [writeLen, o1Len]
  have o3Len : ∀ a3 a2 a1 opcode sqe, (zlgSqePrepO3 a3 a2 a1 opcode sqe).length = 64 := by
    intro a3 a2 a1 opcode sqe; unfold zlgSqePrepO3; rw [writeLen, o2Len]
  have p0 : ∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 0 0 = opcode &&& 255 := by
    intro opcode a1 a2 a3 a4 sqe
    unfold zlgSqePrepRaw
    rw [writeOther 4 (zlgSqePrepO3 a3 a2 a1 opcode sqe) 24 0 a4 (by omega)]
    unfold zlgSqePrepO3
    rw [writeOther 8 (zlgSqePrepO2 a2 a1 opcode sqe) 16 0 a3 (by omega)]
    unfold zlgSqePrepO2
    rw [writeOther 8 (zlgSqePrepO1 a1 opcode sqe) 8 0 a2 (by omega)]
    unfold zlgSqePrepO1
    rw [writeOther 4 (zlgSqePrepO0 opcode sqe) 4 0 a1 (by omega)]
    unfold zlgSqePrepO0
    rw [setSelf (zlgSqeBase sqe) 0 _ (by rw [baseLen]; omega)]
  have p4 : ∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 4 0 = a1 &&& 255 := by
    intro opcode a1 a2 a3 a4 sqe
    unfold zlgSqePrepRaw
    rw [writeOther 4 (zlgSqePrepO3 a3 a2 a1 opcode sqe) 24 4 a4 (by omega)]
    unfold zlgSqePrepO3
    rw [writeOther 8 (zlgSqePrepO2 a2 a1 opcode sqe) 16 4 a3 (by omega)]
    unfold zlgSqePrepO2
    rw [writeOther 8 (zlgSqePrepO1 a1 opcode sqe) 8 4 a2 (by omega)]
    unfold zlgSqePrepO1
    rw [writeFirst 4 (zlgSqePrepO0 opcode sqe) 4 a1 (by omega) (by rw [o0Len]; omega)]
  have p8 : ∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 8 0 = a2 &&& 255 := by
    intro opcode a1 a2 a3 a4 sqe
    unfold zlgSqePrepRaw
    rw [writeOther 4 (zlgSqePrepO3 a3 a2 a1 opcode sqe) 24 8 a4 (by omega)]
    unfold zlgSqePrepO3
    rw [writeOther 8 (zlgSqePrepO2 a2 a1 opcode sqe) 16 8 a3 (by omega)]
    unfold zlgSqePrepO2
    rw [writeFirst 8 (zlgSqePrepO1 a1 opcode sqe) 8 a2 (by omega) (by rw [o1Len]; omega)]
  have p16 : ∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 16 0 = a3 &&& 255 := by
    intro opcode a1 a2 a3 a4 sqe
    unfold zlgSqePrepRaw
    rw [writeOther 4 (zlgSqePrepO3 a3 a2 a1 opcode sqe) 24 16 a4 (by omega)]
    unfold zlgSqePrepO3
    rw [writeFirst 8 (zlgSqePrepO2 a2 a1 opcode sqe) 16 a3 (by omega) (by rw [o2Len]; omega)]
  have p24 : ∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).getD 24 0 = a4 &&& 255 := by
    intro opcode a1 a2 a3 a4 sqe
    unfold zlgSqePrepRaw
    rw [writeFirst 4 (zlgSqePrepO3 a3 a2 a1 opcode sqe) 24 a4 (by omega) (by rw [o3Len]; omega)]
  have prepLen : ∀ opcode a1 a2 a3 a4 sqe,
      (zlgSqePrepRaw opcode a1 a2 a3 a4 sqe).length = 64 := by
    intro opcode a1 a2 a3 a4 sqe
    unfold zlgSqePrepRaw
    rw [writeLen, o3Len]
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    ?_, ?_, prepLen, p0, p4, p8, p16, p24, by decide, by decide⟩
  · intro name op sqe a1 a2 a3 a4 h
    unfold zlgSqePrepWrapper
    rw [h]
  · intro name sqe a1 a2 a3 a4 h
    unfold zlgSqePrepWrapper
    rw [h]

/-! ## zigparse.x - contains alias and wrapper/production delta -/

def zpHasTag (tokens : List String) (tag : String) : Bool :=
  decide (tag ∈ tokens)

def zpContainsM (tokens : List String) (tag : String) : Bool :=
  zpHasTag tokens tag

def zpIsIdentOrLiteralM (tag : String) : Bool :=
  decide (tag = "identifier" ∨ tag = "builtin" ∨ tag = "number_literal" ∨
    tag = "string_literal" ∨ tag = "char_literal" ∨ tag = "keyword_true" ∨
    tag = "keyword_false" ∨ tag = "keyword_null" ∨ tag = "keyword_undefined" ∨
    tag = "keyword_anytype")

theorem zigParseContains_laws :
    (∀ tokens tag, zpContainsM tokens tag = zpHasTag tokens tag) ∧
    (∀ tokens tag, zpContainsM tokens tag = true ↔ tag ∈ tokens) ∧
    zpContainsM [] "identifier" = false ∧
    zpContainsM ["identifier", "l_paren"] "identifier" = true ∧
    zpContainsM ["identifier", "l_paren"] "l_paren" = true ∧
    zpContainsM ["identifier"] "keyword_if" = false ∧
    (∀ tag, zpIsIdentOrLiteralM tag = true ↔
      tag ∈ ["identifier", "builtin", "number_literal", "string_literal",
        "char_literal", "keyword_true", "keyword_false", "keyword_null",
        "keyword_undefined", "keyword_anytype"]) ∧
    zpIsIdentOrLiteralM "identifier" = true ∧
    zpIsIdentOrLiteralM "keyword_null" = true ∧
    zpIsIdentOrLiteralM "keyword_if" = false ∧
    zpIsIdentOrLiteralM "eof" = false ∧
    zpIsIdentOrLiteralM "" = false := by
  repeat' apply And.intro
  all_goals first
    | decide
    | rfl
    | (intro tokens tag; rfl)
    | (intro tokens tag
       unfold zpContainsM zpHasTag
       simp)
    | (intro tag
       unfold zpIsIdentOrLiteralM
       simp)

def zigParseWrapperNames : List String :=
  [
   "parseRoot", "parse", "parseAdditionExpr", "parseAdditionOp", "parseAdditionOpTok",
   "parseAddrSpace", "parseAndOp", "parseArrayTypeStart", "parseAsmClobbers", "parseAsmExpr",
   "parseAsmInput", "parseAsmInputItem", "parseAsmInputList", "parseAsmOutput",
   "parseAsmOutputItem", "parseAsmOutputList", "parseAssignExpr", "parseAssignOp",
   "parseBitAlign", "parseBitShiftExpr", "parseBitShiftOp", "parseBitShiftOpTok",
   "parseBitwiseExpr", "parseBitwiseOp", "parseBitwiseOpTok", "parseBlock", "parseBlockExpr",
   "parseBlockExprPrefix", "parseBlockExprStatement", "parseBlockLabel", "parseBlockStatement",
   "parseBoolAndExpr", "parseBoolOrExpr", "parseBreakLabel", "parseByteAlign", "parseCallConv",
   "parseCompareExpr", "parseCompareOp", "parseCompareOpTok", "parseComptimeDecl",
   "parseContainerDecl", "parseContainerDeclPrefix", "parseContainerField",
   "parseContainerMembers", "parseContainerMembersRest", "parseContainerType",
   "parseContainerTypeAuto", "parseContainerTypeKind", "parseCurlySuffixExpr", "parseDecl",
   "parseDeclPrefix", "parseErrorSetDecl", "parseErrorUnionExpr", "parseExpr", "parseExprList",
   "parseExprPrefix", "parseFieldInit", "parseFnCallArguments", "parseFnProto",
   "parseForArgumentsList", "parseForExpr", "parseForItem", "parseForPrefix",
   "parseForStatement", "parseForTypeExpr", "parseGlobalVarDecl", "parseGroupedExpr",
   "parseIdentifierList", "parseIfExpr", "parseIfPrefix", "parseIfStatement", "parseIfTypeExpr",
   "parseInitList", "parseLabeledStatement", "parseLabeledTypeExpr", "parseLinkSection",
   "parseLoopExpr", "parseLoopStatement", "parseLoopTypeExpr", "parseManyPtrTypeStart",
   "parseMultiplyExpr", "parseMultiplyOp", "parseMultiplyOpTok", "parseOrOp", "parseParamDecl",
   "parseParamDeclList", "parseParamDeclListRest", "parseParamType", "parsePayload",
   "parsePrefixExpr", "parsePrefixOp", "parsePrefixTypeOp", "parsePrefixTypeOpPrefix",
   "parsePrimaryExpr", "parsePrimaryTypeExpr", "parsePtrIndexPayload", "parsePtrListPayload",
   "parsePtrMod", "parsePtrMods", "parsePtrPayload", "parseSingleAssignExpr",
   "parseSinglePtrMods", "parseSinglePtrTypeStart", "parseSliceTypeStart", "parseStatement",
   "parseStatementPrefix", "parseSuffixExpr", "parseSuffixOp", "parseSuffixOpPrefix",
   "parseSwitchCase", "parseSwitchExpr", "parseSwitchItem", "parseSwitchProng",
   "parseSwitchProngList", "parseTestDecl", "parseTypeExpr", "parseVarAssignStatement",
   "parseVarDeclProto", "parseWhileContinueExpr", "parseWhileExpr", "parseWhilePrefix",
   "parseWhileStatement", "parseWhileTypeExpr",
  ]

def zigParseFallbackWrappers : List String :=
  ["parse", "parseAdditionExpr", "parseBitShiftExpr", "parseLoopExpr",
   "parseLoopStatement", "parseLoopTypeExpr", "parseMultiplyExpr"]

def zigParseDeadProductions : List String :=
  ["parseArrayType", "parseArrayTypeSentinel", "parseAssignDestructure",
   "parseBuiltinCallParams", "parseCallexpr", "parseContainerDeclArg",
   "parseContainerDeclRoot", "parseContainerDeclTwo", "parsePtrType",
   "parsePtrTypeAligned", "parsePtrTypeBitRange", "parsePtrTypeSentinel",
   "parseSlice", "parseSliceOpen", "parseSliceSentinel", "parseStructInit",
   "parseStructInitDot", "parseStructInitDotTwo", "parseStructInitOne"]

def zigParseWrapperDelegates (recognize : String -> Bool) (name : String) : Bool :=
  if name ∈ zigParseWrapperNames then recognize name else false

theorem zigParseWrapperTable_laws :
    zigParseWrapperNames.length = 123 ∧
    zigParseWrapperNames.Nodup ∧
    "parseRoot" ∈ zigParseWrapperNames ∧
    "parseIfExpr" ∈ zigParseWrapperNames ∧
    "parseErrorUnionExpr" ∈ zigParseWrapperNames ∧
    "parseTypeExpr" ∈ zigParseWrapperNames ∧
    zigParseFallbackWrappers.length = 7 ∧
    zigParseFallbackWrappers.Nodup ∧
    (∀ n ∈ zigParseFallbackWrappers, n ∈ zigParseWrapperNames) ∧
    zigParseDeadProductions.length = 19 ∧
    zigParseDeadProductions.Nodup ∧
    (∀ n ∈ zigParseDeadProductions, n ∉ zigParseWrapperNames) ∧
    (∀ n ∈ zigParseFallbackWrappers, n ∉ zigParseDeadProductions) ∧
    (∀ (recognize : String -> Bool) (name : String),
      name ∈ zigParseWrapperNames ->
        zigParseWrapperDelegates recognize name = recognize name) ∧
    (∀ (recognize : String -> Bool) (name : String),
      name ∉ zigParseWrapperNames ->
        zigParseWrapperDelegates recognize name = false) ∧
    zigParseWrapperDelegates (fun n => n == "parseRoot") "parseRoot" = true ∧
    zigParseWrapperDelegates (fun _ => true) "parseNothing" = false := by
  repeat' apply And.intro
  all_goals first
    | decide
    | (intro recognize name h
       unfold zigParseWrapperDelegates
       rw [ite_eq_left h])
    | (intro recognize name h
       unfold zigParseWrapperDelegates
       rw [ite_eq_right h])


/-! ## zigio3.x - remaining error/seed helpers -/

def zigio3UnsupportedM (what : String) : ZigIoErrM :=
  { kind := "unsupported", message := what }

def zigio3InvalidM (what : String) : ZigIoErrM :=
  { kind := "invalid_input", message := what }

def zigio3WriterInvalidFmtErrM : ZigIoErrM :=
  { kind := "invalid_data", message := "invalid format string" }

def zigio3FallbackSeedM (randomBytes : Int -> ZigIoResM Bytes) : ZigIoResM Bytes :=
  randomBytes 32

def zigio3SeedOk (data : Bytes) : ZigIoResM Bytes := ZigIoResM.ok data
def zigio3SeedErr : ZigIoResM Bytes :=
  ZigIoResM.err { kind := "io", message := "random failed" }

def zgiIsOk {α : Type} : ZigIoResM α -> Bool
  | ZigIoResM.ok _ => true
  | ZigIoResM.err _ => false

theorem zigio3SmallHelpers_laws :
    (∀ what : String, zigio3UnsupportedM what =
      { kind := "unsupported", message := what }) ∧
    zigio3UnsupportedM "socketpair" =
      { kind := "unsupported", message := "socketpair" } ∧
    (∀ what : String, zigio3InvalidM what =
      { kind := "invalid_input", message := what }) ∧
    zigio3InvalidM "bad format" =
      { kind := "invalid_input", message := "bad format" } ∧
    zigio3WriterInvalidFmtErrM =
      { kind := "invalid_data", message := "invalid format string" } ∧
    zigio3WriterInvalidFmtErrM.message = "invalid format string" ∧
    zigio3WriterInvalidFmtErrM.kind = "invalid_data" ∧
    (∀ (randomBytes : Int -> ZigIoResM Bytes),
      zigio3FallbackSeedM randomBytes = randomBytes 32) ∧
    zigio3FallbackSeedM (fun n =>
      if n = 32 then zigio3SeedOk (List.replicate 32 7) else zigio3SeedOk []) =
        ZigIoResM.ok (List.replicate 32 7) ∧
    zigio3FallbackSeedM (fun _ => zigio3SeedErr) = zigio3SeedErr ∧
    zgiIsOk (zigio3FallbackSeedM (fun n => zigio3SeedOk (List.replicate n.toNat 7))) =
      true := by
  repeat' apply And.intro
  all_goals first
    | decide
    | rfl
    | (intro what; rfl)

end XDesign.Stdlib.CompatZigMoreJ
