import XDesign.StdlibNetPath

namespace XDesign.Stdlib.PathMore

open XDesign.Stdlib.NetPath
open XDesign.Stdlib.NetPath.Path
open XDesign.Stdlib.NetPath.Path2

/-! ## Separator normalization (`path_to_slash_style`, `path_from_slash_style`) -/

def toSlashStyle (w : Bool) (v : Str) : Str :=
  if w then v.map (fun c => if c = chBackslash then chSlash else c) else v

def fromSlashStyle (w : Bool) (v : Str) : Str :=
  if w then v.map (fun c => if c = chSlash then chBackslash else c) else v

theorem slashStyle_posix (v : Str) :
    toSlashStyle false v = v ∧ fromSlashStyle false v = v := by
  simp [toSlashStyle, fromSlashStyle]

theorem slashStyle_length (w : Bool) (v : Str) :
    (toSlashStyle w v).length = v.length ∧ (fromSlashStyle w v).length = v.length := by
  cases w <;> simp [toSlashStyle, fromSlashStyle]

theorem slashStyle_idempotent (w : Bool) (v : Str) :
    toSlashStyle w (toSlashStyle w v) = toSlashStyle w v ∧
    fromSlashStyle w (fromSlashStyle w v) = fromSlashStyle w v := by
  cases w with
  | false => exact ⟨rfl, rfl⟩
  | true =>
      constructor
      · have hstep : ∀ c : Nat,
            (if (if c = chBackslash then chSlash else c) = chBackslash
              then chSlash else (if c = chBackslash then chSlash else c))
              = (if c = chBackslash then chSlash else c) := by
          intro c
          by_cases hc : c = chBackslash
          · simp [hc, chBackslash, chSlash]
          · simp [hc]
        simp only [toSlashStyle, ↓reduceIte, List.map_map]
        apply List.map_congr_left
        intro c _
        exact hstep c
      · have hstep : ∀ c : Nat,
            (if (if c = chSlash then chBackslash else c) = chSlash
              then chBackslash else (if c = chSlash then chBackslash else c))
              = (if c = chSlash then chBackslash else c) := by
          intro c
          by_cases hc : c = chSlash
          · simp [hc, chSlash, chBackslash]
          · simp [hc]
        simp only [fromSlashStyle, ↓reduceIte, List.map_map]
        apply List.map_congr_left
        intro c _
        exact hstep c

theorem slashStyle_no_separators (v : Str) :
    (∀ c ∈ toSlashStyle true v, c ≠ chBackslash) ∧
    (∀ c ∈ fromSlashStyle true v, c ≠ chSlash) := by
  constructor
  · induction v with
    | nil => intro c hc; simp [toSlashStyle] at hc
    | cons x xs ih =>
        intro c hc
        simp only [toSlashStyle, ↓reduceIte] at hc
        rw [List.mem_map] at hc
        rcases hc with ⟨d, hd, rfl⟩
        by_cases hx : d = chBackslash
        · simp [hx, chSlash, chBackslash]
        · simp [hx]
  · induction v with
    | nil => intro c hc; simp [fromSlashStyle] at hc
    | cons x xs ih =>
        intro c hc
        simp only [fromSlashStyle, ↓reduceIte] at hc
        rw [List.mem_map] at hc
        rcases hc with ⟨d, hd, rfl⟩
        by_cases hx : d = chSlash
        · simp [hx, chSlash, chBackslash]
        · simp [hx]

theorem slashStyle_windows_roundtrip (v : Str) :
    fromSlashStyle true (toSlashStyle true v) =
      v.map (fun c => if isSep true c then chBackslash else c) ∧
    toSlashStyle true (fromSlashStyle true v) =
      v.map (fun c => if isSep true c then chSlash else c) := by
  have hisSep : ∀ c : Nat, isSep true c = true ↔ c = chSlash ∨ c = chBackslash := by
    intro c
    unfold isSep
    simp [Bool.or_eq_true, decide_eq_true_eq]
  constructor
  · have hstep : ∀ c : Nat,
        (if (if c = chBackslash then chSlash else c) = chSlash
          then chBackslash else (if c = chBackslash then chSlash else c))
          = (if isSep true c then chBackslash else c) := by
      intro c
      by_cases hs : isSep true c = true
      · rw [ite_eq_left hs]
        rcases (hisSep c).mp hs with rfl | rfl <;> simp [chSlash, chBackslash]
      · have h1 : c ≠ chBackslash := by
          intro e; subst e; unfold isSep at hs; simp [chBackslash, chSlash] at hs
        have h2 : c ≠ chSlash := by
          intro e; subst e; unfold isSep at hs; simp [chSlash] at hs
        rw [ite_eq_right hs]
        simp [h1, h2]
    have hmap : fromSlashStyle true (toSlashStyle true v) =
        (v.map (fun c => if c = chBackslash then chSlash else c)).map
          (fun c => if c = chSlash then chBackslash else c) := by
      simp [toSlashStyle, fromSlashStyle]
    rw [hmap, List.map_map]
    apply List.map_congr_left
    intro c _
    exact hstep c
  · have hstep : ∀ c : Nat,
        (if (if c = chSlash then chBackslash else c) = chBackslash
          then chSlash else (if c = chSlash then chBackslash else c))
          = (if isSep true c then chSlash else c) := by
      intro c
      by_cases hs : isSep true c = true
      · rw [ite_eq_left hs]
        rcases (hisSep c).mp hs with rfl | rfl <;> simp [chSlash, chBackslash]
      · have h1 : c ≠ chSlash := by
          intro e; subst e; unfold isSep at hs; simp [chSlash] at hs
        have h2 : c ≠ chBackslash := by
          intro e; subst e; unfold isSep at hs; simp [chBackslash, chSlash] at hs
        rw [ite_eq_right hs]
        simp [h1, h2]
    have hmap : toSlashStyle true (fromSlashStyle true v) =
        (v.map (fun c => if c = chSlash then chBackslash else c)).map
          (fun c => if c = chBackslash then chSlash else c) := by
      simp [toSlashStyle, fromSlashStyle]
    rw [hmap, List.map_map]
    apply List.map_congr_left
    intro c _
    exact hstep c

theorem slashStyle_examples :
    toSlashStyle true [67, 92, 97, 47, 98] = [67, 47, 97, 47, 98] ∧
    fromSlashStyle true [67, 47, 97, 47, 98] = [67, 92, 97, 92, 98] ∧
    toSlashStyle false [67, 92, 97] = [67, 92, 97] ∧
    fromSlashStyle false [67, 47, 97] = [67, 47, 97] := by
  decide

