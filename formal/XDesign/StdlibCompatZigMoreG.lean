/-
  XDesign.Stdlib.CompatZigMoreG
  -----------------------------
  Lean 4 models and machine-checked contracts for pure subsets of five
  stdlib/ext modules not covered by the earlier StdlibZig* / CompatZig* /
  StdlibDebugFormats ledgers:

    * `stdlib/ext/compat-zig/zigparse.x`   — production recognizer dispatch
    * `stdlib/ext/compat-zig/zigiostub.x`  — I/O stub family tables/outcomes
    * `stdlib/ext/compat-zig/zigplatapi.x` — TOS, Mach-O, ELF hash, path
      normalization, GUID format/parse, COFF alignment, C signal helpers
    * `stdlib/ext/debug/zigdebug.x`        — trace, coverage, safety-lock state,
      DWARF expression writer encoders
    * `stdlib/ext/debug/zigdebug2.x`       — nearest-symbol resolution, section
      unwinding guard, unwind VM rows, instruction read, PDB reads/pow2/state

  Conventions
  * Tag, op and symbol names use Lean `String`; byte/text payloads are
    `List Nat` (`Str`/`Bytes`) code-unit lists; `S "..."` maps a Lean string
    literal to code units.
  * X `integer` values are `Int`; nonnegative masks, lengths, counts, and
    byte/sleb positive inputs use `Nat`.
  * Mutable records and loops are modelled functionally.
  * Only Lean core (`Init`) is imported.  No Mathlib and no proof
    placeholders, custom axioms, native evaluation, list mutation, or
    split-if tactics.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreG

abbrev Str := List Nat
abbrev Bytes := List Nat

def S (s : String) : Str := s.toList.map Char.toNat

/-! ## zigparse.x — production recognizer dispatch -/

abbrev Tag := String
abbrev Tokens := List Tag

def zpHasTag (tokens : Tokens) (tag : Tag) : Bool := decide (tag ∈ tokens)
def zpHasAny (tokens : Tokens) (tags : List Tag) : Bool := tags.any (fun t => zpHasTag tokens t)
def zpIsIdentOrLiteral (tag : Tag) : Bool :=
  decide (tag = "identifier" ∨ tag = "builtin" ∨ tag = "number_literal" ∨
    tag = "string_literal" ∨ tag = "char_literal" ∨ tag = "keyword_true" ∨
    tag = "keyword_false" ∨ tag = "keyword_null" ∨ tag = "keyword_undefined" ∨
    tag = "keyword_anytype")

structure ZigParseMatch where
  production : Tag
  matched : Bool
  tokenCount : Nat
  firstTag : Tag
  deriving Repr, DecidableEq

def zpFirstTag (tokens : Tokens) : Tag :=
  match tokens with | [] => "eof" | t :: _ => t

def zpRecognize (tokens : Tokens) (balanced : Bool) (production : Tag) : ZigParseMatch :=
  let first := zpFirstTag tokens
  let matched : Bool :=
    if production = "parseRoot" then balanced
    else if tokens.length = 0 then false
    else if !balanced then false
    else if production = "parseIfExpr" ∨ production = "parseIfPrefix" ∨
        production = "parseIfStatement" ∨ production = "parseIfTypeExpr" then
      zpHasTag tokens "keyword_if"
    else if production = "parseWhileExpr" ∨ production = "parseWhilePrefix" ∨
        production = "parseWhileStatement" ∨ production = "parseWhileTypeExpr" ∨
        production = "parseWhileContinueExpr" then
      zpHasTag tokens "keyword_while"
    else if production = "parseForExpr" ∨ production = "parseForPrefix" ∨
        production = "parseForStatement" ∨ production = "parseForTypeExpr" ∨
        production = "parseForArgumentsList" ∨ production = "parseForItem" then
      zpHasTag tokens "keyword_for"
    else if production = "parseSwitchExpr" ∨ production = "parseSwitchProng" ∨
        production = "parseSwitchProngList" ∨ production = "parseSwitchCase" ∨
        production = "parseSwitchItem" then
      zpHasTag tokens "keyword_switch"
    else if production = "parseAsmExpr" ∨ production = "parseAsmClobbers" ∨
        production = "parseAsmInput" ∨ production = "parseAsmInputItem" ∨
        production = "parseAsmInputList" ∨ production = "parseAsmOutput" ∨
        production = "parseAsmOutputItem" ∨ production = "parseAsmOutputList" then
      zpHasTag tokens "keyword_asm"
    else if production = "parseFnProto" ∨ production = "parseFnCallArguments" then
      if production = "parseFnProto" then zpHasTag tokens "keyword_fn"
      else zpHasTag tokens "l_paren" && zpHasTag tokens "r_paren"
    else if production = "parseParamDecl" ∨ production = "parseParamDeclList" ∨
        production = "parseParamDeclListRest" ∨ production = "parseParamType" ∨
        production = "parsePtrPayload" ∨ production = "parsePtrIndexPayload" ∨
        production = "parsePtrListPayload" ∨ production = "parsePayload" then
      zpHasTag tokens "pipe" ∨ zpHasTag tokens "colon" ∨ first = "identifier"
    else if production = "parseContainerDecl" ∨ production = "parseContainerDeclPrefix" ∨
        production = "parseContainerType" ∨ production = "parseContainerTypeAuto" ∨
        production = "parseContainerTypeKind" ∨ production = "parseContainerMembers" ∨
        production = "parseContainerMembersRest" ∨ production = "parseContainerField" then
      zpHasAny tokens ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque", "l_brace"]
    else if production = "parseComptimeDecl" then zpHasTag tokens "keyword_comptime"
    else if production = "parseTestDecl" then zpHasTag tokens "keyword_test"
    else if production = "parseErrorSetDecl" ∨ production = "parseErrorUnionExpr" then
      zpHasTag tokens "keyword_error" ∨ zpHasTag tokens "bang"
    else if production = "parseGlobalVarDecl" ∨ production = "parseVarDeclProto" then
      zpHasAny tokens ["keyword_const", "keyword_var"]
    else if production = "parseVarAssignStatement" then
      zpHasTag tokens "equal" ∨
        zpHasAny tokens ["plus_equal", "minus_equal", "asterisk_equal", "slash_equal"]
    else if production = "parseBlock" ∨ production = "parseBlockExpr" ∨
        production = "parseBlockExprPrefix" ∨ production = "parseBlockExprStatement" ∨
        production = "parseBlockStatement" ∨ production = "parseInitList" ∨
        production = "parseStructInit" ∨ production = "parseStructInitDot" ∨
        production = "parseStructInitDotTwo" ∨ production = "parseStructInitOne" ∨
        production = "parseCurlySuffixExpr" then
      zpHasAny tokens ["l_brace", "r_brace", "period"]
    else if production = "parseBlockLabel" ∨ production = "parseBreakLabel" ∨
        production = "parseLabeledStatement" ∨ production = "parseLabeledTypeExpr" then
      zpHasTag tokens "colon" ∨ zpHasTag tokens "keyword_break"
    else if production = "parseAddrSpace" then zpHasTag tokens "keyword_addrspace"
    else if production = "parseCallConv" then zpHasTag tokens "keyword_callconv"
    else if production = "parseLinkSection" then zpHasTag tokens "keyword_linksection"
    else if production = "parseBitAlign" ∨ production = "parseByteAlign" ∨
        production = "parsePtrMod" ∨ production = "parsePtrMods" ∨
        production = "parseSinglePtrMods" then
      zpHasAny tokens ["keyword_align", "keyword_const", "keyword_volatile",
        "keyword_allowzero", "keyword_addrspace", "keyword_linksection"]
    else if production = "parseArrayTypeStart" ∨ production = "parseSliceTypeStart" ∨
        production = "parseManyPtrTypeStart" ∨ production = "parseSinglePtrTypeStart" ∨
        production = "parsePtrType" ∨ production = "parsePtrTypeAligned" ∨
        production = "parsePtrTypeBitRange" ∨ production = "parsePtrTypeSentinel" then
      zpHasAny tokens ["l_bracket", "asterisk", "question_mark"]
    else if production = "parseGroupedExpr" then
      zpHasTag tokens "l_paren" && zpHasTag tokens "r_paren"
    else if production = "parseIdentifierList" then first = "identifier"
    else if production = "parseExprList" then
      (tokens.length > 0 && !zpHasTag tokens "r_brace") || zpHasTag tokens "comma"
    else if production = "parseFieldInit" then
      zpHasTag tokens "period" && zpHasTag tokens "equal"
    else if production = "parseAdditionOp" ∨ production = "parseAdditionOpTok" then
      zpHasAny tokens ["plus", "minus", "plus_percent", "minus_percent", "plus_pipe", "minus_pipe", "plus_plus"]
    else if production = "parseMultiplyOp" ∨ production = "parseMultiplyOpTok" then
      zpHasAny tokens ["asterisk", "slash", "percent", "asterisk_percent", "asterisk_pipe", "keyword_and"]
    else if production = "parseBitShiftOp" ∨ production = "parseBitShiftOpTok" then
      zpHasAny tokens ["angle_bracket_angle_bracket_left", "angle_bracket_angle_bracket_right",
        "angle_bracket_angle_bracket_left_pipe", "angle_bracket_angle_bracket_left_pipe_equal"]
    else if production = "parseBitwiseOp" ∨ production = "parseBitwiseOpTok" ∨ production = "parseBitwiseExpr" then
      zpHasAny tokens ["ampersand", "pipe", "caret", "keyword_and", "keyword_or"]
    else if production = "parseCompareOp" ∨ production = "parseCompareOpTok" ∨ production = "parseCompareExpr" then
      zpHasAny tokens ["equal_equal", "bang_equal", "angle_bracket_left", "angle_bracket_right",
        "angle_bracket_left_equal", "angle_bracket_right_equal"]
    else if production = "parseAndOp" ∨ production = "parseBoolAndExpr" then
      zpHasTag tokens "keyword_and"
    else if production = "parseOrOp" ∨ production = "parseBoolOrExpr" then
      zpHasTag tokens "keyword_or"
    else if production = "parseAssignOp" ∨ production = "parseAssignExpr" ∨
        production = "parseSingleAssignExpr" then
      zpHasAny tokens ["equal", "plus_equal", "minus_equal", "asterisk_equal", "slash_equal",
        "ampersand_equal", "pipe_equal", "caret_equal", "percent_equal"]
    else if production = "parseSuffixExpr" ∨ production = "parseSuffixOp" ∨
        production = "parseSuffixOpPrefix" ∨ production = "parseContainerDeclTwo" then
      zpHasAny tokens ["period", "l_paren", "l_bracket", "l_brace"]
    else if production = "parsePrimaryExpr" ∨ production = "parsePrimaryTypeExpr" then
      zpIsIdentOrLiteral first ||
        zpHasAny tokens ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque",
          "keyword_fn", "keyword_error", "keyword_asm", "l_paren"]
    else if production = "parsePrefixExpr" ∨ production = "parsePrefixOp" ∨
        production = "parsePrefixTypeOp" ∨ production = "parsePrefixTypeOpPrefix" then
      zpHasAny tokens ["bang", "minus", "tilde", "ampersand", "question_mark", "asterisk",
        "keyword_try", "keyword_comptime", "keyword_volatile", "keyword_allowzero",
        "keyword_anyframe", "keyword_nosuspend"]
    else if production = "parseStatement" ∨ production = "parseStatementPrefix" ∨
        production = "parseDecl" ∨ production = "parseDeclPrefix" then
      zpHasAny tokens ["keyword_const", "keyword_var", "keyword_fn", "keyword_pub",
        "keyword_export", "keyword_extern", "keyword_comptime", "keyword_test",
        "keyword_defer", "keyword_errdefer", "keyword_return", "keyword_break",
        "keyword_continue", "keyword_while", "keyword_for", "keyword_if", "keyword_switch",
        "keyword_unreachable", "keyword_asm", "identifier"]
    else if production = "parseContainerDeclArg" then
      zpHasTag tokens "l_paren" ∨ zpHasTag tokens "identifier"
    else if production = "parseContainerDeclRoot" then
      zpHasAny tokens ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque"] ∨
        first = "identifier"
    else if production = "parseContainerField" then
      zpHasTag tokens "colon" ∨ first = "identifier"
    else if production = "parseArrayType" ∨ production = "parseArrayTypeSentinel" then
      zpHasTag tokens "l_bracket" && zpHasTag tokens "r_bracket"
    else if production = "parseSlice" ∨ production = "parseSliceOpen" ∨
        production = "parseSliceSentinel" then
      zpHasTag tokens "l_bracket" && zpHasTag tokens "r_bracket"
    else if production = "parseAssignDestructure" then
      zpHasAny tokens ["period", "equal", "comma"]
    else if production = "parseBuiltinCallParams" then
      zpHasTag tokens "builtin" && zpHasTag tokens "l_paren"
    else if production = "parseCallexpr" then zpHasTag tokens "l_paren"
    else if production = "parseExpr" ∨ production = "parseExprPrefix" ∨
        production = "parseTypeExpr" ∨ production = "parseErrorUnionExpr" then
      tokens.length > 0
    else
      zpHasAny tokens ["identifier", "number_literal", "string_literal", "keyword_const",
        "keyword_var", "keyword_fn", "keyword_struct", "l_paren", "l_brace", "l_bracket",
        "plus", "asterisk", "equal", "period", "colon", "comma", "pipe", "builtin"]
  { production := production, matched := matched, tokenCount := tokens.length, firstTag := first }

