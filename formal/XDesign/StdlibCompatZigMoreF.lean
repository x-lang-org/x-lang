/-
  XDesign.Stdlib.CompatZigMoreF
  -----------------------------
  Lean 4 models and machine-checked contracts for pure helpers in four large
  `stdlib/ext/compat-zig/` modules:

    * `zigtarget.x`   — architecture/OS/ABI enums, target predicates, default
                        ABI/object-format/file naming tables, sizes and
                        version/dynamic-linker helpers, ELF/COFF machine maps
    * `zigbuild.x`    — build graph/step/module contracts, compile step
                        defaults and emitted paths, run/check/config options,
                        write/translate/install helpers, manifest and WIP
    * `zigllvm.x`     — LLVM enum tables, address-space constants, builder
                        init/print/instruction/metadata/string interning,
                        type/constant op rendering, call-dispatch helpers
    * `ziglinuxapi.x` — syscall-wrapper and SQE-opcode tables, BPF commands,
                        little-endian SQE stores, TLS helpers, wrapper groups

  Conventions
  * Strings and bytes are `Str := List Nat` code-unit lists for textual
    parsing/formatting.  Symbolic tag/name tables use Lean `String` (where the
    name string is the contract); both are stated in the ledger.
  * X `integer` is Lean `Int`; nonnegative counts/lengths/masks use `Nat`.
  * Mutable records/loops are modelled functionally.
  * `zigbuild`, `zigtarget`, `zigllvm`, and `ziglinuxapi` have partial prior
    coverage in `StdlibZigDecl1.lean`, `StdlibZigDecl2.lean`, and
    `StdlibDebugFormats.lean`.  This file models complementary pure surface
    and does not claim independence of shared constants.
  * Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
    no custom axioms, no `native_decide`, no `List.set` or `split_ifs`.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreF

/-! ## Shared helpers -/

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- ASCII/Unicode code-unit list of a Lean string literal. -/
def S (s : String) : Str := s.toList.map Char.toNat

/-- Decimal rendering of a natural number as code units. -/
def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

/-- Decimal rendering of an integer as code units. -/
def decInt (n : Int) : Str := (toString n).toList.map Char.toNat

/-- Structural byte replacement (not Lean core `List.set`). -/
def setAt : List Nat → Nat → Nat → List Nat
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: setAt xs i v

theorem setAt_length (xs : List Nat) (i v : Nat) :
    (setAt xs i v).length = xs.length := by
  induction xs generalizing i with
  | nil => simp [setAt]
  | cons x xs ih =>
      cases i with
      | zero => simp [setAt]
      | succ i => simp [setAt, ih]

theorem setAt_get?_self (xs : List Nat) (i v : Nat) :
    (setAt xs i v)[i]? = if i < xs.length then some v else none := by
  induction xs generalizing i with
  | nil => simp [setAt]
  | cons x xs ih =>
      cases i with
      | zero => simp [setAt]
      | succ i =>
          simp only [setAt, List.getElem?_cons_succ, List.length_cons]
          rw [ih]
          by_cases h : i < xs.length
          · rw [ite_eq_left (by omega), ite_eq_left (by omega)]
          · rw [ite_eq_right (by omega), ite_eq_right (by omega)]

theorem setAt_get?_ne (xs : List Nat) (i j v : Nat) (h : i ≠ j) :
    (setAt xs i v)[j]? = xs[j]? := by
  induction xs generalizing i j with
  | nil => simp [setAt]
  | cons x xs ih =>
      cases i with
      | zero =>
          cases j with
          | zero => exact absurd rfl h
          | succ j => simp [setAt]
      | succ i =>
          cases j with
          | zero => simp [setAt]
          | succ j =>
              have hij : i ≠ j := by omega
              simp only [setAt, List.getElem?_cons_succ]
              exact ih i j hij

/-! =========================================================================
   zigtarget — architecture/OS/ABI/object-format enums and target helpers
   ========================================================================= -/

def zigTargetArchTags : List String :=
  ["aarch64", "aarch64_be", "alpha", "amdgcn", "arc", "arceb", "arm", "armeb",
   "avr", "bpfeb", "bpfel", "csky", "ez80", "hexagon", "hppa", "hppa64",
   "kalimba", "kvx", "lanai", "loongarch32", "loongarch64", "m68k", "m88k",
   "microblaze", "microblazeel", "mips", "mipsel", "mips64", "mips64el",
   "msp430", "nvptx", "nvptx64", "or1k", "powerpc", "powerpcle", "powerpc64",
   "powerpc64le", "propeller", "riscv32", "riscv32be", "riscv64", "riscv64be",
   "s390x", "sh", "sheb", "sparc", "sparc64", "spork8", "spirv32", "spirv64",
   "thumb", "thumbeb", "ve", "wasm32", "wasm64", "x86_16", "x86", "x86_64",
   "xcore", "xtensa", "xtensaeb", "z80"]

def zigTargetArchFamilyTags : List String :=
  ["aarch64", "alpha", "amdgcn", "arc", "arm", "avr", "bpf", "csky", "hexagon",
   "hppa", "kalimba", "kvx", "lanai", "loongarch", "m68k", "m88k",
   "microblaze", "mips", "msp430", "nvptx", "or1k", "powerpc", "propeller",
   "riscv", "s390x", "sh", "sparc", "spirv", "ve", "wasm", "x86", "xcore",
   "xtensa", "z80", "spork8"]

def zigTargetOsTags : List String :=
  ["freestanding", "other", "contiki", "fuchsia", "hermit", "managarm", "haiku",
   "hurd", "illumos", "linux", "plan9", "rtems", "serenity", "dragonfly",
   "freebsd", "netbsd", "openbsd", "driverkit", "ios", "maccatalyst", "macos",
   "tvos", "visionos", "watchos", "windows", "uefi", "wiiu", "switch", "gba",
   "psx", "ps3", "ps4", "ps5", "psp", "vita", "emscripten", "wasi", "amdhsa",
   "amdpal", "cuda", "mesa3d", "nvcl", "opencl", "opengl", "vulkan", "tios",
   "ashetos"]

def zigTargetAbiTags : List String :=
  ["none", "gnu", "gnuabin32", "gnuabi64", "gnueabi", "gnueabihf", "gnuf32",
   "gnusf", "gnux32", "eabi", "eabihf", "abin32", "x32", "ilp32", "android",
   "androideabi", "musl", "muslabin32", "muslabi64", "musleabi", "musleabihf",
   "muslf32", "muslsf", "muslx32", "msvc", "itanium", "simulator", "ohos",
   "ohoseabi", "call0", "hard", "soft"]

def zigTargetObjectFormatTags : List String :=
  ["c", "coff", "elf", "hex", "macho", "plan9", "raw", "spirv", "wasm"]

theorem zigTargetEnumTables_spec :
    zigTargetArchTags.length = 62 ∧ zigTargetArchTags.Nodup ∧
    zigTargetArchFamilyTags.length = 35 ∧ zigTargetArchFamilyTags.Nodup ∧
    zigTargetOsTags.length = 47 ∧ zigTargetOsTags.Nodup ∧
    zigTargetAbiTags.length = 32 ∧ zigTargetAbiTags.Nodup ∧
    zigTargetObjectFormatTags.length = 9 ∧ zigTargetObjectFormatTags.Nodup ∧
    "x86_64" ∈ zigTargetArchTags ∧ "riscv64be" ∈ zigTargetArchTags ∧
    "z80" ∈ zigTargetArchFamilyTags ∧ "aarch64" ∈ zigTargetArchFamilyTags ∧
    "ez80" ∉ zigTargetArchFamilyTags ∧
    "linux" ∈ zigTargetOsTags ∧ "macos" ∈ zigTargetOsTags ∧
    "wasi" ∈ zigTargetOsTags ∧ "amdpal" ∈ zigTargetOsTags ∧
    "musl" ∈ zigTargetAbiTags ∧ "ohoseabi" ∈ zigTargetAbiTags ∧
    "macho" ∈ zigTargetObjectFormatTags ∧
    "coff" ∈ zigTargetObjectFormatTags ∧
    "plan9" ∈ zigTargetObjectFormatTags := by
  repeat' apply And.intro
  all_goals decide

/-- `zigtarget_arch_family` (`zigtarget.x:1648-1712`) as an ordered table. -/
def zigTargetArchFamilyPairs : List (String × String) :=
  [("aarch64", "aarch64"), ("aarch64_be", "aarch64"), ("alpha", "alpha"),
   ("amdgcn", "amdgcn"), ("arc", "arc"), ("arceb", "arc"), ("arm", "arm"),
   ("armeb", "arm"), ("avr", "avr"), ("bpfeb", "bpf"), ("bpfel", "bpf"),
   ("csky", "csky"), ("ez80", "z80"), ("z80", "z80"), ("hexagon", "hexagon"),
   ("hppa", "hppa"), ("hppa64", "hppa"), ("kalimba", "kalimba"), ("kvx", "kvx"),
   ("lanai", "lanai"), ("loongarch32", "loongarch"),
   ("loongarch64", "loongarch"), ("m68k", "m68k"), ("m88k", "m88k"),
   ("microblaze", "microblaze"), ("microblazeel", "microblaze"),
   ("mips", "mips"), ("mips64", "mips"), ("mips64el", "mips"),
   ("mipsel", "mips"), ("msp430", "msp430"), ("nvptx", "nvptx"),
   ("nvptx64", "nvptx"), ("or1k", "or1k"), ("powerpc", "powerpc"),
   ("powerpc64", "powerpc"), ("powerpc64le", "powerpc"),
   ("powerpcle", "powerpc"), ("propeller", "propeller"),
   ("riscv32", "riscv"), ("riscv32be", "riscv"), ("riscv64", "riscv"),
   ("riscv64be", "riscv"), ("s390x", "s390x"), ("sh", "sh"), ("sheb", "sh"),
   ("sparc", "sparc"), ("sparc64", "sparc"), ("spirv32", "spirv"),
   ("spirv64", "spirv"), ("spork8", "spork8"), ("thumb", "arm"),
   ("thumbeb", "arm"), ("ve", "ve"), ("wasm32", "wasm"), ("wasm64", "wasm"),
   ("x86", "x86"), ("x86_16", "x86"), ("x86_64", "x86"), ("xcore", "xcore"),
   ("xtensa", "xtensa"), ("xtensaeb", "xtensa")]

def zigTargetArchFamily (arch : String) : String :=
  match zigTargetArchFamilyPairs.find? (fun p => p.1 == arch) with
  | some p => p.2
  | none => "unknown"

theorem zigTargetArchFamilyTables_spec :
    zigTargetArchFamilyPairs.length = 62 ∧
    (zigTargetArchFamilyPairs.map (fun p => p.1)).length = 62 ∧
    (zigTargetArchFamilyPairs.map (fun p => p.1)).Nodup ∧
    zigTargetArchFamilyPairs.all
      (fun p => decide (p.1 ∈ zigTargetArchTags)) = true ∧
    zigTargetArchTags.all
      (fun a => decide (a ∈ zigTargetArchFamilyPairs.map (fun p => p.1))) = true ∧
    zigTargetArchFamilyPairs.all
      (fun p => decide (p.2 ∈ zigTargetArchFamilyTags)) = true ∧
    zigTargetArchFamily "aarch64_be" = "aarch64" ∧
    zigTargetArchFamily "thumb" = "arm" ∧
    zigTargetArchFamily "ez80" = "z80" ∧
    zigTargetArchFamily "mips64el" = "mips" ∧
    zigTargetArchFamily "hppa64" = "hppa" ∧
    zigTargetArchFamily "wasm64" = "wasm" ∧
    zigTargetArchFamily "xtensaeb" = "xtensa" ∧
    zigTargetArchFamily "unknown_arch" = "unknown" := by
  repeat' apply And.intro
  all_goals decide

def zigTargetArchLittleTags : List String :=
  ["aarch64", "alpha", "amdgcn", "arc", "arm", "avr", "bpfel", "csky", "ez80",
   "z80", "hexagon", "kalimba", "kvx", "loongarch32", "loongarch64",
   "microblazeel", "mips64el", "mipsel", "msp430", "nvptx", "nvptx64",
   "powerpc64le", "powerpcle", "propeller", "riscv32", "riscv64", "sh",
   "spirv32", "spirv64", "thumb", "ve", "wasm32", "wasm64", "x86", "x86_16",
   "x86_64", "xcore", "xtensa"]

def zigTargetArchBigTags : List String :=
  ["aarch64_be", "arceb", "armeb", "bpfeb", "hppa", "hppa64", "lanai", "m68k",
   "m88k", "microblaze", "mips", "mips64", "or1k", "powerpc", "powerpc64",
   "riscv32be", "riscv64be", "s390x", "sheb", "sparc", "sparc64", "spork8",
   "thumbeb", "xtensaeb"]

def zigTargetArchEndian (arch : String) : String :=
  if arch ∈ zigTargetArchBigTags then "big" else "little"

theorem zigTargetArchEndianTables_spec :
    zigTargetArchLittleTags.length = 38 ∧
    zigTargetArchBigTags.length = 24 ∧
    zigTargetArchLittleTags.Nodup ∧ zigTargetArchBigTags.Nodup ∧
    (zigTargetArchLittleTags ++ zigTargetArchBigTags).length = 62 ∧
    zigTargetArchLittleTags.all
      (fun a => decide (a ∈ zigTargetArchTags)) = true ∧
    zigTargetArchBigTags.all
      (fun a => decide (a ∈ zigTargetArchTags)) = true ∧
    (zigTargetArchLittleTags.filter
      (fun a => decide (a ∈ zigTargetArchBigTags))).length = 0 ∧
    zigTargetArchEndian "aarch64" = "little" ∧
    zigTargetArchEndian "x86_64" = "little" ∧
    zigTargetArchEndian "aarch64_be" = "big" ∧
    zigTargetArchEndian "s390x" = "big" ∧
    zigTargetArchEndian "unknown_arch" = "little" := by
  decide

theorem zigTargetArchEndian_iff (arch : String) :
    zigTargetArchEndian arch = "big" ↔ arch ∈ zigTargetArchBigTags := by
  unfold zigTargetArchEndian
  by_cases h : arch ∈ zigTargetArchBigTags
  · rw [ite_eq_left h]
    exact ⟨fun _ => h, fun _ => rfl⟩
  · rw [ite_eq_right h]
    constructor
    · intro hbad; exact absurd hbad (by decide)
    · intro hmem; exact absurd hmem h

/-- `zigtarget_arch_plan9_ext` (`zigtarget.x:1780-1791`) and
    `zigtarget_arch_from_calling_convention` (`zigtarget.x:1793-1804`). -/
def zigTargetArchPlan9Ext (arch : String) : String :=
  if arch = "aarch64" then ".7"
  else if arch = "arm" then ".5"
  else if arch = "mips" then ".v"
  else if arch = "mipsel" then ".v"
  else if arch = "powerpc" then ".q"
  else if arch = "powerpcle" then ".q"
  else if arch = "sparc" then ".k"
  else if arch = "x86" then ".8"
  else if arch = "x86_64" then ".6"
  else ".X"

def zigTargetStrStartsWith (pre s : String) : Bool :=
  List.isPrefixOf pre.toList s.toList

def zigTargetArchFromCallingConv (tag : String) : List String :=
  if zigTargetStrStartsWith "x86_64_" tag then ["x86_64"]
  else if zigTargetStrStartsWith "x86_" tag then ["x86"]
  else if zigTargetStrStartsWith "aarch64_" tag then ["aarch64", "aarch64_be"]
  else if zigTargetStrStartsWith "arm_" tag then ["arm", "armeb", "thumb", "thumbeb"]
  else if zigTargetStrStartsWith "riscv" tag then
    ["riscv32", "riscv32be", "riscv64", "riscv64be"]
  else if zigTargetStrStartsWith "mips" tag then
    ["mips", "mipsel", "mips64", "mips64el"]
  else if zigTargetStrStartsWith "sparc" tag then ["sparc", "sparc64"]
  else if zigTargetStrStartsWith "wasm" tag then ["wasm32", "wasm64"]
  else if zigTargetStrStartsWith "powerpc" tag then
    ["powerpc", "powerpcle", "powerpc64", "powerpc64le"]
  else []

theorem zigTargetArchPlan9AndCallConv_spec :
    zigTargetArchPlan9Ext "aarch64" = ".7" ∧
    zigTargetArchPlan9Ext "mipsel" = ".v" ∧
    zigTargetArchPlan9Ext "powerpcle" = ".q" ∧
    zigTargetArchPlan9Ext "sparc" = ".k" ∧
    zigTargetArchPlan9Ext "x86" = ".8" ∧
    zigTargetArchPlan9Ext "x86_64" = ".6" ∧
    zigTargetArchPlan9Ext "riscv64" = ".X" ∧
    zigTargetArchFromCallingConv "x86_64_sysv" = ["x86_64"] ∧
    zigTargetArchFromCallingConv "x86_stdcall" = ["x86"] ∧
    zigTargetArchFromCallingConv "aarch64_aapcs" = ["aarch64", "aarch64_be"] ∧
    zigTargetArchFromCallingConv "arm_apcs" =
      ["arm", "armeb", "thumb", "thumbeb"] ∧
    zigTargetArchFromCallingConv "riscv64" =
      ["riscv32", "riscv32be", "riscv64", "riscv64be"] ∧
    zigTargetArchFromCallingConv "mips64el" =
      ["mips", "mipsel", "mips64", "mips64el"] ∧
    zigTargetArchFromCallingConv "sparc64" = ["sparc", "sparc64"] ∧
    zigTargetArchFromCallingConv "wasm32" = ["wasm32", "wasm64"] ∧
    zigTargetArchFromCallingConv "powerpc64le" =
      ["powerpc", "powerpcle", "powerpc64", "powerpc64le"] ∧
    zigTargetArchFromCallingConv "unknown" = [] := by
  repeat' apply And.intro
  all_goals decide

def zigTargetArchIsX86 (arch : String) : Bool :=
  decide (arch ∈ ["x86", "x86_16", "x86_64"])
def zigTargetArchIsArm (arch : String) : Bool :=
  decide (arch ∈ ["arm", "armeb", "thumb", "thumbeb"])
def zigTargetArchIsThumb (arch : String) : Bool :=
  decide (arch ∈ ["thumb", "thumbeb"])
def zigTargetArchIsAarch64 (arch : String) : Bool :=
  decide (arch ∈ ["aarch64", "aarch64_be"])
def zigTargetArchIsRiscv32 (arch : String) : Bool :=
  decide (arch ∈ ["riscv32", "riscv32be"])
def zigTargetArchIsRiscv64 (arch : String) : Bool :=
  decide (arch ∈ ["riscv64", "riscv64be"])
def zigTargetArchIsRiscv (arch : String) : Bool :=
  zigTargetArchIsRiscv32 arch || zigTargetArchIsRiscv64 arch
def zigTargetArchIsMips32 (arch : String) : Bool :=
  decide (arch ∈ ["mips", "mipsel"])
def zigTargetArchIsMips64 (arch : String) : Bool :=
  decide (arch ∈ ["mips64", "mips64el"])
def zigTargetArchIsMips (arch : String) : Bool :=
  zigTargetArchIsMips32 arch || zigTargetArchIsMips64 arch
def zigTargetArchIsPowerpc32 (arch : String) : Bool :=
  decide (arch ∈ ["powerpc", "powerpcle"])
def zigTargetArchIsPowerpc64 (arch : String) : Bool :=
  decide (arch ∈ ["powerpc64", "powerpc64le"])
def zigTargetArchIsPowerpc (arch : String) : Bool :=
  zigTargetArchIsPowerpc32 arch || zigTargetArchIsPowerpc64 arch
def zigTargetArchIsSparc (arch : String) : Bool :=
  decide (arch ∈ ["sparc", "sparc64"])
def zigTargetArchIsBpf (arch : String) : Bool :=
  decide (arch ∈ ["bpfeb", "bpfel"])
def zigTargetArchIsNvptx (arch : String) : Bool :=
  decide (arch ∈ ["nvptx", "nvptx64"])
def zigTargetArchIsXtensa (arch : String) : Bool :=
  decide (arch ∈ ["xtensa", "xtensaeb"])
def zigTargetArchIsSpirv (arch : String) : Bool :=
  decide (arch ∈ ["spirv32", "spirv64"])
def zigTargetArchIsMicroblaze (arch : String) : Bool :=
  decide (arch ∈ ["microblaze", "microblazeel"])

theorem zigTargetArchPredicates_spec :
    zigTargetArchIsX86 "x86_64" = true ∧
    zigTargetArchIsX86 "x86_16" = true ∧
    zigTargetArchIsX86 "arm" = false ∧
    zigTargetArchIsArm "thumbeb" = true ∧
    zigTargetArchIsThumb "thumb" = true ∧
    zigTargetArchIsThumb "arm" = false ∧
    zigTargetArchIsAarch64 "aarch64_be" = true ∧
    zigTargetArchIsRiscv32 "riscv32be" = true ∧
    zigTargetArchIsRiscv64 "riscv64" = true ∧
    zigTargetArchIsMips "mips64el" = true ∧
    zigTargetArchIsMips32 "mips64el" = false ∧
    zigTargetArchIsPowerpc "powerpc64le" = true ∧
    zigTargetArchIsPowerpc64 "powerpc64" = true ∧
    zigTargetArchIsSparc "sparc64" = true ∧
    zigTargetArchIsBpf "bpfeb" = true ∧
    zigTargetArchIsNvptx "nvptx64" = true ∧
    zigTargetArchIsXtensa "xtensaeb" = true ∧
    zigTargetArchIsSpirv "spirv32" = true ∧
    zigTargetArchIsMicroblaze "microblazeel" = true ∧
    (∀ a, zigTargetArchIsRiscv a =
      (zigTargetArchIsRiscv32 a || zigTargetArchIsRiscv64 a)) ∧
    (∀ a, zigTargetArchIsMips a =
      (zigTargetArchIsMips32 a || zigTargetArchIsMips64 a)) ∧
    (∀ a, zigTargetArchIsPowerpc a =
      (zigTargetArchIsPowerpc32 a || zigTargetArchIsPowerpc64 a)) := by
  repeat' apply And.intro
  all_goals first | decide | (intro a; rfl)

/-- `zigtarget_abi_default` (`zigtarget.x:2311-2362`). -/
def zigTargetAbiDefault (arch os : String) : String :=
  if os = "freestanding" ∨ os = "other" then
    (if arch = "arm" ∨ arch = "armeb" ∨ arch = "csky" ∨ arch = "hppa" ∨
        arch = "mips" ∨ arch = "mipsel" ∨ arch = "powerpc" ∨ arch = "powerpcle" ∨
        arch = "sh" ∨ arch = "sheb" ∨ arch = "thumb" ∨ arch = "thumbeb"
     then "eabi" else "none")
  else if os = "fuchsia" then
    (if arch = "arm" ∨ arch = "thumb" then "eabihf" else "none")
  else if os = "haiku" then
    (if arch = "arm" then "eabihf" else "none")
  else if os = "hurd" then "gnu"
  else if os = "linux" then
    (if arch = "arm" ∨ arch = "armeb" ∨ arch = "powerpc" ∨ arch = "powerpcle" ∨
        arch = "sh" ∨ arch = "sheb" ∨ arch = "thumb" ∨ arch = "thumbeb"
     then "musleabihf"
     else if arch = "mips" ∨ arch = "mipsel" then "musleabi"
     else if arch = "mips64" ∨ arch = "mips64el" then "muslabi64"
     else if arch = "alpha" ∨ arch = "arc" ∨ arch = "arceb" ∨ arch = "loongarch32" ∨
        arch = "sparc" ∨ arch = "sparc64" then "gnu"
     else if arch = "csky" then "gnueabi"
     else if arch = "hppa" then "gnueabihf"
     else if arch = "xtensa" ∨ arch = "xtensaeb" then "none"
     else if arch = "hppa64" then "eabihf"
     else "musl")
  else if os = "rtems" then
    (if arch = "arm" ∨ arch = "armeb" ∨ arch = "thumb" ∨ arch = "thumbeb" ∨
        arch = "mips" ∨ arch = "mipsel" then "eabi"
     else if arch = "powerpc" then "eabihf"
     else "none")
  else if os = "freebsd" then
    (if arch = "arm" then "eabihf" else "none")
  else if os = "netbsd" then
    (if arch = "arm" ∨ arch = "armeb" ∨ arch = "powerpc" then "eabihf"
     else if arch = "mips" ∨ arch = "mipsel" then "eabi"
     else "none")
  else if os = "openbsd" then
    (if arch = "arm" then "eabi"
     else if arch = "powerpc" then "eabihf"
     else "none")
  else if os = "windows" then "gnu"
  else if os = "uefi" then "msvc"
  else if os = "3ds" ∨ os = "wiiu" ∨ os = "psp" ∨ os = "vita" then "eabihf"
  else if os = "gba" ∨ os = "psx" ∨ os = "ashetos" then "eabi"
  else if os = "ps3" then "ilp32"
  else if os = "wasi" ∨ os = "emscripten" then "musl"
  else "none"

theorem zigTargetAbiDefault_spec :
    zigTargetAbiDefault "x86_64" "linux" = "musl" ∧
    zigTargetAbiDefault "arm" "linux" = "musleabihf" ∧
    zigTargetAbiDefault "mips" "linux" = "musleabi" ∧
    zigTargetAbiDefault "mips64el" "linux" = "muslabi64" ∧
    zigTargetAbiDefault "alpha" "linux" = "gnu" ∧
    zigTargetAbiDefault "csky" "linux" = "gnueabi" ∧
    zigTargetAbiDefault "hppa" "linux" = "gnueabihf" ∧
    zigTargetAbiDefault "xtensa" "linux" = "none" ∧
    zigTargetAbiDefault "hppa64" "linux" = "eabihf" ∧
    zigTargetAbiDefault "arm" "freestanding" = "eabi" ∧
    zigTargetAbiDefault "x86_64" "freestanding" = "none" ∧
    zigTargetAbiDefault "arm" "fuchsia" = "eabihf" ∧
    zigTargetAbiDefault "x86_64" "fuchsia" = "none" ∧
    zigTargetAbiDefault "arm" "haiku" = "eabihf" ∧
    zigTargetAbiDefault "x86_64" "hurd" = "gnu" ∧
    zigTargetAbiDefault "powerpc" "rtems" = "eabihf" ∧
    zigTargetAbiDefault "arm" "rtems" = "eabi" ∧
    zigTargetAbiDefault "arm" "freebsd" = "eabihf" ∧
    zigTargetAbiDefault "arm" "netbsd" = "eabihf" ∧
    zigTargetAbiDefault "mips" "netbsd" = "eabi" ∧
    zigTargetAbiDefault "arm" "openbsd" = "eabi" ∧
    zigTargetAbiDefault "powerpc" "openbsd" = "eabihf" ∧
    zigTargetAbiDefault "x86_64" "windows" = "gnu" ∧
    zigTargetAbiDefault "x86_64" "uefi" = "msvc" ∧
    zigTargetAbiDefault "arm" "vita" = "eabihf" ∧
    zigTargetAbiDefault "arm" "gba" = "eabi" ∧
    zigTargetAbiDefault "powerpc" "ps3" = "ilp32" ∧
    zigTargetAbiDefault "x86_64" "wasi" = "musl" ∧
    zigTargetAbiDefault "x86_64" "emscripten" = "musl" ∧
    zigTargetAbiDefault "x86_64" "unknown_os" = "none" := by
  decide

def zigTargetAbiIsGnu (abi : String) : Bool :=
  decide (abi ∈ ["gnu", "gnuabin32", "gnuabi64", "gnueabi", "gnueabihf", "gnuf32",
                 "gnusf", "gnux32"])

def zigTargetAbiIsOhos (abi : String) : Bool :=
  decide (abi ∈ ["ohos", "ohoseabi"])

def zigTargetAbiIsMuslCore (abi : String) : Bool :=
  decide (abi ∈ ["musl", "muslabin32", "muslabi64", "musleabi", "musleabihf",
                 "muslf32", "muslsf", "muslx32"])

def zigTargetAbiIsMusl (abi : String) : Bool :=
  zigTargetAbiIsMuslCore abi || zigTargetAbiIsOhos abi

def zigTargetAbiIsAndroid (abi : String) : Bool :=
  decide (abi ∈ ["android", "androideabi"])

def zigTargetAbiFloatSoftTags : List String :=
  ["androideabi", "eabi", "gnueabi", "musleabi", "gnusf", "muslsf", "ohoseabi"]

def zigTargetAbiFloat (abi : String) : String :=
  if abi ∈ zigTargetAbiFloatSoftTags then "soft" else "hard"

theorem zigTargetAbiPredicates_spec :
    zigTargetAbiIsGnu "gnueabihf" = true ∧
    zigTargetAbiIsGnu "gnusf" = true ∧
    zigTargetAbiIsGnu "musl" = false ∧
    zigTargetAbiIsMusl "musleabihf" = true ∧
    zigTargetAbiIsMusl "ohos" = true ∧
    zigTargetAbiIsMusl "gnu" = false ∧
    zigTargetAbiIsAndroid "androideabi" = true ∧
    zigTargetAbiIsAndroid "ohos" = false ∧
    zigTargetAbiIsOhos "ohoseabi" = true ∧
    zigTargetAbiFloat "gnueabi" = "soft" ∧
    zigTargetAbiFloat "ohoseabi" = "soft" ∧
    zigTargetAbiFloat "gnu" = "hard" ∧
    zigTargetAbiFloat "musl" = "hard" ∧
    (∀ a, zigTargetAbiIsMusl a =
      (zigTargetAbiIsMuslCore a || zigTargetAbiIsOhos a)) := by
  repeat' apply And.intro
  all_goals first | decide | (intro a; rfl)

theorem zigTargetAbiFloat_iff (abi : String) :
    zigTargetAbiFloat abi = "soft" ↔ abi ∈ zigTargetAbiFloatSoftTags := by
  unfold zigTargetAbiFloat
  by_cases h : abi ∈ zigTargetAbiFloatSoftTags
  · rw [ite_eq_left h]
    exact ⟨fun _ => h, fun _ => rfl⟩
  · rw [ite_eq_right h]
    constructor
    · intro hbad; exact absurd hbad (by decide)
    · intro hmem; exact absurd hmem h

def zigTargetOsDarwinTags : List String :=
  ["driverkit", "ios", "maccatalyst", "macos", "tvos", "visionos", "watchos"]

def zigTargetOsBsdTags : List String :=
  zigTargetOsDarwinTags ++ ["freebsd", "openbsd", "netbsd", "dragonfly"]

def zigTargetOsIsDarwin (tag : String) : Bool :=
  decide (tag ∈ zigTargetOsDarwinTags)

def zigTargetOsIsBsd (tag : String) : Bool :=
  decide (tag ∈ zigTargetOsBsdTags)

def zigTargetOsExeFileExt (tag arch : String) : String :=
  if tag = "windows" then ".exe"
  else if tag = "uefi" then ".efi"
  else if tag = "plan9" then zigTargetArchPlan9Ext arch
  else if arch = "wasm32" ∨ arch = "wasm64" then ".wasm"
  else if arch = "spork8" then ".bin"
  else ""

