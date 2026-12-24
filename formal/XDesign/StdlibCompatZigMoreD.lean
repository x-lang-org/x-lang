/-
  XDesign.Stdlib.CompatZigMoreD
  -----------------------------
  Lean 4 models and machine-checked contracts for pure helpers in six
  `stdlib/ext/compat-zig/` modules:

    * `zigast2.x`    — AST construct records, token spans and extra-data helpers
    * `zigmisc.x`    — arch/libc naming, formatting, directories and server reads
    * `zigct.x`      — C-translation builtin aliases, float wrappers and bit maps
    * `zigiomore.x`  — buffered reader/writer, memory map and file setLength
    * `zigcollapi.x` — byte/int bit-set mutation, map helpers and multisets
    * `zigzir.x`     — ZIR flags, iterators, tag metadata and text parsers

  Scope:
  * Previous ledgers (`ProofLedgerZigAlg.md`, `ProofLedgerZigDecl1.md`,
    `ProofLedgerZigDecl2.md`, `ProofLedgerCompatZigMoreA/B/C.md`) treat many
    of these modules at declaration level or on selected helpers.
  * This file is standalone, imports only Lean core `Init`, and adds distinct
    pure contracts (mutation/read-back laws, writer state machines, flag
    predicates, parser/formatting helpers, server body guards) rather than
    re-proving the earlier theorems.
  * Strings and bytes are `List Nat` code-unit lists.  `S "..."` maps a Lean
    string literal to character codes.
  * X `integer` is Lean `Int`; nonnegative indices/counts use `Nat` where
    convenient.  Mutable records/loops are modelled functionally.
  * No Mathlib, no `sorry`/`admit`, no custom axioms, no `native_decide`;
    `List.set` and `split_ifs` are not used.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreD

/-! ## Shared helpers -/

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- ASCII/Unicode code-unit list of a Lean string literal. -/
def S (s : String) : Str := s.toList.map Char.toNat

/-- Safe list lookup with an `Int` index: negative or out-of-range yields
    `none`. -/
def atI {α : Type} (xs : List α) (i : Int) : Option α :=
  if i < 0 then none else xs[i.toNat]?

/-- Decimal rendering of an integer as a code-unit list
    (model of `format.integer(value)` for base 10). -/
def decInt (n : Int) : Str := (toString n).toList.map Char.toNat

/-- Decimal rendering of a natural as a code-unit list. -/
def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

/-- `bytes.slice(bs, start, stop)` as a functional list slice. -/
def sliceNat (bs : Bytes) (start stop : Nat) : Bytes :=
  (bs.drop start).take (stop - start)

/-- Structural list update (avoids Lean core `List.set`'s brecOn definition). -/
def setAt {α : Type} (xs : List α) (i : Nat) (v : α) : List α :=
  match xs, i with
  | [], _ => []
  | _ :: rest, 0 => v :: rest
  | x :: rest, n + 1 => x :: setAt rest n v

/-- Result wrapper carrying either a payload or an error-message code list. -/
inductive XRes (α : Type) where
  | ok : α → XRes α
  | err : Str → XRes α

/-- Prefix test used for models of `strings.starts_with`. -/
def isPrefix (p xs : List Nat) : Bool :=
  xs.take p.length == p

theorem setAt_length {α : Type} (xs : List α) (i : Nat) (v : α) :
    (setAt xs i v).length = xs.length := by
  induction xs generalizing i with
  | nil => rfl
  | cons x rest ih =>
      cases i with
      | zero => rfl
      | succ n =>
          simp only [setAt, List.length_cons, ih n]

theorem setAt_getElem?_spec {α : Type} (xs : List α) (i j : Nat) (v : α) :
    (setAt xs i v)[j]? =
      if j = i ∧ i < xs.length then some v else xs[j]? := by
  induction xs generalizing i j with
  | nil =>
      cases i <;> cases j <;> simp [setAt]
  | cons x rest ih =>
      cases i with
      | zero =>
          cases j with
          | zero => simp [setAt]
          | succ m => simp [setAt]
      | succ n =>
          cases j with
          | zero => simp [setAt]
          | succ m =>
              have h := ih n m
              simp only [setAt, List.length_cons, List.getElem?_cons_succ]
              rw [h]
              by_cases hc : m = n ∧ n < rest.length
              · rw [ite_eq_left hc]
                have hcond : (m + 1 = n + 1 ∧ n + 1 < rest.length + 1) := by
                  rcases hc with ⟨hmn, hlt⟩
                  exact ⟨by omega, by omega⟩
                rw [ite_eq_left hcond]
              · rw [ite_eq_right hc]
                have hcond : ¬ (m + 1 = n + 1 ∧ n + 1 < rest.length + 1) := by
                  intro hc'
                  rcases hc' with ⟨hmn, hlt⟩
                  exact hc ⟨by omega, by omega⟩
                rw [ite_eq_right hcond]

/-! ## zigast2 — construct records, token spans and extra data -/

structure AstToken where
  tag : Str
  start : Int
  stop : Int
  text : Str
  deriving DecidableEq

structure AstConstruct where
  kind : Str
  tag : Str
  firstToken : Int
  lastToken : Int
  start : Int
  endPos : Int
  text : Str
  deriving DecidableEq

structure AstSpanRange where
  start : Int
  endPos : Int
  deriving DecidableEq

def astConstructEmpty (kind : Str) : AstConstruct :=
  ⟨kind, S "none", -1, -1, 0, 0, []⟩

def astTokensToSpan (start stop : Int) : AstSpanRange :=
  ⟨start, stop⟩

def astNodeToSpan (c : AstConstruct) : AstSpanRange :=
  ⟨c.start, c.endPos⟩

def astNodeTag (c : AstConstruct) : Str := c.tag
def astNodeMainToken (c : AstConstruct) : Int := c.firstToken
def astNodeData (c : AstConstruct) : Str := c.text

def astFirstTokenOf : List AstToken → Int
  | [] => -1
  | t :: _ => t.start

def astLastTokenOf : List AstToken → Int
  | [] => -1
  | t :: [] => t.start
  | _ :: ts => astLastTokenOf ts

/-- `zigast2_extra_data` on a token list: the source slice of token `index`,
    or `""` for a negative/out-of-range index. -/
def astExtraDataOn (tokens : List AstToken) (index : Int) : Str :=
  if index < 0 then []
  else
    match tokens[index.toNat]? with
    | some t => t.text
    | none => []

/-- Abstract `zigast2_scan_span(source, kind)` boundary used for wrapper
    forwarding contracts. -/
def astWrapperScan (scanFn : Str → Str → AstConstruct)
    (kind : Str) (source : Str) : AstConstruct :=
  scanFn source kind

def astAlignedVarDecl (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "alignedVarDecl") source

def astArrayInit (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "arrayInit") source

def astArrayType (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "arrayType") source

def astAsmFull (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "asmFull") source

def astAssignDestructure (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "assignDestructure") source

def astBlockStatements (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "blockStatements") source

def astBuiltinCallParams (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "builtinCallParams") source

def astCallFull (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "callFull") source

def astContainerDecl (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "containerDecl") source

def astFnProto (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "fnProto") source

def astPtrType (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "ptrType") source

def astSlice (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "slice") source

def astStructInit (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "structInit") source

def astSwitchCase (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "switchCase") source

def astTaggedUnion (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "taggedUnion") source

def astWhileCont (scanFn : Str → Str → AstConstruct) (source : Str) :
    AstConstruct :=
  astWrapperScan scanFn (S "whileCont") source

theorem astEmptyAndSpan_spec (kind : Str) (start stop : Int)
    (c : AstConstruct) :
    (astConstructEmpty kind).kind = kind ∧
    (astConstructEmpty kind).tag = S "none" ∧
    (astConstructEmpty kind).firstToken = -1 ∧
    (astConstructEmpty kind).lastToken = -1 ∧
    (astConstructEmpty kind).start = 0 ∧
    (astConstructEmpty kind).endPos = 0 ∧
    (astConstructEmpty kind).text = [] ∧
    (astTokensToSpan start stop).start = start ∧
    (astTokensToSpan start stop).endPos = stop ∧
    (astNodeToSpan c).start = c.start ∧
    (astNodeToSpan c).endPos = c.endPos ∧
    astNodeTag c = c.tag ∧
    astNodeMainToken c = c.firstToken ∧
    astNodeData c = c.text := by
  simp [astConstructEmpty, astTokensToSpan, astNodeToSpan, astNodeTag,
    astNodeMainToken, astNodeData]

theorem astFirstLastToken_spec (t u : AstToken) (rest : List AstToken) :
    astFirstTokenOf [] = -1 ∧
    astLastTokenOf [] = -1 ∧
    astFirstTokenOf (t :: rest) = t.start ∧
    astLastTokenOf [t] = t.start ∧
    astLastTokenOf (t :: u :: rest) = astLastTokenOf (u :: rest) ∧
    astFirstTokenOf [⟨S "identifier", 5, 8, S "abc"⟩] = 5 ∧
    astLastTokenOf
      [⟨S "identifier", 5, 8, S "abc"⟩,
       ⟨S "semicolon", 8, 9, S ";"⟩] = 8 := by
  simp [astFirstTokenOf, astLastTokenOf]

theorem astExtraData_spec (tokens : List AstToken) (i : Int) :
    (i < 0 → astExtraDataOn tokens i = []) ∧
    (0 ≤ i → (∀ t, tokens[i.toNat]? = some t →
      astExtraDataOn tokens i = t.text)) ∧
    (0 ≤ i → tokens.length ≤ i.toNat → astExtraDataOn tokens i = []) ∧
    astExtraDataOn [⟨S "identifier", 5, 8, S "abc"⟩] 0 = S "abc" ∧
    astExtraDataOn [⟨S "identifier", 5, 8, S "abc"⟩] (-1) = [] ∧
    astExtraDataOn [⟨S "identifier", 5, 8, S "abc"⟩] 2 = [] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold astExtraDataOn
    rw [ite_eq_left h]
  · intro h0 t ht
    unfold astExtraDataOn
    rw [ite_eq_right (by omega : ¬ i < 0)]
    simp only [ht]
  · intro h0 hge
    unfold astExtraDataOn
    rw [ite_eq_right (by omega : ¬ i < 0)]
    have hnone : tokens[i.toNat]? = none := List.getElem?_eq_none hge
    simp only [hnone]
  · decide
  · decide
  · decide

theorem astWrapperKinds_spec (scanFn : Str → Str → AstConstruct)
    (source : Str) :
    astAlignedVarDecl scanFn source =
        scanFn source (S "alignedVarDecl") ∧
    astArrayInit scanFn source = scanFn source (S "arrayInit") ∧
    astArrayType scanFn source = scanFn source (S "arrayType") ∧
    astAsmFull scanFn source = scanFn source (S "asmFull") ∧
    astAssignDestructure scanFn source =
        scanFn source (S "assignDestructure") ∧
    astBlockStatements scanFn source =
        scanFn source (S "blockStatements") ∧
    astBuiltinCallParams scanFn source =
        scanFn source (S "builtinCallParams") ∧
    astCallFull scanFn source = scanFn source (S "callFull") ∧
    astContainerDecl scanFn source =
        scanFn source (S "containerDecl") ∧
    astFnProto scanFn source = scanFn source (S "fnProto") ∧
    astPtrType scanFn source = scanFn source (S "ptrType") ∧
    astSlice scanFn source = scanFn source (S "slice") ∧
    astStructInit scanFn source = scanFn source (S "structInit") ∧
    astSwitchCase scanFn source = scanFn source (S "switchCase") ∧
    astTaggedUnion scanFn source = scanFn source (S "taggedUnion") ∧
    astWhileCont scanFn source = scanFn source (S "whileCont") := by
  simp [astAlignedVarDecl, astArrayInit, astArrayType, astAsmFull,
    astAssignDestructure, astBlockStatements, astBuiltinCallParams,
    astCallFull, astContainerDecl, astFnProto, astPtrType, astSlice,
    astStructInit, astSwitchCase, astTaggedUnion, astWhileCont,
    astWrapperScan]

/-! ## zigmisc — arch/libc naming, size helpers, format, directories, server -/

structure ZigArchOsAbi where
  arch : Str
  os : Str
  abi : Str
  deriving DecidableEq

structure ZigLoc where
  file : Str
  line : Int
  column : Int
  deriving DecidableEq

structure ZigDirectories where
  globalCacheDir : Str
  localCacheDir : Str
  zigLibDir : Str
  zigExeDir : Str
  deriving DecidableEq

structure ZigNativePaths where
  includeDirs : List Str
  libDirs : List Str
  frameworkDirs : List Str
  rpaths : List Str
  warnings : List Str
  deriving DecidableEq

structure ParseWriteResult where
  success : Bool
  value : Str
  message : Str
  deriving DecidableEq

def archOsAbi (arch os abi : Str) : ZigArchOsAbi :=
  ⟨arch, os, abi⟩

def muslArch (arch : Str) : Str :=
  if arch = S "x86" then S "i386"
  else if arch = S "arm" ∨ arch = S "thumb" ∨ arch = S "armeb" ∨
      arch = S "thumbeb" then S "arm"
  else if arch = S "aarch64" ∨ arch = S "aarch64_be" then S "aarch64"
  else if arch = S "powerpc" ∨ arch = S "powerpcle" then S "powerpc"
  else arch

def glibcArch (arch : Str) : Str :=
  if arch = S "x86" then S "i686"
  else if arch = S "arm" ∨ arch = S "thumb" then S "arm"
  else if arch = S "aarch64" then S "aarch64"
  else muslArch arch

def linuxTripleSimple (arch abi : Str) : Str := arch ++ S "-linux-" ++ abi
def hurdTupleSimple (arch abi : Str) : Str := arch ++ S "-hurd-" ++ abi
def muslRuntimeTriple (arch : Str) : Str :=
  muslArch arch ++ S "-linux-musl"
def glibcRuntimeTriple (arch version : Str) : Str :=
  glibcArch arch ++ S "-linux-gnu." ++ version

def osArchName (arch os : Str) : Str :=
  if os = S "windows" then
    if arch = S "x86_64" then S "x64"
    else if arch = S "x86" then S "x86"
    else if arch = S "aarch64" then S "arm64"
    else arch
  else if os = S "macos" ∧ arch = S "aarch64" then S "arm64"
  else arch

def availableLibcs : List Str :=
  [S "glibc", S "musl", S "mingw", S "msvcrt", S "wasi",
   S "freebsd", S "netbsd", S "openbsd", S "darwin"]

def canBuildLibc (os : Str) : Bool :=
  os == S "linux" || os == S "freebsd" || os == S "netbsd" ||
  os == S "openbsd" || os == S "windows" || os == S "wasi" ||
  os == S "macos"

def isLibcxxLibName (name : Str) : Bool :=
  name == S "stdc++" || isPrefix (S "c++") name

def intAlignment (bits : Nat) : Nat :=
  if bits ≤ 8 then 1
  else if bits ≤ 16 then 2
  else if bits ≤ 32 then 4
  else 8

def intByteSize (bits : Nat) : Nat := (bits + 7) / 8

def featurePart (feature : Str) : Str :=
  match feature with
  | [] => [43]
  | 45 :: _ => feature
  | _ => 43 :: feature

def concatStrMap (f : Str → Str) : List Str → Str
  | [] => []
  | x :: xs => f x ++ concatStrMap f xs

def serializeCpu (arch : Str) (features : List Str) : Str :=
  arch ++ concatStrMap featurePart features

def lbrace : Str := [123]
def rbrace : Str := [125]
def fmtId (id : Int) : Str :=
  S "fmt" ++ lbrace ++ decInt id ++ rbrace
def fmtIdP (id : Int) : Str := lbrace ++ decInt id ++ rbrace
def fmtIdPU (id : Int) : Str := lbrace ++ decInt id ++ S ":u" ++ rbrace
def fmtString (id : Int) (args : Str) : Str :=
  fmtId id ++ [40] ++ args ++ [41]

def maxSrcSize : Int := 2147483647
def buildSystemVersion : Int := 1

def locEql (a b : ZigLoc) : Bool :=
  a.file == b.file && a.line == b.line && a.column == b.column

def simpleComptimeReason (message : Str) : Str := message
def simpleComptimeReasonMessage (reason : Str) : Str := reason

def clangMatchEql (a b : Str) : Bool := a == b
def clangMatchStartsWith (a b : Str) : Bool := isPrefix b a

def zonGenParseStrLitWith (parse : Str → ParseWriteResult) (text : Str) :
    XRes Str :=
  let parsed := parse text
  if parsed.success then XRes.ok parsed.value else XRes.err parsed.message

def zonGenStrLitSizeHint (text : Str) : Int :=
  (text.length : Int) + 2

def dirsInit (globalCache localCache libDir exeDir : Str) : ZigDirectories :=
  ⟨globalCache, localCache, libDir, exeDir⟩

def dirsWithoutLocalCache (d : ZigDirectories) : ZigDirectories :=
  ⟨d.globalCacheDir, [], d.zigLibDir, d.zigExeDir⟩

def dirsOpenUnresolved (d : ZigDirectories) : ZigDirectories := d

def dirsDeinit (_ : ZigDirectories) : ZigDirectories :=
  ⟨[], [], [], []⟩

def nativePathsInit : ZigNativePaths :=
  ⟨[], [], [], [], []⟩

def nativeAddInclude (p : ZigNativePaths) (v : Str) : ZigNativePaths :=
  { p with includeDirs := p.includeDirs ++ [v] }

def nativeAddLib (p : ZigNativePaths) (v : Str) : ZigNativePaths :=
  { p with libDirs := p.libDirs ++ [v] }

def nativeAddFramework (p : ZigNativePaths) (v : Str) : ZigNativePaths :=
  { p with frameworkDirs := p.frameworkDirs ++ [v] }

def nativeAddRPath (p : ZigNativePaths) (v : Str) : ZigNativePaths :=
  { p with rpaths := p.rpaths ++ [v] }

def nativeAddWarning (p : ZigNativePaths) (v : Str) : ZigNativePaths :=
  { p with warnings := p.warnings ++ [v] }

def serverReadU8 (data : Bytes) (offset : Int) : Int :=
  match atI data offset with
  | some b => Int.ofNat b
  | none => 0

def serverReadU32 (data : Bytes) (offset : Int) : Int :=
  serverReadU8 data offset +
  serverReadU8 data (offset + 1) * 256 +
  serverReadU8 data (offset + 2) * 65536 +
  serverReadU8 data (offset + 3) * 16777216

def serverReadU64 (data : Bytes) (offset : Int) : Int :=
  serverReadU32 data offset + serverReadU32 data (offset + 4) * 4294967296

def serverReceiveBodyU8 (data : Bytes) (offset : Int) : XRes Int :=
  if offset ≥ (data.length : Int) then
    XRes.err (S "server body truncated")
  else XRes.ok (serverReadU8 data offset)

def serverReceiveBodyU32 (data : Bytes) (offset : Int) : XRes Int :=
  if offset + 4 > (data.length : Int) then
    XRes.err (S "server body truncated")
  else XRes.ok (serverReadU32 data offset)

def serverReceiveBodyU64 (data : Bytes) (offset : Int) : XRes Int :=
  if offset + 8 > (data.length : Int) then
    XRes.err (S "server body truncated")
  else XRes.ok (serverReadU64 data offset)

theorem miscArchStrings_spec (arch os abi version : Str) :
    (archOsAbi arch os abi).arch = arch ∧
    (archOsAbi arch os abi).os = os ∧
    (archOsAbi arch os abi).abi = abi ∧
    linuxTripleSimple arch abi = arch ++ S "-linux-" ++ abi ∧
    hurdTupleSimple arch abi = arch ++ S "-hurd-" ++ abi ∧
    muslRuntimeTriple arch = muslArch arch ++ S "-linux-musl" ∧
    glibcRuntimeTriple arch version =
      glibcArch arch ++ S "-linux-gnu." ++ version := by
  simp [archOsAbi, linuxTripleSimple, hurdTupleSimple, muslRuntimeTriple,
    glibcRuntimeTriple]

theorem miscMuslGlibcArch_spec (a : Str) :
    muslArch (muslArch a) = muslArch a ∧
    glibcArch (S "x86") = S "i686" ∧
    glibcArch (S "x86_64") = S "x86_64" ∧
    glibcArch (S "arm") = S "arm" ∧
    glibcArch (S "thumb") = S "arm" ∧
    glibcArch (S "aarch64") = S "aarch64" ∧
    glibcArch (S "mips64el") = S "mips64el" ∧
    muslArch (S "mips64") = S "mips64" ∧
    muslArch (S "s390x") = S "s390x" ∧
    muslArch (S "powerpc64le") = S "powerpc64le" ∧
    muslArch (S "thumbeb") = S "arm" := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide⟩
  unfold muslArch
  by_cases h1 : a = S "x86"
  · rw [h1]; decide
  · rw [ite_eq_right h1]
    by_cases h2 : a = S "arm" ∨ a = S "thumb" ∨ a = S "armeb" ∨
        a = S "thumbeb"
    · rcases h2 with h | h | h | h <;> rw [h] <;> decide
    · rw [ite_eq_right h2]
      by_cases h3 : a = S "aarch64" ∨ a = S "aarch64_be"
      · rcases h3 with h | h <;> rw [h] <;> decide
      · rw [ite_eq_right h3]
        by_cases h4 : a = S "powerpc" ∨ a = S "powerpcle"
        · rcases h4 with h | h <;> rw [h] <;> decide
        · rw [ite_eq_right h4]
          simp [h1, h2, h3, h4]

theorem miscOsArchName_spec (arch os : Str) :
    osArchName (S "x86_64") (S "windows") = S "x64" ∧
    osArchName (S "x86") (S "windows") = S "x86" ∧
    osArchName (S "aarch64") (S "windows") = S "arm64" ∧
    osArchName (S "aarch64") (S "macos") = S "arm64" ∧
    osArchName (S "x86_64") (S "macos") = S "x86_64" ∧
    (os ≠ S "windows" → os ≠ S "macos" → osArchName arch os = arch) ∧
    (os = S "macos" → arch ≠ S "aarch64" → osArchName arch os = arch) ∧
    (os = S "windows" → arch ≠ S "x86_64" → arch ≠ S "x86" →
      arch ≠ S "aarch64" → osArchName arch os = arch) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, ?_, ?_, ?_⟩
  · intro hw hm
    unfold osArchName
    rw [ite_eq_right hw]
    rw [ite_eq_right (by intro h; exact hm h.1)]
  · intro hm ha
    rw [hm]
    unfold osArchName
    have hw : ¬ (S "macos" = S "windows") := by decide
    rw [ite_eq_right hw]
    rw [ite_eq_right (by intro h; exact ha h.2)]
  · intro hw hx64 hx86 ha64
    unfold osArchName
    rw [ite_eq_left hw]
    rw [ite_eq_right hx64]
    rw [ite_eq_right hx86]
    rw [ite_eq_right ha64]

theorem miscLibcHelpers_spec (os : Str) :
    availableLibcs =
      [S "glibc", S "musl", S "mingw", S "msvcrt", S "wasi",
       S "freebsd", S "netbsd", S "openbsd", S "darwin"] ∧
    availableLibcs.length = 9 ∧
    (canBuildLibc os = true ↔
      os = S "linux" ∨ os = S "freebsd" ∨ os = S "netbsd" ∨
      os = S "openbsd" ∨ os = S "windows" ∨ os = S "wasi" ∨
      os = S "macos") ∧
    (isLibcxxLibName os = true ↔
      os = S "stdc++" ∨ isPrefix (S "c++") os) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · unfold canBuildLibc
    constructor
    · intro h
      by_cases h1 : os = S "linux"
      · exact Or.inl h1
      · simp [h1] at h
        by_cases h2 : os = S "freebsd"
        · exact Or.inr (Or.inl h2)
        · simp [h2] at h
          by_cases h3 : os = S "netbsd"
          · exact Or.inr (Or.inr (Or.inl h3))
          · simp [h3] at h
            by_cases h4 : os = S "openbsd"
            · exact Or.inr (Or.inr (Or.inr (Or.inl h4)))
            · simp [h4] at h
              by_cases h5 : os = S "windows"
              · exact Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h5))))
              · simp [h5] at h
                by_cases h6 : os = S "wasi"
                · exact Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h6)))))
                · simp [h6] at h
                  exact Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr h)))))
    · intro h
      rcases h with h | h | h | h | h | h | h <;> simp [h]
  · unfold isLibcxxLibName
    simp [beq_iff_eq]