def foldAsciiCase (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def componentEqualStyle (w : Bool) (a b : Str) : Bool :=
  if w then decide (a.map foldAsciiCase = b.map foldAsciiCase) else decide (a = b)

theorem foldAsciiCase_idempotent (c : Nat) :
    foldAsciiCase (foldAsciiCase c) = foldAsciiCase c := by
  unfold foldAsciiCase
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have h2 : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
    simp only [ite_eq_left h, ite_eq_right h2]
  · simp only [ite_eq_right h]

theorem componentEqualStyle_iff (w : Bool) (a b : Str) :
    componentEqualStyle w a b = true ↔
      (w = true ∧ a.map foldAsciiCase = b.map foldAsciiCase) ∨
      (w = false ∧ a = b) := by
  unfold componentEqualStyle
  cases w <;> simp

theorem componentEqualStyle_symm (w : Bool) (a b : Str) :
    componentEqualStyle w a b = componentEqualStyle w b a := by
  unfold componentEqualStyle
  cases w <;> simp [eq_comm]

theorem componentEqualStyle_trans (w : Bool) (a b c : Str)
    (hab : componentEqualStyle w a b = true)
    (hbc : componentEqualStyle w b c = true) :
    componentEqualStyle w a c = true := by
  unfold componentEqualStyle at *
  cases w with
  | false =>
      simp only [Bool.false_eq_true, ↓reduceIte, decide_eq_true_eq] at hab hbc ⊢
      exact hab.trans hbc
  | true =>
      simp only [↓reduceIte, decide_eq_true_eq] at hab hbc ⊢
      exact hab.trans hbc

def pushComponent (w : Bool) (out comp : Str) : Str :=
  if out = [] then comp
  else if isSep w (Path.lastOf 0 out) = true then out ++ comp
  else out ++ [Path.sepChar w] ++ comp

theorem pushComponent_sep_left (w : Bool) (out comp : Str) (hne : out ≠ [])
    (hs : isSep w (Path.lastOf 0 out) = true) :
    pushComponent w out comp = out ++ comp := by
  unfold pushComponent
  rw [ite_eq_right hne, ite_eq_left hs]

theorem pushComponent_nosep_left (w : Bool) (out comp : Str) (hne : out ≠ [])
    (hs : isSep w (Path.lastOf 0 out) = false) :
    pushComponent w out comp = out ++ [Path.sepChar w] ++ comp := by
  unfold pushComponent
  have hns : ¬ (isSep w (Path.lastOf 0 out) = true) := by simp [hs]
  rw [ite_eq_right hne, ite_eq_right hns]

theorem pushComponent_nonempty (w : Bool) (out comp : Str)
    (h : out ≠ [] ∨ comp ≠ []) : pushComponent w out comp ≠ [] := by
  unfold pushComponent
  by_cases ho : out = []
  · rw [ite_eq_left ho]
    rcases h with h | h
    · exact absurd ho h
    · exact h
  · rw [ite_eq_right ho]
    by_cases hs : isSep w (Path.lastOf 0 out) = true
    · rw [ite_eq_left hs]
      simp [ho]
    · rw [ite_eq_right hs]
      simp [ho]


/-! ## File stem / extension (`path_file_stem_style`, source `path_extension_style` model) -/

theorem extRevAux_some_decomp_nodot (r q : Str)
    (h : Path.extRevAux r = some q) :
    ∃ a b, q = a ++ [chDot] ∧ r = a ++ chDot :: b ∧ ∀ c ∈ a, c ≠ chDot := by
  induction r generalizing q with
  | nil =>
      simp [Path.extRevAux] at h
  | cons c cs ih =>
      unfold Path.extRevAux at h
      by_cases hc : c = chDot
      · rw [ite_eq_left hc] at h
        simp only [Option.some.injEq] at h
        subst h
        exact ⟨[], cs, by simp, by simp [hc], by simp⟩
      · rw [ite_eq_right hc] at h
        cases hrec : Path.extRevAux cs with
        | none => rw [hrec] at h; simp at h
        | some q' =>
            rw [hrec] at h
            simp only [Option.some.injEq] at h
            subst h
            obtain ⟨a, b, hq, hr, hn⟩ := ih q' hrec
            refine ⟨c :: a, b, ?_, ?_, ?_⟩
            · simp [hq]
            · simp [hr]
            · intro x hx
              rw [List.mem_cons] at hx
              rcases hx with rfl | hx
              · exact hc
              · exact hn x hx

theorem extension_nonempty_dot_tail (w : Bool) (v : Str)
    (hne : Path.extension w v ≠ []) :
    ∃ s, Path.extension w v = chDot :: s ∧ ∀ c ∈ s, c ≠ chDot := by
  unfold Path.extension at hne ⊢
  cases hx : Path.extRevAux (Path.baseName w v).reverse with
  | none =>
      rw [hx] at hne
      exact absurd rfl hne
  | some r =>
      obtain ⟨a, b, hq, hrev, hn⟩ := extRevAux_some_decomp_nodot _ r hx
      refine ⟨a.reverse, ?_, ?_⟩
      · rw [hq]
        simp
      · intro c hc
        exact hn c (by simpa using hc)

def fileStemStyle (w : Bool) (v : Str) : Str :=
  let base := Path.baseName w v
  let ext := Path.extension w v
  if ext = [] then base else base.take (base.length - ext.length)

theorem fileStem_append_extension (w : Bool) (v : Str) :
    fileStemStyle w v ++ Path.extension w v = Path.baseName w v := by
  cases hx : Path.extRevAux (Path.baseName w v).reverse with
  | none =>
      have he : Path.extension w v = [] := by
        unfold Path.extension
        rw [hx]
      unfold fileStemStyle
      rw [he]
      simp
  | some r =>
      have he : Path.extension w v = r.reverse := by
        unfold Path.extension
        rw [hx]
      obtain ⟨a, b, hq, hrev, hn⟩ := extRevAux_some_decomp_nodot _ r hx
      have hrne : r.reverse ≠ [] := by
        rw [hq]
        simp
      have hbase : Path.baseName w v = b.reverse ++ r.reverse := by
        have h2 := congrArg List.reverse hrev
        rw [List.reverse_reverse] at h2
        rw [h2, hq]
        simp only [List.reverse_append, List.reverse_cons, List.reverse_nil,
          List.nil_append, List.append_assoc]
      unfold fileStemStyle
      rw [he]
      rw [ite_eq_right hrne]
      have hlen : (Path.baseName w v).length - r.reverse.length = b.reverse.length := by
        rw [hbase, List.length_append]
        omega
      rw [hlen, hbase, List.take_left]

theorem fileStem_examples :
    fileStemStyle false [97, 47, 98, 46, 99] = [98] ∧
    Path.extension false [97, 47, 98, 46, 99] = [46, 99] ∧
    fileStemStyle false [47, 97, 47, 98] = [98] ∧
    fileStemStyle false [97, 47, 46, 120] = [] ∧
    fileStemStyle false [97, 47, 98, 46] = [98] ∧
    fileStemStyle true [67, 58, 92, 97, 92, 98, 46, 116, 120, 116] = [98] ∧
    Path.extension true [67, 58, 92, 97, 92, 98, 46, 116, 120, 116] =
      [46, 116, 120, 116] := by
  decide


/-! ## Path list splitting / joining (`path_split_list_style`, `path_join_list_style`) -/

def listSepChar (w : Bool) : Nat := if w then chSemi else chColon

def splitOnChar (sep : Nat) : Str → List Str
  | [] => [[]]
  | c :: cs =>
      if c = sep then [] :: splitOnChar sep cs
      else
        match splitOnChar sep cs with
        | [] => [[c]]
        | h :: rest => (c :: h) :: rest

def splitListStyle (w : Bool) (v : Str) : List Str :=
  if v = [] then [] else splitOnChar (listSepChar w) v

def joinWith (sep : Nat) : List Str → Str
  | [] => []
  | [p] => p
  | p :: q :: qs => p ++ [sep] ++ joinWith sep (q :: qs)

def joinListStyle (w : Bool) (parts : List Str) : Str :=
  joinWith (listSepChar w) parts

theorem splitOnChar_nosep (sep : Nat) (s : Str)
    (h : ∀ c ∈ s, c ≠ sep) : splitOnChar sep s = [s] := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ sep := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ sep := fun x hx => h x (by simp [hx])
      show (if c = sep then [] :: splitOnChar sep cs
        else match splitOnChar sep cs with
          | [] => [[c]]
          | h :: rest => (c :: h) :: rest) = [c :: cs]
      rw [ite_eq_right hc, ih hcs]

theorem splitOnChar_concat_sep (sep : Nat) (a rest : Str)
    (ha : ∀ c ∈ a, c ≠ sep) :
    splitOnChar sep (a ++ sep :: rest) = a :: splitOnChar sep rest := by
  induction a generalizing rest with
  | nil => simp [splitOnChar]
  | cons c cs ih =>
      have hc : c ≠ sep := ha c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ sep := fun x hx => ha x (by simp [hx])
      rw [List.cons_append]
      show (if c = sep then [] :: splitOnChar sep (cs ++ sep :: rest)
        else match splitOnChar sep (cs ++ sep :: rest) with
          | [] => [[c]]
          | h :: t => (c :: h) :: t) = (c :: cs) :: splitOnChar sep rest
      rw [ite_eq_right hc, ih rest hcs]

theorem splitListStyle_joinListStyle (w : Bool) (parts : List Str)
    (hsep : ∀ p ∈ parts, ∀ c ∈ p, c ≠ listSepChar w)
    (hne : parts = [] ∨ joinListStyle w parts ≠ []) :
    splitListStyle w (joinListStyle w parts) = parts := by
  unfold splitListStyle joinListStyle
  have hmain : ∀ (ps : List Str), ps ≠ [] →
      (∀ p ∈ ps, ∀ c ∈ p, c ≠ listSepChar w) →
      splitOnChar (listSepChar w) (joinWith (listSepChar w) ps) = ps := by
    intro ps
    induction ps with
    | nil => intro h; exact absurd rfl h
    | cons p ps ih =>
        intro hpne hps
        cases ps with
        | nil =>
            simp only [joinWith]
            apply splitOnChar_nosep
            intro c hc
            exact hps p (by simp) c hc
        | cons q qs =>
            simp only [joinWith]
            rw [List.append_assoc, List.singleton_append]
            rw [splitOnChar_concat_sep (listSepChar w) p (joinWith (listSepChar w) (q :: qs))
              (fun c hc => hps p (by simp) c hc)]
            congr 1
            exact ih (by simp) (fun r hr => hps r (by simp [hr]))
  by_cases hv : joinWith (listSepChar w) parts = []
  · rw [ite_eq_left hv]
    rcases hne with hp | hj
    · simp [hp]
    · exact absurd hv hj
  · rw [ite_eq_right hv]
    have hpne : parts ≠ [] := by
      intro hp
      subst hp
      simp [joinWith] at hv
    exact hmain parts hpne hsep

theorem joinListStyle_splitListStyle (w : Bool) (v : Str) (hv : v ≠ []) :
    joinListStyle w (splitListStyle w v) = v := by
  unfold joinListStyle splitListStyle
  rw [ite_eq_right hv]
  have hne : ∀ (sep : Nat) (s : Str), splitOnChar sep s ≠ [] := by
    intro sep s
    induction s with
    | nil => simp [splitOnChar]
    | cons c cs ih =>
        show (if c = sep then [] :: splitOnChar sep cs
          else match splitOnChar sep cs with
            | [] => [[c]]
            | h :: t => (c :: h) :: t) ≠ []
        by_cases hc : c = sep
        · rw [ite_eq_left hc]
          simp
        · rw [ite_eq_right hc]
          cases hcs : splitOnChar sep cs with
          | nil => exact absurd hcs ih
          | cons h t => simp
  have hsplit : ∀ (sep : Nat) (s : Str), joinWith sep (splitOnChar sep s) = s := by
    intro sep s
    induction s with
    | nil => simp [splitOnChar, joinWith]
    | cons c cs ih =>
        show joinWith sep (if c = sep then [] :: splitOnChar sep cs
          else match splitOnChar sep cs with
            | [] => [[c]]
            | h :: t => (c :: h) :: t) = c :: cs
        by_cases hc : c = sep
        · rw [ite_eq_left hc]
          cases hcs : splitOnChar sep cs with
          | nil => exact absurd hcs (hne sep cs)
          | cons h t =>
              rw [hcs] at ih
              simp only [joinWith, List.nil_append, List.singleton_append]
              rw [ih, hc]
        · rw [ite_eq_right hc]
          cases hcs : splitOnChar sep cs with
          | nil => exact absurd hcs (hne sep cs)
          | cons h t =>
              rw [hcs] at ih
              cases t with
              | nil =>
                  simp only [joinWith] at ih ⊢
                  rw [ih]
              | cons t1 ts =>
                  simp only [joinWith] at ih
                  rw [← ih]
                  simp only [joinWith]
                  rw [List.cons_append]
                  congr 1
  exact hsplit (listSepChar w) v

theorem split_join_list_examples :
    splitListStyle false [97, 58, 98, 58, 58, 99] = [[97], [98], [], [99]] ∧
    splitListStyle true [97, 59, 98] = [[97], [98]] ∧
    splitListStyle true [97, 58, 98] = [[97, 58, 98]] ∧
    splitListStyle false [97, 59, 98] = [[97, 59, 98]] ∧
    joinListStyle false [[97], [98], []] = [97, 58, 98, 58] ∧
    joinListStyle true [[97], [98]] = [97, 59, 98] ∧
    joinListStyle false [] = [] ∧
    splitListStyle false [] = [] := by
  decide


/-! ## Root length / absolute predicates (`path_root_length_style`,
    `path_is_absolute_style`, `path_has_root`) -/