def zigTargetOsDynamicLibSuffix (tag : String) : String :=
  if tag = "windows" ∨ tag = "uefi" then ".dll"
  else if zigTargetOsIsDarwin tag = true then ".dylib"
  else ".so"

def zigTargetOsStaticLibSuffix (tag abi : String) : String :=
  if abi = "msvc" ∨ abi = "itanium" then ".lib"
  else if tag = "windows" ∨ tag = "uefi" then ".lib"
  else ".a"

def zigTargetOsLibPrefix (tag abi : String) : String :=
  if abi = "msvc" ∨ abi = "itanium" then ""
  else if tag = "windows" ∨ tag = "uefi" then ""
  else "lib"

def zigTargetObjectFormatFileExt (ofmt arch : String) : String :=
  if ofmt = "c" then ".c"
  else if ofmt = "coff" then ".obj"
  else if ofmt = "elf" ∨ ofmt = "macho" ∨ ofmt = "wasm" then ".o"
  else if ofmt = "hex" then ".ihex"
  else if ofmt = "plan9" then zigTargetArchPlan9Ext arch
  else if ofmt = "raw" then ".bin"
  else if ofmt = "spirv" then ".spv"
  else ""

def zigTargetObjectFormatDefault (os arch : String) : String :=
  if zigTargetOsIsDarwin os = true then "macho"
  else if os = "plan9" then "plan9"
  else if os = "uefi" ∨ os = "windows" then "coff"
  else if arch = "spirv32" ∨ arch = "spirv64" then "spirv"
  else if arch = "wasm32" ∨ arch = "wasm64" then "wasm"
  else if arch = "spork8" then "raw"
  else "elf"

def zigTargetAbiIsMingw (abi os : String) : Bool :=
  decide (abi = "gnu" ∧ os = "windows")

def zigTargetRequiresLibcTags : List String :=
  ["linux", "windows", "macos", "freebsd", "netbsd", "openbsd", "dragonfly",
   "android", "ios", "hurd"]

def zigTargetRequiresLibc (os : String) : Bool :=
  decide (os ∈ zigTargetRequiresLibcTags)

theorem zigTargetOsNamingAndObjectFormat_spec :
    zigTargetOsIsDarwin "macos" = true ∧
    zigTargetOsIsDarwin "linux" = false ∧
    zigTargetOsIsBsd "freebsd" = true ∧
    zigTargetOsIsBsd "macos" = true ∧
    zigTargetOsIsBsd "linux" = false ∧
    zigTargetOsExeFileExt "windows" "x86_64" = ".exe" ∧
    zigTargetOsExeFileExt "uefi" "x86_64" = ".efi" ∧
    zigTargetOsExeFileExt "plan9" "x86_64" = ".6" ∧
    zigTargetOsExeFileExt "linux" "wasm32" = ".wasm" ∧
    zigTargetOsExeFileExt "linux" "spork8" = ".bin" ∧
    zigTargetOsExeFileExt "linux" "x86_64" = "" ∧
    zigTargetOsDynamicLibSuffix "windows" = ".dll" ∧
    zigTargetOsDynamicLibSuffix "macos" = ".dylib" ∧
    zigTargetOsDynamicLibSuffix "linux" = ".so" ∧
    zigTargetOsStaticLibSuffix "linux" "msvc" = ".lib" ∧
    zigTargetOsStaticLibSuffix "windows" "gnu" = ".lib" ∧
    zigTargetOsStaticLibSuffix "linux" "musl" = ".a" ∧
    zigTargetOsLibPrefix "linux" "msvc" = "" ∧
    zigTargetOsLibPrefix "windows" "gnu" = "" ∧
    zigTargetOsLibPrefix "linux" "musl" = "lib" ∧
    zigTargetObjectFormatFileExt "c" "x86_64" = ".c" ∧
    zigTargetObjectFormatFileExt "coff" "x86_64" = ".obj" ∧
    zigTargetObjectFormatFileExt "elf" "x86_64" = ".o" ∧
    zigTargetObjectFormatFileExt "macho" "aarch64" = ".o" ∧
    zigTargetObjectFormatFileExt "hex" "avr" = ".ihex" ∧
    zigTargetObjectFormatFileExt "plan9" "x86" = ".8" ∧
    zigTargetObjectFormatFileExt "raw" "spork8" = ".bin" ∧
    zigTargetObjectFormatFileExt "spirv" "spirv64" = ".spv" ∧
    zigTargetObjectFormatFileExt "unknown" "x86_64" = "" ∧
    zigTargetObjectFormatDefault "macos" "aarch64" = "macho" ∧
    zigTargetObjectFormatDefault "plan9" "x86_64" = "plan9" ∧
    zigTargetObjectFormatDefault "windows" "x86_64" = "coff" ∧
    zigTargetObjectFormatDefault "linux" "spirv64" = "spirv" ∧
    zigTargetObjectFormatDefault "linux" "wasm32" = "wasm" ∧
    zigTargetObjectFormatDefault "linux" "spork8" = "raw" ∧
    zigTargetObjectFormatDefault "linux" "x86_64" = "elf" ∧
    zigTargetAbiIsMingw "gnu" "windows" = true ∧
    zigTargetAbiIsMingw "msvc" "windows" = false ∧
    zigTargetAbiIsMingw "gnu" "linux" = false ∧
    zigTargetRequiresLibc "linux" = true ∧
    zigTargetRequiresLibc "hurd" = true ∧
    zigTargetRequiresLibc "wasi" = false ∧
    zigTargetRequiresLibc "freestanding" = false ∧
    (∀ t, zigTargetOsIsDarwin t = true ↔ t ∈ zigTargetOsDarwinTags) ∧
    (∀ t, zigTargetOsIsBsd t = true ↔ t ∈ zigTargetOsBsdTags) ∧
    (∀ t, zigTargetRequiresLibc t = true ↔
      t ∈ zigTargetRequiresLibcTags) := by
  repeat' apply And.intro
  all_goals first
    | decide
    | (intro t
       dsimp only [zigTargetOsIsDarwin, zigTargetOsIsBsd, zigTargetRequiresLibc]
       exact decide_eq_true_iff)

def zigTargetPtrWidth16Tags : List String :=
  ["avr", "msp430", "x86_16", "spork8"]

def zigTargetPtrWidth64Tags : List String :=
  ["aarch64", "aarch64_be", "alpha", "amdgcn", "bpfeb", "bpfel", "hppa64",
   "kvx", "loongarch64", "mips64", "mips64el", "nvptx64", "powerpc64",
   "powerpc64le", "riscv64", "riscv64be", "s390x", "sparc64", "spirv64", "ve",
   "wasm64", "x86_64"]

def zigTargetPtrBitWidth (arch : String) : Nat :=
  if arch ∈ zigTargetPtrWidth16Tags then 16
  else if arch = "ez80" then 24
  else if arch ∈ zigTargetPtrWidth64Tags then 64
  else 32

theorem zigTargetPtrBitWidth_spec :
    zigTargetPtrBitWidth "avr" = 16 ∧
    zigTargetPtrBitWidth "spork8" = 16 ∧
    zigTargetPtrBitWidth "ez80" = 24 ∧
    zigTargetPtrBitWidth "x86_64" = 64 ∧
    zigTargetPtrBitWidth "wasm64" = 64 ∧
    zigTargetPtrBitWidth "riscv32" = 32 ∧
    zigTargetPtrBitWidth "x86" = 32 ∧
    zigTargetPtrWidth16Tags.length = 4 ∧
    zigTargetPtrWidth64Tags.length = 22 ∧
    zigTargetPtrWidth16Tags.Nodup ∧ zigTargetPtrWidth64Tags.Nodup ∧
    "ez80" ∉ zigTargetPtrWidth16Tags ∧ "ez80" ∉ zigTargetPtrWidth64Tags ∧
    zigTargetPtrWidth64Tags.all
      (fun a => decide (a ∉ zigTargetPtrWidth16Tags)) = true := by
  repeat' apply And.intro
  all_goals decide

theorem zigTargetPtrBitWidth_branches :
    (∀ a, a ∈ zigTargetPtrWidth16Tags → zigTargetPtrBitWidth a = 16) ∧
    (∀ a, a = "ez80" → zigTargetPtrBitWidth a = 24) ∧
    (∀ a, a ∈ zigTargetPtrWidth64Tags → zigTargetPtrBitWidth a = 64) ∧
    (∀ a, a ∉ zigTargetPtrWidth16Tags → a ≠ "ez80" →
      a ∉ zigTargetPtrWidth64Tags → zigTargetPtrBitWidth a = 32) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro a h
    unfold zigTargetPtrBitWidth
    rw [ite_eq_left h]
  · intro a h
    rw [h]
    unfold zigTargetPtrBitWidth
    rw [ite_eq_right (by decide : ¬ ("ez80" ∈ zigTargetPtrWidth16Tags))]
    rw [ite_eq_left rfl]
  · intro a h
    have hcheck : zigTargetPtrWidth64Tags.all
        (fun a => decide (a ∉ zigTargetPtrWidth16Tags)) = true := by decide
    have hnot16 : a ∉ zigTargetPtrWidth16Tags :=
      decide_eq_true_iff.mp (List.all_eq_true.mp hcheck a h)
    have hne : a ≠ "ez80" := by
      intro he
      rw [he] at h
      exact absurd h (by decide)
    unfold zigTargetPtrBitWidth
    rw [ite_eq_right hnot16, ite_eq_right hne, ite_eq_left h]
  · intro a h16 hne h64
    unfold zigTargetPtrBitWidth
    rw [ite_eq_right h16, ite_eq_right hne, ite_eq_right h64]

def zigTargetStackAlign1Tags : List String := ["avr", "ez80"]

def zigTargetStackAlign8Tags : List String :=
  ["arm", "armeb", "hexagon", "hppa", "lanai", "mips", "mipsel", "sparc",
   "thumb", "thumbeb"]

def zigTargetStackAlign16Tags : List String :=
  ["aarch64", "aarch64_be", "alpha", "bpfeb", "bpfel", "hppa64",
   "loongarch32", "loongarch64", "m88k", "mips64", "mips64el", "powerpc",
   "powerpcle", "powerpc64", "powerpc64le", "riscv32", "riscv32be", "riscv64",
   "riscv64be", "sparc64", "ve", "wasm32", "wasm64", "x86_64", "xtensa",
   "xtensaeb"]

def zigTargetStackAlignment (arch os : String) : Nat :=
  if arch ∈ zigTargetStackAlign1Tags then 1
  else if arch = "m68k" then (if os ≠ "netbsd" then 2 else 4)
  else if arch = "amdgcn" then 4
  else if arch ∈ zigTargetStackAlign8Tags then 8
  else if arch ∈ zigTargetStackAlign16Tags then 16
  else if arch = "x86" then (if os = "hurd" ∨ os = "linux" then 16 else 4)
  else if arch = "kvx" then 32
  else if arch = "spork8" then 256
  else zigTargetPtrBitWidth arch / 8

def zigTargetStackGrowth (arch : String) : String :=
  if arch = "hppa" ∨ arch = "hppa64" ∨ arch = "spork8" then "up"
  else "down"

def zigTargetCCharUnsignedTags : List String :=
  ["aarch64", "aarch64_be", "arm", "armeb", "arc", "arceb", "csky", "ez80",
   "hexagon", "msp430", "powerpc", "powerpcle", "powerpc64", "powerpc64le",
   "propeller", "s390x", "riscv32", "riscv32be", "riscv64", "riscv64be",
   "thumb", "thumbeb", "xcore", "xtensa", "xtensaeb"]

def zigTargetCCharSignedOsTags : List String :=
  zigTargetOsDarwinTags ++ ["windows", "uefi", "ps3", "vita"]

def zigTargetCCharSignedness (arch os : String) : String :=
  if os ∈ zigTargetCCharSignedOsTags then "signed"
  else if os = "opengl" then "signed"
  else if arch ∈ zigTargetCCharUnsignedTags then "unsigned"
  else "signed"

def zigTargetCMaxIntAlign1Tags : List String := ["avr", "ez80", "spork8"]

def zigTargetCMaxIntAlign2Tags : List String := ["msp430", "x86_16"]

def zigTargetCMaxIntAlign4Tags : List String :=
  ["arc", "arceb", "csky", "kalimba", "microblaze", "microblazeel", "or1k",
   "propeller", "sh", "sheb", "xcore"]

def zigTargetCMaxIntAlign8Tags : List String :=
  ["arm", "armeb", "hexagon", "hppa", "lanai", "loongarch32", "m68k", "m88k",
   "mips", "mipsel", "powerpc", "powerpcle", "riscv32", "riscv32be", "s390x",
   "sparc", "thumb", "thumbeb", "xtensa", "xtensaeb"]

def zigTargetCMaxIntAlign16Tags : List String :=
  ["aarch64", "aarch64_be", "alpha", "amdgcn", "bpfel", "bpfeb", "hppa64",
   "kvx", "loongarch64", "mips64", "mips64el", "nvptx", "nvptx64", "powerpc64",
   "powerpc64le", "riscv64", "riscv64be", "sparc64", "spirv32", "spirv64",
   "ve", "wasm32", "wasm64", "x86_64"]

def zigTargetCMaxIntAlignment (arch os : String) : Nat :=
  if arch ∈ zigTargetCMaxIntAlign1Tags then 1
  else if arch ∈ zigTargetCMaxIntAlign2Tags then 2
  else if arch ∈ zigTargetCMaxIntAlign4Tags then 4
  else if arch = "x86" then (if os = "windows" ∨ os = "uefi" then 8 else 4)
  else if arch ∈ zigTargetCMaxIntAlign8Tags then 8
  else if arch ∈ zigTargetCMaxIntAlign16Tags then 16
  else 8

theorem zigTargetSizesAndChar_spec :
    zigTargetStackAlignment "avr" "linux" = 1 ∧
    zigTargetStackAlignment "m68k" "linux" = 2 ∧
    zigTargetStackAlignment "m68k" "netbsd" = 4 ∧
    zigTargetStackAlignment "amdgcn" "linux" = 4 ∧
    zigTargetStackAlignment "arm" "linux" = 8 ∧
    zigTargetStackAlignment "aarch64" "linux" = 16 ∧
    zigTargetStackAlignment "riscv64" "linux" = 16 ∧
    zigTargetStackAlignment "x86" "linux" = 16 ∧
    zigTargetStackAlignment "x86" "windows" = 4 ∧
    zigTargetStackAlignment "kvx" "linux" = 32 ∧
    zigTargetStackAlignment "spork8" "linux" = 256 ∧
    zigTargetStackAlignment "mips" "linux" = 8 ∧
    zigTargetStackAlignment "unknown_arch" "linux" = 4 ∧
    zigTargetStackAlignment "ez80" "linux" = 1 ∧
    zigTargetStackGrowth "hppa" = "up" ∧
    zigTargetStackGrowth "spork8" = "up" ∧
    zigTargetStackGrowth "x86_64" = "down" ∧
    (∀ a, zigTargetStackGrowth a = "up" ↔
      (a = "hppa" ∨ a = "hppa64" ∨ a = "spork8")) ∧
    zigTargetCCharSignedness "arm" "linux" = "unsigned" ∧
    zigTargetCCharSignedness "aarch64" "linux" = "unsigned" ∧
    zigTargetCCharSignedness "x86_64" "linux" = "signed" ∧
    zigTargetCCharSignedness "arm" "macos" = "signed" ∧
    zigTargetCCharSignedness "arm" "windows" = "signed" ∧
    zigTargetCCharSignedness "arm" "opengl" = "signed" ∧
    zigTargetCCharSignedness "arm" "unknown_os" = "unsigned" ∧
    zigTargetCMaxIntAlignment "avr" "linux" = 1 ∧
    zigTargetCMaxIntAlignment "x86_16" "linux" = 2 ∧
    zigTargetCMaxIntAlignment "arc" "linux" = 4 ∧
    zigTargetCMaxIntAlignment "x86" "linux" = 4 ∧
    zigTargetCMaxIntAlignment "x86" "windows" = 8 ∧
    zigTargetCMaxIntAlignment "arm" "linux" = 8 ∧
    zigTargetCMaxIntAlignment "x86_64" "linux" = 16 ∧
    zigTargetCMaxIntAlignment "unknown_arch" "linux" = 8 := by
  repeat' apply And.intro
  all_goals first
    | decide
    | (intro a
       unfold zigTargetStackGrowth
       by_cases h : a = "hppa" ∨ a = "hppa64" ∨ a = "spork8"
       · rw [ite_eq_left h]
         constructor
         · intro _; exact h
         · intro _; rfl
       · rw [ite_eq_right h]
         constructor
         · intro hbad; exact absurd hbad (by decide)
         · intro hmem; exact absurd hmem h)

/-- Windows version helpers (`zigtarget.x:2709-2732, 2895-2898`). -/
structure ZigTargetWindowsVersion where
  major : Int
  minor : Int
  build : Int
  deriving DecidableEq, Repr

def zigTargetSplitOn (sep : Nat) : Str → List Str
  | [] => [[]]
  | x :: xs =>
      if x = sep then [] :: zigTargetSplitOn sep xs
      else
        match zigTargetSplitOn sep xs with
        | [] => [[x]]
        | y :: ys => (x :: y) :: ys

def zigTargetParseUintI (text : Str) : Int :=
  match text with
  | [] => -1
  | _ =>
      let rec go (acc : Nat) : Str → Option Nat
        | [] => some acc
        | c :: rest =>
            if 48 ≤ c ∧ c ≤ 57 then go (acc * 10 + (c - 48)) rest
            else none
      match go 0 text with
      | some v => Int.ofNat v
      | none => -1

def zigTargetWindowsVersionParse (text : Str) : ZigTargetWindowsVersion :=
  let parts := zigTargetSplitOn 46 text
  let major := match parts with | p :: _ => zigTargetParseUintI p | [] => 0
  let minor := match parts with | _ :: p :: _ => zigTargetParseUintI p | _ => 0
  let build := match parts with | _ :: _ :: p :: _ => zigTargetParseUintI p | _ => 0
  { major := major, minor := minor, build := build }

def zigTargetWindowsVersionFormat (v : ZigTargetWindowsVersion) : Str :=
  decInt v.major ++ S "." ++ decInt v.minor ++ S "." ++ decInt v.build

def zigTargetWindowsVersionIsAtLeast (v minimum : ZigTargetWindowsVersion) : Bool :=
  if v.major ≠ minimum.major then decide (minimum.major < v.major)
  else if v.minor ≠ minimum.minor then decide (minimum.minor < v.minor)
  else decide (minimum.build ≤ v.build)

def zigTargetWindowsRangeIncludes
    (minimum maximum v : ZigTargetWindowsVersion) : Bool :=
  zigTargetWindowsVersionIsAtLeast v minimum &&
    zigTargetWindowsVersionIsAtLeast maximum v

def zigTargetWindowsVersionLatest : ZigTargetWindowsVersion :=
  { major := 10, minor := 0, build := 26100 }

def zigTargetWindowsKnownWin10Builds : List Nat :=
  [10240, 10586, 14393, 15063, 16299, 17134, 17763, 18362, 18363, 19041,
   19042, 19043, 19044, 19045, 22000, 22621, 22631]

theorem zigTargetWindowsVersion_spec :
    zigTargetWindowsVersionParse (S "10.0.26100") =
      { major := 10, minor := 0, build := 26100 } ∧
    zigTargetWindowsVersionParse (S "6.1.7601") =
      { major := 6, minor := 1, build := 7601 } ∧
    zigTargetWindowsVersionParse (S "10.0") =
      { major := 10, minor := 0, build := 0 } ∧
    zigTargetWindowsVersionFormat
        { major := 10, minor := 0, build := 26100 } = S "10.0.26100" ∧
    zigTargetWindowsVersionFormat
        { major := 6, minor := 1, build := 7601 } = S "6.1.7601" ∧
    zigTargetWindowsVersionIsAtLeast
        { major := 10, minor := 0, build := 26100 }
        { major := 10, minor := 0, build := 19045 } = true ∧
    zigTargetWindowsVersionIsAtLeast
        { major := 10, minor := 0, build := 19045 }
        { major := 10, minor := 0, build := 26100 } = false ∧
    zigTargetWindowsVersionIsAtLeast
        { major := 11, minor := 0, build := 0 }
        { major := 10, minor := 0, build := 26100 } = true ∧
    zigTargetWindowsVersionIsAtLeast
        { major := 10, minor := 1, build := 0 }
        { major := 10, minor := 0, build := 26100 } = true ∧
    zigTargetWindowsRangeIncludes
        { major := 10, minor := 0, build := 19041 }
        { major := 10, minor := 0, build := 22631 }
        { major := 10, minor := 0, build := 22000 } = true ∧
    zigTargetWindowsRangeIncludes
        { major := 10, minor := 0, build := 19041 }
        { major := 10, minor := 0, build := 22631 }
        { major := 10, minor := 0, build := 26100 } = false ∧
    zigTargetWindowsVersionLatest =
      { major := 10, minor := 0, build := 26100 } ∧
    zigTargetWindowsKnownWin10Builds.length = 17 ∧
    zigTargetWindowsKnownWin10Builds.Nodup ∧
    10240 ∈ zigTargetWindowsKnownWin10Builds ∧
    22631 ∈ zigTargetWindowsKnownWin10Builds := by
  repeat' apply And.intro
  all_goals decide

theorem zigTargetWindowsVersion_order_spec :
    (∀ v, zigTargetWindowsVersionIsAtLeast v v = true) ∧
    (∀ a b, zigTargetWindowsRangeIncludes a b a = true ↔
      zigTargetWindowsVersionIsAtLeast b a = true) := by
  constructor
  · intro v
    unfold zigTargetWindowsVersionIsAtLeast
    rw [ite_eq_right (by intro h; exact h rfl)]
    rw [ite_eq_right (by intro h; exact h rfl)]
    exact decide_eq_true (Int.le_refl v.build)
  · intro a b
    have hself : zigTargetWindowsVersionIsAtLeast a a = true := by
      unfold zigTargetWindowsVersionIsAtLeast
      rw [ite_eq_right (by intro h; exact h rfl)]
      rw [ite_eq_right (by intro h; exact h rfl)]
      exact decide_eq_true (Int.le_refl a.build)
    unfold zigTargetWindowsRangeIncludes
    rw [hself]
    simp only [Bool.true_and]

def zigTargetDynamicLinkerGet (os arch : String) : String :=
  if zigTargetOsIsDarwin os = true then
    (if arch = "aarch64" ∨ arch = "x86_64" then "/usr/lib/dyld" else "")
  else if os = "linux" then
    (if arch = "x86_64" then "/lib64/ld-linux-x86-64.so.2"
     else if arch = "aarch64" then "/lib/ld-linux-aarch64.so.1"
     else if arch = "x86" then "/lib/ld-linux.so.2"
     else if arch = "riscv64" then "/lib/ld-linux-riscv64-lp64d.so.1"
     else if arch = "riscv32" then "/lib/ld-linux-riscv32-ilp32d.so.1"
     else if arch = "powerpc64le" then "/lib64/ld64.so.2"
     else if arch = "powerpc64" then "/lib64/ld64.so.1"
     else if arch = "s390x" then "/lib/ld64.so.1"
     else if arch = "sparc64" then "/lib64/ld-linux.so.2"
     else if arch = "sparc" ∨ arch = "alpha" then "/lib/ld-linux.so.2"
     else if arch = "loongarch64" then "/lib64/ld-linux-loongarch-lp64d.so.1"
     else if arch = "mips" ∨ arch = "mipsel" then "/lib/ld.so.1"
     else if arch = "mips64" ∨ arch = "mips64el" then "/lib64/ld.so.1"
     else "")
  else if os = "serenity" then
    (if arch = "aarch64" ∨ arch = "riscv64" ∨ arch = "x86_64"
     then "/usr/lib/Loader.so" else "")
  else if os = "dragonfly" then
    (if arch = "x86_64" then "/libexec/ld-elf.so.2" else "")
  else if os = "freebsd" then
    (if arch = "arm" ∨ arch = "aarch64" ∨ arch = "powerpc" ∨
        arch = "powerpc64" ∨ arch = "powerpc64le" ∨ arch = "riscv64" ∨
        arch = "x86" ∨ arch = "x86_64"
     then "/libexec/ld-elf.so.1" else "")
  else if os = "netbsd" then
    (if arch = "alpha" ∨ arch = "arm" ∨ arch = "armeb" ∨ arch = "aarch64" ∨
        arch = "aarch64_be" ∨ arch = "hppa" ∨ arch = "m68k" ∨ arch = "mips" ∨
        arch = "mipsel" ∨ arch = "mips64" ∨ arch = "mips64el" ∨
        arch = "powerpc" ∨ arch = "riscv32" ∨ arch = "riscv64" ∨
        arch = "sh" ∨ arch = "sheb" ∨ arch = "sparc" ∨ arch = "sparc64" ∨
        arch = "x86" ∨ arch = "x86_64"
     then "/libexec/ld.elf_so" else "")
  else if os = "openbsd" then
    (if arch = "alpha" ∨ arch = "arm" ∨ arch = "aarch64" ∨ arch = "hppa" ∨
        arch = "m88k" ∨ arch = "mips64" ∨ arch = "mips64el" ∨
        arch = "powerpc" ∨ arch = "powerpc64" ∨ arch = "riscv64" ∨
        arch = "sh" ∨ arch = "sparc64" ∨ arch = "x86" ∨ arch = "x86_64"
     then "/usr/libexec/ld.so" else "")
  else ""

structure ZigTargetDynamicLinker where
  kind : String
  path : String
  deriving DecidableEq, Repr

def zigTargetDynamicLinkerInit (path : String) : ZigTargetDynamicLinker :=
  { kind := "path", path := path }
def zigTargetDynamicLinkerNone : ZigTargetDynamicLinker :=
  { kind := "none", path := "" }
def zigTargetDynamicLinkerStandard (os arch : String) : ZigTargetDynamicLinker :=
  { kind := "path", path := zigTargetDynamicLinkerGet os arch }
def zigTargetDynamicLinkerKind (l : ZigTargetDynamicLinker) : String := l.kind
def zigTargetDynamicLinkerEql (a b : ZigTargetDynamicLinker) : Bool :=
  decide (a.kind = b.kind ∧ a.path = b.path)
def zigTargetDynamicLinkerSet (path : String) : ZigTargetDynamicLinker :=
  { kind := "path", path := path }

theorem zigTargetDynamicLinker_spec :
    zigTargetDynamicLinkerGet "macos" "aarch64" = "/usr/lib/dyld" ∧
    zigTargetDynamicLinkerGet "ios" "x86_64" = "/usr/lib/dyld" ∧
    zigTargetDynamicLinkerGet "macos" "x86" = "" ∧
    zigTargetDynamicLinkerGet "linux" "x86_64" = "/lib64/ld-linux-x86-64.so.2" ∧
    zigTargetDynamicLinkerGet "linux" "aarch64" = "/lib/ld-linux-aarch64.so.1" ∧
    zigTargetDynamicLinkerGet "linux" "x86" = "/lib/ld-linux.so.2" ∧
    zigTargetDynamicLinkerGet "linux" "riscv64" =
      "/lib/ld-linux-riscv64-lp64d.so.1" ∧
    zigTargetDynamicLinkerGet "linux" "s390x" = "/lib/ld64.so.1" ∧
    zigTargetDynamicLinkerGet "linux" "loongarch64" =
      "/lib64/ld-linux-loongarch-lp64d.so.1" ∧
    zigTargetDynamicLinkerGet "linux" "mips64" = "/lib64/ld.so.1" ∧
    zigTargetDynamicLinkerGet "linux" "unknown_arch" = "" ∧
    zigTargetDynamicLinkerGet "serenity" "riscv64" = "/usr/lib/Loader.so" ∧
    zigTargetDynamicLinkerGet "dragonfly" "x86_64" =
      "/libexec/ld-elf.so.2" ∧
    zigTargetDynamicLinkerGet "freebsd" "riscv64" =
      "/libexec/ld-elf.so.1" ∧
    zigTargetDynamicLinkerGet "netbsd" "x86_64" = "/libexec/ld.elf_so" ∧
    zigTargetDynamicLinkerGet "openbsd" "x86_64" = "/usr/libexec/ld.so" ∧
    zigTargetDynamicLinkerGet "unknown_os" "x86_64" = "" ∧
    zigTargetDynamicLinkerKind (zigTargetDynamicLinkerInit "p") = "path" ∧
    zigTargetDynamicLinkerKind zigTargetDynamicLinkerNone = "none" ∧
    zigTargetDynamicLinkerKind (zigTargetDynamicLinkerStandard "linux" "x86_64") =
      "path" ∧
    zigTargetDynamicLinkerSet "q" = zigTargetDynamicLinkerInit "q" ∧
    (zigTargetDynamicLinkerEql (zigTargetDynamicLinkerInit "p")
      (zigTargetDynamicLinkerInit "p") = true) ∧
    (zigTargetDynamicLinkerEql (zigTargetDynamicLinkerInit "p")
      (zigTargetDynamicLinkerInit "q") = false) ∧
    (zigTargetDynamicLinkerEql zigTargetDynamicLinkerNone
      (zigTargetDynamicLinkerInit "") = false) ∧
    (∀ a b, zigTargetDynamicLinkerEql a b = true ↔
      (a.kind = b.kind ∧ a.path = b.path)) := by
  repeat' apply And.intro
  all_goals first
    | decide
    | (intro a b
       unfold zigTargetDynamicLinkerEql
       exact decide_eq_true_iff)

/-! ### Target query parsing/formatting and version-range helpers -/

structure ZigTargetQueryF where
  arch : Str
  os : Str
  abi : Str
  cpuModel : Str
  osVersionMin : Str
  osVersionMax : Str
  glibcVersion : Str
  deriving DecidableEq, Repr

def zigTargetQueryParse (triple : Str) : ZigTargetQueryF :=
  let parts := zigTargetSplitOn 45 triple
  let arch := match parts with | p :: _ => p | [] => S "native"
  let os := match parts with | _ :: p :: _ => p | _ => S "native"
  let abi := match parts with | _ :: _ :: p :: _ => p | _ => S "none"
  { arch := arch, os := os, abi := abi, cpuModel := S "baseline",
    osVersionMin := [], osVersionMax := [], glibcVersion := [] }

def zigTargetQueryZigTriple (q : ZigTargetQueryF) : Str :=
  if q.arch = S "native" ∧ q.os = S "native" ∧ q.abi = S "none" then S "native"
  else q.arch ++ S "-" ++ q.os ++ S "-" ++ q.abi

def zigTargetQuerySerializeCpu (q : ZigTargetQueryF) : Str :=
  if 0 < q.cpuModel.length ∧ q.cpuModel ≠ S "baseline" then
    q.arch ++ S "-" ++ q.cpuModel
  else q.arch

def zigTargetQueryIsNativeTriple (q : ZigTargetQueryF) : Bool :=
  decide (q.arch = S "native" ∧ q.os = S "native")
def zigTargetQueryIsNativeCpu (q : ZigTargetQueryF) : Bool :=
  decide (q.arch = S "native")
def zigTargetQueryIsNativeOs (q : ZigTargetQueryF) : Bool :=
  decide (q.os = S "native")
def zigTargetQueryIsNativeAbi (q : ZigTargetQueryF) : Bool :=
  decide (q.abi = S "none" ∨ q.abi = S "native")
