/-
  XDesign.Stdlib.PlatformMoreC
  ----------------------------
  Additional Lean 4 contract models for previously unmodelled pure helper
  families in the platform and debug support modules:

  * `stdlib/platform/io/iofs.x` — slash path validation, glob meta-character
    scanning, backslash normalization, glob-root extraction, and file-mode
    bit predicates / mode-string rendering (`IofsPolicy`).
  * `stdlib/ext/debug/zigdebug.x` — DWARF expression builder byte/LEB128
    encoders, ULEB/SLEB decoder round-trips and variant opcode wrappers
    (`ZigDebugExprMoreC`).

  Earlier ledgers inspected for non-duplication: `StdlibIOFSMore`,
  `StdlibPlatformFS`, `StdlibDebugFormats`, `StdlibDebugPlatformMore`,
  `StdlibPlatformMoreB`, and the `StdlibZig*` / `StdlibCompatZig*` ledgers.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.PlatformMoreC

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace IofsPolicy

def gSplitSlashAux (cur : List Nat) : List Nat → List (List Nat)
  | [] => [cur.reverse]
  | c :: cs =>
      if c = 47 then cur.reverse :: gSplitSlashAux [] cs
      else gSplitSlashAux (c :: cur) cs

def gSplitSlash (s : List Nat) : List (List Nat) := gSplitSlashAux [] s

def gBadSegment (p : List Nat) : Bool :=
  if p = [] then true else if p = [46] then true else if p = [46, 46] then true else false

def gAllGood : List (List Nat) → Bool
  | [] => true
  | p :: ps => (!gBadSegment p) && gAllGood ps

def gLastCode? : List Nat → Option Nat
  | [] => none
  | [c] => some c
  | _ :: c :: cs => gLastCode? (c :: cs)

def gIofsValidPath (name : List Nat) : Bool :=
  if name = [] then false
  else if name = [46] then true
  else if name.head? = some 47 then false
  else if gLastCode? name = some 47 then false
  else gAllGood (gSplitSlash name)

theorem iofs_valid_path_examples :
    gIofsValidPath (strC "a/b") = true ∧
    gIofsValidPath (strC "a") = true ∧
    gIofsValidPath (strC ".") = true ∧
    gIofsValidPath (strC "") = false ∧
    gIofsValidPath (strC "/") = false ∧
    gIofsValidPath (strC "a/") = false ∧
    gIofsValidPath (strC "/a") = false ∧
    gIofsValidPath (strC "a//b") = false ∧
    gIofsValidPath (strC "./a") = false ∧
    gIofsValidPath (strC "a/./b") = false ∧
    gIofsValidPath (strC "a/../b") = false ∧
    gIofsValidPath (strC "..") = false ∧
    gIofsValidPath (strC "...") = true ∧
    gIofsValidPath (strC ".hidden") = true ∧
    gIofsValidPath (strC "a.b/c-d") = true ∧
    gIofsValidPath (strC "a/b/..") = false := by decide

theorem iofs_valid_path_nil : gIofsValidPath [] = false := by decide

theorem iofs_valid_path_leading_slash (rest : List Nat) :
    gIofsValidPath (47 :: rest) = false := by
  unfold gIofsValidPath
  simp

theorem gLastCode?_snoc (pre : List Nat) (c : Nat) :
    gLastCode? (pre ++ [c]) = some c := by
  induction pre with
  | nil => rfl
  | cons a as ih =>
      cases as with
      | nil => simp [gLastCode?]
      | cons b bs =>
          simp [gLastCode?]
          exact ih

theorem iofs_valid_path_trailing_slash (pre : List Nat) :
    gIofsValidPath (pre ++ [47]) = false := by
  unfold gIofsValidPath
  rw [gLastCode?_snoc pre 47]
  have hne : pre ++ [47] ≠ [] := by simp
  by_cases hdot : pre ++ [47] = [46]
  · have hlen := congrArg List.length hdot
    simp at hlen
    subst hlen
    simp at hdot
  · simp [hne, hdot]

theorem gBadSegment_contract (p : List Nat) :
    gBadSegment p = true ↔ p = [] ∨ p = [46] ∨ p = [46, 46] := by
  unfold gBadSegment
  by_cases h1 : p = []
  · simp [h1]
  · by_cases h2 : p = [46]
    · simp [h1, h2]
    · by_cases h3 : p = [46, 46]
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem gAllGood_cons (p : List Nat) (ps : List (List Nat)) :
    gAllGood (p :: ps) = true ↔ gBadSegment p = false ∧ gAllGood ps = true := by
  simp [gAllGood]

