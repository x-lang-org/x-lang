/-
  XDesign.Stdlib.CompatGoMoreI
  ----------------------------
  Additional Lean 4 contract models for pure helper families in the Go build
  context compatibility module `stdlib/ext/compat-go/gobuild.x`:

  * path/directory predicates and slash normalization (`is_dir`,
    `is_local_import`, `to_slash`, `split_path_list`, `target_list_separator`);
  * architecture-letter constants (`arch_char`, `arch_char_error`);
  * string-list membership and deduplicating merge (`list_contains`,
    `merge_strings`);
  * known GOOS/GOARCH name tables (`is_known_goos`, `is_known_goarch`);
  * quoted-import extraction (`quoted_at`).

  Earlier ledgers inspected: `StdlibCompatGoMore` through `CompatGoMoreH`
  (`ProofLedgerCompatGoMoreG.md`, `ProofLedgerCompatGoMoreH.md`) and
  `StdlibCompatGo2`/`StdlibCompatPure`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatGoMoreI

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace GoBuildMoreI

def gBLast? : List Nat → Option Nat
  | [] => none
  | [c] => some c
  | _ :: c :: cs => gBLast? (c :: cs)

def gBIsDir (p : List Nat) : Bool :=
  if p = [] then true
  else if p = [46] then true
  else if p = [46, 46] then true
  else
    match gBLast? p with
    | some 47 => true
    | some 92 => true
    | _ => false

theorem gBLast?_snoc (pre : List Nat) (c : Nat) :
    gBLast? (pre ++ [c]) = some c := by
  induction pre with
  | nil => rfl
  | cons a as ih =>
      cases as with
      | nil => simp [gBLast?]
      | cons b bs =>
          simp [gBLast?]
          exact ih

theorem gobuild_is_dir_examples :
    gBIsDir [] = true ∧
    gBIsDir (strC ".") = true ∧
    gBIsDir (strC "..") = true ∧
    gBIsDir (strC "a/") = true ∧
    gBIsDir (strC "a\\") = true ∧
    gBIsDir (strC "a") = false ∧
    gBIsDir (strC ".a") = false ∧
    gBIsDir (strC "a.b") = false := by decide

theorem gobuild_is_dir_slash_suffix (pre : List Nat) :
    gBIsDir (pre ++ [47]) = true := by
  unfold gBIsDir
  rw [gBLast?_snoc pre 47]
  have hne : pre ++ [47] ≠ [] := by simp
  have hdot : pre ++ [47] ≠ [46] := by
    intro h
    have hlast := gBLast?_snoc pre 47
    rw [h] at hlast
    simp [gBLast?] at hlast
  have hdotdot : pre ++ [47] ≠ [46, 46] := by
    intro h
    have hlast := gBLast?_snoc pre 47
    rw [h] at hlast
    simp [gBLast?] at hlast
  simp [hne, hdot, hdotdot]

def gBIsLocal : List Nat → Bool
  | [] => false
  | 46 :: rest =>
      if rest = [] then true
      else if rest = [46] then true
      else if rest.head? = some 47 then true
      else
        match rest with
        | 46 :: 47 :: _ => true
        | _ => false
  | 47 :: _ => true
  | 92 :: _ => true
  | _ => false

theorem gobuild_is_local_import_examples :
    gBIsLocal [] = false ∧
    gBIsLocal (strC ".") = true ∧
    gBIsLocal (strC "..") = true ∧
    gBIsLocal (strC "./a") = true ∧
    gBIsLocal (strC "../a") = true ∧
    gBIsLocal (strC "/a") = true ∧
    gBIsLocal (strC "\\a") = true ∧
    gBIsLocal (strC ".a") = false ∧
    gBIsLocal (strC "...") = false ∧
    gBIsLocal (strC "a") = false ∧
    gBIsLocal (strC "a/b") = false ∧
    gBIsLocal (strC "a.b") = false := by decide

theorem gobuild_is_local_import_slash (rest : List Nat) :
    gBIsLocal (47 :: rest) = true := rfl