def rootLengthStyle (w : Bool) (v : Str) : Nat :=
  match w with
  | false =>
      match v with
      | c :: _ => if isSep false c then 1 else 0
      | [] => 0
  | true =>
      match v with
      | c0 :: c1 :: rest =>
          if isSep true c0 && isSep true c1 then 2
          else if isAsciiLetter c0 && c1 = chColon then
            match rest with
            | c2 :: _ => if isSep true c2 then 3 else 2
            | [] => 2
          else if isSep true c0 then 1 else 0
      | [c0] => if isSep true c0 then 1 else 0
      | [] => 0

def isAbsoluteStyle (w : Bool) (v : Str) : Bool :=
  match w with
  | false =>
      match v with
      | c :: _ => isSep false c
      | [] => false
  | true =>
      match v with
      | c0 :: c1 :: rest =>
          if isSep true c0 && isSep true c1 then true
          else
            match rest with
            | c2 :: _ => isAsciiLetter c0 && c1 = chColon && isSep true c2
            | [] => false
      | _ => false

def hasRootStyle (w : Bool) (v : Str) : Bool :=
  decide (rootLengthStyle w v > 0)

theorem rootLengthStyle_le_length (w : Bool) (v : Str) :
    rootLengthStyle w v ≤ v.length := by
  cases w with
  | false =>
      cases v with
      | nil => simp [rootLengthStyle]
      | cons c cs =>
          show (if isSep false c then 1 else 0) ≤ (c :: cs).length
          by_cases hc : isSep false c = true
          · rw [ite_eq_left hc]; simp
          · rw [ite_eq_right hc]; simp
  | true =>
      cases v with
      | nil => simp [rootLengthStyle]
      | cons c0 v1 =>
          cases v1 with
          | nil =>
              show (if isSep true c0 then 1 else 0) ≤ (c0 :: []).length
              by_cases hc : isSep true c0 = true
              · rw [ite_eq_left hc]; simp
              · rw [ite_eq_right hc]; simp
          | cons c1 rest =>
              show (if isSep true c0 && isSep true c1 then 2
                else if isAsciiLetter c0 && c1 = chColon then
                  match rest with
                  | c2 :: _ => if isSep true c2 then 3 else 2
                  | [] => 2
                else if isSep true c0 then 1 else 0) ≤ (c0 :: c1 :: rest).length
              by_cases hunc : (isSep true c0 && isSep true c1) = true
              · rw [ite_eq_left hunc]; simp
              · rw [ite_eq_right hunc]
                by_cases hdrive : (isAsciiLetter c0 && c1 = chColon) = true
                · rw [ite_eq_left hdrive]
                  cases rest with
                  | nil => simp
                  | cons c2 r2 =>
                      dsimp only
                      by_cases hs2 : isSep true c2 = true
                      · rw [ite_eq_left hs2]; simp
                      · rw [ite_eq_right hs2]; simp
                · rw [ite_eq_right hdrive]
                  by_cases hs0 : isSep true c0 = true
                  · rw [ite_eq_left hs0]; simp
                  · rw [ite_eq_right hs0]; simp