theorem gAllGood_nil : gAllGood [] = true := rfl

theorem iofs_split_slash_examples :
    gSplitSlash (strC "a/b") = [[97], [98]] ∧
    gSplitSlash (strC "") = [[]] ∧
    gSplitSlash (strC "/") = [[], []] ∧
    gSplitSlash (strC "a/") = [[97], []] ∧
    gSplitSlash (strC "a//b") = [[97], [], [98]] := by decide

def gIofsMetaChar (c : Nat) : Bool := decide (c = 42 ∨ c = 63 ∨ c = 91)

def gIofsHasMeta : List Nat → Bool
  | [] => false
  | c :: cs => gIofsMetaChar c || gIofsHasMeta cs

theorem iofs_meta_char_contract (c : Nat) :
    gIofsMetaChar c = true ↔ c = 42 ∨ c = 63 ∨ c = 91 := by
  simp [gIofsMetaChar]

theorem iofs_has_meta_contract (cs : List Nat) :
    gIofsHasMeta cs = true ↔ ∃ c ∈ cs, gIofsMetaChar c = true := by
  induction cs with
  | nil => simp [gIofsHasMeta]
  | cons c cs ih =>
      rw [gIofsHasMeta, Bool.or_eq_true, ih]
      constructor
      · rintro (hc | ⟨d, hd, hbd⟩)
        · exact ⟨c, List.mem_cons.mpr (Or.inl rfl), hc⟩
        · exact ⟨d, List.mem_cons.mpr (Or.inr hd), hbd⟩
      · rintro ⟨d, hd, hbd⟩
        rcases List.mem_cons.mp hd with rfl | hd
        · exact Or.inl hbd
        · exact Or.inr ⟨d, hd, hbd⟩

theorem iofs_has_meta_examples :
    gIofsHasMeta (strC "abc") = false ∧
    gIofsHasMeta (strC "*") = true ∧
    gIofsHasMeta (strC "?") = true ∧
    gIofsHasMeta (strC "[") = true ∧
    gIofsHasMeta (strC "]") = false ∧
    gIofsHasMeta (strC "a*b") = true ∧
    gIofsHasMeta (strC "") = false := by decide

def gIofsNormalizeChar (c : Nat) : Nat := if c = 92 then 47 else c

def gIofsNormalize (s : List Nat) : List Nat := s.map gIofsNormalizeChar

theorem iofs_normalize_slashes_length (s : List Nat) :
    (gIofsNormalize s).length = s.length := by
  simp [gIofsNormalize]

theorem iofs_normalize_slashes_idempotent (s : List Nat) :
    gIofsNormalize (gIofsNormalize s) = gIofsNormalize s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      unfold gIofsNormalize at ih ⊢
      simp only [List.map_cons] at ih ⊢
      by_cases h : c = 92
      · subst h
        simp [gIofsNormalizeChar, ih]
      · simp [gIofsNormalizeChar, h, ih]