def zigTargetQueryIsNative (q : ZigTargetQueryF) : Bool :=
  zigTargetQueryIsNativeTriple q && zigTargetQueryIsNativeCpu q &&
  zigTargetQueryIsNativeOs q && zigTargetQueryIsNativeAbi q
def zigTargetQueryCanDetectLibc (q : ZigTargetQueryF) : Bool :=
  decide (q.os = S "linux" ∨ q.os = S "freebsd")
def zigTargetQueryEql (a b : ZigTargetQueryF) : Bool :=
  decide (a.arch = b.arch ∧ a.os = b.os ∧ a.abi = b.abi ∧
    a.cpuModel = b.cpuModel ∧ a.osVersionMin = b.osVersionMin ∧
    a.osVersionMax = b.osVersionMax ∧ a.glibcVersion = b.glibcVersion)
def zigTargetQueryFromTarget (arch os abi : Str) : ZigTargetQueryF :=
  { arch := arch, os := os, abi := abi, cpuModel := S "baseline",
    osVersionMin := [], osVersionMax := [], glibcVersion := [] }
def zigTargetQueryParseCpuArch (text : Str) : Str := text
def zigTargetQueryParseVersion (text : Str) :
    ZigTargetWindowsVersion := zigTargetWindowsVersionParse text
def zigTargetQuerySerializeCpuAlloc (q : ZigTargetQueryF) : Str :=
  zigTargetQuerySerializeCpu q
def zigTargetQueryAllocDescription (q : ZigTargetQueryF) : Str :=
  zigTargetQueryZigTriple q

def zigTargetVersionRangeTag (os : String) : String :=
  if os ∈ ["linux", "freebsd", "netbsd", "openbsd", "dragonfly"] then "semver"
  else if os = "windows" then "windows"
  else "none"

structure ZigTargetOsVersionRangeF where
  minimum : Str
  maximum : Str
  hasMinimum : Bool
  hasMaximum : Bool
  deriving DecidableEq, Repr

structure ZigTargetOsF where
  tag : Str
  version : Str
  deriving DecidableEq, Repr

def zigTargetOsVersionRange (minimum maximum : Str) : ZigTargetOsVersionRangeF :=
  { minimum := minimum, maximum := maximum,
    hasMinimum := decide (minimum.length > 0),
    hasMaximum := decide (maximum.length > 0) }
def zigTargetOsVersionRangeDefault : ZigTargetOsVersionRangeF :=
  { minimum := [], maximum := [], hasMinimum := false, hasMaximum := false }
def zigTargetDefaultVersionRange (os _arch _abi : Str) : ZigTargetOsF :=
  { tag := os, version := [] }

theorem zigTargetQuery_spec :
    (zigTargetQueryParse (S "x86_64-linux-gnu")).arch = S "x86_64" ∧
    (zigTargetQueryParse (S "x86_64-linux-gnu")).os = S "linux" ∧
    (zigTargetQueryParse (S "x86_64-linux-gnu")).abi = S "gnu" ∧
    (zigTargetQueryParse (S "x86_64-linux-gnu")).cpuModel = S "baseline" ∧
    (zigTargetQueryParse (S "x86_64-linux-gnu")).osVersionMin = [] ∧
    (zigTargetQueryParse (S "x86_64-linux-gnu")).glibcVersion = [] ∧
    (zigTargetQueryParse (S "aarch64-macos")).arch = S "aarch64" ∧
    (zigTargetQueryParse (S "aarch64-macos")).os = S "macos" ∧
    (zigTargetQueryParse (S "aarch64-macos")).abi = S "none" ∧
    (zigTargetQueryParse (S "native-native-none")).arch = S "native" ∧
    (zigTargetQueryParse (S "native-native-none")).os = S "native" ∧
    (zigTargetQueryParse (S "native-native-none")).abi = S "none" ∧
    (zigTargetQueryParse (S "x86_64-windows-msvc")).abi = S "msvc" ∧
    zigTargetQueryZigTriple
        { arch := S "x86_64", os := S "linux", abi := S "gnu",
          cpuModel := S "baseline", osVersionMin := [], osVersionMax := [],
          glibcVersion := [] } = S "x86_64-linux-gnu" ∧
    zigTargetQueryZigTriple
        { arch := S "native", os := S "native", abi := S "none",
          cpuModel := S "baseline", osVersionMin := [], osVersionMax := [],
          glibcVersion := [] } = S "native" ∧
    zigTargetQuerySerializeCpu
        { arch := S "x86_64", os := S "linux", abi := S "gnu",
          cpuModel := S "baseline", osVersionMin := [], osVersionMax := [],
          glibcVersion := [] } = S "x86_64" ∧
    zigTargetQuerySerializeCpu
        { arch := S "x86_64", os := S "linux", abi := S "gnu",
          cpuModel := S "znver4", osVersionMin := [], osVersionMax := [],
          glibcVersion := [] } = S "x86_64-znver4" ∧
    zigTargetQuerySerializeCpu
        { arch := S "x86_64", os := S "linux", abi := S "gnu",
          cpuModel := [], osVersionMin := [], osVersionMax := [],
          glibcVersion := [] } = S "x86_64" ∧
    zigTargetQueryIsNativeTriple
        (zigTargetQueryParse (S "native-native-none")) = true ∧
    zigTargetQueryIsNative
        (zigTargetQueryParse (S "native-native-none")) = true ∧
    zigTargetQueryIsNative
        (zigTargetQueryParse (S "x86_64-linux-gnu")) = false ∧
    zigTargetQueryIsNativeAbi
        { arch := S "x86_64", os := S "linux", abi := S "native",
          cpuModel := S "baseline", osVersionMin := [], osVersionMax := [],
          glibcVersion := [] } = true ∧
    zigTargetQueryCanDetectLibc
        (zigTargetQueryParse (S "x86_64-linux-musl")) = true ∧
    zigTargetQueryCanDetectLibc
        (zigTargetQueryParse (S "x86_64-freebsd-none")) = true ∧
    zigTargetQueryCanDetectLibc
        (zigTargetQueryParse (S "x86_64-windows-gnu")) = false ∧
    zigTargetQueryEql
        (zigTargetQueryFromTarget (S "x86_64") (S "linux") (S "gnu"))
        (zigTargetQueryParse (S "x86_64-linux-gnu")) = true ∧
    zigTargetQueryEql
        (zigTargetQueryFromTarget (S "x86_64") (S "linux") (S "gnu"))
        (zigTargetQueryFromTarget (S "x86_64") (S "linux") (S "musl")) = false ∧
    zigTargetQuerySerializeCpuAlloc
        (zigTargetQueryParse (S "x86_64-linux-gnu")) = S "x86_64" ∧
    zigTargetQueryAllocDescription
        (zigTargetQueryParse (S "x86_64-linux-gnu")) = S "x86_64-linux-gnu" ∧
    zigTargetQueryParseCpuArch (S "znver4") = S "znver4" ∧
    zigTargetQueryParseVersion (S "10.0.26100") =
      { major := 10, minor := 0, build := 26100 } ∧
    zigTargetVersionRangeTag "linux" = "semver" ∧
    zigTargetVersionRangeTag "freebsd" = "semver" ∧
    zigTargetVersionRangeTag "windows" = "windows" ∧
    zigTargetVersionRangeTag "macos" = "none" ∧
    (zigTargetOsVersionRange (S "1.0") []).hasMinimum = true ∧
    (zigTargetOsVersionRange (S "1.0") []).hasMaximum = false ∧
    zigTargetOsVersionRangeDefault = { minimum := [], maximum := [], hasMinimum := false, hasMaximum := false } ∧
    (zigTargetDefaultVersionRange (S "linux") (S "x86_64") (S "musl")).tag =
      S "linux" ∧
    (zigTargetDefaultVersionRange (S "linux") (S "x86_64") (S "musl")).version =
      [] := by
  repeat' apply And.intro
  all_goals decide

theorem zigTargetQuery_laws (q : ZigTargetQueryF) :
    ((q.arch = S "native" ∧ q.os = S "native" ∧ q.abi = S "none") →
      zigTargetQueryZigTriple q = S "native") ∧
    (¬ (q.arch = S "native" ∧ q.os = S "native" ∧ q.abi = S "none") →
      zigTargetQueryZigTriple q =
        q.arch ++ S "-" ++ q.os ++ S "-" ++ q.abi ∧
      (zigTargetQueryZigTriple q).length =
        q.arch.length + q.os.length + q.abi.length + 2) ∧
    ((q.cpuModel = [] ∨ q.cpuModel = S "baseline") →
      zigTargetQuerySerializeCpu q = q.arch) ∧
    (q.cpuModel ≠ [] → q.cpuModel ≠ S "baseline" →
      zigTargetQuerySerializeCpu q = q.arch ++ S "-" ++ q.cpuModel ∧
      (zigTargetQuerySerializeCpu q).length =
        q.arch.length + 1 + q.cpuModel.length) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold zigTargetQueryZigTriple
    rw [ite_eq_left h]
  · intro h
    unfold zigTargetQueryZigTriple
    rw [ite_eq_right h]
    constructor
    · rfl
    · simp [S]
      omega
  · intro h
    unfold zigTargetQuerySerializeCpu
    have hcond : ¬ (0 < q.cpuModel.length ∧ q.cpuModel ≠ S "baseline") := by
      rcases h with h0 | hb
      · rw [h0]; simp
      · rw [hb]; simp
    rw [ite_eq_right hcond]
  · intro h0 hb
    unfold zigTargetQuerySerializeCpu
    have hcond : 0 < q.cpuModel.length ∧ q.cpuModel ≠ S "baseline" := by
      constructor
      · cases hq : q.cpuModel with
        | nil => exact absurd hq h0
        | cons _ _ => simp
      · exact hb
    rw [ite_eq_left hcond]
    constructor
    · rfl
    · simp [S]
      omega

theorem zigTargetQueryEql_laws (a b : ZigTargetQueryF) :
    zigTargetQueryEql a b = true ↔
      (a.arch = b.arch ∧ a.os = b.os ∧ a.abi = b.abi ∧
       a.cpuModel = b.cpuModel ∧ a.osVersionMin = b.osVersionMin ∧
       a.osVersionMax = b.osVersionMax ∧ a.glibcVersion = b.glibcVersion) := by
  unfold zigTargetQueryEql
  exact decide_eq_true_iff

/-! ### ELF/COFF machine maps and address-space support -/

def zigTargetElfMachinePairs : List (String × Nat) :=
  [("aarch64", 183), ("aarch64_be", 183), ("alpha", 36902), ("amdgcn", 224),
   ("arc", 195), ("arceb", 195), ("arm", 40), ("armeb", 40), ("thumb", 40),
   ("thumbeb", 40), ("avr", 83), ("bpfeb", 247), ("bpfel", 247),
   ("csky", 252), ("ez80", 220), ("hexagon", 164), ("hppa", 15),
   ("hppa64", 15), ("kalimba", 219), ("kvx", 256), ("lanai", 244),
   ("loongarch32", 258), ("loongarch64", 258), ("m68k", 4), ("m88k", 5),
   ("microblaze", 189), ("microblazeel", 189), ("mips", 8), ("mipsel", 8),
   ("mips64", 8), ("mips64el", 8), ("msp430", 105), ("or1k", 92),
   ("powerpc", 20), ("powerpcle", 20), ("powerpc64", 21),
   ("powerpc64le", 21), ("propeller", 20594), ("riscv32", 243),
   ("riscv32be", 243), ("riscv64", 243), ("riscv64be", 243), ("s390x", 22),
   ("sh", 42), ("sheb", 42), ("sparc", 2), ("sparc64", 43), ("ve", 251),
   ("x86", 3), ("x86_16", 3), ("x86_64", 62), ("xcore", 203),
   ("xtensa", 94), ("xtensaeb", 94)]

def zigTargetCoffMachinePairs : List (String × Nat) :=
  [("alpha", 644), ("arm", 448), ("thumb", 452), ("aarch64", 43620),
   ("loongarch32", 25138), ("loongarch64", 25188), ("mips", 352),
   ("mipsel", 354), ("mips64el", 358), ("powerpcle", 496),
   ("riscv32", 20530), ("riscv64", 20580), ("sh", 418), ("x86", 332),
   ("x86_16", 332), ("x86_64", 34404)]

def zigTargetLookupNat (pairs : List (String × Nat)) (key : String) : Nat :=
  match pairs.find? (fun p => p.1 == key) with
  | some p => p.2
  | none => 0

def zigTargetElfMachine (arch : String) : Nat :=
  zigTargetLookupNat zigTargetElfMachinePairs arch

def zigTargetCoffMachine (arch : String) : Nat :=
  zigTargetLookupNat zigTargetCoffMachinePairs arch

def zigTargetSupportsAddressSpace (arch space : String) : Bool :=
  if space ∈ ["generic", "global", "constant", "local", "shared"] then true
  else if space ∈ ["fs", "gs", "ss"] then
    decide (arch ∈ ["x86", "x86_16", "x86_64"])
  else if space = "far" then decide (arch = "x86_16")
  else if space ∈ ["flash", "flash1", "flash2", "flash3", "flash4", "flash5"] then
    decide (arch = "avr")
  else if space ∈ ["cog", "hub", "lut"] then decide (arch = "propeller")
  else false

theorem zigTargetMachineTables_spec :
    zigTargetElfMachinePairs.length = 54 ∧
    zigTargetElfMachinePairs.Nodup ∧
    (zigTargetElfMachinePairs.map (fun p => p.1)).Nodup ∧
    (zigTargetElfMachinePairs.map (fun p => p.1)).length = 54 ∧
    zigTargetElfMachinePairs.all
      (fun p => decide (p.1 ∈ zigTargetArchTags)) = true ∧
    zigTargetCoffMachinePairs.length = 16 ∧
    zigTargetCoffMachinePairs.Nodup ∧
    (zigTargetCoffMachinePairs.map (fun p => p.1)).Nodup ∧
    zigTargetCoffMachinePairs.all
      (fun p => decide (p.1 ∈ zigTargetArchTags)) = true ∧
    zigTargetElfMachine "aarch64" = 183 ∧
    zigTargetElfMachine "aarch64_be" = 183 ∧
    zigTargetElfMachine "alpha" = 36902 ∧
    zigTargetElfMachine "arm" = 40 ∧
    zigTargetElfMachine "thumbeb" = 40 ∧
    zigTargetElfMachine "avr" = 83 ∧
    zigTargetElfMachine "bpfel" = 247 ∧
    zigTargetElfMachine "hppa64" = 15 ∧
    zigTargetElfMachine "loongarch64" = 258 ∧
    zigTargetElfMachine "mips64el" = 8 ∧
    zigTargetElfMachine "propeller" = 20594 ∧
    zigTargetElfMachine "riscv64be" = 243 ∧
    zigTargetElfMachine "sparc" = 2 ∧
    zigTargetElfMachine "sparc64" = 43 ∧
    zigTargetElfMachine "x86" = 3 ∧
    zigTargetElfMachine "x86_16" = 3 ∧
    zigTargetElfMachine "x86_64" = 62 ∧
    zigTargetElfMachine "xtensaeb" = 94 ∧
    zigTargetElfMachine "spirv32" = 0 ∧
    zigTargetElfMachine "unknown_arch" = 0 ∧
    zigTargetCoffMachine "alpha" = 644 ∧
    zigTargetCoffMachine "arm" = 448 ∧
    zigTargetCoffMachine "thumb" = 452 ∧
    zigTargetCoffMachine "aarch64" = 43620 ∧
    zigTargetCoffMachine "loongarch32" = 25138 ∧
    zigTargetCoffMachine "loongarch64" = 25188 ∧
    zigTargetCoffMachine "mips" = 352 ∧
    zigTargetCoffMachine "mipsel" = 354 ∧
    zigTargetCoffMachine "mips64el" = 358 ∧
    zigTargetCoffMachine "powerpcle" = 496 ∧
    zigTargetCoffMachine "riscv32" = 20530 ∧
    zigTargetCoffMachine "riscv64" = 20580 ∧
    zigTargetCoffMachine "sh" = 418 ∧
    zigTargetCoffMachine "x86" = 332 ∧
    zigTargetCoffMachine "x86_16" = 332 ∧
    zigTargetCoffMachine "x86_64" = 34404 ∧
    zigTargetCoffMachine "aarch64_be" = 0 ∧
    (zigTargetElfMachine "x86" = zigTargetElfMachine "x86_16") ∧
    (zigTargetCoffMachine "x86" = zigTargetCoffMachine "x86_16") ∧
    zigTargetSupportsAddressSpace "x86_64" "generic" = true ∧
    zigTargetSupportsAddressSpace "avr" "flash4" = true ∧
    zigTargetSupportsAddressSpace "x86_64" "fs" = true ∧
    zigTargetSupportsAddressSpace "arm" "fs" = false ∧
    zigTargetSupportsAddressSpace "x86_16" "far" = true ∧
    zigTargetSupportsAddressSpace "x86_64" "far" = false ∧
    zigTargetSupportsAddressSpace "propeller" "cog" = true ∧
    zigTargetSupportsAddressSpace "propeller" "lut" = true ∧
    zigTargetSupportsAddressSpace "avr" "cog" = false ∧
    zigTargetSupportsAddressSpace "x86_64" "unknown_space" = false := by
  repeat' apply And.intro
  all_goals decide

/-! ### Feature-set extras and CPU record helpers -/

def zigTargetFeatureSetHasS (features : List String) (name : String) : Bool :=
  decide (name ∈ features)

def zigTargetFeatureSetHasAllS (features names : List String) : Bool :=
  names.all (fun n => zigTargetFeatureSetHasS features n)

def zigTargetFeatureSetRemoveSet (first second : List String) : List String :=
  first.filter (fun x => decide (x ∉ second))

def zigTargetFeatureSetAsBytes (features : List String) : List Nat :=
  features.map (fun s => s.length % 256)

def zigTargetFeatureSetCount (features : List String) : Nat := features.length
def zigTargetFeatureSetIsEmpty (features : List String) : Bool :=
  decide (features.length = 0)
def zigTargetFeatureSetIsSuperSetOf (first second : List String) : Bool :=
  zigTargetFeatureSetHasAllS first second
def zigTargetFeatureSetByteCount (features : List String) : Nat := features.length
def zigTargetFeatureSetUsizeCount (features : List String) : Nat := features.length

def zigTargetFeatureSetPushUnique (acc : List String) (x : String) : List String :=
  if x ∈ acc then acc else acc ++ [x]

def zigTargetFeatureSetUnion (first second : List String) : List String :=
  second.foldl zigTargetFeatureSetPushUnique
    (first.foldl zigTargetFeatureSetPushUnique [])

def zigTargetFeatureSetAddFeatureSet (first second : List String) : List String :=
  zigTargetFeatureSetUnion first second

structure ZigTargetCpuModelF where
  arch : String
  name : String
  features : List String
  deriving DecidableEq, Repr

structure ZigTargetCpuF where
  arch : String
  model : ZigTargetCpuModelF
  features : List String
  deriving DecidableEq, Repr

def zigTargetCpuModelToCpu (m : ZigTargetCpuModelF) : ZigTargetCpuF :=
  { arch := m.arch, model := m, features := m.features }
def zigTargetCpuBaseline (arch : String) : ZigTargetCpuF :=
  { arch := arch,
    model := { arch := arch, name := "baseline", features := [] },
    features := [] }
def zigTargetCpuModelGeneric (arch : String) : ZigTargetCpuModelF :=
  { arch := arch, name := "generic", features := [] }
def zigTargetCpuModelBaseline (arch : String) : ZigTargetCpuModelF :=
  { arch := arch, name := "baseline", features := [] }
def zigTargetCpuModelEql (a b : ZigTargetCpuModelF) : Bool :=
  decide (a.arch = b.arch ∧ a.name = b.name)
def zigTargetCpuHas (cpu : ZigTargetCpuF) (feature : String) : Bool :=
  zigTargetFeatureSetHasS cpu.features feature

theorem zigTargetFeatureSetExtras_spec :
    zigTargetFeatureSetUnion ["a", "a", "b"] ["b", "c", "a"] = ["a", "b", "c"] ∧
    zigTargetFeatureSetUnion [] ["x", "x"] = ["x"] ∧
    zigTargetFeatureSetUnion ["x"] [] = ["x"] ∧
    zigTargetFeatureSetAddFeatureSet ["a"] ["b"] = ["a", "b"] ∧
    zigTargetFeatureSetRemoveSet ["a", "b", "a", "c"] ["a"] = ["b", "c"] ∧
    zigTargetFeatureSetRemoveSet ["a", "b"] [] = ["a", "b"] ∧
    zigTargetFeatureSetRemoveSet [] ["a"] = [] ∧
    zigTargetFeatureSetAsBytes ["ab", "abc"] = [2, 3] ∧
    zigTargetFeatureSetAsBytes [] = [] ∧
    zigTargetFeatureSetCount ["a", "b"] = 2 ∧
    zigTargetFeatureSetIsEmpty [] = true ∧
    zigTargetFeatureSetIsEmpty ["a"] = false ∧
    zigTargetFeatureSetIsSuperSetOf ["a", "b", "c"] ["a", "c"] = true ∧
    zigTargetFeatureSetIsSuperSetOf ["a"] ["a", "b"] = false ∧
    zigTargetFeatureSetByteCount ["a", "b"] = 2 ∧
    zigTargetFeatureSetUsizeCount ["a", "b"] = 2 ∧
    zigTargetCpuModelToCpu
        { arch := "x86_64", name := "znver4", features := ["avx2"] } =
      { arch := "x86_64",
        model := { arch := "x86_64", name := "znver4", features := ["avx2"] },
        features := ["avx2"] } ∧
    zigTargetCpuBaseline "x86_64" =
      { arch := "x86_64",
        model := { arch := "x86_64", name := "baseline", features := [] },
        features := [] } ∧
    zigTargetCpuModelGeneric "x86_64" =
      { arch := "x86_64", name := "generic", features := [] } ∧
    zigTargetCpuModelBaseline "x86_64" =
      { arch := "x86_64", name := "baseline", features := [] } ∧
    zigTargetCpuModelEql
        { arch := "x86_64", name := "znver4", features := ["avx2"] }
        { arch := "x86_64", name := "znver4", features := [] } = true ∧
    zigTargetCpuModelEql
        { arch := "x86_64", name := "znver4", features := [] }
        { arch := "x86_64", name := "znver5", features := [] } = false ∧
    zigTargetCpuHas
        { arch := "x86_64",
          model := { arch := "x86_64", name := "baseline", features := [] },
          features := ["avx2"] } "avx2" = true ∧
    zigTargetCpuHas
        { arch := "x86_64",
          model := { arch := "x86_64", name := "baseline", features := [] },
          features := ["avx2"] } "sse4" = false := by
  repeat' apply And.intro
  all_goals decide

theorem zigTargetFeatureSetExtras_laws (first second : List String) :
    (∀ x, x ∈ zigTargetFeatureSetRemoveSet first second ↔
      x ∈ first ∧ x ∉ second) ∧
    (zigTargetFeatureSetRemoveSet first second).length ≤ first.length ∧
    (zigTargetFeatureSetAsBytes first).length = first.length ∧
    (∀ b ∈ zigTargetFeatureSetAsBytes first, b < 256) ∧
    (zigTargetFeatureSetIsSuperSetOf first second = true ↔
      ∀ x ∈ second, x ∈ first) ∧
    (zigTargetFeatureSetIsEmpty first = true ↔ first = []) ∧
    zigTargetFeatureSetCount first = first.length ∧
    zigTargetFeatureSetByteCount first = first.length ∧
    zigTargetFeatureSetUsizeCount first = first.length ∧
    (zigTargetCpuModelEql ⟨toString first.length, toString second.length, first⟩
        ⟨toString first.length, toString second.length, second⟩ = true) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, rfl, rfl, rfl, ?_⟩
  · intro x
    unfold zigTargetFeatureSetRemoveSet
    rw [List.mem_filter]
    simp
  · unfold zigTargetFeatureSetRemoveSet
    exact List.length_filter_le _ _
  · unfold zigTargetFeatureSetAsBytes
    exact List.length_map _
  · intro b hb
    unfold zigTargetFeatureSetAsBytes at hb
    rcases List.mem_map.mp hb with ⟨s, _, rfl⟩
    exact Nat.mod_lt _ (by decide)
  · unfold zigTargetFeatureSetIsSuperSetOf zigTargetFeatureSetHasAllS
    rw [List.all_eq_true]
    constructor
    · intro h x hx
      exact decide_eq_true_iff.mp (h x hx)
    · intro h x hx
      exact decide_eq_true_iff.mpr (h x hx)
  · unfold zigTargetFeatureSetIsEmpty
    rw [decide_eq_true_iff, List.length_eq_zero_iff]
  · unfold zigTargetCpuModelEql
    exact decide_eq_true (by simp)

/-! =========================================================================
   zigbuild — build graph/step/module, compile/run options, manifests
   ========================================================================= -/

structure BuildTargetQueryM where
  arch : String
  os : String
  abi : String
  cpuModel : String
  deriving DecidableEq, Repr

structure BuildStepM where
  id : Nat
  name : String
  kind : String
  dependencies : List String
  done : Bool
  status : String
  deriving DecidableEq, Repr

structure BuildModuleM where
  name : String
  rootSourceFile : String
  target : BuildTargetQueryM
  optimize : String
  imports : List String
  includeDirs : List String
  cMacros : List String
  cSourceFiles : List String
  cFlags : List String
  assemblyFiles : List String
  linkObjects : List String
  systemLibraries : List String
  frameworks : List String
  rpaths : List String
  optionsValues : List String
  linkLibc : Bool
  deriving DecidableEq, Repr

structure BuildGraphM where
  name : String
  steps : List BuildStepM
  modules : List BuildModuleM
  nextId : Nat
  installStep : String
  uninstallStep : String
  strings : List String
  packageHash : String
  deriving DecidableEq, Repr

structure BuildCompileStepM where
  step : BuildStepM
  kind : String
  rootModule : BuildModuleM
  outputPath : String
  emittedDir : String
  version : String
  verboseCc : Bool
  verboseLink : Bool
  linkage : String
  useLlvm : Bool
  strip : Bool
  bundleCompilerRt : Bool
  forceUndefinedSymbols : List String
  libCFiles : List String
  linkerScripts : List String
  versionScripts : List String
  installedHeaders : List String
  installedHeaderDirs : List String
  installedConfigHeaders : List String
  installedLibraryHeaders : List String
  deriving DecidableEq, Repr

structure BuildRunStepM where
  step : BuildStepM
  program : String
  args : List String
  cwd : String
  env : List String
  capturedStdout : Bool
  capturedStderr : Bool
  expectedExitCode : Int
  stdout : String
  stderr : String
  stdioMode : String
  checks : List String
  preopens : List String
  fileInputs : List String
  expectedStdoutMatch : String
  expectedStderrMatch : String
  expectedStdoutEqual : String
  expectedStderrEqual : String
  hasTermCheck : Bool
  deriving DecidableEq, Repr

structure BuildWriteFileM where
  step : BuildStepM
  path : String
  contents : String
  deriving DecidableEq, Repr

structure BuildConfigHeaderM where
  step : BuildStepM
  style : String
  includePath : String
  values : List String
  outputDir : String
  deriving DecidableEq, Repr

structure BuildOptionsM where
  step : BuildStepM
  rootModule : BuildModuleM
  values : List String
  deriving DecidableEq, Repr

structure BuildTranslateCM where
  step : BuildStepM
  includeDirs : List String
  cFlags : List String
  macros : List String
  rootModule : BuildModuleM
  outputPath : String
  systemLibraries : List String
  checkFiles : List String
  deriving DecidableEq, Repr

structure BuildInstallStepM where
  step : BuildStepM
  source : String
  dest : String
  dir : String
  mode : String
  deriving DecidableEq, Repr

structure BuildObjCopyM where
  step : BuildStepM
  input : String
  output : String
  format : String
  strip : Bool
  sections : List String
  deriving DecidableEq, Repr

structure BuildManifestM where
  entries : List String
  digest : String
  finalized : Bool
  deriving DecidableEq, Repr

structure BuildWipM where
  data : String
  count : Nat
  deriving DecidableEq, Repr

structure BuildCachePoisonM where
  poisoned : Bool
  deriving DecidableEq, Repr

def zigBuildPushUniqueM (items : List String) (value : String) : List String :=
  if value ∈ items then items else items ++ [value]

def zigBuildContainsM (items : List String) (value : String) : Bool :=
  decide (value ∈ items)

def zigBuildCopyStringsM (items : List String) : List String := items

theorem zigBuildPushUnique_spec (items : List String) (value : String) :
    value ∈ zigBuildPushUniqueM items value ∧
    (∀ x ∈ items, x ∈ zigBuildPushUniqueM items value) ∧
    (value ∈ items → zigBuildPushUniqueM items value = items) ∧
    (value ∉ items →
      zigBuildPushUniqueM items value = items ++ [value] ∧
      (zigBuildPushUniqueM items value).length = items.length + 1) ∧
    (zigBuildPushUniqueM (zigBuildPushUniqueM items value) value =
      zigBuildPushUniqueM items value) ∧
    (zigBuildContainsM items value = true ↔ value ∈ items) ∧
    (zigBuildCopyStringsM items).length = items.length ∧
    zigBuildCopyStringsM items = items := by
  have hmem : value ∈ zigBuildPushUniqueM items value := by
    unfold zigBuildPushUniqueM
    by_cases h : value ∈ items
    · rw [ite_eq_left h]; exact h
    · rw [ite_eq_right h]; simp
  have hpres : ∀ x ∈ items, x ∈ zigBuildPushUniqueM items value := by
    intro x hx
    unfold zigBuildPushUniqueM
    by_cases h : value ∈ items
    · rw [ite_eq_left h]; exact hx
    · rw [ite_eq_right h]
      simp [hx]
  refine ⟨hmem, hpres, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold zigBuildPushUniqueM
    rw [ite_eq_left h]
  · intro h
    unfold zigBuildPushUniqueM
    rw [ite_eq_right h]
    constructor
    · rfl
    · simp
  · unfold zigBuildPushUniqueM
    by_cases h : value ∈ items
    · rw [ite_eq_left h]
      rw [ite_eq_left h]
    · rw [ite_eq_right h]
      have h2 : value ∈ items ++ [value] := by simp
      rw [ite_eq_left h2]
  · unfold zigBuildContainsM
    exact decide_eq_true_iff
  · unfold zigBuildCopyStringsM
    rfl
  · rfl

def zigBuildCreate (name : String) : BuildGraphM :=
  { name := name, steps := [], modules := [], nextId := 1,
    installStep := "install", uninstallStep := "uninstall",
    strings := [], packageHash := "" }

def zigBuildGraphCreate (name : String) : BuildGraphM := zigBuildCreate name
def zigBuildInit (name _root : String) : BuildGraphM := zigBuildCreate name

def zigBuildIsRoot (build : BuildGraphM) : Bool :=
  decide (build.packageHash.length = 0)

def zigBuildDependency (_build : BuildGraphM) (name : String) : BuildGraphM :=
  { zigBuildCreate name with packageHash := name }