theorem isAbsoluteStyle_implies_rootLength_pos (w : Bool) (v : Str)
    (h : isAbsoluteStyle w v = true) : 0 < rootLengthStyle w v := by
  cases w with
  | false =>
      cases v with
      | nil => simp [isAbsoluteStyle] at h
      | cons c cs =>
          unfold isAbsoluteStyle at h
          dsimp only at h
          unfold rootLengthStyle
          dsimp only
          rw [ite_eq_left h]
          decide
  | true =>
      cases v with
      | nil => simp [isAbsoluteStyle] at h
      | cons c0 v1 =>
          cases v1 with
          | nil => simp [isAbsoluteStyle] at h
          | cons c1 rest =>
              unfold isAbsoluteStyle at h
              dsimp only at h
              unfold rootLengthStyle
              dsimp only
              by_cases hunc : (isSep true c0 && isSep true c1) = true
              · rw [ite_eq_left hunc]
                decide
              · rw [ite_eq_right hunc] at h
                rw [ite_eq_right hunc]
                cases rest with
                | nil => simp at h
                | cons c2 r2 =>
                    dsimp only at h ⊢
                    have hh := (Bool.and_eq_true _ _).mp h
                    rw [ite_eq_left hh.1]
                    rw [ite_eq_left hh.2]
                    decide

theorem windows_single_separator_root_quirk :
    rootLengthStyle true [chBackslash, 97] = 1 ∧
    isAbsoluteStyle true [chBackslash, 97] = false ∧
    hasRootStyle true [chBackslash, 97] = true ∧
    rootLengthStyle true [chSlash, 97] = 1 ∧
    isAbsoluteStyle true [chSlash, 97] = false := by
  decide

theorem isAbsoluteStyle_windows_iff (v : Str) :
    isAbsoluteStyle true v = true ↔
      (∃ c1 c2 rest, isSep true c1 = true ∧ isSep true c2 = true ∧
          v = c1 :: c2 :: rest) ∨
      (∃ c s rest, isAsciiLetter c = true ∧ isSep true s = true ∧
          v = c :: chColon :: s :: rest) := by
  cases v with
  | nil => simp [isAbsoluteStyle]
  | cons c0 v1 =>
      cases v1 with
      | nil => simp [isAbsoluteStyle]
      | cons c1 rest =>
          unfold isAbsoluteStyle
          dsimp only
          constructor
          · intro h
            by_cases hunc : (isSep true c0 && isSep true c1) = true
            · rw [ite_eq_left hunc] at h
              left
              have hp := (Bool.and_eq_true _ _).mp hunc
              exact ⟨c0, c1, rest, hp.1, hp.2, rfl⟩
            · rw [ite_eq_right hunc] at h
              right
              cases rest with
              | nil => simp at h
              | cons c2 rest2 =>
                  dsimp only at h
                  have hp := (Bool.and_eq_true _ _).mp h
                  have hp1 := (Bool.and_eq_true _ _).mp hp.1
                  have hcol : c1 = chColon := of_decide_eq_true hp1.2
                  refine ⟨c0, c2, rest2, hp1.1, hp.2, ?_⟩
                  rw [hcol]
          · intro hR
            by_cases hunc : (isSep true c0 && isSep true c1) = true
            · rw [ite_eq_left hunc]
            · rw [ite_eq_right hunc]
              rcases hR with hleft | hright
              · rcases hleft with ⟨a, b, r, ha, hb, heq⟩
                injection heq with h0 hrest
                injection hrest with h1 _
                have hp : (isSep true c0 && isSep true c1) = true := by
                  rw [h0, h1]
                  exact (Bool.and_eq_true _ _).mpr ⟨ha, hb⟩
                exact absurd hp hunc
              · rcases hright with ⟨c, s, r, hc, hs, heq⟩
                injection heq with h0 hrest
                injection hrest with h1 hrest2
                cases rest with
                | nil => simp at hrest2
                | cons c2 rest2 =>
                    dsimp only
                    injection hrest2 with h2 _
                    have hc0 : isAsciiLetter c0 = true := by
                      simpa [h0] using hc
                    have hsep2 : isSep true c2 = true := by
                      simpa [h2] using hs
                    simp [hc0, h1, hsep2]


/-! ## Path clean / components / is-clean (`path_clean_style`,
    `path_components_style`, `path_is_clean_style`) -/

def dropSepList (w : Bool) : Str → Str
  | [] => []
  | c :: cs => if isSep w c then dropSepList w cs else c :: cs

def rootInfo (w : Bool) (v : Str) : Str × Bool × Str :=
  match w with
  | false =>
      match v with
      | [] => ([], false, [])
      | c :: cs =>
          if isSep false c then ([chSlash], true, dropSepList false cs)
          else ([], false, v)
  | true =>
      match v with
      | [] => ([], false, [])
      | [c0] =>
          if isSep true c0 then ([chBackslash], true, [])
          else ([], false, v)
      | c0 :: c1 :: rest =>
          if isSep true c0 && isSep true c1 then
            ([chBackslash, chBackslash], true, dropSepList true rest)
          else if isAsciiLetter c0 && c1 = chColon then
            match rest with
            | c2 :: r2 =>
                if isSep true c2 then
                  ([c0, chColon, chBackslash], true, dropSepList true r2)
                else ([c0, chColon], false, dropSepList true rest)
            | [] => ([c0, chColon], false, [])
          else if isSep true c0 then
            ([chBackslash], true, dropSepList true (c1 :: rest))
          else ([], false, v)

def driveRoot (w : Bool) (root : Str) : Bool :=
  w && decide (root.length = 2) && decide (root.getD 1 0 = chColon)

def cleanStackStr (w : Bool) (root : Str) (st : List Str) : Str :=
  if driveRoot w root then
    match st.reverse with
    | [] => root
    | c0 :: restC =>
        root ++ c0 ++ restC.foldl (fun out c => out ++ [Path.sepChar w] ++ c) []
  else
    let body := st.reverse.foldl (fun out c => pushComponent w out c) root
    if body = [] then [chDot] else body

def componentsAux (w : Bool) (cur : Str) : Str → List Str
  | [] => if cur = [] then [] else [cur.reverse]
  | c :: cs =>
      if isSep w c then
        if cur = [] then componentsAux w [] cs
        else cur.reverse :: componentsAux w [] cs
      else componentsAux w (c :: cur) cs

def componentsOf (w : Bool) (s : Str) : List Str :=
  componentsAux w [] s