theorem gobuild_is_local_import_backslash (rest : List Nat) :
    gBIsLocal (92 :: rest) = true := rfl

def gBToSlashChar (c : Nat) : Nat := if c = 92 then 47 else c

def gBToSlash (s : List Nat) : List Nat := s.map gBToSlashChar

theorem gobuild_to_slash_length (s : List Nat) :
    (gBToSlash s).length = s.length := by
  simp [gBToSlash]

theorem gobuild_to_slash_no_backslash (s : List Nat) :
    92 ∉ gBToSlash s := by
  induction s with
  | nil => simp [gBToSlash]
  | cons c cs ih =>
      unfold gBToSlash at ih ⊢
      simp only [List.map_cons]
      by_cases h : c = 92
      · subst h
        simp [gBToSlashChar, ih]
      · have h' : 92 ≠ c := fun hh => h hh.symm
        simp [gBToSlashChar, h, h', ih]

theorem gobuild_to_slash_idempotent (s : List Nat) :
    gBToSlash (gBToSlash s) = gBToSlash s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      unfold gBToSlash at ih ⊢
      simp only [List.map_cons] at ih ⊢
      by_cases h : c = 92
      · subst h
        simp [gBToSlashChar, ih]
      · simp [gBToSlashChar, h, ih]

theorem gobuild_to_slash_examples :
    gBToSlash (strC "a\\b\\c") = strC "a/b/c" ∧
    gBToSlash (strC "\\\\") = strC "//" ∧
    gBToSlash (strC "abc") = strC "abc" ∧
    gBToSlash [] = [] := by decide

def gBSplitSemiAux (cur : List Nat) : List Nat → List (List Nat)
  | [] => [cur.reverse]
  | c :: cs =>
      if c = 59 then cur.reverse :: gBSplitSemiAux [] cs
      else gBSplitSemiAux (c :: cur) cs

def gBSplitSemi (s : List Nat) : List (List Nat) :=
  if s = [] then [] else gBSplitSemiAux [] s

theorem gobuild_split_path_list_examples :
    gBSplitSemi [] = [] ∧
    gBSplitSemi (strC "a") = [[97]] ∧
    gBSplitSemi (strC "a;b") = [[97], [98]] ∧
    gBSplitSemi (strC ";") = [[], []] ∧
    gBSplitSemi (strC "a;") = [[97], []] ∧
    gBSplitSemi (strC ";b") = [[], [98]] ∧
    gBSplitSemi (strC "a;;b") = [[97], [], [98]] := by decide

def gBTargetSep : List Nat := [59]

theorem gobuild_target_separator_contract : gBTargetSep = [59] := rfl

def gBArchChar : List Nat := [63]

def gBArchCharError : List Nat := strC "architecture letter no longer used"

theorem gobuild_arch_char_contract :
    gBArchChar = [63] ∧
    gBArchCharError = strC "architecture letter no longer used" := by
  constructor <;> rfl

def gBContains : List (List Nat) → List Nat → Bool
  | [], _ => false
  | x :: xs, v => (x == v) || gBContains xs v

theorem gobuild_list_contains_iff (items : List (List Nat)) (value : List Nat) :
    gBContains items value = true ↔ value ∈ items := by
  induction items with
  | nil => simp [gBContains]
  | cons x xs ih =>
      simp [gBContains, ih]
      constructor
      · intro h
        rcases h with h | h
        · exact Or.inl h.symm
        · exact Or.inr h
      · intro h
        rcases h with h | h
        · exact Or.inl h.symm
        · exact Or.inr h

theorem gobuild_list_contains_examples :
    gBContains [] (strC "a") = false ∧
    gBContains [strC "a", strC "b"] (strC "b") = true ∧
    gBContains [strC "a", strC "b"] (strC "c") = false ∧
    gBContains [strC "a"] (strC "A") = false := by decide

def gBMergeAux (out : List (List Nat)) : List (List Nat) → List (List Nat)
  | [] => out
  | x :: xs =>
      if gBContains out x then gBMergeAux out xs
      else gBMergeAux (out ++ [x]) xs

def gBMerge (dst src : List (List Nat)) : List (List Nat) :=
  gBMergeAux dst src

theorem gobuild_merge_strings_aux_mem (out src : List (List Nat)) (x : List Nat) :
    x ∈ gBMergeAux out src ↔ x ∈ out ∨ x ∈ src := by
  induction src generalizing out with
  | nil => simp [gBMergeAux]
  | cons a as ih =>
      simp only [List.mem_cons]
      by_cases h : gBContains out a = true
      · have ha : a ∈ out := (gobuild_list_contains_iff out a).mp h
        simp [gBMergeAux, h]
        rw [ih]
        constructor
        · rintro (hx | hx)
          · exact Or.inl hx
          · exact Or.inr (Or.inr hx)
        · rintro (hx | hx | hx)
          · exact Or.inl hx
          · subst hx; exact Or.inl ha
          · exact Or.inr hx
      · have hnot : gBContains out a = false := by
          cases hb : gBContains out a <;> simp_all
        simp [gBMergeAux, hnot]
        rw [ih (out ++ [a]), List.mem_append]
        constructor
        · rintro ((hx | hx) | hx)
          · exact Or.inl hx
          · simp only [List.mem_singleton] at hx
            exact Or.inr (Or.inl hx)
          · exact Or.inr (Or.inr hx)
        · rintro (hx | hx | hx)
          · exact Or.inl (Or.inl hx)
          · exact Or.inl (Or.inr (by simp [hx]))
          · exact Or.inr hx

theorem gobuild_merge_strings_mem (dst src : List (List Nat)) (x : List Nat) :
    x ∈ gBMerge dst src ↔ x ∈ dst ∨ x ∈ src := by
  unfold gBMerge
  exact gobuild_merge_strings_aux_mem dst src x

theorem gobuild_merge_strings_examples :
    gBMerge [] [] = [] ∧
    gBMerge [] [strC "a", strC "b"] = [strC "a", strC "b"] ∧
    gBMerge [strC "a"] [strC "a", strC "b", strC "a"] = [strC "a", strC "b"] ∧
    gBMerge [strC "b", strC "a"] [strC "a", strC "c"] = [strC "b", strC "a", strC "c"] := by decide

def gBGoosList : List (List Nat) :=
  [strC "aix", strC "android", strC "darwin", strC "dragonfly", strC "freebsd",
   strC "hurd", strC "illumos", strC "ios", strC "js", strC "linux", strC "nacl",
   strC "netbsd", strC "openbsd", strC "plan9", strC "solaris", strC "wasip1",
   strC "windows", strC "zos"]

def gBGoarchList : List (List Nat) :=
  [strC "386", strC "amd64", strC "amd64p32", strC "arm", strC "armbe",
   strC "arm64", strC "arm64be", strC "loong64", strC "mips", strC "mipsle",
   strC "mips64", strC "mips64le", strC "mips64p32", strC "mips64p32le",
   strC "ppc", strC "ppc64", strC "ppc64le", strC "riscv", strC "riscv64",
   strC "s390", strC "s390x", strC "sparc", strC "sparc64", strC "wasm"]

def gBIsKnownGoos (s : List Nat) : Bool := gBContains gBGoosList s
def gBIsKnownGoarch (s : List Nat) : Bool := gBContains gBGoarchList s

theorem gobuild_is_known_goos_contract (s : List Nat) :
    gBIsKnownGoos s = true ↔ s ∈ gBGoosList := by
  unfold gBIsKnownGoos
  exact gobuild_list_contains_iff gBGoosList s

theorem gobuild_is_known_goarch_contract (s : List Nat) :
    gBIsKnownGoarch s = true ↔ s ∈ gBGoarchList := by
  unfold gBIsKnownGoarch
  exact gobuild_list_contains_iff gBGoarchList s

theorem gobuild_known_lists_length :
    gBGoosList.length = 18 ∧ gBGoarchList.length = 24 := by decide

theorem gobuild_is_known_examples :
    gBIsKnownGoos (strC "linux") = true ∧
    gBIsKnownGoos (strC "windows") = true ∧
    gBIsKnownGoos (strC "wasip1") = true ∧
    gBIsKnownGoos (strC "zos") = true ∧
    gBIsKnownGoos (strC "Linux") = false ∧
    gBIsKnownGoos (strC "") = false ∧
    gBIsKnownGoarch (strC "amd64") = true ∧
    gBIsKnownGoarch (strC "arm64") = true ∧
    gBIsKnownGoarch (strC "wasm") = true ∧
    gBIsKnownGoarch (strC "x86") = false := by decide

def gBTakeUntilQuote : List Nat → Option (List Nat × List Nat)
  | [] => none
  | c :: cs =>
      if c = 34 then some ([], cs)
      else
        match gBTakeUntilQuote cs with
        | some (pre, rest) => some (c :: pre, rest)
        | none => none

def gBQuotedAt (line : List Nat) (start : Nat) : List Nat :=
  match gBTakeUntilQuote (line.drop start) with
  | none => []
  | some (_, after) =>
      match gBTakeUntilQuote after with
      | none => []
      | some (content, _) => content

theorem gobuild_take_until_quote_none (s : List Nat) :
    gBTakeUntilQuote s = none ↔ 34 ∉ s := by
  induction s with
  | nil => simp [gBTakeUntilQuote]
  | cons c cs ih =>
      by_cases hc : c = 34
      · simp [gBTakeUntilQuote, hc]
      · have hnone_iff : gBTakeUntilQuote (c :: cs) = none ↔ gBTakeUntilQuote cs = none := by
          cases hcs : gBTakeUntilQuote cs with
          | none => simp [gBTakeUntilQuote, hc, hcs]
          | some p =>
              obtain ⟨pre, rest⟩ := p
              simp [gBTakeUntilQuote, hc, hcs]
        rw [hnone_iff, ih]
        constructor
        · intro hcs_mem hmem
          rcases List.mem_cons.mp hmem with h1 | h1
          · exact hc h1.symm
          · exact hcs_mem h1
        · intro hmem hmemcs
          exact hmem (List.mem_cons.mpr (Or.inr hmemcs))

theorem gobuild_no_quote_drop (line : List Nat) (h : 34 ∉ line) (start : Nat) :
    34 ∉ line.drop start := by
  induction start generalizing line with
  | zero => simpa using h
  | succ k ih =>
      cases line with
      | nil => simp
      | cons c cs =>
          have hcs : 34 ∉ cs := by
            intro hh
            exact h (List.mem_cons.mpr (Or.inr hh))
          exact ih cs hcs

theorem gobuild_quoted_at_no_quote (line : List Nat) (start : Nat) (h : 34 ∉ line) :
    gBQuotedAt line start = [] := by
  unfold gBQuotedAt
  have hdrop := gobuild_no_quote_drop line h start
  have hnone := (gobuild_take_until_quote_none (line.drop start)).mpr hdrop
  simp [hnone]

theorem gobuild_quoted_at_examples :
    gBQuotedAt (strC "\"abc\"") 0 = strC "abc" ∧
    gBQuotedAt (strC "import \"fmt\"") 0 = strC "fmt" ∧
    gBQuotedAt (strC "import \"fmt\" // \"x\"") 0 = strC "fmt" ∧
    gBQuotedAt (strC "import \"fmt\" // \"x\"") 7 = strC "fmt" ∧
    gBQuotedAt (strC "\"a\" \"b\"") 0 = strC "a" ∧
    gBQuotedAt (strC "\"a\" \"b\"") 4 = strC "b" ∧
    gBQuotedAt (strC "\"unclosed") 0 = [] ∧
    gBQuotedAt (strC "no quotes") 0 = [] ∧
    gBQuotedAt [] 0 = [] := by decide

end GoBuildMoreI

end XDesign.Stdlib.CompatGoMoreI