def zigBuildGraphEql (first second : BuildGraphM) : Bool :=
  decide (first.name = second.name ∧ first.steps.length = second.steps.length)

def zigBuildGraphAddBytes (build : BuildGraphM) (text : String) :
    Nat × BuildGraphM :=
  (build.strings.length, { build with strings := build.strings ++ [text] })

def zigBuildGraphAddBytesList (build : BuildGraphM) (items : List String) :
    Nat × BuildGraphM :=
  (build.strings.length, { build with strings := build.strings ++ items })

def zigBuildGraphPoisonCache (_build : BuildGraphM) : BuildCachePoisonM :=
  { poisoned := true }

def zigBuildDependencyArtifact (dep : BuildGraphM) (_name : String) : BuildGraphM := dep
def zigBuildDependencyModule (dep : BuildGraphM) (_name : String) : BuildGraphM := dep
def zigBuildDependencyNamedLazyPath (_dep : BuildGraphM) (name : String) : String := name
def zigBuildDependencyNamedWriteFiles (dep : BuildGraphM) (_name : String) : BuildGraphM := dep
def zigBuildDependencyPath (dep : BuildGraphM) : String := dep.name

theorem zigBuildGraphCreate_spec (name : String) :
    (zigBuildCreate name).steps = [] ∧
    (zigBuildCreate name).modules = [] ∧
    (zigBuildCreate name).nextId = 1 ∧
    (zigBuildCreate name).installStep = "install" ∧
    (zigBuildCreate name).uninstallStep = "uninstall" ∧
    (zigBuildCreate name).strings = [] ∧
    (zigBuildCreate name).packageHash = "" ∧
    zigBuildIsRoot (zigBuildCreate name) = true ∧
    zigBuildGraphCreate name = zigBuildCreate name ∧
    zigBuildInit name "root" = zigBuildCreate name ∧
    (zigBuildDependency (zigBuildCreate name) "dep").name = "dep" ∧
    (zigBuildDependency (zigBuildCreate name) "dep").packageHash = "dep" ∧
    zigBuildIsRoot (zigBuildDependency (zigBuildCreate name) "dep") = false ∧
    (zigBuildGraphPoisonCache (zigBuildCreate name)).poisoned = true ∧
    zigBuildDependencyPath (zigBuildDependency (zigBuildCreate name) "dep") = "dep" ∧
    zigBuildDependencyNamedLazyPath (zigBuildCreate name) "lp" = "lp" ∧
    zigBuildDependencyArtifact (zigBuildCreate name) "a" = zigBuildCreate name ∧
    zigBuildDependencyModule (zigBuildCreate name) "m" = zigBuildCreate name ∧
    zigBuildDependencyNamedWriteFiles (zigBuildCreate name) "w" =
      zigBuildCreate name ∧
    (∀ b, zigBuildIsRoot b = true ↔ b.packageHash.length = 0) ∧
    (∀ a b, zigBuildGraphEql a b = true ↔
      (a.name = b.name ∧ a.steps.length = b.steps.length)) ∧
    (∀ b t, (zigBuildGraphAddBytes b t).1 = b.strings.length ∧
      (zigBuildGraphAddBytes b t).2.strings = b.strings ++ [t] ∧
      (zigBuildGraphAddBytes b t).2.name = b.name) := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide
    | (unfold zigBuildIsRoot; decide)
    | (intro b
       unfold zigBuildIsRoot
       exact decide_eq_true_iff)
    | (intro a b
       unfold zigBuildGraphEql
       exact decide_eq_true_iff)
    | (intro b t
       refine ⟨rfl, rfl, rfl⟩)

def zigBuildGraphAddStep (build : BuildGraphM) (name kind : String) :
    BuildGraphM × BuildStepM :=
  let step : BuildStepM :=
    { id := build.nextId, name := name, kind := kind,
      dependencies := [], done := false, status := "pending" }
  ({ build with steps := build.steps ++ [step], nextId := build.nextId + 1 },
    step)

def zigBuildStepInit (build : BuildGraphM) (name kind : String) :
    BuildGraphM × BuildStepM := zigBuildGraphAddStep build name kind

def zigBuildStepDependOn (step : BuildStepM) (dependency : BuildStepM) :
    BuildStepM :=
  { step with dependencies :=
      zigBuildPushUniqueM step.dependencies dependency.name }

def zigBuildStepGetName (step : BuildStepM) : String := step.name
def zigBuildStepDump (step : BuildStepM) : String :=
  step.name ++ " [" ++ step.kind ++ "] " ++ step.status
def zigBuildStepCast (step : BuildStepM) : BuildStepM := step

theorem zigBuildGraphStep_spec (build : BuildGraphM) (name kind : String) :
    (zigBuildGraphAddStep build name kind).1.steps.length =
      build.steps.length + 1 ∧
    (zigBuildGraphAddStep build name kind).1.nextId = build.nextId + 1 ∧
    (zigBuildGraphAddStep build name kind).1.name = build.name ∧
    (zigBuildGraphAddStep build name kind).1.steps =
      build.steps ++ [(zigBuildGraphAddStep build name kind).2] ∧
    (zigBuildGraphAddStep build name kind).2.id = build.nextId ∧
    (zigBuildGraphAddStep build name kind).2.name = name ∧
    (zigBuildGraphAddStep build name kind).2.kind = kind ∧
    (zigBuildGraphAddStep build name kind).2.dependencies = [] ∧
    (zigBuildGraphAddStep build name kind).2.done = false ∧
    (zigBuildGraphAddStep build name kind).2.status = "pending" ∧
    zigBuildStepGetName (zigBuildGraphAddStep build name kind).2 = name ∧
    zigBuildStepCast (zigBuildGraphAddStep build name kind).2 =
      (zigBuildGraphAddStep build name kind).2 ∧
    zigBuildStepDump (zigBuildGraphAddStep build name kind).2 =
      name ++ " [" ++ kind ++ "] " ++ "pending" ∧
    (zigBuildStepInit build name kind =
      zigBuildGraphAddStep build name kind) ∧
    (∀ s dep, dep.name ∈ (zigBuildStepDependOn s dep).dependencies ∧
      (∀ x ∈ s.dependencies,
        x ∈ (zigBuildStepDependOn s dep).dependencies) ∧
      zigBuildStepDependOn (zigBuildStepDependOn s dep) dep =
        zigBuildStepDependOn s dep ∧
      (dep.name ∈ s.dependencies →
        zigBuildStepDependOn s dep = { s with dependencies := s.dependencies })) := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide
    | (unfold zigBuildStepDump; rfl)
    | (simp only [zigBuildGraphAddStep, List.length_append, List.length_singleton])
    | (intro s dep
       refine ⟨?_, ?_, ?_, ?_⟩
       · unfold zigBuildStepDependOn
         exact (zigBuildPushUnique_spec s.dependencies dep.name).1
       · intro x hx
         unfold zigBuildStepDependOn
         exact (zigBuildPushUnique_spec s.dependencies dep.name).2.1 x hx
       · unfold zigBuildStepDependOn
         rw [(zigBuildPushUnique_spec s.dependencies dep.name).2.2.2.2.1]
       · intro hmem
         unfold zigBuildStepDependOn
         rw [(zigBuildPushUnique_spec s.dependencies dep.name).2.2.1 hmem])

def zigBuildTestTarget : BuildTargetQueryM :=
  { arch := "x86_64", os := "linux", abi := "gnu", cpuModel := "baseline" }

def zigBuildTestStep : BuildStepM :=
  { id := 0, name := "step", kind := "test", dependencies := [],
    done := false, status := "pending" }

def zigBuildModuleInit (name rootSourceFile : String)
    (target : BuildTargetQueryM) (optimize : String) : BuildModuleM :=
  { name := name, rootSourceFile := rootSourceFile, target := target,
    optimize := optimize, imports := [], includeDirs := [], cMacros := [],
    cSourceFiles := [], cFlags := [], assemblyFiles := [], linkObjects := [],
    systemLibraries := [], frameworks := [], rpaths := [], optionsValues := [],
    linkLibc := false }

def zigBuildCreateModule (_build : BuildGraphM) (name rootSourceFile : String) :
    BuildModuleM :=
  zigBuildModuleInit name rootSourceFile
    { arch := "native", os := "native", abi := "native", cpuModel := "native" }
    "debug"

def zigBuildModuleCreate (_build : BuildGraphM) (name rootSourceFile : String)
    (target : BuildTargetQueryM) (optimize : String) : BuildModuleM :=
  zigBuildModuleInit name rootSourceFile target optimize

def zigBuildModuleGetGraph (build : BuildGraphM)
    (_rootModule : BuildModuleM) : BuildGraphM := build

def zigBuildModuleAddImport (m : BuildModuleM) (name imported : String) :
    BuildModuleM :=
  { m with imports := zigBuildPushUniqueM m.imports (name ++ "=" ++ imported) }

def zigBuildModuleAddAnonymousImport (m : BuildModuleM) (name imported : String) :
    BuildModuleM :=
  { m with imports := zigBuildPushUniqueM m.imports (name ++ "=" ++ imported) }

def zigBuildModuleAddIncludePath (m : BuildModuleM) (dir : String) : BuildModuleM :=
  { m with includeDirs := zigBuildPushUniqueM m.includeDirs dir }
def zigBuildModuleAddAfterIncludePath (m : BuildModuleM) (dir : String) :
    BuildModuleM :=
  { m with includeDirs := zigBuildPushUniqueM m.includeDirs dir }
def zigBuildModuleAddSystemIncludePath (m : BuildModuleM) (dir : String) :
    BuildModuleM :=
  { m with includeDirs := zigBuildPushUniqueM m.includeDirs dir }
def zigBuildModuleAddEmbedPath (m : BuildModuleM) (dir : String) : BuildModuleM :=
  { m with includeDirs := zigBuildPushUniqueM m.includeDirs dir }

def zigBuildModuleAddCMacro (m : BuildModuleM) (name value : String) :
    BuildModuleM :=
  { m with cMacros := m.cMacros ++ [name ++ "=" ++ value] }

def zigBuildModuleAddCSourceFile (m : BuildModuleM) (file flags : String) :
    BuildModuleM :=
  { m with cSourceFiles := m.cSourceFiles ++ [file], cFlags := if flags = "" then m.cFlags else m.cFlags ++ [flags] }

def zigBuildModuleAddCSourceFiles (m : BuildModuleM) (files : List String)
    (flags : String) : BuildModuleM :=
  files.foldl (fun acc f => zigBuildModuleAddCSourceFile acc f flags) m

def zigBuildModuleAddAssemblyFile (m : BuildModuleM) (file : String) :
    BuildModuleM :=
  { m with assemblyFiles := m.assemblyFiles ++ [file] }
def zigBuildModuleAddObject (m : BuildModuleM) (object : String) : BuildModuleM :=
  { m with linkObjects := m.linkObjects ++ [object] }
def zigBuildModuleAddObjectFile (m : BuildModuleM) (file : String) : BuildModuleM :=
  { m with linkObjects := m.linkObjects ++ [file] }
def zigBuildModuleAddWin32ResourceFile (m : BuildModuleM) (file : String) :
    BuildModuleM :=
  { m with linkObjects := m.linkObjects ++ [file] }

def zigBuildModuleAddRPath (m : BuildModuleM) (rpath : String) : BuildModuleM :=
  { m with rpaths := zigBuildPushUniqueM m.rpaths rpath }
def zigBuildModuleAddRPathSpecial (m : BuildModuleM) (rpath : String) :
    BuildModuleM :=
  { m with rpaths := zigBuildPushUniqueM m.rpaths rpath }
def zigBuildModuleAddFrameworkPath (m : BuildModuleM) (dir : String) :
    BuildModuleM :=
  { m with frameworks := zigBuildPushUniqueM m.frameworks dir }
def zigBuildModuleAddSystemFrameworkPath (m : BuildModuleM) (dir : String) :
    BuildModuleM :=
  { m with frameworks := zigBuildPushUniqueM m.frameworks dir }
def zigBuildModuleAddLibraryPath (m : BuildModuleM) (dir : String) :
    BuildModuleM :=
  { m with systemLibraries := zigBuildPushUniqueM m.systemLibraries dir }
def zigBuildModuleLinkSystemLibrary (m : BuildModuleM) (name _strategy : String) :
    BuildModuleM :=
  { m with systemLibraries := zigBuildPushUniqueM m.systemLibraries name }
def zigBuildModuleLinkLibrary (_build : BuildGraphM) (m : BuildModuleM)
    (other : BuildModuleM) : BuildModuleM :=
  { m with imports := zigBuildPushUniqueM m.imports other.name }
def zigBuildModuleLinkFramework (_build : BuildGraphM) (m : BuildModuleM)
    (framework : String) : BuildModuleM :=
  { m with frameworks := zigBuildPushUniqueM m.frameworks framework }
def zigBuildModuleAddConfigHeader (_build : BuildGraphM) (m : BuildModuleM)
    (header : BuildConfigHeaderM) : BuildModuleM :=
  { m with includeDirs := m.includeDirs ++ [header.includePath] }
def zigBuildModuleAddOptions (m : BuildModuleM) (options : BuildOptionsM) :
    BuildModuleM :=
  { m with optionsValues := m.optionsValues ++ options.values }
def zigBuildModuleRootTarget (m : BuildModuleM) : BuildTargetQueryM := m.target

def zigBuildTestModule : BuildModuleM :=
  zigBuildModuleInit "m" "src.x" zigBuildTestTarget "debug"

def zigBuildTestHeader : BuildConfigHeaderM :=
  { step := zigBuildTestStep, style := "blank", includePath := "cfg.h",
    values := [], outputDir := "zig-cache" }

def zigBuildTestOptions : BuildOptionsM :=
  { step := zigBuildTestStep, rootModule := zigBuildTestModule,
    values := ["k=v"] }

theorem zigBuildModule_spec :
    (zigBuildModuleInit "m" "src.x" zigBuildTestTarget "debug").name = "m" ∧
    (zigBuildModuleInit "m" "src.x" zigBuildTestTarget "debug").rootSourceFile =
      "src.x" ∧
    (zigBuildModuleInit "m" "src.x" zigBuildTestTarget "debug").target =
      zigBuildTestTarget ∧
    (zigBuildModuleInit "m" "src.x" zigBuildTestTarget "debug").optimize =
      "debug" ∧
    zigBuildTestModule.imports = [] ∧
    zigBuildTestModule.includeDirs = [] ∧
    zigBuildTestModule.cMacros = [] ∧
    zigBuildTestModule.cSourceFiles = [] ∧
    zigBuildTestModule.cFlags = [] ∧
    zigBuildTestModule.assemblyFiles = [] ∧
    zigBuildTestModule.linkObjects = [] ∧
    zigBuildTestModule.systemLibraries = [] ∧
    zigBuildTestModule.frameworks = [] ∧
    zigBuildTestModule.rpaths = [] ∧
    zigBuildTestModule.optionsValues = [] ∧
    zigBuildTestModule.linkLibc = false ∧
    (zigBuildCreateModule (zigBuildCreate "g") "m" "src.x").target =
      { arch := "native", os := "native", abi := "native",
        cpuModel := "native" } ∧
    (zigBuildCreateModule (zigBuildCreate "g") "m" "src.x").optimize = "debug" ∧
    (zigBuildModuleCreate (zigBuildCreate "g") "m" "src.x" zigBuildTestTarget
      "release-fast").optimize = "release-fast" ∧
    (zigBuildModuleCreate (zigBuildCreate "g") "m" "src.x" zigBuildTestTarget
      "release-fast").target = zigBuildTestTarget ∧
    (zigBuildModuleGetGraph (zigBuildCreate "g") zigBuildTestModule).name = "g" ∧
    zigBuildModuleRootTarget zigBuildTestModule = zigBuildTestTarget ∧
    (zigBuildModuleAddImport zigBuildTestModule "std" "std.x").imports =
      ["std=std.x"] ∧
    (zigBuildModuleAddImport (zigBuildModuleAddImport zigBuildTestModule "std" "std.x")
      "std" "std.x").imports = ["std=std.x"] ∧
    (zigBuildModuleAddAnonymousImport zigBuildTestModule "foo" "foo.x").imports =
      ["foo=foo.x"] ∧
    (zigBuildModuleAddIncludePath zigBuildTestModule "inc").includeDirs =
      ["inc"] ∧
    (zigBuildModuleAddIncludePath
      (zigBuildModuleAddIncludePath zigBuildTestModule "inc") "inc").includeDirs =
      ["inc"] ∧
    (zigBuildModuleAddAfterIncludePath zigBuildTestModule "inc2").includeDirs =
      ["inc2"] ∧
    (zigBuildModuleAddSystemIncludePath zigBuildTestModule "sysinc").includeDirs =
      ["sysinc"] ∧
    (zigBuildModuleAddEmbedPath zigBuildTestModule "embed").includeDirs =
      ["embed"] ∧
    (zigBuildModuleAddCMacro zigBuildTestModule "VERSION" "3").cMacros =
      ["VERSION=3"] ∧
    (zigBuildModuleAddCSourceFile zigBuildTestModule "a.c" "").cSourceFiles =
      ["a.c"] ∧
    (zigBuildModuleAddCSourceFile zigBuildTestModule "a.c" "").cFlags = [] ∧
    (zigBuildModuleAddCSourceFile zigBuildTestModule "a.c" "-O2").cFlags =
      ["-O2"] ∧
    (zigBuildModuleAddCSourceFiles zigBuildTestModule ["a.c", "b.c"] "-O1").cSourceFiles =
      ["a.c", "b.c"] ∧
    (zigBuildModuleAddCSourceFiles zigBuildTestModule ["a.c", "b.c"] "-O1").cFlags =
      ["-O1", "-O1"] ∧
    (zigBuildModuleAddAssemblyFile zigBuildTestModule "a.s").assemblyFiles =
      ["a.s"] ∧
    (zigBuildModuleAddObject zigBuildTestModule "o.o").linkObjects = ["o.o"] ∧
    (zigBuildModuleAddObjectFile zigBuildTestModule "f.o").linkObjects = ["f.o"] ∧
    (zigBuildModuleAddWin32ResourceFile zigBuildTestModule "r.rc").linkObjects =
      ["r.rc"] ∧
    (zigBuildModuleAddRPath zigBuildTestModule "/rp").rpaths = ["/rp"] ∧
    (zigBuildModuleAddRPath
      (zigBuildModuleAddRPath zigBuildTestModule "/rp") "/rp").rpaths = ["/rp"] ∧
    (zigBuildModuleAddRPathSpecial zigBuildTestModule "$ORIGIN").rpaths =
      ["$ORIGIN"] ∧
    (zigBuildModuleAddFrameworkPath zigBuildTestModule "/fw").frameworks =
      ["/fw"] ∧
    (zigBuildModuleAddSystemFrameworkPath zigBuildTestModule "/sfw").frameworks =
      ["/sfw"] ∧
    (zigBuildModuleAddLibraryPath zigBuildTestModule "/lib").systemLibraries =
      ["/lib"] ∧
    (zigBuildModuleLinkSystemLibrary zigBuildTestModule "m" "needed").systemLibraries =
      ["m"] ∧
    (zigBuildModuleLinkLibrary (zigBuildCreate "g") zigBuildTestModule
      (zigBuildModuleInit "other" "o.x" zigBuildTestTarget "debug")).imports =
      ["other"] ∧
    (zigBuildModuleLinkFramework (zigBuildCreate "g") zigBuildTestModule
      "CoreFoundation").frameworks = ["CoreFoundation"] ∧
    (zigBuildModuleAddConfigHeader (zigBuildCreate "g") zigBuildTestModule
      zigBuildTestHeader).includeDirs = ["cfg.h"] ∧
    (zigBuildModuleAddOptions zigBuildTestModule zigBuildTestOptions).optionsValues =
      ["k=v"] := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide

def zigBuildTestBuild : BuildGraphM := zigBuildCreate "g"

def zigBuildMakeCompileStep (kind emittedDir linkage : String) (build : BuildGraphM)
    (optionsName rootSource : String) (target : BuildTargetQueryM)
    (optimize : String) : BuildGraphM × BuildCompileStepM :=
  let rootModule := zigBuildModuleInit optionsName rootSource target optimize
  let res := zigBuildGraphAddStep build optionsName "compile"
  let cs : BuildCompileStepM :=
    { step := res.2, kind := kind, rootModule := rootModule,
      outputPath := optionsName, emittedDir := emittedDir, version := "",
      verboseCc := false, verboseLink := false, linkage := linkage,
      useLlvm := true, strip := false, bundleCompilerRt := false,
      forceUndefinedSymbols := [], libCFiles := [], linkerScripts := [],
      versionScripts := [], installedHeaders := [], installedHeaderDirs := [],
      installedConfigHeaders := [], installedLibraryHeaders := [] }
  (res.1, cs)

def zigBuildAddExecutable (build : BuildGraphM) (optionsName rootSource : String)
    (target : BuildTargetQueryM) (optimize : String) :
    BuildGraphM × BuildCompileStepM :=
  zigBuildMakeCompileStep "exe" "zig-out/bin" "" build optionsName rootSource
    target optimize

def zigBuildAddLibrary (build : BuildGraphM) (optionsName rootSource : String)
    (target : BuildTargetQueryM) (optimize : String) :
    BuildGraphM × BuildCompileStepM :=
  zigBuildMakeCompileStep "lib" "zig-out/lib" "static" build optionsName rootSource
    target optimize

def zigBuildAddObject (build : BuildGraphM) (optionsName rootSource : String)
    (target : BuildTargetQueryM) (optimize : String) :
    BuildGraphM × BuildCompileStepM :=
  zigBuildMakeCompileStep "obj" "zig-out/obj" "" build optionsName rootSource
    target optimize

def zigBuildAddTest (build : BuildGraphM) (optionsName rootSource : String)
    (target : BuildTargetQueryM) (optimize : String) :
    BuildGraphM × BuildCompileStepM :=
  zigBuildMakeCompileStep "test" "zig-cache/o/test" "" build optionsName rootSource
    target optimize

def zigBuildTestCompile : BuildCompileStepM :=
  (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
    "release-fast").2

theorem zigBuildAddCompileSteps_spec :
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.kind = "exe" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.emittedDir = "zig-out/bin" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.linkage = "" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.outputPath = "app" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.rootModule.name = "app" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.rootModule.rootSourceFile = "src.x" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.rootModule.target = zigBuildTestTarget ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.rootModule.optimize = "release-fast" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.useLlvm = true ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.strip = false ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.bundleCompilerRt = false ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.version = "" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.verboseCc = false ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.verboseLink = false ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.step.name = "app" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.step.kind = "compile" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.step.id = zigBuildTestBuild.nextId ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.step.status = "pending" ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").1.nextId = zigBuildTestBuild.nextId + 1 ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").1.steps.length = zigBuildTestBuild.steps.length + 1 ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.forceUndefinedSymbols = [] ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.libCFiles = [] ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.linkerScripts = [] ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.versionScripts = [] ∧
    (zigBuildAddExecutable zigBuildTestBuild "app" "src.x" zigBuildTestTarget
      "release-fast").2.installedHeaders = [] ∧
    (zigBuildAddLibrary zigBuildTestBuild "libapp" "lib.x" zigBuildTestTarget
      "debug").2.kind = "lib" ∧
    (zigBuildAddLibrary zigBuildTestBuild "libapp" "lib.x" zigBuildTestTarget
      "debug").2.emittedDir = "zig-out/lib" ∧
    (zigBuildAddLibrary zigBuildTestBuild "libapp" "lib.x" zigBuildTestTarget
      "debug").2.linkage = "static" ∧
    (zigBuildAddLibrary zigBuildTestBuild "libapp" "lib.x" zigBuildTestTarget
      "debug").2.step.kind = "compile" ∧
    (zigBuildAddObject zigBuildTestBuild "obj" "obj.x" zigBuildTestTarget
      "debug").2.kind = "obj" ∧
    (zigBuildAddObject zigBuildTestBuild "obj" "obj.x" zigBuildTestTarget
      "debug").2.emittedDir = "zig-out/obj" ∧
    (zigBuildAddObject zigBuildTestBuild "obj" "obj.x" zigBuildTestTarget
      "debug").2.linkage = "" ∧
    (zigBuildAddTest zigBuildTestBuild "tests" "t.x" zigBuildTestTarget
      "debug").2.kind = "test" ∧
    (zigBuildAddTest zigBuildTestBuild "tests" "t.x" zigBuildTestTarget
      "debug").2.emittedDir = "zig-cache/o/test" ∧
    (zigBuildAddTest zigBuildTestBuild "tests" "t.x" zigBuildTestTarget
      "debug").2.linkage = "" ∧
    zigBuildTestCompile.kind = "exe" ∧
    zigBuildTestCompile.outputPath = "app" := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide

def zigBuildCompileEmittedBin (compile : BuildCompileStepM) : String := compile.outputPath
def zigBuildCompileEmittedAsm (compile : BuildCompileStepM) : String := compile.outputPath ++ ".s"
def zigBuildCompileEmittedDocs (compile : BuildCompileStepM) : String := compile.outputPath ++ ".docs"
def zigBuildCompileEmittedH (compile : BuildCompileStepM) : String := compile.outputPath ++ ".h"
def zigBuildCompileEmittedPdb (compile : BuildCompileStepM) : String := compile.outputPath ++ ".pdb"
def zigBuildCompileEmittedImplib (compile : BuildCompileStepM) : String := compile.outputPath ++ ".lib"
def zigBuildCompileEmittedLlvmBc (compile : BuildCompileStepM) : String := compile.outputPath ++ ".bc"
def zigBuildCompileEmittedLlvmIr (compile : BuildCompileStepM) : String := compile.outputPath ++ ".ll"
def zigBuildCompileEmittedBinDirectory (compile : BuildCompileStepM) : String := compile.emittedDir
def zigBuildCompileEmittedIncludeTree (compile : BuildCompileStepM) : String := compile.emittedDir ++ "/include"

def zigBuildCompileInstallHeader (compile : BuildCompileStepM)
    (header dest : String) : BuildCompileStepM × Bool :=
  if header = "" then (compile, false)
  else ({ compile with installedHeaders := compile.installedHeaders ++ [header ++ "=>" ++ dest] }, true)

def zigBuildCompileInstallHeadersDirectory (compile : BuildCompileStepM)
    (source dest : String) : BuildCompileStepM × Bool :=
  if source = "" then (compile, false)
  else ({ compile with installedHeaderDirs := compile.installedHeaderDirs ++ [source ++ "=>" ++ dest] }, true)

def zigBuildCompileInstallConfigHeader (compile : BuildCompileStepM)
    (header : BuildConfigHeaderM) : BuildCompileStepM × Bool :=
  ({ compile with installedConfigHeaders := compile.installedConfigHeaders ++ [header.outputDir ++ "/" ++ header.includePath] }, true)

def zigBuildCompileInstallLibraryHeaders (compile : BuildCompileStepM) :
    BuildCompileStepM × Bool :=
  if compile.outputPath = "" then (compile, false)
  else ({ compile with installedLibraryHeaders := compile.installedLibraryHeaders ++ [compile.outputPath] }, true)

def zigBuildCompileSetLibCFile (compile : BuildCompileStepM) (file : String) :
    BuildCompileStepM × Bool :=
  let cleared := { compile with libCFiles := [] }
  if file = "" then (cleared, false)
  else ({ cleared with libCFiles := [file] }, true)

def zigBuildCompileSetLinkerScript (compile : BuildCompileStepM) (file : String) :
    BuildCompileStepM × Bool :=
  let cleared := { compile with linkerScripts := [] }
  if file = "" then (cleared, false)
  else ({ cleared with linkerScripts := [file] }, true)

def zigBuildCompileSetVersionScript (compile : BuildCompileStepM) (file : String) :
    BuildCompileStepM × Bool :=
  let cleared := { compile with versionScripts := [] }
  if file = "" then (cleared, false)
  else ({ cleared with versionScripts := [file] }, true)

def zigBuildCompileSetVerboseCc (compile : BuildCompileStepM) (value : Bool) :
    BuildCompileStepM := { compile with verboseCc := value }
def zigBuildCompileSetVerboseLink (compile : BuildCompileStepM) (value : Bool) :
    BuildCompileStepM := { compile with verboseLink := value }

def zigBuildTestCompileOld : BuildCompileStepM :=
  { zigBuildTestCompile with libCFiles := ["old.c"], linkerScripts := ["old.ld"], versionScripts := ["old.ver"] }

theorem zigBuildCompileHelpers_spec :
    zigBuildCompileEmittedBin zigBuildTestCompile = "app" ∧
    zigBuildCompileEmittedAsm zigBuildTestCompile = "app.s" ∧
    zigBuildCompileEmittedDocs zigBuildTestCompile = "app.docs" ∧
    zigBuildCompileEmittedH zigBuildTestCompile = "app.h" ∧
    zigBuildCompileEmittedPdb zigBuildTestCompile = "app.pdb" ∧
    zigBuildCompileEmittedImplib zigBuildTestCompile = "app.lib" ∧
    zigBuildCompileEmittedLlvmBc zigBuildTestCompile = "app.bc" ∧
    zigBuildCompileEmittedLlvmIr zigBuildTestCompile = "app.ll" ∧
    zigBuildCompileEmittedBinDirectory zigBuildTestCompile = "zig-out/bin" ∧
    zigBuildCompileEmittedIncludeTree zigBuildTestCompile = "zig-out/bin/include" ∧
    (zigBuildCompileInstallHeader zigBuildTestCompile "" "inc/h.h").1.installedHeaders = [] ∧
    (zigBuildCompileInstallHeader zigBuildTestCompile "" "inc/h.h").2 = false ∧
    (zigBuildCompileInstallHeader zigBuildTestCompile "h.h" "inc/h.h").1.installedHeaders =
      ["h.h=>inc/h.h"] ∧
    (zigBuildCompileInstallHeader zigBuildTestCompile "h.h" "inc/h.h").2 = true ∧
    (zigBuildCompileInstallHeadersDirectory zigBuildTestCompile "" "dst").1.installedHeaderDirs =
      [] ∧
    (zigBuildCompileInstallHeadersDirectory zigBuildTestCompile "" "dst").2 = false ∧
    (zigBuildCompileInstallHeadersDirectory zigBuildTestCompile "src" "dst").1.installedHeaderDirs =
      ["src=>dst"] ∧
    (zigBuildCompileInstallHeadersDirectory zigBuildTestCompile "src" "dst").2 = true ∧
    (zigBuildCompileInstallConfigHeader zigBuildTestCompile zigBuildTestHeader).1.installedConfigHeaders =
      ["zig-cache/cfg.h"] ∧
    (zigBuildCompileInstallConfigHeader zigBuildTestCompile zigBuildTestHeader).2 = true ∧
    (zigBuildCompileInstallLibraryHeaders zigBuildTestCompile).1.installedLibraryHeaders =
      ["app"] ∧
    (zigBuildCompileInstallLibraryHeaders zigBuildTestCompile).2 = true ∧
    (zigBuildCompileInstallLibraryHeaders { zigBuildTestCompile with outputPath := "" }).1.installedLibraryHeaders =
      [] ∧
    (zigBuildCompileInstallLibraryHeaders { zigBuildTestCompile with outputPath := "" }).2 =
      false ∧
    (zigBuildCompileSetLibCFile zigBuildTestCompileOld "").1.libCFiles = [] ∧
    (zigBuildCompileSetLibCFile zigBuildTestCompileOld "").2 = false ∧
    (zigBuildCompileSetLibCFile zigBuildTestCompileOld "new.c").1.libCFiles = ["new.c"] ∧
    (zigBuildCompileSetLibCFile zigBuildTestCompileOld "new.c").2 = true ∧
    (zigBuildCompileSetLinkerScript zigBuildTestCompileOld "").1.linkerScripts = [] ∧
    (zigBuildCompileSetLinkerScript zigBuildTestCompileOld "").2 = false ∧
    (zigBuildCompileSetLinkerScript zigBuildTestCompileOld "new.ld").1.linkerScripts =
      ["new.ld"] ∧
    (zigBuildCompileSetLinkerScript zigBuildTestCompileOld "new.ld").2 = true ∧
    (zigBuildCompileSetVersionScript zigBuildTestCompileOld "").1.versionScripts = [] ∧
    (zigBuildCompileSetVersionScript zigBuildTestCompileOld "").2 = false ∧
    (zigBuildCompileSetVersionScript zigBuildTestCompileOld "new.ver").1.versionScripts =
      ["new.ver"] ∧
    (zigBuildCompileSetVersionScript zigBuildTestCompileOld "new.ver").2 = true ∧
    (zigBuildCompileSetVerboseCc zigBuildTestCompile true).verboseCc = true ∧
    (zigBuildCompileSetVerboseCc zigBuildTestCompile false).verboseCc = false ∧
    (zigBuildCompileSetVerboseLink zigBuildTestCompile true).verboseLink = true ∧
    (zigBuildCompileSetVerboseLink zigBuildTestCompile false).verboseLink = false := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide

def zigBuildStartsWith (pre s : String) : Bool :=
  List.isPrefixOf pre.toList s.toList

def zigBuildBoolStr (value : Bool) : String :=
  if value then "true" else "false"

def zigBuildAddRun (build : BuildGraphM) (optionsName program : String) :
    BuildGraphM × BuildRunStepM :=
  let res := zigBuildGraphAddStep build optionsName "run"
  let run : BuildRunStepM :=
    { step := res.2, program := program, args := [], cwd := "", env := [],
      capturedStdout := false, capturedStderr := false, expectedExitCode := 0,
      stdout := "", stderr := "", stdioMode := "", checks := [], preopens := [],
      fileInputs := [], expectedStdoutMatch := "", expectedStderrMatch := "",
      expectedStdoutEqual := "", expectedStderrEqual := "", hasTermCheck := false }
  (res.1, run)

def zigBuildAddSystemCommand (build : BuildGraphM) (optionsName program : String)
    (args : List String) : BuildGraphM × BuildRunStepM :=
  let res := zigBuildAddRun build optionsName program
  (res.1, { res.2 with args := zigBuildCopyStringsM args })

def zigBuildAddRunArtifact (build : BuildGraphM) (artifact : BuildCompileStepM)
    (optionsName : String) : BuildGraphM × BuildRunStepM :=
  zigBuildAddRun build optionsName artifact.outputPath

def zigBuildAddWriteFile (build : BuildGraphM) (optionsName contents : String) :
    BuildGraphM × BuildWriteFileM :=
  let res := zigBuildGraphAddStep build optionsName "write_file"
  (res.1, { step := res.2, path := optionsName, contents := contents })

def zigBuildRunAddArg (run : BuildRunStepM) (arg : String) : BuildRunStepM :=
  { run with args := run.args ++ [arg] }
def zigBuildRunAddArgs (run : BuildRunStepM) (args : List String) : BuildRunStepM :=
  { run with args := run.args ++ args }
def zigBuildRunAddFileArg (run : BuildRunStepM) (path : String) : BuildRunStepM :=
  zigBuildRunAddArg run path
def zigBuildRunAddDirectoryArg (run : BuildRunStepM) (path : String) : BuildRunStepM :=
  zigBuildRunAddArg run path
def zigBuildRunAddArtifactArg (run : BuildRunStepM)
    (compile : BuildCompileStepM) : BuildRunStepM :=
  zigBuildRunAddArg run compile.outputPath
def zigBuildRunAddOutputFileArg (run : BuildRunStepM) (name : String) :
    BuildRunStepM × String :=
  (zigBuildRunAddArg run name, name)
def zigBuildRunAddOutputDirectoryArg (run : BuildRunStepM) (name : String) :
    BuildRunStepM × String :=
  (zigBuildRunAddArg run name, name)
def zigBuildRunAddFileContentArg (run : BuildRunStepM) (contents : String) :
    BuildRunStepM × String :=
  (zigBuildRunAddArg run contents, contents)
def zigBuildRunAddPrefixedFileArg (run : BuildRunStepM) (pre path : String) :
    BuildRunStepM :=
  zigBuildRunAddArg run (pre ++ path)
def zigBuildRunAddPrefixedDirectoryArg (run : BuildRunStepM) (pre path : String) :
    BuildRunStepM :=
  zigBuildRunAddArg run (pre ++ path)
def zigBuildRunAddPrefixedArtifactArg (run : BuildRunStepM) (pre : String)
    (compile : BuildCompileStepM) : BuildRunStepM :=
  zigBuildRunAddArg run (pre ++ compile.outputPath)
def zigBuildRunAddPrefixedOutputFileArg (run : BuildRunStepM) (pre name : String) :
    BuildRunStepM × String :=
  (zigBuildRunAddArg run (pre ++ name), name)
def zigBuildRunAddPrefixedOutputDirectoryArg (run : BuildRunStepM) (pre name : String) :
    BuildRunStepM × String :=
  (zigBuildRunAddArg run (pre ++ name), name)
def zigBuildRunAddPrefixedFileContentArg (run : BuildRunStepM) (pre contents : String) :
    BuildRunStepM × String :=
  (zigBuildRunAddArg run (pre ++ contents), contents)
def zigBuildRunAddPassThruArgs (run : BuildRunStepM) (args : List String) :
    BuildRunStepM :=
  zigBuildRunAddArgs run args
def zigBuildRunSetCwd (run : BuildRunStepM) (cwd : String) : BuildRunStepM :=
  { run with cwd := cwd }
def zigBuildRunSetName (run : BuildRunStepM) (name : String) : BuildRunStepM :=
  { run with step := { run.step with name := name } }
def zigBuildRunSetEnvironmentVariable (run : BuildRunStepM) (name value : String) :
    BuildRunStepM :=
  { run with env := run.env ++ [name ++ "=" ++ value] }
def zigBuildRunRemoveEnvironmentVariable (run : BuildRunStepM) (name : String) :
    BuildRunStepM :=
  { run with env := run.env.filter (fun entry => decide (¬ zigBuildStartsWith (name ++ "=") entry)) }
def zigBuildRunClearEnvironment (run : BuildRunStepM) : BuildRunStepM :=
  { run with env := [] }
def zigBuildRunGetEnvMap (run : BuildRunStepM) : List String := run.env
def zigBuildRunCaptureStdout (run : BuildRunStepM) : BuildRunStepM :=
  { run with capturedStdout := true }
def zigBuildRunCaptureStderr (run : BuildRunStepM) : BuildRunStepM :=
  { run with capturedStderr := true }
def zigBuildRunEnableProtocolMode (run : BuildRunStepM) : BuildRunStepM :=
  { run with stdioMode := "protocol", capturedStdout := true, capturedStderr := true }
def zigBuildRunEnableTestRunnerMode (run : BuildRunStepM) : BuildRunStepM :=
  { run with stdioMode := "zig_test", capturedStdout := true, capturedStderr := true }
def zigBuildRunHasTermCheck (run : BuildRunStepM) : Bool := run.hasTermCheck
def zigBuildRunSetPreopen (run : BuildRunStepM) (path : String) :
    BuildRunStepM × Bool :=
  if path = "" then (run, false)
  else if path ∈ run.preopens then (run, true)
  else ({ run with preopens := run.preopens ++ [path] }, true)
def zigBuildRunAddFileInput (run : BuildRunStepM) (path : String) :
    BuildRunStepM × Bool :=
  if path = "" then (run, false)
  else if path ∈ run.fileInputs then (run, true)
  else ({ run with fileInputs := run.fileInputs ++ [path] }, true)
def zigBuildRunAddCheck (run : BuildRunStepM) : BuildRunStepM × BuildStepM :=
  ({ run with checks := run.checks ++ ["check"] }, run.step)
def zigBuildRunAddThirdPartyEnabledArg (run : BuildRunStepM) (name : String)
    (enabled : Bool) : BuildRunStepM :=
  zigBuildRunAddArg run (name ++ "=" ++ zigBuildBoolStr enabled)

def zigBuildTestRun : BuildRunStepM :=
  (zigBuildAddRun zigBuildTestBuild "runapp" "prog").2

def zigBuildTestRunEnv : BuildRunStepM :=
  { zigBuildTestRun with env := ["K=V", "OTHER=1", "K2=9"] }

theorem zigBuildRunArgsEnvs_spec :
    zigBuildTestRun.step.name = "runapp" ∧
    zigBuildTestRun.step.kind = "run" ∧
    zigBuildTestRun.program = "prog" ∧
    zigBuildTestRun.args = [] ∧
    zigBuildTestRun.cwd = "" ∧
    zigBuildTestRun.env = [] ∧
    zigBuildTestRun.capturedStdout = false ∧
    zigBuildTestRun.capturedStderr = false ∧
    zigBuildTestRun.expectedExitCode = 0 ∧
    zigBuildTestRun.stdout = "" ∧
    zigBuildTestRun.stderr = "" ∧
    zigBuildTestRun.stdioMode = "" ∧
    zigBuildTestRun.checks = [] ∧
    zigBuildTestRun.preopens = [] ∧
    zigBuildTestRun.fileInputs = [] ∧
    zigBuildTestRun.expectedStdoutMatch = "" ∧
    zigBuildTestRun.expectedStderrMatch = "" ∧
    zigBuildTestRun.expectedStdoutEqual = "" ∧
    zigBuildTestRun.expectedStderrEqual = "" ∧
    zigBuildTestRun.hasTermCheck = false ∧
    (zigBuildAddRun zigBuildTestBuild "r" "p").1.nextId =
      zigBuildTestBuild.nextId + 1 ∧
    (zigBuildAddRun zigBuildTestBuild "r" "p").2.program = "p" ∧
    (zigBuildAddSystemCommand zigBuildTestBuild "r" "p" ["x", "y"]).2.args =
      ["x", "y"] ∧
    (zigBuildAddRunArtifact zigBuildTestBuild zigBuildTestCompile "r").2.program =
      "app" ∧
    (zigBuildAddWriteFile zigBuildTestBuild "out.txt" "hello").2.path =
      "out.txt" ∧
    (zigBuildAddWriteFile zigBuildTestBuild "out.txt" "hello").2.contents =
      "hello" ∧
    (zigBuildAddWriteFile zigBuildTestBuild "out.txt" "hello").2.step.kind =
      "write_file" ∧
    (zigBuildRunAddArg zigBuildTestRun "a").args = ["a"] ∧
    (zigBuildRunAddArgs zigBuildTestRun ["b", "c"]).args = ["b", "c"] ∧
    (zigBuildRunAddArgs (zigBuildRunAddArg zigBuildTestRun "a") ["b"]).args =
      ["a", "b"] ∧
    (zigBuildRunAddFileArg zigBuildTestRun "f").args = ["f"] ∧
    (zigBuildRunAddDirectoryArg zigBuildTestRun "d").args = ["d"] ∧
    (zigBuildRunAddArtifactArg zigBuildTestRun zigBuildTestCompile).args =
      ["app"] ∧
    (zigBuildRunAddOutputFileArg zigBuildTestRun "out").1.args = ["out"] ∧
    (zigBuildRunAddOutputFileArg zigBuildTestRun "out").2 = "out" ∧
    (zigBuildRunAddOutputDirectoryArg zigBuildTestRun "outd").1.args = ["outd"] ∧
    (zigBuildRunAddOutputDirectoryArg zigBuildTestRun "outd").2 = "outd" ∧
    (zigBuildRunAddFileContentArg zigBuildTestRun "data").1.args = ["data"] ∧
    (zigBuildRunAddFileContentArg zigBuildTestRun "data").2 = "data" ∧
    (zigBuildRunAddPrefixedFileArg zigBuildTestRun "--file=" "x").args =
      ["--file=x"] ∧
    (zigBuildRunAddPrefixedDirectoryArg zigBuildTestRun "--dir=" "d").args =
      ["--dir=d"] ∧
    (zigBuildRunAddPrefixedArtifactArg zigBuildTestRun "--art="
      zigBuildTestCompile).args = ["--art=app"] ∧
    (zigBuildRunAddPrefixedOutputFileArg zigBuildTestRun "--o=" "n").1.args =
      ["--o=n"] ∧
    (zigBuildRunAddPrefixedOutputFileArg zigBuildTestRun "--o=" "n").2 = "n" ∧
    (zigBuildRunAddPrefixedOutputDirectoryArg zigBuildTestRun "--od=" "n").1.args =
      ["--od=n"] ∧
    (zigBuildRunAddPrefixedOutputDirectoryArg zigBuildTestRun "--od=" "n").2 = "n" ∧
    (zigBuildRunAddPrefixedFileContentArg zigBuildTestRun "--c=" "v").1.args =
      ["--c=v"] ∧
    (zigBuildRunAddPrefixedFileContentArg zigBuildTestRun "--c=" "v").2 = "v" ∧
    (zigBuildRunAddPassThruArgs zigBuildTestRun ["p", "q"]).args = ["p", "q"] ∧
    (zigBuildRunSetCwd zigBuildTestRun "/tmp").cwd = "/tmp" ∧
    (zigBuildRunSetName zigBuildTestRun "renamed").step.name = "renamed" ∧
    (zigBuildRunSetEnvironmentVariable zigBuildTestRun "K" "V").env = ["K=V"] ∧
    (zigBuildRunRemoveEnvironmentVariable zigBuildTestRunEnv "K").env =
      ["OTHER=1", "K2=9"] ∧
    (zigBuildRunRemoveEnvironmentVariable zigBuildTestRunEnv "MISSING").env =
      ["K=V", "OTHER=1", "K2=9"] ∧
    (zigBuildRunClearEnvironment zigBuildTestRunEnv).env = [] ∧
    zigBuildRunGetEnvMap zigBuildTestRunEnv = ["K=V", "OTHER=1", "K2=9"] ∧
    (zigBuildRunCaptureStdout zigBuildTestRun).capturedStdout = true ∧
    (zigBuildRunCaptureStderr zigBuildTestRun).capturedStderr = true ∧
    (zigBuildRunEnableProtocolMode zigBuildTestRun).stdioMode = "protocol" ∧
    (zigBuildRunEnableProtocolMode zigBuildTestRun).capturedStdout = true ∧
    (zigBuildRunEnableProtocolMode zigBuildTestRun).capturedStderr = true ∧
    (zigBuildRunEnableTestRunnerMode zigBuildTestRun).stdioMode = "zig_test" ∧
    (zigBuildRunEnableTestRunnerMode zigBuildTestRun).capturedStdout = true ∧
    (zigBuildRunEnableTestRunnerMode zigBuildTestRun).capturedStderr = true ∧
    zigBuildBoolStr true = "true" ∧
    zigBuildBoolStr false = "false" ∧
    (zigBuildRunAddThirdPartyEnabledArg zigBuildTestRun "third" true).args =
      ["third=true"] ∧
    (zigBuildRunAddThirdPartyEnabledArg zigBuildTestRun "third" false).args =
      ["third=false"] := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide

def zigBuildRunExpectExitCode (run : BuildRunStepM) (code : Int) : BuildRunStepM :=
  { run with expectedExitCode := code, hasTermCheck := true, checks := run.checks ++ ["exit:" ++ toString code] }

def zigBuildRunExpectStdoutMatch (contains : String → String → Bool)
    (run : BuildRunStepM) (text : String) : BuildRunStepM × Bool :=
  let r1 := { run with expectedStdoutMatch := text, checks := run.checks ++ ["stdout_match:" ++ text] }
  let r2 :=
    if r1.hasTermCheck then r1
    else { r1 with hasTermCheck := true, expectedExitCode := 0, checks := r1.checks ++ ["exit:0"] }
  let ok := if r2.stdout = "" ∧ text ≠ "" then false else contains r2.stdout text
  (r2, ok)

def zigBuildRunExpectStderrMatch (contains : String → String → Bool)
    (run : BuildRunStepM) (text : String) : BuildRunStepM × Bool :=
  let r1 := { run with expectedStderrMatch := text, checks := run.checks ++ ["stderr_match:" ++ text] }
  let ok := if r1.stderr = "" ∧ text ≠ "" then false else contains r1.stderr text
  (r1, ok)

def zigBuildRunExpectStdoutEqual (run : BuildRunStepM) (text : String) :
    BuildRunStepM × Bool :=
  let r1 := { run with expectedStdoutEqual := text, checks := run.checks ++ ["stdout_equal:" ++ text] }
  let r2 :=
    if r1.hasTermCheck then r1
    else { r1 with hasTermCheck := true, expectedExitCode := 0, checks := r1.checks ++ ["exit:0"] }
  (r2, r2.stdout = text)

def zigBuildRunExpectStderrEqual (run : BuildRunStepM) (text : String) :
    BuildRunStepM × Bool :=
  let r1 := { run with expectedStderrEqual := text, checks := run.checks ++ ["stderr_equal:" ++ text] }
  (r1, r1.stderr = text)

def zigBuildEqContains (haystack needle : String) : Bool := haystack == needle

def zigBuildTestRunOut : BuildRunStepM :=
  { zigBuildTestRun with stdout := "hello", stderr := "oops" }

def zigBuildTestRunChecked : BuildRunStepM :=
  { zigBuildTestRunOut with hasTermCheck := true, expectedExitCode := 5, checks := ["pre"] }

theorem zigBuildRunChecks_spec :
    (zigBuildRunExpectExitCode zigBuildTestRun 7).expectedExitCode = 7 ∧
    (zigBuildRunExpectExitCode zigBuildTestRun 7).hasTermCheck = true ∧
    (zigBuildRunExpectExitCode zigBuildTestRun 7).checks = ["exit:7"] ∧
    (zigBuildRunExpectExitCode zigBuildTestRun (-1)).checks = ["exit:-1"] ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunOut "hello").1.expectedStdoutMatch =
      "hello" ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunOut "hello").1.checks =
      ["stdout_match:hello", "exit:0"] ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunOut "hello").1.hasTermCheck =
      true ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunOut "hello").1.expectedExitCode =
      0 ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunOut "hello").2 =
      true ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunOut "other").2 =
      false ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRun "hello").2 =
      false ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRun "hello").1.hasTermCheck =
      true ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunChecked "hello").1.checks =
      ["pre", "stdout_match:hello"] ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunChecked "hello").1.expectedExitCode =
      5 ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunChecked "hello").1.hasTermCheck =
      true ∧
    (zigBuildRunExpectStdoutMatch zigBuildEqContains zigBuildTestRunChecked "hello").2 =
      true ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunOut "hello").1.expectedStdoutEqual =
      "hello" ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunOut "hello").1.checks =
      ["stdout_equal:hello", "exit:0"] ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunOut "hello").1.hasTermCheck =
      true ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunOut "hello").1.expectedExitCode =
      0 ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunOut "hello").2 = true ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunOut "no").2 = false ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunChecked "hello").1.checks =
      ["pre", "stdout_equal:hello"] ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunChecked "hello").1.expectedExitCode =
      5 ∧
    (zigBuildRunExpectStdoutEqual zigBuildTestRunChecked "hello").2 = true ∧
    (zigBuildRunExpectStderrMatch zigBuildEqContains zigBuildTestRunOut "oops").1.expectedStderrMatch =
      "oops" ∧
    (zigBuildRunExpectStderrMatch zigBuildEqContains zigBuildTestRunOut "oops").1.checks =
      ["stderr_match:oops"] ∧
    (zigBuildRunExpectStderrMatch zigBuildEqContains zigBuildTestRunOut "oops").1.hasTermCheck =
      false ∧
    (zigBuildRunExpectStderrMatch zigBuildEqContains zigBuildTestRunOut "oops").2 =
      true ∧
    (zigBuildRunExpectStderrMatch zigBuildEqContains zigBuildTestRunOut "bad").2 =
      false ∧
    (zigBuildRunExpectStderrMatch zigBuildEqContains zigBuildTestRun "x").2 =
      false ∧
    (zigBuildRunExpectStderrEqual zigBuildTestRunOut "oops").1.expectedStderrEqual =
      "oops" ∧
    (zigBuildRunExpectStderrEqual zigBuildTestRunOut "oops").1.checks =
      ["stderr_equal:oops"] ∧
    (zigBuildRunExpectStderrEqual zigBuildTestRunOut "oops").1.hasTermCheck =
      false ∧
    (zigBuildRunExpectStderrEqual zigBuildTestRunOut "oops").2 = true ∧
    (zigBuildRunExpectStderrEqual zigBuildTestRunOut "bad").2 = false ∧
    (zigBuildRunSetPreopen zigBuildTestRun "").1.preopens = [] ∧
    (zigBuildRunSetPreopen zigBuildTestRun "").2 = false ∧
    (zigBuildRunSetPreopen zigBuildTestRun "p").1.preopens = ["p"] ∧
    (zigBuildRunSetPreopen zigBuildTestRun "p").2 = true ∧
    (zigBuildRunSetPreopen (zigBuildRunSetPreopen zigBuildTestRun "p").1 "p").1.preopens =
      ["p"] ∧
    (zigBuildRunSetPreopen (zigBuildRunSetPreopen zigBuildTestRun "p").1 "p").2 =
      true ∧
    (zigBuildRunAddFileInput zigBuildTestRun "").1.fileInputs = [] ∧
    (zigBuildRunAddFileInput zigBuildTestRun "").2 = false ∧
    (zigBuildRunAddFileInput zigBuildTestRun "f").1.fileInputs = ["f"] ∧
    (zigBuildRunAddFileInput zigBuildTestRun "f").2 = true ∧
    (zigBuildRunAddFileInput (zigBuildRunAddFileInput zigBuildTestRun "f").1 "f").1.fileInputs =
      ["f"] ∧
    (zigBuildRunAddFileInput (zigBuildRunAddFileInput zigBuildTestRun "f").1 "f").2 =
      true ∧
    (zigBuildRunAddCheck zigBuildTestRun).1.checks = ["check"] ∧
    (zigBuildRunAddCheck zigBuildTestRun).2 = zigBuildTestRun.step ∧
    zigBuildRunHasTermCheck zigBuildTestRun = false ∧
    zigBuildRunHasTermCheck zigBuildTestRunChecked = true := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide

def zigBuildWriteFileAdd (step : BuildWriteFileM) (name contents : String) :
    BuildWriteFileM :=
  { step with path := name, contents := contents }
def zigBuildWriteFileAddCopyFile (step : BuildWriteFileM) (source dest : String) :
    BuildWriteFileM :=
  { step with path := dest, contents := source }
def zigBuildWriteFileAddCopyDirectory (step : BuildWriteFileM)
    (source dest _options : String) : BuildWriteFileM :=
  { step with path := dest, contents := source }

def zigBuildConfigHeaderAddIdent (header : BuildConfigHeaderM) (name : String) :
    BuildConfigHeaderM :=
  { header with values := header.values ++ [name] }
def zigBuildConfigHeaderAddValue (header : BuildConfigHeaderM)
    (name value : String) : BuildConfigHeaderM :=
  { header with values := header.values ++ [name ++ "=" ++ value] }
def zigBuildConfigHeaderAddValues (header : BuildConfigHeaderM)
    (values : List String) : BuildConfigHeaderM :=
  { header with values := header.values ++ values }
def zigBuildConfigHeaderGetOutputDir (header : BuildConfigHeaderM) : String :=
  header.outputDir
def zigBuildConfigHeaderGetOutputFile (header : BuildConfigHeaderM) : String :=
  header.includePath
def zigBuildConfigHeaderStyleGetPath (style : String) : String :=
  if style = "blank" ∨ style = "nasm" then "" else style

def zigBuildOptionsAddOption (options : BuildOptionsM) (name value : String) :
    BuildOptionsM :=
  { options with values := options.values ++ [name ++ "=" ++ value] }
def zigBuildOptionsAddOptionPath (options : BuildOptionsM) (name path : String) :
    BuildOptionsM :=
  { options with values := options.values ++ [name ++ "=" ++ path] }
def zigBuildOptionsAddOptionPathDirectory (options : BuildOptionsM) (name path : String) :
    BuildOptionsM :=
  { options with values := options.values ++ [name ++ "=" ++ path] }
def zigBuildOptionsAddOptionPathUntracked (options : BuildOptionsM) (name path : String) :
    BuildOptionsM :=
  { options with values := options.values ++ [name ++ "=" ++ path] }
def zigBuildOptionsGetOutput (options : BuildOptionsM) : BuildModuleM :=
  options.rootModule
def zigBuildOptionsCreateModule (_build : BuildGraphM) (options : BuildOptionsM) :
    BuildModuleM := options.rootModule

def zigBuildTranslateCAddIncludePath (step : BuildTranslateCM) (dir : String) :
    BuildTranslateCM :=
  { step with includeDirs := zigBuildPushUniqueM step.includeDirs dir }
def zigBuildTranslateCAddSystemIncludePath (step : BuildTranslateCM) (dir : String) :
    BuildTranslateCM :=
  { step with includeDirs := zigBuildPushUniqueM step.includeDirs dir }
def zigBuildTranslateCAddAfterIncludePath (step : BuildTranslateCM) (dir : String) :
    BuildTranslateCM :=
  { step with includeDirs := zigBuildPushUniqueM step.includeDirs dir }
def zigBuildTranslateCAddCFlags (step : BuildTranslateCM) (flags : List String) :
    BuildTranslateCM :=
  { step with cFlags := step.cFlags ++ flags }
def zigBuildTranslateCDefineCMacro (step : BuildTranslateCM) (name value : String) :
    BuildTranslateCM :=
  { step with macros := step.macros ++ [name ++ "=" ++ value] }
def zigBuildTranslateCDefineCMacroRaw (step : BuildTranslateCM) (text : String) :
    BuildTranslateCM :=
  { step with macros := step.macros ++ [text] }
def zigBuildTranslateCLinkSystemLibrary (step : BuildTranslateCM)
    (name _strategy : String) : BuildTranslateCM :=
  { step with systemLibraries := zigBuildPushUniqueM step.systemLibraries name }
def zigBuildTranslateCGetOutput (step : BuildTranslateCM) : String := step.outputPath
def zigBuildTranslateCCreateModule (_build : BuildGraphM) (step : BuildTranslateCM) :
    BuildModuleM := step.rootModule
def zigBuildTranslateCAddModule (_build : BuildGraphM) (step : BuildTranslateCM)
    (rootModule : BuildModuleM) : BuildTranslateCM :=
  { step with includeDirs := zigBuildPushUniqueM step.includeDirs rootModule.name }
def zigBuildTranslateCAddConfigHeader (step : BuildTranslateCM)
    (header : BuildConfigHeaderM) : BuildTranslateCM :=
  { step with includeDirs := zigBuildPushUniqueM step.includeDirs header.includePath }
def zigBuildTranslateCAddCheckFile (step : BuildTranslateCM) (file : String) :
    BuildTranslateCM × Bool :=
  if file = "" then (step, false)
  else if file ∈ step.checkFiles then (step, true)
  else ({ step with checkFiles := step.checkFiles ++ [file] }, true)
def zigBuildTranslateCAddFrameworkPath (step : BuildTranslateCM) (dir : String) :
    BuildTranslateCM :=
  { step with includeDirs := zigBuildPushUniqueM step.includeDirs dir }
def zigBuildTranslateCAddSystemFrameworkPath (step : BuildTranslateCM) (dir : String) :
    BuildTranslateCM :=
  { step with includeDirs := zigBuildPushUniqueM step.includeDirs dir }

def zigBuildObjCopyGetOutput (copy : BuildObjCopyM) : String := copy.output
def zigBuildObjCopyGetOutputSeparatedDebug (copy : BuildObjCopyM) : String :=
  copy.output ++ ".debug"

def zigBuildMakeInstallStep (stepKind dir mode : String) (build : BuildGraphM)
    (optionsName source dest : String) : BuildGraphM × BuildInstallStepM :=
  let res := zigBuildGraphAddStep build optionsName stepKind
  (res.1, { step := res.2, source := source, dest := dest, dir := dir, mode := mode })