theorem iofs_normalize_slashes_no_backslash (s : List Nat) :
    92 ∉ gIofsNormalize s := by
  induction s with
  | nil => simp [gIofsNormalize]
  | cons c cs ih =>
      unfold gIofsNormalize at ih ⊢
      simp only [List.map_cons]
      by_cases h : c = 92
      · subst h
        simp [gIofsNormalizeChar, ih]
      · have h' : 92 ≠ c := fun hh => h hh.symm
        simp [gIofsNormalizeChar, h, h', ih]

theorem iofs_normalize_slashes_examples :
    gIofsNormalize (strC "a\\b") = strC "a/b" ∧
    gIofsNormalize (strC "\\") = strC "/" ∧
    gIofsNormalize (strC "abc") = strC "abc" ∧
    gIofsNormalize [] = [] := by decide

def gGlobRootScan (first : Bool) (absolute : Bool) (root : List Nat) :
    List (List Nat) → Bool × List Nat
  | [] => (absolute, root)
  | [_] => (absolute, root)
  | p :: rest =>
      if gIofsHasMeta p then (absolute, root)
      else if p = [] then
        gGlobRootScan false (absolute || first) root rest
      else
        let root' := if root = [] then p else root ++ [47] ++ p
        gGlobRootScan false absolute root' rest

def gGlobRootParts (parts : List (List Nat)) : Bool × List Nat :=
  gGlobRootScan true false [] parts

def gGlobRoot (pattern : List Nat) : List Nat :=
  let res := gGlobRootParts (gSplitSlash pattern)
  if res.1 then
    if res.2 = [] then [47] else 47 :: res.2
  else
    if res.2 = [] then [46] else res.2

theorem iofs_glob_root_examples :
    gGlobRoot (strC "a/b/c") = strC "a/b" ∧
    gGlobRoot (strC "a/b") = strC "a" ∧
    gGlobRoot (strC "a") = strC "." ∧
    gGlobRoot (strC "*.x") = strC "." ∧
    gGlobRoot (strC "a/*.x") = strC "a" ∧
    gGlobRoot (strC "/a/b") = strC "/a" ∧
    gGlobRoot (strC "/a/*/c") = strC "/a" ∧
    gGlobRoot (strC "/*.x") = strC "/" ∧
    gGlobRoot (strC "/") = strC "/" ∧
    gGlobRoot (strC "") = strC "." ∧
    gGlobRoot (strC "a//b/c") = strC "a/b" ∧
    gGlobRoot (strC "//a") = strC "/" := by decide

theorem gSplitSlashAux_no_slash (cur s : List Nat) (h : 47 ∉ s) :
    gSplitSlashAux cur s = [cur.reverse ++ s] := by
  induction s generalizing cur with
  | nil => simp [gSplitSlashAux]
  | cons c cs ih =>
      have hc : c ≠ 47 := by
        intro hh
        exact h (by rw [hh]; exact List.mem_cons.mpr (Or.inl rfl))
      have hrest : 47 ∉ cs := by
        intro hh
        exact h (List.mem_cons.mpr (Or.inr hh))
      have hstep : gSplitSlashAux cur (c :: cs) = gSplitSlashAux (c :: cur) cs := by
        simp [gSplitSlashAux, hc]
      rw [hstep, ih (c :: cur) hrest]
      simp [List.reverse_cons, List.append_assoc]

theorem iofs_glob_root_no_slash (s : List Nat) (h : 47 ∉ s) :
    gGlobRoot s = [46] := by
  unfold gGlobRoot
  have hs : gSplitSlash s = [s] := by
    show gSplitSlashAux [] s = [s]
    have hres := gSplitSlashAux_no_slash [] s h
    simpa using hres
  simp [hs, gGlobRootParts, gGlobRootScan]

def gModeIsDir (mode : Nat) : Bool := (mode &&& 2147483648) ≠ 0
def gModeIsRegular (mode : Nat) : Bool := (mode &&& 2181038080) = 0
def gModePerm (mode : Nat) : Nat := mode &&& 511
def gModeType (mode : Nat) : Nat := mode &&& 2181038080

def gModeFlagChars (mode : Nat) : List Nat → Nat → List Nat
  | [], _ => []
  | f :: fs, i =>
      (if (mode &&& (1 <<< (31 - i))) ≠ 0 then [f] else []) ++
        gModeFlagChars mode fs (i + 1)

def gModeRwxChars (mode : Nat) : List Nat → Nat → List Nat
  | [], _ => []
  | c :: cs, j =>
      (if (mode &&& (1 <<< (8 - j))) ≠ 0 then [c] else [45]) ++
        gModeRwxChars mode cs (j + 1)

def gModePrefix (mode : Nat) : List Nat :=
  let fl := gModeFlagChars mode (strC "dalTLDpSugct?") 0
  if fl = [] then [45] else fl

def gModeString (mode : Nat) : List Nat :=
  gModePrefix mode ++ gModeRwxChars mode (strC "rwxrwxrwx") 0

theorem iofs_mode_predicate_examples :
    gModeIsDir 2147483648 = true ∧ gModeIsDir 0 = false ∧
    gModeIsDir 493 = false ∧ gModeIsRegular 0 = true ∧
    gModeIsRegular 493 = true ∧ gModeIsRegular 2147483648 = false := by decide

theorem iofs_mode_bits_examples :
    gModePerm 493 = 493 ∧ gModePerm 511 = 511 ∧ gModePerm 512 = 0 ∧
    gModePerm 4294967295 = 511 ∧ gModeType 2147483648 = 2147483648 ∧
    gModeType 493 = 0 ∧ gModeType 33554432 = 33554432 := by decide

theorem iofs_mode_perm_le (mode : Nat) : gModePerm mode ≤ 511 := by
  unfold gModePerm
  exact Nat.and_le_right

theorem iofs_mode_string_examples :
    gModeString 0 = strC "----------" ∧
    gModeString 493 = strC "-rwxr-xr-x" ∧
    gModeString 2147483648 = strC "d---------" ∧
    gModeString (2147483648 + 493) = strC "drwxr-xr-x" ∧
    gModeString (1 <<< 31 ||| 1 <<< 24 ||| 493) = strC "dSrwxr-xr-x" ∧
    gModeString ((1 <<< 32) - 1) = strC "dalTLDpSugct?rwxrwxrwx" := by decide

theorem gModeRwxChars_length (mode : Nat) (cs : List Nat) (j : Nat) :
    (gModeRwxChars mode cs j).length = cs.length := by
  induction cs generalizing j with
  | nil => rfl
  | cons c cs ih =>
      unfold gModeRwxChars
      by_cases hc : (mode &&& (1 <<< (8 - j))) ≠ 0
      · simp [hc, ih]
      · simp [hc, ih]

theorem iofs_mode_string_rwx_length (mode : Nat) :
    (gModeRwxChars mode (strC "rwxrwxrwx") 0).length = 9 := by
  rw [gModeRwxChars_length]; decide

end IofsPolicy

namespace ZigDebugExprMoreC

def gZBytesLE : Nat → Nat → List Nat
  | 0, _ => []
  | n + 1, value => value % 256 :: gZBytesLE n (value / 256)

def gZAppendU8 (value : Nat) : List Nat := gZBytesLE 1 value
def gZAppendU16 (value : Nat) : List Nat := gZBytesLE 2 value
def gZAppendU32 (value : Nat) : List Nat := gZBytesLE 4 value

def gZAppendUlebAux : Nat → Nat → List Nat
  | 0, v => [v]
  | n + 1, v =>
      if v < 128 then [v]
      else (128 + v % 128) :: gZAppendUlebAux n (v / 128)

def gZAppendUleb (v : Nat) : List Nat := gZAppendUlebAux (v + 1) v

def gZAppendSlebAux : Nat → Nat → List Nat
  | 0, v => [v]
  | n + 1, v =>
      if v < 64 then [v]
      else if v < 128 then [128 + v % 128, 0]
      else (128 + v % 128) :: gZAppendSlebAux n (v / 128)

def gZAppendSlebNonneg (v : Nat) : List Nat := gZAppendSlebAux (v + 1) v

theorem zigdebug_bytes_le_length (count value : Nat) :
    (gZBytesLE count value).length = count := by
  induction count generalizing value with
  | zero => rfl
  | succ n ih => simp [gZBytesLE, ih]

theorem zigdebug_bytes_le_bounds (count value : Nat) :
    ∀ b, b ∈ gZBytesLE count value → b < 256 := by
  induction count generalizing value with
  | zero => intro b hb; simp [gZBytesLE] at hb
  | succ n ih =>
      intro b hb
      simp [gZBytesLE] at hb
      rcases hb with hb | hb
      · subst hb
        exact Nat.mod_lt _ (by decide)
      · exact ih (value / 256) b hb

theorem zigdebug_u8_u16_u32_examples :
    gZAppendU8 0 = [0] ∧
    gZAppendU8 0x1234 = [0x34] ∧
    gZAppendU16 0x1234 = [0x34, 0x12] ∧
    gZAppendU16 0xFFFF = [255, 255] ∧
    gZAppendU32 0x12345678 = [0x78, 0x56, 0x34, 0x12] ∧
    gZAppendU32 0 = [0, 0, 0, 0] := by decide

theorem zigdebug_uleb_examples :
    gZAppendUleb 0 = [0] ∧ gZAppendUleb 127 = [127] ∧
    gZAppendUleb 128 = [128, 1] ∧ gZAppendUleb 300 = [172, 2] ∧
    gZAppendUleb 624485 = [229, 142, 38] := by decide

theorem zigdebug_sleb_examples :
    gZAppendSlebNonneg 0 = [0] ∧ gZAppendSlebNonneg 63 = [63] ∧
    gZAppendSlebNonneg 64 = [192, 0] ∧ gZAppendSlebNonneg 127 = [255, 0] ∧
    gZAppendSlebNonneg 128 = [128, 1] ∧ gZAppendSlebNonneg 300 = [172, 2] ∧
    gZAppendSlebNonneg 1000 = [232, 7] := by decide

def gZAppendUlebDecode : List Nat → Option Nat
  | [] => none
  | b :: rest =>
      if b < 128 then some b
      else
        match gZAppendUlebDecode rest with
        | some r => some ((b - 128) + 128 * r)
        | none => none

theorem zigdebug_uleb_aux_decode (n : Nat) :
    ∀ v, v < n → gZAppendUlebDecode (gZAppendUlebAux n v) = some v := by
  induction n with
  | zero => intro v h; omega
  | succ n ih =>
      intro v h
      by_cases hv : v < 128
      · simp [gZAppendUlebAux, gZAppendUlebDecode, hv]
      · have hdiv : v / 128 < v := Nat.div_lt_self (by omega) (by decide)
        have hlt : v / 128 < n := by omega
        have hrec := ih (v / 128) hlt
        have hnotv : ¬ v < 128 := by omega
        have hnot : ¬ 128 + v % 128 < 128 := by omega
        simp [gZAppendUlebAux, gZAppendUlebDecode, hnotv, hnot, hrec]
        exact Nat.mod_add_div v 128

theorem zigdebug_uleb_decode (v : Nat) :
    gZAppendUlebDecode (gZAppendUleb v) = some v := by
  unfold gZAppendUleb
  exact zigdebug_uleb_aux_decode (v + 1) v (by omega)

theorem zigdebug_sleb_aux_decode (n : Nat) :
    ∀ v, v < n → gZAppendUlebDecode (gZAppendSlebAux n v) = some v := by
  induction n with
  | zero => intro v h; omega
  | succ n ih =>
      intro v h
      by_cases h64 : v < 64
      · have h128 : v < 128 := by omega
        simp [gZAppendSlebAux, gZAppendUlebDecode, h64, h128]
      · by_cases h128 : v < 128
        · have hvmod : v % 128 = v := Nat.mod_eq_of_lt h128
          have hnot : ¬ 128 + v % 128 < 128 := by omega
          simp [gZAppendSlebAux, gZAppendUlebDecode, h64, h128, hnot, hvmod]
        · have hdiv : v / 128 < v := Nat.div_lt_self (by omega) (by decide)
          have hlt : v / 128 < n := by omega
          have hrec := ih (v / 128) hlt
          have h64' : ¬ v < 64 := by omega
          have hnot : ¬ 128 + v % 128 < 128 := by omega
          simp [gZAppendSlebAux, gZAppendUlebDecode, h64', h128, hnot, hrec]
          exact Nat.mod_add_div v 128

theorem zigdebug_sleb_decode_nonneg (v : Nat) :
    gZAppendUlebDecode (gZAppendSlebNonneg v) = some v := by
  unfold gZAppendSlebNonneg
  exact zigdebug_sleb_aux_decode (v + 1) v (by omega)


def gZWriteOpcode (opcode : Nat) : List Nat := gZBytesLE 1 opcode
def gZWriteAddr (address : Nat) : List Nat := 3 :: gZBytesLE 8 address
def gZWriteAddrx (index : Nat) : List Nat := 161 :: gZAppendUleb index
def gZWriteBra (offset : Nat) : List Nat := 40 :: gZAppendSlebNonneg offset
def gZWriteBreg (reg offset : Nat) : List Nat :=
  if reg < 32 then (112 + reg) :: gZAppendSlebNonneg offset
  else 146 :: (gZAppendUleb reg ++ gZAppendSlebNonneg offset)
def gZWriteBregx (reg offset : Nat) : List Nat :=
  146 :: (gZAppendUleb reg ++ gZAppendUleb offset)
def gZWriteCall (offset : Nat) : List Nat := 152 :: gZBytesLE 2 offset
def gZWriteCallRef (offset : Nat) : List Nat := 154 :: gZBytesLE 4 offset
def gZWriteConst (value : Nat) : List Nat := 17 :: gZAppendSlebNonneg value
def gZWriteConstType (typeIndex value : Nat) : List Nat :=
  164 :: (gZAppendUleb typeIndex ++ gZAppendSlebNonneg value)
def gZWriteConstx (index : Nat) : List Nat := 162 :: gZAppendUleb index
def gZWriteConvert (typeIndex : Nat) : List Nat := 168 :: gZAppendUleb typeIndex
def gZWriteDerefSize (size : Nat) : List Nat := 148 :: gZBytesLE 1 size
def gZWriteDerefType (typeIndex : Nat) : List Nat := 166 :: gZAppendUleb typeIndex
def gZWriteEntryValue (length : Nat) : List Nat := 163 :: gZAppendUleb length
def gZWriteFbreg (offset : Nat) : List Nat := 145 :: gZAppendSlebNonneg offset
def gZWriteImplicitValue (length : Nat) : List Nat := 158 :: gZAppendUleb length
def gZWriteLiteral (value : Nat) : List Nat :=
  if value < 31 then gZBytesLE 1 (48 + value) else 16 :: gZAppendUleb value

theorem zigdebug_bytes_le_nil (value : Nat) : gZBytesLE 0 value = [] := rfl

theorem zigdebug_bytes_le_succ (n value : Nat) :
    gZBytesLE (n + 1) value = value % 256 :: gZBytesLE n (value / 256) := rfl

theorem zigdebug_write_examples :
    gZWriteOpcode 0x91 = [145] ∧
    gZWriteAddr 0x0102030405060708 = [3, 8, 7, 6, 5, 4, 3, 2, 1] ∧
    gZWriteAddrx 300 = [161, 172, 2] ∧
    gZWriteBra 1000 = [40, 232, 7] ∧
    gZWriteBreg 5 1000 = [117, 232, 7] ∧
    gZWriteBreg 40 300 = [146, 40, 172, 2] ∧
    gZWriteBregx 5 300 = [146, 5, 172, 2] ∧
    gZWriteCall 0x1234 = [152, 0x34, 0x12] ∧
    gZWriteCallRef 0x12345678 = [154, 0x78, 0x56, 0x34, 0x12] ∧
    gZWriteConst 64 = [17, 192, 0] ∧
    gZWriteConstType 300 1000 = [164, 172, 2, 232, 7] ∧
    gZWriteConstx 300 = [162, 172, 2] ∧
    gZWriteConvert 128 = [168, 128, 1] ∧
    gZWriteDerefSize 0x1234 = [148, 0x34] ∧
    gZWriteDerefType 300 = [166, 172, 2] ∧
    gZWriteEntryValue 300 = [163, 172, 2] ∧
    gZWriteFbreg 64 = [145, 192, 0] ∧
    gZWriteImplicitValue 300 = [158, 172, 2] ∧
    gZWriteLiteral 0 = [48] ∧ gZWriteLiteral 30 = [78] ∧
    gZWriteLiteral 31 = [16, 31] ∧ gZWriteLiteral 300 = [16, 172, 2] := by decide

theorem zigdebug_write_addr_length (address : Nat) :
    (gZWriteAddr address).length = 9 := by
  simp [gZWriteAddr, zigdebug_bytes_le_length]

theorem zigdebug_write_call_length (offset : Nat) :
    (gZWriteCall offset).length = 3 := by
  simp [gZWriteCall, zigdebug_bytes_le_length]

theorem zigdebug_write_call_ref_length (offset : Nat) :
    (gZWriteCallRef offset).length = 5 := by
  simp [gZWriteCallRef, zigdebug_bytes_le_length]

theorem zigdebug_write_bregx_length (reg offset : Nat) :
    (gZWriteBregx reg offset).length =
      1 + (gZAppendUleb reg).length + (gZAppendUleb offset).length := by
  simp [gZWriteBregx]
  omega

theorem zigdebug_write_breg_small (reg offset : Nat) (h : reg < 32) :
    gZWriteBreg reg offset = (112 + reg) :: gZAppendSlebNonneg offset := by
  unfold gZWriteBreg
  simp [h]

theorem zigdebug_write_breg_large (reg offset : Nat) (h : ¬ reg < 32) :
    gZWriteBreg reg offset = 146 :: (gZAppendUleb reg ++ gZAppendSlebNonneg offset) := by
  unfold gZWriteBreg
  simp [h]

theorem zigdebug_write_literal_small (v : Nat) (h : v < 31) :
    gZWriteLiteral v = gZBytesLE 1 (48 + v) := by
  unfold gZWriteLiteral
  simp [h]

theorem zigdebug_write_literal_large (v : Nat) (h : ¬ v < 31) :
    gZWriteLiteral v = 16 :: gZAppendUleb v := by
  unfold gZWriteLiteral
  simp [h]

theorem zigdebug_uleb_nonempty (v : Nat) : gZAppendUleb v ≠ [] := by
  intro h
  have hd := zigdebug_uleb_decode v
  rw [h] at hd
  simp [gZAppendUlebDecode] at hd

theorem zigdebug_sleb_nonempty (v : Nat) : gZAppendSlebNonneg v ≠ [] := by
  intro h
  have hd := zigdebug_sleb_decode_nonneg v
  rw [h] at hd
  simp [gZAppendUlebDecode] at hd

end ZigDebugExprMoreC

end XDesign.Stdlib.PlatformMoreC