theorem zpRecognize_fields (tokens : Tokens) (balanced : Bool) (production : Tag) :
    let r := zpRecognize tokens balanced production
    r.production = production ∧ r.tokenCount = tokens.length ∧
      r.firstTag = zpFirstTag tokens := by
  unfold zpRecognize
  exact ⟨rfl, rfl, rfl⟩

theorem zpRecognize_root (tokens : Tokens) (balanced : Bool) :
    (zpRecognize tokens balanced "parseRoot").matched = balanced := by
  unfold zpRecognize
  simp

theorem zpRecognize_rejects :
    (∀ (tokens : Tokens) (balanced : Bool) (production : Tag),
      production ≠ "parseRoot" → tokens = [] →
      (zpRecognize tokens balanced production).matched = false) ∧
    (∀ (tokens : Tokens) (balanced : Bool) (production : Tag),
      production ≠ "parseRoot" → tokens.length ≠ 0 → balanced = false →
      (zpRecognize tokens balanced production).matched = false) := by
  constructor
  · intro tokens balanced production hp hn
    unfold zpRecognize
    simp [hp, hn]
  · intro tokens balanced production hp hn hb
    unfold zpRecognize
    simp [hp, hn, hb]

theorem zpRecognize_keywords (tokens : Tokens) (hn : tokens.length ≠ 0)
    (hbal : balanced = true) :
    (∀ production, (production = "parseIfExpr" ∨ production = "parseIfPrefix" ∨
        production = "parseIfStatement" ∨ production = "parseIfTypeExpr") →
      (zpRecognize tokens balanced production).matched = zpHasTag tokens "keyword_if") ∧
    (∀ production, (production = "parseWhileExpr" ∨ production = "parseWhilePrefix" ∨
        production = "parseWhileStatement" ∨ production = "parseWhileTypeExpr" ∨
        production = "parseWhileContinueExpr") →
      (zpRecognize tokens balanced production).matched = zpHasTag tokens "keyword_while") ∧
    (∀ production, (production = "parseForExpr" ∨ production = "parseForPrefix" ∨
        production = "parseForStatement" ∨ production = "parseForTypeExpr" ∨
        production = "parseForArgumentsList" ∨ production = "parseForItem") →
      (zpRecognize tokens balanced production).matched = zpHasTag tokens "keyword_for") ∧
    (∀ production, (production = "parseSwitchExpr" ∨ production = "parseSwitchProng" ∨
        production = "parseSwitchProngList" ∨ production = "parseSwitchCase" ∨
        production = "parseSwitchItem") →
      (zpRecognize tokens balanced production).matched = zpHasTag tokens "keyword_switch") ∧
    (∀ production, (production = "parseAsmExpr" ∨ production = "parseAsmClobbers" ∨
        production = "parseAsmInput" ∨ production = "parseAsmInputItem" ∨
        production = "parseAsmInputList" ∨ production = "parseAsmOutput" ∨
        production = "parseAsmOutputItem" ∨ production = "parseAsmOutputList") →
      (zpRecognize tokens balanced production).matched = zpHasTag tokens "keyword_asm") := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro production hp
    rcases hp with rfl | rfl | rfl | rfl <;> (unfold zpRecognize; simp [hn, hbal])
  · intro production hp
    rcases hp with rfl | rfl | rfl | rfl | rfl <;> (unfold zpRecognize; simp [hn, hbal])
  · intro production hp
    rcases hp with rfl | rfl | rfl | rfl | rfl | rfl <;> (unfold zpRecognize; simp [hn, hbal])
  · intro production hp
    rcases hp with rfl | rfl | rfl | rfl | rfl <;> (unfold zpRecognize; simp [hn, hbal])
  · intro production hp
    rcases hp with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> (unfold zpRecognize; simp [hn, hbal])

theorem zpRecognize_fn (tokens : Tokens) (hn : tokens.length ≠ 0) (hbal : balanced = true) :
    (zpRecognize tokens balanced "parseFnProto").matched = zpHasTag tokens "keyword_fn" ∧
    (zpRecognize tokens balanced "parseFnCallArguments").matched =
      (zpHasTag tokens "l_paren" && zpHasTag tokens "r_paren") := by
  unfold zpRecognize
  simp [hn, hbal]

theorem zpRecognize_params_container (tokens : Tokens) (hn : tokens.length ≠ 0)
    (hbal : balanced = true) :
    (zpRecognize tokens balanced "parseParamDecl").matched =
      (zpHasTag tokens "pipe" ∨ zpHasTag tokens "colon" ∨
        zpFirstTag tokens = "identifier") ∧
    (zpRecognize tokens balanced "parseContainerDecl").matched =
      zpHasAny tokens ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque", "l_brace"] := by
  unfold zpRecognize
  simp [hn, hbal]

theorem zpRecognize_errorUnion_priority (tokens : Tokens) (hn : tokens.length ≠ 0)
    (hbal : balanced = true) :
    (zpRecognize tokens balanced "parseErrorUnionExpr").matched =
      (zpHasTag tokens "keyword_error" ∨ zpHasTag tokens "bang") ∧
    (zpRecognize ["identifier"] true "parseErrorUnionExpr").matched = false ∧
    (zpRecognize ["bang"] true "parseErrorUnionExpr").matched = true := by
  refine ⟨?_, by decide, by decide⟩
  unfold zpRecognize
  simp [hn, hbal]

theorem zpRecognize_containerField_quirk (tokens : Tokens) (hn : tokens.length ≠ 0)
    (hbal : balanced = true) :
    (zpRecognize tokens balanced "parseContainerField").matched =
      zpHasAny tokens ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque", "l_brace"] ∧
    (zpRecognize ["colon"] true "parseContainerField").matched = false ∧
    (zpRecognize ["identifier"] true "parseContainerField").matched = false ∧
    (zpRecognize ["keyword_struct"] true "parseContainerField").matched = true := by
  refine ⟨?_, by decide, by decide, by decide⟩
  unfold zpRecognize
  simp [hn, hbal]

theorem zpRecognize_expr_fallback (tokens : Tokens) (hn : tokens.length ≠ 0)
    (hbal : balanced = true) :
    (zpRecognize tokens balanced "parseExpr").matched = true ∧
    (zpRecognize tokens balanced "parseExprPrefix").matched = true ∧
    (zpRecognize tokens balanced "parseTypeExpr").matched = true ∧
    (zpRecognize [] true "parseExpr").matched = false := by
  have hpos : 0 < tokens.length := by omega
  refine ⟨?_, ?_, ?_, by decide⟩
  · unfold zpRecognize; simp [hpos, hn, hbal]
  · unfold zpRecognize; simp [hpos, hn, hbal]
  · unfold zpRecognize; simp [hpos, hn, hbal]

/-! ## zigiostub.x — stub family tables and outcomes -/

def zgiFailingOps : List String := [
  "failing", "failingClockResolution", "failingConcurrent", "failingDirAccess",
  "failingDirCreateDir", "failingDirCreateDirPath", "failingDirCreateDirPathOpen", "failingDirCreateFile",
  "failingDirCreateFileAtomic", "failingDirDeleteDir", "failingDirDeleteFile", "failingDirHardLink",
  "failingDirOpenDir", "failingDirOpenFile", "failingDirReadLink", "failingDirRealPath",
  "failingDirRealPathFile", "failingDirRename", "failingDirRenamePreserve", "failingDirSetFileOwner",
  "failingDirSetFilePermissions", "failingDirSetOwner", "failingDirSetPermissions", "failingDirStat",
  "failingDirStatFile", "failingDirSymLink", "failingFileDowngradeLock", "failingFileHardLink",
  "failingFileLength", "failingFileLock", "failingFileMemoryMapCreate", "failingFileReadPositional",
  "failingFileRealPath", "failingFileSeekBy", "failingFileSeekTo", "failingFileSetLength",
  "failingFileSetOwner", "failingFileSetPermissions", "failingFileStat", "failingFileSync",
  "failingFileTryLock", "failingFileWritePositional", "failingGroupConcurrent", "failingInheritParentDir",
  "failingInheritParentFile", "failingNetAccept", "failingNetBindIp", "failingNetConnectIp",
  "failingNetConnectUnix", "failingNetInterfaceNameResolve", "failingNetListenIp", "failingNetListenUnix",
  "failingNetLookup", "failingNetShutdown", "failingNetSocketCreatePair", "failingNetWriteFile",
  "failingOperate", "failingProcessCurrentPath", "failingProcessExecutableOpen", "failingProcessExecutablePath",
  "failingProcessReplace", "failingProcessSetCurrentDir", "failingProcessSetCurrentPath", "failingProcessSpawn",
  "failingProgressParentFile", "failingRandomSecure"
]