def zigBuildAddInstallFile (build : BuildGraphM) (optionsName source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildMakeInstallStep "install_file" "prefix" "file" build optionsName source dest
def zigBuildAddInstallBinFile (build : BuildGraphM) (optionsName source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildMakeInstallStep "install_file" "bin" "bin" build optionsName source dest
def zigBuildAddInstallLibFile (build : BuildGraphM) (optionsName source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildMakeInstallStep "install_file" "lib" "lib" build optionsName source dest
def zigBuildAddInstallHeaderFile (build : BuildGraphM) (optionsName source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildMakeInstallStep "install_file" "include" "header" build optionsName source dest
def zigBuildAddInstallFileWithDir (build : BuildGraphM) (optionsName source dir dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildMakeInstallStep "install_file" dir "file" build optionsName source dest
def zigBuildAddInstallDirectory (build : BuildGraphM) (optionsName source dest _options : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildMakeInstallStep "install_dir" dest "directory" build optionsName source dest

def zigBuildInstallFile (build : BuildGraphM) (source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildAddInstallFile build ("install " ++ dest) source dest
def zigBuildInstallBinFile (build : BuildGraphM) (source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildAddInstallBinFile build ("install " ++ dest) source dest
def zigBuildInstallLibFile (build : BuildGraphM) (source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildAddInstallLibFile build ("install " ++ dest) source dest
def zigBuildInstallDirectory (build : BuildGraphM) (source dest : String) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildAddInstallDirectory build ("install " ++ dest) source dest ""

def zigBuildAddInstallArtifact (build : BuildGraphM) (artifact : BuildCompileStepM)
    (dest : String) : BuildGraphM × BuildInstallStepM :=
  let res := zigBuildGraphAddStep build ("install " ++ artifact.outputPath) "install_artifact"
  (res.1,
    { step := res.2, source := artifact.outputPath, dest := dest,
      dir := "bin", mode := artifact.kind })
def zigBuildInstallArtifact (build : BuildGraphM) (artifact : BuildCompileStepM) :
    BuildGraphM × BuildInstallStepM :=
  zigBuildAddInstallArtifact build artifact "bin"

def zigBuildAddConfigHeader (build : BuildGraphM) (optionsName style includePath : String) :
    BuildGraphM × BuildConfigHeaderM :=
  let res := zigBuildGraphAddStep build optionsName "config_header"
  (res.1,
    { step := res.2, style := style, includePath := includePath,
      values := [], outputDir := "zig-cache" })

def zigBuildAddOptions (build : BuildGraphM) (optionsName : String)
    (rootModule : BuildModuleM) : BuildGraphM × BuildOptionsM :=
  let res := zigBuildGraphAddStep build optionsName "options"
  (res.1, { step := res.2, rootModule := rootModule, values := [] })

def zigBuildAddTranslateC (build : BuildGraphM) (optionsName source : String) :
    BuildGraphM × BuildTranslateCM :=
  let res := zigBuildGraphAddStep build optionsName "translate_c"
  let rootModule := zigBuildModuleInit optionsName source
    { arch := "native", os := "native", abi := "native", cpuModel := "baseline" }
    "debug"
  (res.1,
    { step := res.2, includeDirs := [], cFlags := [], macros := [],
      rootModule := rootModule, outputPath := optionsName, systemLibraries := [],
      checkFiles := [] })

def zigBuildAddObjCopy (build : BuildGraphM) (optionsName input output : String) :
    BuildGraphM × BuildObjCopyM :=
  let res := zigBuildGraphAddStep build optionsName "objcopy"
  (res.1,
    { step := res.2, input := input, output := output, format := "",
      strip := false, sections := [] })

def zigBuildTestTranslate : BuildTranslateCM :=
  (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2

def zigBuildTestObjCopy : BuildObjCopyM :=
  (zigBuildAddObjCopy zigBuildTestBuild "oc" "in.o" "out.o").2

theorem zigBuildWriteConfigTranslate_spec :
    (zigBuildWriteFileAdd (zigBuildAddWriteFile zigBuildTestBuild "a" "b").2 "n" "c").path = "n" ∧
    (zigBuildWriteFileAdd (zigBuildAddWriteFile zigBuildTestBuild "a" "b").2 "n" "c").contents = "c" ∧
    (zigBuildWriteFileAddCopyFile (zigBuildAddWriteFile zigBuildTestBuild "a" "b").2 "src" "dst").path = "dst" ∧
    (zigBuildWriteFileAddCopyFile (zigBuildAddWriteFile zigBuildTestBuild "a" "b").2 "src" "dst").contents = "src" ∧
    (zigBuildWriteFileAddCopyDirectory (zigBuildAddWriteFile zigBuildTestBuild "a" "b").2 "src" "dst" "opt").path = "dst" ∧
    (zigBuildWriteFileAddCopyDirectory (zigBuildAddWriteFile zigBuildTestBuild "a" "b").2 "src" "dst" "opt").contents = "src" ∧
    (zigBuildConfigHeaderAddIdent zigBuildTestHeader "ID").values = ["ID"] ∧
    (zigBuildConfigHeaderAddValue zigBuildTestHeader "K" "V").values = ["K=V"] ∧
    (zigBuildConfigHeaderAddValues zigBuildTestHeader ["A", "B"]).values = ["A", "B"] ∧
    zigBuildConfigHeaderGetOutputDir zigBuildTestHeader = "zig-cache" ∧
    zigBuildConfigHeaderGetOutputFile zigBuildTestHeader = "cfg.h" ∧
    zigBuildConfigHeaderStyleGetPath "blank" = "" ∧
    zigBuildConfigHeaderStyleGetPath "nasm" = "" ∧
    zigBuildConfigHeaderStyleGetPath "gcc" = "gcc" ∧
    (zigBuildConfigHeaderStyleGetPath "unknown").length = 7 ∧
    (zigBuildOptionsAddOption zigBuildTestOptions "K" "V").values =
      ["k=v", "K=V"] ∧
    (zigBuildOptionsAddOptionPath zigBuildTestOptions "P" "/x").values =
      ["k=v", "P=/x"] ∧
    (zigBuildOptionsAddOptionPathDirectory zigBuildTestOptions "D" "/d").values =
      ["k=v", "D=/d"] ∧
    (zigBuildOptionsAddOptionPathUntracked zigBuildTestOptions "U" "/u").values =
      ["k=v", "U=/u"] ∧
    zigBuildOptionsGetOutput zigBuildTestOptions = zigBuildTestModule ∧
    zigBuildOptionsCreateModule zigBuildTestBuild zigBuildTestOptions = zigBuildTestModule ∧
    (zigBuildTranslateCAddIncludePath zigBuildTestTranslate "inc").includeDirs = ["inc"] ∧
    (zigBuildTranslateCAddIncludePath
      (zigBuildTranslateCAddIncludePath zigBuildTestTranslate "inc") "inc").includeDirs = ["inc"] ∧
    (zigBuildTranslateCAddSystemIncludePath zigBuildTestTranslate "sinc").includeDirs = ["sinc"] ∧
    (zigBuildTranslateCAddAfterIncludePath zigBuildTestTranslate "ainc").includeDirs = ["ainc"] ∧
    (zigBuildTranslateCAddCFlags zigBuildTestTranslate ["-O2", "-w"]).cFlags = ["-O2", "-w"] ∧
    (zigBuildTranslateCDefineCMacro zigBuildTestTranslate "A" "1").macros = ["A=1"] ∧
    (zigBuildTranslateCDefineCMacroRaw zigBuildTestTranslate "B=2").macros = ["B=2"] ∧
    (zigBuildTranslateCLinkSystemLibrary zigBuildTestTranslate "m" "needed").systemLibraries = ["m"] ∧
    zigBuildTranslateCGetOutput zigBuildTestTranslate = "tr" ∧
    zigBuildTranslateCCreateModule zigBuildTestBuild zigBuildTestTranslate =
      zigBuildTestTranslate.rootModule ∧
    (zigBuildTranslateCAddModule zigBuildTestBuild zigBuildTestTranslate zigBuildTestModule).includeDirs =
      ["m"] ∧
    (zigBuildTranslateCAddConfigHeader zigBuildTestTranslate zigBuildTestHeader).includeDirs =
      ["cfg.h"] ∧
    (zigBuildTranslateCAddCheckFile zigBuildTestTranslate "").1.checkFiles = [] ∧
    (zigBuildTranslateCAddCheckFile zigBuildTestTranslate "").2 = false ∧
    (zigBuildTranslateCAddCheckFile zigBuildTestTranslate "f.h").1.checkFiles = ["f.h"] ∧
    (zigBuildTranslateCAddCheckFile zigBuildTestTranslate "f.h").2 = true ∧
    (zigBuildTranslateCAddCheckFile
      (zigBuildTranslateCAddCheckFile zigBuildTestTranslate "f.h").1 "f.h").1.checkFiles =
      ["f.h"] ∧
    (zigBuildTranslateCAddCheckFile
      (zigBuildTranslateCAddCheckFile zigBuildTestTranslate "f.h").1 "f.h").2 = true ∧
    (zigBuildTranslateCAddFrameworkPath zigBuildTestTranslate "/fw").includeDirs = ["/fw"] ∧
    (zigBuildTranslateCAddSystemFrameworkPath zigBuildTestTranslate "/sfw").includeDirs = ["/sfw"] ∧
    zigBuildObjCopyGetOutput zigBuildTestObjCopy = "out.o" ∧
    zigBuildObjCopyGetOutputSeparatedDebug zigBuildTestObjCopy = "out.o.debug" ∧
    (zigBuildAddInstallFile zigBuildTestBuild "ins" "src.bin" "bin/app").2.step.kind = "install_file" ∧
    (zigBuildAddInstallFile zigBuildTestBuild "ins" "src.bin" "bin/app").2.dir = "prefix" ∧
    (zigBuildAddInstallFile zigBuildTestBuild "ins" "src.bin" "bin/app").2.mode = "file" ∧
    (zigBuildAddInstallFile zigBuildTestBuild "ins" "src.bin" "bin/app").2.source = "src.bin" ∧
    (zigBuildAddInstallFile zigBuildTestBuild "ins" "src.bin" "bin/app").2.dest = "bin/app" ∧
    (zigBuildAddInstallBinFile zigBuildTestBuild "ins" "a" "b").2.dir = "bin" ∧
    (zigBuildAddInstallBinFile zigBuildTestBuild "ins" "a" "b").2.mode = "bin" ∧
    (zigBuildAddInstallLibFile zigBuildTestBuild "ins" "a" "b").2.dir = "lib" ∧
    (zigBuildAddInstallLibFile zigBuildTestBuild "ins" "a" "b").2.mode = "lib" ∧
    (zigBuildAddInstallHeaderFile zigBuildTestBuild "ins" "a" "b").2.dir = "include" ∧
    (zigBuildAddInstallHeaderFile zigBuildTestBuild "ins" "a" "b").2.mode = "header" ∧
    (zigBuildAddInstallFileWithDir zigBuildTestBuild "ins" "a" "mydir" "b").2.dir = "mydir" ∧
    (zigBuildAddInstallFileWithDir zigBuildTestBuild "ins" "a" "mydir" "b").2.mode = "file" ∧
    (zigBuildAddInstallDirectory zigBuildTestBuild "ins" "srcdir" "dstdir" "opt").2.step.kind = "install_dir" ∧
    (zigBuildAddInstallDirectory zigBuildTestBuild "ins" "srcdir" "dstdir" "opt").2.dir = "dstdir" ∧
    (zigBuildAddInstallDirectory zigBuildTestBuild "ins" "srcdir" "dstdir" "opt").2.mode = "directory" ∧
    (zigBuildInstallFile zigBuildTestBuild "s" "d").2.step.name = "install d" ∧
    (zigBuildInstallBinFile zigBuildTestBuild "s" "d").2.step.name = "install d" ∧
    (zigBuildInstallLibFile zigBuildTestBuild "s" "d").2.step.name = "install d" ∧
    (zigBuildInstallDirectory zigBuildTestBuild "s" "d").2.step.name = "install d" ∧
    (zigBuildAddInstallArtifact zigBuildTestBuild zigBuildTestCompile "bin/x").2.step.kind = "install_artifact" ∧
    (zigBuildAddInstallArtifact zigBuildTestBuild zigBuildTestCompile "bin/x").2.step.name = "install app" ∧
    (zigBuildAddInstallArtifact zigBuildTestBuild zigBuildTestCompile "bin/x").2.source = "app" ∧
    (zigBuildAddInstallArtifact zigBuildTestBuild zigBuildTestCompile "bin/x").2.dest = "bin/x" ∧
    (zigBuildAddInstallArtifact zigBuildTestBuild zigBuildTestCompile "bin/x").2.dir = "bin" ∧
    (zigBuildAddInstallArtifact zigBuildTestBuild zigBuildTestCompile "bin/x").2.mode = "exe" ∧
    (zigBuildInstallArtifact zigBuildTestBuild zigBuildTestCompile).2.dest = "bin" ∧
    (zigBuildAddConfigHeader zigBuildTestBuild "hdr" "nasm" "incl.h").2.step.kind = "config_header" ∧
    (zigBuildAddConfigHeader zigBuildTestBuild "hdr" "nasm" "incl.h").2.style = "nasm" ∧
    (zigBuildAddConfigHeader zigBuildTestBuild "hdr" "nasm" "incl.h").2.includePath = "incl.h" ∧
    (zigBuildAddConfigHeader zigBuildTestBuild "hdr" "nasm" "incl.h").2.values = [] ∧
    (zigBuildAddConfigHeader zigBuildTestBuild "hdr" "nasm" "incl.h").2.outputDir = "zig-cache" ∧
    (zigBuildAddOptions zigBuildTestBuild "opt" zigBuildTestModule).2.step.kind = "options" ∧
    (zigBuildAddOptions zigBuildTestBuild "opt" zigBuildTestModule).2.rootModule = zigBuildTestModule ∧
    (zigBuildAddOptions zigBuildTestBuild "opt" zigBuildTestModule).2.values = [] ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.step.kind = "translate_c" ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.outputPath = "tr" ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.includeDirs = [] ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.cFlags = [] ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.macros = [] ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.systemLibraries = [] ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.checkFiles = [] ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.rootModule.name = "tr" ∧
    (zigBuildAddTranslateC zigBuildTestBuild "tr" "in.h").2.rootModule.rootSourceFile = "in.h" ∧
    (zigBuildAddObjCopy zigBuildTestBuild "oc" "in.o" "out.o").2.step.kind = "objcopy" ∧
    (zigBuildAddObjCopy zigBuildTestBuild "oc" "in.o" "out.o").2.input = "in.o" ∧
    (zigBuildAddObjCopy zigBuildTestBuild "oc" "in.o" "out.o").2.output = "out.o" ∧
    (zigBuildAddObjCopy zigBuildTestBuild "oc" "in.o" "out.o").2.format = "" ∧
    (zigBuildAddObjCopy zigBuildTestBuild "oc" "in.o" "out.o").2.strip = false ∧
    (zigBuildAddObjCopy zigBuildTestBuild "oc" "in.o" "out.o").2.sections = [] := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide

def zigBuildManifestInit : BuildManifestM :=
  { entries := [], digest := "", finalized := false }

def zigBuildManifestAddEntry (m : BuildManifestM) (path : String) : BuildManifestM :=
  { m with entries := m.entries ++ [path] }
def zigBuildManifestAddInputPath := zigBuildManifestAddEntry
def zigBuildManifestAddInputPathOptional := zigBuildManifestAddEntry
def zigBuildManifestAddInputDepFile := zigBuildManifestAddEntry
def zigBuildManifestAddDiscoveredPath := zigBuildManifestAddEntry
def zigBuildManifestAddDiscoveredManifest := zigBuildManifestAddEntry
def zigBuildManifestAddDiscoveredDepFile := zigBuildManifestAddEntry

def zigBuildManifestFinalize (m : BuildManifestM) : BuildManifestM :=
  { m with finalized := true }
def zigBuildManifestHitDigest (m : BuildManifestM) : String := m.digest
def zigBuildManifestHitDigestHex (m : BuildManifestM) : String := m.digest
def zigBuildManifestMissDigest (m : BuildManifestM) : String := m.digest
def zigBuildManifestMissDigestHex (m : BuildManifestM) : String := m.digest
def zigBuildManifestDeinit (_m : BuildManifestM) : BuildManifestM :=
  zigBuildManifestInit

def zigBuildManifestCheck (existsFn : String → Bool) (m : BuildManifestM) :
    BuildManifestM × Bool :=
  let ok := m.entries.all (fun e => existsFn e)
  ({ m with finalized := true }, ok)

def zigBuildTestManifest : BuildManifestM :=
  zigBuildManifestAddInputPath
    (zigBuildManifestAddInputPathOptional
      (zigBuildManifestAddInputDepFile
        (zigBuildManifestAddDiscoveredPath
          (zigBuildManifestAddDiscoveredManifest
            (zigBuildManifestAddDiscoveredDepFile zigBuildManifestInit "a") "b") "c") "d") "e") "f"

def zigBuildTestManifestDigest : BuildManifestM :=
  { zigBuildManifestInit with entries := ["x"], digest := "deadbeef" }

def zigBuildTestExistsOne (path : String) : Bool := path == "a"

def zigBuildWipInit : BuildWipM := { data := "", count := 0 }

def zigBuildWipAddStringM (w : BuildWipM) (text : String) : BuildWipM :=
  { data := w.data ++ text, count := w.count + 1 }
def zigBuildWipAddSemver (w : BuildWipM) (major minor patch : Nat) : BuildWipM :=
  zigBuildWipAddStringM w
    (toString major ++ "." ++ toString minor ++ "." ++ toString patch)
def zigBuildWipAddTarget (w : BuildWipM) (arch os abi : String) : BuildWipM :=
  zigBuildWipAddStringM w (arch ++ "-" ++ os ++ "-" ++ abi)
def zigBuildWipAddTargetQuery (w : BuildWipM) (query : BuildTargetQueryM) :
    BuildWipM :=
  zigBuildWipAddStringM w (query.arch ++ "-" ++ query.os ++ "-" ++ query.abi)
def zigBuildWipStringSlice (w : BuildWipM) : String := w.data
def zigBuildWipDeinit (_w : BuildWipM) : BuildWipM :=
  { data := "", count := 0 }

theorem zigBuildManifestWip_spec :
    zigBuildManifestInit.entries = [] ∧
    zigBuildManifestInit.digest = "" ∧
    zigBuildManifestInit.finalized = false ∧
    zigBuildTestManifest.entries = ["a", "b", "c", "d", "e", "f"] ∧
    (zigBuildManifestAddInputPath zigBuildManifestInit "p").entries = ["p"] ∧
    (zigBuildManifestAddInputPathOptional zigBuildManifestInit "p").entries = ["p"] ∧
    (zigBuildManifestAddInputDepFile zigBuildManifestInit "p").entries = ["p"] ∧
    (zigBuildManifestAddDiscoveredPath zigBuildManifestInit "p").entries = ["p"] ∧
    (zigBuildManifestAddDiscoveredManifest zigBuildManifestInit "p").entries = ["p"] ∧
    (zigBuildManifestAddDiscoveredDepFile zigBuildManifestInit "p").entries = ["p"] ∧
    (zigBuildManifestFinalize zigBuildTestManifestDigest).finalized = true ∧
    (zigBuildManifestFinalize zigBuildTestManifestDigest).digest = "deadbeef" ∧
    (zigBuildManifestFinalize zigBuildTestManifestDigest).entries = ["x"] ∧
    zigBuildManifestHitDigest zigBuildTestManifestDigest = "deadbeef" ∧
    zigBuildManifestHitDigestHex zigBuildTestManifestDigest = "deadbeef" ∧
    zigBuildManifestMissDigest zigBuildTestManifestDigest = "deadbeef" ∧
    zigBuildManifestMissDigestHex zigBuildTestManifestDigest = "deadbeef" ∧
    zigBuildManifestDeinit zigBuildTestManifestDigest = zigBuildManifestInit ∧
    (zigBuildManifestCheck zigBuildTestExistsOne
      (zigBuildManifestAddInputPath zigBuildManifestInit "a")).1.finalized = true ∧
    (zigBuildManifestCheck zigBuildTestExistsOne
      (zigBuildManifestAddInputPath zigBuildManifestInit "a")).2 = true ∧
    (zigBuildManifestCheck zigBuildTestExistsOne
      (zigBuildManifestAddInputPath
        (zigBuildManifestAddInputPath zigBuildManifestInit "a") "b")).2 = false ∧
    (zigBuildManifestCheck zigBuildTestExistsOne zigBuildManifestInit).2 = true ∧
    zigBuildTestManifest.entries = zigBuildTestManifest.entries ∧
    zigBuildWipInit.data = "" ∧
    zigBuildWipInit.count = 0 ∧
    (zigBuildWipAddSemver zigBuildWipInit 1 2 3).data = "1.2.3" ∧
    (zigBuildWipAddSemver zigBuildWipInit 1 2 3).count = 1 ∧
    (zigBuildWipAddSemver ⟨"pre", 5⟩ 10 20 30).data = "pre10.20.30" ∧
    (zigBuildWipAddSemver ⟨"pre", 5⟩ 10 20 30).count = 6 ∧
    (zigBuildWipAddTarget zigBuildWipInit "x86_64" "linux" "gnu").data =
      "x86_64-linux-gnu" ∧
    (zigBuildWipAddTarget zigBuildWipInit "x86_64" "linux" "gnu").count = 1 ∧
    (zigBuildWipAddTargetQuery zigBuildWipInit zigBuildTestTarget).data =
      "x86_64-linux-gnu" ∧
    (zigBuildWipAddTargetQuery zigBuildWipInit zigBuildTestTarget).count = 1 ∧
    zigBuildWipStringSlice ⟨"abc", 2⟩ = "abc" ∧
    zigBuildWipDeinit ⟨"abc", 2⟩ = zigBuildWipInit ∧
    (∀ (existsFn : String → Bool) (m : BuildManifestM),
      (zigBuildManifestCheck existsFn m).2 = true ↔
        ∀ e ∈ m.entries, existsFn e = true) ∧
    (∀ (existsFn : String → Bool) (m : BuildManifestM),
      (zigBuildManifestCheck existsFn m).1.finalized = true) := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide
    | (intro existsFn m
       unfold zigBuildManifestCheck
       first | exact List.all_eq_true | rfl)

/-! =========================================================================
   zigllvm — LLVM enum tables, addrspace constants, IR builder helpers
   ========================================================================= -/

def zigLlvmChoiceTables : List (String × List String) :=
  [("ZigLlvmFpClass",
     ["all", "inf", "nan", "ninf", "nnorm", "norm", "nsub", "nzero",
      "pinf", "pnorm", "psub", "pzero", "qnan", "snan", "sub", "zero"]),
   ("ZigLlvmLinkageKind",
     ["private", "internal", "weak", "weak_odr", "linkonce", "linkonce_odr",
      "available_externally", "appending", "common", "extern_weak", "external"]),
   ("ZigLlvmVisibilityKind", ["default", "hidden", "protected"]),
   ("ZigLlvmPreemptionKind", ["dso_preemptable", "dso_local", "implicit_dso_local"]),
   ("ZigLlvmDllStorageKind", ["default", "dllimport", "dllexport"]),
   ("ZigLlvmThreadLocalKind",
     ["default", "generaldynamic", "localdynamic", "initialexec", "localexec"]),
   ("ZigLlvmMutabilityKind", ["global", "constant"]),
   ("ZigLlvmUnnamedAddrKind", ["default", "unnamed_addr", "local_unnamed_addr"]),
   ("ZigLlvmAtomicOrderingKind",
     ["unordered", "monotonic", "acquire", "release", "acquire_release",
      "sequentially_consistent"]),
   ("ZigLlvmMemoryAccessKindTag", ["normal", "volatile", "atomic"]),
   ("ZigLlvmCallConvKind",
     ["default", "c", "fastcc", "coldcc", "x86_stdcall", "x86_fastcall",
      "x86_thiscall", "x86_vectorcall", "win64", "sysv", "aapcs", "aapcs_vfp",
      "swiftcc", "spir_kernel", "spir_func", "amdgpu_kernel", "amdgpu_hs",
      "amdgpu_vs", "amdgpu_gs", "amdgpu_ps", "amdgpu_cs", "amdgpu_gfx",
      "tailcc", "ghccc", "ccc"]),
   ("ZigLlvmBinaryOp",
     ["add", "sub", "mul", "udiv", "sdiv", "urem", "srem", "shl", "lshr",
      "ashr", "and_op", "or_op", "xor"]),
   ("ZigLlvmCastOp",
     ["trunc", "zext", "sext", "fptrunc", "fpext", "fptoui", "fptosi",
      "uitofp", "sitofp", "ptrtoint", "inttoptr", "bitcast", "addrspacecast"]),
   ("ZigLlvmCmpPred",
     ["eq", "ne", "ugt", "uge", "ult", "ule", "sgt", "sge", "slt", "sle",
      "oeq", "one", "ogt", "oge", "olt", "ole", "ord", "uno", "ueq", "une",
      "true_pred", "false_pred"]),
   ("ZigLlvmCapturesComponents", ["none", "all"])]

def zigLlvmChoiceTags (name : String) : List String :=
  match zigLlvmChoiceTables.find? (fun p => p.1 == name) with
  | some p => p.2
  | none => []

def zigLlvmChoiceTagTotal : Nat :=
  zigLlvmChoiceTables.foldl (fun acc p => acc + p.2.length) 0

theorem zigLlvmChoiceTables_spec :
    zigLlvmChoiceTables.length = 15 ∧
    zigLlvmChoiceTagTotal = 130 ∧
    zigLlvmChoiceTables.all (fun p => decide (p.2.Nodup)) = true ∧
    zigLlvmChoiceTables.all (fun p => decide (p.2.length > 0)) = true ∧
    (zigLlvmChoiceTables.map (fun p => p.1)).Nodup ∧
    (zigLlvmChoiceTags "ZigLlvmFpClass").length = 16 ∧
    (zigLlvmChoiceTags "ZigLlvmLinkageKind").length = 11 ∧
    (zigLlvmChoiceTags "ZigLlvmVisibilityKind").length = 3 ∧
    (zigLlvmChoiceTags "ZigLlvmPreemptionKind").length = 3 ∧
    (zigLlvmChoiceTags "ZigLlvmDllStorageKind").length = 3 ∧
    (zigLlvmChoiceTags "ZigLlvmThreadLocalKind").length = 5 ∧
    (zigLlvmChoiceTags "ZigLlvmMutabilityKind").length = 2 ∧
    (zigLlvmChoiceTags "ZigLlvmUnnamedAddrKind").length = 3 ∧
    (zigLlvmChoiceTags "ZigLlvmAtomicOrderingKind").length = 6 ∧
    (zigLlvmChoiceTags "ZigLlvmMemoryAccessKindTag").length = 3 ∧
    (zigLlvmChoiceTags "ZigLlvmCallConvKind").length = 25 ∧
    (zigLlvmChoiceTags "ZigLlvmBinaryOp").length = 13 ∧
    (zigLlvmChoiceTags "ZigLlvmCastOp").length = 13 ∧
    (zigLlvmChoiceTags "ZigLlvmCmpPred").length = 22 ∧
    (zigLlvmChoiceTags "ZigLlvmCapturesComponents").length = 2 ∧
    "qnan" ∈ zigLlvmChoiceTags "ZigLlvmFpClass" ∧
    "sequentially_consistent" ∈ zigLlvmChoiceTags "ZigLlvmAtomicOrderingKind" ∧
    "amdgpu_gfx" ∈ zigLlvmChoiceTags "ZigLlvmCallConvKind" ∧
    "addrspacecast" ∈ zigLlvmChoiceTags "ZigLlvmCastOp" ∧
    "true_pred" ∈ zigLlvmChoiceTags "ZigLlvmCmpPred" ∧
    "missing" ∉ zigLlvmChoiceTags "ZigLlvmFpClass" ∧
    zigLlvmChoiceTags "UnknownChoice" = [] := by
  repeat' apply And.intro
  all_goals decide

def zigLlvmAddrspaceConstants : List (String × Nat) :=
  [("ZIGLLVM_ADDRSPACE_X86_GS", 256), ("ZIGLLVM_ADDRSPACE_X86_FS", 257),
   ("ZIGLLVM_ADDRSPACE_X86_SS", 258), ("ZIGLLVM_ADDRSPACE_X86_PTR32_SPTR", 270),
   ("ZIGLLVM_ADDRSPACE_X86_PTR32_UPTR", 271), ("ZIGLLVM_ADDRSPACE_X86_PTR64", 272),
   ("ZIGLLVM_ADDRSPACE_AVR_DATA", 0), ("ZIGLLVM_ADDRSPACE_AVR_PROGRAM", 1),
   ("ZIGLLVM_ADDRSPACE_AVR_PROGRAM1", 2), ("ZIGLLVM_ADDRSPACE_AVR_PROGRAM2", 3),
   ("ZIGLLVM_ADDRSPACE_AVR_PROGRAM3", 4), ("ZIGLLVM_ADDRSPACE_AVR_PROGRAM4", 5),
   ("ZIGLLVM_ADDRSPACE_AVR_PROGRAM5", 6), ("ZIGLLVM_ADDRSPACE_NVPTX_GENERIC", 0),
   ("ZIGLLVM_ADDRSPACE_NVPTX_GLOBAL", 1), ("ZIGLLVM_ADDRSPACE_NVPTX_CONSTANT", 2),
   ("ZIGLLVM_ADDRSPACE_NVPTX_SHARED", 3), ("ZIGLLVM_ADDRSPACE_NVPTX_PARAM", 4),
   ("ZIGLLVM_ADDRSPACE_NVPTX_LOCAL", 5), ("ZIGLLVM_ADDRSPACE_AMDGPU_FLAT", 0),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_GLOBAL", 1), ("ZIGLLVM_ADDRSPACE_AMDGPU_REGION", 2),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_LOCAL", 3), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT", 4),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_PRIVATE", 5), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_32BIT", 6),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_BUFFER_FAT_POINTER", 7), ("ZIGLLVM_ADDRSPACE_AMDGPU_BUFFER_RESOURCE", 8),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_BUFFER_STRIDED_POINTER", 9), ("ZIGLLVM_ADDRSPACE_AMDGPU_PARAM_D", 6),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_PARAM_I", 7), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_0", 8),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_1", 9), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_2", 10),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_3", 11), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_4", 12),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_5", 13), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_6", 14),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_7", 15), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_8", 16),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_9", 17), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_10", 18),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_11", 19), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_12", 20),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_13", 21), ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_14", 22),
   ("ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_15", 23), ("ZIGLLVM_ADDRSPACE_AMDGPU_STREAMOUT_REGISTER", 128),
   ("ZIGLLVM_ADDRSPACE_SPIRV_FUNCTION", 0), ("ZIGLLVM_ADDRSPACE_SPIRV_CROSS_WORKGROUP", 1),
   ("ZIGLLVM_ADDRSPACE_SPIRV_UNIFORM_CONSTANT", 2), ("ZIGLLVM_ADDRSPACE_SPIRV_WORKGROUP", 3),
   ("ZIGLLVM_ADDRSPACE_SPIRV_GENERIC", 4), ("ZIGLLVM_ADDRSPACE_SPIRV_DEVICE_ONLY_INTEL", 5),
   ("ZIGLLVM_ADDRSPACE_SPIRV_HOST_ONLY_INTEL", 6), ("ZIGLLVM_ADDRSPACE_SPIRV_INPUT", 7),
   ("ZIGLLVM_ADDRSPACE_WASM_DEFAULT", 0), ("ZIGLLVM_ADDRSPACE_WASM_VARIABLE", 1),
   ("ZIGLLVM_ADDRSPACE_WASM_EXTERNREF", 10), ("ZIGLLVM_ADDRSPACE_WASM_FUNCREF", 20)]

def zigLlvmAddrspaceConst (name : String) : Option Nat :=
  match zigLlvmAddrspaceConstants.find? (fun p => p.1 == name) with
  | some p => some p.2
  | none => none

theorem zigLlvmAddrspaceConstants_spec :
    zigLlvmAddrspaceConstants.length = 60 ∧
    (zigLlvmAddrspaceConstants.map (fun p => p.1)).Nodup ∧
    zigLlvmAddrspaceConstants.all (fun p => decide (p.2 < 65536)) = true ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_X86_GS" = some 256 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_X86_FS" = some 257 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_X86_SS" = some 258 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_X86_PTR32_SPTR" = some 270 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_X86_PTR32_UPTR" = some 271 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_X86_PTR64" = some 272 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_AVR_DATA" = some 0 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_AVR_PROGRAM5" = some 6 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_NVPTX_LOCAL" = some 5 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_AMDGPU_STREAMOUT_REGISTER" = some 128 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_15" = some 23 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_SPIRV_INPUT" = some 7 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_WASM_EXTERNREF" = some 10 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_WASM_FUNCREF" = some 20 ∧
    zigLlvmAddrspaceConst "ZIGLLVM_ADDRSPACE_UNKNOWN" = none ∧
    (zigLlvmAddrspaceConstants.map (fun p => p.2)).all (fun n => decide (n > 0)) = false ∧
    (zigLlvmAddrspaceConstants.filter (fun p => p.2 == 0)).length = 5 := by
  repeat' apply And.intro
  all_goals decide

structure ZigLlvmBuilderM where
  moduleName : Str
  lines : List Str
  types : List Str
  constants : List Str
  globals : List Str
  functions : List Str
  metadata : List Str
  strings : List Str
  nextValue : Nat
  deriving DecidableEq, Repr

def zigLlvmInit (moduleName : Str) : ZigLlvmBuilderM :=
  { moduleName := moduleName, lines := [], types := [], constants := [],
    globals := [], functions := [], metadata := [], strings := [],
    nextValue := 0 }