def cleanStyle (w : Bool) (v : Str) : Str :=
  if v = [] then [chDot]
  else
    let info := rootInfo w v
    let root := info.1
    let absolute := info.2.1
    let rest := info.2.2
    cleanStackStr w root (Path2.cleanFold absolute (componentsOf w rest))

def componentsStyle (w : Bool) (v : Str) : List Str :=
  let cleaned := cleanStyle w v
  if cleaned = [chDot] then []
  else
    let rl := rootLengthStyle w cleaned
    let comps := componentsOf w (cleaned.drop rl)
    if rl > 0 then cleaned.take rl :: comps else comps

def isCleanStyle (w : Bool) (v : Str) : Bool :=
  if v = [] then false else decide (cleanStyle w v = v)

theorem cleanStyle_nonempty (w : Bool) (v : Str) : cleanStyle w v ≠ [] := by
  have hstack : ∀ (root : Str) (st : List Str), cleanStackStr w root st ≠ [] := by
    intro root st
    unfold cleanStackStr
    by_cases hd : driveRoot w root = true
    · rw [ite_eq_left hd]
      have hroot : root ≠ [] := by
        unfold driveRoot at hd
        have h1 := (Bool.and_eq_true _ _).mp hd
        have h2 := (Bool.and_eq_true _ _).mp h1.1
        have hlen : root.length = 2 := of_decide_eq_true h2.2
        intro hnil
        rw [hnil] at hlen
        simp at hlen
      cases st.reverse with
      | nil => exact hroot
      | cons c0 restC =>
          intro h
          have hnil := List.append_eq_nil_iff.mp h
          have hnil2 := List.append_eq_nil_iff.mp hnil.1
          exact hroot hnil2.1
    · rw [ite_eq_right hd]
      dsimp only
      by_cases hb : (st.reverse.foldl (fun out c => pushComponent w out c) root) = []
      · rw [ite_eq_left hb]
        simp
      · rw [ite_eq_right hb]
        exact hb
  unfold cleanStyle
  by_cases hv : v = []
  · rw [ite_eq_left hv]
    simp
  · rw [ite_eq_right hv]
    exact hstack _ _

theorem componentsStyle_no_empty (w : Bool) (v : Str) :
    ∀ c ∈ componentsStyle w v, c ≠ [] := by
  have hcomps : ∀ (s cur : Str) (x : Str),
      x ∈ componentsAux w cur s → x ≠ [] := by
    intro s
    induction s with
    | nil =>
        intro cur x hx
        by_cases hc : cur = []
        · simp [componentsAux.eq_1, hc] at hx
        · simp only [componentsAux.eq_1, hc, ↓reduceIte, List.mem_singleton] at hx
          subst hx
          intro hnil
          apply hc
          have := congrArg List.reverse hnil
          simpa using this
    | cons c cs ih =>
        intro cur x hx
        by_cases hs : isSep w c = true
        · have hstep : componentsAux w cur (c :: cs) =
              (if cur = [] then componentsAux w [] cs
                else cur.reverse :: componentsAux w [] cs) := by
            rw [componentsAux.eq_2, ite_eq_left hs]
          rw [hstep] at hx
          by_cases hc : cur = []
          · rw [ite_eq_left hc] at hx
            exact ih [] x hx
          · rw [ite_eq_right hc] at hx
            rw [List.mem_cons] at hx
            rcases hx with hx0 | hx
            · rw [hx0]
              intro hnil
              apply hc
              have := congrArg List.reverse hnil
              simpa using this
            · exact ih [] x hx
        · have hstep : componentsAux w cur (c :: cs) =
              componentsAux w (c :: cur) cs := by
            rw [componentsAux.eq_2, ite_eq_right hs]
          rw [hstep] at hx
          exact ih (c :: cur) x hx
  unfold componentsStyle
  by_cases hdot : cleanStyle w v = [chDot]
  · rw [ite_eq_left hdot]
    intro c hc
    simp at hc
  · rw [ite_eq_right hdot]
    dsimp only
    by_cases hrl : rootLengthStyle w (cleanStyle w v) > 0
    · rw [ite_eq_left hrl]
      intro x hx
      rw [List.mem_cons] at hx
      rcases hx with hx0 | hx
      · rw [hx0]
        intro hnil
        have hlen : ((cleanStyle w v).take (rootLengthStyle w (cleanStyle w v))).length = 0 := by
          simp [hnil]
        rw [List.length_take] at hlen
        have hle := rootLengthStyle_le_length w (cleanStyle w v)
        omega
      · exact hcomps _ [] x hx
    · rw [ite_eq_right hrl]
      intro x hx
      exact hcomps _ [] x hx

theorem componentsStyle_examples :
    componentsStyle false [47, 97, 47, 98] = [[47], [97], [98]] ∧
    componentsStyle false [47] = [[47]] ∧
    componentsStyle false [97, 47, 47, 98] = [[97], [98]] ∧
    componentsStyle false [46] = [] ∧
    componentsStyle false [46, 46] = [[46, 46]] ∧
    componentsStyle false [] = [] ∧
    componentsStyle true [67, 58, 92, 97, 92, 98] =
      [[67, 58, 92], [97], [98]] ∧
    componentsStyle true [67, 58] = [[67, 58]] ∧
    componentsStyle true [67, 58, 97] = [[67, 58], [97]] ∧
    componentsStyle true [92, 97] = [[92], [97]] := by
  decide

theorem isCleanStyle_iff (w : Bool) (v : Str) :
    isCleanStyle w v = true ↔ v ≠ [] ∧ cleanStyle w v = v := by
  unfold isCleanStyle
  by_cases hv : v = []
  · rw [ite_eq_left hv]
    simp [hv]
  · rw [ite_eq_right hv]
    simp [hv]

theorem isCleanStyle_examples :
    isCleanStyle false [47, 97, 47, 98] = true ∧
    isCleanStyle false [97, 47, 46, 47, 98] = false ∧
    isCleanStyle false [97, 47, 47, 98] = false ∧
    isCleanStyle false [97, 47, 98, 47] = false ∧
    isCleanStyle false [47, 97, 47, 46, 46, 47, 98] = false ∧
    isCleanStyle false [97] = true ∧
    isCleanStyle false [] = false ∧
    isCleanStyle true [67, 58, 92, 97, 92, 98] = true ∧
    isCleanStyle true [67, 58, 47, 97] = false ∧
    isCleanStyle true [67, 58, 97] = true := by
  decide


/-! ## Directory name (`path_directory_name_style`) -/

def trimTrailingSepRev (w : Bool) : Str → Str
  | [] => []
  | [c] => [c]
  | c :: cs => if isSep w c then trimTrailingSepRev w cs else c :: cs

def dropWhileNotSep (w : Bool) : Str → Str
  | [] => []
  | c :: cs => if isSep w c then c :: cs else dropWhileNotSep w cs

def isDrivePrefix (w : Bool) (pfx : Str) : Bool :=
  w && decide (pfx.length = 2) && isAsciiLetter (pfx.getD 0 0) &&
    decide (pfx.getD 1 0 = chColon)

def directoryNameCore (w : Bool) (v : Str) : Str :=
  let revT := trimTrailingSepRev w v.reverse
  let rest := dropWhileNotSep w revT
  match rest with
  | [] => [chDot]
  | _ :: after =>
      match after with
      | [] => [Path.sepChar w]
      | _ :: _ =>
          let pfx := after.reverse
          if isDrivePrefix w pfx then pfx ++ [Path.sepChar w]
          else cleanStyle w pfx