theorem miscIntSize_spec (bits : Nat) :
    bits ≤ 8 * intByteSize bits ∧
    8 * intByteSize bits < bits + 8 ∧
    intByteSize 0 = 0 ∧
    (intAlignment bits = 1 ↔ bits ≤ 8) ∧
    (intAlignment bits = 2 ↔ 8 < bits ∧ bits ≤ 16) ∧
    (intAlignment bits = 4 ↔ 16 < bits ∧ bits ≤ 32) ∧
    (intAlignment bits = 8 ↔ 32 < bits) := by
  have hdiv : 8 * ((bits + 7) / 8) + (bits + 7) % 8 = bits + 7 :=
    Nat.div_add_mod (bits + 7) 8
  have hmod : (bits + 7) % 8 < 8 := Nat.mod_lt _ (by decide)
  refine ⟨?_, ?_, by decide, ?_, ?_, ?_, ?_⟩
  · unfold intByteSize
    omega
  · unfold intByteSize
    omega
  · unfold intAlignment
    by_cases h8 : bits ≤ 8 <;> by_cases h16 : bits ≤ 16 <;>
      by_cases h32 : bits ≤ 32 <;> simp [h8, h16, h32] <;> omega
  · unfold intAlignment
    by_cases h8 : bits ≤ 8 <;> by_cases h16 : bits ≤ 16 <;>
      by_cases h32 : bits ≤ 32 <;> simp [h8, h16, h32] <;> omega
  · unfold intAlignment
    by_cases h8 : bits ≤ 8 <;> by_cases h16 : bits ≤ 16 <;>
      by_cases h32 : bits ≤ 32 <;> simp [h8, h16, h32] <;> omega
  · unfold intAlignment
    by_cases h8 : bits ≤ 8 <;> by_cases h16 : bits ≤ 16 <;>
      by_cases h32 : bits ≤ 32 <;> simp [h8, h16, h32] <;> omega

theorem miscSerializeCpu_spec (arch : Str) (features : List Str) :
    serializeCpu arch [] = arch ∧
    (serializeCpu arch features).take arch.length = arch ∧
    featurePart [] = [43] ∧
    (∀ r : Str, featurePart (45 :: r) = 45 :: r) ∧
    (∀ c : Nat, ∀ r : Str, c ≠ 45 → featurePart (c :: r) = 43 :: c :: r) ∧
    (∀ f : Str, featurePart f = f ∨ featurePart f = 43 :: f) := by
  refine ⟨by simp [serializeCpu, concatStrMap], ?_, by decide, ?_, ?_, ?_⟩
  · simp [serializeCpu]
  · intro r; rfl
  · intro c r hc; unfold featurePart; simp [hc]
  · intro f; cases f with
    | nil => simp [featurePart]
    | cons c r => by_cases hc : c = 45 <;> simp [featurePart, hc]

theorem miscFmtAndConstants_spec (id : Int) (args : Str) :
    lbrace = [123] ∧ rbrace = [125] ∧
    (fmtIdP id = lbrace ++ decInt id ++ rbrace) ∧
    (fmtIdPU id = lbrace ++ decInt id ++ S ":u" ++ rbrace) ∧
    (fmtString id args =
      S "fmt" ++ lbrace ++ decInt id ++ rbrace ++ [40] ++ args ++ [41]) ∧
    maxSrcSize = 2147483647 ∧ maxSrcSize = (2 ^ 31 : Int) - 1 ∧
    buildSystemVersion = 1 := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, by decide, rfl⟩