def zgiNoOps : List String := [
  "noAsync", "noCrashHandler", "noDirRead", "noDirSetTimestamps",
  "noFileSetTimestamps", "noFileWriteFilePositional", "noFileWriteFileStreaming", "noFutexWait",
  "noFutexWaitUncancelable", "noFutexWake", "noGroupAsync", "noNow",
  "noRandom", "noSleep", "noTryLockStderr"
]

def zgiUnreachableOps : List String := [
  "unreachableAwait", "unreachableBatchAwaitAsync", "unreachableBatchAwaitConcurrent", "unreachableBatchCancel",
  "unreachableCancel", "unreachableCheckCancel", "unreachableChildKill", "unreachableChildWait",
  "unreachableDirClose", "unreachableFileClose", "unreachableFileEnableAnsiEscapeCodes", "unreachableFileIsTty",
  "unreachableFileMemoryMapDestroy", "unreachableFileMemoryMapRead", "unreachableFileMemoryMapSetLength", "unreachableFileMemoryMapWrite",
  "unreachableFileSupportsAnsiEscapeCodes", "unreachableFileUnlock", "unreachableGroupAwait", "unreachableGroupCancel",
  "unreachableLockStderr", "unreachableNetClose", "unreachableNetInterfaceName", "unreachableRecancel",
  "unreachableSwapCancelProtection", "unreachableUnlockStderr"
]

structure IoError where
  kind : String
  message : String
  deriving DecidableEq, Repr

inductive IoResult (α : Type) where
  | ok (value : α)
  | err (error : IoError)
  deriving DecidableEq, Repr

inductive IoStubKind where
  | failing
  | no
  | unreachable
  deriving DecidableEq, Repr

inductive IoStubCall where
  | failResult (name : String)
  | unreachable (message : String)
  deriving DecidableEq, Repr

def zgiFailResult (name : String) : IoResult Unit :=
  .err ⟨"unsupported", "std.Io backend: " ++ name⟩

def zgiAllOps : List String :=
  zgiFailingOps ++ zgiNoOps ++ zgiUnreachableOps

def zgiClassify (op : String) : Option IoStubKind :=
  if op ∈ zgiFailingOps then some .failing
  else if op ∈ zgiNoOps then some .no
  else if op ∈ zgiUnreachableOps then some .unreachable
  else none

def zgiUnreachableMessage (op : String) : String :=
  "unreachable: std.Io " ++ op

def zgiCallOf (op : String) : Option IoStubCall :=
  match zgiClassify op with
  | some .failing => some (.failResult op)
  | some .no => some (.failResult op)
  | some .unreachable => some (.unreachable (zgiUnreachableMessage op))
  | none => none

theorem zgiFailResult_spec (name : String) :
    zgiFailResult name = .err ⟨"unsupported", "std.Io backend: " ++ name⟩ ∧
    (∀ v, zgiFailResult name ≠ .ok v) := by
  constructor
  · rfl
  · intro v h; cases h

theorem zgiTables_lengths :
    zgiFailingOps.length = 66 ∧ zgiNoOps.length = 15 ∧
      zgiUnreachableOps.length = 26 ∧ zgiAllOps.length = 107 := by
  decide

theorem zgiTables_disjoint :
    zgiAllOps.Nodup ∧
    (∀ op, op ∈ zgiFailingOps → op ∉ zgiNoOps ∧ op ∉ zgiUnreachableOps) ∧
    (∀ op, op ∈ zgiNoOps → op ∉ zgiFailingOps ∧ op ∉ zgiUnreachableOps) ∧
    (∀ op, op ∈ zgiUnreachableOps → op ∉ zgiFailingOps ∧ op ∉ zgiNoOps) := by
  have hN : (zgiFailingOps ++ zgiNoOps ++ zgiUnreachableOps).Nodup := by decide
  have h1 := List.nodup_append.mp hN
  have h2 := List.nodup_append.mp h1.1
  refine ⟨hN, ?_, ?_, ?_⟩
  · intro op hf
    constructor
    · intro hn
      exact h2.2.2 op hf op hn rfl
    · intro hu
      exact h1.2.2 op (List.mem_append_left _ hf) op hu rfl
  · intro op hn
    constructor
    · intro hf
      exact h2.2.2 op hf op hn rfl
    · intro hu
      exact h1.2.2 op (List.mem_append_right _ hn) op hu rfl
  · intro op hu
    constructor
    · intro hf
      exact h1.2.2 op (List.mem_append_left _ hf) op hu rfl
    · intro hn
      exact h1.2.2 op (List.mem_append_right _ hn) op hu rfl

theorem zgiClassify_laws :
    (∀ op, op ∈ zgiFailingOps → zgiClassify op = some .failing) ∧
    (∀ op, op ∈ zgiNoOps → zgiClassify op = some .no) ∧
    (∀ op, op ∈ zgiUnreachableOps → zgiClassify op = some .unreachable) ∧
    (∀ op, op ∉ zgiFailingOps → op ∉ zgiNoOps → op ∉ zgiUnreachableOps →
      zgiClassify op = none) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro op h
    unfold zgiClassify
    simp [h]
  · intro op h
    have hd := zgiTables_disjoint.2.2.1 op h
    unfold zgiClassify
    simp [hd.1, h]
  · intro op h
    have hd := zgiTables_disjoint.2.2.2 op h
    unfold zgiClassify
    simp [hd.1, hd.2, h]
  · intro op hf hn hu
    unfold zgiClassify
    simp [hf, hn, hu]

theorem zgiCallOf_laws :
    (∀ op, (op ∈ zgiFailingOps ∨ op ∈ zgiNoOps) →
      zgiCallOf op = some (.failResult op)) ∧
    (∀ op, op ∈ zgiUnreachableOps →
      zgiCallOf op = some (.unreachable ("unreachable: std.Io " ++ op))) := by
  constructor
  · intro op h
    rcases h with h | h
    · unfold zgiCallOf
      rw [zgiClassify_laws.1 op h]
    · unfold zgiCallOf
      rw [zgiClassify_laws.2.1 op h]
  · intro op h
    simp [zgiCallOf, zgiUnreachableMessage, zgiClassify_laws.2.2.1 op h]

def zgiPrefixNat : List Nat → List Nat → Bool
  | [], _ => true
  | _ :: _, [] => false
  | p :: ps, c :: cs => (p == c) && zgiPrefixNat ps cs

def zgiStarts (pre s : String) : Bool :=
  zgiPrefixNat (pre.toList.map Char.toNat) (s.toList.map Char.toNat)

theorem zgiPrefixes_examples :
    (zgiFailingOps.all (fun op => zgiStarts "failing" op)) = true ∧
    (zgiNoOps.all (fun op => zgiStarts "no" op)) = true ∧
    (zgiUnreachableOps.all (fun op => zgiStarts "unreachable" op)) = true ∧
    "failingDirAccess" ∈ zgiFailingOps ∧
    "noAsync" ∈ zgiNoOps ∧
    "unreachableAwait" ∈ zgiUnreachableOps ∧
    "failingFoo" ∉ zgiAllOps ∧ "noSuch" ∉ zgiAllOps ∧
    "unreachableFoo" ∉ zgiAllOps := by
  decide

/-! ## zigplatapi.x — platform helper subset -/


-- IPTOS
def platIptosTos (v : Nat) : Nat := v &&& 255
def platIptosPrec (v : Nat) : Nat := (v >>> 5) &&& 7