def zigLlvmClearAndFree (builder : ZigLlvmBuilderM) : ZigLlvmBuilderM :=
  zigLlvmInit builder.moduleName

def zigLlvmLBrace : Str := S "{"
def zigLlvmRBrace : Str := S "}"
def zigLlvmNL : Str := S "\n"

def zigLlvmJoinComma : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ S ", " ++ zigLlvmJoinComma xs

def zigLlvmSpaceJoin : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ S " " ++ zigLlvmSpaceJoin xs

def zigLlvmFirst (operands : List Str) (defaultValue : Str) : Str :=
  match operands with
  | [] => defaultValue
  | x :: _ => x

def zigLlvmRest (operands : List Str) : Str :=
  match operands with
  | [] => S "i8 0"
  | [_] => S "i8 0"
  | _ :: rest => zigLlvmSpaceJoin rest

def zigLlvmPrintSection (items : List Str) : Str :=
  items.foldl (fun acc s => acc ++ s ++ zigLlvmNL) []

def zigLlvmHeader (moduleName : Str) : Str :=
  S "; ModuleID = '" ++ moduleName ++ S "'\n"

def zigLlvmPrint (builder : ZigLlvmBuilderM) : Str :=
  zigLlvmHeader builder.moduleName ++
  zigLlvmPrintSection builder.types ++
  zigLlvmPrintSection builder.globals ++
  zigLlvmPrintSection builder.functions ++
  zigLlvmPrintSection builder.metadata ++
  zigLlvmPrintSection builder.lines

def zigLlvmFmt (builder : ZigLlvmBuilderM) (_ignored : Str := []) : Str :=
  zigLlvmPrint builder
def zigLlvmEql (a b : ZigLlvmBuilderM) : Bool :=
  decide (zigLlvmPrint a = zigLlvmPrint b)

def zigLlvmAppendLine (builder : ZigLlvmBuilderM) (text : Str) :
    ZigLlvmBuilderM :=
  { builder with lines := builder.lines ++ [text] }

def zigLlvmInstruction (builder : ZigLlvmBuilderM) (opcode : Str)
    (operands : List Str) : ZigLlvmBuilderM × Str :=
  let id := builder.nextValue
  let result := S "%" ++ decNat id
  let line := S "  " ++ result ++ S " = " ++ opcode ++ S " " ++
    zigLlvmJoinComma operands
  ({ builder with lines := builder.lines ++ [line], nextValue := id + 1 },
    result)

def zigLlvmTestBuilder : ZigLlvmBuilderM :=
  { moduleName := S "m", lines := [S "l"], types := [S "t"],
    constants := [S "c"], globals := [S "g"], functions := [S "f"],
    metadata := [S "m0"], strings := [S "s"], nextValue := 7 }

theorem zigLlvmBuilderPrint_spec :
    (zigLlvmInit (S "m")).moduleName = S "m" ∧
    (zigLlvmInit (S "m")).lines = [] ∧
    (zigLlvmInit (S "m")).types = [] ∧
    (zigLlvmInit (S "m")).constants = [] ∧
    (zigLlvmInit (S "m")).globals = [] ∧
    (zigLlvmInit (S "m")).functions = [] ∧
    (zigLlvmInit (S "m")).metadata = [] ∧
    (zigLlvmInit (S "m")).strings = [] ∧
    (zigLlvmInit (S "m")).nextValue = 0 ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).moduleName = S "m" ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).lines = [] ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).types = [] ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).constants = [] ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).globals = [] ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).functions = [] ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).metadata = [] ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).strings = [] ∧
    (zigLlvmClearAndFree zigLlvmTestBuilder).nextValue = 0 ∧
    zigLlvmLBrace = S "{" ∧ zigLlvmRBrace = S "}" ∧
    zigLlvmHeader (S "m") = S "; ModuleID = 'm'\n" ∧
    zigLlvmPrint (zigLlvmInit (S "m")) = S "; ModuleID = 'm'\n" ∧
    zigLlvmPrint zigLlvmTestBuilder =
      S "; ModuleID = 'm'\nt\ng\nf\nm0\nl\n" ∧
    zigLlvmFmt zigLlvmTestBuilder = zigLlvmPrint zigLlvmTestBuilder ∧
    zigLlvmEql zigLlvmTestBuilder zigLlvmTestBuilder = true ∧
    zigLlvmEql zigLlvmTestBuilder (zigLlvmInit (S "m")) = false ∧
    (zigLlvmAppendLine (zigLlvmInit (S "m")) (S "x")).lines = [S "x"] ∧
    zigLlvmJoinComma [] = [] ∧
    zigLlvmJoinComma [S "a"] = S "a" ∧
    zigLlvmJoinComma [S "a", S "b"] = S "a, b" ∧
    zigLlvmJoinComma [S "a", S "b", S "c"] = S "a, b, c" ∧
    zigLlvmFirst [] (S "d") = S "d" ∧
    zigLlvmFirst [S "x", S "y"] (S "d") = S "x" ∧
    zigLlvmRest [] = S "i8 0" ∧
    zigLlvmRest [S "x"] = S "i8 0" ∧
    zigLlvmRest [S "x", S "y"] = S "y" ∧
    zigLlvmRest [S "x", S "y", S "z"] = S "y z" ∧
    (∀ a b, zigLlvmEql a b = true ↔ zigLlvmPrint a = zigLlvmPrint b) := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide
    | (intro a b
       unfold zigLlvmEql
       exact decide_eq_true_iff)

def zigLlvmAfterFirst : ZigLlvmBuilderM :=
  (zigLlvmInstruction (zigLlvmInit (S "m")) (S "add")
    [S "i32 1", S "i32 2"]).1

theorem zigLlvmInstruction_spec :
    (zigLlvmInstruction (zigLlvmInit (S "m")) (S "add")
      [S "i32 1", S "i32 2"]).2 = S "%0" ∧
    zigLlvmAfterFirst.nextValue = 1 ∧
    zigLlvmAfterFirst.lines = [S "  %0 = add i32 1, i32 2"] ∧
    zigLlvmAfterFirst.moduleName = S "m" ∧
    zigLlvmAfterFirst.types = [] ∧
    (zigLlvmInstruction zigLlvmAfterFirst (S "ret") [S "void"]).2 = S "%1" ∧
    (zigLlvmInstruction zigLlvmAfterFirst (S "ret") [S "void"]).1.nextValue = 2 ∧
    (zigLlvmInstruction zigLlvmAfterFirst (S "ret") [S "void"]).1.lines =
      [S "  %0 = add i32 1, i32 2", S "  %1 = ret void"] ∧
    (zigLlvmInstruction (zigLlvmInit (S "m")) (S "nop") []).2 = S "%0" ∧
    (zigLlvmInstruction zigLlvmTestBuilder (S "op") []).2 = S "%7" ∧
    (zigLlvmInstruction zigLlvmTestBuilder (S "op") []).1.nextValue = 8 ∧
    (∀ b op operands,
      (zigLlvmInstruction b op operands).2 = S "%" ++ decNat b.nextValue) ∧
    (∀ b op operands,
      (zigLlvmInstruction b op operands).1.nextValue = b.nextValue + 1) ∧
    (∀ b op operands,
      (zigLlvmInstruction b op operands).1.moduleName = b.moduleName) := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide
    | (intro b op operands; rfl)

def zigLlvmTypeOp (kind : Str) (operands : List Str) : Str :=
  if kind = S "intType" then
    (match operands with | [] => S "i32" | x :: _ => S "i" ++ x)
  else if kind = S "voidType" then S "void"
  else if kind = S "floatType" then S "float"
  else if kind = S "doubleType" then S "double"
  else if kind = S "halfType" then S "half"
  else if kind = S "bfloatType" then S "bfloat"
  else if kind = S "fp128Type" then S "fp128"
  else if kind = S "x86_fp80Type" then S "x86_fp80"
  else if kind = S "ppc_fp128Type" then S "ppc_fp128"
  else if kind = S "ptrType" then S "ptr"
  else if kind = S "opaqueType" then S "opaque"
  else if kind = S "arrayType" then
    (match operands with
     | a :: b :: _ => S "[" ++ a ++ S " x " ++ b ++ S "]"
     | _ => S "[0 x i8]")
  else if kind = S "vectorType" then
    (match operands with
     | a :: b :: _ => S "<" ++ a ++ S " x " ++ b ++ S ">"
     | _ => S "<2 x i32>")
  else if kind = S "structType" then
    S "{" ++ S " " ++ zigLlvmJoinComma operands ++ S " " ++ S "}"
  else if kind = S "fnType" then
    (match operands with
     | r :: rest => r ++ S " (" ++ zigLlvmJoinComma rest ++ S ")"
     | [] => S "void ()")
  else if kind = S "namedTypeSetBody" then S "named type"
  else zigLlvmJoinComma operands

theorem zigLlvmTypeOp_spec :
    zigLlvmTypeOp (S "intType") [] = S "i32" ∧
    zigLlvmTypeOp (S "intType") [S "64"] = S "i64" ∧
    zigLlvmTypeOp (S "intType") [S "1", S "2"] = S "i1" ∧
    zigLlvmTypeOp (S "voidType") [] = S "void" ∧
    zigLlvmTypeOp (S "floatType") [] = S "float" ∧
    zigLlvmTypeOp (S "doubleType") [] = S "double" ∧
    zigLlvmTypeOp (S "halfType") [] = S "half" ∧
    zigLlvmTypeOp (S "bfloatType") [] = S "bfloat" ∧
    zigLlvmTypeOp (S "fp128Type") [] = S "fp128" ∧
    zigLlvmTypeOp (S "x86_fp80Type") [] = S "x86_fp80" ∧
    zigLlvmTypeOp (S "ppc_fp128Type") [] = S "ppc_fp128" ∧
    zigLlvmTypeOp (S "ptrType") [] = S "ptr" ∧
    zigLlvmTypeOp (S "opaqueType") [] = S "opaque" ∧
    zigLlvmTypeOp (S "arrayType") [] = S "[0 x i8]" ∧
    zigLlvmTypeOp (S "arrayType") [S "4"] = S "[0 x i8]" ∧
    zigLlvmTypeOp (S "arrayType") [S "4", S "i8"] = S "[4 x i8]" ∧
    zigLlvmTypeOp (S "vectorType") [] = S "<2 x i32>" ∧
    zigLlvmTypeOp (S "vectorType") [S "4", S "i32"] = S "<4 x i32>" ∧
    zigLlvmTypeOp (S "structType") [S "i32", S "i8"] = S "{ i32, i8 }" ∧
    zigLlvmTypeOp (S "structType") [] = S "{  }" ∧
    zigLlvmTypeOp (S "fnType") [] = S "void ()" ∧
    zigLlvmTypeOp (S "fnType") [S "void"] = S "void ()" ∧
    zigLlvmTypeOp (S "fnType") [S "i32"] = S "i32 ()" ∧
    zigLlvmTypeOp (S "fnType") [S "i32", S "i8", S "i16"] =
      S "i32 (i8, i16)" ∧
    zigLlvmTypeOp (S "namedTypeSetBody") [] = S "named type" ∧
    zigLlvmTypeOp (S "unknownType") [S "a", S "b"] = S "a, b" ∧
    zigLlvmTypeOp (S "unknownType") [] = [] := by
  repeat' apply And.intro
  all_goals decide

def zigLlvmConstOp (kind : Str) (operands : List Str) : Str :=
  if kind = S "nullConst" then S "null"
  else if kind = S "undefConst" then S "undef"
  else if kind = S "poisonConst" then S "poison"
  else if kind = S "noneConst" then S "none"
  else if kind = S "zeroInitConst" then S "zeroinitializer"
  else if kind = S "nanConst" then S "0x7FF8000000000000"
  else if kind = S "intConst" then zigLlvmJoinComma operands
  else if kind = S "floatConst" ∨ kind = S "doubleConst" ∨
      kind = S "halfConst" ∨ kind = S "bfloatConst" ∨ kind = S "fp128Const" ∨
      kind = S "x86_fp80Const" ∨ kind = S "ppc_fp128Const" then
    zigLlvmJoinComma operands
  else if kind = S "stringConst" then
    (match operands with
     | [] => S "c\"\""
     | x :: _ => S "c\"" ++ x ++ S "\"")
  else if kind = S "arrayConst" then S "[" ++ zigLlvmJoinComma operands ++ S "]"
  else if kind = S "structConst" then
    S "{" ++ zigLlvmJoinComma operands ++ S "}"
  else if kind = S "vectorConst" then S "<" ++ zigLlvmJoinComma operands ++ S ">"
  else if kind = S "splatConst" then
    S "splat (" ++ zigLlvmJoinComma operands ++ S ")"
  else if kind = S "binConst" then
    S "binary(" ++ zigLlvmJoinComma operands ++ S ")"
  else if kind = S "castConst" then
    S "cast(" ++ zigLlvmJoinComma operands ++ S ")"
  else if kind = S "gepConst" then
    S "getelementptr (" ++ zigLlvmJoinComma operands ++ S ")"
  else if kind = S "convConst" then
    S "conv(" ++ zigLlvmJoinComma operands ++ S ")"
  else if kind = S "asmConst" then
    S "asm (" ++ zigLlvmJoinComma operands ++ S ")"
  else if kind = S "blockAddrConst" then
    S "blockaddress(" ++ zigLlvmJoinComma operands ++ S ")"
  else if kind = S "bigIntConst" then zigLlvmJoinComma operands
  else if kind = S "dsoLocalEquivalentConst" then
    S "dso_local_equivalent " ++ zigLlvmJoinComma operands
  else if kind = S "noCfiConst" then S "no_cfi " ++ zigLlvmJoinComma operands
  else zigLlvmJoinComma operands

theorem zigLlvmConstOp_spec :
    zigLlvmConstOp (S "nullConst") [] = S "null" ∧
    zigLlvmConstOp (S "undefConst") [] = S "undef" ∧
    zigLlvmConstOp (S "poisonConst") [] = S "poison" ∧
    zigLlvmConstOp (S "noneConst") [] = S "none" ∧
    zigLlvmConstOp (S "zeroInitConst") [] = S "zeroinitializer" ∧
    zigLlvmConstOp (S "nanConst") [] = S "0x7FF8000000000000" ∧
    zigLlvmConstOp (S "intConst") [S "i32", S "7"] = S "i32, 7" ∧
    zigLlvmConstOp (S "floatConst") [S "1.0"] = S "1.0" ∧
    zigLlvmConstOp (S "doubleConst") [S "2.0"] = S "2.0" ∧
    zigLlvmConstOp (S "halfConst") [S "3.0"] = S "3.0" ∧
    zigLlvmConstOp (S "bfloatConst") [S "4.0"] = S "4.0" ∧
    zigLlvmConstOp (S "fp128Const") [S "5.0"] = S "5.0" ∧
    zigLlvmConstOp (S "x86_fp80Const") [S "6.0"] = S "6.0" ∧
    zigLlvmConstOp (S "ppc_fp128Const") [S "7.0"] = S "7.0" ∧
    zigLlvmConstOp (S "stringConst") [] = S "c\"\"" ∧
    zigLlvmConstOp (S "stringConst") [S "hi"] = S "c\"hi\"" ∧
    zigLlvmConstOp (S "arrayConst") [S "i32 1", S "i32 2"] =
      S "[i32 1, i32 2]" ∧
    zigLlvmConstOp (S "structConst") [S "i32 1", S "i8 2"] =
      S "{i32 1, i8 2}" ∧
    zigLlvmConstOp (S "vectorConst") [S "i32 1"] = S "<i32 1>" ∧
    zigLlvmConstOp (S "splatConst") [S "i32 1"] = S "splat (i32 1)" ∧
    zigLlvmConstOp (S "binConst") [S "add", S "1", S "2"] =
      S "binary(add, 1, 2)" ∧
    zigLlvmConstOp (S "castConst") [S "trunc", S "1"] = S "cast(trunc, 1)" ∧
    zigLlvmConstOp (S "gepConst") [S "p", S "0"] =
      S "getelementptr (p, 0)" ∧
    zigLlvmConstOp (S "convConst") [S "x"] = S "conv(x)" ∧
    zigLlvmConstOp (S "asmConst") [S "nop"] = S "asm (nop)" ∧
    zigLlvmConstOp (S "blockAddrConst") [S "f", S "b"] =
      S "blockaddress(f, b)" ∧
    zigLlvmConstOp (S "bigIntConst") [S "42"] = S "42" ∧
    zigLlvmConstOp (S "dsoLocalEquivalentConst") [S "@f"] =
      S "dso_local_equivalent @f" ∧
    zigLlvmConstOp (S "noCfiConst") [S "@f"] = S "no_cfi @f" ∧
    zigLlvmConstOp (S "otherConst") [S "a", S "b"] = S "a, b" ∧
    zigLlvmConstOp (S "otherConst") [] = [] := by
  repeat' apply And.intro
  all_goals decide

def zigLlvmFindIndex (target : Str) : List Str → Nat → Option Nat
  | [], _ => none
  | x :: xs, i =>
      if x = target then some i else zigLlvmFindIndex target xs (i + 1)

def zigLlvmTestStateBuilder : ZigLlvmBuilderM :=
  { moduleName := S "m", lines := [S "l"], types := [], constants := [],
    globals := [S "g"], functions := [S "f"], metadata := [S "md"],
    strings := [S "a", S "b"], nextValue := 4 }

def zigLlvmAddNamed (builder : ZigLlvmBuilderM) (listKind : Str)
    (_name : Str) (decl : Str) : ZigLlvmBuilderM × Str :=
  let index := builder.globals.length + builder.functions.length
  let builder' :=
    if listKind = S "global" then { builder with globals := builder.globals ++ [decl] }
    else if listKind = S "function" then { builder with functions := builder.functions ++ [decl] }
    else if listKind = S "variable" then { builder with globals := builder.globals ++ [decl] }
    else if listKind = S "alias" then { builder with globals := builder.globals ++ [decl] }
    else { builder with lines := builder.lines ++ [decl] }
  (builder', decNat index)

def zigLlvmMetadataOp (builder : ZigLlvmBuilderM) (kind : Str)
    (operands : List Str) : ZigLlvmBuilderM × Str :=
  let id := builder.metadata.length
  let text := S "!" ++ decNat id ++ S " = !" ++ kind ++ S "(" ++
    zigLlvmJoinComma operands ++ S ")"
  ({ builder with metadata := builder.metadata ++ [text] },
    S "!" ++ decNat id)

def zigLlvmStringIntern (builder : ZigLlvmBuilderM) (text : Str) :
    ZigLlvmBuilderM × Str :=
  match zigLlvmFindIndex text builder.strings 0 with
  | some i => (builder, S "@.str." ++ decNat i)
  | none =>
      ({ builder with strings := builder.strings ++ [text] },
        S "@.str." ++ decNat builder.strings.length)

theorem zigLlvmStateHelpers_spec :
    zigLlvmFindIndex (S "b") [S "a", S "b"] 0 = some 1 ∧
    zigLlvmFindIndex (S "a") [S "a", S "b"] 0 = some 0 ∧
    zigLlvmFindIndex (S "a") [S "b", S "a"] 3 = some 4 ∧
    zigLlvmFindIndex (S "x") [S "a", S "b"] 0 = none ∧
    zigLlvmFindIndex (S "x") [] 0 = none ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "global") (S "g") (S "d")).2 =
      S "2" ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "global") (S "g") (S "d")).1.globals =
      [S "g", S "d"] ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "global") (S "g") (S "d")).1.functions =
      [S "f"] ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "variable") (S "v") (S "d2")).1.globals =
      [S "g", S "d2"] ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "alias") (S "a") (S "d3")).1.globals =
      [S "g", S "d3"] ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "function") (S "f") (S "d4")).1.functions =
      [S "f", S "d4"] ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "function") (S "f") (S "d4")).1.globals =
      [S "g"] ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "line") (S "l") (S "d5")).1.lines =
      [S "l", S "d5"] ∧
    (zigLlvmAddNamed zigLlvmTestStateBuilder (S "line") (S "l") (S "d5")).2 =
      S "2" ∧
    (zigLlvmMetadataOp zigLlvmTestStateBuilder (S "str") [S "hi"]).2 =
      S "!1" ∧
    (zigLlvmMetadataOp zigLlvmTestStateBuilder (S "str") [S "hi"]).1.metadata =
      [S "md", S "!1 = !str(hi)"] ∧
    (zigLlvmMetadataOp (zigLlvmInit (S "m")) (S "tuple") [S "a", S "b"]).2 =
      S "!0" ∧
    (zigLlvmMetadataOp (zigLlvmInit (S "m")) (S "tuple") [S "a", S "b"]).1.metadata =
      [S "!0 = !tuple(a, b)"] ∧
    (zigLlvmMetadataOp (zigLlvmTestStateBuilder) (S "empty") []).1.metadata =
      [S "md", S "!1 = !empty()"] ∧
    (zigLlvmStringIntern zigLlvmTestStateBuilder (S "b")).2 = S "@.str.1" ∧
    (zigLlvmStringIntern zigLlvmTestStateBuilder (S "b")).1.strings =
      [S "a", S "b"] ∧
    (zigLlvmStringIntern zigLlvmTestStateBuilder (S "a")).2 = S "@.str.0" ∧
    (zigLlvmStringIntern zigLlvmTestStateBuilder (S "c")).2 = S "@.str.2" ∧
    (zigLlvmStringIntern zigLlvmTestStateBuilder (S "c")).1.strings =
      [S "a", S "b", S "c"] ∧
    (zigLlvmStringIntern
      (zigLlvmStringIntern zigLlvmTestStateBuilder (S "c")).1 (S "c")).2 =
      S "@.str.2" ∧
    (zigLlvmStringIntern
      (zigLlvmStringIntern zigLlvmTestStateBuilder (S "c")).1 (S "c")).1.strings =
      [S "a", S "b", S "c"] ∧
    (zigLlvmStringIntern (zigLlvmInit (S "m")) (S "x")).2 = S "@.str.0" ∧
    (zigLlvmStringIntern (zigLlvmInit (S "m")) (S "x")).1.strings = [S "x"] ∧
    (∀ b kind ops,
      (zigLlvmMetadataOp b kind ops).2 = S "!" ++ decNat b.metadata.length) ∧
    (∀ b listKind name decl,
      (zigLlvmAddNamed b listKind name decl).2 =
        decNat (b.globals.length + b.functions.length)) := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide
    | (intro b kind ops; rfl)
    | (intro b listKind name decl; rfl)

def zigLlvmTypeNames : List Str :=
  List.map S ["intType", "floatType", "doubleType", "halfType", "bfloatType",
    "fp128Type", "x86_fp80Type", "ppc_fp128Type", "voidType", "ptrType",
    "opaqueType", "arrayType", "vectorType", "structType", "fnType",
    "namedTypeSetBody"]

def zigLlvmConstNames : List Str :=
  List.map S ["intConst", "floatConst", "doubleConst", "halfConst",
    "bfloatConst", "fp128Const", "x86_fp80Const", "ppc_fp128Const",
    "nullConst", "undefConst", "poisonConst", "noneConst", "zeroInitConst",
    "nanConst", "stringConst", "arrayConst", "structConst", "vectorConst",
    "splatConst", "binConst", "castConst", "gepConst", "convConst",
    "asmConst", "blockAddrConst", "bigIntConst", "dsoLocalEquivalentConst",
    "noCfiConst"]

def zigLlvmIsTypeName (name : Str) : Bool := decide (name ∈ zigLlvmTypeNames)
def zigLlvmIsConstName (name : Str) : Bool := decide (name ∈ zigLlvmConstNames)

def zigLlvmIsValueName (name : Str) : Bool :=
  decide (5 ≤ name.length ∧ name.drop (name.length - 5) = S "Value")

def zigLlvmValueConstName (name : Str) : Str :=
  if zigLlvmIsValueName name then
    name.take (name.length - 5) ++ S "Const"
  else name

def zigLlvmExpectedLen (name : Str) : Option Nat :=
  if name = S "expected_args_len" then some 16
  else if name = S "expected_attrs_len" then some 16
  else if name = S "expected_fields_len" then some 32
  else if name = S "expected_gep_indices_len" then some 8
  else if name = S "expected_cases_len" then some 8
  else if name = S "expected_incoming_len" then some 8
  else none

def zigLlvmIntrinsicName (operands : List Str) : Str :=
  S "@llvm." ++ zigLlvmFirst operands (S "unknown")

def zigLlvmGetDefault (operands : List Str) : Str :=
  zigLlvmFirst operands (S "0")

def zigLlvmAddGlobalDecl (operands : List Str) : Str :=
  S "@" ++ zigLlvmFirst operands (S "g") ++ S " = global " ++
    zigLlvmRest operands

def zigLlvmAddFunctionDecl (operands : List Str) : Str :=
  S "define " ++ zigLlvmRest operands ++ S " @" ++
    zigLlvmFirst operands (S "f") ++ S "() " ++ S "{" ++ S " ret void" ++
    S " " ++ S "}"

def zigLlvmAddVariableDecl (operands : List Str) : Str :=
  S "@" ++ zigLlvmFirst operands (S "v") ++ S " = global " ++
    zigLlvmRest operands

def zigLlvmAddAliasDecl (operands : List Str) : Str :=
  S "@" ++ zigLlvmFirst operands (S "a") ++ S " = alias " ++
    zigLlvmRest operands

def zigLlvmNumConstants (builder : ZigLlvmBuilderM) : Str :=
  decNat builder.constants.length
def zigLlvmNumGlobals (builder : ZigLlvmBuilderM) : Str :=
  decNat builder.globals.length

def zigLlvmTypeMethodOp (op : Str) (operands : List Str) : Str :=
  let text := zigLlvmJoinComma operands
  if op = S "isInteger" then S "true"
  else if op = S "isFloatingPoint" then S "false"
  else if op = S "isPointer" then S "false"
  else if op = S "isStruct" then S "false"
  else if op = S "isVector" then S "false"
  else if op = S "isFunction" then S "false"
  else if op = S "isAggregate" then S "false"
  else if op = S "fmt" then text
  else text

def zigLlvmValueOp (op : Str) (operands : List Str) : Str :=
  if op = S "unwrap" then zigLlvmFirst operands []
  else zigLlvmJoinComma operands

theorem zigLlvmCallHelpers_spec :
    zigLlvmTypeNames.length = 16 ∧
    zigLlvmTypeNames.Nodup ∧
    zigLlvmConstNames.length = 28 ∧
    zigLlvmConstNames.Nodup ∧
    zigLlvmIsTypeName (S "intType") = true ∧
    zigLlvmIsTypeName (S "namedTypeSetBody") = true ∧
    zigLlvmIsTypeName (S "nullConst") = false ∧
    zigLlvmIsConstName (S "nullConst") = true ∧
    zigLlvmIsConstName (S "noCfiConst") = true ∧
    zigLlvmIsConstName (S "intType") = false ∧
    zigLlvmIsValueName (S "nullValue") = true ∧
    zigLlvmIsValueName (S "zeroInitValue") = true ∧
    zigLlvmIsValueName (S "Value") = true ∧
    zigLlvmIsValueName (S "add") = false ∧
    zigLlvmValueConstName (S "nullValue") = S "nullConst" ∧
    zigLlvmValueConstName (S "zeroInitValue") = S "zeroInitConst" ∧
    zigLlvmValueConstName (S "Value") = S "Const" ∧
    zigLlvmValueConstName (S "add") = S "add" ∧
    zigLlvmExpectedLen (S "expected_args_len") = some 16 ∧
    zigLlvmExpectedLen (S "expected_attrs_len") = some 16 ∧
    zigLlvmExpectedLen (S "expected_fields_len") = some 32 ∧
    zigLlvmExpectedLen (S "expected_gep_indices_len") = some 8 ∧
    zigLlvmExpectedLen (S "expected_cases_len") = some 8 ∧
    zigLlvmExpectedLen (S "expected_incoming_len") = some 8 ∧
    zigLlvmExpectedLen (S "unknown_len") = none ∧
    zigLlvmIntrinsicName [] = S "@llvm.unknown" ∧
    zigLlvmIntrinsicName [S "memcpy"] = S "@llvm.memcpy" ∧
    zigLlvmIntrinsicName [S "a", S "b"] = S "@llvm.a" ∧
    zigLlvmGetDefault [] = S "0" ∧
    zigLlvmGetDefault [S "7"] = S "7" ∧
    zigLlvmGetDefault [S "7", S "8"] = S "7" ∧
    zigLlvmAddGlobalDecl [] = S "@g = global i8 0" ∧
    zigLlvmAddGlobalDecl [S "foo", S "i32", S "1"] = S "@foo = global i32 1" ∧
    zigLlvmAddFunctionDecl [] = S "define i8 0 @f() { ret void }" ∧
    zigLlvmAddFunctionDecl [S "foo", S "i32", S "1"] =
      S "define i32 1 @foo() { ret void }" ∧
    zigLlvmAddVariableDecl [] = S "@v = global i8 0" ∧
    zigLlvmAddVariableDecl [S "bar", S "i64", S "3"] = S "@bar = global i64 3" ∧
    zigLlvmAddAliasDecl [] = S "@a = alias i8 0" ∧
    zigLlvmAddAliasDecl [S "al", S "i32 1"] = S "@al = alias i32 1" ∧
    zigLlvmNumConstants zigLlvmTestStateBuilder = S "0" ∧
    zigLlvmNumGlobals zigLlvmTestStateBuilder = S "1" ∧
    zigLlvmNumConstants zigLlvmTestBuilder = S "1" ∧
    zigLlvmNumGlobals zigLlvmTestBuilder = S "1" ∧
    zigLlvmTypeMethodOp (S "isInteger") [] = S "true" ∧
    zigLlvmTypeMethodOp (S "isInteger") [S "x"] = S "true" ∧
    zigLlvmTypeMethodOp (S "isFloatingPoint") [] = S "false" ∧
    zigLlvmTypeMethodOp (S "isPointer") [] = S "false" ∧
    zigLlvmTypeMethodOp (S "isStruct") [] = S "false" ∧
    zigLlvmTypeMethodOp (S "isVector") [] = S "false" ∧
    zigLlvmTypeMethodOp (S "isFunction") [] = S "false" ∧
    zigLlvmTypeMethodOp (S "isAggregate") [] = S "false" ∧
    zigLlvmTypeMethodOp (S "fmt") [S "i32", S "i8"] = S "i32, i8" ∧
    zigLlvmTypeMethodOp (S "other") [S "a", S "b"] = S "a, b" ∧
    zigLlvmValueOp (S "unwrap") [] = [] ∧
    zigLlvmValueOp (S "unwrap") [S "v", S "w"] = S "v" ∧
    zigLlvmValueOp (S "other") [S "v", S "w"] = S "v, w" := by
  repeat' apply And.intro
  all_goals decide

/-! =========================================================================
   ziglinuxapi — syscall/SQE/BPF wrapper tables, SQE store, TLS/errors
   ========================================================================= -/