theorem miscLocAndZonGen_spec (a b : ZigLoc) (text msg : Str)
    (value : Str) :
    locEql a a = true ∧
    (locEql a b = true ↔
      a.file = b.file ∧ a.line = b.line ∧ a.column = b.column) ∧
    (locEql a b = locEql b a) ∧
    simpleComptimeReasonMessage (simpleComptimeReason text) = text ∧
    clangMatchEql text text = true ∧
    (clangMatchEql text msg = true ↔ text = msg) ∧
    clangMatchStartsWith (S "abc") (S "ab") = true ∧
    clangMatchStartsWith (S "abc") (S "d") = false ∧
    zonGenStrLitSizeHint text = (text.length : Int) + 2 ∧
    zonGenParseStrLitWith (fun _ => ⟨true, value, msg⟩) text =
      XRes.ok value ∧
    zonGenParseStrLitWith (fun _ => ⟨false, value, msg⟩) text =
      XRes.err msg := by
  refine ⟨?_, ?_, ?_, rfl, ?_, ?_, by decide, by decide, rfl,
    ?_, ?_⟩
  · unfold locEql
    simp
  · unfold locEql
    simp [beq_iff_eq, and_assoc]
  · have beqSymS : ∀ x y : Str, (x == y) = (y == x) := by
      intro x y
      by_cases h : x = y
      · rw [h]
      · have h' : y ≠ x := fun e => h e.symm
        rw [beq_eq_false_iff_ne.mpr h, beq_eq_false_iff_ne.mpr h']
    have beqSymI : ∀ x y : Int, (x == y) = (y == x) := by
      intro x y
      by_cases h : x = y
      · rw [h]
      · have h' : y ≠ x := fun e => h e.symm
        rw [beq_eq_false_iff_ne.mpr h, beq_eq_false_iff_ne.mpr h']
    unfold locEql
    rw [beqSymS b.file a.file, beqSymI b.line a.line,
      beqSymI b.column a.column]
  · unfold clangMatchEql
    simp
  · unfold clangMatchEql
    simp [beq_iff_eq]
  · simp [zonGenParseStrLitWith]
  · simp [zonGenParseStrLitWith]

theorem miscDirectoriesPaths_spec (g l lib exe v : Str)
    (d : ZigDirectories) (p : ZigNativePaths) :
    (dirsInit g l lib exe).globalCacheDir = g ∧
    (dirsInit g l lib exe).localCacheDir = l ∧
    (dirsInit g l lib exe).zigLibDir = lib ∧
    (dirsInit g l lib exe).zigExeDir = exe ∧
    (dirsWithoutLocalCache d).globalCacheDir = d.globalCacheDir ∧
    (dirsWithoutLocalCache d).localCacheDir = [] ∧
    (dirsWithoutLocalCache d).zigLibDir = d.zigLibDir ∧
    (dirsWithoutLocalCache d).zigExeDir = d.zigExeDir ∧
    dirsOpenUnresolved d = d ∧
    (dirsDeinit d).globalCacheDir = [] ∧
    (dirsDeinit d).localCacheDir = [] ∧
    (dirsDeinit d).zigLibDir = [] ∧
    (dirsDeinit d).zigExeDir = [] ∧
    nativePathsInit.includeDirs = [] ∧
    nativePathsInit.libDirs = [] ∧
    nativePathsInit.frameworkDirs = [] ∧
    nativePathsInit.rpaths = [] ∧
    nativePathsInit.warnings = [] ∧
    (nativeAddInclude p v).includeDirs = p.includeDirs ++ [v] ∧
    (nativeAddInclude p v).libDirs = p.libDirs ∧
    (nativeAddLib p v).libDirs = p.libDirs ++ [v] ∧
    (nativeAddLib p v).includeDirs = p.includeDirs ∧
    (nativeAddFramework p v).frameworkDirs = p.frameworkDirs ++ [v] ∧
    (nativeAddRPath p v).rpaths = p.rpaths ++ [v] ∧
    (nativeAddWarning p v).warnings = p.warnings ++ [v] := by
  simp [dirsInit, dirsWithoutLocalCache, dirsOpenUnresolved, dirsDeinit,
    nativePathsInit, nativeAddInclude, nativeAddLib, nativeAddFramework,
    nativeAddRPath, nativeAddWarning]

theorem miscServer_spec (data : Bytes) (offset : Int) :
    serverReadU64 data offset =
      serverReadU32 data offset + serverReadU32 data (offset + 4) * 4294967296 ∧
    serverReadU64 [] offset = 0 ∧
    (serverReadU64 [1, 2, 3, 4, 5, 6, 7, 8] 0 =
      578437695752307201) ∧
    (data.length ≤ offset →
      serverReceiveBodyU8 data offset = XRes.err (S "server body truncated")) ∧
    (offset < (data.length : Int) →
      serverReceiveBodyU8 data offset = XRes.ok (serverReadU8 data offset)) ∧
    (offset + 4 > (data.length : Int) →
      serverReceiveBodyU32 data offset =
        XRes.err (S "server body truncated")) ∧
    (offset + 4 ≤ (data.length : Int) →
      serverReceiveBodyU32 data offset = XRes.ok (serverReadU32 data offset)) ∧
    (offset + 8 > (data.length : Int) →
      serverReceiveBodyU64 data offset =
        XRes.err (S "server body truncated")) ∧
    (offset + 8 ≤ (data.length : Int) →
      serverReceiveBodyU64 data offset = XRes.ok (serverReadU64 data offset)) := by
  refine ⟨rfl, ?_, by decide, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [serverReadU64, serverReadU32, serverReadU8, atI]
  · intro h
    unfold serverReceiveBodyU8
    rw [ite_eq_left h]
  · intro h
    unfold serverReceiveBodyU8
    rw [ite_eq_right (by omega : ¬ (data.length : Int) ≤ offset)]
  · intro h
    unfold serverReceiveBodyU32
    rw [ite_eq_left h]
  · intro h
    unfold serverReceiveBodyU32
    rw [ite_eq_right (by omega : ¬ offset + 4 > (data.length : Int))]
  · intro h
    unfold serverReceiveBodyU64
    rw [ite_eq_left h]
  · intro h
    unfold serverReceiveBodyU64
    rw [ite_eq_right (by omega : ¬ offset + 8 > (data.length : Int))]


/-! ## zigct — C-translation aliases, float wrappers, bit maps and strings -/

def ctIntMin : Int := -9223372036854775807 - 1
def ctAbsModel (value : Int) : Int :=
  if value = ctIntMin then value
  else if value < 0 then -value
  else value

def ctLabs (value : Int) : Int := ctAbsModel value
def ctLlabs (value : Int) : Int := ctAbsModel value
def ctCast (value : Int) : Int := value
def ctPromoteIntLiteral (value : Int) : Int := value
def ctCastOrCall (value : Str) : Str := value
def ctDiscard (value : Str) : Str := value
def ctWlContainerOf (pointer : Str) : Str := pointer

def ctDivModel (a b : Int) : Int := a / b
def ctRemModel (a b : Int) : Int := a % b
def ctSignedRemainder (a b : Int) : Int := a % b

def ctFloatCall (op : Float → Float) (x : Float) : Float := op x
def ctCeil (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctCeilf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctFloor (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctFloorf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctRound (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctRoundf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctTrunc (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctTruncf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctFabs (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctFabsf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctSqrt (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctSqrtf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctSin (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctSinf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctCos (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctCosf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctExp (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctExpf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctExp2 (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctExp2f (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctLog (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctLogf (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctLog2 (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctLog2f (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctLog10 (op : Float → Float) (x : Float) : Float := ctFloatCall op x
def ctLog10f (op : Float → Float) (x : Float) : Float := ctFloatCall op x

def ctIsInfOp (p : Float → Bool) (x : Float) : Bool := p x
def ctIsNanOp (p : Float → Bool) (x : Float) : Bool := p x
def ctSignbitOp (p : Float → Bool) (x : Float) : Bool := p x
def ctSignbitfOp (p : Float → Bool) (x : Float) : Bool := p x

def ctIsInfSign (inf signbit : Float → Bool) (x : Float) : Int :=
  if inf x then (if signbit x then -1 else 1) else 0

def ctHugeValf (infVal : Float) : Float := infVal
def ctInff (infVal : Float) : Float := infVal
def ctNanf (nanVal : Float) : Float := nanVal

def ctClzOp (clz : Nat → Int) (v : Nat) : Int := clz v
def ctCtzOp (ctz : Nat → Int) (v : Nat) : Int := ctz v
def ctPopcountOp (popcount : Nat → Int) (v : Nat) : Int := popcount v

def ctElemClz (clz : Nat → Int) : List Nat → List Int
  | [] => []
  | v :: vs => clz v :: ctElemClz clz vs

def ctElemCtz (ctz : Nat → Int) : List Nat → List Int
  | [] => []
  | v :: vs => ctz v :: ctElemCtz ctz vs

def ctStrlen (text : Str) : Int := (text.length : Int)

def strCmp : Str → Str → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
      if a = b then strCmp as bs
      else if a < b then -1
      else 1

def ctStrcmp (a b : Str) : Int := strCmp a b

theorem ctAliasIdentity_spec (a : Int) (s : Str) :
    ctLabs a = ctAbsModel a ∧
    ctLlabs a = ctAbsModel a ∧
    ctLabs a = ctLlabs a ∧
    ctCast a = a ∧
    ctPromoteIntLiteral a = a ∧
    ctCastOrCall s = s ∧
    ctDiscard s = s ∧
    ctWlContainerOf s = s := by
  simp [ctLabs, ctLlabs, ctCast, ctPromoteIntLiteral, ctCastOrCall,
    ctDiscard, ctWlContainerOf]

theorem ctSignedRemainder_spec (a b : Int) :
    ctSignedRemainder a b = ctRemModel a b ∧
    ctSignedRemainder a b = a % b ∧
    ctDivModel a b = a / b := by
  simp [ctSignedRemainder, ctRemModel, ctDivModel]

theorem ctFloatWrapperPairs_spec (x : Float)
    (ceilOp floorOp roundOp truncOp absOp sqrtOp sinOp cosOp expOp exp2Op
      logOp log2Op log10Op : Float → Float) :
    (ctCeil ceilOp x = ceilOp x ∧ ctCeilf ceilOp x = ceilOp x) ∧
    ctCeil ceilOp x = ctCeilf ceilOp x ∧
    ctFloor floorOp x = ctFloorf floorOp x ∧
    ctRound roundOp x = ctRoundf roundOp x ∧
    ctTrunc truncOp x = ctTruncf truncOp x ∧
    ctFabs absOp x = ctFabsf absOp x ∧
    ctSqrt sqrtOp x = ctSqrtf sqrtOp x ∧
    ctSin sinOp x = ctSinf sinOp x ∧
    ctCos cosOp x = ctCosf cosOp x ∧
    ctExp expOp x = ctExpf expOp x ∧
    ctExp2 exp2Op x = ctExp2f exp2Op x ∧
    ctLog logOp x = ctLogf logOp x ∧
    ctLog2 log2Op x = ctLog2f log2Op x ∧
    ctLog10 log10Op x = ctLog10f log10Op x := by
  simp [ctCeil, ctCeilf, ctFloor, ctFloorf, ctRound, ctRoundf, ctTrunc,
    ctTruncf, ctFabs, ctFabsf, ctSqrt, ctSqrtf, ctSin, ctSinf, ctCos,
    ctCosf, ctExp, ctExpf, ctExp2, ctExp2f, ctLog, ctLogf, ctLog2,
    ctLog2f, ctLog10, ctLog10f, ctFloatCall]

theorem ctFloatPredicates_spec (x : Float) (isInf isNan signbit : Float → Bool)
    (infVal nanVal : Float) :
    ctIsInfOp isInf x = isInf x ∧
    ctIsNanOp isNan x = isNan x ∧
    ctSignbitOp signbit x = signbit x ∧
    ctSignbitfOp signbit x = signbit x ∧
    ctSignbitOp signbit x = ctSignbitfOp signbit x ∧
    ctIsInfSign isInf signbit x =
      (if isInf x then (if signbit x then -1 else 1) else 0) ∧
    (ctIsInfSign isInf signbit x = 0 ↔ isInf x = false) ∧
    (ctIsInfSign isInf signbit x = -1 ↔
      isInf x = true ∧ signbit x = true) ∧
    (ctIsInfSign isInf signbit x = 1 ↔
      isInf x = true ∧ signbit x = false) ∧
    ctHugeValf infVal = ctInff infVal ∧
    ctNanf nanVal = nanVal := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, rfl, rfl⟩
  · unfold ctIsInfSign
    by_cases hi : isInf x <;> by_cases hs : signbit x <;> simp [hi, hs]
  · unfold ctIsInfSign
    by_cases hi : isInf x <;> by_cases hs : signbit x <;> simp [hi, hs]
  · unfold ctIsInfSign
    by_cases hi : isInf x <;> by_cases hs : signbit x <;> simp [hi, hs]
  · unfold ctIsInfSign
    by_cases hi : isInf x <;> by_cases hs : signbit x <;> simp [hi, hs]

theorem ctElementwiseBits_spec (clz ctz popcount : Nat → Int)
    (values : List Nat) :
    ctClzOp clz 5 = clz 5 ∧
    ctCtzOp ctz 5 = ctz 5 ∧
    ctPopcountOp popcount 5 = popcount 5 ∧
    ctElemClz clz values = values.map clz ∧
    ctElemCtz ctz values = values.map ctz ∧
    (ctElemClz clz values).length = values.length ∧
    (ctElemCtz ctz values).length = values.length ∧
    ctElemClz clz [] = [] ∧
    ctElemCtz ctz [] = [] := by
  have hclz : ∀ vals : List Nat, ctElemClz clz vals = vals.map clz := by
    intro vals
    induction vals with
    | nil => rfl
    | cons v vs ih =>
        simp [ctElemClz, ih]
  have hctz : ∀ vals : List Nat, ctElemCtz ctz vals = vals.map ctz := by
    intro vals
    induction vals with
    | nil => rfl
    | cons v vs ih =>
        simp [ctElemCtz, ih]
  refine ⟨rfl, rfl, rfl, hclz values, hctz values, ?_, ?_, rfl, rfl⟩
  · rw [hclz values]
    simp
  · rw [hctz values]
    simp

theorem ctStrHelpers_spec (a b : Str) :
    ctStrlen a = (a.length : Int) ∧
    ctStrcmp a b = strCmp a b ∧
    strCmp a a = 0 ∧
    ctStrcmp (S "abc") (S "abc") = 0 ∧
    ctStrcmp [] (S "a") = -1 ∧
    ctStrcmp (S "a") [] = 1 ∧
    ctStrcmp (S "ab") (S "ac") = -1 ∧
    ctStrcmp (S "ac") (S "ab") = 1 ∧
    ctStrlen (S "abc") = 3 := by
  refine ⟨rfl, rfl, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  induction a with
  | nil => rfl
  | cons x xs ih =>
      unfold strCmp
      simp [ih]


/-! ## zigiomore — buffered reader helpers -/

structure IoReader where
  data : Bytes
  pos : Nat
  deriving DecidableEq

structure IoWriter where
  data : Bytes
  pos : Int
  deriving DecidableEq

structure IoMemoryMap where
  data : Bytes
  deriving DecidableEq

/-- First index of `v` in a byte list (`zigiomore_buf_reader_peek_*` scans). -/
def findIdx (v : Nat) : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      if x = v then some 0
      else
        match findIdx v xs with
        | some k => some (k + 1)
        | none => none

theorem findIdx_sound (v : Nat) (xs : List Nat) (k : Nat)
    (h : findIdx v xs = some k) :
    k < xs.length ∧ xs[k]? = some v ∧
      ∀ j, j < k → xs[j]? ≠ some v := by
  induction xs generalizing k with
  | nil => simp [findIdx] at h
  | cons x rest ih =>
      unfold findIdx at h
      by_cases hx : x = v
      · rw [ite_eq_left hx] at h
        have hk : k = 0 := by injection h; omega
        subst hk
        refine ⟨by simp, ?_, ?_⟩
        · simp [hx]
        · intro j hj; omega
      · rw [ite_eq_right hx] at h
        cases hf : findIdx v rest with
        | none => simp [hf] at h
        | some k' =>
            simp only [hf] at h
            have hk : k = k' + 1 := by injection h; omega
            subst hk
            have hs := ih k' hf
            refine ⟨by simp [hs.1], ?_, ?_⟩
            · simp [hs.2.1]
            · intro j hj
              cases j with
              | zero => simp [hx]
              | succ m =>
                  simp only [List.getElem?_cons_succ]
                  exact hs.2.2 m (by omega)

theorem findIdx_complete (v : Nat) (xs : List Nat) (k : Nat)
    (hk : k < xs.length) (hval : xs[k]? = some v)
    (hfirst : ∀ j, j < k → xs[j]? ≠ some v) :
    findIdx v xs = some k := by
  induction xs generalizing k with
  | nil => simp at hk
  | cons x rest ih =>
      cases k with
      | zero =>
          simp at hval
          unfold findIdx
          rw [ite_eq_left hval]
      | succ m =>
          have hx : x ≠ v := by
            intro hxv
            have h0 := hfirst 0 (by omega)
            simp [hxv] at h0
          have hm : m < rest.length := by simp at hk; omega
          have hval' : rest[m]? = some v := by simpa using hval
          have hfirst' : ∀ j, j < m → rest[j]? ≠ some v := by
            intro j hj
            have h1 := hfirst (j + 1) (by omega)
            simpa using h1
          have hrest := ih m hm hval' hfirst'
          unfold findIdx
          rw [ite_eq_right hx]
          simp [hrest]

theorem findIdx_none_iff (v : Nat) (xs : List Nat) :
    findIdx v xs = none ↔ v ∉ xs := by
  induction xs with
  | nil => simp [findIdx]
  | cons x rest ih =>
      unfold findIdx
      by_cases hx : x = v
      · rw [ite_eq_left hx]
        constructor
        · intro h; simp at h
        · intro hmem
          exact absurd (by rw [hx]; exact List.mem_cons_self) hmem
      · rw [ite_eq_right hx]
        cases hf : findIdx v rest with
        | none =>
            have hnot : v ∉ rest := ih.mp hf
            have hx' : v ≠ x := fun h => hx h.symm
            simp [hx', hnot]
        | some k =>
            have hs := findIdx_sound v rest k hf
            have hget : rest[k] = v := by
              have h1 := List.getElem?_eq_getElem (l := rest) (i := k) hs.1
              rw [h1] at hs
              exact Option.some.inj hs.2.1
            have hmem : v ∈ rest := List.mem_iff_getElem.mpr ⟨k, hs.1, hget⟩
            constructor
            · intro h; simp at h
            · intro hmem'
              exact absurd (List.mem_cons_of_mem x hmem) hmem'

def ioRemaining (r : IoReader) : Nat :=
  if r.data.length ≤ r.pos then 0 else r.data.length - r.pos

def ioTake (r : IoReader) (count : Int) : Option (IoReader × Bytes) :=
  if count < 0 ∨ count > (ioRemaining r : Int) then none
  else
    let n := count.toNat
    some ({ r with pos := r.pos + n }, sliceNat r.data r.pos (r.pos + n))

def ioPeekSentinel (r : IoReader) (sentinel : Nat) : Option Bytes :=
  match findIdx sentinel (r.data.drop r.pos) with
  | some k => some (sliceNat r.data r.pos (r.pos + k + 1))
  | none => none

def ioTakeSentinel (r : IoReader) (sentinel : Nat) :
    Option (IoReader × Bytes) :=
  match ioPeekSentinel r sentinel with
  | some d => some ({ r with pos := r.pos + d.length }, d)
  | none => none

def ioPeekDelimExclusive (r : IoReader) (delim : Nat) : Option Bytes :=
  match findIdx delim (r.data.drop r.pos) with
  | some k => some (sliceNat r.data r.pos (r.pos + k))
  | none => none

def ioPeekDelimInclusive (r : IoReader) (delim : Nat) : Option Bytes :=
  match findIdx delim (r.data.drop r.pos) with
  | some k => some (sliceNat r.data r.pos (r.pos + k + 1))
  | none => none

def peekIntAux : Nat → Nat → Nat → List Nat → Option Nat
  | 0, acc, digits, _ => if 0 < digits then some acc else none
  | _ + 1, acc, digits, [] => if 0 < digits then some acc else none
  | f + 1, acc, digits, c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then
        peekIntAux f (acc * 10 + (c - 48)) (digits + 1) cs
      else if 0 < digits then some acc else none

def ioPeekInt (r : IoReader) (maxBytes : Int) : Option Nat :=
  if maxBytes ≤ 0 then none
  else peekIntAux maxBytes.toNat 0 0 (r.data.drop r.pos)

def enumFold : Nat → Nat → Nat → Bytes → Nat
  | 0, _, acc, _ => acc
  | k + 1, i, acc, data => enumFold k (i + 1) (acc * 256 + data.getD i 0) data

def ioTakeEnum (r : IoReader) (count : Int) : Option (IoReader × Nat) :=
  if count ≤ 0 ∨ count > (ioRemaining r : Int) then none
  else
    let n := count.toNat
    some ({ r with pos := r.pos + n }, enumFold n r.pos 0 r.data)

def ioReadSliceEndian (r : IoReader) (count : Int) (bigEndian : Bool) :
    Option (IoReader × Bytes) :=
  match ioTake r count with
  | none => none
  | some (r', d) =>
      if bigEndian then some (r', d.reverse) else some (r', d)

def ioToss (r : IoReader) (count : Int) : IoReader × Nat :=
  if count < 0 then (r, 0)
  else if count < (ioRemaining r : Int) then
    ({ r with pos := r.pos + count.toNat }, count.toNat)
  else
    ({ r with pos := r.pos + ioRemaining r }, ioRemaining r)

def ioRebase (r : IoReader) : IoReader :=
  ⟨r.data.drop r.pos, 0⟩

def ioReaderEnding : IoReader := ⟨[], 0⟩

theorem ioTake_spec (r : IoReader) (count : Int) :
    (count < 0 → ioTake r count = none) ∧
    ((ioRemaining r : Int) < count → ioTake r count = none) ∧
    (0 ≤ count → count ≤ (ioRemaining r : Int) →
      ioTake r count =
        some ({ r with pos := r.pos + count.toNat },
              sliceNat r.data r.pos (r.pos + count.toNat))) ∧
    (ioTake r 0 = some (r, [])) ∧
    (0 ≤ count → count ≤ (ioRemaining r : Int) →
      r.pos + count.toNat ≤ r.data.length →
      (sliceNat r.data r.pos (r.pos + count.toNat)).length =
        count.toNat) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro hneg
    unfold ioTake
    rw [ite_eq_left (Or.inl hneg)]
  · intro htoo
    unfold ioTake
    by_cases hneg : count < 0
    · rw [ite_eq_left (Or.inl hneg)]
    · rw [ite_eq_left (Or.inr htoo)]
  · intro h0 hle
    unfold ioTake
    have hguard : ¬ (count < 0 ∨ count > (ioRemaining r : Int)) := by omega
    rw [ite_eq_right hguard]
  · unfold ioTake
    have hguard : ¬ ((0 : Int) < 0 ∨ (0 : Int) > (ioRemaining r : Int)) := by omega
    rw [ite_eq_right hguard]
    simp [sliceNat]
  · intro h0 hle hstop
    unfold sliceNat
    rw [List.length_take, List.length_drop]
    have hsub : r.pos + count.toNat - r.pos = count.toNat := by omega
    rw [hsub]
    apply Nat.min_eq_left
    omega

theorem ioReaderSentinel_spec (r : IoReader) (sentinel k : Nat) :
    (findIdx sentinel (r.data.drop r.pos) = some k →
      ioPeekSentinel r sentinel =
          some (sliceNat r.data r.pos (r.pos + k + 1)) ∧
      k < (r.data.drop r.pos).length ∧
      (r.data.drop r.pos)[k]? = some sentinel ∧
      (∀ j, j < k → (r.data.drop r.pos)[j]? ≠ some sentinel)) ∧
    (ioPeekSentinel r sentinel = none ↔
      sentinel ∉ r.data.drop r.pos) ∧
    (ioPeekSentinel r sentinel = none →
      ioTakeSentinel r sentinel = none) ∧
    (∀ d, ioPeekSentinel r sentinel = some d →
      ioTakeSentinel r sentinel =
        some ({ r with pos := r.pos + d.length }, d)) ∧
    (r.pos ≥ r.data.length → ioPeekSentinel r sentinel = none) ∧
    ioPeekSentinel ⟨[65, 66, 0, 67], 0⟩ 0 = some [65, 66, 0] ∧
    ioPeekSentinel ⟨[65, 66, 0, 67], 1⟩ 0 = some [66, 0] ∧
    ioPeekSentinel ⟨[65, 66, 0, 67], 3⟩ 0 = none ∧
    ioTakeSentinel ⟨[65, 66, 0, 67], 0⟩ 0 =
      some (⟨[65, 66, 0, 67], 3⟩, [65, 66, 0]) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro hk
    have hs := findIdx_sound sentinel (r.data.drop r.pos) k hk
    refine ⟨?_, hs.1, hs.2.1, hs.2.2⟩
    unfold ioPeekSentinel
    rw [hk]
  · unfold ioPeekSentinel
    cases hf : findIdx sentinel (r.data.drop r.pos) with
    | none =>
        have hnot := (findIdx_none_iff sentinel (r.data.drop r.pos)).mp hf
        simp [hnot]
    | some k =>
        have hs := findIdx_sound sentinel (r.data.drop r.pos) k hf
        have hget : (r.data.drop r.pos)[k] = sentinel := by
          have h1 := List.getElem?_eq_getElem (l := r.data.drop r.pos) (i := k) hs.1
          rw [h1] at hs
          exact Option.some.inj hs.2.1
        have hmem : sentinel ∈ r.data.drop r.pos :=
          List.mem_iff_getElem.mpr ⟨k, hs.1, hget⟩
        simp [hmem]
  · intro hnone
    unfold ioTakeSentinel
    rw [hnone]
  · intro d hd
    unfold ioTakeSentinel
    rw [hd]
  · intro hge
    unfold ioPeekSentinel
    have hnil : r.data.drop r.pos = [] := List.drop_eq_nil_of_le hge
    rw [hnil]
    simp [findIdx]

theorem ioPeekDelimiter_spec (r : IoReader) (delim k : Nat) :
    (findIdx delim (r.data.drop r.pos) = some k →
      ioPeekDelimExclusive r delim =
          some (sliceNat r.data r.pos (r.pos + k)) ∧
      ioPeekDelimInclusive r delim =
          some (sliceNat r.data r.pos (r.pos + k + 1)) ∧
      k < (r.data.drop r.pos).length ∧
      (r.data.drop r.pos)[k]? = some delim ∧
      (∀ j, j < k → (r.data.drop r.pos)[j]? ≠ some delim)) ∧
    (findIdx delim (r.data.drop r.pos) = none →
      ioPeekDelimExclusive r delim = none ∧
      ioPeekDelimInclusive r delim = none) ∧
    (ioPeekDelimExclusive r delim = none ↔
      ioPeekDelimInclusive r delim = none) ∧
    (r.pos ≥ r.data.length →
      ioPeekDelimExclusive r delim = none ∧
      ioPeekDelimInclusive r delim = none) ∧
    ioPeekDelimExclusive ⟨[65, 44, 66, 44], 0⟩ 44 = some [65] ∧
    ioPeekDelimInclusive ⟨[65, 44, 66, 44], 0⟩ 44 = some [65, 44] ∧
    ioPeekDelimExclusive ⟨[65, 44, 66, 44], 3⟩ 44 = some [] ∧
    ioPeekDelimInclusive ⟨[65, 44, 66, 44], 3⟩ 44 = some [44] ∧
    ioPeekDelimExclusive ⟨[65, 44, 66, 44], 0⟩ 99 = none := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro hk
    have hs := findIdx_sound delim (r.data.drop r.pos) k hk
    refine ⟨?_, ?_, hs.1, hs.2.1, hs.2.2⟩
    · unfold ioPeekDelimExclusive; rw [hk]
    · unfold ioPeekDelimInclusive; rw [hk]
  · intro hnone
    constructor
    · unfold ioPeekDelimExclusive; rw [hnone]
    · unfold ioPeekDelimInclusive; rw [hnone]
  · unfold ioPeekDelimExclusive ioPeekDelimInclusive
    cases hf : findIdx delim (r.data.drop r.pos) with
    | none => simp
    | some k => simp
  · intro hge
    have hnil : r.data.drop r.pos = [] := List.drop_eq_nil_of_le hge
    constructor
    · unfold ioPeekDelimExclusive; rw [hnil]; simp [findIdx]
    · unfold ioPeekDelimInclusive; rw [hnil]; simp [findIdx]

theorem ioPeekInt_spec (r : IoReader) (maxBytes : Int) (c : Nat)
    (rest : List Nat) :
    (maxBytes ≤ 0 → ioPeekInt r maxBytes = none) ∧
    (r.data.drop r.pos = c :: rest → ¬ (48 ≤ c ∧ c ≤ 57) →
      0 < maxBytes → ioPeekInt r maxBytes = none) ∧
    (r.data.drop r.pos = c :: rest → 48 ≤ c ∧ c ≤ 57 →
      0 < maxBytes → ∃ v, ioPeekInt r maxBytes = some v) ∧
    ioPeekInt ⟨[49, 50, 51], 0⟩ 3 = some 123 ∧
    ioPeekInt ⟨[49, 50, 51], 0⟩ 2 = some 12 ∧
    ioPeekInt ⟨[49, 50, 51], 0⟩ 0 = none ∧
    ioPeekInt ⟨[65, 66], 0⟩ 2 = none ∧
    ioPeekInt ⟨[49, 65, 50], 0⟩ 3 = some 1 := by
  have somePos : ∀ (fuel acc digits : Nat) (xs : List Nat),
      0 < digits → (peekIntAux fuel acc digits xs).isSome = true := by
    intro fuel
    induction fuel with
    | zero =>
        intro acc digits xs hd
        cases xs <;> simp [peekIntAux, hd]
    | succ f ih =>
        intro acc digits xs hd
        cases xs with
        | nil => simp [peekIntAux, hd]
        | cons c cs =>
            unfold peekIntAux
            by_cases hc : 48 ≤ c ∧ c ≤ 57
            · rw [ite_eq_left hc]
              exact ih (acc * 10 + (c - 48)) (digits + 1) cs (by omega)
            · rw [ite_eq_right hc]
              simp [hd]
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide, by decide⟩
  · intro hle
    unfold ioPeekInt
    rw [ite_eq_left hle]
  · intro hdrop hnd hpos
    unfold ioPeekInt
    rw [ite_eq_right (by omega : ¬ maxBytes ≤ 0)]
    rw [hdrop]
    have hfuel : maxBytes.toNat = (maxBytes.toNat - 1) + 1 := by omega
    rw [hfuel]
    simp [peekIntAux, hnd]
  · intro hdrop hdig hpos
    unfold ioPeekInt
    rw [ite_eq_right (by omega : ¬ maxBytes ≤ 0)]
    rw [hdrop]
    have hfuel : maxBytes.toNat = (maxBytes.toNat - 1) + 1 := by omega
    cases hval : peekIntAux maxBytes.toNat 0 0 (c :: rest) with
    | none =>
        rw [hfuel] at hval
        simp [peekIntAux, hdig] at hval
        have hs := somePos (maxBytes.toNat - 1) (c - 48) 1
          rest (by omega)
        rw [hval] at hs
        simp [Option.isSome] at hs
    | some v => exact ⟨v, rfl⟩

theorem ioTakeEnum_spec (r : IoReader) (count : Int) :
    (count ≤ 0 → ioTakeEnum r count = none) ∧
    ((ioRemaining r : Int) < count → ioTakeEnum r count = none) ∧
    (0 < count → count ≤ (ioRemaining r : Int) →
      ioTakeEnum r count =
        some ({ r with pos := r.pos + count.toNat },
              enumFold count.toNat r.pos 0 r.data)) ∧
    ioTakeEnum ⟨[1, 2], 0⟩ 2 = some (⟨[1, 2], 2⟩, 258) ∧
    ioTakeEnum ⟨[1, 2], 0⟩ 1 = some (⟨[1, 2], 1⟩, 1) ∧
    ioTakeEnum ⟨[1, 2], 0⟩ 0 = none ∧
    ioTakeEnum ⟨[1, 2], 0⟩ 3 = none ∧
    ioTakeEnum ⟨[255, 1], 0⟩ 2 = some (⟨[255, 1], 2⟩, 65281) := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide, by decide⟩
  · intro hle
    unfold ioTakeEnum
    rw [ite_eq_left (Or.inl hle)]
  · intro htoo
    unfold ioTakeEnum
    by_cases hle : count ≤ 0
    · rw [ite_eq_left (Or.inl hle)]
    · rw [ite_eq_left (Or.inr htoo)]
  · intro hpos hle
    unfold ioTakeEnum
    have hguard : ¬ (count ≤ 0 ∨ count > (ioRemaining r : Int)) := by omega
    rw [ite_eq_right hguard]

theorem ioReadSliceEndian_spec (r : IoReader) (count : Int) :
    (count < 0 →
      ioReadSliceEndian r count true = none ∧
      ioReadSliceEndian r count false = none) ∧
    (0 ≤ count → count ≤ (ioRemaining r : Int) →
      ioReadSliceEndian r count false =
        some ({ r with pos := r.pos + count.toNat },
              sliceNat r.data r.pos (r.pos + count.toNat)) ∧
      ioReadSliceEndian r count true =
        some ({ r with pos := r.pos + count.toNat },
              (sliceNat r.data r.pos (r.pos + count.toNat)).reverse) ∧
      (sliceNat r.data r.pos (r.pos + count.toNat)).reverse.reverse =
        sliceNat r.data r.pos (r.pos + count.toNat)) := by
  have hneg : ∀ (b : Bool), count < 0 →
      ioReadSliceEndian r count b = none := by
    intro b hc
    unfold ioReadSliceEndian ioTake
    rw [ite_eq_left (Or.inl hc)]
  refine ⟨fun hc => ⟨hneg true hc, hneg false hc⟩, ?_⟩
  intro h0 hle
  have htake : ioTake r count =
      some ({ r with pos := r.pos + count.toNat },
            sliceNat r.data r.pos (r.pos + count.toNat)) :=
    (ioTake_spec r count).2.2.1 h0 hle
  refine ⟨?_, ?_, List.reverse_reverse _⟩
  · unfold ioReadSliceEndian
    rw [htake]
    simp
  · unfold ioReadSliceEndian
    rw [htake]
    simp


theorem ioTossRebase_spec (r : IoReader) (count : Int) :
    (ioToss r count).2 ≤ ioRemaining r ∧
    (ioToss r count).1.data = r.data ∧
    (ioToss r count).1.pos = r.pos + (ioToss r count).2 ∧
    (count < 0 →
      (ioToss r count).2 = 0 ∧ (ioToss r count).1 = r) ∧
    (0 ≤ count → count ≤ (ioRemaining r : Int) →
      (ioToss r count).2 = count.toNat ∧
      (ioToss r count).1.pos = r.pos + count.toNat) ∧
    ((ioRemaining r : Int) < count →
      (ioToss r count).2 = ioRemaining r ∧
      (ioToss r count).1.pos = r.pos + ioRemaining r) ∧
    (ioRebase r).data = r.data.drop r.pos ∧
    (ioRebase r).data = sliceNat r.data r.pos r.data.length ∧
    (ioRebase r).pos = 0 ∧
    ioRebase (ioRebase r) = ioRebase r ∧
    ioRemaining ioReaderEnding = 0 ∧
    ioReaderEnding.data = [] ∧
    ioReaderEnding.pos = 0 := by
  have sliceDrop : ∀ (d : Bytes) (p : Nat),
      sliceNat d p d.length = d.drop p := by
    intro d p
    unfold sliceNat
    rw [List.take_of_length_le]
    simp [List.length_drop]
  have havail : (0 : Int) ≤ (ioRemaining r : Int) := by omega
  have htoss :
      (ioToss r count).2 ≤ ioRemaining r ∧
      (ioToss r count).1.data = r.data ∧
      (ioToss r count).1.pos = r.pos + (ioToss r count).2 ∧
      (count < 0 →
        (ioToss r count).2 = 0 ∧ (ioToss r count).1 = r) ∧
      (0 ≤ count → count ≤ (ioRemaining r : Int) →
        (ioToss r count).2 = count.toNat ∧
        (ioToss r count).1.pos = r.pos + count.toNat) ∧
      ((ioRemaining r : Int) < count →
        (ioToss r count).2 = ioRemaining r ∧
        (ioToss r count).1.pos = r.pos + ioRemaining r) := by
    by_cases hneg : count < 0
    · have hval : ioToss r count = (r, 0) := by
        unfold ioToss
        rw [ite_eq_left hneg]
      rw [hval]
      refine ⟨by omega, rfl, by simp, ?_, ?_, ?_⟩
      · intro _; simp
      · intro h0 _; omega
      · intro hlt; omega
    · by_cases hlt : count < (ioRemaining r : Int)
      · have hval : ioToss r count =
            ({ r with pos := r.pos + count.toNat }, count.toNat) := by
          unfold ioToss
          rw [ite_eq_right hneg]
          rw [ite_eq_left hlt]
        rw [hval]
        have h0 : 0 ≤ count := by omega
        have hc : (count.toNat : Int) = count := Int.toNat_of_nonneg h0
        refine ⟨by omega, rfl, rfl, ?_, ?_, ?_⟩
        · intro hn; omega
        · intro _ _; exact ⟨rfl, rfl⟩
        · intro ha; omega
      · have hval : ioToss r count =
            ({ r with pos := r.pos + ioRemaining r }, ioRemaining r) := by
          unfold ioToss
          rw [ite_eq_right hneg]
          rw [ite_eq_right hlt]
        rw [hval]
        refine ⟨Nat.le_refl _, rfl, rfl, ?_, ?_, ?_⟩
        · intro hn; omega
        · intro h0 hle
          have hc : (count.toNat : Int) = count :=
            Int.toNat_of_nonneg h0
          have heq : count = (ioRemaining r : Int) := by omega
          have hrem : count.toNat = ioRemaining r := by omega
          refine ⟨hrem.symm, ?_⟩
          show r.pos + ioRemaining r = r.pos + count.toNat
          omega
        · intro ha; exact ⟨rfl, rfl⟩
  refine ⟨htoss.1, htoss.2.1, htoss.2.2.1, htoss.2.2.2.1,
    htoss.2.2.2.2.1, htoss.2.2.2.2.2, rfl, ?_, rfl, ?_, ?_, rfl, rfl⟩
  · exact (sliceDrop r.data r.pos).symm
  · unfold ioRebase
    simp
  · unfold ioRemaining ioReaderEnding
    simp


/-! ## zigiomore — buffered writer, flushing/failing and memory map -/

def ioWriterInit : IoWriter := ⟨List.replicate 64 0, 0⟩

def ioWriteByte (w : IoWriter) (b : Nat) : IoWriter :=
  ⟨w.data ++ [b &&& 255], w.pos + 1⟩

def ioWriteAll (w : IoWriter) (d : Bytes) : IoWriter :=
  ⟨w.data ++ d, w.pos + (d.length : Int)⟩

def ioWriteSlice (w : IoWriter) (text : Str) : IoWriter :=
  ioWriteAll w text

def ioWriteBytePreserve (w : IoWriter) (b : Nat) : IoWriter :=
  ioWriteByte w b

def ioWriteStruct (w : IoWriter) (d : Bytes) : IoWriter :=
  ioWriteAll w d

def joinCommas (vals : List Int) : Str :=
  match vals with
  | [] => []
  | [x] => decInt x
  | x :: y :: rest => decInt x ++ [44] ++ joinCommas (y :: rest)

def printVectorBody (vals : List Int) : Str :=
  [91] ++ joinCommas vals ++ [93]

def ioWriteVector (w : IoWriter) (vals : List Int) : IoWriter :=
  ioWriteAll w (printVectorBody vals)

def ioBuffered (w : IoWriter) : Int := (w.data.length : Int)

def ioUnusedCapacityLen (w : IoWriter) (capacity : Int) : Int :=
  if capacity ≤ (w.data.length : Int) then 0
  else capacity - (w.data.length : Int)

def ioWriteSliceSwap (w : IoWriter) (d : Bytes) : IoWriter :=
  let out := w.data ++ d.reverse
  ⟨out, (out.length : Int)⟩

def ioWriteSliceEndian (w : IoWriter) (d : Bytes) (bigEndian : Bool) :
    IoWriter :=
  if bigEndian then ioWriteAll w d else ioWriteSliceSwap w d

def ioWriteSplatHeader (w : IoWriter) (b count : Nat) : IoWriter :=
  ⟨w.data ++ List.replicate count (b &&& 255), w.pos + (count : Int)⟩

def ioWriteSplatHeaderLimit (w : IoWriter) (b count limit : Nat) : IoWriter :=
  ioWriteSplatHeader w b (Nat.min count limit)

def ioCountSplat (count : Int) (b : Nat) : Int :=
  if b == 0 then count else count

def ioCountSendFileLowerBound (size : Int) : Int := size

def consumeN (len : Nat) (count : Int) : Nat :=
  if count < 0 then 0
  else if count < (len : Int) then count.toNat
  else len

def ioConsume (w : IoWriter) (count : Int) : IoWriter × Bytes :=
  let n := consumeN w.data.length count
  let out := sliceNat w.data 0 n
  let rest := w.data.drop n
  (⟨rest, (rest.length : Int)⟩, out)

def ioConsumeAll (w : IoWriter) : IoWriter × Bytes :=
  ioConsume w (w.data.length : Int)

def ioAdvance (w : IoWriter) (count : Int) : IoWriter :=
  { w with pos := w.pos + count }

def ioUndo (w : IoWriter) (count : Int) : IoWriter :=
  if count ≤ w.pos then { w with pos := w.pos - count } else w

def ioClampPos (len p : Int) : Int :=
  if p < 0 then 0
  else if len < p then len
  else p

def ioNoopFlush (w : IoWriter) : IoWriter :=
  ⟨w.data, ioClampPos (w.data.length : Int) w.pos⟩

def ioNoopRebase (w : IoWriter) : IoWriter := ioNoopFlush w

def ioDefaultFlush (w : IoWriter) : IoWriter :=
  let _ := w
  ⟨[], 0⟩

def ioWriterFromArrayList (d : Bytes) : IoWriter :=
  ⟨d, (d.length : Int)⟩

def ioWriterToArrayList (w : IoWriter) : Bytes := w.data

def ioWriterAlignBuffer (w : IoWriter) (alignment : Int) : IoWriter :=
  let _ := alignment
  w

def ioWriterRebase (w : IoWriter) : IoWriter := w

structure IoErr where
  kind : Str
  message : Str
  deriving DecidableEq

inductive IoRes (α : Type) where
  | ok : α → IoRes α
  | err : IoErr → IoRes α

def ioFailingDrain (_ : IoWriter) (_ : Bytes) : IoRes Unit :=
  IoRes.err ⟨S "io_failure", S "failing writer drain"⟩

def ioFailingRebase (_ : IoWriter) : IoRes Unit :=
  IoRes.err ⟨S "io_failure", S "failing writer rebase"⟩

def ioFailingSendFile (_ : IoWriter) (_ : Int) : IoRes Unit :=
  IoRes.err ⟨S "io_failure", S "failing writer send_file"⟩

def ioUnimplementedSendFile (_ : IoWriter) (_ : Int) : IoRes Unit :=
  IoRes.err
    ⟨S "unsupported",
     S "zigiomore: Writer.sendFile default (Zig error.Unimplemented); use send_file_reading"⟩

def ioSendFile (w : IoWriter) (d : Bytes) : IoWriter := ioWriteAll w d
def ioSendFileAll (w : IoWriter) (d : Bytes) : IoWriter := ioWriteAll w d
def ioSendFileHeader (w : IoWriter) (size : Int) : IoWriter :=
  ioWriteSlice w (decInt size)
def ioSendFileReading (w : IoWriter) (d : Bytes) : IoWriter := ioWriteAll w d
def ioSendFileReadingAll (w : IoWriter) (d : Bytes) : IoWriter :=
  ioWriteAll w d

theorem ioWriterWrite_spec (w : IoWriter) (b : Nat) (d : Bytes) (text : Str)
    (vals : List Int) :
    ioWriterInit.data.length = 64 ∧
    ioWriterInit.pos = 0 ∧
    (∀ x ∈ ioWriterInit.data, x = 0) ∧
    ioWriteByte w b = ⟨w.data ++ [b &&& 255], w.pos + 1⟩ ∧
    (ioWriteByte w b).data.length = w.data.length + 1 ∧
    (ioWriteByte w b).pos = w.pos + 1 ∧
    ioWriteAll w d = ⟨w.data ++ d, w.pos + (d.length : Int)⟩ ∧
    (ioWriteAll w d).data.length = w.data.length + d.length ∧
    ioWriteSlice w text = ioWriteAll w text ∧
    ioWriteSliceEndian w d true = ioWriteAll w d ∧
    ioWriteSliceEndian w d false =
      ⟨w.data ++ d.reverse, ((w.data ++ d.reverse).length : Int)⟩ ∧
    ioWriteBytePreserve w b = ioWriteByte w b ∧
    ioWriteStruct w d = ioWriteAll w d ∧
    printVectorBody [] = [91, 93] ∧
    (printVectorBody vals).take 1 = [91] ∧
    (printVectorBody vals).length = 2 + (joinCommas vals).length ∧
    ioWriteVector w vals = ioWriteAll w (printVectorBody vals) := by
  refine ⟨?_, rfl, ?_, rfl, ?_, rfl, rfl, ?_, rfl, ?_, rfl, rfl, rfl, ?_,
    ?_, ?_, rfl⟩
  · simp [ioWriterInit]
  · intro x hx
    exact List.eq_of_mem_replicate hx
  · simp [ioWriteByte]
  · simp [ioWriteAll]
  · unfold ioWriteSliceEndian
    simp
  · simp [printVectorBody, joinCommas]
  · simp [printVectorBody]
  · simp [printVectorBody]
    omega

theorem ioWriterConsume_spec (w : IoWriter) (count : Int) :
    (count < 0 →
      (ioConsume w count).2 = [] ∧
      (ioConsume w count).1.data = w.data ∧
      (ioConsume w count).1.pos = (w.data.length : Int)) ∧
    (0 ≤ count → count ≤ (w.data.length : Int) →
      (ioConsume w count).2 = sliceNat w.data 0 count.toNat ∧
      (ioConsume w count).1.data = w.data.drop count.toNat ∧
      (ioConsume w count).2 ++ (ioConsume w count).1.data = w.data ∧
      (ioConsume w count).2.length = count.toNat ∧
      (ioConsume w count).1.pos = ((ioConsume w count).1.data.length : Int)) ∧
    ((w.data.length : Int) < count →
      (ioConsume w count).2 = w.data ∧
      (ioConsume w count).1.data = [] ∧
      (ioConsume w count).1.pos = 0) ∧
    ioConsumeAll w = ioConsume w (w.data.length : Int) ∧
    (ioConsumeAll w).2 = w.data ∧
    (ioConsumeAll w).1.data = [] ∧
    (ioConsumeAll w).1.pos = 0 := by
  have hcase : ∀ (a : Int),
      (a < 0 → consumeN w.data.length a = 0) ∧
      (0 ≤ a → a ≤ (w.data.length : Int) →
        consumeN w.data.length a = a.toNat) ∧
      ((w.data.length : Int) < a →
        consumeN w.data.length a = w.data.length) := by
    intro a
    unfold consumeN
    by_cases hneg : a < 0
    · rw [ite_eq_left hneg]
      refine ⟨fun _ => rfl, fun h0 _ => by omega, fun hlt => by omega⟩
    · rw [ite_eq_right hneg]
      by_cases hlt : a < (w.data.length : Int)
      · rw [ite_eq_left hlt]
        refine ⟨fun h => by omega, fun _ _ => rfl, fun h => by omega⟩
      · rw [ite_eq_right hlt]
        refine ⟨fun h => by omega, ?_, fun _ => rfl⟩
        intro h0 hle
        have hc : (a.toNat : Int) = a := Int.toNat_of_nonneg h0
        have heq : a = (w.data.length : Int) := by omega
        omega
  have hdata : (ioConsume w count).1.data =
      w.data.drop (consumeN w.data.length count) := rfl
  have hout : (ioConsume w count).2 =
      sliceNat w.data 0 (consumeN w.data.length count) := rfl
  have hpos : (ioConsume w count).1.pos =
      ((w.data.drop (consumeN w.data.length count)).length : Int) := rfl
  have hNlen : consumeN w.data.length (w.data.length : Int) = w.data.length := by
    unfold consumeN
    rw [ite_eq_right (by omega : ¬ (w.data.length : Int) < 0)]
    rw [ite_eq_right (by omega : ¬ (w.data.length : Int) < (w.data.length : Int))]
  have hfull : (ioConsumeAll w).2 = w.data ∧
      (ioConsumeAll w).1.data = [] ∧
      (ioConsumeAll w).1.pos = 0 := by
    have hc : ioConsume w (w.data.length : Int) =
        (⟨w.data.drop w.data.length,
          ((w.data.drop w.data.length).length : Int)⟩,
         sliceNat w.data 0 w.data.length) := by
      unfold ioConsume
      rw [hNlen]
    unfold ioConsumeAll
    rw [hc]
    rw [List.drop_eq_nil_of_le (Nat.le_refl _)]
    refine ⟨?_, ?_, ?_⟩
    · show sliceNat w.data 0 w.data.length = w.data
      unfold sliceNat
      rw [List.drop_zero, Nat.sub_zero]
      exact List.take_of_length_le (Nat.le_refl _)
    · rfl
    · simp
  refine ⟨?_, ?_, ?_, rfl, ?_, ?_, ?_⟩
  · intro hneg
    have hn : consumeN w.data.length count = 0 := (hcase count).1 hneg
    rw [hout, hdata, hpos, hn]
    refine ⟨by simp [sliceNat], by simp, by simp⟩
  · intro h0 hle
    have hn : consumeN w.data.length count = count.toNat :=
      (hcase count).2.1 h0 hle
    have hlen : count.toNat ≤ w.data.length := by omega
    rw [hout, hdata, hpos, hn]
    refine ⟨rfl, rfl, ?_, ?_, rfl⟩
    · unfold sliceNat
      rw [List.drop_zero, Nat.sub_zero, List.take_append_drop]
    · unfold sliceNat
      rw [List.drop_zero, Nat.sub_zero, List.length_take]
      apply Nat.min_eq_left
      omega
  · intro hlt
    have hn : consumeN w.data.length count = w.data.length :=
      (hcase count).2.2 hlt
    rw [hout, hdata, hpos, hn]
    refine ⟨?_, ?_, ?_⟩
    · unfold sliceNat
      simp [List.take_of_length_le (Nat.le_refl _)]
    · exact List.drop_eq_nil_of_le (Nat.le_refl _)
    · simp
  · exact hfull.1
  · exact hfull.2.1
  · exact hfull.2.2

theorem ioWriterAdvanceUndo_spec (w : IoWriter) (c : Int) :
    ioAdvance w 0 = w ∧
    ioUndo w 0 = w ∧
    (ioAdvance w c).data = w.data ∧
    (ioAdvance w c).pos = w.pos + c ∧
    (c ≤ w.pos → ioUndo w c = { w with pos := w.pos - c }) ∧
    (w.pos < c → ioUndo w c = w) ∧
    (0 ≤ w.pos → ioUndo (ioAdvance w c) c = w) := by
  refine ⟨?_, ?_, rfl, rfl, ?_, ?_, ?_⟩
  · unfold ioAdvance
    simp
  · unfold ioUndo
    by_cases h : (0 : Int) ≤ w.pos
    · rw [ite_eq_left h]
      simp
    · rw [ite_eq_right h]
  · intro hle
    unfold ioUndo
    rw [ite_eq_left hle]
  · intro hlt
    unfold ioUndo
    rw [ite_eq_right (by omega : ¬ c ≤ w.pos)]
  · intro hpos
    unfold ioUndo ioAdvance
    have hle : c ≤ w.pos + c := by omega
    rw [ite_eq_left hle]
    cases w with
    | mk data pos =>
        simp

theorem ioWriterSliceSplat_spec (w : IoWriter) (d : Bytes) (b count limit : Nat)
    (v : Int) :
    ioWriteSliceSwap w d =
      ⟨w.data ++ d.reverse, ((w.data ++ d.reverse).length : Int)⟩ ∧
    (ioWriteSliceSwap w d).data.length = w.data.length + d.length ∧
    ioWriteSliceEndian w d true = ioWriteAll w d ∧
    ioWriteSliceEndian w d false = ioWriteSliceSwap w d ∧
    ioWriteSplatHeader w b count =
      ⟨w.data ++ List.replicate count (b &&& 255), w.pos + (count : Int)⟩ ∧
    (ioWriteSplatHeader w b count).data.length = w.data.length + count ∧
    ioWriteSplatHeaderLimit w b count limit =
      ioWriteSplatHeader w b (Nat.min count limit) ∧
    ioCountSplat v b = v ∧
    ioCountSendFileLowerBound v = v ∧
    ioBuffered w = (w.data.length : Int) ∧
    (ioUnusedCapacityLen w v = 0 ↔ v ≤ (w.data.length : Int)) ∧
    ((w.data.length : Int) < v →
      ioUnusedCapacityLen w v = v - (w.data.length : Int)) := by
  refine ⟨rfl, ?_, ?_, rfl, rfl, ?_, rfl, ?_, rfl, rfl, ?_, ?_⟩
  · simp [ioWriteSliceSwap]
  · simp [ioWriteSliceEndian]
  · simp [ioWriteSplatHeader]
  · simp [ioCountSplat]
  · unfold ioUnusedCapacityLen
    constructor
    · intro h
      by_cases hle : v ≤ (w.data.length : Int)
      · exact hle
      · rw [ite_eq_right hle] at h
        omega
    · intro hle
      rw [ite_eq_left hle]
  · intro hgt
    unfold ioUnusedCapacityLen
    rw [ite_eq_right (by omega : ¬ v ≤ (w.data.length : Int))]

theorem ioWriterFlushFailing_spec (w : IoWriter) (v : Int) (d : Bytes) :
    (ioNoopFlush w).data = w.data ∧
    (0 ≤ (ioNoopFlush w).pos ∧
      (ioNoopFlush w).pos ≤ (w.data.length : Int)) ∧
    ioNoopFlush (ioNoopFlush w) = ioNoopFlush w ∧
    (w.pos < 0 → (ioNoopFlush w).pos = 0) ∧
    ((w.data.length : Int) < w.pos →
      (ioNoopFlush w).pos = (w.data.length : Int)) ∧
    ioNoopRebase w = ioNoopFlush w ∧
    ioDefaultFlush w = ⟨[], 0⟩ ∧
    ioWriterFromArrayList d = ⟨d, (d.length : Int)⟩ ∧
    ioWriterToArrayList (ioWriterFromArrayList d) = d ∧
    (ioWriterFromArrayList d).pos = (d.length : Int) ∧
    ioWriterAlignBuffer w v = w ∧
    ioWriterRebase w = w ∧
    ioFailingDrain w d = IoRes.err ⟨S "io_failure", S "failing writer drain"⟩ ∧
    ioFailingRebase w = IoRes.err ⟨S "io_failure", S "failing writer rebase"⟩ ∧
    ioFailingSendFile w v = IoRes.err ⟨S "io_failure", S "failing writer send_file"⟩ ∧
    ioUnimplementedSendFile w v =
      IoRes.err
        ⟨S "unsupported",
         S "zigiomore: Writer.sendFile default (Zig error.Unimplemented); use send_file_reading"⟩ ∧
    ioSendFile w d = ioWriteAll w d ∧
    ioSendFileAll w d = ioWriteAll w d ∧
    ioSendFileReading w d = ioWriteAll w d ∧
    ioSendFileReadingAll w d = ioWriteAll w d ∧
    ioSendFileHeader w v = ioWriteSlice w (decInt v) := by
  have hL0 : (0 : Int) ≤ (w.data.length : Int) := by omega
  have hclamp : ∀ p : Int,
      ioClampPos (w.data.length : Int) (ioClampPos (w.data.length : Int) p) =
        ioClampPos (w.data.length : Int) p := by
    intro p
    by_cases h1 : p < 0
    · have hinner : ioClampPos (w.data.length : Int) p = 0 := by
        unfold ioClampPos
        rw [ite_eq_left h1]
      have hzero : ioClampPos (w.data.length : Int) 0 = 0 := by
        unfold ioClampPos
        rw [ite_eq_right (by omega : ¬ (0 : Int) < 0)]
        rw [ite_eq_right (by omega : ¬ (w.data.length : Int) < 0)]
      rw [hinner, hzero]
    · by_cases h2 : (w.data.length : Int) < p
      · have hinner : ioClampPos (w.data.length : Int) p =
            (w.data.length : Int) := by
          unfold ioClampPos
          rw [ite_eq_right h1]
          rw [ite_eq_left h2]
        have hL : ioClampPos (w.data.length : Int) (w.data.length : Int) =
            (w.data.length : Int) := by
          unfold ioClampPos
          rw [ite_eq_right (by omega : ¬ (w.data.length : Int) < 0)]
          rw [ite_eq_right (by omega : ¬
            (w.data.length : Int) < (w.data.length : Int))]
        rw [hinner, hL]
      · have hinner : ioClampPos (w.data.length : Int) p = p := by
          unfold ioClampPos
          rw [ite_eq_right h1]
          rw [ite_eq_right h2]
        rw [hinner]
        exact hinner
  have hbounds : 0 ≤ ioClampPos (w.data.length : Int) w.pos ∧
      ioClampPos (w.data.length : Int) w.pos ≤ (w.data.length : Int) := by
    by_cases h1 : w.pos < 0
    · have hinner : ioClampPos (w.data.length : Int) w.pos = 0 := by
        unfold ioClampPos
        rw [ite_eq_left h1]
      rw [hinner]; omega
    · by_cases h2 : (w.data.length : Int) < w.pos
      · have hinner : ioClampPos (w.data.length : Int) w.pos =
            (w.data.length : Int) := by
          unfold ioClampPos
          rw [ite_eq_right h1]
          rw [ite_eq_left h2]
        rw [hinner]; omega
      · have hinner : ioClampPos (w.data.length : Int) w.pos = w.pos := by
          unfold ioClampPos
          rw [ite_eq_right h1]
          rw [ite_eq_right h2]
        rw [hinner]; omega
  refine ⟨rfl, hbounds, ?_, ?_, ?_, rfl, ?_, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩
  · unfold ioNoopFlush
    simp [hclamp]
  · intro hneg
    unfold ioNoopFlush ioClampPos
    rw [ite_eq_left hneg]
  · intro hgt
    unfold ioNoopFlush ioClampPos
    rw [ite_eq_right (by omega : ¬ w.pos < 0)]
    rw [ite_eq_left hgt]
  · unfold ioDefaultFlush
    simp

def ioMemMapRead (m : IoMemoryMap) : Bytes := m.data

def ioOverwritePrefix (dst src : Bytes) : Bytes :=
  src.take dst.length ++ dst.drop src.length

def ioMemMapWrite (m : IoMemoryMap) (d : Bytes) : IoMemoryMap × Int :=
  (⟨ioOverwritePrefix m.data d⟩, (d.length : Int))

def ioMemMapSetLength (m : IoMemoryMap) (length : Int) : IoMemoryMap :=
  let current := m.data.length
  if length ≤ (current : Int) then
    let n := if length < 0 then 0 else length.toNat
    ⟨m.data.take n⟩
  else
    ⟨m.data ++ List.replicate (length.toNat - current) 0⟩

def ioMemMapDestroy (_ : IoMemoryMap) : IoMemoryMap := ⟨[]⟩

theorem ioMemoryMap_spec (m : IoMemoryMap) (d : Bytes) (length : Int) :
    ioMemMapRead m = m.data ∧
    ioMemMapRead m = m.data ∧
    (ioMemMapWrite m d).2 = (d.length : Int) ∧
    (ioMemMapWrite m d).1.data.length = m.data.length ∧
    (d.length ≤ m.data.length →
      (ioMemMapWrite m d).1.data = d ++ m.data.drop d.length) ∧
    (m.data.length ≤ d.length →
      (ioMemMapWrite m d).1.data = d.take m.data.length) ∧
    (0 ≤ length → length ≤ (m.data.length : Int) →
      ioMemMapSetLength m length =
        ⟨m.data.take length.toNat⟩ ∧
      (ioMemMapSetLength m length).data.length = length.toNat ∧
      (ioMemMapSetLength m length).data ++
        m.data.drop length.toNat = m.data) ∧
    (0 ≤ length → (m.data.length : Int) < length →
      ioMemMapSetLength m length =
        ⟨m.data ++ List.replicate (length.toNat - m.data.length) 0⟩ ∧
      (ioMemMapSetLength m length).data.length = length.toNat ∧
      (ioMemMapSetLength m length).data.take m.data.length = m.data) ∧
    ioMemMapDestroy m = ⟨[]⟩ := by
  have hlen : ∀ (dst src : Bytes),
      (ioOverwritePrefix dst src).length = dst.length := by
    intro dst src
    unfold ioOverwritePrefix
    rw [List.length_append, List.length_take, List.length_drop]
    by_cases h : src.length ≤ dst.length
    · rw [Nat.min_eq_right h]
      omega
    · rw [Nat.min_eq_left (by omega : dst.length ≤ src.length)]
      omega
  refine ⟨rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, rfl⟩
  · show (ioOverwritePrefix m.data d).length = m.data.length
    exact hlen m.data d
  · intro hle
    unfold ioMemMapWrite ioOverwritePrefix
    simp [List.take_of_length_le hle]
  · intro hle
    unfold ioMemMapWrite ioOverwritePrefix
    rw [List.drop_eq_nil_of_le hle]
    simp
  · intro h0 hle
    have hn : ¬ length < 0 := by omega
    have hbranch : length ≤ (m.data.length : Int) := by omega
    refine ⟨?_, ?_, ?_⟩
    · unfold ioMemMapSetLength
      rw [ite_eq_left hbranch]
      rw [ite_eq_right hn]
    · unfold ioMemMapSetLength
      rw [ite_eq_left hbranch]
      rw [ite_eq_right hn]
      rw [List.length_take]
      apply Nat.min_eq_left
      omega
    · unfold ioMemMapSetLength
      rw [ite_eq_left hbranch]
      rw [ite_eq_right hn]
      rw [List.take_append_drop]
  · intro h0 hgt
    refine ⟨?_, ?_, ?_⟩
    · unfold ioMemMapSetLength
      rw [ite_eq_right (by omega : ¬ length ≤ (m.data.length : Int))]
    · unfold ioMemMapSetLength
      rw [ite_eq_right (by omega : ¬ length ≤ (m.data.length : Int))]
      rw [List.length_append, List.length_replicate]
      omega
    · unfold ioMemMapSetLength
      rw [ite_eq_right (by omega : ¬ length ≤ (m.data.length : Int))]
      rw [List.take_left]


/-! ## zigcollapi — byte/int bit-set mutation and read-back -/

def bitsetBytes (capacity : Int) : Nat :=
  if capacity ≤ 0 then 0 else ((capacity.toNat + 7) / 8)

def bitsetInit (capacity : Int) : Bytes :=
  List.replicate (bitsetBytes capacity) 0

def bitsetCapacity (bits : Bytes) : Int := ((bits.length * 8 : Nat) : Int)

def bitsetByteAt (bits : Bytes) (byteIndex : Int) : Nat :=
  match atI bits byteIndex with
  | some v => v
  | none => 0

def bitsetIsSet (bits : Bytes) (index : Int) : Bool :=
  if index < 0 ∨ bits.length ≤ index.toNat / 8 then false
  else (bits.getD (index.toNat / 8) 0).testBit (index.toNat % 8)

def bitsetSet (bits : Bytes) (index : Int) : Bytes :=
  if index < 0 ∨ bits.length ≤ index.toNat / 8 then bits
  else
    let bi := index.toNat / 8
    setAt bits bi (bits.getD bi 0 ||| 2 ^ (index.toNat % 8))

def bitsetUnset (bits : Bytes) (index : Int) : Bytes :=
  if index < 0 ∨ bits.length ≤ index.toNat / 8 then bits
  else
    let bi := index.toNat / 8
    setAt bits bi (bits.getD bi 0 &&& (255 ^^^ 2 ^ (index.toNat % 8)))

def bitsetToggle (bits : Bytes) (index : Int) : Bytes :=
  if index < 0 ∨ bits.length ≤ index.toNat / 8 then bits
  else
    let bi := index.toNat / 8
    setAt bits bi (bits.getD bi 0 ^^^ 2 ^ (index.toNat % 8))

def bitsetSetValue (bits : Bytes) (index : Int) (flag : Bool) : Bytes :=
  if flag then bitsetSet bits index else bitsetUnset bits index

def bitsetSetAll (bits : Bytes) : Bytes :=
  List.replicate bits.length 255

def bitsetUnsetAll (bits : Bytes) : Bytes :=
  List.replicate bits.length 0

def bitsetToggleByte (b : Nat) : Nat := 255 - (b % 256)

def bitsetToggleAll (bits : Bytes) : Bytes :=
  List.map bitsetToggleByte bits

def bitsetComplement (bits : Bytes) : Bytes := bitsetToggleAll bits

def firstSetInByte (v : Nat) : Int :=
  if v.testBit 0 then 0
  else if v.testBit 1 then 1
  else if v.testBit 2 then 2
  else if v.testBit 3 then 3
  else if v.testBit 4 then 4
  else if v.testBit 5 then 5
  else if v.testBit 6 then 6
  else if v.testBit 7 then 7
  else -1

def bitsetFindFirstAux (bits : Bytes) (byteIdx : Nat) : Int :=
  match bits with
  | [] => -1
  | b :: bs =>
      let r := firstSetInByte b
      if r ≥ 0 then Int.ofNat (byteIdx * 8) + r
      else bitsetFindFirstAux bs (byteIdx + 1)

def bitsetFindFirst (bits : Bytes) : Int := bitsetFindFirstAux bits 0

def bitsetToggleFirst (bits : Bytes) : Int × Bytes :=
  let idx := bitsetFindFirst bits
  if idx ≥ 0 then (idx, bitsetUnset bits idx) else (idx, bits)

def bitsetIterator (bits : Bytes) : Int := bitsetFindFirst bits

def maskBit (n : Nat) : Nat := 2 ^ n
def fullMask63 : Nat := 2 ^ 63 - 1

def intIsSet (value : Nat) (index : Int) : Bool :=
  if index < 0 ∨ 63 ≤ index then false
  else value.testBit index.toNat

def intSet (value : Nat) (index : Int) : Nat :=
  if index < 0 ∨ 63 ≤ index then value
  else value ||| maskBit index.toNat

def intUnset (value : Nat) (index : Int) : Nat :=
  if index < 0 ∨ 63 ≤ index then value
  else value &&& (fullMask63 ^^^ maskBit index.toNat)

def intToggle (value : Nat) (index : Int) : Nat :=
  if index < 0 ∨ 63 ≤ index then value
  else value ^^^ maskBit index.toNat

def intSetValue (value : Nat) (index : Int) (flag : Bool) : Nat :=
  if flag then intSet value index else intUnset value index

def intPopcountAux : Nat → Nat → Nat
  | 0, _ => 0
  | f + 1, v => if v = 0 then 0 else 1 + intPopcountAux f (v &&& (v - 1))

def intCount (value : Nat) : Nat := intPopcountAux 63 value

def intFindFirstAux (value : Nat) : Nat → Nat → Int
  | 0, _ => -1
  | f + 1, i => if value.testBit i then Int.ofNat i else intFindFirstAux value f (i + 1)

def intFindFirst (value : Nat) : Int := intFindFirstAux value 63 0

def intFindLastAux (value : Nat) : Nat → Nat → Int
  | 0, _ => -1
  | f + 1, i => if value.testBit i then Int.ofNat i else intFindLastAux value f (i - 1)

def intFindLast (value : Nat) : Int := intFindLastAux value 63 62

def intToggleFirst (value : Nat) : Nat :=
  let idx := intFindFirst value
  if idx < 0 then value else intUnset value idx

def intIterator (value : Nat) : Int := intFindFirst value

theorem collBitsetByteFill_spec (bits : Bytes) (i : Int) (cap : Int) :
    (i < 0 → bitsetByteAt bits i = 0) ∧
    (0 ≤ i → i.toNat < bits.length →
      bitsetByteAt bits i = bits.getD i.toNat 0) ∧
    (0 ≤ i → bits.length ≤ i.toNat → bitsetByteAt bits i = 0) ∧
    (cap ≤ 0 → bitsetBytes cap = 0 ∧ bitsetInit cap = []) ∧
    (0 < cap → (bitsetInit cap).length = (cap.toNat + 7) / 8) ∧
    bitsetCapacity (bitsetInit cap) =
      (((bitsetInit cap).length * 8 : Nat) : Int) ∧
    (bitsetSetAll bits).length = bits.length ∧
    (∀ x ∈ bitsetSetAll bits, x = 255) ∧
    (bitsetUnsetAll bits).length = bits.length ∧
    (∀ x ∈ bitsetUnsetAll bits, x = 0) ∧
    (bitsetToggleAll bits).length = bits.length ∧
    ((∀ b ∈ bits, b < 256) →
      (∀ x ∈ bitsetToggleAll bits, x < 256) ∧
      bitsetToggleAll (bitsetToggleAll bits) = bits) ∧
    (∀ b, b < 256 → bitsetToggleByte (bitsetToggleByte b) = b) ∧
    bitsetComplement bits = bitsetToggleAll bits ∧
    bitsetByteAt [7, 9] 1 = 9 ∧
    bitsetByteAt [7, 9] 2 = 0 ∧
    bitsetByteAt [7, 9] (-1) = 0 ∧
    bitsetBytes 0 = 0 ∧ bitsetBytes 8 = 1 ∧
    bitsetBytes 9 = 2 ∧ bitsetBytes 64 = 8 := by
  have htog : ∀ b : Nat, b < 256 →
      bitsetToggleByte b = 255 - b ∧
      bitsetToggleByte b < 256 ∧
      bitsetToggleByte (bitsetToggleByte b) = b := by
    intro b hb
    unfold bitsetToggleByte
    have hmod : b % 256 = b := Nat.mod_eq_of_lt hb
    rw [hmod]
    have hlt : 255 - b < 256 := by omega
    have hmod2 : (255 - b) % 256 = 255 - b := Nat.mod_eq_of_lt hlt
    rw [hmod2]
    refine ⟨rfl, hlt, ?_⟩
    omega
  have htogMap : ∀ xs : Bytes, (∀ b ∈ xs, b < 256) →
      (∀ x ∈ bitsetToggleAll xs, x < 256) ∧
      bitsetToggleAll (bitsetToggleAll xs) = xs := by
    intro xs hvalid
    constructor
    · intro x hx
      unfold bitsetToggleAll at hx
      rw [List.mem_map] at hx
      rcases hx with ⟨b, hb, rfl⟩
      exact (htog b (hvalid b hb)).2.1
    · induction xs with
      | nil => rfl
      | cons b bs ih =>
          have hb : b < 256 := hvalid b (by simp)
          have hbs : ∀ x ∈ bs, x < 256 := by
            intro x hx; exact hvalid x (by simp [hx])
          have hstep : bitsetToggleAll (bitsetToggleAll (b :: bs)) =
              bitsetToggleByte (bitsetToggleByte b) ::
                bitsetToggleAll (bitsetToggleAll bs) := rfl
          rw [hstep, (htog b hb).2.2, ih hbs]
  refine ⟨?_, ?_, ?_, ?_, ?_, rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro hi
    unfold bitsetByteAt atI
    rw [ite_eq_left hi]
  · intro hi hlt
    unfold bitsetByteAt atI
    rw [ite_eq_right (by omega : ¬ i < 0)]
    rw [List.getElem?_eq_getElem hlt]
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlt]
    simp
  · intro hi hge
    unfold bitsetByteAt atI
    rw [ite_eq_right (by omega : ¬ i < 0)]
    have hnone : bits[i.toNat]? = none := List.getElem?_eq_none hge
    simp only [hnone]
  · intro hle
    have hb : bitsetBytes cap = 0 := by
      unfold bitsetBytes
      rw [ite_eq_left hle]
    refine ⟨hb, ?_⟩
    unfold bitsetInit
    rw [hb]
    simp
  · intro hpos
    have hb : bitsetBytes cap = (cap.toNat + 7) / 8 := by
      unfold bitsetBytes
      rw [ite_eq_right (by omega : ¬ cap ≤ 0)]
    unfold bitsetInit
    rw [hb, List.length_replicate]
  · simp [bitsetSetAll]
  · intro x hx
    unfold bitsetSetAll at hx
    exact List.eq_of_mem_replicate hx
  · simp [bitsetUnsetAll]
  · intro x hx
    unfold bitsetUnsetAll at hx
    exact List.eq_of_mem_replicate hx
  · unfold bitsetToggleAll
    simp
  · intro hvalid
    exact htogMap bits hvalid
  · intro b hb
    exact (htog b hb).2.2

theorem collBitsetSet_spec (bits : Bytes) (index : Int) :
    (index < 0 → bitsetSet bits index = bits ∧
      bitsetIsSet (bitsetSet bits index) index = bitsetIsSet bits index) ∧
    (0 ≤ index → bits.length ≤ index.toNat / 8 →
      bitsetSet bits index = bits ∧
      bitsetIsSet (bitsetSet bits index) index = false) ∧
    (0 ≤ index → index.toNat / 8 < bits.length →
      (bitsetSet bits index).length = bits.length ∧
      bitsetIsSet (bitsetSet bits index) index = true ∧
      bitsetSet (bitsetSet bits index) index = bitsetSet bits index) ∧
    bitsetSet [] 0 = [] ∧
    bitsetSet [0] 3 = [8] ∧
    bitsetIsSet (bitsetSet [0] 3) 3 = true ∧
    bitsetIsSet (bitsetSet [0] 10) 10 = false := by
  have setAt_getD_self : ∀ (xs : List Nat) (i v : Nat), i < xs.length →
      (setAt xs i v).getD i 0 = v := by
    intro xs i v hi
    rw [List.getD_eq_getElem?_getD, setAt_getElem?_spec]
    rw [ite_eq_left ⟨rfl, hi⟩]
    simp
  have setAt_setAt : ∀ (xs : List Nat) (i a b : Nat),
      setAt (setAt xs i a) i b = setAt xs i b := by
    intro xs i a b
    induction xs generalizing i with
    | nil => rfl
    | cons x rest ih =>
        cases i with
        | zero => rfl
        | succ n => simp [setAt, ih n]
  have or_idem : ∀ x m : Nat, (x ||| m) ||| m = x ||| m := by
    intro x m
    rw [Nat.or_assoc, Nat.or_self]
  have setEq : ∀ (bs : Bytes), ¬ (index < 0 ∨
      bs.length ≤ index.toNat / 8) →
      bitsetSet bs index = setAt bs (index.toNat / 8)
        (bs.getD (index.toNat / 8) 0 ||| 2 ^ (index.toNat % 8)) := by
    intro bs hg
    unfold bitsetSet
    rw [ite_eq_right hg]
  have setBitsEq : ∀ (bs : Bytes), (index < 0 ∨
      bs.length ≤ index.toNat / 8) → bitsetSet bs index = bs := by
    intro bs hg
    unfold bitsetSet
    rw [ite_eq_left hg]
  have isSetEq : ∀ (bs : Bytes), ¬ (index < 0 ∨
      bs.length ≤ index.toNat / 8) →
      bitsetIsSet bs index =
        (bs.getD (index.toNat / 8) 0).testBit (index.toNat % 8) := by
    intro bs hg
    unfold bitsetIsSet
    rw [ite_eq_right hg]
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro hneg
    have hset : bitsetSet bits index = bits :=
      setBitsEq bits (Or.inl hneg)
    refine ⟨hset, ?_⟩
    rw [hset]
  · intro h0 hge
    have hg : index < 0 ∨ bits.length ≤ index.toNat / 8 := Or.inr hge
    have hset : bitsetSet bits index = bits := setBitsEq bits hg
    refine ⟨hset, ?_⟩
    rw [hset]
    unfold bitsetIsSet
    rw [ite_eq_left hg]
  · intro h0 hbi
    have hguard : ¬ (index < 0 ∨ bits.length ≤ index.toNat / 8) := by omega
    have hset : bitsetSet bits index = setAt bits (index.toNat / 8)
        (bits.getD (index.toNat / 8) 0 ||| 2 ^ (index.toNat % 8)) :=
      setEq bits hguard
    have hlen : (bitsetSet bits index).length = bits.length := by
      rw [hset]
      exact setAt_length bits (index.toNat / 8) _
    have hguard2 : ¬ (index < 0 ∨
        (bitsetSet bits index).length ≤ index.toNat / 8) := by
      rw [hlen]; omega
    have hset2 : bitsetSet (bitsetSet bits index) index =
        setAt (bitsetSet bits index) (index.toNat / 8)
          ((bitsetSet bits index).getD (index.toNat / 8) 0 |||
            2 ^ (index.toNat % 8)) :=
      setEq (bitsetSet bits index) hguard2
    have his2 : bitsetIsSet (bitsetSet bits index) index =
        ((bitsetSet bits index).getD (index.toNat / 8) 0).testBit
          (index.toNat % 8) :=
      isSetEq (bitsetSet bits index) hguard2
    refine ⟨hlen, ?_, ?_⟩
    · rw [his2, hset, setAt_getD_self bits (index.toNat / 8) _ hbi]
      rw [Nat.testBit_or, Nat.testBit_two_pow]
      simp
    · rw [hset2]
      rw [hset]
      rw [setAt_getD_self bits (index.toNat / 8) _ hbi]
      rw [setAt_setAt, or_idem]

theorem collBitsetUnsetToggle_spec (bits : Bytes) (index : Int) :
    (index < 0 ∨ bits.length ≤ index.toNat / 8 →
      bitsetUnset bits index = bits ∧
      bitsetToggle bits index = bits) ∧
    (0 ≤ index → index.toNat / 8 < bits.length →
      (bitsetUnset bits index).length = bits.length ∧
      bitsetIsSet (bitsetUnset bits index) index = false ∧
      (bitsetToggle bits index).length = bits.length ∧
      bitsetIsSet (bitsetToggle bits index) index =
        !bitsetIsSet bits index ∧
      bitsetUnset (bitsetUnset bits index) index =
        bitsetUnset bits index ∧
      bitsetToggle (bitsetToggle bits index) index = bits) ∧
    bitsetUnset [255] 0 = [254] ∧
    bitsetToggle [0] 0 = [1] ∧
    bitsetToggle [5] 0 = [4] ∧
    bitsetIsSet (bitsetToggle [0] 0) 0 = true := by
  have setAt_getD_self : ∀ (xs : List Nat) (i v : Nat), i < xs.length →
      (setAt xs i v).getD i 0 = v := by
    intro xs i v hi
    rw [List.getD_eq_getElem?_getD, setAt_getElem?_spec]
    rw [ite_eq_left ⟨rfl, hi⟩]
    simp
  have setAt_setAt : ∀ (xs : List Nat) (i a b : Nat),
      setAt (setAt xs i a) i b = setAt xs i b := by
    intro xs i a b
    induction xs generalizing i with
    | nil => rfl
    | cons x rest ih =>
        cases i with
        | zero => rfl
        | succ n => simp [setAt, ih n]
  have setAt_restore : ∀ (xs : List Nat) (i : Nat), i < xs.length →
      setAt xs i (xs.getD i 0) = xs := by
    intro xs i hi
    induction xs generalizing i with
    | nil => simp at hi
    | cons x rest ih =>
        cases i with
        | zero => rfl
        | succ n =>
            have hn : n < rest.length := by simp at hi; omega
            show x :: setAt rest n (rest.getD n 0) = x :: rest
            rw [ih n hn]
  have and_idem : ∀ x m : Nat, (x &&& m) &&& m = x &&& m := by
    intro x m
    rw [Nat.and_assoc, Nat.and_self]
  have xor_idem : ∀ x m : Nat, (x ^^^ m) ^^^ m = x := by
    intro x m
    rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
  have unsetEq : ∀ (bs : Bytes), ¬ (index < 0 ∨
      bs.length ≤ index.toNat / 8) →
      bitsetUnset bs index = setAt bs (index.toNat / 8)
        (bs.getD (index.toNat / 8) 0 &&&
          (255 ^^^ 2 ^ (index.toNat % 8))) := by
    intro bs hg
    unfold bitsetUnset
    rw [ite_eq_right hg]
  have toggleEq : ∀ (bs : Bytes), ¬ (index < 0 ∨
      bs.length ≤ index.toNat / 8) →
      bitsetToggle bs index = setAt bs (index.toNat / 8)
        (bs.getD (index.toNat / 8) 0 ^^^ 2 ^ (index.toNat % 8)) := by
    intro bs hg
    unfold bitsetToggle
    rw [ite_eq_right hg]
  have isSetEq : ∀ (bs : Bytes), ¬ (index < 0 ∨
      bs.length ≤ index.toNat / 8) →
      bitsetIsSet bs index =
        (bs.getD (index.toNat / 8) 0).testBit (index.toNat % 8) := by
    intro bs hg
    unfold bitsetIsSet
    rw [ite_eq_right hg]
  have guardTrue : ∀ (bs : Bytes), (index < 0 ∨
      bs.length ≤ index.toNat / 8) →
      bitsetUnset bs index = bs ∧ bitsetToggle bs index = bs := by
    intro bs hg
    unfold bitsetUnset bitsetToggle
    rw [ite_eq_left hg, ite_eq_left hg]
    exact ⟨rfl, rfl⟩
  refine ⟨guardTrue bits, ?_, by decide, by decide, by decide, by decide⟩
  · intro h0 hbi
    have hguard : ¬ (index < 0 ∨ bits.length ≤ index.toNat / 8) := by omega
    have hlen0 : (bitsetUnset bits index).length = bits.length := by
      rw [unsetEq bits hguard]
      exact setAt_length bits (index.toNat / 8) _
    have hlen1 : (bitsetToggle bits index).length = bits.length := by
      rw [toggleEq bits hguard]
      exact setAt_length bits (index.toNat / 8) _
    have hgU2 : ¬ (index < 0 ∨
        (bitsetUnset bits index).length ≤ index.toNat / 8) := by
      rw [hlen0]; omega
    have hgT2 : ¬ (index < 0 ∨
        (bitsetToggle bits index).length ≤ index.toNat / 8) := by
      rw [hlen1]; omega
    have hmod : index.toNat % 8 < 8 := Nat.mod_lt _ (by decide)
    have hmask255 : (255 : Nat) = 2 ^ 8 - 1 := by decide
    have hmaskClear : (255 ^^^ 2 ^ (index.toNat % 8)).testBit
        (index.toNat % 8) = false := by
      rw [Nat.testBit_xor, hmask255, Nat.testBit_two_pow_sub_one,
        Nat.testBit_two_pow]
      simp [hmod]
    refine ⟨hlen0, ?_, hlen1, ?_, ?_, ?_⟩
    · rw [isSetEq (bitsetUnset bits index) hgU2]
      rw [unsetEq bits hguard]
      rw [setAt_getD_self bits (index.toNat / 8) _ hbi]
      rw [Nat.testBit_and, hmaskClear]
      simp
    · rw [isSetEq (bitsetToggle bits index) hgT2]
      rw [toggleEq bits hguard]
      rw [setAt_getD_self bits (index.toNat / 8) _ hbi]
      rw [Nat.testBit_xor, Nat.testBit_two_pow, isSetEq bits hguard]
      simp
    · rw [unsetEq (bitsetUnset bits index) hgU2]
      rw [unsetEq bits hguard]
      rw [setAt_getD_self bits (index.toNat / 8) _ hbi]
      rw [setAt_setAt, and_idem]
    · rw [toggleEq (bitsetToggle bits index) hgT2]
      rw [toggleEq bits hguard]
      rw [setAt_getD_self bits (index.toNat / 8) _ hbi]
      rw [setAt_setAt, xor_idem]
      rw [setAt_restore bits (index.toNat / 8) hbi]

theorem collBitsetSetValueToggleFirst_spec (bits : Bytes) (index : Int)
    (n : Nat) :
    bitsetSetValue bits index true = bitsetSet bits index ∧
    bitsetSetValue bits index false = bitsetUnset bits index ∧
    (bitsetFindFirst (List.replicate n 0) = -1) ∧
    (bitsetToggleFirst (List.replicate n 0)).1 = -1 ∧
    (bitsetToggleFirst (List.replicate n 0)).2 = List.replicate n 0 ∧
    bitsetIterator bits = bitsetFindFirst bits ∧
    bitsetFindFirst [] = -1 ∧
    bitsetFindFirst [1] = 0 ∧
    bitsetFindFirst [0, 4] = 10 ∧
    bitsetToggleFirst [0, 4] = (10, [0, 0]) ∧
    bitsetToggleFirst [5] = (0, [4]) ∧
    bitsetToggleFirst [0, 0] = (-1, [0, 0]) := by
  have hzeroByte : firstSetInByte 0 = -1 := by decide
  have hfirstZero : ∀ (k byteIdx : Nat),
      bitsetFindFirstAux (List.replicate k 0) byteIdx = -1 := by
    intro k
    induction k with
    | zero => intro byteIdx; rfl
    | succ k ih =>
        intro byteIdx
        rw [List.replicate_succ]
        unfold bitsetFindFirstAux
        rw [hzeroByte]
        exact ih (byteIdx + 1)
  have hfirstZero0 : bitsetFindFirst (List.replicate n 0) = -1 :=
    hfirstZero n 0
  refine ⟨rfl, rfl, hfirstZero0, ?_, ?_, rfl, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · unfold bitsetToggleFirst
    rw [hfirstZero0]
    rw [ite_eq_right (by decide : ¬ (-1 : Int) ≥ 0)]
  · unfold bitsetToggleFirst
    rw [hfirstZero0]
    rw [ite_eq_right (by decide : ¬ (-1 : Int) ≥ 0)]

theorem collIntBitOps_spec (value : Nat) (index : Int) :
    (index < 0 ∨ 63 ≤ index →
      intIsSet value index = false ∧
      intSet value index = value ∧
      intUnset value index = value ∧
      intToggle value index = value) ∧
    (0 ≤ index → index < 63 →
      intIsSet (intSet value index) index = true ∧
      intIsSet (intUnset value index) index = false ∧
      intIsSet (intToggle value index) index = !intIsSet value index ∧
      intSet (intSet value index) index = intSet value index ∧
      intUnset (intUnset value index) index = intUnset value index ∧
      intToggle (intToggle value index) index = value ∧
      intSetValue value index true = intSet value index ∧
      intSetValue value index false = intUnset value index) ∧
    intCount value ≤ 63 ∧
    intCount 0 = 0 ∧
    intIsSet 5 0 = true ∧
    intIsSet 5 1 = false ∧
    intSet 0 3 = 8 ∧
    intUnset 8 3 = 0 ∧
    intToggle 5 0 = 4 ∧
    intSet 5 63 = 5 ∧
    intIsSet 5 (-1) = false ∧
    intCount 7 = 3 ∧
    intIterator value = intFindFirst value := by
  have popLe : ∀ (f v : Nat), intPopcountAux f v ≤ f := by
    intro f
    induction f with
    | zero => intro v; simp [intPopcountAux]
    | succ f ih =>
        intro v
        unfold intPopcountAux
        by_cases hv : v = 0
        · rw [ite_eq_left hv]; omega
        · rw [ite_eq_right hv]
          have := ih (v &&& (v - 1))
          omega
  refine ⟨?_, ?_, popLe 63 value, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, rfl⟩
  · intro hg
    unfold intIsSet intSet intUnset intToggle
    rw [ite_eq_left hg, ite_eq_left hg, ite_eq_left hg, ite_eq_left hg]
    exact ⟨rfl, rfl, rfl, rfl⟩
  · intro h0 hlt
    have hguard : ¬ (index < 0 ∨ 63 ≤ index) := by omega
    have hnlt : index.toNat < 63 := by omega
    have hnot : ¬ (index < 0 ∨ 63 ≤ index) := hguard
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
    · unfold intIsSet intSet
      rw [ite_eq_right hguard]
      rw [ite_eq_right hguard]
      unfold maskBit
      rw [Nat.testBit_or, Nat.testBit_two_pow]
      simp
    · unfold intIsSet intUnset
      rw [ite_eq_right hguard]
      rw [ite_eq_right hguard]
      rw [Nat.testBit_and, Nat.testBit_xor]
      have hfm : fullMask63.testBit index.toNat = true := by
        unfold fullMask63
        rw [Nat.testBit_two_pow_sub_one]
        simp [hnlt]
      rw [hfm]
      unfold maskBit
      rw [Nat.testBit_two_pow]
      simp
    · have his : intIsSet value index = value.testBit index.toNat := by
        unfold intIsSet
        rw [ite_eq_right hguard]
      rw [his]
      unfold intIsSet intToggle
      rw [ite_eq_right hguard]
      rw [ite_eq_right hguard]
      rw [Nat.testBit_xor]
      unfold maskBit
      rw [Nat.testBit_two_pow]
      simp
    · unfold intSet
      rw [ite_eq_right hguard, ite_eq_right hguard]
      rw [Nat.or_assoc, Nat.or_self]
    · unfold intUnset
      rw [ite_eq_right hguard, ite_eq_right hguard]
      rw [Nat.and_assoc, Nat.and_self]
    · unfold intToggle
      rw [ite_eq_right hguard, ite_eq_right hguard]
      rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
    · unfold intSetValue
      simp
    · unfold intSetValue
      simp


def amLookup {K V : Type} [DecidableEq K] (m : List (K × V)) (k : K) : Option V :=
  match m with
  | [] => none
  | (k', v) :: rest => if k = k' then some v else amLookup rest k

def amPut {K V : Type} (m : List (K × V)) (k : K) (v : V) : List (K × V) :=
  (k, v) :: m

def mapGetOrInsert {K V : Type} [DecidableEq K] (m : List (K × V))
    (k : K) (fallback : V) : List (K × V) × V :=
  match amLookup m k with
  | some v => (m, v)
  | none => (amPut m k fallback, fallback)

def mapFetchPut {K V : Type} [DecidableEq K] (m : List (K × V))
    (k : K) (value : V) : List (K × V) × Option V :=
  match amLookup m k with
  | some old => (amPut m k value, some old)
  | none => (amPut m k value, none)

def mapPutNoClobber {K V : Type} [DecidableEq K] (m : List (K × V))
    (k : K) (value : V) : List (K × V) × Bool :=
  match amLookup m k with
  | some _ => (m, false)
  | none => (amPut m k value, true)

def mapReplace {K V : Type} [DecidableEq K] (m : List (K × V))
    (k : K) (value : V) : List (K × V) × Option V :=
  mapFetchPut m k value

def multisetAdd (counts : List Nat) (index : Int) : List Nat :=
  if index < 0 ∨ counts.length ≤ index.toNat then counts
  else setAt counts index.toNat (counts.getD index.toNat 0 + 1)

def multisetRemove (counts : List Nat) (index : Int) : List Nat :=
  if index < 0 ∨ counts.length ≤ index.toNat then counts
  else if counts.getD index.toNat 0 = 0 then counts
  else setAt counts index.toNat (counts.getD index.toNat 0 - 1)

def multisetSetCount (counts : List Nat) (index : Int) (value : Nat) : List Nat :=
  if index < 0 ∨ counts.length ≤ index.toNat then counts
  else setAt counts index.toNat value

def enumValues (names : List Str) : List Str := names
def enumSetPresent (bits : Bytes) (index : Int) : Bytes := bitsetSet bits index
def enumSetToggle (bits : Bytes) (index : Int) : Bytes := bitsetToggle bits index

def bitstackInit : List Nat := []
def sortLessThan (a b : Nat) : Bool := decide (a < b)

theorem collMapMultisetAliases_spec {K V : Type} [DecidableEq K] [DecidableEq V]
    (m : List (K × V)) (k : K) (fallback : V) (value : V)
    (counts : List Nat) (idx : Int) (valN : Nat)
    (names : List Str) (bits : Bytes) (v : Nat) (a b : Nat) :
    (∀ old, amLookup m k = some old →
      mapGetOrInsert m k fallback = (m, old) ∧
      (mapGetOrInsert m k fallback).2 = old) ∧
    (amLookup m k = none →
      mapGetOrInsert m k fallback = (amPut m k fallback, fallback) ∧
      amLookup (mapGetOrInsert m k fallback).1 k = some fallback) ∧
    (∀ old, amLookup m k = some old →
      mapFetchPut m k value = (amPut m k value, some old) ∧
      amLookup (mapFetchPut m k value).1 k = some value) ∧
    (amLookup m k = none →
      mapFetchPut m k value = (amPut m k value, none) ∧
      amLookup (mapFetchPut m k value).1 k = some value) ∧
    mapReplace m k value = mapFetchPut m k value ∧
    (∀ old, amLookup m k = some old →
      mapPutNoClobber m k value = (m, false)) ∧
    (amLookup m k = none →
      mapPutNoClobber m k value = (amPut m k value, true)) ∧
    (0 ≤ idx → idx.toNat < counts.length →
      (multisetAdd counts idx).length = counts.length ∧
      (multisetAdd counts idx).getD idx.toNat 0 =
        counts.getD idx.toNat 0 + 1 ∧
      (multisetSetCount counts idx valN).length = counts.length ∧
      (multisetSetCount counts idx valN).getD idx.toNat 0 = valN ∧
      (counts.getD idx.toNat 0 = 0 → multisetRemove counts idx = counts) ∧
      (0 < counts.getD idx.toNat 0 →
        (multisetRemove counts idx).length = counts.length ∧
        (multisetRemove counts idx).getD idx.toNat 0 =
          counts.getD idx.toNat 0 - 1)) ∧
    (idx < 0 →
      multisetAdd counts idx = counts ∧
      multisetRemove counts idx = counts ∧
      multisetSetCount counts idx valN = counts) ∧
    ((counts.length : Int) ≤ idx →
      multisetAdd counts idx = counts ∧
      multisetRemove counts idx = counts ∧
      multisetSetCount counts idx valN = counts) ∧
    enumValues names = names ∧
    enumSetPresent bits idx = bitsetSet bits idx ∧
    enumSetToggle bits idx = bitsetToggle bits idx ∧
    bitsetIterator bits = bitsetFindFirst bits ∧
    intIterator v = intFindFirst v ∧
    intToggleFirst 0 = 0 ∧
    intFindFirst 0 = -1 ∧
    intFindFirst 5 = 0 ∧
    intFindLast 5 = 2 ∧
    bitstackInit = ([] : List Nat) ∧
    sortLessThan a b = decide (a < b) := by
  have lookupPutSelf : ∀ {K V : Type} [DecidableEq K]
      (m : List (K × V)) (k : K) (v : V),
      amLookup (amPut m k v) k = some v := by
    intro K V _ m k v
    unfold amLookup amPut
    simp
  have lookupPutOther : ∀ {K V : Type} [DecidableEq K]
      (m : List (K × V)) (k k' : K) (v : V),
      k' ≠ k → amLookup (amPut m k v) k' = amLookup m k' := by
    intro K V _ m k k' v hne
    show (if k' = k then some v else amLookup m k') = amLookup m k'
    rw [ite_eq_right hne]
  have setAt_getD_self : ∀ (xs : List Nat) (i v : Nat), i < xs.length →
      (setAt xs i v).getD i 0 = v := by
    intro xs i v hi
    rw [List.getD_eq_getElem?_getD, setAt_getElem?_spec]
    rw [ite_eq_left ⟨rfl, hi⟩]
    simp
  refine ⟨?_, ?_, ?_, ?_, rfl, ?_, ?_, ?_, ?_, ?_, rfl, rfl, rfl, rfl, rfl,
    by decide, by decide, by decide, by decide, rfl, rfl⟩
  · intro old hold
    have h : mapGetOrInsert m k fallback = (m, old) := by
      simp [mapGetOrInsert, hold]
    exact ⟨h, by rw [h]⟩
  · intro hnone
    have h : mapGetOrInsert m k fallback = (amPut m k fallback, fallback) := by
      simp [mapGetOrInsert, hnone]
    refine ⟨h, ?_⟩
    rw [h]
    exact lookupPutSelf m k fallback
  · intro old hold
    have h : mapFetchPut m k value = (amPut m k value, some old) := by
      simp [mapFetchPut, hold]
    refine ⟨h, ?_⟩
    rw [h]
    exact lookupPutSelf m k value
  · intro hnone
    have h : mapFetchPut m k value = (amPut m k value, none) := by
      simp [mapFetchPut, hnone]
    refine ⟨h, ?_⟩
    rw [h]
    exact lookupPutSelf m k value
  · intro old hold
    simp [mapPutNoClobber, hold]
  · intro hnone
    simp [mapPutNoClobber, hnone]
  · intro h0 hbi
    have hguard : ¬ (idx < 0 ∨ counts.length ≤ idx.toNat) := by omega
    have hadd : multisetAdd counts idx =
        setAt counts idx.toNat (counts.getD idx.toNat 0 + 1) := by
      unfold multisetAdd
      rw [ite_eq_right hguard]
    have hset : multisetSetCount counts idx valN =
        setAt counts idx.toNat valN := by
      unfold multisetSetCount
      rw [ite_eq_right hguard]
    have hremZero : counts.getD idx.toNat 0 = 0 →
        multisetRemove counts idx = counts := by
      intro hz
      unfold multisetRemove
      rw [ite_eq_right hguard]
      rw [ite_eq_left hz]
    have hremPos : 0 < counts.getD idx.toNat 0 →
        multisetRemove counts idx =
          setAt counts idx.toNat (counts.getD idx.toNat 0 - 1) := by
      intro hp
      have hz : counts.getD idx.toNat 0 ≠ 0 := by omega
      unfold multisetRemove
      rw [ite_eq_right hguard]
      rw [ite_eq_right hz]
    refine ⟨?_, ?_, ?_, ?_, hremZero, ?_⟩
    · rw [hadd]; exact setAt_length counts idx.toNat _
    · rw [hadd, setAt_getD_self counts idx.toNat _ hbi]
    · rw [hset]; exact setAt_length counts idx.toNat _
    · rw [hset, setAt_getD_self counts idx.toNat _ hbi]
    · intro hp
      rw [hremPos hp]
      refine ⟨setAt_length counts idx.toNat _, ?_⟩
      rw [setAt_getD_self counts idx.toNat _ hbi]
  · intro hneg
    refine ⟨?_, ?_, ?_⟩
    · unfold multisetAdd; rw [ite_eq_left (Or.inl hneg)]
    · unfold multisetRemove; rw [ite_eq_left (Or.inl hneg)]
    · unfold multisetSetCount; rw [ite_eq_left (Or.inl hneg)]
  · intro hgeInt
    have h0 : 0 ≤ idx := by omega
    have hto : (idx.toNat : Int) = idx := Int.toNat_of_nonneg h0
    have hge : counts.length ≤ idx.toNat := by omega
    refine ⟨?_, ?_, ?_⟩
    · unfold multisetAdd; rw [ite_eq_left (Or.inr hge)]
    · unfold multisetRemove; rw [ite_eq_left (Or.inr hge)]
    · unfold multisetSetCount; rw [ite_eq_left (Or.inr hge)]


/-! ## zigzir — decl contents, flags, iterators, tag metadata and names -/

structure ZirDeclContents where
  decls : List Str
  deriving DecidableEq

structure ZirDeclFlags where
  flags : Nat
  deriving DecidableEq

structure ZirSwitchBlock where
  scalarCasesLen : Int
  multiCasesLen : Int
  items : List Str
  anyRanges : Bool
  deriving DecidableEq

structure ZirFieldIterator where
  fields : List Str
  index : Int
  deriving DecidableEq

structure ZirCaseIterator where
  cases : List Str
  index : Int
  deriving DecidableEq

def zirDeclContentsInit (decls : List Str) : ZirDeclContents := ⟨decls⟩
def zirDeclContentsClear (_ : ZirDeclContents) : ZirDeclContents := ⟨[]⟩
def zirDeclContentsDeinit (_ : ZirDeclContents) : ZirDeclContents := ⟨[]⟩

def zirInstIndexToOptional (index : Int) : Int := index
def zirInstIndexToRef (index : Int) : Int := index
def zirInstOptionalIndexUnwrap (index : Int) : Int := index
def zirInstRefToIndex (refValue : Int) : Int := refValue
def zirInstRefToIndexAllowNone (refValue : Int) : Option Int :=
  if refValue < 0 then none else some refValue
def zirInstRefStaticLen : Int := 1024
def zirInstDataGet (data : List Int) (index : Int) : Int :=
  if index < 0 then 0
  else match data[index.toNat]? with
    | some v => v
    | none => 0
def zirInstDataGetStr (data : List Str) (index : Int) : Str :=
  if index < 0 then []
  else match data[index.toNat]? with
    | some v => v
    | none => []
def zirInstCaptureWrap (value : Int) : Int := value
def zirInstCaptureUnwrap (value : Int) : Int := value
def zirInstCaptureUnwrapped (value : Int) : Int := value
def zirCaseIndexAt (value : Int) : Int := value
def zirDeinit : Unit := ()

theorem zirDeclContentsAndIndex_spec (d : ZirDeclContents) (decls : List Str)
    (nums : List Int) (strs : List Str) (index : Int) (v : Int) :
    (zirDeclContentsInit decls).decls = decls ∧
    (zirDeclContentsClear d).decls = [] ∧
    (zirDeclContentsDeinit d).decls = [] ∧
    zirInstIndexToOptional index = index ∧
    zirInstIndexToRef index = index ∧
    zirInstOptionalIndexUnwrap index = index ∧
    zirInstRefToIndex index = index ∧
    (index < 0 → zirInstRefToIndexAllowNone index = none) ∧
    (0 ≤ index → zirInstRefToIndexAllowNone index = some index) ∧
    ((zirInstRefToIndexAllowNone index).isSome ↔ 0 ≤ index) ∧
    zirInstRefStaticLen = 1024 ∧
    (index < 0 → zirInstDataGet nums index = 0) ∧
    (0 ≤ index → index.toNat < nums.length →
      zirInstDataGet nums index = nums.getD index.toNat 0) ∧
    (0 ≤ index → nums.length ≤ index.toNat →
      zirInstDataGet nums index = 0) ∧
    (index < 0 → zirInstDataGetStr strs index = []) ∧
    (0 ≤ index → index.toNat < strs.length →
      zirInstDataGetStr strs index = strs.getD index.toNat []) ∧
    (0 ≤ index → strs.length ≤ index.toNat →
      zirInstDataGetStr strs index = []) ∧
    zirInstCaptureWrap v = v ∧
    zirInstCaptureUnwrap v = v ∧
    zirInstCaptureUnwrapped v = v ∧
    zirCaseIndexAt v = v ∧
    zirDeinit = () ∧
    zirInstDataGet [10, 20] 1 = 20 ∧
    zirInstDataGet [10, 20] 2 = 0 ∧
    zirInstDataGet [10, 20] (-1) = 0 ∧
    zirInstDataGetStr [S "a", S "b"] 1 = S "b" ∧
    zirInstDataGetStr [S "a", S "b"] 5 = [] ∧
    zirInstRefToIndexAllowNone (-3) = none ∧
    zirInstRefToIndexAllowNone 4 = some 4 := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, rfl, ?_, ?_, ?_,
    ?_, ?_, ?_, rfl, rfl, rfl, rfl, rfl, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  · intro hneg
    unfold zirInstRefToIndexAllowNone
    rw [ite_eq_left hneg]
  · intro h0
    unfold zirInstRefToIndexAllowNone
    rw [ite_eq_right (by omega : ¬ index < 0)]
  · constructor
    · intro hs
      by_cases h : index < 0
      · unfold zirInstRefToIndexAllowNone at hs
        rw [ite_eq_left h] at hs
        simp at hs
      · omega
    · intro h0
      unfold zirInstRefToIndexAllowNone
      rw [ite_eq_right (by omega : ¬ index < 0)]
      simp
  · intro hneg
    unfold zirInstDataGet
    rw [ite_eq_left hneg]
  · intro h0 hlt
    unfold zirInstDataGet
    rw [ite_eq_right (by omega : ¬ index < 0)]
    simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlt]
  · intro h0 hge
    unfold zirInstDataGet
    rw [ite_eq_right (by omega : ¬ index < 0)]
    have hnone : nums[index.toNat]? = none := List.getElem?_eq_none hge
    simp [hnone]
  · intro hneg
    unfold zirInstDataGetStr
    rw [ite_eq_left hneg]
  · intro h0 hlt
    unfold zirInstDataGetStr
    rw [ite_eq_right (by omega : ¬ index < 0)]
    simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlt]
  · intro h0 hge
    unfold zirInstDataGetStr
    rw [ite_eq_right (by omega : ¬ index < 0)]
    have hnone : strs[index.toNat]? = none := List.getElem?_eq_none hge
    simp [hnone]

def zirFlagBit (f : ZirDeclFlags) (n : Nat) : Bool := f.flags.testBit n

def zirDeclFlagsHasLibName (f : ZirDeclFlags) : Bool := zirFlagBit f 0
def zirDeclFlagsHasName (f : ZirDeclFlags) : Bool := zirFlagBit f 1
def zirDeclFlagsHasSpecialBodies (f : ZirDeclFlags) : Bool := zirFlagBit f 2
def zirDeclFlagsHasTypeBody (f : ZirDeclFlags) : Bool := zirFlagBit f 3
def zirDeclFlagsHasValueBody (f : ZirDeclFlags) : Bool := zirFlagBit f 4
def zirDeclFlagsIsPub (f : ZirDeclFlags) : Bool := zirFlagBit f 5
def zirDeclFlagsIsThreadlocal (f : ZirDeclFlags) : Bool := zirFlagBit f 6
def zirDeclFlagsKind (f : ZirDeclFlags) : Str :=
  if zirFlagBit f 7 then S "const" else S "var"
def zirDeclFlagsLinkage (_ : ZirDeclFlags) : Str := S "internal"

theorem zirDeclFlags_spec (f : ZirDeclFlags) :
    zirDeclFlagsHasLibName f = f.flags.testBit 0 ∧
    zirDeclFlagsHasName f = f.flags.testBit 1 ∧
    zirDeclFlagsHasSpecialBodies f = f.flags.testBit 2 ∧
    zirDeclFlagsHasTypeBody f = f.flags.testBit 3 ∧
    zirDeclFlagsHasValueBody f = f.flags.testBit 4 ∧
    zirDeclFlagsIsPub f = f.flags.testBit 5 ∧
    zirDeclFlagsIsThreadlocal f = f.flags.testBit 6 ∧
    (zirDeclFlagsKind f = S "const" → f.flags.testBit 7 = true) ∧
    (zirDeclFlagsKind f = S "var" → f.flags.testBit 7 = false) ∧
    (f.flags.testBit 7 = true → zirDeclFlagsKind f = S "const") ∧
    (f.flags.testBit 7 = false → zirDeclFlagsKind f = S "var") ∧
    (zirDeclFlagsKind f = S "const" ∨ zirDeclFlagsKind f = S "var") ∧
    zirDeclFlagsLinkage f = S "internal" ∧
    zirDeclFlagsHasLibName ⟨0⟩ = false ∧
    zirDeclFlagsHasLibName ⟨1⟩ = true ∧
    zirDeclFlagsHasName ⟨2⟩ = true ∧
    zirDeclFlagsHasSpecialBodies ⟨4⟩ = true ∧
    zirDeclFlagsHasTypeBody ⟨8⟩ = true ∧
    zirDeclFlagsHasValueBody ⟨16⟩ = true ∧
    zirDeclFlagsIsPub ⟨32⟩ = true ∧
    zirDeclFlagsIsThreadlocal ⟨64⟩ = true ∧
    zirDeclFlagsKind ⟨128⟩ = S "const" ∧
    zirDeclFlagsKind ⟨0⟩ = S "var" ∧
    zirDeclFlagsKind ⟨255⟩ = S "const" := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, rfl,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide⟩
  · intro hk
    unfold zirDeclFlagsKind zirFlagBit at hk
    by_cases h : f.flags.testBit 7 = true
    · exact h
    · rw [ite_eq_right h] at hk
      simp [S] at hk
  · intro hk
    unfold zirDeclFlagsKind zirFlagBit at hk
    by_cases h : f.flags.testBit 7 = true
    · rw [ite_eq_left h] at hk
      simp [S] at hk
    · exact Bool.eq_false_iff.mpr h
  · intro h
    unfold zirDeclFlagsKind zirFlagBit
    rw [ite_eq_left h]
  · intro h
    unfold zirDeclFlagsKind zirFlagBit
    have hn : ¬ f.flags.testBit 7 = true := by rw [h]; decide
    rw [ite_eq_right hn]
  · unfold zirDeclFlagsKind zirFlagBit
    by_cases h : f.flags.testBit 7 = true <;> simp [h]

def zirSwitchBlockAnyRanges (b : ZirSwitchBlock) : Bool := b.anyRanges
def zirSwitchBlockMultiCasesLen (b : ZirSwitchBlock) : Int := b.multiCasesLen
def zirSwitchBlockScalarCasesLen (b : ZirSwitchBlock) : Int := b.scalarCasesLen
def zirSwitchBlockTotalItemsLen (b : ZirSwitchBlock) : Int :=
  (b.items.length : Int)
def zirSwitchBlockIterateCases (b : ZirSwitchBlock) : ZirCaseIterator :=
  ⟨b.items, 0⟩
def zirCaseIteratorNext (it : ZirCaseIterator) : ZirCaseIterator :=
  if it.index < (it.cases.length : Int) then ⟨it.cases, it.index + 1⟩ else it
def zirFieldIteratorNext (it : ZirFieldIterator) : ZirFieldIterator :=
  if it.index < (it.fields.length : Int) then
    ⟨it.fields, it.index + 1⟩
  else it
def zirIterateFields (fields : List Str) : ZirFieldIterator := ⟨fields, 0⟩

theorem zirSwitchBlockIterators_spec (b : ZirSwitchBlock)
    (itC : ZirCaseIterator) (itF : ZirFieldIterator) (fields : List Str) :
    zirSwitchBlockAnyRanges b = b.anyRanges ∧
    zirSwitchBlockMultiCasesLen b = b.multiCasesLen ∧
    zirSwitchBlockScalarCasesLen b = b.scalarCasesLen ∧
    zirSwitchBlockTotalItemsLen b = (b.items.length : Int) ∧
    (zirSwitchBlockIterateCases b).cases = b.items ∧
    (zirSwitchBlockIterateCases b).index = 0 ∧
    (itC.index < (itC.cases.length : Int) →
      (zirCaseIteratorNext itC).cases = itC.cases ∧
      (zirCaseIteratorNext itC).index = itC.index + 1) ∧
    ((itC.cases.length : Int) ≤ itC.index →
      zirCaseIteratorNext itC = itC) ∧
    (itF.index < (itF.fields.length : Int) →
      (zirFieldIteratorNext itF).fields = itF.fields ∧
      (zirFieldIteratorNext itF).index = itF.index + 1) ∧
    ((itF.fields.length : Int) ≤ itF.index →
      zirFieldIteratorNext itF = itF) ∧
    (zirIterateFields fields).fields = fields ∧
    (zirIterateFields fields).index = 0 ∧
    zirSwitchBlockIterateCases ⟨2, 0, [S "a", S "b"], true⟩ =
      ⟨[S "a", S "b"], 0⟩ ∧
    zirCaseIteratorNext ⟨[S "a"], 0⟩ = ⟨[S "a"], 1⟩ ∧
    zirCaseIteratorNext ⟨[S "a"], 1⟩ = ⟨[S "a"], 1⟩ ∧
    zirFieldIteratorNext ⟨[], 0⟩ = ⟨[], 0⟩ := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, rfl, rfl,
    by decide, by decide, by decide, by decide⟩
  · intro hlt
    unfold zirCaseIteratorNext
    rw [ite_eq_left hlt]
    exact ⟨rfl, rfl⟩
  · intro hge
    unfold zirCaseIteratorNext
    rw [ite_eq_right (by omega : ¬ itC.index < (itC.cases.length : Int))]
  · intro hlt
    unfold zirFieldIteratorNext
    rw [ite_eq_left hlt]
    exact ⟨rfl, rfl⟩
  · intro hge
    unfold zirFieldIteratorNext
    rw [ite_eq_right (by omega : ¬ itF.index < (itF.fields.length : Int))]

def zirAlwaysVoidTags : List Str :=
  [S "break_inline", S "ret_void", S "store", S "dbg_stmt"]

def zirNoReturnTags : List Str :=
  [S "ret", S "ret_void", S "ret_ref", S "ret_err", S "ret_safe",
   S "break_inline", S "unreachable"]

def zirInstTagDataTags : List Str :=
  [S "tag", S "str", S "decl", S "type_info"]

def zirInstTagIsAlwaysVoid (tag : Str) : Bool :=
  decide (tag ∈ zirAlwaysVoidTags)

def zirInstTagIsNoReturn (tag : Str) : Bool :=
  decide (tag ∈ zirNoReturnTags)

def zirInstTagDataTagsFn : List Str := zirInstTagDataTags
def zirHasCompileErrors (flag : Bool) : Bool := flag
def zirLoweringFailed (flag : Bool) : Bool := flag
def zirAssertTrackable : Bool := true
def zirInstTrackingVersion : Int := 1

theorem zirInstTagMetadata_spec (tag : Str) (flag : Bool) :
    (zirInstTagIsAlwaysVoid tag = true ↔ tag ∈ zirAlwaysVoidTags) ∧
    (zirInstTagIsNoReturn tag = true ↔ tag ∈ zirNoReturnTags) ∧
    zirAlwaysVoidTags.length = 4 ∧
    zirNoReturnTags.length = 7 ∧
    zirInstTagDataTags.length = 4 ∧
    zirAlwaysVoidTags.Nodup ∧
    zirNoReturnTags.Nodup ∧
    zirInstTagDataTags.Nodup ∧
    zirInstTagIsAlwaysVoid (S "break_inline") = true ∧
    zirInstTagIsAlwaysVoid (S "ret_void") = true ∧
    zirInstTagIsAlwaysVoid (S "store") = true ∧
    zirInstTagIsAlwaysVoid (S "dbg_stmt") = true ∧
    zirInstTagIsAlwaysVoid (S "ret") = false ∧
    zirInstTagIsNoReturn (S "break_inline") = true ∧
    zirInstTagIsNoReturn (S "ret_void") = true ∧
    zirInstTagIsNoReturn (S "store") = false ∧
    zirInstTagIsNoReturn (S "ret") = true ∧
    zirInstTagDataTagsFn = [S "tag", S "str", S "decl", S "type_info"] ∧
    zirHasCompileErrors flag = flag ∧
    zirLoweringFailed flag = flag ∧
    zirAssertTrackable = true ∧
    zirInstTrackingVersion = 1 := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, rfl, rfl, rfl, rfl, rfl⟩
  · unfold zirInstTagIsAlwaysVoid
    exact decide_eq_true_iff
  · unfold zirInstTagIsNoReturn
    exact decide_eq_true_iff

def zirDeclNameIsNamedTest (name : Str) : Bool :=
  if name = S "comptime" ∨ name = S "unnamed_test" then false else true

def zirDeclNameToString (name : Str) : Str :=
  if name = S "comptime" ∨ name = S "unnamed_test" then [] else name

def zirFullPtrCastFlagsBuiltin (flags : Nat) : Str :=
  if flags.testBit 0 then S "@ptrCast"
  else if flags.testBit 1 then S "@alignCast"
  else if flags.testBit 2 then S "@addrSpaceCast"
  else []

def zirUnionKindHasArgType (kind : Str) : Bool :=
  kind = S "tagged_explicit" ∨ kind = S "tagged_enum_explicit" ∨
  kind = S "packed_explicit"

def zirUnionKindLayout (kind : Str) : Str :=
  if kind = S "extern" then S "extern"
  else if kind = S "packed" ∨ kind = S "packed_explicit" then S "packed"
  else S "auto"

theorem zirDeclarationNameAndCastUnion_spec (name : Str) (flags : Nat) :
    (zirDeclNameIsNamedTest name = false ↔
      name = S "comptime" ∨ name = S "unnamed_test") ∧
    (zirDeclNameIsNamedTest name = true ↔
      name ≠ S "comptime" ∧ name ≠ S "unnamed_test") ∧
    (name = S "comptime" ∨ name = S "unnamed_test" →
      zirDeclNameToString name = []) ∧
    (name ≠ S "comptime" ∧ name ≠ S "unnamed_test" →
      zirDeclNameToString name = name) ∧
    zirDeclNameIsNamedTest (S "foo") = true ∧
    zirDeclNameIsNamedTest (S "comptime") = false ∧
    zirDeclNameToString (S "unnamed_test") = [] ∧
    (flags.testBit 0 = true →
      zirFullPtrCastFlagsBuiltin flags = S "@ptrCast") ∧
    (flags.testBit 0 = false → flags.testBit 1 = true →
      zirFullPtrCastFlagsBuiltin flags = S "@alignCast") ∧
    (flags.testBit 0 = false → flags.testBit 1 = false →
      flags.testBit 2 = true →
      zirFullPtrCastFlagsBuiltin flags = S "@addrSpaceCast") ∧
    (flags.testBit 0 = false → flags.testBit 1 = false →
      flags.testBit 2 = false → zirFullPtrCastFlagsBuiltin flags = []) ∧
    zirFullPtrCastFlagsBuiltin 0 = [] ∧
    zirFullPtrCastFlagsBuiltin 1 = S "@ptrCast" ∧
    zirFullPtrCastFlagsBuiltin 2 = S "@alignCast" ∧
    zirFullPtrCastFlagsBuiltin 4 = S "@addrSpaceCast" ∧
    zirFullPtrCastFlagsBuiltin 3 = S "@ptrCast" ∧
    zirFullPtrCastFlagsBuiltin 6 = S "@alignCast" ∧
    zirFullPtrCastFlagsBuiltin 8 = [] ∧
    (zirUnionKindHasArgType name = true ↔
      name = S "tagged_explicit" ∨ name = S "tagged_enum_explicit" ∨
      name = S "packed_explicit") ∧
    (zirUnionKindHasArgType name = false ↔
      name ≠ S "tagged_explicit" ∧ name ≠ S "tagged_enum_explicit" ∧
      name ≠ S "packed_explicit") ∧
    zirUnionKindLayout (S "extern") = S "extern" ∧
    zirUnionKindLayout (S "packed") = S "packed" ∧
    zirUnionKindLayout (S "packed_explicit") = S "packed" ∧
    zirUnionKindLayout (S "tagged_explicit") = S "auto" := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · unfold zirDeclNameIsNamedTest
    by_cases h : name = S "comptime" ∨ name = S "unnamed_test"
    · rw [ite_eq_left h]
      exact ⟨fun _ => h, fun _ => rfl⟩
    · rw [ite_eq_right h]
      exact ⟨fun hf => by simp at hf, fun hh => absurd hh h⟩
  · unfold zirDeclNameIsNamedTest
    by_cases h : name = S "comptime" ∨ name = S "unnamed_test"
    · rw [ite_eq_left h]
      constructor
      · intro hf; simp at hf
      · intro hne
        rcases h with hc | hu
        · exact (hne.1 hc).elim
        · exact (hne.2 hu).elim
    · rw [ite_eq_right h]
      constructor
      · intro _
        exact ⟨fun hc => h (Or.inl hc), fun hu => h (Or.inr hu)⟩
      · intro _; rfl
  · intro h
    unfold zirDeclNameToString
    rw [ite_eq_left h]
  · intro hne
    unfold zirDeclNameToString
    have hnot : ¬ (name = S "comptime" ∨ name = S "unnamed_test") := by
      intro h
      rcases h with hc | hu
      · exact hne.1 hc
      · exact hne.2 hu
    rw [ite_eq_right hnot]
  · intro h0
    unfold zirFullPtrCastFlagsBuiltin
    rw [ite_eq_left h0]
  · intro h0 h1
    have hn0 : ¬ flags.testBit 0 = true := by rw [h0]; decide
    unfold zirFullPtrCastFlagsBuiltin
    rw [ite_eq_right hn0]
    rw [ite_eq_left h1]
  · intro h0 h1 h2
    have hn0 : ¬ flags.testBit 0 = true := by rw [h0]; decide
    have hn1 : ¬ flags.testBit 1 = true := by rw [h1]; decide
    unfold zirFullPtrCastFlagsBuiltin
    rw [ite_eq_right hn0]
    rw [ite_eq_right hn1]
    rw [ite_eq_left h2]
  · intro h0 h1 h2
    have hn0 : ¬ flags.testBit 0 = true := by rw [h0]; decide
    have hn1 : ¬ flags.testBit 1 = true := by rw [h1]; decide
    have hn2 : ¬ flags.testBit 2 = true := by rw [h2]; decide
    unfold zirFullPtrCastFlagsBuiltin
    rw [ite_eq_right hn0]
    rw [ite_eq_right hn1]
    rw [ite_eq_right hn2]
  · unfold zirUnionKindHasArgType
    simp
  · unfold zirUnionKindHasArgType
    simp


def isSpaceChar (c : Nat) : Bool :=
  c = 32 || c = 9 || c = 10 || c = 13

def dropWhileSpace : Str → Str
  | [] => []
  | c :: cs => if isSpaceChar c then dropWhileSpace cs else c :: cs

def trimWs (s : Str) : Str :=
  (dropWhileSpace (dropWhileSpace s).reverse).reverse

def digitsAcc (acc : Nat) : Str → Nat
  | [] => acc
  | c :: cs =>
      digitsAcc (if 48 ≤ c ∧ c ≤ 57 then acc * 10 + (c - 48) else acc) cs

def parseInt (text : Str) : Int :=
  let t := trimWs text
  let neg := match t with
    | 45 :: _ => true
    | _ => false
  let body := match t with
    | 45 :: rest => rest
    | _ => t
  let v := digitsAcc 0 body
  if neg then -(Int.ofNat v) else Int.ofNat v

def zirFloat128Get (value : Str) : Int × Int :=
  match findIdx 44 value with
  | some pos =>
      (parseInt (value.take pos), parseInt (value.drop (pos + 1)))
  | none => (0, parseInt value)

def fnvStep (h c : Nat) : Nat := (h ^^^ c) * 16777619

def fnvFold (h : Nat) : Str → Nat
  | [] => h
  | c :: cs => fnvFold (fnvStep h c) cs

def zirAssociatedSrcHash (names : List Str) (index : Int) : Nat :=
  if index < 0 then 0
  else match names[index.toNat]? with
    | some text => fnvFold 2166136261 text
    | none => 0

def zirFilterNonempty : List Str → List Str
  | [] => []
  | x :: xs => if x = [] then zirFilterNonempty xs else x :: zirFilterNonempty xs

def zirFindTrackableFields (names : List Str) : List Str :=
  zirFilterNonempty names

def zirHasPrefix (p s : Str) : Bool := isPrefix p s

def zirHasSuffix (suf s : Str) : Bool := isPrefix suf.reverse s.reverse

def zirTypeDeclsFiltered (contents : ZirDeclContents) (kind name : Str) :
    List Str :=
  List.filter (fun d =>
    zirHasPrefix (kind ++ [58]) d &&
      (decide (name = []) || zirHasSuffix (S ":" ++ name) d))
    contents.decls

def zirGetEnumDecl (contents : ZirDeclContents) (name : Str) : List Str :=
  zirTypeDeclsFiltered contents (S "enum") name

def zirGetStructDecl (contents : ZirDeclContents) (name : Str) : List Str :=
  zirTypeDeclsFiltered contents (S "struct") name

def zirGetUnionDecl (contents : ZirDeclContents) (name : Str) : List Str :=
  zirTypeDeclsFiltered contents (S "union") name

def zirGetOpaqueDecl (contents : ZirDeclContents) (name : Str) : List Str :=
  zirTypeDeclsFiltered contents (S "opaque") name

theorem zirTextHashAndFilter_spec (value : Str) (pos : Nat)
    (names : List Str) (index : Int) (contents : ZirDeclContents)
    (x kind name : Str) :
    (trimWs (S "  a b ") = S "a b" ∧
     parseInt (S "42") = 42 ∧
     parseInt (S " -12 ") = -12 ∧
     parseInt (S "1a2") = 12 ∧
     parseInt (S "-1a2") = -12 ∧
     parseInt (S "-") = 0 ∧
     parseInt [] = 0 ∧
     parseInt (S "abc") = 0 ∧
     parseInt (S " 7x ") = 7) ∧
    ((findIdx 44 value = some pos →
        pos < value.length ∧
        value[pos]? = some 44 ∧
        (∀ j, j < pos → value[j]? ≠ some 44) ∧
        zirFloat128Get value =
          (parseInt (value.take pos), parseInt (value.drop (pos + 1)))) ∧
     (findIdx 44 value = none →
        zirFloat128Get value = (0, parseInt value)) ∧
     zirFloat128Get (S "1,2") = (1, 2) ∧
     zirFloat128Get (S "-3,45") = (-3, 45) ∧
     zirFloat128Get (S "abc") = (0, 0) ∧
     zirFloat128Get (S "12") = (0, 12) ∧
     zirFloat128Get (S "1,2,3") = (1, 23)) ∧
    (fnvFold 7 [] = 7 ∧
     (∀ h c cs, fnvFold h (c :: cs) = fnvFold (fnvStep h c) cs) ∧
     zirAssociatedSrcHash [S "a"] 0 = 36342608335481132 ∧
     zirAssociatedSrcHash [S "ab"] 0 = 609742436118927184823754 ∧
     zirAssociatedSrcHash [S "a"] 1 = 0 ∧
     zirAssociatedSrcHash [S "a"] (-1) = 0 ∧
     zirAssociatedSrcHash [] 0 = 0 ∧
     (index < 0 → zirAssociatedSrcHash names index = 0) ∧
     (0 ≤ index → index.toNat < names.length →
        zirAssociatedSrcHash names index =
          fnvFold 2166136261 (names.getD index.toNat [])) ∧
     (0 ≤ index → names.length ≤ index.toNat →
        zirAssociatedSrcHash names index = 0)) ∧
    ((zirFindTrackableFields names).length ≤ names.length ∧
     (∀ y ∈ zirFindTrackableFields names, y ≠ []) ∧
     (∀ y, y ∈ zirFindTrackableFields names ↔
        y ∈ names ∧ y ≠ []) ∧
     zirFindTrackableFields [S "a", [], S "b"] = [S "a", S "b"] ∧
     zirFindTrackableFields [] = []) ∧
    ((x ∈ zirTypeDeclsFiltered contents kind name ↔
        x ∈ contents.decls ∧
        isPrefix (kind ++ [58]) x = true ∧
        (name = [] ∨
          isPrefix (S ":" ++ name).reverse x.reverse = true)) ∧
     zirGetEnumDecl ⟨[S "enum:Foo", S "struct:Bar", S "enum:Bar",
        S "enum:Baz"]⟩ [] =
        [S "enum:Foo", S "enum:Bar", S "enum:Baz"] ∧
     zirGetEnumDecl ⟨[S "enum:Foo", S "struct:Bar", S "enum:Bar",
        S "enum:Baz"]⟩ (S "Foo") = [S "enum:Foo"] ∧
     zirGetStructDecl ⟨[S "enum:Foo", S "struct:Bar", S "enum:Bar",
        S "enum:Baz"]⟩ (S "Bar") = [S "struct:Bar"] ∧
     zirGetUnionDecl ⟨[S "enum:Foo", S "struct:Bar"]⟩ [] = [] ∧
     zirGetOpaqueDecl ⟨[S "enum:Foo"]⟩ (S "X") = []) := by
  refine ⟨by decide, ?_, ?_, ?_, ?_⟩
  · refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide⟩
    · intro h
      have hs := findIdx_sound 44 value pos h
      refine ⟨hs.1, hs.2.1, hs.2.2, ?_⟩
      unfold zirFloat128Get
      rw [h]
    · intro h
      unfold zirFloat128Get
      rw [h]
  · refine ⟨rfl, ?_, by decide, by decide, by decide, by decide, by decide,
      ?_, ?_, ?_⟩
    · intro h c cs
      rfl
    · intro hneg
      unfold zirAssociatedSrcHash
      rw [ite_eq_left hneg]
    · intro h0 hlt
      unfold zirAssociatedSrcHash
      rw [ite_eq_right (by omega : ¬ index < 0)]
      have hsome := List.getElem?_eq_getElem (l := names) (i := index.toNat) hlt
      have hgetD : names.getD index.toNat [] = names[index.toNat]'hlt := by
        rw [List.getD_eq_getElem?_getD, hsome]
        rfl
      rw [hsome, hgetD]
    · intro h0 hge
      unfold zirAssociatedSrcHash
      rw [ite_eq_right (by omega : ¬ index < 0)]
      have hnone : names[index.toNat]? = none := List.getElem?_eq_none hge
      rw [hnone]
  · have hmem : ∀ (xs : List Str) (y : Str),
        y ∈ zirFilterNonempty xs ↔ y ∈ xs ∧ y ≠ [] := by
      intro xs y
      induction xs with
      | nil =>
          unfold zirFilterNonempty
          simp
      | cons z zs ih =>
          unfold zirFilterNonempty
          by_cases hz : z = []
          · rw [ite_eq_left hz, ih, hz]
            constructor
            · rintro ⟨hm, hne⟩
              exact ⟨List.mem_cons_of_mem [] hm, hne⟩
            · rintro ⟨hm, hne⟩
              rcases List.mem_cons.mp hm with h | h
              · exact absurd h hne
              · exact ⟨h, hne⟩
          · rw [ite_eq_right hz]
            simp only [List.mem_cons]
            rw [ih]
            constructor
            · rintro (rfl | ⟨hm, hne⟩)
              · exact ⟨Or.inl rfl, hz⟩
              · exact ⟨Or.inr hm, hne⟩
            · rintro ⟨hm, hne⟩
              rcases hm with rfl | hm
              · exact Or.inl rfl
              · exact Or.inr ⟨hm, hne⟩
    have hlen : ∀ xs : List Str,
        (zirFilterNonempty xs).length ≤ xs.length := by
      intro xs
      induction xs with
      | nil => simp [zirFilterNonempty]
      | cons z zs ih =>
          unfold zirFilterNonempty
          by_cases hz : z = []
          · rw [ite_eq_left hz]
            simp only [List.length_cons]
            omega
          · rw [ite_eq_right hz]
            simp only [List.length_cons]
            omega
    refine ⟨hlen names, ?_, ?_, by decide, by decide⟩
    · intro y hy
      exact ((hmem names y).mp hy).2
    · intro y
      exact hmem names y
  · have hdecl : ∀ (c : ZirDeclContents) (k n y : Str),
        y ∈ zirTypeDeclsFiltered c k n ↔
          y ∈ c.decls ∧
          isPrefix (k ++ [58]) y = true ∧
          (n = [] ∨
            isPrefix (S ":" ++ n).reverse y.reverse = true) := by
      intro c k n y
      unfold zirTypeDeclsFiltered zirHasPrefix zirHasSuffix
      rw [List.mem_filter]
      simp [Bool.and_eq_true, Bool.or_eq_true]
    refine ⟨hdecl contents kind name x, by decide, by decide, by decide,
      by decide, by decide⟩

end XDesign.Stdlib.CompatZigMoreD