theorem platIptos_laws (v : Nat) :
    platIptosTos v < 256 ∧ platIptosPrec v < 8 ∧
    platIptosTos 231 = 231 ∧ platIptosPrec 231 = 7 ∧
    platIptosTos 256 = 0 ∧ platIptosPrec 256 = 0 ∧
    platIptosPrec 31 = 0 := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide⟩
  · unfold platIptosTos
    rw [show (255 : Nat) = 2 ^ 8 - 1 from by decide, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (by decide)
  · unfold platIptosPrec
    rw [show (7 : Nat) = 2 ^ 3 - 1 from by decide, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (by decide)

-- Mach-O section helpers
def platMachoTypeFlags (flags : Nat) : Nat := flags &&& 255
def platMachoAttrFlags (flags : Nat) : Nat := flags &&& 4294967040
def platMachoIsCode (flags : Nat) : Bool :=
  let attr := platMachoAttrFlags flags
  decide ((attr &&& 2147483648) ≠ 0) || decide ((attr &&& 1024) ≠ 0)
def platMachoIsDebug (flags : Nat) : Bool :=
  decide ((platMachoAttrFlags flags &&& 33554432) ≠ 0)
def platMachoIsSymbolStubs (flags : Nat) : Bool :=
  decide ((flags &&& 255) = 8)
def platMachoIsDontDeadStrip (flags : Nat) : Bool :=
  decide ((platMachoAttrFlags flags &&& 268435456) ≠ 0)
def platMachoIsDontDeadStripIfRefsLive (flags : Nat) : Bool :=
  decide ((platMachoAttrFlags flags &&& 134217728) ≠ 0)
def platMachoSegmentWriteable (initprot : Nat) : Bool :=
  decide ((initprot &&& 2) ≠ 0)

theorem platMachoSection_laws (flags initprot : Nat) :
    (platMachoIsCode flags = true ↔
      ((platMachoAttrFlags flags &&& 2147483648) ≠ 0 ∨
        (platMachoAttrFlags flags &&& 1024) ≠ 0)) ∧
    (platMachoIsDebug flags = true ↔
      (platMachoAttrFlags flags &&& 33554432) ≠ 0) ∧
    (platMachoIsSymbolStubs flags = true ↔ (flags &&& 255) = 8) ∧
    (platMachoIsDontDeadStrip flags = true ↔
      (platMachoAttrFlags flags &&& 268435456) ≠ 0) ∧
    (platMachoIsDontDeadStripIfRefsLive flags = true ↔
      (platMachoAttrFlags flags &&& 134217728) ≠ 0) ∧
    (platMachoSegmentWriteable initprot = true ↔ (initprot &&& 2) ≠ 0) ∧
    platMachoIsCode 2147483648 = true ∧
    platMachoIsCode 1024 = true ∧
    platMachoIsCode 0 = false ∧
    platMachoIsDebug 33554432 = true ∧
    platMachoIsSymbolStubs 8 = true ∧
    platMachoIsDontDeadStrip 268435456 = true ∧
    platMachoIsDontDeadStripIfRefsLive 134217728 = true ∧
    platMachoSegmentWriteable 2 = true ∧
    platMachoSegmentWriteable 0 = false := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide⟩
  · unfold platMachoIsCode; simp [Bool.or_eq_true]
  · unfold platMachoIsDebug; simp
  · unfold platMachoIsSymbolStubs; simp
  · unfold platMachoIsDontDeadStrip; simp
  · unfold platMachoIsDontDeadStripIfRefsLive; simp
  · unfold platMachoSegmentWriteable; simp

-- ELF traditional hash
def platElfH1 (h code : Nat) : Nat := ((h <<< 4) + code) &&& 4294967295
def platElfG (h code : Nat) : Nat := platElfH1 h code &&& 4026531840
def platElfHashStep (h code : Nat) : Nat :=
  (platElfH1 h code &&& 268435455) ^^^ (platElfG h code >>> 24)
def platElfHashAux (h : Nat) (s : Bytes) : Nat := s.foldl platElfHashStep h
def platElfHash (s : Bytes) : Nat := platElfHashAux 0 s

theorem platElfHash_step_lt (h code : Nat) : platElfHashStep h code < 2 ^ 28 := by
  unfold platElfHashStep
  have hx : (platElfH1 h code &&& 268435455) < 2 ^ 28 :=
    Nat.and_lt_two_pow _ (by decide : 268435455 < 2 ^ 28)
  have hy : (platElfG h code >>> 24) < 2 ^ 28 := by
    have hg : platElfG h code < 2 ^ 32 :=
      Nat.and_lt_two_pow _ (by decide : 4026531840 < 2 ^ 32)
    rw [Nat.shiftRight_eq_div_pow]
    have hpow : (2 : Nat) ^ 8 * 2 ^ 24 = 2 ^ 32 := by decide
    have hdiv : platElfG h code / 2 ^ 24 < 2 ^ 8 := by
      apply Nat.div_lt_of_lt_mul
      rw [hpow]
      exact hg
    have hle : (2 : Nat) ^ 8 ≤ 2 ^ 28 := by decide
    omega
  exact Nat.xor_lt_two_pow hx hy

theorem platElfHashAux_append (h : Nat) (xs ys : Bytes) :
    platElfHashAux h (xs ++ ys) = platElfHashAux (platElfHashAux h xs) ys := by
  unfold platElfHashAux
  rw [List.foldl_append]

theorem platElfHash_laws (s : Bytes) :
    platElfHash s < 2 ^ 28 ∧
    platElfHash [] = 0 ∧
    platElfHash [97] = 97 ∧
    platElfHash [97, 98] = 1650 := by
  have hAll : ∀ (l : Bytes) (h0 : Nat), h0 < 2 ^ 28 →
      platElfHashAux h0 l < 2 ^ 28 := by
    intro l
    induction l with
    | nil =>
        intro h0 hh
        unfold platElfHashAux
        simpa using hh
    | cons c cs ih =>
        intro h0 hh
        unfold platElfHashAux
        rw [List.foldl_cons]
        exact ih (platElfHashStep h0 c) (platElfHash_step_lt h0 c)
  refine ⟨?_, by decide, by decide, by decide⟩
  unfold platElfHash
  exact hAll s 0 (by decide)

/-! ### zigplatapi.x — remove_dot_dirs normalization -/

abbrev Seg := List Nat

def rddClean (seg : Seg) : Prop := seg ≠ [] ∧ seg ≠ [46] ∧ seg ≠ [46, 46]

def rddNormAux : List Seg → List Seg → List Seg
  | [], revOut => revOut.reverse
  | part :: rest, revOut =>
      if part = [] ∨ part = [46] then rddNormAux rest revOut
      else if part = [46, 46] then
        match revOut with
        | [] => rddNormAux rest []
        | _ :: tl => rddNormAux rest tl
      else rddNormAux rest (part :: revOut)

def rddNorm (segs : List Seg) : List Seg := rddNormAux segs []

theorem rddNorm_laws (segs : List Seg) :
    (∀ x ∈ rddNorm segs, rddClean x) ∧
    (rddNorm segs).length ≤ segs.length ∧
    rddNorm (rddNorm segs) = rddNorm segs := by
  have hAuxClean (rest : List Seg) (revOut : List Seg)
      (hout : ∀ x ∈ revOut, rddClean x) :
      ∀ x ∈ rddNormAux rest revOut, rddClean x := by
    induction rest generalizing revOut with
    | nil =>
        intro x hx
        unfold rddNormAux at hx
        rw [List.mem_reverse] at hx
        exact hout x hx
    | cons part rest ih =>
        intro x hx
        unfold rddNormAux at hx
        by_cases h1 : part = [] ∨ part = [46]
        · rw [ite_eq_left h1] at hx
          exact ih revOut hout x hx
        · rw [ite_eq_right h1] at hx
          by_cases h2 : part = [46, 46]
          · rw [ite_eq_left h2] at hx
            cases revOut with
            | nil =>
                exact ih [] (by intro y hy; simp at hy) x hx
            | cons y ys =>
                exact ih ys (fun z hz => hout z (by simp [hz])) x hx
          · rw [ite_eq_right h2] at hx
            apply ih (part :: revOut) ?_ x hx
            intro y hy
            simp only [List.mem_cons] at hy
            rcases hy with rfl | hy
            · refine ⟨?_, ?_, ?_⟩
              · intro he; exact h1 (Or.inl he)
              · intro he; exact h1 (Or.inr he)
              · intro he; exact h2 he
            · exact hout y hy
  have hAuxLength (rest : List Seg) (revOut : List Seg) :
      (rddNormAux rest revOut).length ≤ revOut.length + rest.length := by
    induction rest generalizing revOut with
    | nil =>
        unfold rddNormAux
        simp [List.length_reverse]
    | cons part rest ih =>
        unfold rddNormAux
        by_cases h1 : part = [] ∨ part = [46]
        · rw [ite_eq_left h1]
          have h := ih revOut
          simp only [List.length_cons]
          omega
        · rw [ite_eq_right h1]
          by_cases h2 : part = [46, 46]
          · rw [ite_eq_left h2]
            cases revOut with
            | nil =>
                have h := ih []
                simp only [List.length_nil, Nat.zero_add] at h
                simp only [List.length_nil, List.length_cons]
                omega
            | cons y ys =>
                have h := ih ys
                simp only [List.length_cons]
                omega
          · rw [ite_eq_right h2]
            have h := ih (part :: revOut)
            simp only [List.length_cons] at h ⊢
            omega
  have hAuxCleanEq (rest : List Seg) (revOut : List Seg)
      (hclean : ∀ x ∈ rest, rddClean x) :
      rddNormAux rest revOut = revOut.reverse ++ rest := by
    induction rest generalizing revOut with
    | nil => simp [rddNormAux]
    | cons part rest ih =>
        have hp : rddClean part := hclean part (by simp)
        have hrest : ∀ x ∈ rest, rddClean x := fun x hx => hclean x (by simp [hx])
        have h1 : ¬ (part = [] ∨ part = [46]) := by
          intro h
          rcases h with h | h
          · exact hp.1 h
          · exact hp.2.1 h
        have h2 : ¬ part = [46, 46] := hp.2.2
        unfold rddNormAux
        rw [ite_eq_right h1, ite_eq_right h2]
        rw [ih (part :: revOut) hrest]
        rw [List.reverse_cons]
        simp [List.append_assoc]
  have hClean : ∀ x ∈ rddNorm segs, rddClean x :=
    hAuxClean segs [] (by intro y hy; simp at hy)
  have hLen : (rddNorm segs).length ≤ segs.length := by
    unfold rddNorm
    have h := hAuxLength segs []
    simpa using h
  refine ⟨hClean, hLen, ?_⟩
  unfold rddNorm at *
  rw [hAuxCleanEq (rddNormAux segs []) []
    (fun x hx => hAuxClean segs [] (by intro y hy; simp at hy) x hx)]
  simp

def rddJoin : List Seg → List Nat
  | [] => []
  | [x] => x
  | x :: y :: rest => x ++ [47] ++ rddJoin (y :: rest)

def platRemoveDotDirsPath (leading : Bool) (rawSegs : List Seg) : List Nat :=
  (if leading then [47] else []) ++ rddJoin (rddNorm rawSegs)

theorem platRemoveDotDirs_laws :
    (∀ segs, (platRemoveDotDirsPath true segs).head? = some 47) ∧
    rddNorm [[97], [], [46], [98], [46, 46], [99]] = [[97], [99]] ∧
    platRemoveDotDirsPath true [[97], [], [46], [98], [46, 46], [99]] = S "/a/c" ∧
    platRemoveDotDirsPath false [[97], [46, 46], [98]] = S "b" ∧
    platRemoveDotDirsPath false [[46, 46], [97]] = S "a" ∧
    platRemoveDotDirsPath true [[46, 46], [97]] = S "/a" ∧
    platRemoveDotDirsPath false [] = [] := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide, by decide⟩
  intro segs
  unfold platRemoveDotDirsPath
  simp

/-! ### zigplatapi.x — GUID format/parse, COFF alignment, C signal helpers -/


def hexDigitLower (n : Nat) : Nat := if n < 10 then 48 + n else 87 + n

def hexEncodeByte (b : Nat) : List Nat :=
  let x := b &&& 255
  [hexDigitLower (x / 16), hexDigitLower (x % 16)]

def hexEncodeBytes : List Nat → List Nat
  | [] => []
  | b :: bs => hexEncodeByte b ++ hexEncodeBytes bs

def guidFormat (payload : List Nat) : List Nat :=
  if payload.length ≠ 16 then []
  else
    let t := hexEncodeBytes payload
    t.take 8 ++ [45] ++ (t.drop 8).take 4 ++ [45] ++ (t.drop 12).take 4 ++
      [45] ++ (t.drop 16).take 4 ++ [45] ++ (t.drop 20).take 12

theorem platGuidFormat_laws :
    (∀ payload : List Nat, payload.length = 16 → (guidFormat payload).length = 36) ∧
    (∀ payload : List Nat, payload.length ≠ 16 → guidFormat payload = []) ∧
    guidFormat (List.range 16) =
      S "00010203-0405-0607-0809-0a0b0c0d0e0f" := by
  refine ⟨?_, ?_, by decide⟩
  · intro payload h
    have hEnc : ∀ (bs : List Nat), (hexEncodeBytes bs).length = 2 * bs.length := by
      intro bs
      induction bs with
      | nil => rfl
      | cons b bs ih =>
          simp [hexEncodeBytes, hexEncodeByte, ih]
          omega
    unfold guidFormat
    have hn : ¬ payload.length ≠ 16 := by omega
    rw [ite_eq_right hn]
    dsimp only
    have ht : (hexEncodeBytes payload).length = 32 := by rw [hEnc, h]
    simp [List.length_append, List.length_take, List.length_drop, ht]
  · intro payload h
    unfold guidFormat
    rw [ite_eq_left h]

-- parse subset
def dropLeadingBraces : List Nat → List Nat
  | [] => []
  | c :: cs => if c = 123 then dropLeadingBraces cs else c :: cs

def trimBraces (xs : List Nat) : List Nat :=
  dropLeadingBraces (dropLeadingBraces xs.reverse).reverse

def removeHyphens : List Nat → List Nat
  | [] => []
  | c :: cs => if c = 45 then removeHyphens cs else c :: removeHyphens cs

def hexValOpt (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else none

def hexDecode : List Nat → Option (List Nat)
  | [] => some []
  | a :: b :: rest =>
      match hexValOpt a, hexValOpt b with
      | some hi, some lo =>
          match hexDecode rest with
          | some bs => some ((hi * 16 + lo) :: bs)
          | none => none
      | _, _ => none
  | [_] => none

def guidParse (text : List Nat) : Except String (List Nat) :=
  let cleaned := removeHyphens (trimBraces text)
  if cleaned.length ≠ 32 then
    Except.error "zigplatapi.guid_parse: invalid GUID length"
  else
    match hexDecode cleaned with
    | some bs => Except.ok bs
    | none => Except.error "zigplatapi.guid_parse: invalid hex"

theorem platGuidParse_laws (text : List Nat) :
    (((removeHyphens (trimBraces text)).length ≠ 32) →
      guidParse text = Except.error "zigplatapi.guid_parse: invalid GUID length") ∧
    (((removeHyphens (trimBraces text)).length = 32 ∧
      (hexDecode (removeHyphens (trimBraces text))).isSome) →
      ∃ bs, hexDecode (removeHyphens (trimBraces text)) = some bs ∧
        guidParse text = Except.ok bs) ∧
    (((removeHyphens (trimBraces text)).length = 32 ∧
      hexDecode (removeHyphens (trimBraces text)) = none) →
      guidParse text = Except.error "zigplatapi.guid_parse: invalid hex") := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold guidParse
    rw [ite_eq_left h]
  · intro h
    rcases h with ⟨hlen, hsome⟩
    cases hdec : hexDecode (removeHyphens (trimBraces text)) with
    | none => simp [hdec] at hsome
    | some bs =>
        refine ⟨bs, rfl, ?_⟩
        unfold guidParse
        rw [ite_eq_right (by omega : ¬ (removeHyphens (trimBraces text)).length ≠ 32)]
        simp [hdec]
  · intro h
    rcases h with ⟨hlen, hnone⟩
    unfold guidParse
    rw [ite_eq_right (by omega : ¬ (removeHyphens (trimBraces text)).length ≠ 32)]
    simp [hnone]

-- COFF
def platCoffAlignAux : Nat → Nat → Option Nat
  | 0, n => if n ≤ 1 then some 1 else none
  | fuel + 1, n =>
      if n ≤ 1 then some 1
      else if n % 2 = 0 then
        match platCoffAlignAux fuel (n / 2) with
        | some r => some (1 + r)
        | none => none
      else some 1

def platCoffAlignFromBytes (n : Nat) : Option Nat :=
  if n = 0 then none else platCoffAlignAux (n + 1) n

def platCoffSizeLineNumber : Nat := 6
def platCoffSizeRelocation : Nat := 10
def platCoffSizeSymbol : Nat := 18
def platCoffSizeWeakExternal : Nat := 8

def platCoffStrtabRequired (name : List Nat) : Bool := decide (8 < name.length)

theorem platCoff_laws :
    platCoffSizeLineNumber = 6 ∧ platCoffSizeRelocation = 10 ∧
    platCoffSizeSymbol = 18 ∧ platCoffSizeWeakExternal = 8 ∧
    (∀ name : List Nat, platCoffStrtabRequired name = true ↔ 8 < name.length) ∧
    platCoffStrtabRequired [1, 2, 3, 4, 5, 6, 7, 8] = false ∧
    platCoffStrtabRequired [1, 2, 3, 4, 5, 6, 7, 8, 9] = true ∧
    platCoffAlignFromBytes 0 = none ∧
    platCoffAlignFromBytes 1 = some 1 ∧
    platCoffAlignFromBytes 2 = some 2 ∧
    platCoffAlignFromBytes 3 = some 1 ∧
    platCoffAlignFromBytes 4 = some 3 ∧
    platCoffAlignFromBytes 6 = some 2 ∧
    platCoffAlignFromBytes 8 = some 4 ∧
    platCoffAlignFromBytes 12 = some 3 := by
  refine ⟨rfl, rfl, rfl, rfl, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide⟩
  intro name
  unfold platCoffStrtabRequired
  simp

-- C signal helpers
def platCSigValid (sig : Nat) : Bool := decide (0 < sig ∧ sig ≤ 128)
def platCSigIdx (sig : Nat) : Nat := sig - 1
def platCSigWord (sig : Nat) : Nat := (sig - 1) >>> 5
def platCSigBit (sig : Nat) : Nat := 1 <<< ((sig - 1) &&& 31)

theorem platCSig_laws :
    (∀ sig, platCSigValid sig = true ↔ (1 ≤ sig ∧ sig ≤ 128)) ∧
    (∀ sig, 1 ≤ sig → sig ≤ 128 →
      (platCSigIdx sig < 128 ∧
      platCSigWord sig = platCSigIdx sig / 32 ∧
      platCSigWord sig ≤ 3 ∧
      platCSigBit sig = 2 ^ (platCSigIdx sig % 32) ∧
      0 < platCSigBit sig ∧ platCSigBit sig < 2 ^ 32)) ∧
    platCSigIdx 1 = 0 ∧ platCSigWord 1 = 0 ∧ platCSigBit 1 = 1 ∧
    platCSigIdx 33 = 32 ∧ platCSigWord 33 = 1 ∧ platCSigBit 33 = 1 ∧
    platCSigIdx 128 = 127 ∧ platCSigWord 128 = 3 ∧ platCSigBit 128 = 2 ^ 31 ∧
    platCSigValid 0 = false ∧ platCSigValid 128 = true ∧
    platCSigValid 129 = false := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide⟩
  · intro sig
    unfold platCSigValid
    rw [decide_eq_true_eq]
    omega
  · intro sig h1 h2
    have hidx : platCSigIdx sig = sig - 1 := rfl
    have hlt : sig - 1 < 128 := by omega
    have hword : platCSigWord sig = (sig - 1) / 32 := by
      unfold platCSigWord
      rw [Nat.shiftRight_eq_div_pow]
    have hwordle : (sig - 1) / 32 ≤ 3 := by
      have hlt4 : (sig - 1) / 32 < 4 := by
        apply Nat.div_lt_of_lt_mul
        omega
      omega
    have hmod : (sig - 1) &&& 31 = (sig - 1) % 32 := by
      rw [show (31 : Nat) = 2 ^ 5 - 1 from by decide, Nat.and_two_pow_sub_one_eq_mod]
    have hbit : platCSigBit sig = 2 ^ ((sig - 1) % 32) := by
      unfold platCSigBit
      rw [hmod, Nat.shiftLeft_eq]
      simp
    have hexp : (sig - 1) % 32 < 32 := Nat.mod_lt _ (by decide)
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
    · omega
    · rw [hword, hidx]
    · rw [hword]; exact hwordle
    · rw [hbit, hidx]
    · rw [hbit]
      exact Nat.two_pow_pos _
    · rw [hbit]
      exact Nat.pow_lt_pow_right (by decide) hexp

/-! ## zigdebug.x — trace, coverage, safety lock, expression writers -/

-- configurable trace
structure DebugTrace where
  enabled : Bool
  entries : List String
  deriving DecidableEq

def traceInit : DebugTrace := { enabled := true, entries := [] }

def traceAdd (t : DebugTrace) (name : String) : DebugTrace :=
  if t.enabled then { t with entries := t.entries ++ [name] } else t

def traceAddNoop (t : DebugTrace) : DebugTrace := traceAdd t "noop"

def traceAddAddr (hexOf : Nat → String) (t : DebugTrace) (addr : Nat) : DebugTrace :=
  if t.enabled then { t with entries := t.entries ++ [hexOf addr] } else t

def traceEnabled (t : DebugTrace) : Bool := t.enabled

def traceFormat : List String → String
  | [] => ""
  | [x] => x
  | x :: y :: rest => x ++ "," ++ traceFormat (y :: rest)

theorem zigDebugTrace_add_laws (t : DebugTrace) (name : String)
    (hexOf : Nat → String) (addr : Nat) :
    (t.enabled = true → traceAdd t name = { t with entries := t.entries ++ [name] }) ∧
    (t.enabled = false → traceAdd t name = t) ∧
    (t.enabled = true →
      traceAddNoop t = { t with entries := t.entries ++ ["noop"] }) ∧
    (t.enabled = true →
      traceAddAddr hexOf t addr = { t with entries := t.entries ++ [hexOf addr] }) ∧
    (t.enabled = false → traceAddAddr hexOf t addr = t) ∧
    traceEnabled t = t.enabled ∧
    traceInit.enabled = true ∧ traceInit.entries = [] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, rfl, rfl, rfl⟩
  · intro h; unfold traceAdd; simp [h]
  · intro h; unfold traceAdd; simp [h]
  · intro h; unfold traceAddNoop traceAdd; simp [h]
  · intro h; unfold traceAddAddr; simp [h]
  · intro h; unfold traceAddAddr; simp [h]

theorem zigDebugTrace_format_laws (x y : String) (rest : List String) :
    traceFormat [] = "" ∧
    traceFormat [x] = x ∧
    traceFormat [x, y] = x ++ "," ++ y ∧
    traceFormat (x :: y :: rest) = x ++ "," ++ traceFormat (y :: rest) := by
  simp [traceFormat]

-- coverage
structure DebugCoverage where
  strings : List String
  files : List String
  deriving DecidableEq

def covInit : DebugCoverage := { strings := [], files := [] }

def covAddString (c : DebugCoverage) (text : String) : Nat × DebugCoverage :=
  (c.strings.length, { c with strings := c.strings ++ [text] })

def covAt (xs : List String) (i : Int) : String :=
  if i < 0 then "" else xs.getD i.toNat ""

def covStringAt (c : DebugCoverage) (i : Int) : String := covAt c.strings i
def covFileAt (c : DebugCoverage) (i : Int) : String := covAt c.files i

def covMapEql (a b : String) : Bool := a == b
def covMapHash (a : String) : Nat := a.length

theorem zigDebugCoverage_laws (c : DebugCoverage) (text : String) (i : Int) :
    covInit.strings = [] ∧ covInit.files = [] ∧
    (covAddString c text).1 = c.strings.length ∧
    (covAddString c text).2.strings = c.strings ++ [text] ∧
    (covAddString c text).2.files = c.files ∧
    (i < 0 → covStringAt c i = "") ∧
    (0 ≤ i → ∀ h : i.toNat < c.strings.length,
      covStringAt c i = c.strings[i.toNat]) ∧
    (c.strings.length ≤ i.toNat → covStringAt c i = "") ∧
    (∀ s : String, covMapEql s s = true) ∧
    (∀ a b : String, covMapEql a b = true ↔ a = b) ∧
    (∀ a : String, covMapHash a = a.length) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold covStringAt covAt
    rw [ite_eq_left h]
  · intro hi h
    have hn : ¬ i < 0 := by omega
    unfold covStringAt covAt
    rw [ite_eq_right hn, List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
    rfl
  · intro h
    unfold covStringAt covAt
    by_cases hn : i < 0
    · rw [ite_eq_left hn]
    · rw [ite_eq_right hn, List.getD_eq_getElem?_getD, List.getElem?_eq_none h]
      rfl
  · intro s
    unfold covMapEql
    simp
  · intro a b
    unfold covMapEql
    exact beq_iff_eq
  · intro a
    rfl

-- safety lock
structure DebugSafetyLock where
  handle : Nat
  state : Nat
  deriving DecidableEq

def lockNew (h : Nat) : DebugSafetyLock := { handle := h, state := 0 }
def lockLock (l : DebugSafetyLock) : DebugSafetyLock := { l with state := 1 }
def lockLockShared (l : DebugSafetyLock) : DebugSafetyLock := { l with state := 2 }
def lockUnlock (l : DebugSafetyLock) : DebugSafetyLock := { l with state := 0 }

def assertLocked (l : DebugSafetyLock) : Bool := l.state == 1
def assertLockedShared (l : DebugSafetyLock) : Bool := (l.state == 2) || (l.state == 1)
def assertUnlocked (l : DebugSafetyLock) : Bool := l.state == 0

theorem zigDebugSafetyLock_transitions (h : Nat) (l : DebugSafetyLock) :
    (lockNew h).state = 0 ∧ (lockNew h).handle = h ∧
    (lockLock l).state = 1 ∧ (lockLock l).handle = l.handle ∧
    (lockLockShared l).state = 2 ∧ (lockLockShared l).handle = l.handle ∧
    (lockUnlock l).state = 0 ∧ (lockUnlock l).handle = l.handle := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem zigDebugSafetyLock_assertions (l : DebugSafetyLock) :
    (assertLocked l = true ↔ l.state = 1) ∧
    (assertLockedShared l = true ↔ l.state = 1 ∨ l.state = 2) ∧
    (assertUnlocked l = true ↔ l.state = 0) ∧
    assertLocked (lockLock l) = true ∧
    assertLockedShared (lockLockShared l) = true ∧
    assertLockedShared (lockLock l) = true ∧
    assertUnlocked (lockUnlock l) = true ∧
    assertUnlocked (lockNew 0) = true := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · unfold assertLocked; simp
  · unfold assertLockedShared
    simp [Bool.or_eq_true]
    constructor <;> intro h <;> rcases h with h | h <;> simp [h]
  · unfold assertUnlocked; simp
  · unfold assertLocked lockLock; rfl
  · unfold assertLockedShared lockLockShared; rfl
  · unfold assertLockedShared lockLock; rfl
  · unfold assertUnlocked lockUnlock; rfl
  · unfold assertUnlocked lockNew; rfl

-- DWARF expression writers (nonnegative sleb subset)
def zdU8 (v : Nat) : List Nat := [v &&& 255]
def zdU16 (v : Nat) : List Nat := [v &&& 255, (v >>> 8) &&& 255]

def zdUlebAux : Nat → Nat → List Nat
  | 0, v => [v % 128]
  | fuel + 1, v =>
      let b := v % 128
      let q := v / 128
      if q = 0 then [b] else (b + 128) :: zdUlebAux fuel q

def zdUleb (v : Nat) : List Nat := zdUlebAux (v + 1) v

def zdSlebAux : Nat → Nat → List Nat
  | 0, v => [v % 128]
  | fuel + 1, v =>
      let b := v % 128
      let q := v / 128
      if q = 0 ∧ ¬ (64 ≤ b) then [b] else (b + 128) :: zdSlebAux fuel q

def zdSleb (v : Nat) : List Nat := zdSlebAux (v + 1) v

def zdWriteOpcode (data : List Nat) (op : Nat) : List Nat := data ++ zdU8 op
def zdWriteBra (data : List Nat) (off : Nat) : List Nat := data ++ [40] ++ zdSleb off
def zdWriteConst (data : List Nat) (v : Nat) : List Nat := data ++ [17] ++ zdSleb v
def zdWriteFbreg (data : List Nat) (off : Nat) : List Nat := data ++ [145] ++ zdSleb off
def zdWriteBregx (data : List Nat) (reg off : Nat) : List Nat :=
  data ++ [146] ++ zdUleb reg ++ zdUleb off
def zdWriteRegx (data : List Nat) (reg : Nat) : List Nat := data ++ [144] ++ zdUleb reg
def zdWriteRegvalType (data : List Nat) (reg ty : Nat) : List Nat :=
  data ++ [165] ++ zdUleb reg ++ zdUleb ty
def zdWriteAddrX (data : List Nat) (idx : Nat) : List Nat := data ++ [161] ++ zdUleb idx
def zdWriteConstx (data : List Nat) (idx : Nat) : List Nat := data ++ [162] ++ zdUleb idx
def zdWriteConstType (data : List Nat) (ty v : Nat) : List Nat :=
  data ++ [164] ++ zdUleb ty ++ zdSleb v
def zdWriteConvert (data : List Nat) (ty : Nat) : List Nat :=
  data ++ [168] ++ zdUleb ty
def zdWriteDerefSize (data : List Nat) (size : Nat) : List Nat :=
  data ++ [148] ++ zdU8 size
def zdWriteDerefType (data : List Nat) (ty : Nat) : List Nat :=
  data ++ [166] ++ zdUleb ty
def zdWriteEntryValue (data : List Nat) (len : Nat) : List Nat :=
  data ++ [163] ++ zdUleb len
def zdWriteImplicitValue (data : List Nat) (len : Nat) : List Nat :=
  data ++ [158] ++ zdUleb len
def zdWritePick (data : List Nat) (idx : Nat) : List Nat := data ++ [21] ++ zdU8 idx
def zdWritePlusUconst (data : List Nat) (v : Nat) : List Nat := data ++ [35] ++ zdUleb v
def zdWriteReinterpret (data : List Nat) (ty : Nat) : List Nat :=
  data ++ [169] ++ zdUleb ty
def zdWriteSkip (data : List Nat) (d : Nat) : List Nat := data ++ [47] ++ zdU16 d
def zdWriteXderefSize (data : List Nat) (size : Nat) : List Nat :=
  data ++ [149] ++ zdU8 size
def zdWriteXderefType (data : List Nat) (ty : Nat) : List Nat :=
  data ++ [167] ++ zdUleb ty

theorem zigDebugExprWriter_examples :
    zdWriteOpcode [] 200 = [200] ∧
    zdWriteOpcode [] 256 = [0] ∧
    zdWriteBra [] 0 = [40, 0] ∧
    zdWriteBra [] 63 = [40, 63] ∧
    zdWriteBra [] 64 = [40, 192, 0] ∧
    zdWriteConst [] 42 = [17, 42] ∧
    zdWriteFbreg [] 128 = [145, 128, 1] ∧
    zdWriteBregx [] 33 7 = [146, 33, 7] ∧
    zdWriteRegx [] 130 = [144, 130, 1] ∧
    zdWriteRegvalType [] 5 300 = [165, 5, 172, 2] ∧
    zdWriteAddrX [] 300 = [161, 172, 2] ∧
    zdWriteConstx [] 200 = [162, 200, 1] ∧
    zdWriteConstType [] 3 64 = [164, 3, 192, 0] ∧
    zdWriteConvert [] 4 = [168, 4] ∧
    zdWriteDerefSize [] 8 = [148, 8] ∧
    zdWriteDerefType [] 5 = [166, 5] ∧
    zdWriteEntryValue [] 3 = [163, 3] ∧
    zdWriteImplicitValue [] 2 = [158, 2] ∧
    zdWritePick [] 1 = [21, 1] ∧
    zdWritePlusUconst [] 128 = [35, 128, 1] ∧
    zdWriteReinterpret [] 2 = [169, 2] ∧
    zdWriteSkip [] 258 = [47, 2, 1] ∧
    zdWriteXderefSize [] 4 = [149, 4] ∧
    zdWriteXderefType [] 7 = [167, 7] := by
  decide

theorem zigDebugExprWriter_lengths (data : List Nat) (op reg off ty val size len idx : Nat) :
    (zdWriteOpcode data op).length = data.length + 1 ∧
    (zdWriteBra data off).length = data.length + 1 + (zdSleb off).length ∧
    (zdWriteConst data val).length = data.length + 1 + (zdSleb val).length ∧
    (zdWriteFbreg data off).length = data.length + 1 + (zdSleb off).length ∧
    (zdWriteBregx data reg off).length =
      data.length + 1 + (zdUleb reg).length + (zdUleb off).length ∧
    (zdWriteRegx data reg).length = data.length + 1 + (zdUleb reg).length ∧
    (zdWriteRegvalType data reg ty).length =
      data.length + 1 + (zdUleb reg).length + (zdUleb ty).length ∧
    (zdWriteAddrX data idx).length = data.length + 1 + (zdUleb idx).length ∧
    (zdWriteConstx data idx).length = data.length + 1 + (zdUleb idx).length ∧
    (zdWriteConstType data ty val).length =
      data.length + 1 + (zdUleb ty).length + (zdSleb val).length ∧
    (zdWriteConvert data ty).length = data.length + 1 + (zdUleb ty).length ∧
    (zdWriteDerefSize data size).length = data.length + 2 ∧
    (zdWriteDerefType data ty).length = data.length + 1 + (zdUleb ty).length ∧
    (zdWriteEntryValue data len).length = data.length + 1 + (zdUleb len).length ∧
    (zdWriteImplicitValue data len).length = data.length + 1 + (zdUleb len).length ∧
    (zdWritePick data idx).length = data.length + 2 ∧
    (zdWritePlusUconst data val).length = data.length + 1 + (zdUleb val).length ∧
    (zdWriteReinterpret data ty).length = data.length + 1 + (zdUleb ty).length ∧
    (zdWriteSkip data val).length = data.length + 3 ∧
    (zdWriteXderefSize data size).length = data.length + 2 ∧
    (zdWriteXderefType data ty).length = data.length + 1 + (zdUleb ty).length := by
  simp [zdWriteOpcode, zdWriteBra, zdWriteConst, zdWriteFbreg, zdWriteBregx,
    zdWriteRegx, zdWriteRegvalType, zdWriteAddrX, zdWriteConstx, zdWriteConstType,
    zdWriteConvert, zdWriteDerefSize, zdWriteDerefType, zdWriteEntryValue,
    zdWriteImplicitValue, zdWritePick, zdWritePlusUconst, zdWriteReinterpret,
    zdWriteSkip, zdWriteXderefSize, zdWriteXderefType, zdU8, zdU16]
  omega

/-! ## zigdebug2.x — address resolution, unwinding, PDB and state helpers -/


-- resolve addresses
def zd2ResolveBestAux (addr : Int) : List (Int × String) → Int × String
  | [] => (-1, "<unknown>")
  | s :: ss =>
      let r := zd2ResolveBestAux addr ss
      if s.1 ≤ addr ∧ -1 < s.1 ∧ r.1 ≤ s.1 then s else r

def zd2ResolveBest (syms : List (Int × String)) (addr : Int) : Int × String :=
  zd2ResolveBestAux addr syms

def zd2ResolveAddresses (syms : List (Int × String)) (addrs : List Int) : List String :=
  addrs.map (fun a => (zd2ResolveBest syms a).2)

theorem zd2ResolveBest_spec (syms : List (Int × String)) (addr : Int) :
    let r := zd2ResolveBest syms addr
    (r = (-1, "<unknown>") ∧ ∀ s ∈ syms, ¬ (s.1 ≤ addr ∧ -1 < s.1)) ∨
    (r ∈ syms ∧ r.1 ≤ addr ∧ -1 < r.1 ∧
      ∀ s ∈ syms, (s.1 ≤ addr ∧ -1 < s.1) → s.1 ≤ r.1) := by
  unfold zd2ResolveBest
  induction syms with
  | nil => simp [zd2ResolveBestAux]
  | cons s ss ih =>
      unfold zd2ResolveBestAux
      by_cases hc : s.1 ≤ addr ∧ -1 < s.1 ∧ (zd2ResolveBestAux addr ss).1 ≤ s.1
      · rw [ite_eq_left hc]
        refine Or.inr ⟨by simp, hc.1, hc.2.1, ?_⟩
        intro t ht htel
        simp only [List.mem_cons] at ht
        rcases ht with heq | ht
        · subst t; omega
        · rcases ih with ⟨hdef, hnone⟩ | ⟨hmem, hle, hgt, hdom⟩
          · exact absurd htel (hnone t ht)
          · have h1 := hdom t ht htel
            omega
      · rw [ite_eq_right hc]
        rcases ih with ⟨hdef, hnone⟩ | ⟨hmem, hle, hgt, hdom⟩
        · rw [hdef]
          refine Or.inl ⟨rfl, ?_⟩
          intro t ht htel
          simp only [List.mem_cons] at ht
          rcases ht with heq | ht
          · subst t
            apply hc
            refine ⟨htel.1, htel.2, ?_⟩
            rw [hdef]; omega
          · exact hnone t ht htel
        · refine Or.inr ⟨by simp [hmem], hle, hgt, ?_⟩
          intro t ht htel
          simp only [List.mem_cons] at ht
          rcases ht with heq | ht
          · subst t
            by_cases hsElig : s.1 ≤ addr ∧ -1 < s.1
            · have hnot : ¬ (s.1 ≤ addr ∧ -1 < s.1 ∧ (zd2ResolveBestAux addr ss).1 ≤ s.1) := hc
              have hlt : s.1 < (zd2ResolveBestAux addr ss).1 := by
                by_cases hle' : (zd2ResolveBestAux addr ss).1 ≤ s.1
                · exact absurd ⟨hsElig.1, hsElig.2, hle'⟩ hnot
                · omega
              omega
            · -- t is s but not eligible, contradicts htel
              exact absurd htel hsElig
          · exact hdom t ht htel

theorem zd2ResolveAddresses_laws :
    (∀ syms addrs, (zd2ResolveAddresses syms addrs).length = addrs.length) ∧
    (∀ syms addrs name, name ∈ zd2ResolveAddresses syms addrs →
      ∃ a ∈ addrs, name = (zd2ResolveBest syms a).2) ∧
    zd2ResolveAddresses [] [(0 : Int), 5, -1] = ["<unknown>", "<unknown>", "<unknown>"] ∧
    zd2ResolveAddresses [((0 : Int), "main"), ((100 : Int), "foo"), ((200 : Int), "bar")]
        [(50 : Int), 100, 150, 250, -5] =
      ["main", "foo", "foo", "bar", "<unknown>"] := by
  refine ⟨?_, ?_, by decide, by decide⟩
  · intro syms addrs
    unfold zd2ResolveAddresses
    simp [List.length_map]
  · intro syms addrs name hmem
    unfold zd2ResolveAddresses at hmem
    rw [List.mem_map] at hmem
    rcases hmem with ⟨a, ha, rfl⟩
    exact ⟨a, ha, rfl⟩

-- supports unwinding
def zd2PrefixNat : List Nat → List Nat → Bool
  | [], _ => true
  | _ :: _, [] => false
  | p :: ps, c :: cs => (p == c) && zd2PrefixNat ps cs

def zd2SupportsUnwinding (sections : List Bytes) : Bool :=
  sections.any (fun sec =>
    zd2PrefixNat (S ".eh_frame") sec || zd2PrefixNat (S ".debug_frame") sec)

theorem zd2SupportsUnwinding_iff (sections : List Bytes) :
    (zd2SupportsUnwinding sections = true ↔
      ∃ sec ∈ sections,
        (∃ rest, sec = S ".eh_frame" ++ rest) ∨
        (∃ rest, sec = S ".debug_frame" ++ rest)) ∧
    zd2SupportsUnwinding [] = false ∧
    zd2SupportsUnwinding [S ".text"] = false ∧
    zd2SupportsUnwinding [S ".eh_frame_hdr"] = true ∧
    zd2SupportsUnwinding [S ".debug_frame"] = true := by
  have hPref : ∀ (pre s : List Nat),
      zd2PrefixNat pre s = true ↔ ∃ rest, s = pre ++ rest := by
    intro pre
    induction pre with
    | nil => intro s; simp [zd2PrefixNat]
    | cons p ps ih =>
        intro s
        cases s with
        | nil => simp [zd2PrefixNat]
        | cons c cs =>
            unfold zd2PrefixNat
            rw [Bool.and_eq_true, beq_iff_eq]
            constructor
            · rintro ⟨hpc, hrest⟩
              rcases (ih cs).mp hrest with ⟨rest, hcs⟩
              exact ⟨rest, by simp [hpc, hcs]⟩
            · rintro ⟨rest, hs⟩
              simp only [List.cons_append, List.cons.injEq] at hs
              rcases hs with ⟨rfl, hcs⟩
              exact ⟨rfl, (ih cs).mpr ⟨rest, hcs⟩⟩
  refine ⟨?_, by decide, by decide, by decide, by decide⟩
  unfold zd2SupportsUnwinding
  rw [List.any_eq_true]
  constructor
  · rintro ⟨sec, hmem, hbool⟩
    refine ⟨sec, hmem, ?_⟩
    rw [Bool.or_eq_true] at hbool
    rcases hbool with h | h
    · exact Or.inl ((hPref _ _).mp h)
    · exact Or.inr ((hPref _ _).mp h)
  · rintro ⟨sec, hmem, h | h⟩
    · refine ⟨sec, hmem, ?_⟩
      rw [Bool.or_eq_true]; exact Or.inl ((hPref _ _).mpr h)
    · refine ⟨sec, hmem, ?_⟩
      rw [Bool.or_eq_true]; exact Or.inr ((hPref _ _).mpr h)

-- unwind vm
structure DebugUnwindRow where
  cfa : Int
  columns : List Int
  deriving DecidableEq, Repr

structure DebugUnwindVm where
  rows : List DebugUnwindRow
  current : Nat
  lastRow : DebugUnwindRow
  regCount : Int
  deriving DecidableEq, Repr

def zd2UnwindVmInit (regCount : Int) : DebugUnwindVm :=
  { rows := [], current := 0, lastRow := { cfa := 0, columns := [] }, regCount := regCount }

def zd2UnwindVmReset (vm : DebugUnwindVm) : DebugUnwindVm :=
  { rows := [], current := 0, lastRow := vm.lastRow, regCount := vm.regCount }

def zd2UnwindVmDeinit (_vm : DebugUnwindVm) : DebugUnwindVm :=
  { rows := [], current := 0, lastRow := { cfa := 0, columns := [] }, regCount := 0 }

def zd2UnwindVmPopulateCieLastRow (vm : DebugUnwindVm) (columns : List Int) : DebugUnwindVm :=
  { vm with lastRow := { cfa := 0, columns := columns } }

def zd2UnwindVmRowColumns (vm : DebugUnwindVm) : List Int :=
  match vm.rows[vm.current]? with
  | some row => row.columns
  | none => vm.lastRow.columns

def zd2UnwindVmRunTo (vm : DebugUnwindVm) (rowCount : Int) : DebugUnwindVm :=
  let n : Nat := if 0 < rowCount then rowCount.toNat else 0
  { rows := vm.rows ++ (List.range n).map
      (fun i => { cfa := (i : Int) * 8, columns := vm.lastRow.columns }),
    current := 0, lastRow := vm.lastRow, regCount := vm.regCount }

theorem zd2UnwindVm_laws (vm : DebugUnwindVm) (regCount : Int)
    (columns : List Int) (rowCount : Int) (row : DebugUnwindRow) :
    (zd2UnwindVmInit regCount).rows = [] ∧
    (zd2UnwindVmInit regCount).current = 0 ∧
    (zd2UnwindVmInit regCount).lastRow.cfa = 0 ∧
    (zd2UnwindVmInit regCount).lastRow.columns = [] ∧
    (zd2UnwindVmInit regCount).regCount = regCount ∧
    (zd2UnwindVmReset vm).rows = [] ∧
    (zd2UnwindVmReset vm).current = 0 ∧
    (zd2UnwindVmReset vm).lastRow = vm.lastRow ∧
    (zd2UnwindVmReset vm).regCount = vm.regCount ∧
    (zd2UnwindVmPopulateCieLastRow vm columns).lastRow = { cfa := 0, columns := columns } ∧
    (zd2UnwindVmPopulateCieLastRow vm columns).rows = vm.rows ∧
    (zd2UnwindVmPopulateCieLastRow vm columns).regCount = vm.regCount ∧
    (vm.rows[vm.current]? = some row → zd2UnwindVmRowColumns vm = row.columns) ∧
    (vm.rows[vm.current]? = none → zd2UnwindVmRowColumns vm = vm.lastRow.columns) ∧
    (zd2UnwindVmRunTo vm rowCount).rows =
      vm.rows ++ (List.range (if 0 < rowCount then rowCount.toNat else 0)).map
        (fun i => { cfa := (i : Int) * 8, columns := vm.lastRow.columns }) ∧
    (zd2UnwindVmRunTo vm rowCount).rows.length =
      vm.rows.length + (if 0 < rowCount then rowCount.toNat else 0) ∧
    (zd2UnwindVmRunTo vm rowCount).current = 0 ∧
    (zd2UnwindVmRunTo vm rowCount).lastRow = vm.lastRow ∧
    (zd2UnwindVmRunTo vm rowCount).regCount = vm.regCount ∧
    (∀ r ∈ (List.range (if 0 < rowCount then rowCount.toNat else 0)).map
        (fun i : Nat => ({ cfa := (i : Int) * 8, columns := vm.lastRow.columns } : DebugUnwindRow)),
      r.columns = vm.lastRow.columns) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, rfl, ?_, rfl, rfl, rfl, ?_⟩
  · intro h
    unfold zd2UnwindVmRowColumns
    rw [h]
  · intro h
    unfold zd2UnwindVmRowColumns
    rw [h]
  · unfold zd2UnwindVmRunTo
    simp [List.length_append, List.length_map, List.length_range]
  · intro r hr
    rw [List.mem_map] at hr
    rcases hr with ⟨i, _, hri⟩
    rw [← hri]

-- instruction read
def zd2UnwindInstructionRead (data : Bytes) (offset : Int) : Int × Int :=
  if offset < 0 then (0, offset)
  else if data.length ≤ offset.toNat then (0, offset)
  else ((((data.getD offset.toNat 0) % 256 : Nat) : Int), offset + 1)

theorem zd2UnwindInstructionRead_laws (data : Bytes) (offset : Int) :
    (offset < 0 → zd2UnwindInstructionRead data offset = (0, offset)) ∧
    (0 ≤ offset → data.length ≤ offset.toNat →
      zd2UnwindInstructionRead data offset = (0, offset)) ∧
    (0 ≤ offset → ∀ h : offset.toNat < data.length,
      zd2UnwindInstructionRead data offset =
        ((((data[offset.toNat]'h) % 256 : Nat) : Int), offset + 1)) ∧
    zd2UnwindInstructionRead [7, 8] 0 = (7, 1) ∧
    zd2UnwindInstructionRead [7, 8] 1 = (8, 2) ∧
    zd2UnwindInstructionRead [7, 8] 2 = (0, 2) ∧
    zd2UnwindInstructionRead [7, 8] (-1) = (0, -1) := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro h
    unfold zd2UnwindInstructionRead
    rw [ite_eq_left h]
  · intro hge hle
    have hn : ¬ offset < 0 := by omega
    unfold zd2UnwindInstructionRead
    rw [ite_eq_right hn, ite_eq_left hle]
  · intro hge h
    have hn : ¬ offset < 0 := by omega
    have hle : ¬ data.length ≤ offset.toNat := by omega
    unfold zd2UnwindInstructionRead
    rw [ite_eq_right hn, ite_eq_right hle]
    have hd : data.getD offset.toNat 0 = data[offset.toNat]'h := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
      rfl
    rw [hd]

-- PDB reads
def zd2ByteAt (data : Bytes) (i : Nat) : Nat := data.getD i 0 % 256

def zd2PdbU16At (data : Bytes) (off : Nat) : Nat :=
  zd2ByteAt data off + zd2ByteAt data (off + 1) * 256

def zd2PdbU16 (data : Bytes) (offset : Int) : Nat :=
  if offset < 0 then 0
  else if data.length < offset.toNat + 2 then 0
  else zd2PdbU16At data offset.toNat

def zd2PdbU32At (data : Bytes) (off : Nat) : Nat :=
  zd2ByteAt data off + zd2ByteAt data (off + 1) * 256 +
    zd2ByteAt data (off + 2) * 65536 + zd2ByteAt data (off + 3) * 16777216

def zd2PdbU32 (data : Bytes) (offset : Int) : Nat :=
  if offset < 0 then 0
  else if data.length < offset.toNat + 4 then 0
  else zd2PdbU32At data offset.toNat

theorem zd2PdbU16_laws (data : Bytes) (offset : Int) :
    (offset < 0 ∨ data.length < offset.toNat + 2 → zd2PdbU16 data offset = 0) ∧
    zd2PdbU16 data offset < 65536 ∧
    (0 ≤ offset → offset.toNat + 2 ≤ data.length →
      zd2PdbU16 data offset = zd2PdbU16At data offset.toNat) ∧
    zd2PdbU16 [52, 18] 0 = 4660 ∧
    zd2PdbU16 [255, 255] 0 = 65535 ∧
    zd2PdbU16 [1, 2, 3, 4] 3 = 0 ∧
    zd2PdbU16 [1, 2] (-1) = 0 := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro h
    unfold zd2PdbU16
    by_cases hneg : offset < 0
    · rw [ite_eq_left hneg]
    · rw [ite_eq_right hneg]
      have h2 : data.length < offset.toNat + 2 := by
        rcases h with h | h
        · omega
        · exact h
      rw [ite_eq_left h2]
  · unfold zd2PdbU16
    by_cases hneg : offset < 0
    · rw [ite_eq_left hneg]; decide
    · rw [ite_eq_right hneg]
      by_cases h2 : data.length < offset.toNat + 2
      · rw [ite_eq_left h2]; decide
      · rw [ite_eq_right h2]
        unfold zd2PdbU16At zd2ByteAt
        have h0 : data.getD offset.toNat 0 % 256 < 256 := Nat.mod_lt _ (by decide)
        have h1 : data.getD (offset.toNat + 1) 0 % 256 < 256 := Nat.mod_lt _ (by decide)
        omega
  · intro hge hle
    have hn : ¬ offset < 0 := by omega
    have h2 : ¬ data.length < offset.toNat + 2 := by omega
    unfold zd2PdbU16
    rw [ite_eq_right hn, ite_eq_right h2]

theorem zd2PdbU32_laws (data : Bytes) (offset : Int) :
    (offset < 0 ∨ data.length < offset.toNat + 4 → zd2PdbU32 data offset = 0) ∧
    zd2PdbU32 data offset < 4294967296 ∧
    (0 ≤ offset → offset.toNat + 4 ≤ data.length →
      zd2PdbU32 data offset = zd2PdbU32At data offset.toNat) ∧
    zd2PdbU32 [120, 86, 52, 18] 0 = 305419896 ∧
    zd2PdbU32 [255, 255, 255, 255] 0 = 4294967295 ∧
    zd2PdbU32 [1, 2, 3, 4] 1 = 0 ∧
    zd2PdbU32 [1, 2, 3, 4] (-1) = 0 := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro h
    unfold zd2PdbU32
    by_cases hneg : offset < 0
    · rw [ite_eq_left hneg]
    · rw [ite_eq_right hneg]
      have h4 : data.length < offset.toNat + 4 := by
        rcases h with h | h
        · omega
        · exact h
      rw [ite_eq_left h4]
  · unfold zd2PdbU32
    by_cases hneg : offset < 0
    · rw [ite_eq_left hneg]; decide
    · rw [ite_eq_right hneg]
      by_cases h4 : data.length < offset.toNat + 4
      · rw [ite_eq_left h4]; decide
      · rw [ite_eq_right h4]
        unfold zd2PdbU32At zd2ByteAt
        have h0 : data.getD offset.toNat 0 % 256 < 256 := Nat.mod_lt _ (by decide)
        have h1 : data.getD (offset.toNat + 1) 0 % 256 < 256 := Nat.mod_lt _ (by decide)
        have h2 : data.getD (offset.toNat + 2) 0 % 256 < 256 := Nat.mod_lt _ (by decide)
        have h3 : data.getD (offset.toNat + 3) 0 % 256 < 256 := Nat.mod_lt _ (by decide)
        omega
  · intro hge hle
    have hn : ¬ offset < 0 := by omega
    have h4 : ¬ data.length < offset.toNat + 4 := by omega
    unfold zd2PdbU32
    rw [ite_eq_right hn, ite_eq_right h4]

def zd2PdbIsPow2 (v : Nat) : Bool := decide (0 < v ∧ (v &&& (v - 1)) = 0)

theorem zd2PdbIsPow2_laws :
    (∀ k : Nat, zd2PdbIsPow2 (2 ^ k) = true) ∧
    zd2PdbIsPow2 0 = false ∧
    zd2PdbIsPow2 1 = true ∧ zd2PdbIsPow2 2 = true ∧ zd2PdbIsPow2 4 = true ∧
    zd2PdbIsPow2 8 = true ∧ zd2PdbIsPow2 1024 = true ∧
    zd2PdbIsPow2 3 = false ∧ zd2PdbIsPow2 5 = false ∧ zd2PdbIsPow2 6 = false ∧
    zd2PdbIsPow2 12 = false ∧ zd2PdbIsPow2 1000 = false := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide⟩
  intro k
  unfold zd2PdbIsPow2
  rw [decide_eq_true_eq]
  constructor
  · exact Nat.two_pow_pos k
  · have h := Nat.and_two_pow_sub_one_eq_mod (2 ^ k) k
    rw [h, Nat.mod_self]

-- Dwarf misc and PDB state
structure DebugRange where
  start : Int
  end_ : Int
  deriving DecidableEq, Repr

def zd2RangeLessThan (a b : DebugRange) : Bool := decide (a.start < b.start)
def zd2DwarfLessThan (a b : Int) : Bool := decide (a < b)

def zd2DwarfPopulateRanges (rs : List DebugRange) (start end_ : Int) : List DebugRange :=
  if start < end_ then rs ++ [{ start := start, end_ := end_ }] else rs

structure ZigErr where
  kind : String
  message : String
  deriving DecidableEq, Repr

def zd2DwarfBad (message : String) : ZigErr := { kind := "invalid_data", message := message }
def zd2DwarfMissing (message : String) : ZigErr := { kind := "not_found", message := message }

theorem zd2DwarfMisc_laws :
    (∀ a b : DebugRange, zd2RangeLessThan a b = true ↔ a.start < b.start) ∧
    (∀ a b : Int, zd2DwarfLessThan a b = true ↔ a < b) ∧
    (∀ rs s e, zd2DwarfPopulateRanges rs s e =
      if s < e then rs ++ [{ start := s, end_ := e }] else rs) ∧
    (∀ rs s e, (zd2DwarfPopulateRanges rs s e).length = rs.length +
      (if s < e then 1 else 0)) ∧
    zd2DwarfPopulateRanges [] 0 10 = [{ start := 0, end_ := 10 }] ∧
    zd2DwarfPopulateRanges [] 10 10 = [] ∧
    zd2DwarfPopulateRanges [] 10 5 = [] ∧
    (∀ msg, (zd2DwarfBad msg).kind = "invalid_data" ∧
      (zd2DwarfBad msg).message = msg) ∧
    (∀ msg, (zd2DwarfMissing msg).kind = "not_found" ∧
      (zd2DwarfMissing msg).message = msg) := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, ?_, ?_⟩
  · intro a b; unfold zd2RangeLessThan; simp
  · intro a b; unfold zd2DwarfLessThan; simp
  · intro rs s e
    unfold zd2DwarfPopulateRanges
    by_cases h : s < e
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
  · intro rs s e
    unfold zd2DwarfPopulateRanges
    by_cases h : s < e
    · rw [ite_eq_left h]; simp [h]
    · rw [ite_eq_right h]; simp [h]
  · intro msg; exact ⟨rfl, rfl⟩
  · intro msg; exact ⟨rfl, rfl⟩

structure DebugPdbState where
  path : String
  valid : Bool
  data : Bytes
  pos : Int
  symbols : List (Int × String)
  files : List String
  deriving DecidableEq, Repr

def zd2PdbDeinit (st : DebugPdbState) : DebugPdbState :=
  { path := st.path, valid := false, data := [], pos := 0, symbols := [], files := [] }

def zd2PdbGetFileName (st : DebugPdbState) : String := st.path
def zd2PdbLogicalPos (st : DebugPdbState) : Int := st.pos

def zd2PdbParseInfoStream (st : DebugPdbState) (data : Bytes) : DebugPdbState :=
  { st with data := data, pos := 0 }

def zd2PdbGetStream (st : DebugPdbState) : Option Bytes :=
  if st.valid then some st.data else none

theorem zd2PdbState_laws (st : DebugPdbState) (data : Bytes) :
    zd2PdbGetFileName st = st.path ∧
    zd2PdbLogicalPos st = st.pos ∧
    (zd2PdbDeinit st).path = st.path ∧
    (zd2PdbDeinit st).valid = false ∧
    (zd2PdbDeinit st).data = [] ∧
    (zd2PdbDeinit st).pos = 0 ∧
    (zd2PdbDeinit st).symbols = [] ∧
    (zd2PdbDeinit st).files = [] ∧
    (zd2PdbParseInfoStream st data).data = data ∧
    (zd2PdbParseInfoStream st data).pos = 0 ∧
    (zd2PdbParseInfoStream st data).path = st.path ∧
    (zd2PdbParseInfoStream st data).valid = st.valid ∧
    (st.valid = true → zd2PdbGetStream st = some st.data) ∧
    (st.valid = false → zd2PdbGetStream st = none) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro h; unfold zd2PdbGetStream; rw [ite_eq_left h]
  · intro h; unfold zd2PdbGetStream
    have hn : ¬ st.valid = true := by simp [h]
    rw [ite_eq_right hn]

end XDesign.Stdlib.CompatZigMoreG