def zigLinuxApiSyscallPairs : List (String × Nat) := [
  ("ziglinuxapi_bpf", 321), ("ziglinuxapi_accept", 43),
  ("ziglinuxapi_accept4", 364), ("ziglinuxapi_acct", 51),
  ("ziglinuxapi_bind", 361), ("ziglinuxapi_brk", 45),
  ("ziglinuxapi_cachestat", 451), ("ziglinuxapi_capget", 184),
  ("ziglinuxapi_capset", 185), ("ziglinuxapi_chroot", 61),
  ("ziglinuxapi_clock_settime", 264), ("ziglinuxapi_clone", 120),
  ("ziglinuxapi_clone2", 120), ("ziglinuxapi_clone5", 120),
  ("ziglinuxapi_close_range", 436), ("ziglinuxapi_connect", 362),
  ("ziglinuxapi_copy_file_range", 377), ("ziglinuxapi_create", 8),
  ("ziglinuxapi_dup", 41), ("ziglinuxapi_dup2", 63),
  ("ziglinuxapi_dup3", 330), ("ziglinuxapi_epoll_create", 254),
  ("ziglinuxapi_epoll_create1", 329), ("ziglinuxapi_epoll_ctl", 255),
  ("ziglinuxapi_epoll_pwait", 319), ("ziglinuxapi_epoll_wait", 256),
  ("ziglinuxapi_eventfd", 323), ("ziglinuxapi_execve", 11),
  ("ziglinuxapi_execveat", 358), ("ziglinuxapi_fadvise", 272),
  ("ziglinuxapi_fallocate", 324), ("ziglinuxapi_fchdir", 133),
  ("ziglinuxapi_fchmod", 94), ("ziglinuxapi_fchown", 95),
  ("ziglinuxapi_fcntl", 55), ("ziglinuxapi_fgetxattr", 231),
  ("ziglinuxapi_flistxattr", 234), ("ziglinuxapi_flock", 143),
  ("ziglinuxapi_fork", 2), ("ziglinuxapi_fremovexattr", 237),
  ("ziglinuxapi_fsconfig", 431), ("ziglinuxapi_fsetxattr", 228),
  ("ziglinuxapi_fsmount", 432), ("ziglinuxapi_fsopen", 430),
  ("ziglinuxapi_fspick", 433), ("ziglinuxapi_ftruncate", 93),
  ("ziglinuxapi_futex", 240), ("ziglinuxapi_futex2_requeue", 456),
  ("ziglinuxapi_futex2_wait", 455), ("ziglinuxapi_futex2_waitv", 449),
  ("ziglinuxapi_futex2_wake", 454), ("ziglinuxapi_futex_3arg", 202),
  ("ziglinuxapi_futex_4arg", 202), ("ziglinuxapi_futimens", 280),
  ("ziglinuxapi_getcpu", 318), ("ziglinuxapi_getdents", 141),
  ("ziglinuxapi_getdents64", 220), ("ziglinuxapi_getitimer", 105),
  ("ziglinuxapi_getpgid", 132), ("ziglinuxapi_getresgid", 171),
  ("ziglinuxapi_getresuid", 165), ("ziglinuxapi_getsid", 147),
  ("ziglinuxapi_getsockname", 367), ("ziglinuxapi_getxattr", 229),
  ("ziglinuxapi_inotify_add_watch", 292), ("ziglinuxapi_inotify_init1", 332),
  ("ziglinuxapi_inotify_rm_watch", 293), ("ziglinuxapi_ioctl", 54),
  ("ziglinuxapi_lgetxattr", 230), ("ziglinuxapi_listen", 363),
  ("ziglinuxapi_listxattr", 232), ("ziglinuxapi_llistxattr", 233),
  ("ziglinuxapi_llseek", 140), ("ziglinuxapi_lremovexattr", 236),
  ("ziglinuxapi_lseek", 19), ("ziglinuxapi_lsetxattr", 227),
  ("ziglinuxapi_map_shadow_stack", 453), ("ziglinuxapi_mknod", 14),
  ("ziglinuxapi_mknodat", 297), ("ziglinuxapi_mlock", 150),
  ("ziglinuxapi_mlock2", 376), ("ziglinuxapi_mlockall", 152),
  ("ziglinuxapi_mount", 21), ("ziglinuxapi_mount_setattr", 442),
  ("ziglinuxapi_move_mount", 429), ("ziglinuxapi_mseal", 462),
  ("ziglinuxapi_munlock", 151), ("ziglinuxapi_munlockall", 153),
  ("ziglinuxapi_open", 5), ("ziglinuxapi_pause", 29),
  ("ziglinuxapi_pidfd_getfd", 438), ("ziglinuxapi_pidfd_open", 434),
  ("ziglinuxapi_pidfd_send_signal", 424), ("ziglinuxapi_pipe", 42),
  ("ziglinuxapi_pipe2", 331), ("ziglinuxapi_pivot_root", 217),
  ("ziglinuxapi_preadv", 333), ("ziglinuxapi_preadv2", 378),
  ("ziglinuxapi_prlimit", 340), ("ziglinuxapi_process_vm_readv", 347),
  ("ziglinuxapi_process_vm_writev", 348), ("ziglinuxapi_pwritev", 334),
  ("ziglinuxapi_pwritev2", 379), ("ziglinuxapi_readv", 145),
  ("ziglinuxapi_recvfrom", 371), ("ziglinuxapi_recvmmsg", 337),
  ("ziglinuxapi_recvmsg", 372), ("ziglinuxapi_removexattr", 235),
  ("ziglinuxapi_sched_getattr", 352), ("ziglinuxapi_sched_getparam", 155),
  ("ziglinuxapi_sched_getscheduler", 157), ("ziglinuxapi_sched_rr_get_interval", 161),
  ("ziglinuxapi_sched_setaffinity", 241), ("ziglinuxapi_sched_setattr", 351),
  ("ziglinuxapi_sched_setparam", 154), ("ziglinuxapi_sched_setscheduler", 156),
  ("ziglinuxapi_seccomp", 354), ("ziglinuxapi_sendfile", 187),
  ("ziglinuxapi_sendmmsg", 345), ("ziglinuxapi_sendmsg", 370),
  ("ziglinuxapi_sendto", 369), ("ziglinuxapi_set_tid_address", 258),
  ("ziglinuxapi_setegid", 119), ("ziglinuxapi_seteuid", 117),
  ("ziglinuxapi_setgid", 46), ("ziglinuxapi_setgroups", 81),
  ("ziglinuxapi_setitimer", 104), ("ziglinuxapi_setns", 346),
  ("ziglinuxapi_setpgid", 57), ("ziglinuxapi_setregid", 71),
  ("ziglinuxapi_setresgid", 170), ("ziglinuxapi_setresuid", 164),
  ("ziglinuxapi_setreuid", 70), ("ziglinuxapi_setsid", 66),
  ("ziglinuxapi_settimeofday", 79), ("ziglinuxapi_setuid", 23),
  ("ziglinuxapi_setxattr", 226), ("ziglinuxapi_shutdown", 373),
  ("ziglinuxapi_socket", 359), ("ziglinuxapi_socketpair", 360),
  ("ziglinuxapi_statx", 383), ("ziglinuxapi_sysinfo", 116),
  ("ziglinuxapi_tcdrain", 54), ("ziglinuxapi_tee", 315),
  ("ziglinuxapi_tgkill", 270), ("ziglinuxapi_timerfd_create", 322),
  ("ziglinuxapi_timerfd_gettime", 326), ("ziglinuxapi_timerfd_settime", 325),
  ("ziglinuxapi_tkill", 238), ("ziglinuxapi_umount", 22),
  ("ziglinuxapi_umount2", 52), ("ziglinuxapi_unshare", 310),
  ("ziglinuxapi_utimensat", 320), ("ziglinuxapi_wait4", 114),
  ("ziglinuxapi_waitid", 284), ("ziglinuxapi_waitpid", 7),
  ("ziglinuxapi_writev", 146)
]

def zigLinuxApiSyscallNr (name : String) : Option Nat :=
  match zigLinuxApiSyscallPairs.find? (fun p => p.1 == name) with
  | some p => some p.2
  | none => none

theorem zigLinuxApiSyscallTable_spec :
    zigLinuxApiSyscallPairs.length = 157 ∧
    (zigLinuxApiSyscallPairs.map (fun p => p.1)).Nodup ∧
    zigLinuxApiSyscallPairs.all (fun p => decide (p.2 < 512)) = true ∧
    zigLinuxApiSyscallNr "ziglinuxapi_bpf" = some 321 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_accept" = some 43 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_accept4" = some 364 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_acct" = some 51 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_bind" = some 361 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_brk" = some 45 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_clone" = some 120 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_clone2" = some 120 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_clone5" = some 120 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_futex_3arg" = some 202 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_futex_4arg" = some 202 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_ioctl" = some 54 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_tcdrain" = some 54 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_wait4" = some 114 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_writev" = some 146 ∧
    zigLinuxApiSyscallNr "ziglinuxapi_unknown" = none := by
  repeat' apply And.intro
  all_goals decide

def zigLinuxApiSqePrepPairs : List (String × Nat) := [
  ("ziglinuxapi_sqe_prep_accept", 13), ("ziglinuxapi_sqe_prep_accept_direct", 14),
  ("ziglinuxapi_sqe_prep_bind", 15), ("ziglinuxapi_sqe_prep_cancel", 16),
  ("ziglinuxapi_sqe_prep_cancel_fd", 17), ("ziglinuxapi_sqe_prep_close", 19),
  ("ziglinuxapi_sqe_prep_close_direct", 20), ("ziglinuxapi_sqe_prep_cmd_sock", 21),
  ("ziglinuxapi_sqe_prep_connect", 22), ("ziglinuxapi_sqe_prep_epoll_ctl", 23),
  ("ziglinuxapi_sqe_prep_fallocate", 24), ("ziglinuxapi_sqe_prep_files_update", 25),
  ("ziglinuxapi_sqe_prep_files_update_alloc", 26), ("ziglinuxapi_sqe_prep_fsync", 27),
  ("ziglinuxapi_sqe_prep_link_timeout", 28), ("ziglinuxapi_sqe_prep_linkat", 29),
  ("ziglinuxapi_sqe_prep_listen", 30), ("ziglinuxapi_sqe_prep_mkdirat", 31),
  ("ziglinuxapi_sqe_prep_multishot_accept", 32), ("ziglinuxapi_sqe_prep_multishot_accept_direct", 33),
  ("ziglinuxapi_sqe_prep_nop", 34), ("ziglinuxapi_sqe_prep_openat", 35),
  ("ziglinuxapi_sqe_prep_openat_direct", 36), ("ziglinuxapi_sqe_prep_poll_add", 37),
  ("ziglinuxapi_sqe_prep_poll_remove", 38), ("ziglinuxapi_sqe_prep_poll_update", 39),
  ("ziglinuxapi_sqe_prep_provide_buffers", 40), ("ziglinuxapi_sqe_prep_read", 41),
  ("ziglinuxapi_sqe_prep_read_fixed", 42), ("ziglinuxapi_sqe_prep_readv", 43),
  ("ziglinuxapi_sqe_prep_recv", 44), ("ziglinuxapi_sqe_prep_recv_multishot", 45),
  ("ziglinuxapi_sqe_prep_recvmsg", 46), ("ziglinuxapi_sqe_prep_recvmsg_multishot", 47),
  ("ziglinuxapi_sqe_prep_remove_buffers", 48), ("ziglinuxapi_sqe_prep_renameat", 49),
  ("ziglinuxapi_sqe_prep_rw", 50), ("ziglinuxapi_sqe_prep_send", 51),
  ("ziglinuxapi_sqe_prep_send_zc", 52), ("ziglinuxapi_sqe_prep_send_zc_fixed", 53),
  ("ziglinuxapi_sqe_prep_sendmsg", 54), ("ziglinuxapi_sqe_prep_sendmsg_zc", 55),
  ("ziglinuxapi_sqe_prep_shutdown", 56), ("ziglinuxapi_sqe_prep_socket", 57),
  ("ziglinuxapi_sqe_prep_socket_direct", 58), ("ziglinuxapi_sqe_prep_socket_direct_alloc", 59),
  ("ziglinuxapi_sqe_prep_splice", 60), ("ziglinuxapi_sqe_prep_statx", 61),
  ("ziglinuxapi_sqe_prep_symlinkat", 62), ("ziglinuxapi_sqe_prep_timeout", 63),
  ("ziglinuxapi_sqe_prep_timeout_remove", 64), ("ziglinuxapi_sqe_prep_unlinkat", 65),
  ("ziglinuxapi_sqe_prep_waitid", 66), ("ziglinuxapi_sqe_prep_write", 67),
  ("ziglinuxapi_sqe_prep_write_fixed", 68), ("ziglinuxapi_sqe_prep_writev", 69)
]

def zigLinuxApiSqePrepOpcode (name : String) : Option Nat :=
  match zigLinuxApiSqePrepPairs.find? (fun p => p.1 == name) with
  | some p => some p.2
  | none => none

theorem zigLinuxApiSqePrepTable_spec :
    zigLinuxApiSqePrepPairs.length = 56 ∧
    (zigLinuxApiSqePrepPairs.map (fun p => p.1)).Nodup ∧
    (zigLinuxApiSqePrepPairs.map (fun p => p.2)).Nodup ∧
    zigLinuxApiSqePrepPairs.all
      (fun p => decide (13 ≤ p.2 ∧ p.2 ≤ 69)) = true ∧
    zigLinuxApiSqePrepPairs.all (fun p => decide (p.2 ≠ 18)) = true ∧
    (zigLinuxApiSqePrepPairs.filter (fun p => p.2 == 18)).length = 0 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_accept" = some 13 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_accept_direct" = some 14 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_close" = some 19 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_nop" = some 34 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_timeout" = some 63 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_write" = some 67 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_writev" = some 69 ∧
    zigLinuxApiSqePrepOpcode "ziglinuxapi_sqe_prep_unknown" = none := by
  repeat' apply And.intro
  all_goals decide

structure ZigLinuxRawCallM where
  nr : Nat
  a1 : Int
  a2 : Int
  a3 : Int
  a4 : Int
  a5 : Int
  a6 : Int
  deriving DecidableEq, Repr

def zigLinuxApiRawSyscallM (nr : Nat) (a1 a2 a3 a4 a5 a6 : Int) :
    ZigLinuxRawCallM :=
  { nr := nr, a1 := a1, a2 := a2, a3 := a3, a4 := a4, a5 := a5, a6 := a6 }

def zigLinuxApiBpfCall (cmd a1 a2 a3 a4 : Int) : ZigLinuxRawCallM :=
  zigLinuxApiRawSyscallM 321 cmd a1 a2 a3 a4 0

def zigLinuxApiBpfMapCreateCall (a1 a2 a3 a4 : Int) : ZigLinuxRawCallM :=
  zigLinuxApiBpfCall 0 a1 a2 a3 a4
def zigLinuxApiBpfMapLookupCall (a1 a2 a3 a4 : Int) : ZigLinuxRawCallM :=
  zigLinuxApiBpfCall 1 a1 a2 a3 a4
def zigLinuxApiBpfMapUpdateCall (a1 a2 a3 a4 : Int) : ZigLinuxRawCallM :=
  zigLinuxApiBpfCall 2 a1 a2 a3 a4
def zigLinuxApiBpfMapDeleteCall (a1 a2 a3 a4 : Int) : ZigLinuxRawCallM :=
  zigLinuxApiBpfCall 3 a1 a2 a3 a4
def zigLinuxApiBpfMapGetNextKeyCall (a1 a2 a3 a4 : Int) : ZigLinuxRawCallM :=
  zigLinuxApiBpfCall 4 a1 a2 a3 a4
def zigLinuxApiBpfProgLoadCall (a1 a2 a3 a4 : Int) : ZigLinuxRawCallM :=
  zigLinuxApiBpfCall 5 a1 a2 a3 a4

def zigLinuxApiBpfCommandTable : List (String × Int) :=
  [("ziglinuxapi_bpf_map_create", 0), ("ziglinuxapi_bpf_map_lookup_elem", 1),
   ("ziglinuxapi_bpf_map_update_elem", 2), ("ziglinuxapi_bpf_map_delete_elem", 3),
   ("ziglinuxapi_bpf_map_get_next_key", 4), ("ziglinuxapi_bpf_prog_load", 5)]

theorem zigLinuxApiBpf_spec :
    (zigLinuxApiBpfCall 7 1 2 3 4).nr = 321 ∧
    (zigLinuxApiBpfCall 7 1 2 3 4).a1 = 7 ∧
    (zigLinuxApiBpfCall 7 1 2 3 4).a2 = 1 ∧
    (zigLinuxApiBpfCall 7 1 2 3 4).a3 = 2 ∧
    (zigLinuxApiBpfCall 7 1 2 3 4).a4 = 3 ∧
    (zigLinuxApiBpfCall 7 1 2 3 4).a5 = 4 ∧
    (zigLinuxApiBpfCall 7 1 2 3 4).a6 = 0 ∧
    (zigLinuxApiBpfMapCreateCall 10 20 30 40).nr = 321 ∧
    (zigLinuxApiBpfMapCreateCall 10 20 30 40).a1 = 0 ∧
    (zigLinuxApiBpfMapCreateCall 10 20 30 40).a2 = 10 ∧
    (zigLinuxApiBpfMapCreateCall 10 20 30 40).a3 = 20 ∧
    (zigLinuxApiBpfMapCreateCall 10 20 30 40).a4 = 30 ∧
    (zigLinuxApiBpfMapCreateCall 10 20 30 40).a5 = 40 ∧
    (zigLinuxApiBpfMapCreateCall 10 20 30 40).a6 = 0 ∧
    (zigLinuxApiBpfMapLookupCall 1 2 3 4).a1 = 1 ∧
    (zigLinuxApiBpfMapUpdateCall 1 2 3 4).a1 = 2 ∧
    (zigLinuxApiBpfMapDeleteCall 1 2 3 4).a1 = 3 ∧
    (zigLinuxApiBpfMapGetNextKeyCall 1 2 3 4).a1 = 4 ∧
    (zigLinuxApiBpfProgLoadCall 1 2 3 4).a1 = 5 ∧
    (zigLinuxApiBpfProgLoadCall 1 2 3 4).nr = 321 ∧
    zigLinuxApiBpfCommandTable.length = 6 ∧
    (zigLinuxApiBpfCommandTable.map (fun p => p.2)) = [0, 1, 2, 3, 4, 5] ∧
    (zigLinuxApiBpfCommandTable.map (fun p => p.1)).Nodup := by
  repeat' apply And.intro
  all_goals decide

def zigLinuxStore64Aux (data : Bytes) (offset value : Nat) : Nat → Bytes
  | 0 => data
  | n + 1 => setAt (zigLinuxStore64Aux data offset value n) (offset + n)
      ((value >>> (8 * n)) &&& 255)

def zigLinuxApiSqeStore64 (data : Bytes) (offset value : Nat) : Bytes :=
  zigLinuxStore64Aux data offset value 8

theorem zigLinuxApiSqeStore64_spec :
    (∀ data offset value,
      (zigLinuxApiSqeStore64 data offset value).length = data.length) ∧
    (∀ data offset value k, k < 8 → offset + k < data.length →
      (zigLinuxApiSqeStore64 data offset value)[offset + k]? =
        some ((value >>> (8 * k)) &&& 255)) ∧
    zigLinuxApiSqeStore64 [0, 0, 0, 0, 0, 0, 0, 0] 2 287454020 =
      [0, 0, 68, 51, 34, 17, 0, 0] ∧
    (zigLinuxApiSqeStore64 [] 0 0).length = 0 := by
  have hlen : ∀ data offset value n,
      (zigLinuxStore64Aux data offset value n).length = data.length := by
    intro data offset value n
    induction n with
    | zero => rfl
    | succ n ih =>
        unfold zigLinuxStore64Aux
        rw [setAt_length, ih]
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro data offset value
    exact hlen data offset value 8
  · intro data offset value k hk hin
    have hbyte : ∀ n, k < n → offset + k < data.length →
        (zigLinuxStore64Aux data offset value n)[offset + k]? =
          some ((value >>> (8 * k)) &&& 255) := by
      intro n
      induction n with
      | zero =>
          intro hlt
          omega
      | succ n ih =>
          intro hklt hin'
          by_cases hkn : k = n
          · have hinN : offset + n < data.length := by
              rw [hkn] at hin'
              exact hin'
            rw [hkn]
            simp only [zigLinuxStore64Aux]
            rw [setAt_get?_self, hlen data offset value n, ite_eq_left hinN]
          · have hk' : k < n := by omega
            have hne : offset + n ≠ offset + k := by omega
            simp only [zigLinuxStore64Aux]
            rw [setAt_get?_ne _ _ _ _ hne]
            exact ih hk' hin'
    exact hbyte 8 hk hin
  · decide
  · decide

def zigLinuxApiErrnoM (fallback rc : Int) : Int :=
  if rc = -1 then fallback else 0
def zigLinuxApiTlsPrepareArea (size : Int) : Int :=
  if size < 0 then 0 else size
def zigLinuxApiTlsInitStatic : Int := 0
def zigLinuxApiTlsSetThreadPointer (value : Int) : Int := value

structure ZigLinuxErrorM where
  kind : String
  message : String
  deriving DecidableEq, Repr

def zigLinuxApiSysRiscvHwprobeError : ZigLinuxErrorM :=
  { kind := "unsupported",
    message := "Linux syscall unavailable on this architecture" }

theorem zigLinuxApiTlsUnsupported_spec :
    zigLinuxApiErrnoM 55 (-1) = 55 ∧
    zigLinuxApiErrnoM 55 0 = 0 ∧
    zigLinuxApiErrnoM 55 7 = 0 ∧
    (∀ fallback rc, rc = -1 → zigLinuxApiErrnoM fallback rc = fallback) ∧
    (∀ fallback rc, rc ≠ -1 → zigLinuxApiErrnoM fallback rc = 0) ∧
    zigLinuxApiTlsPrepareArea (-1) = 0 ∧
    zigLinuxApiTlsPrepareArea (-100) = 0 ∧
    zigLinuxApiTlsPrepareArea 0 = 0 ∧
    zigLinuxApiTlsPrepareArea 4096 = 4096 ∧
    (∀ size, size < 0 → zigLinuxApiTlsPrepareArea size = 0) ∧
    (∀ size, 0 ≤ size → zigLinuxApiTlsPrepareArea size = size) ∧
    zigLinuxApiTlsInitStatic = 0 ∧
    zigLinuxApiTlsSetThreadPointer 42 = 42 ∧
    (∀ value, zigLinuxApiTlsSetThreadPointer value = value) ∧
    zigLinuxApiSysRiscvHwprobeError.kind = "unsupported" ∧
    zigLinuxApiSysRiscvHwprobeError.message =
      "Linux syscall unavailable on this architecture" := by
  repeat' apply And.intro
  all_goals first
    | rfl
    | decide
    | (intro value; rfl)
    | (intro fallback rc h
       unfold zigLinuxApiErrnoM
       rw [ite_eq_left h])
    | (intro fallback rc h
       unfold zigLinuxApiErrnoM
       rw [ite_eq_right h])
    | (intro size h
       unfold zigLinuxApiTlsPrepareArea
       rw [ite_eq_left h])
    | (intro size h
       unfold zigLinuxApiTlsPrepareArea
       have hnot : ¬ size < 0 := by omega
       rw [ite_eq_right hnot])

def zigLinuxApiIouringEnterNames : List String := [
  "ziglinuxapi_io_uring_enter", "ziglinuxapi_iouring_buffergroup_deinit", "ziglinuxapi_iouring_buffergroup_get", "ziglinuxapi_iouring_buffergroup_get_by_id",
  "ziglinuxapi_iouring_buffergroup_init", "ziglinuxapi_iouring_buffergroup_put", "ziglinuxapi_iouring_buffergroup_recv", "ziglinuxapi_iouring_buffergroup_recv_multishot",
  "ziglinuxapi_iouring_completionqueue_deinit", "ziglinuxapi_iouring_completionqueue_init", "ziglinuxapi_iouring_submissionqueue_deinit", "ziglinuxapi_iouring_submissionqueue_init",
  "ziglinuxapi_iouring_accept", "ziglinuxapi_iouring_accept_direct", "ziglinuxapi_iouring_accept_multishot", "ziglinuxapi_iouring_accept_multishot_direct",
  "ziglinuxapi_iouring_bind", "ziglinuxapi_iouring_buf_ring_add", "ziglinuxapi_iouring_buf_ring_advance", "ziglinuxapi_iouring_buf_ring_init",
  "ziglinuxapi_iouring_buf_ring_mask", "ziglinuxapi_iouring_cancel", "ziglinuxapi_iouring_close", "ziglinuxapi_iouring_close_direct",
  "ziglinuxapi_iouring_cmd_sock", "ziglinuxapi_iouring_connect", "ziglinuxapi_iouring_copy_cqe", "ziglinuxapi_iouring_copy_cqes",
  "ziglinuxapi_iouring_cq_advance", "ziglinuxapi_iouring_cq_ready", "ziglinuxapi_iouring_cq_ring_needs_flush", "ziglinuxapi_iouring_cqe_seen",
  "ziglinuxapi_iouring_enter", "ziglinuxapi_iouring_epoll_ctl", "ziglinuxapi_iouring_fallocate", "ziglinuxapi_iouring_flush_sq",
  "ziglinuxapi_iouring_free_buf_ring", "ziglinuxapi_iouring_fsync", "ziglinuxapi_iouring_get_probe", "ziglinuxapi_iouring_get_sqe",
  "ziglinuxapi_iouring_getsockopt", "ziglinuxapi_iouring_init_params", "ziglinuxapi_iouring_link_timeout", "ziglinuxapi_iouring_linkat",
  "ziglinuxapi_iouring_listen", "ziglinuxapi_iouring_mkdirat", "ziglinuxapi_iouring_nop", "ziglinuxapi_iouring_openat",
  "ziglinuxapi_iouring_openat_direct", "ziglinuxapi_iouring_poll_add", "ziglinuxapi_iouring_poll_remove", "ziglinuxapi_iouring_poll_update",
  "ziglinuxapi_iouring_provide_buffers", "ziglinuxapi_iouring_read", "ziglinuxapi_iouring_read_fixed", "ziglinuxapi_iouring_recv",
  "ziglinuxapi_iouring_recvmsg", "ziglinuxapi_iouring_remove_buffers", "ziglinuxapi_iouring_renameat", "ziglinuxapi_iouring_send",
  "ziglinuxapi_iouring_send_zc", "ziglinuxapi_iouring_send_zc_fixed", "ziglinuxapi_iouring_sendmsg", "ziglinuxapi_iouring_sendmsg_zc",
  "ziglinuxapi_iouring_setsockopt", "ziglinuxapi_iouring_setup_buf_ring", "ziglinuxapi_iouring_shutdown", "ziglinuxapi_iouring_socket",
  "ziglinuxapi_iouring_socket_direct", "ziglinuxapi_iouring_socket_direct_alloc", "ziglinuxapi_iouring_splice", "ziglinuxapi_iouring_sq_ready",
  "ziglinuxapi_iouring_sq_ring_needs_enter", "ziglinuxapi_iouring_statx", "ziglinuxapi_iouring_submit", "ziglinuxapi_iouring_submit_and_wait",
  "ziglinuxapi_iouring_symlinkat", "ziglinuxapi_iouring_timeout", "ziglinuxapi_iouring_timeout_remove", "ziglinuxapi_iouring_unlinkat",
  "ziglinuxapi_iouring_waitid", "ziglinuxapi_iouring_write", "ziglinuxapi_iouring_write_fixed", "ziglinuxapi_iouring_writev"
]

def zigLinuxApiIouringRegisterNames : List String := [
  "ziglinuxapi_io_uring_register", "ziglinuxapi_iouring_register_buffers", "ziglinuxapi_iouring_register_eventfd", "ziglinuxapi_iouring_register_eventfd_async",
  "ziglinuxapi_iouring_register_file_alloc_range", "ziglinuxapi_iouring_register_files", "ziglinuxapi_iouring_register_files_sparse", "ziglinuxapi_iouring_register_files_update",
  "ziglinuxapi_iouring_register_napi", "ziglinuxapi_iouring_unregister_buffers", "ziglinuxapi_iouring_unregister_eventfd", "ziglinuxapi_iouring_unregister_files",
  "ziglinuxapi_iouring_unregister_napi"
]

def zigLinuxApiIouringSetupNames : List String :=
  ["ziglinuxapi_io_uring_setup", "ziglinuxapi_iouring_init"]

def zigLinuxApiIouringCloseNames : List String :=
  ["ziglinuxapi_iouring_deinit"]

def zigLinuxApiBpfWrapperNames : List String :=
  ["ziglinuxapi_bpf_map_create", "ziglinuxapi_bpf_map_lookup_elem",
   "ziglinuxapi_bpf_map_update_elem", "ziglinuxapi_bpf_map_delete_elem",
   "ziglinuxapi_bpf_map_get_next_key", "ziglinuxapi_bpf_prog_load"]

def zigLinuxApiWrapperGroupNames : List String :=
  zigLinuxApiIouringEnterNames ++ zigLinuxApiIouringRegisterNames ++
  zigLinuxApiIouringSetupNames ++ zigLinuxApiIouringCloseNames

set_option maxHeartbeats 2000000 in
theorem zigLinuxApiWrapperGroups_spec :
    zigLinuxApiIouringEnterNames.length = 84 ∧
    zigLinuxApiIouringEnterNames.Nodup ∧
    "ziglinuxapi_iouring_nop" ∈ zigLinuxApiIouringEnterNames ∧
    "ziglinuxapi_iouring_writev" ∈ zigLinuxApiIouringEnterNames ∧
    "zigLinuxApi_accept" ∉ zigLinuxApiIouringEnterNames ∧
    zigLinuxApiIouringRegisterNames.length = 13 ∧
    zigLinuxApiIouringRegisterNames.Nodup ∧
    "ziglinuxapi_iouring_register_buffers" ∈
      zigLinuxApiIouringRegisterNames ∧
    "ziglinuxapi_iouring_unregister_napi" ∈
      zigLinuxApiIouringRegisterNames ∧
    zigLinuxApiIouringSetupNames =
      ["ziglinuxapi_io_uring_setup", "ziglinuxapi_iouring_init"] ∧
    zigLinuxApiIouringCloseNames = ["ziglinuxapi_iouring_deinit"] ∧
    zigLinuxApiBpfWrapperNames.length = 6 ∧
    zigLinuxApiBpfWrapperNames.Nodup ∧
    zigLinuxApiWrapperGroupNames.Nodup ∧
    zigLinuxApiWrapperGroupNames.length = 100 ∧
    zigLinuxApiIouringEnterNames.all
      (fun n => decide (n ∈ zigLinuxApiWrapperGroupNames)) = true ∧
    zigLinuxApiIouringRegisterNames.all
      (fun n => decide (n ∈ zigLinuxApiWrapperGroupNames)) = true ∧
    (zigLinuxApiWrapperGroupNames.length + 1 + 1 +
      zigLinuxApiSyscallPairs.length + (zigLinuxApiSqePrepPairs.length + 1) +
      zigLinuxApiBpfWrapperNames.length + 15 = 337) ∧
    zigLinuxApiSyscallPairs.length = 157 ∧
    zigLinuxApiSqePrepPairs.length + 1 = 57 ∧
    zigLinuxApiBpfWrapperNames.length = 6 := by
  repeat' apply And.intro
  all_goals decide

end XDesign.Stdlib.CompatZigMoreF