def directoryNameStyle (w : Bool) (v : Str) : Str :=
  if v = [] then [chDot] else directoryNameCore w v

theorem directoryNameStyle_no_sep (w : Bool) (v : Str)
    (h : ∀ c ∈ v, isSep w c = false) : directoryNameStyle w v = [chDot] := by
  have htrim : ∀ s : Str, (∀ c ∈ s, isSep w c = false) →
      trimTrailingSepRev w s = s := by
    intro s
    induction s with
    | nil => intro _; rfl
    | cons c cs ih =>
        intro hs
        cases cs with
        | nil => rfl
        | cons d ds =>
            have hc : isSep w c = false := hs c (by simp)
            have hc' : ¬ (isSep w c = true) := by simp [hc]
            have hcs : ∀ x ∈ d :: ds, isSep w x = false :=
              fun x hx => hs x (by simp [hx])
            show (if isSep w c then trimTrailingSepRev w (d :: ds) else c :: (d :: ds))
                = c :: (d :: ds)
            rw [ite_eq_right hc']
  have hdrop : ∀ s : Str, (∀ c ∈ s, isSep w c = false) →
      dropWhileNotSep w s = [] := by
    intro s
    induction s with
    | nil => intro _; rfl
    | cons c cs ih =>
        intro hs
        have hc : isSep w c = false := hs c (by simp)
        have hcs : ∀ x ∈ cs, isSep w x = false :=
          fun x hx => hs x (by simp [hx])
        have hc' : ¬ (isSep w c = true) := by simp [hc]
        show (if isSep w c then c :: cs else dropWhileNotSep w cs) = []
        rw [ite_eq_right hc']
        exact ih hcs
  have hrev : ∀ c ∈ v.reverse, isSep w c = false := by
    intro c hc
    exact h c (by simpa using hc)
  unfold directoryNameStyle
  by_cases hv : v = []
  · rw [ite_eq_left hv]
  · rw [ite_eq_right hv]
    unfold directoryNameCore
    dsimp only
    rw [htrim v.reverse hrev, hdrop v.reverse hrev]

theorem directoryNameStyle_snoc_sep (w : Bool) (v : Str) (hv : v ≠ []) :
    directoryNameStyle w (v ++ [Path.sepChar w]) = directoryNameStyle w v := by
  have htrim_cons : ∀ s : Str, s ≠ [] →
      trimTrailingSepRev w (Path.sepChar w :: s) = trimTrailingSepRev w s := by
    intro s
    induction s with
    | nil => intro h; exact absurd rfl h
    | cons c cs ih =>
        intro _
        have hsep : isSep w (Path.sepChar w) = true := Path.sepChar_isSep w
        show trimTrailingSepRev w (Path.sepChar w :: c :: cs) = trimTrailingSepRev w (c :: cs)
        rw [trimTrailingSepRev.eq_3 w (Path.sepChar w) (c :: cs) (by simp), ite_eq_left hsep]
  have hvrev : v.reverse ≠ [] := by
    intro h
    apply hv
    have := congrArg List.reverse h
    simpa using this
  unfold directoryNameStyle
  have hne : v ++ [Path.sepChar w] ≠ [] := by
    intro h
    exact hv (List.append_eq_nil_iff.mp h).1
  rw [ite_eq_right hne, ite_eq_right hv]
  unfold directoryNameCore
  have hrev : (v ++ [Path.sepChar w]).reverse = Path.sepChar w :: v.reverse := by
    simp [List.reverse_append]
  dsimp only
  rw [hrev, htrim_cons v.reverse hvrev]

theorem directoryNameStyle_examples :
    directoryNameStyle false [] = [46] ∧
    directoryNameStyle false [97] = [46] ∧
    directoryNameStyle false [47, 97, 47, 98] = [47, 97] ∧
    directoryNameStyle false [47, 97] = [47] ∧
    directoryNameStyle false [97, 47, 98, 47, 99] = [97, 47, 98] ∧
    directoryNameStyle false [97, 47, 98, 47] = [97] ∧
    directoryNameStyle false [47, 47] = [47] ∧
    directoryNameStyle false [47, 97, 47] = [47] ∧
    directoryNameStyle true [67, 58, 92, 97] = [67, 58, 92] ∧
    directoryNameStyle true [67, 58, 92, 97, 92, 98] = [67, 58, 92, 97] ∧
    directoryNameStyle true [67, 58, 92, 97, 92] = [67, 58, 92] ∧
    directoryNameStyle true [67, 47, 97] = [67] ∧
    directoryNameStyle true [67, 58, 47, 97] = [67, 58, 92] ∧
    directoryNameStyle true [67, 97] = [46] ∧
    directoryNameStyle true [92, 92, 104, 92, 115, 92, 120] =
      [92, 92, 104, 92, 115] ∧
    directoryNameStyle true [47, 97] = [92] := by
  decide


/-! ## Local-relative predicate (`path_is_local_style`) -/

def startsLetterColon (v : Str) : Bool :=
  match v with
  | c0 :: c1 :: _ => isAsciiLetter c0 && decide (c1 = chColon)
  | _ => false

def isLocalStyle (w : Bool) (v : Str) : Bool :=
  if v = [] then false
  else if isAbsoluteStyle w v then false
  else if w && (match v with | c :: _ => isSep true c | [] => false) then false
  else if w && startsLetterColon v then false
  else
    let cleaned := cleanStyle w v
    if cleaned = [chDot, chDot] then false
    else
      match cleaned with
      | c0 :: c1 :: c2 :: _ =>
          if c0 = chDot && c1 = chDot && isSep w c2 then false else true
      | _ => true

theorem isLocalStyle_implies_not_absolute (w : Bool) (v : Str)
    (h : isLocalStyle w v = true) : isAbsoluteStyle w v = false := by
  unfold isLocalStyle at h
  by_cases hv : v = []
  · rw [ite_eq_left hv] at h
    simp at h
  · rw [ite_eq_right hv] at h
    by_cases ha : isAbsoluteStyle w v = true
    · rw [ite_eq_left ha] at h
      simp at h
    · cases hh : isAbsoluteStyle w v <;> simp_all

theorem isLocalStyle_windows_drive_rejected (c : Nat) (rest : Str)
    (hc : isAsciiLetter c = true) :
    isLocalStyle true (c :: chColon :: rest) = false := by
  unfold isLocalStyle
  have hv : (c :: chColon :: rest) ≠ [] := by simp
  rw [ite_eq_right hv]
  by_cases ha : isAbsoluteStyle true (c :: chColon :: rest) = true
  · rw [ite_eq_left ha]
  · rw [ite_eq_right ha]
    have hi := (isAsciiLetter_iff c).mp hc
    have h1 : c ≠ chSlash := by
      intro e
      rw [e] at hi
      have hbad : ¬ ((65 ≤ chSlash ∧ chSlash ≤ 90) ∨
          (97 ≤ chSlash ∧ chSlash ≤ 122)) := by decide
      exact hbad hi
    have h2 : c ≠ chBackslash := by
      intro e
      rw [e] at hi
      have hbad : ¬ ((65 ≤ chBackslash ∧ chBackslash ≤ 90) ∨
          (97 ≤ chBackslash ∧ chBackslash ≤ 122)) := by decide
      exact hbad hi
    have hcsep : isSep true c = false := by
      have hns : isSep true c ≠ true := by
        intro hsep
        unfold isSep at hsep
        simp [Bool.or_eq_true, decide_eq_true_eq] at hsep
        rcases hsep with h | h
        · exact h1 h
        · exact h2 h
      exact isSep_ne_of_not true hns
    have hlead : (true && (match c :: chColon :: rest with
        | c :: _ => isSep true c | [] => false)) = false := by
      simp [hcsep]
    have hlead' : ¬ ((true && (match c :: chColon :: rest with
        | c :: _ => isSep true c | [] => false)) = true) := by
      simp [hlead]
    rw [ite_eq_right hlead']
    have hsl : startsLetterColon (c :: chColon :: rest) = true := by
      unfold startsLetterColon
      simp [hc]
    have hcond2 : (true && startsLetterColon (c :: chColon :: rest)) = true := by
      simp [hsl]
    rw [ite_eq_left hcond2]

theorem isLocalStyle_windows_leading_sep_rejected (c : Nat) (rest : Str)
    (hc : isSep true c = true) :
    isLocalStyle true (c :: rest) = false := by
  unfold isLocalStyle
  have hv : (c :: rest) ≠ [] := by simp
  rw [ite_eq_right hv]
  by_cases ha : isAbsoluteStyle true (c :: rest) = true
  · rw [ite_eq_left ha]
  · rw [ite_eq_right ha]
    have hlead : (true && (match c :: rest with
        | c :: _ => isSep true c | [] => false)) = true := by
      simp [hc]
    rw [ite_eq_left hlead]

theorem isLocalStyle_examples :
    isLocalStyle false [97, 47, 98] = true ∧
    isLocalStyle false [97, 47, 46, 46, 47, 98] = true ∧
    isLocalStyle false [97, 47, 46, 46, 47, 46, 46, 47, 98] = false ∧
    isLocalStyle false [46, 46, 47, 97] = false ∧
    isLocalStyle false [46, 46] = false ∧
    isLocalStyle false [46, 46, 46] = true ∧
    isLocalStyle false [46, 47, 97] = true ∧
    isLocalStyle false [47, 97] = false ∧
    isLocalStyle false [] = false ∧
    isLocalStyle true [67, 58, 97] = false ∧
    isLocalStyle true [67, 58, 92, 97] = false ∧
    isLocalStyle true [92, 97] = false ∧
    isLocalStyle true [92] = false ∧
    isLocalStyle true [97, 92, 46, 46, 92, 98] = true ∧
    isLocalStyle true [46, 46, 92, 97] = false := by
  decide


/-! ## Volume name (`path_volume_name_style`) -/

def spanNonSepLen (w : Bool) : Str → Nat
  | [] => 0
  | c :: cs => if isSep w c then 0 else 1 + spanNonSepLen w cs

def dropSepLen (w : Bool) : Str → Nat
  | [] => 0
  | c :: cs => if isSep w c then 1 + dropSepLen w cs else 0

def volumeLen (w : Bool) (v : Str) : Nat :=
  if !w then 0
  else
    match v with
    | c0 :: c1 :: rest =>
        if isAsciiLetter c0 && decide (c1 = chColon) then 2
        else if v.length < 5 || !isSep true c0 || !isSep true c1 then 0
        else
          match rest with
          | [] => 0
          | c2 :: _ =>
              if isSep true c2 || decide (c2 = chDot) then 0
              else
                let hostLen := spanNonSepLen true rest
                let afterHost := rest.drop hostLen
                if afterHost = [] then 2 + hostLen
                else
                  let skipLen := dropSepLen true afterHost
                  let afterSkip := afterHost.drop skipLen
                  if afterSkip = [] then 2 + hostLen
                  else
                    let shareLen := spanNonSepLen true afterSkip
                    if shareLen = 0 then 2 + hostLen
                    else 2 + hostLen + skipLen + shareLen
    | _ => 0

def volumeNameStyle (w : Bool) (v : Str) : Str :=
  v.take (volumeLen w v)

theorem volumeNameStyle_posix (v : Str) : volumeNameStyle false v = [] := by
  unfold volumeNameStyle volumeLen
  simp

theorem volumeNameStyle_prefix (w : Bool) (v : Str) :
    ∃ rest, v = volumeNameStyle w v ++ rest := by
  unfold volumeNameStyle
  exact ⟨v.drop (volumeLen w v), (List.take_append_drop (volumeLen w v) v).symm⟩

theorem volumeNameStyle_windows_drive (c : Nat) (rest : Str)
    (hc : isAsciiLetter c = true) :
    volumeNameStyle true (c :: chColon :: rest) = [c, chColon] := by
  unfold volumeNameStyle volumeLen
  dsimp only
  simp [hc]


theorem volumeNameStyle_unc_shape (h0 : Nat) (hs : Str) (s0 : Nat) (ss rest : Str)
    (h0sep : isSep true h0 = false) (h0dot : h0 ≠ chDot)
    (hs_nosep : ∀ c ∈ hs, isSep true c = false)
    (s0sep : isSep true s0 = false)
    (ss_nosep : ∀ c ∈ ss, isSep true c = false)
    (rest_ok : rest = [] ∨ ∃ c r, isSep true c = true ∧ rest = c :: r) :
    volumeNameStyle true
      (chBackslash :: chBackslash ::
        ((h0 :: hs) ++ (chBackslash :: ((s0 :: ss) ++ rest))))
      = chBackslash :: chBackslash ::
        ((h0 :: hs) ++ (chBackslash :: (s0 :: ss))) := by
  have hsep92 : isSep true chBackslash = true := by decide
  have hlet92 : isAsciiLetter chBackslash = false := by decide
  have hspan : ∀ (a b : Str), (∀ c ∈ a, isSep true c = false) →
      spanNonSepLen true (a ++ b) = a.length + spanNonSepLen true b := by
    intro a
    induction a with
    | nil => intro b _; simp
    | cons x xs ih =>
        intro b hx
        have hx1 : isSep true x = false := hx x (by simp)
        have hxs : ∀ c ∈ xs, isSep true c = false := fun c hc => hx c (by simp [hc])
        have hstep : spanNonSepLen true (x :: (xs ++ b)) =
            1 + spanNonSepLen true (xs ++ b) := by
          rw [spanNonSepLen.eq_2, ite_eq_right (by simp [hx1])]
        rw [List.cons_append, hstep, ih b hxs]
        simp only [List.length_cons]
        omega
  have hspan_rest : spanNonSepLen true rest = 0 := by
    rcases rest_ok with h | ⟨c, r, hc, hr⟩
    · rw [h]; rfl
    · rw [hr, spanNonSepLen.eq_2, ite_eq_left hc]
  have hhost_nosep : ∀ c ∈ (h0 :: hs), isSep true c = false := by
    intro c hc; rw [List.mem_cons] at hc; rcases hc with rfl | hc
    · exact h0sep
    · exact hs_nosep c hc
  have hshare_nosep : ∀ c ∈ (s0 :: ss), isSep true c = false := by
    intro c hc; rw [List.mem_cons] at hc; rcases hc with rfl | hc
    · exact s0sep
    · exact ss_nosep c hc
  have hspan_tail : spanNonSepLen true (chBackslash :: ((s0 :: ss) ++ rest)) = 0 := by
    rw [spanNonSepLen.eq_2, ite_eq_left hsep92]
  have hhostLen : spanNonSepLen true
      (h0 :: (hs ++ (chBackslash :: ((s0 :: ss) ++ rest)))) = (h0 :: hs).length := by
    rw [← List.cons_append,
      hspan (h0 :: hs) (chBackslash :: ((s0 :: ss) ++ rest)) hhost_nosep,
      hspan_tail]
    simp
  have hspan_share : spanNonSepLen true ((s0 :: ss) ++ rest) = (s0 :: ss).length := by
    rw [hspan (s0 :: ss) rest hshare_nosep, hspan_rest]
    simp
  have hskip1 : dropSepLen true (chBackslash :: ((s0 :: ss) ++ rest)) = 1 := by
    simp [dropSepLen, hsep92, s0sep]
  let v : Str := chBackslash :: chBackslash ::
    ((h0 :: hs) ++ (chBackslash :: ((s0 :: ss) ++ rest)))
  have hvdef : v = chBackslash :: chBackslash ::
      ((h0 :: hs) ++ (chBackslash :: ((s0 :: ss) ++ rest))) := rfl
  have hlen5 : ¬ v.length < 5 := by
    have hge : 5 ≤ v.length := by
      rw [hvdef]
      simp only [List.length_cons, List.length_append]
      omega
    omega
  have hlet_cond : (isAsciiLetter chBackslash && decide (chBackslash = chColon)) = false := by
    simp [hlet92]
  have hlen_cond : (v.length < 5 || !isSep true chBackslash || !isSep true chBackslash) = false := by
    simp [hlen5, hsep92]
  have hdot0 : decide (h0 = chDot) = false := by
    simp [h0dot]
  have hhostTail : ((h0 :: hs) ++ (chBackslash :: ((s0 :: ss) ++ rest))) =
      h0 :: (hs ++ (chBackslash :: ((s0 :: ss) ++ rest))) := by
    simp
  have hdropHost : ((h0 :: (hs ++ (chBackslash :: ((s0 :: ss) ++ rest)))).drop
      (h0 :: hs).length) = chBackslash :: ((s0 :: ss) ++ rest) := by
    rw [← List.cons_append]
    exact List.drop_left
  have hdropSkip : (chBackslash :: ((s0 :: ss) ++ rest)).drop 1 =
      (s0 :: ss) ++ rest := by
    simp
  have hvlen : volumeLen true v =
      2 + (h0 :: hs).length + 1 + (s0 :: ss).length := by
    unfold volumeLen
    rw [hvdef]
    dsimp only
    simp only [Bool.not_true, Bool.false_eq_true, ↓reduceIte]
    rw [ite_eq_right (by simp [hlet_cond] : ¬ ((isAsciiLetter chBackslash &&
        decide (chBackslash = chColon)) = true))]
    rw [ite_eq_right (by simp [hlen_cond] : ¬ ((v.length < 5 ||
        !isSep true chBackslash || !isSep true chBackslash) = true))]
    rw [hhostTail]
    dsimp only
    rw [ite_eq_right (by simp [h0sep, hdot0] : ¬ ((isSep true h0 ||
        decide (h0 = chDot)) = true))]
    rw [hhostLen]
    rw [hdropHost]
    rw [ite_eq_right (by simp : ¬ ((chBackslash :: ((s0 :: ss) ++ rest)) = []))]
    rw [hskip1, hdropSkip]
    rw [ite_eq_right (by simp : ¬ (((s0 :: ss) ++ rest) = []))]
    rw [hspan_share]
    rw [ite_eq_right (by simp : ¬ ((s0 :: ss).length = 0))]
  change volumeNameStyle true v =
    chBackslash :: chBackslash :: ((h0 :: hs) ++ (chBackslash :: (s0 :: ss)))
  rw [volumeNameStyle, hvlen]
  have hP : (chBackslash :: chBackslash ::
      ((h0 :: hs) ++ (chBackslash :: (s0 :: ss)))).length =
      2 + (h0 :: hs).length + 1 + (s0 :: ss).length := by
    simp only [List.length_cons, List.length_append]
    omega
  have hvP : v = (chBackslash :: chBackslash ::
      ((h0 :: hs) ++ (chBackslash :: (s0 :: ss)))) ++ rest := by
    rw [hvdef]
    simp [List.append_assoc]
  rw [hvP, ← hP]
  exact List.take_left

/-! ## Relative paths (`path_relative_style`) -/

def stripCommon (w : Bool) : List Str → List Str → List Str × List Str
  | x :: xs, y :: ys =>
      if componentEqualStyle w x y then stripCommon w xs ys else (x :: xs, y :: ys)
  | a, b => (a, b)

def relativeStyle (w : Bool) (base target : Str) : Option Str :=
  let b := cleanStyle w base
  let t := cleanStyle w target
  let br := b.take (rootLengthStyle w b)
  let tr := t.take (rootLengthStyle w t)
  if componentEqualStyle w br tr then
    let bc := componentsStyle w b
    let tc := componentsStyle w t
    let start := if rootLengthStyle w b > 0 then 1 else 0
    let sc := stripCommon w (bc.drop start) (tc.drop start)
    let out := List.replicate sc.1.length [chDot, chDot] ++ sc.2
    if out = [] then some [chDot] else some (Path.joinStyle w out)
  else none

theorem relativeStyle_same (w : Bool) (v : Str) :
    relativeStyle w v v = some [chDot] := by
  have hself : ∀ (s : Str), componentEqualStyle w s s = true := by
    intro s
    unfold componentEqualStyle
    cases w <;> simp
  have hstrip : ∀ (l : List Str), stripCommon w l l = ([], []) := by
    intro l
    induction l with
    | nil => rfl
    | cons x xs ih =>
        show (if componentEqualStyle w x x then stripCommon w xs xs
          else (x :: xs, x :: xs)) = ([], [])
        rw [ite_eq_left (hself x), ih]
  unfold relativeStyle
  dsimp only
  rw [ite_eq_left (hself _)]
  rw [hstrip]
  simp

theorem relativeStyle_root_mismatch (w : Bool) (base target : Str)
    (h : componentEqualStyle w
        ((cleanStyle w base).take (rootLengthStyle w (cleanStyle w base)))
        ((cleanStyle w target).take (rootLengthStyle w (cleanStyle w target))) = false) :
    relativeStyle w base target = none := by
  unfold relativeStyle
  dsimp only
  have hnot : ¬ (componentEqualStyle w
      ((cleanStyle w base).take (rootLengthStyle w (cleanStyle w base)))
      ((cleanStyle w target).take (rootLengthStyle w (cleanStyle w target))) = true) := by
    simp [h]
  rw [ite_eq_right hnot]

theorem relativeStyle_examples :
    relativeStyle false [47, 97, 47, 98] [47, 97, 47, 98, 47, 99] = some [99] ∧
    relativeStyle false [47, 97, 47, 98] [47, 97, 47, 100] =
      some [46, 46, 47, 100] ∧
    relativeStyle false [47, 97] [47] = some [46, 46] ∧
    relativeStyle false [47, 97, 47, 98] [47, 97, 47, 98] = some [46] ∧
    relativeStyle false [47, 97] [97] = none ∧
    relativeStyle false [] [97] = some [97] ∧
    relativeStyle false [47, 97] [47, 65] = some [46, 46, 47, 65] ∧
    relativeStyle true [67, 58, 92, 97] [99, 58, 92, 97, 92, 98] = some [98] ∧
    relativeStyle true [67, 58, 92, 97, 92, 98] [67, 58, 92, 97] =
      some [46, 46] ∧
    relativeStyle true [99, 58, 92, 97] [67, 58, 92, 97, 92, 98] = some [98] ∧
    relativeStyle true [67, 58, 92, 97] [68, 58, 92, 97] = none := by
  decide

end XDesign.Stdlib.PathMore
