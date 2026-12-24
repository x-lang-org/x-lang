/-
  XDesign.Stdlib.NetPath
  -----------------------
  Lean models and machine-checked laws for pure algorithms in X's platform
  standard library:

  * `stdlib/platform/fs/path.x`   (lexical join / split / basename / extension / stem / clean)
  * `stdlib/platform/fs/pathx.x`  (extension replacement and trailing separator helpers)
  * `stdlib/platform/net/netip.x` (IPv4 parse/format, IPv6 hex-group/compression,
                                   prefix masking/containment/overlap, next/prev)
  * `stdlib/platform/net/neturl.x` + `stdlib/ext/http/http.x` (percent/query escaping,
                                   dot-segment removal, host:port formatting)
  * `stdlib/platform/time/timeepoch.x` + `time.x` (leap years, month lengths,
                                   floor div/mod, civil-day conversions)
  * `stdlib/ext/http/mime.x`      (media-type token classification and parse/format)
  * `stdlib/platform/os/command_line.x` (flag validation and parser core semantics)

  Conventions
  * Text is modelled as `List Nat` of character codes (ASCII; e.g. '/' = 47,
    '.' = 46).  This matches X's `character as integer` view used by the source.
  * `Option` models `Result.ok`/`Result.error` where the error payload (message)
    is irrelevant to the proven safety/roundtrip property.
  * All theorems are proved in Lean core (no Mathlib, no `sorry`, no custom axioms).
-/
import Init

namespace XDesign.Stdlib.NetPath

abbrev Str := List Nat

def chSlash : Nat := 47
def chBackslash : Nat := 92
def chDot : Nat := 46
def chStar : Nat := 42
def chQmark : Nat := 63
def chColon : Nat := 58
def chSemi : Nat := 59
def chEq : Nat := 61
def chDash : Nat := 45
def chPlus : Nat := 43
def chPercent : Nat := 37
def chZero : Nat := 48
def chQuote : Nat := 34

-- ===========================================================================
-- 1. Path (`stdlib/platform/fs/path.x`)
-- ===========================================================================

namespace Path

/-- `path_is_separator` (`path.x:33`): `/` always; `\` only in Windows style. -/
def isSep (windows : Bool) (c : Nat) : Bool :=
  c = chSlash || (windows && c = chBackslash)

/-- `path_separator_char` (`path.x:19`). -/
def sepChar (windows : Bool) : Nat := if windows then chBackslash else chSlash

theorem sepChar_isSep (windows : Bool) : isSep windows (sepChar windows) = true := by
  cases windows <;> decide

theorem isSep_dot (windows : Bool) : isSep windows chDot = false := by
  cases windows <;> decide

theorem isSep_ne_of_not (windows : Bool) {c : Nat} (h : isSep windows c ≠ true) :
    isSep windows c = false := by
  cases hh : isSep windows c <;> simp_all

/-- Model of `path_split_style` (`path.x:712`): split immediately after the
    last separator.  Returns `(directory, file)`; `("", value)` if none. -/
def split : Bool → Str → Str × Str
  | _, [] => ([], [])
  | windows, c :: cs =>
      let p := split windows cs
      if p.1 ≠ [] then (c :: p.1, p.2)
      else if isSep windows c then ([c], cs)
      else ([], c :: cs)

/-- Any successful split concatenates back to the input. -/
theorem split_concat (windows : Bool) (v : Str) :
    (split windows v).1 ++ (split windows v).2 = v := by
  induction v with
  | nil => simp [split]
  | cons c cs ih =>
      rw [split.eq_2]
      rcases hcs : split windows cs with ⟨d, f⟩
      rw [hcs] at ih
      dsimp only
      split
      · simp only [List.cons_append]
        rw [ih]
      · split
        · simp
        · simp

/-- The file part returned by `split` contains no separator. -/
theorem split_file_no_sep (windows : Bool) (v : Str) :
    ∀ x ∈ (split windows v).2, isSep windows x = false := by
  induction v with
  | nil => simp [split]
  | cons c cs ih =>
      rw [split.eq_2]
      rcases hcs : split windows cs with ⟨d, f⟩
      rw [hcs] at ih
      dsimp only at ih
      dsimp only
      have hcat := split_concat windows cs
      rw [hcs] at hcat
      dsimp at hcat
      by_cases hp : d ≠ []
      · simp only [if_pos hp]
        exact ih
      · have hd : d = [] := by cases d <;> simp_all
        have hfeq : f = cs := by rw [hd] at hcat; simpa using hcat
        simp only [if_neg hp]
        by_cases hs : isSep windows c = true
        · simp only [if_pos hs]
          intro x hx
          exact ih x (by rw [hfeq]; exact hx)
        · have hs' : isSep windows c = false := by
            cases h : isSep windows c <;> simp_all
          simp only [if_neg hs]
          intro x hx
          simp only [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hs'
          · exact ih x (by rw [hfeq]; exact hx)

/-- The directory part returned by `split` is empty or ends in a separator. -/
theorem split_dir_ends_sep (windows : Bool) (v : Str) :
    (split windows v).1 ≠ [] →
      ∃ d c, (split windows v).1 = d ++ [c] ∧ isSep windows c = true := by
  induction v with
  | nil => intro h; simp [split] at h
  | cons a as ih =>
      intro h
      rw [split.eq_2] at h ⊢
      rcases hcs : split windows as with ⟨d, f⟩
      rw [hcs] at ih h
      dsimp only at ih h ⊢
      by_cases hp : d ≠ []
      · simp only [if_pos hp] at h ⊢
        have hrec := ih hp
        rcases hrec with ⟨dd, c, hd, hc⟩
        refine ⟨a :: dd, c, ?_, hc⟩
        simp only [List.cons_append]
        rw [hd]
      · have hd : d = [] := by cases d <;> simp_all
        simp only [if_neg hp] at h ⊢
        by_cases hs : isSep windows a = true
        · simp only [if_pos hs]
          exact ⟨[], a, by simp, hs⟩
        · simp only [if_neg hs] at h
          exact absurd rfl h

/-- Leading non-separator run of a reversed string (used by basename). -/
def takeNonSep (windows : Bool) : Str → Str
  | [] => []
  | c :: cs => if isSep windows c then [] else c :: takeNonSep windows cs

theorem takeNonSep_no_sep (windows : Bool) (s : Str) :
    ∀ x ∈ takeNonSep windows s, isSep windows x = false := by
  induction s with
  | nil => simp [takeNonSep]
  | cons c cs ih =>
      by_cases hc : isSep windows c = true
      · simp [takeNonSep, hc]
      · have hc' : isSep windows c = false := by
          cases h : isSep windows c <;> simp_all
        intro x hx
        simp [takeNonSep, hc'] at hx
        rcases hx with rfl | hx
        · exact hc'
        · exact ih x hx

/-- Reversed trailing-separator-trimmed string begins with a non-separator
    or is empty. -/
theorem dropWhile_isSep_cases (windows : Bool) (s : Str) :
    List.dropWhile (fun c => isSep windows c) s = [] ∨
      ∃ c, ∃ cs, (List.dropWhile (fun c => isSep windows c) s = c :: cs ∧
        isSep windows c = false) := by
  induction s with
  | nil => left; rfl
  | cons c cs ih =>
      rw [List.dropWhile_cons]
      by_cases hc : isSep windows c = true
      · simpa [hc] using ih
      · right
        have hc' : isSep windows c = false := by
          cases h : isSep windows c <;> simp_all
        refine ⟨c, cs, ?_, hc'⟩
        simp [hc]

/-- `path_base_name_style` (`path.x:87`). -/
def baseName (windows : Bool) (v : Str) : Str :=
  if v = [] then [chDot]
  else
    let s := List.dropWhile (fun c => isSep windows c) v.reverse
    if s = [] then [sepChar windows]
    else (takeNonSep windows s).reverse

theorem baseName_nonempty (windows : Bool) (v : Str) : baseName windows v ≠ [] := by
  unfold baseName
  by_cases hv : v = []
  · simp [hv]
  · simp only [hv, ↓reduceIte]
    by_cases hd : List.dropWhile (fun c => isSep windows c) v.reverse = []
    · rw [if_pos hd]; exact List.cons_ne_nil _ _
    · rw [if_neg hd]
      rcases dropWhile_isSep_cases windows v.reverse with h | ⟨c, cs, heq, hc⟩
      · exact absurd h hd
      · have hne : takeNonSep windows
            (List.dropWhile (fun c => isSep windows c) v.reverse) ≠ [] := by
          rw [heq]; simp [takeNonSep, hc]
        intro hh
        apply hne
        have h2 : (List.dropWhile (fun c => isSep windows c) v.reverse).reverse.reverse =
            (List.dropWhile (fun c => isSep windows c) v.reverse) := List.reverse_reverse _
        -- hh : (takeNonSep ...).reverse = [] => takeNonSep ... = []
        have := congrArg List.reverse hh
        simpa using this

theorem baseName_all_nonsep_or_root (windows : Bool) (v : Str) :
    baseName windows v = [sepChar windows] ∨
      ∀ x ∈ baseName windows v, isSep windows x = false := by
  unfold baseName
  by_cases hv : v = []
  · right; simp [hv, isSep_dot]
  · simp only [hv, ↓reduceIte]
    by_cases hd : List.dropWhile (fun c => isSep windows c) v.reverse = []
    · left; simp [hd]
    · right
      rw [if_neg hd]
      intro x hx
      simp only [List.mem_reverse] at hx
      exact takeNonSep_no_sep windows _ x hx

/-- Trailing separator does not change the basename (for non-empty paths). -/
theorem baseName_snoc_sep (windows : Bool) (p : Str) (hp : p ≠ []) :
    baseName windows (p ++ [sepChar windows]) = baseName windows p := by
  unfold baseName
  have hne : p ++ [sepChar windows] ≠ [] := by
    intro h; exact hp (List.append_eq_nil_iff.mp h).1
  simp only [hp, hne, ↓reduceIte]
  rw [List.reverse_append, List.reverse_singleton]
  have hsep : isSep windows (sepChar windows) = true := sepChar_isSep windows
  have hstep : List.dropWhile (fun c => isSep windows c) ([sepChar windows] ++ p.reverse) =
      List.dropWhile (fun c => isSep windows c) p.reverse := by
    simp [List.dropWhile_cons, hsep]
  rw [hstep]

/-- `path_extension_style` (`path.x:110`) on a basename.  Returns the suffix
    starting at the last `.` (including the dot), or `""`. -/
def extRevAux : Str → Option Str
  | [] => none
  | c :: cs =>
      if c = chDot then some [chDot]
      else
        match extRevAux cs with
        | none => none
        | some r => some (c :: r)

def extension (windows : Bool) (v : Str) : Str :=
  match extRevAux (baseName windows v).reverse with
  | none => []
  | some r => r.reverse

theorem extRevAux_none_of_no_dot (r : Str) (h : ∀ c ∈ r, c ≠ chDot) :
    extRevAux r = none := by
  induction r with
  | nil => rfl
  | cons c cs ih =>
      simp only [extRevAux]
      have hc : c ≠ chDot := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ chDot := fun x hx => h x (by simp [hx])
      simp [hc, ih hcs]

theorem extRevAux_some_decomp (r : Str) :
    extRevAux r = none ∨
      ∃ a b, extRevAux r = some (a ++ [chDot]) ∧ r = a ++ chDot :: b := by
  induction r with
  | nil => left; rfl
  | cons c cs ih =>
      simp only [extRevAux]
      by_cases hc : c = chDot
      · right; subst hc; exact ⟨[], cs, by simp, by simp⟩
      · rcases ih with hnone | ⟨a, b, hsome, hdecomp⟩
        · left; simp [hc, hnone]
        · right
          refine ⟨c :: a, b, ?_, ?_⟩
          · simp [hc, hsome]
          · simp [hdecomp]

theorem extension_dot_split (windows : Bool) (p s : Str)
    (hp : ∀ c ∈ p, c ≠ chDot)
    (hs : ∀ c ∈ s, c ≠ chDot)
    (hsep : ∀ c ∈ p ++ chDot :: s, isSep windows c = false) :
    extension windows (p ++ chDot :: s) = chDot :: s := by
  have hbase : baseName windows (p ++ chDot :: s) = p ++ chDot :: s := by
    unfold baseName
    have hne : p ++ chDot :: s ≠ [] := by simp
    simp only [hne, ↓reduceIte]
    rw [List.reverse_append, List.reverse_cons]
    have hall : ∀ c ∈ (s.reverse ++ [chDot]) ++ p.reverse, isSep windows c = false := by
      intro c hc
      simp only [List.mem_append, List.mem_singleton, List.mem_reverse] at hc
      rcases hc with hc | hc
      · rcases hc with h1 | h2
        · exact hsep c (by simp [h1])
        · have hc' : c = chDot := by simpa using h2
          subst hc'
          exact hsep chDot (by simp)
      · exact hsep c (by simp [hc])
    have hfirst : ∀ s' : Str, (∀ c ∈ s', isSep windows c = false) →
        List.dropWhile (fun c => isSep windows c) s' = s' := by
      intro s' hs'
      induction s' with
      | nil => rfl
      | cons c cs ih =>
          rw [List.dropWhile_cons]
          have hc : isSep windows c = false := hs' c (by simp)
          have hcs : ∀ x ∈ cs, isSep windows x = false := fun x hx => hs' x (by simp [hx])
          simp [hc, ih hcs]
    have htake : ∀ s' : Str, (∀ c ∈ s', isSep windows c = false) →
        takeNonSep windows s' = s' := by
      intro s' hs'
      induction s' with
      | nil => rfl
      | cons c cs ih =>
          have hc : isSep windows c = false := hs' c (by simp)
          have hcs : ∀ x ∈ cs, isSep windows x = false := fun x hx => hs' x (by simp [hx])
          simp [takeNonSep, hc, ih hcs]
    rw [hfirst _ hall, htake _ hall]
    simp [List.reverse_append, List.reverse_reverse]
  rw [extension, hbase]
  rw [List.reverse_append, List.reverse_cons]
  have hfind : ∀ a b : Str, (∀ c ∈ a, c ≠ chDot) →
      extRevAux ((a ++ [chDot]) ++ b) = some (a ++ [chDot]) := by
    intro a b ha
    induction a with
    | nil => simp [extRevAux]
    | cons c cs ih =>
        have hc : c ≠ chDot := ha c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ chDot := fun x hx => ha x (by simp [hx])
        have hstep := ih hcs
        simp only [List.cons_append, List.singleton_append] at hstep ⊢
        simp only [extRevAux, hc, ↓reduceIte]
        rw [hstep]
  have hnodot_s : ∀ c ∈ s.reverse, c ≠ chDot := by
    intro c hc
    have hc' : c ∈ s := by simpa using (List.mem_reverse.mp hc)
    exact hs c hc'
  rw [hfind s.reverse p.reverse hnodot_s]
  simp

end Path

namespace Path

-- ---------------------------------------------------------------------------
-- Path join / wildcard matching (`path_join_style`, `path_match_from`)
-- ---------------------------------------------------------------------------

/-- Last element (default `d` on empty). -/
def lastOf (d : Nat) : Str → Nat
  | [] => d
  | [x] => x
  | _ :: rest => lastOf d rest

/-- First element (default `d` on empty). -/
def firstOf (d : Nat) : Str → Nat
  | [] => d
  | x :: _ => x

/-- Recursive model of `path_join_style` (`path.x:60`).  Empty parts are
    ignored; a separator is inserted only when neither boundary already is
    a separator. -/
def joinGo (w : Bool) : List Str → Str → Str
  | [], out => out
  | p :: ps, out =>
      if p = [] then joinGo w ps out
      else if out = [] then joinGo w ps p
      else if isSep w (lastOf 0 out) || isSep w (firstOf 0 p) then
        joinGo w ps (out ++ p)
      else joinGo w ps (out ++ [sepChar w] ++ p)

def joinStyle (w : Bool) (parts : List Str) : Str := joinGo w parts []

theorem joinStyle_nil (w : Bool) : joinStyle w [] = [] := rfl

theorem joinStyle_single (w : Bool) (p : Str) : joinStyle w [p] = p := by
  unfold joinStyle
  by_cases hp : p = []
  · subst hp; simp [joinGo]
  · simp [joinGo, hp]

theorem joinGo_append_empty (w : Bool) (parts : List Str) (out : Str) :
    joinGo w (parts ++ [[]]) out = joinGo w parts out := by
  induction parts generalizing out with
  | nil => simp [joinGo]
  | cons p ps ih =>
      simp only [List.cons_append]
      unfold joinGo
      split
      · exact ih _
      · split
        · exact ih _
        · split
          · exact ih _
          · exact ih _

theorem joinStyle_append_empty (w : Bool) (parts : List Str) :
    joinStyle w (parts ++ [[]]) = joinStyle w parts :=
  joinGo_append_empty w parts []

theorem joinStyle_leading_empty (w : Bool) (parts : List Str) :
    joinStyle w ([] :: parts) = joinStyle w parts := by
  simp [joinStyle, joinGo]

/-- With separator-free boundaries, joining two non-empty parts inserts
    exactly one separator string. -/
theorem joinStyle_pair_nosep (w : Bool) (a b : Str) (ha : a ≠ []) (hb : b ≠ [])
    (hla : isSep w (lastOf 0 a) = false) (hfb : isSep w (firstOf 0 b) = false) :
    joinStyle w [a, b] = a ++ [sepChar w] ++ b := by
  unfold joinStyle
  simp [joinGo, ha, hb, hla, hfb]

/-- If the left part already ends in a separator, join does not add one. -/
theorem joinStyle_pair_sep_left (w : Bool) (a b : Str) (ha : a ≠ []) (hb : b ≠ [])
    (hla : isSep w (lastOf 0 a) = true) :
    joinStyle w [a, b] = a ++ b := by
  unfold joinStyle
  simp [joinGo, ha, hb, hla]

/-- If the right part already starts with a separator, join does not add one. -/
theorem joinStyle_pair_sep_right (w : Bool) (a b : Str) (ha : a ≠ []) (hb : b ≠ [])
    (hfb : isSep w (firstOf 0 b) = true) :
    joinStyle w [a, b] = a ++ b := by
  unfold joinStyle
  simp [joinGo, ha, hb, hfb]

theorem lastOf_append_single (d : Nat) (a : Str) (x : Nat) :
    lastOf d (a ++ [x]) = x := by
  induction a with
  | nil => simp [lastOf]
  | cons y ys ih =>
      cases ys with
      | nil => simp [lastOf]
      | cons z zs =>
          simp only [List.cons_append, lastOf]
          exact ih

-- ------------------------- wildcard matching model -------------------------

def dropStars : Str → Str
  | 42 :: rest => dropStars rest
  | rest => rest

theorem dropStars_len (r : Str) : (dropStars r).length ≤ r.length := by
  induction r using dropStars.induct with
  | case1 rest ih => simp [dropStars]; exact Nat.le_trans ih (Nat.le_succ (rest.length))
  | case2 rest => simp [dropStars]

/-- All suffixes of `name` (including `name` and `[]`), used by `**`. -/
def suffixes : Str → List Str
  | [] => [[]]
  | m@(_ :: cs) => m :: suffixes cs

/-- Candidate suffixes tested by single `*`: all suffixes up to and including
    the first suffix that starts with a separator. -/
def starSuffixes (w : Bool) : Str → List Str
  | [] => [[]]
  | m@(c :: cs) => if isSep w c then [m] else m :: starSuffixes w cs

/-- Fuel model of `path_match_from` (`path.x:510`).  Every recursive call
    consumes at least one pattern character; `pmatch` supplies
    `pattern.length + 1` as fuel. -/
def pmatchFuel (fuel : Nat) (w : Bool) (pat : Str) (name : Str) : Bool :=
  match fuel with
  | 0 => false
  | f + 1 =>
    match pat with
    | [] => name.isEmpty
    | 42 :: 42 :: rest =>
        let tail := dropStars rest
        let sepCase := match tail with
          | c :: cs => if isSep w c then pmatchFuel f w (c :: cs) name else false
          | [] => false
        sepCase || (suffixes name).any (fun s => pmatchFuel f w tail s)
    | 42 :: rest =>
        (starSuffixes w name).any (fun s => pmatchFuel f w rest s)
    | 63 :: rest =>
        match name with
        | [] => false
        | d :: ds => (!isSep w d) && pmatchFuel f w rest ds
    | c :: rest =>
        match name with
        | [] => false
        | d :: ds =>
            (if isSep w c then isSep w d else c == d) && pmatchFuel f w rest ds

def pmatch (w : Bool) (pat name : Str) : Bool :=
  pmatchFuel (pat.length + 1) w pat name

/-- `**` matches every name, including names containing separators. -/
theorem pmatch_doublestar (w : Bool) (n : Str) : pmatch w [42, 42] n = true := by
  unfold pmatch
  simp only [List.length_cons, List.length_nil, Nat.reduceAdd, pmatchFuel, dropStars]
  have hany : (suffixes n).any (fun s => s.isEmpty) = true := by
    induction n with
    | nil => simp [suffixes]
    | cons c cs ih => simp only [suffixes, List.any_cons]; simp [ih]
  exact hany

theorem starSuffixes_empty_iff (w : Bool) (n : Str) :
    (starSuffixes w n).any (fun s => s.isEmpty) = true ↔
      ∀ c ∈ n, isSep w c = false := by
  induction n with
  | nil => simp [starSuffixes]
  | cons c cs ih =>
      by_cases hc : isSep w c = true
      · have hsimp : (starSuffixes w (c :: cs)).any (fun s => s.isEmpty) = false := by
          simp [starSuffixes, hc]
        rw [hsimp]
        simp only [Bool.false_eq_true, false_iff]
        intro h
        have hc' := h c (by simp)
        simp [hc] at hc'
      · have hc' : isSep w c = false := by cases h : isSep w c <;> simp_all
        have hsimp : (starSuffixes w (c :: cs)).any (fun s => s.isEmpty)
            = (starSuffixes w cs).any (fun s => s.isEmpty) := by
          simp [starSuffixes, hc', List.any_cons]
        rw [hsimp, ih]
        constructor
        · intro h x hx
          have hx' : x = c ∨ x ∈ cs := by simpa using hx
          rcases hx' with rfl | hx'
          · exact hc'
          · exact h x hx'
        · intro h x hx
          exact h x (by simp [hx])

/-- A single `*` matches exactly separator-free names (including empty). -/
theorem pmatch_star_iff (w : Bool) (n : Str) :
    pmatch w [42] n = true ↔ ∀ c ∈ n, isSep w c = false := by
  unfold pmatch
  simp only [List.length_cons, List.length_nil, Nat.reduceAdd, pmatchFuel]
  exact starSuffixes_empty_iff w n

/-- `?` matches exactly one non-separator character. -/
theorem pmatch_qmark_iff (w : Bool) (n : Str) :
    pmatch w [63] n = true ↔
      ∃ c, n = [c] ∧ isSep w c = false := by
  cases n with
  | nil =>
      unfold pmatch
      simp [pmatchFuel]
  | cons d ds =>
      cases ds with
      | nil =>
          unfold pmatch
          simp only [List.length_cons, List.length_nil, Nat.reduceAdd, pmatchFuel]
          constructor
          · intro h
            refine ⟨d, rfl, ?_⟩
            simpa using h
          · intro h
            rcases h with ⟨c, hc, hsep⟩
            have hdc : d = c := by simpa using hc
            subst hdc
            simp [hsep]
      | cons e es =>
          unfold pmatch
          simp [pmatchFuel]

/-- One literal (non-wildcard, non-separator) pattern character step. -/
theorem pmatch_cons_literal (w : Bool) (c : Nat) (ps n : Str)
    (hc42 : c ≠ 42) (hc63 : c ≠ 63) (hsep : isSep w c = false) :
    pmatch w (c :: ps) n =
      (match n with
       | [] => false
       | d :: ds => (c == d) && pmatch w ps ds) := by
  cases n with
  | nil =>
      unfold pmatch
      simp [pmatchFuel, hc42, hc63]
  | cons d ds =>
      unfold pmatch
      simp [pmatchFuel, hc42, hc63, hsep]

/-- A wildcard-free literal pattern (with no separators) matches iff the name
    is literally equal. -/
theorem pmatch_literal (w : Bool) (p n : Str)
    (hnoWild : ∀ c ∈ p, c ≠ 42 ∧ c ≠ 63)
    (hnoSep : ∀ c ∈ p, isSep w c = false) :
    pmatch w p n = true ↔ p = n := by
  induction p generalizing n with
  | nil =>
      cases n with
      | nil => simp [pmatch, pmatchFuel]
      | cons d ds => simp [pmatch, pmatchFuel]
  | cons c ps ih =>
      have hcWild := hnoWild c (by simp)
      have hcSep := hnoSep c (by simp)
      have hpsWild : ∀ x ∈ ps, x ≠ 42 ∧ x ≠ 63 :=
        fun x hx => hnoWild x (by simp [hx])
      have hpsSep : ∀ x ∈ ps, isSep w x = false :=
        fun x hx => hnoSep x (by simp [hx])
      have hrec : ∀ m : Str, pmatch w ps m = true ↔ ps = m :=
        fun m => ih m hpsWild hpsSep
      rw [pmatch_cons_literal w c ps n hcWild.1 hcWild.2 hcSep]
      cases n with
      | nil => simp
      | cons d ds =>
          simp only [List.cons.injEq]
          constructor
          · intro h
            have h1 : (c == d) = true := (Bool.and_eq_true _ _).mp h |>.1
            have h2 : pmatch w ps ds = true := (Bool.and_eq_true _ _).mp h |>.2
            have hcd : c = d := by simpa using h1
            have hps : ps = ds := (hrec ds).mp h2
            exact ⟨hcd, hps⟩
          · intro h
            rcases h with ⟨rfl, rfl⟩
            have hpd : pmatch w ps ps = true := (hrec ps).mpr rfl
            simp [hpd]

end Path

-- ===========================================================================
-- 2. Pathx (`stdlib/platform/fs/pathx.x`)
-- ===========================================================================

namespace Pathx

/-- `pathx_is_sep` (`pathx.x:11`): both `/` and `\` are always separators. -/
def isSepX (c : Nat) : Bool := c = chSlash || c = chBackslash

/-- Scan to the last character; `false` on empty input. -/
def hasTrailingSep : Str → Bool
  | [] => false
  | [c] => isSepX c
  | _ :: cs => hasTrailingSep cs

theorem hasTrailingSep_append_single (p : Str) (c : Nat) :
    hasTrailingSep (p ++ [c]) = isSepX c := by
  induction p with
  | nil => simp [hasTrailingSep]
  | cons d ds ih =>
      cases ds with
      | nil => simp [hasTrailingSep]
      | cons e es =>
          simp only [List.cons_append, hasTrailingSep]
          exact ih

/-- `pathx_push_trailing_sep` (`pathx.x:108`). -/
def pushTrailingSep (p : Str) : Str :=
  if p = [] then [] else if hasTrailingSep p then p else p ++ [chSlash]

/-- `pathx_pop_trailing_sep` (`pathx.x:114`). -/
def popTrailingSep (p : Str) : Str :=
  if p = [] then []
  else if hasTrailingSep p then
    if p.length = 1 then [chSlash] else p.take (p.length - 1)
  else p

theorem pushTrailingSep_idempotent (p : Str) :
    pushTrailingSep (pushTrailingSep p) = pushTrailingSep p := by
  unfold pushTrailingSep
  by_cases hp : p = []
  · simp [hp]
  · simp only [hp, ↓reduceIte]
    by_cases ht : hasTrailingSep p = true
    · simp [ht]
    · have ht' : hasTrailingSep p = false := by cases h : hasTrailingSep p <;> simp_all
      simp only [ht', Bool.false_eq_true, ↓reduceIte, List.append_eq_nil_iff,
        List.cons_ne_nil, false_and, not_false_eq_true]
      have happ : hasTrailingSep (p ++ [chSlash]) = true := by
        rw [hasTrailingSep_append_single]
        decide
      simp [happ]

theorem hasTrailingSep_pushTrailingSep (p : Str) (hp : p ≠ []) :
    hasTrailingSep (pushTrailingSep p) = true := by
  unfold pushTrailingSep
  simp only [hp, ↓reduceIte]
  by_cases ht : hasTrailingSep p = true
  · simp [ht]
  · have happ : hasTrailingSep (p ++ [chSlash]) = true := by
      rw [hasTrailingSep_append_single]; decide
    have ht' : hasTrailingSep p = false := by cases h : hasTrailingSep p <;> simp_all
    simp [ht', happ]

theorem popTrailingSep_pushTrailingSep (p : Str)
    (hp : p ≠ []) (ht : hasTrailingSep p = false) :
    popTrailingSep (pushTrailingSep p) = p := by
  unfold pushTrailingSep popTrailingSep
  simp only [hp, ht, Bool.false_eq_true, ↓reduceIte]
  have hpne : p ++ [chSlash] ≠ [] := by simp
  have happ : hasTrailingSep (p ++ [chSlash]) = true := by
    rw [hasTrailingSep_append_single]; decide
  rw [if_neg hpne, if_pos happ]
  have hlen : (p ++ [chSlash]).length ≠ 1 := by
    have hplen : p.length ≠ 0 := by
      intro h; exact hp (List.length_eq_zero_iff.mp h)
    simp only [List.length_append, List.length_singleton]
    omega
  rw [if_neg hlen]
  have hsub : (p ++ [chSlash]).length - 1 = p.length := by
    simp only [List.length_append, List.length_singleton]
    omega
  rw [hsub]
  exact List.take_left

theorem popTrailingSep_single_slash : popTrailingSep [chSlash] = [chSlash] := by
  simp [popTrailingSep, hasTrailingSep, isSepX]

theorem popTrailingSep_empty : popTrailingSep [] = [] := by
  simp [popTrailingSep]

/-- `pathx_add_extension` (`pathx.x:88`) reduced to its extension-append part:
    an empty extension is a no-op, an extension already starting with `.` is
    appended verbatim, otherwise a `.` is inserted. -/
def addExtension (path ext : Str) : Str :=
  if ext = [] then path
  else if ext.head? = some chDot then path ++ ext
  else path ++ [chDot] ++ ext

theorem addExtension_empty (path : Str) : addExtension path [] = path := by
  simp [addExtension]

theorem addExtension_dot (path ext : Str) (hh : ext.head? = some chDot) :
    addExtension path ext = path ++ ext := by
  unfold addExtension
  have hne : ext ≠ [] := by
    intro h; subst h; simp at hh
  simp [hne, hh]

theorem addExtension_nodot (path ext : Str) (hne : ext ≠ [])
    (hh : ext.head? ≠ some chDot) :
    addExtension path ext = path ++ [chDot] ++ ext := by
  unfold addExtension
  simp [hne, hh]

theorem addExtension_prefix_exists (path ext : Str) :
    ∃ suffix, addExtension path ext = path ++ suffix := by
  unfold addExtension
  by_cases he : ext = []
  · exact ⟨[], by simp [he]⟩
  · simp only [he, ↓reduceIte]
    by_cases hh : ext.head? = some chDot
    · exact ⟨ext, by simp [hh]⟩
    · exact ⟨chDot :: ext, by simp [hh]⟩

end Pathx


/-! ## Time epoch / civil calendar models (`timeepoch.x`, `time.x`) -/

namespace TimeEpoch

def isLeap (y : Int) : Bool :=
  if y % 400 = 0 then true else if y % 100 = 0 then false else decide (y % 4 = 0)

theorem isLeap_add_400 (y : Int) : isLeap (y + 400) = isLeap y := by
  have h400 : (y + 400) % 400 = y % 400 := by
    simpa using (Int.add_mul_emod_self_right y 1 400)
  have h100 : (y + 400) % 100 = y % 100 := by
    simpa using (Int.add_mul_emod_self_right y 4 100)
  have h4 : (y + 400) % 4 = y % 4 := by
    simpa using (Int.add_mul_emod_self_right y 100 4)
  unfold isLeap
  rw [h400, h100, h4]

def daysInYear (y : Int) : Nat := if isLeap y then 366 else 365

def daysInMonth (y : Int) (m : Int) : Nat :=
  if m = 2 then (if isLeap y then 29 else 28)
  else if m = 4 then 30
  else if m = 6 then 30
  else if m = 9 then 30
  else if m = 11 then 30
  else 31

theorem daysInMonth_bounds (y m : Int) :
    28 ≤ daysInMonth y m ∧ daysInMonth y m ≤ 31 := by
  unfold daysInMonth
  by_cases h2 : m = 2
  · simp only [h2, ↓reduceIte]
    split <;> omega
  · simp only [h2, ↓reduceIte]
    by_cases h4 : m = 4
    · simp [h4]
    · simp only [h4, ↓reduceIte]
      by_cases h6 : m = 6
      · simp [h6]
      · simp only [h6, ↓reduceIte]
        by_cases h9 : m = 9
        · simp [h9]
        · simp only [h9, ↓reduceIte]
          by_cases h11 : m = 11
          · simp [h11]
          · simp [h11]

theorem leap_examples : isLeap 2000 = true ∧ isLeap 1900 = false ∧
    isLeap 2024 = true ∧ isLeap 2023 = false := by decide

theorem isLeap_iff (y : Int) :
    isLeap y = true ↔ y % 400 = 0 ∨ (y % 100 ≠ 0 ∧ y % 4 = 0) := by
  unfold isLeap
  by_cases h400 : y % 400 = 0
  · simp [h400]
  · by_cases h100 : y % 100 = 0
    · simp [h400, h100]
    · simp [h400, h100]

def floorDiv (a b : Int) : Int := a.fdiv b
def floorMod (a b : Int) : Int := a.fmod b

theorem floorDiv_eq_ediv (a : Int) {b : Int} (hb : 0 < b) :
    floorDiv a b = a / b := by
  unfold floorDiv
  rw [Int.fdiv_eq_ediv]
  have h : 0 ≤ b ∨ b ∣ a := Or.inl (Int.le_of_lt hb)
  simp [h]

theorem floorMod_eq_emod (a : Int) {b : Int} (hb : 0 < b) :
    floorMod a b = a % b := by
  unfold floorMod
  rw [Int.fmod_eq_emod]
  have h : 0 ≤ b ∨ b ∣ a := Or.inl (Int.le_of_lt hb)
  simp [h]

theorem floorMod_nonneg (a : Int) {b : Int} (hb : 0 < b) : 0 ≤ floorMod a b := by
  rw [floorMod_eq_emod a hb]
  exact Int.emod_nonneg a (Int.ne_of_gt hb)

theorem floorMod_lt (a : Int) {b : Int} (hb : 0 < b) : floorMod a b < b := by
  rw [floorMod_eq_emod a hb]
  exact Int.emod_lt_of_pos a hb

theorem floorDiv_mul_add (a : Int) {b : Int} (hb : 0 < b) :
    floorDiv a b * b + floorMod a b = a := by
  rw [floorDiv_eq_ediv a hb, floorMod_eq_emod a hb]
  exact Int.ediv_mul_add_emod a b

theorem epoch_decompose (s : Int) :
    floorDiv s 86400 * 86400 + floorMod s 86400 = s ∧
    0 ≤ floorMod s 86400 ∧ floorMod s 86400 < 86400 := by
  have hb : (0 : Int) < 86400 := by decide
  exact ⟨floorDiv_mul_add s hb, floorMod_nonneg s hb, floorMod_lt s hb⟩

def daysFromCivil (y m d : Int) : Int :=
  let yy := if m ≤ 2 then y - 1 else y
  let era := floorDiv yy 400
  let yoe := yy - era * 400
  let mp := if m > 2 then m - 3 else m + 9
  let doy := (153 * mp + 2) / 5 + d - 1
  let doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468

theorem dfc_epoch : daysFromCivil 1970 1 1 = 0 := by
  unfold daysFromCivil floorDiv
  decide

theorem dfc_succ_day (y m d : Int) :
    daysFromCivil y m (d + 1) = daysFromCivil y m d + 1 := by
  unfold daysFromCivil
  by_cases h : m ≤ 2
  · have hnot : ¬ (2 < m) := by omega
    simp only [h, hnot, ↓reduceIte]
    omega
  · have hgt : m > 2 := by omega
    simp only [h, hgt, ↓reduceIte]
    omega

theorem dfc_mar_apr (y : Int) :
    daysFromCivil y 3 1 + 31 = daysFromCivil y 4 1 := by
  unfold daysFromCivil floorDiv
  simp
  omega

end TimeEpoch


/-! ## Network addresses (`netip.x`) -/

namespace NetIp

def isDigitChar (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)
def digitVal (c : Nat) : Nat := c - 48

def splitDots : Str → List Str
  | [] => [[]]
  | c :: cs =>
      if c = chDot then [] :: splitDots cs
      else
        match splitDots cs with
        | [] => []
        | first :: rest => (c :: first) :: rest

theorem splitDots_cons_nodot (c : Nat) (cs : Str) (hc : c ≠ chDot) :
    splitDots (c :: cs) = (match splitDots cs with
      | [] => []
      | first :: rest => (c :: first) :: rest) := by
  simp [splitDots, hc]

theorem splitDots_ne_nil (s : Str) : splitDots s ≠ [] := by
  induction s with
  | nil => simp [splitDots]
  | cons c cs ih =>
      unfold splitDots
      by_cases hc : c = chDot
      · simp [hc]
      · simp only [hc, ↓reduceIte]
        cases h : splitDots cs with
        | nil => exact absurd h ih
        | cons f r => simp

theorem splitDots_cons_dot (cs : Str) :
    splitDots (chDot :: cs) = [] :: splitDots cs := by
  simp [splitDots]

theorem splitDots_concat_dot (a rest : Str) (hnd : ∀ c ∈ a, c ≠ chDot) :
    splitDots (a ++ chDot :: rest) = a :: splitDots rest := by
  induction a with
  | nil => simpa using splitDots_cons_dot rest
  | cons c cs ih =>
      have hc : c ≠ chDot := hnd c (by simp)
      have hnd' : ∀ x ∈ cs, x ≠ chDot := fun x hx => hnd x (by simp [hx])
      rw [List.cons_append]
      rw [splitDots_cons_nodot c (cs ++ chDot :: rest) hc]
      rw [ih hnd']

theorem splitDots_nodot_list (a : Str) (hnd : ∀ c ∈ a, c ≠ chDot) :
    splitDots a = [a] := by
  induction a with
  | nil => simp [splitDots]
  | cons c cs ih =>
      have hc : c ≠ chDot := hnd c (by simp)
      have hnd' : ∀ x ∈ cs, x ≠ chDot := fun x hx => hnd x (by simp [hx])
      rw [splitDots_cons_nodot c cs hc, ih hnd']

def parseByteChars : Str → Option Nat
  | [] => none
  | [c1] =>
      if isDigitChar c1 then some (digitVal c1) else none
  | [c1, c2] =>
      if isDigitChar c1 && isDigitChar c2 then
        if c1 = 48 then none
        else some (digitVal c1 * 10 + digitVal c2)
      else none
  | [c1, c2, c3] =>
      if isDigitChar c1 && isDigitChar c2 && isDigitChar c3 then
        if c1 = 48 then none
        else
          let v := digitVal c1 * 100 + digitVal c2 * 10 + digitVal c3
          if v ≤ 255 then some v else none
      else none
  | _ => none

def fmtByte (b : Nat) : Str :=
  if b < 10 then [48 + b]
  else if b < 100 then [48 + b / 10, 48 + b % 10]
  else [48 + b / 100, 48 + (b / 10) % 10, 48 + b % 10]

theorem fmtByte_nodot (b : Nat) (hb : b < 256) :
    ∀ c ∈ fmtByte b, c ≠ chDot := by
  intro c hc
  unfold fmtByte at hc
  change c ≠ 46
  by_cases h10 : b < 10
  · simp only [h10, ↓reduceIte] at hc
    simp at hc
    omega
  · by_cases h100 : b < 100
    · simp only [h10, h100, ↓reduceIte] at hc
      simp at hc
      rcases hc with rfl | rfl <;> omega
    · simp only [h10, h100, ↓reduceIte] at hc
      simp at hc
      rcases hc with rfl | rfl | rfl <;> omega

theorem parseByteChars_fmtByte (b : Nat) (hb : b < 256) :
    parseByteChars (fmtByte b) = some b := by
  unfold fmtByte
  by_cases h10 : b < 10
  · simp only [h10, ↓reduceIte]
    unfold parseByteChars isDigitChar digitVal
    have hd : 48 ≤ 48 + b ∧ 48 + b ≤ 57 := by omega
    simp [hd]
  · by_cases h100 : b < 100
    · simp only [h10, h100, ↓reduceIte]
      unfold parseByteChars isDigitChar digitVal
      have hd1 : 48 ≤ 48 + b / 10 ∧ 48 + b / 10 ≤ 57 := by omega
      have hd2 : 48 ≤ 48 + b % 10 ∧ 48 + b % 10 ≤ 57 := by omega
      simp [hd1, hd2]
      omega
    · simp only [h10, h100, ↓reduceIte]
      unfold parseByteChars isDigitChar digitVal
      have hd1 : 48 ≤ 48 + b / 100 ∧ 48 + b / 100 ≤ 57 := by omega
      have hd2 : 48 ≤ 48 + b / 10 % 10 ∧ 48 + b / 10 % 10 ≤ 57 := by omega
      have hd3 : 48 ≤ 48 + b % 10 ∧ 48 + b % 10 ≤ 57 := by omega
      simp [hd1, hd2, hd3]
      omega

def parseV4 (s : Str) : Option (List Nat) :=
  match splitDots s with
  | [a, b, c, d] =>
      match parseByteChars a, parseByteChars b, parseByteChars c, parseByteChars d with
      | some x, some y, some z, some u => some [x, y, z, u]
      | _, _, _, _ => none
  | _ => none

def formatV4 (bs : List Nat) : Str :=
  match bs with
  | [a, b, c, d] =>
      fmtByte a ++ [chDot] ++ fmtByte b ++ [chDot] ++ fmtByte c ++ [chDot] ++ fmtByte d
  | _ => []

theorem parseV4_formatV4 (a b c d : Nat) (ha : a < 256) (hb : b < 256)
    (hc : c < 256) (hd : d < 256) :
    parseV4 (formatV4 [a, b, c, d]) = some [a, b, c, d] := by
  have hfmt : formatV4 [a, b, c, d] =
      fmtByte a ++ (chDot :: (fmtByte b ++ (chDot :: (fmtByte c ++ (chDot :: fmtByte d))))) := by
    unfold formatV4
    simp only [List.append_assoc, List.singleton_append, List.cons_append, List.nil_append]
  rw [hfmt]
  unfold parseV4
  have h1 := splitDots_concat_dot (fmtByte a)
    (fmtByte b ++ (chDot :: (fmtByte c ++ (chDot :: fmtByte d))))
    (fmtByte_nodot a ha)
  have h2 := splitDots_concat_dot (fmtByte b)
    (fmtByte c ++ (chDot :: fmtByte d)) (fmtByte_nodot b hb)
  have h3 := splitDots_concat_dot (fmtByte c)
    (fmtByte d) (fmtByte_nodot c hc)
  have h4 := splitDots_nodot_list (fmtByte d) (fmtByte_nodot d hd)
  rw [h1, h2, h3, h4]
  simp [parseByteChars_fmtByte a ha, parseByteChars_fmtByte b hb,
    parseByteChars_fmtByte c hc, parseByteChars_fmtByte d hd]

-- prefix laws
def prefixMask (w bits x : Nat) : Nat :=
  (x / 2 ^ (w - bits)) * 2 ^ (w - bits)

def prefixContains (w bits x y : Nat) : Prop :=
  x / 2 ^ (w - bits) = y / 2 ^ (w - bits)

def prefixOverlap (w b1 x b2 y : Nat) : Prop :=
  prefixMask w (Nat.min b1 b2) x = prefixMask w (Nat.min b1 b2) y

theorem prefixContains_iff_mask (w bits x y : Nat) :
    prefixMask w bits x = prefixMask w bits y ↔ prefixContains w bits x y := by
  unfold prefixMask prefixContains
  have hpos : 0 < 2 ^ (w - bits) := Nat.pow_pos (by decide)
  constructor
  · intro h
    exact Nat.mul_right_cancel hpos h
  · intro h
    rw [h]

theorem prefixContains_refl (w bits x : Nat) : prefixContains w bits x x := rfl

theorem prefixContains_symm {w bits x y : Nat}
    (h : prefixContains w bits x y) : prefixContains w bits y x := h.symm

theorem prefixContains_trans {w bits x y z : Nat}
    (h1 : prefixContains w bits x y) (h2 : prefixContains w bits y z) :
    prefixContains w bits x z := h1.trans h2

theorem prefixContains_mask_left (w bits x : Nat) :
    prefixContains w bits (prefixMask w bits x) x := by
  unfold prefixContains prefixMask
  have hpos : 0 < 2 ^ (w - bits) := Nat.pow_pos (by decide)
  have hdiv : ((x / 2 ^ (w - bits)) * 2 ^ (w - bits)) / 2 ^ (w - bits)
      = x / 2 ^ (w - bits) := by
    rw [Nat.mul_div_cancel _ hpos]
  rw [hdiv]

theorem prefixContains_mask_both {w bits x y : Nat} :
    prefixContains w bits x y ↔
      prefixContains w bits (prefixMask w bits x) (prefixMask w bits y) := by
  unfold prefixContains prefixMask
  have hpos : 0 < 2 ^ (w - bits) := Nat.pow_pos (by decide)
  have hx : (x / 2 ^ (w - bits) * 2 ^ (w - bits)) / 2 ^ (w - bits)
      = x / 2 ^ (w - bits) := Nat.mul_div_cancel _ hpos
  have hy : (y / 2 ^ (w - bits) * 2 ^ (w - bits)) / 2 ^ (w - bits)
      = y / 2 ^ (w - bits) := Nat.mul_div_cancel _ hpos
  rw [hx, hy]

theorem prefixOverlap_symm (w b1 x b2 y : Nat)
    (h : prefixOverlap w b1 x b2 y) : prefixOverlap w b2 y b1 x := by
  unfold prefixOverlap at *
  have hmin : Nat.min b2 b1 = Nat.min b1 b2 := Nat.min_comm b2 b1
  rw [hmin]
  exact h.symm

theorem prefixOverlap_refl (w bits x : Nat) : prefixOverlap w bits x bits x := by
  unfold prefixOverlap
  rfl

theorem prefixContains_overlap (w bits x y : Nat)
    (h : prefixContains w bits x y) : prefixOverlap w bits x bits y := by
  unfold prefixOverlap
  have hmin : Nat.min bits bits = bits := Nat.min_self bits
  rw [hmin]
  exact (prefixContains_iff_mask w bits x y).mpr h

-- address increment / decrement boundary
def addrNext (w x : Nat) : Option Nat :=
  if x + 1 < 2 ^ w then some (x + 1) else none

def addrPrev (w x : Nat) : Option Nat :=
  if 0 < x ∧ x < 2 ^ w then some (x - 1) else none

theorem addrPrev_next (w x : Nat) (h : x + 1 < 2 ^ w) :
    addrPrev w (x + 1) = some x := by
  unfold addrPrev
  have hc : 0 < x + 1 ∧ x + 1 < 2 ^ w := by omega
  simp [hc]

theorem addrNext_prev (w x : Nat) (h0 : 0 < x) (h : x < 2 ^ w) :
    addrNext w (x - 1) = some x := by
  unfold addrNext
  have hc : x - 1 + 1 < 2 ^ w := by omega
  simp [hc]
  omega

theorem addrNext_overflow (w x : Nat) (h : ¬ x + 1 < 2 ^ w) :
    addrNext w x = none := by
  unfold addrNext
  simp [h]

end NetIp


/-! ## URL percent / query escaping (`neturl.x` + `http.x`) -/

namespace NetUrl

def isHexDigit (c : Nat) : Bool :=
  (decide (48 ≤ c ∧ c ≤ 57)) || (decide (65 ≤ c ∧ c ≤ 70)) || (decide (97 ≤ c ∧ c ≤ 102))

def hexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else none

def hexChar (v : Nat) (upper : Bool) : Nat :=
  if v < 10 then 48 + v
  else if upper then 55 + v else 87 + v

theorem hexVal_hexChar (v : Nat) (hv : v < 16) (upper : Bool) :
    hexVal (hexChar v upper) = some v := by
  unfold hexChar
  by_cases h10 : v < 10
  · simp only [h10, ↓reduceIte]
    unfold hexVal
    have hc : 48 ≤ 48 + v ∧ 48 + v ≤ 57 := by omega
    simp [hc]
  · simp only [h10, ↓reduceIte]
    cases upper
    · unfold hexVal
      have hlo : ¬ (48 ≤ 87 + v ∧ 87 + v ≤ 57) := by omega
      have hmid : ¬ (65 ≤ 87 + v ∧ 87 + v ≤ 70) := by omega
      have hhi : 97 ≤ 87 + v ∧ 87 + v ≤ 102 := by omega
      simp [hlo, hmid, hhi]
    · unfold hexVal
      have hlo : ¬ (48 ≤ 55 + v ∧ 55 + v ≤ 57) := by omega
      have hhi : 65 ≤ 55 + v ∧ 55 + v ≤ 70 := by omega
      simp [hlo, hhi]

def isUnreserved (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57) || decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122) ||
  decide (c = 45) || decide (c = 95) || decide (c = 46) || decide (c = 126)

theorem isUnreserved_true_iff (c : Nat) :
    isUnreserved c = true ↔
      ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
        c = 45 ∨ c = 95 ∨ c = 46 ∨ c = 126) := by
  unfold isUnreserved
  simp only [Bool.or_eq_true, decide_eq_true_eq, or_assoc]

theorem isUnreserved_ne_percent {c : Nat} (h : isUnreserved c = true) : c ≠ 37 := by
  have := (isUnreserved_true_iff c).mp h
  rcases this with h | h | h | h | h | h | h <;> omega

theorem isUnreserved_ne_plus {c : Nat} (h : isUnreserved c = true) : c ≠ 43 := by
  have := (isUnreserved_true_iff c).mp h
  rcases this with h | h | h | h | h | h | h <;> omega

theorem isUnreserved_ne_space {c : Nat} (h : isUnreserved c = true) : c ≠ 32 := by
  have := (isUnreserved_true_iff c).mp h
  rcases this with h | h | h | h | h | h | h <;> omega

def pctEncode : Str → Str
  | [] => []
  | c :: cs =>
      if isUnreserved c then c :: pctEncode cs
      else 37 :: hexChar (c / 16) true :: hexChar (c % 16) true :: pctEncode cs

def pctDecode (plusSpace : Bool) : Str → Option Str
  | [] => some []
  | c :: cs =>
      if c = 37 then
        match cs with
        | h :: l :: rest =>
            match hexVal h, hexVal l with
            | some hi, some lo =>
                match pctDecode plusSpace rest with
                | some tail => some ((hi * 16 + lo) :: tail)
                | none => none
            | _, _ => none
        | _ => none
      else
        match pctDecode plusSpace cs with
        | some tail =>
            if plusSpace = true ∧ c = 43 then some (32 :: tail) else some (c :: tail)
        | none => none

theorem pctDecode_pctEncode (plus : Bool) (s : Str)
    (hs : ∀ c ∈ s, c < 256) :
    pctDecode plus (pctEncode s) = some s := by
  induction s with
  | nil => simp [pctEncode, pctDecode]
  | cons c cs ih =>
      have hc : c < 256 := hs c (by simp)
      have hcs : ∀ x ∈ cs, x < 256 := fun x hx => hs x (by simp [hx])
      have ih' := ih hcs
      unfold pctEncode
      by_cases hu : isUnreserved c = true
      · have hp := isUnreserved_ne_percent hu
        have hpl := isUnreserved_ne_plus hu
        simp only [hu, ↓reduceIte]
        unfold pctDecode
        simp only [hp, ↓reduceIte]
        simp [hpl, ih']
      · have huf : isUnreserved c = false := by cases h : isUnreserved c <;> simp_all
        simp only [huf, Bool.false_eq_true, ↓reduceIte]
        have hhi : c / 16 < 16 := by omega
        have hlo : c % 16 < 16 := by omega
        unfold pctDecode
        simp only [↓reduceIte]
        rw [hexVal_hexChar (c / 16) hhi true, hexVal_hexChar (c % 16) hlo true]
        simp only [↓reduceIte]
        rw [show (c / 16) * 16 + c % 16 = c by omega]
        simp [ih']

def queryEncode : Str → Str
  | [] => []
  | c :: cs =>
      if c = 32 then 43 :: queryEncode cs
      else if isUnreserved c then c :: queryEncode cs
      else 37 :: hexChar (c / 16) true :: hexChar (c % 16) true :: queryEncode cs

theorem queryDecode_queryEncode (s : Str) (hs : ∀ c ∈ s, c < 256) :
    pctDecode true (queryEncode s) = some s := by
  induction s with
  | nil => simp [queryEncode, pctDecode]
  | cons c cs ih =>
      have hc : c < 256 := hs c (by simp)
      have hcs : ∀ x ∈ cs, x < 256 := fun x hx => hs x (by simp [hx])
      have ih' := ih hcs
      unfold queryEncode
      by_cases hsp : c = 32
      · simp only [hsp, ↓reduceIte]
        unfold pctDecode
        simp only [↓reduceIte]
        simp [ih']
      · simp only [hsp, ↓reduceIte]
        by_cases hu : isUnreserved c = true
        · have hp := isUnreserved_ne_percent hu
          have hpl := isUnreserved_ne_plus hu
          simp only [hu, ↓reduceIte]
          unfold pctDecode
          simp only [hp, ↓reduceIte]
          simp [hpl, ih']
        · have huf : isUnreserved c = false := by cases h : isUnreserved c <;> simp_all
          simp only [huf, Bool.false_eq_true, ↓reduceIte]
          have hhi : c / 16 < 16 := by omega
          have hlo : c % 16 < 16 := by omega
          unfold pctDecode
          simp only [↓reduceIte]
          rw [hexVal_hexChar (c / 16) hhi true, hexVal_hexChar (c % 16) hlo true]
          simp only [↓reduceIte]
          rw [show (c / 16) * 16 + c % 16 = c by omega]
          simp [ih']

theorem query_space_plus : queryEncode [32] = [43] := by decide
theorem query_plus_roundtrip : pctDecode true [43] = some [32] := by decide
theorem component_plus_kept : pctDecode false [43] = some [43] := by decide
theorem decode_truncated_percent : pctDecode true [37] = none := by decide
theorem decode_truncated_hex1 : pctDecode true [37, 52] = none := by decide
theorem decode_bad_hex : pctDecode true [37, 52, 71] = none := by decide
theorem decode_upper_hex : pctDecode true [37, 52, 49] = some [65] := by decide

end NetUrl


/-! ## MIME media-type helpers (`mime.x`) -/

namespace Mime

def isTokenChar (c : Nat) : Bool :=
  decide (32 < c ∧ c < 127) &&
  !(decide (c = 40) || decide (c = 41) || decide (c = 60) || decide (c = 62) ||
    decide (c = 64) || decide (c = 44) || decide (c = 59) || decide (c = 58) ||
    decide (c = 92) || decide (c = 34) || decide (c = 47) || decide (c = 91) ||
    decide (c = 93) || decide (c = 63) || decide (c = 61))

theorem isTokenChar_iff (c : Nat) :
    isTokenChar c = true ↔
      32 < c ∧ c < 127 ∧ c ≠ 40 ∧ c ≠ 41 ∧ c ≠ 60 ∧ c ≠ 62 ∧ c ≠ 64 ∧
      c ≠ 44 ∧ c ≠ 59 ∧ c ≠ 58 ∧ c ≠ 92 ∧ c ≠ 34 ∧ c ≠ 47 ∧ c ≠ 91 ∧
      c ≠ 93 ∧ c ≠ 63 ∧ c ≠ 61 := by
  unfold isTokenChar
  simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true', Bool.or_eq_true,
    Bool.or_eq_false_iff, decide_eq_false_iff_not]
  constructor <;> intro h <;> omega

def needsQuote : Str → Bool
  | [] => false
  | c :: cs => if isTokenChar c then needsQuote cs else true

theorem needsQuote_false_iff (s : Str) :
    needsQuote s = false ↔ ∀ c ∈ s, isTokenChar c = true := by
  induction s with
  | nil => simp [needsQuote]
  | cons c cs ih =>
      unfold needsQuote
      by_cases hc : isTokenChar c = true
      · simp only [hc, ↓reduceIte]
        rw [ih]
        constructor
        · intro hall x hx
          rcases List.mem_cons.mp hx with rfl | hx'
          · exact hc
          · exact hall x hx'
        · intro hall x hx
          exact hall x (by simp [hx])
      · have hcf : isTokenChar c = false := by cases h : isTokenChar c <;> simp_all
        simp only [hcf, Bool.false_eq_true, ↓reduceIte]
        constructor
        · intro h
          exact absurd h (by decide)
        · intro hall
          have hct : isTokenChar c = true := hall c (by simp)
          rw [hcf] at hct
          exact absurd hct (by decide)

theorem token_not_space {c : Nat} (h : isTokenChar c = true) : c ≠ 32 ∧ c ≠ 9 := by
  have := (isTokenChar_iff c).mp h
  omega

def escapeQuoted : Str → Str
  | [] => []
  | c :: cs =>
      if c = 34 ∨ c = 92 then 92 :: c :: escapeQuoted cs
      else c :: escapeQuoted cs

theorem escapeQuoted_eq_self (v : Str)
    (hq : 34 ∉ v) (hb : 92 ∉ v) : escapeQuoted v = v := by
  induction v with
  | nil => rfl
  | cons c cs ih =>
      have hc1 : c ≠ 34 := fun e => hq (by simp [e])
      have hc2 : c ≠ 92 := fun e => hb (by simp [e])
      have ih' : escapeQuoted cs = cs := ih (fun e => hq (by simp [e])) (fun e => hb (by simp [e]))
      simp [escapeQuoted, hc1, hc2, ih']

def formatValue (v : Str) : Str :=
  if needsQuote v then 34 :: (escapeQuoted v ++ [34]) else v

def readQuotedAux : Str → Str
  | [] => []
  | c :: cs =>
      if c = 92 then
        match cs with
        | d :: rest => d :: readQuotedAux rest
        | [] => [c]
      else if c = 34 then []
      else c :: readQuotedAux cs

theorem readQuotedAux_append_close (v : Str)
    (hq : 34 ∉ v) (hb : 92 ∉ v) : readQuotedAux (v ++ [34]) = v := by
  induction v with
  | nil => simp [readQuotedAux]
  | cons c cs ih =>
      have hc1 : c ≠ 34 := fun e => hq (by simp [e])
      have hc2 : c ≠ 92 := fun e => hb (by simp [e])
      have ih' : readQuotedAux (cs ++ [34]) = cs :=
        ih (fun e => hq (by simp [e])) (fun e => hb (by simp [e]))
      simp only [List.cons_append]
      unfold readQuotedAux
      simp [hc1, hc2, ih']

def filterSpacesTabs : Str → Str
  | [] => []
  | c :: cs => if c = 32 ∨ c = 9 then filterSpacesTabs cs else c :: filterSpacesTabs cs

theorem filterSpacesTabs_eq_self (v : Str)
    (h : ∀ c ∈ v, c ≠ 32 ∧ c ≠ 9) : filterSpacesTabs v = v := by
  induction v with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      have ih' : filterSpacesTabs cs = cs := ih (fun x hx => h x (by simp [hx]))
      simp [filterSpacesTabs, hc.1, hc.2, ih']

def parseValue (s : Str) : Option Str :=
  match s with
  | 34 :: rest => some (readQuotedAux rest)
  | _ => some (filterSpacesTabs s)

theorem isTokenChar_ne_quote {c : Nat} (h : isTokenChar c = true) : c ≠ 34 := by
  have := (isTokenChar_iff c).mp h
  omega

theorem parseValue_formatValue (v : Str)
    (hq : 34 ∉ v) (hb : 92 ∉ v) :
    parseValue (formatValue v) = some v := by
  unfold formatValue
  by_cases hn : needsQuote v = true
  · simp only [hn, ↓reduceIte]
    rw [escapeQuoted_eq_self v hq hb]
    simp only [parseValue]
    rw [readQuotedAux_append_close v hq hb]
  · have hnf : needsQuote v = false := by cases h : needsQuote v <;> simp_all
    have ht : ∀ c ∈ v, isTokenChar c = true := (needsQuote_false_iff v).mp hnf
    have hf : filterSpacesTabs v = v := filterSpacesTabs_eq_self v (fun c hc =>
      token_not_space (ht c hc))
    have hcond : ¬ (needsQuote v = true) := by simp [hnf]
    simp only [hcond, ↓reduceIte]
    cases v with
    | nil => simp [parseValue, hf]
    | cons c cs =>
        have hcne : c ≠ 34 := isTokenChar_ne_quote (ht c (by simp))
        simp [parseValue, hcne, hf]

theorem readQuotedAux_escapeQuoted_append_close (v : Str) :
    readQuotedAux (escapeQuoted v ++ [34]) = v := by
  induction v with
  | nil => rfl
  | cons c cs ih =>
      simp only [escapeQuoted]
      by_cases h : c = 34 ∨ c = 92
      · simp only [h, ↓reduceIte, List.cons_append]
        simp [readQuotedAux, ih]
      · have hc34 : c ≠ 34 := fun e => h (Or.inl e)
        have hc92 : c ≠ 92 := fun e => h (Or.inr e)
        simp only [h, ↓reduceIte, List.cons_append]
        unfold readQuotedAux
        simp [hc34, hc92, ih]

theorem parseValue_formatValue_roundtrip (v : Str) :
    parseValue (formatValue v) = some v := by
  unfold formatValue
  by_cases hn : needsQuote v = true
  · simp only [hn, ↓reduceIte]
    simp only [parseValue]
    rw [readQuotedAux_escapeQuoted_append_close v]
  · have hnf : needsQuote v = false := by cases h : needsQuote v <;> simp_all
    have ht : ∀ c ∈ v, isTokenChar c = true := (needsQuote_false_iff v).mp hnf
    have hf : filterSpacesTabs v = v := filterSpacesTabs_eq_self v (fun c hc =>
      token_not_space (ht c hc))
    simp only [hn, ↓reduceIte]
    cases v with
    | nil => simp [parseValue, hf]
    | cons c cs =>
        have hcne : c ≠ 34 := isTokenChar_ne_quote (ht c (by simp))
        simp [parseValue, hcne, hf]

def splitQuotedAux (inQuote : Bool) (cur : Str) (done : List Str) : Str → List Str
  | [] => done ++ [cur.reverse]
  | c :: cs =>
      if inQuote then
        if c = 92 then
          match cs with
          | d :: rest => splitQuotedAux true (d :: c :: cur) done rest
          | [] => splitQuotedAux true (c :: cur) done []
        else if c = 34 then splitQuotedAux false (c :: cur) done cs
        else splitQuotedAux true (c :: cur) done cs
      else if c = 34 then splitQuotedAux true (c :: cur) done cs
      else if c = 59 then splitQuotedAux false [] (done ++ [cur.reverse]) cs
      else splitQuotedAux false (c :: cur) done cs

def splitQuoted (s : Str) : List Str := splitQuotedAux false [] [] s

theorem splitQuoted_preserves_backslash :
    splitQuoted [34, 97, 92, 98, 34] = [[34, 97, 92, 98, 34]] := by decide

theorem splitQuoted_splits_semicolon :
    splitQuoted [97, 59, 98] = [[97], [98]] := by decide

theorem splitQuoted_escaped_quote_not_delimiter :
    splitQuoted [34, 97, 92, 34, 59, 98, 34] = [[34, 97, 92, 34, 59, 98, 34]] := by decide

end Mime


/-! ## Command-line option parsing (`command_line.x`) -/

namespace CommandLine

def isNameStart (c : Nat) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122) || decide (c = 95)

def isNameContinue (c : Nat) : Bool :=
  isNameStart c || decide (48 ≤ c ∧ c ≤ 57) || decide (c = 45) || decide (c = 46)

def validLongName : Str → Bool
  | [] => false
  | c :: cs => isNameStart c && cs.all isNameContinue

theorem validLongName_nil : validLongName [] = false := rfl

theorem validLongName_cons_iff (c cs) :
    validLongName (c :: cs) = true ↔
      isNameStart c = true ∧ ∀ x ∈ cs, isNameContinue x = true := by
  unfold validLongName
  simp only [Bool.and_eq_true]
  constructor
  · intro h
    exact ⟨h.1, List.all_eq_true.mp h.2⟩
  · intro h
    exact ⟨h.1, List.all_eq_true.mpr h.2⟩

theorem validLongName_nonempty {s : Str} (h : validLongName s = true) : s ≠ [] := by
  cases s with
  | nil => simp [validLongName] at h
  | cons c cs => simp

theorem validLongName_head {c : Nat} {cs : Str}
    (h : validLongName (c :: cs) = true) : isNameStart c = true :=
  (validLongName_cons_iff c cs).mp h |>.1

theorem validLongName_tail {c : Nat} {cs : Str}
    (h : validLongName (c :: cs) = true) :
    ∀ x ∈ cs, isNameContinue x = true :=
  (validLongName_cons_iff c cs).mp h |>.2

theorem validLongName_examples :
    validLongName [95, 120, 45, 49] = true ∧
    validLongName [49, 120] = false ∧
    validLongName [] = false := by decide

def validShortName : Str → Bool
  | [] => true
  | [c] => decide (32 < c) && decide (c ≠ 45) && decide (c ≠ 61)
  | _ => false

theorem validShortName_empty : validShortName [] = true := rfl

theorem validShortName_single_iff (c : Nat) :
    validShortName [c] = true ↔ 32 < c ∧ c ≠ 45 ∧ c ≠ 61 := by
  unfold validShortName
  simp only [Bool.and_eq_true, decide_eq_true_eq, ne_eq]
  constructor
  · intro h; exact ⟨h.1.1, h.1.2, h.2⟩
  · intro h; exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩

theorem validShortName_long_false (a b : Nat) (rest : Str) :
    validShortName (a :: b :: rest) = false := by
  cases rest <;> rfl

theorem validShortName_examples :
    validShortName [65] = true ∧ validShortName [45] = false ∧
    validShortName [61] = false ∧ validShortName [65, 66] = false := by decide

structure Spec where
  name : Str
  short : Str
  takesValue : Bool
  repeatable : Bool
  default : Str

structure Opt where
  name : Str
  value : Str
  provided : Bool

def providedCount (name : Str) (opts : List Opt) : Nat :=
  (opts.filter (fun o => decide (o.name = name) && o.provided)).length

theorem providedCount_nil (name : Str) : providedCount name [] = 0 := rfl

theorem providedCount_append_same (name : Str) (opts : List Opt)
    (value : Str) (provided : Bool) :
    providedCount name (opts ++ [{ name := name, value := value, provided := provided }]) =
      providedCount name opts + (if provided then 1 else 0) := by
  unfold providedCount
  rw [List.filter_append]
  simp only [List.filter]
  have hdec : decide (name = name) = true := decide_eq_true rfl
  cases provided <;> simp [hdec, Nat.add_comm]

def addOption (opts : List Opt) (sp : Spec) (value : Str) : Option (List Opt) :=
  if !sp.repeatable && providedCount sp.name opts > 0 then none
  else some (opts ++ [{ name := sp.name, value := value, provided := true }])

theorem addOption_none_implies (opts sp value)
    (h : addOption opts sp value = none) :
    sp.repeatable = false ∧ providedCount sp.name opts > 0 := by
  unfold addOption at h
  by_cases hc : (!sp.repeatable && decide (providedCount sp.name opts > 0)) = true
  · simp only [hc, ↓reduceIte] at h
    simp only [Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq] at hc
    exact hc
  · simp only [hc, ↓reduceIte] at h
    cases h

theorem addOption_some_append (opts sp value out)
    (h : addOption opts sp value = some out) :
    out = opts ++ [{ name := sp.name, value := value, provided := true }] := by
  unfold addOption at h
  split at h
  · cases h
  · injection h with hh
    exact hh.symm

theorem addOption_repeatable_some (opts sp value) (hr : sp.repeatable = true) :
    addOption opts sp value =
      some (opts ++ [{ name := sp.name, value := value, provided := true }]) := by
  unfold addOption
  simp [hr]

theorem addOption_fresh_some (opts sp value)
    (hf : providedCount sp.name opts = 0) :
    addOption opts sp value =
      some (opts ++ [{ name := sp.name, value := value, provided := true }]) := by
  unfold addOption
  have hnot : ¬ (providedCount sp.name opts > 0) := by omega
  simp [hnot]

theorem addOption_duplicate_none (opts sp value)
    (hr : sp.repeatable = false) (hd : providedCount sp.name opts > 0) :
    addOption opts sp value = none := by
  unfold addOption
  simp [hr, hd]

def hasName (n : Str) (opts : List Opt) : Bool :=
  opts.any (fun o => decide (o.name = n))

theorem hasName_append_single (n : Str) (opts : List Opt) (o : Opt) :
    hasName n (opts ++ [o]) = (hasName n opts || decide (o.name = n)) := by
  unfold hasName
  rw [List.any_append]
  simp

theorem hasName_of_true (n : Str) (opts : List Opt) (o : Opt)
    (h : hasName n opts = true) : hasName n (opts ++ [o]) = true := by
  rw [hasName_append_single, h]
  simp

def applyDefaultsAux : List Spec → List Opt → List Opt
  | [], acc => acc
  | sp :: rest, acc =>
      let acc' :=
        if sp.default ≠ [] ∧ hasName sp.name acc = false then
          acc ++ [{ name := sp.name, value := sp.default, provided := false }]
        else acc
      applyDefaultsAux rest acc'

def applyDefaults (specs : List Spec) (opts : List Opt) : List Opt :=
  applyDefaultsAux specs opts

theorem applyDefaults_preserves (specs : List Spec) (opts : List Opt) (n : Str)
    (h : hasName n opts = true) : hasName n (applyDefaults specs opts) = true := by
  induction specs generalizing opts with
  | nil => exact h
  | cons sp rest ih =>
      unfold applyDefaults applyDefaultsAux
      by_cases hc : sp.default ≠ [] ∧ hasName sp.name opts = false
      · simp only [if_pos hc]
        apply ih
        exact hasName_of_true n opts { name := sp.name, value := sp.default, provided := false } h
      · simp only [if_neg hc]
        exact ih opts h

theorem applyDefaults_head_added (sp : Spec) (rest : List Spec) (opts : List Opt)
    (hd : sp.default ≠ []) (hn : hasName sp.name opts = false) :
    hasName sp.name (applyDefaults (sp :: rest) opts) = true := by
  unfold applyDefaults applyDefaultsAux
  have hc : sp.default ≠ [] ∧ hasName sp.name opts = false := ⟨hd, hn⟩
  simp only [if_pos hc]
  have h0 : hasName sp.name
      (opts ++ [{ name := sp.name, value := sp.default, provided := false }]) = true := by
    rw [hasName_append_single]
    simp
  exact applyDefaults_preserves rest _ sp.name h0

inductive ArgKind where
  | EndOpts
  | Long (body : Str)
  | Short (body : Str)
  | Positional

def classifyArg : Str → ArgKind
  | [] => ArgKind.Positional
  | [45] => ArgKind.Positional
  | [45, 45] => ArgKind.EndOpts
  | 45 :: 45 :: c :: rest => ArgKind.Long (c :: rest)
  | 45 :: c :: rest => ArgKind.Short (c :: rest)
  | _ => ArgKind.Positional

def scanArgs : Bool → List Str → List Str × List Str
  | true, rest => ([], rest)
  | false, [] => ([], [])
  | false, arg :: rest =>
      match classifyArg arg with
      | ArgKind.EndOpts => scanArgs true rest
      | ArgKind.Positional =>
          let r := scanArgs false rest
          (r.1, arg :: r.2)
      | ArgKind.Long b =>
          let r := scanArgs false rest
          (b :: r.1, r.2)
      | ArgKind.Short b =>
          let r := scanArgs false rest
          (b :: r.1, r.2)

theorem scanArgs_terminator (rest : List Str) :
    scanArgs false ([45, 45] :: rest) = ([], rest) := by
  simp [scanArgs, classifyArg]

theorem scanArgs_true_all_positional (rest : List Str) :
    scanArgs true rest = ([], rest) := by
  simp [scanArgs]

theorem classify_short_body_nonempty (s : Str) (b : Str)
    (h : classifyArg s = ArgKind.Short b) : b ≠ [] := by
  unfold classifyArg at h
  split at h
  · cases h
  · cases h
  · cases h
  · cases h
  · rename_i c rest heq
    injection h with hb
    subst hb
    simp
  · cases h

theorem classify_long_body_nonempty (s : Str) (b : Str)
    (h : classifyArg s = ArgKind.Long b) : b ≠ [] := by
  unfold classifyArg at h
  split at h
  · cases h
  · cases h
  · cases h
  · rename_i c rest heq
    injection h with hb
    subst hb
    simp
  · cases h
  · cases h

end CommandLine


namespace Path2
open Path

def isAsciiLetter (c : Nat) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122)

theorem isAsciiLetter_iff (c : Nat) :
    isAsciiLetter c = true ↔ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) := by
  simp [isAsciiLetter]

def isAbsUnix (s : Str) : Bool :=
  match s with
  | [] => false
  | c :: _ => isSep false c

theorem isAbsUnix_iff (s : Str) :
    isAbsUnix s = true ↔ ∃ rest, s = chSlash :: rest := by
  cases s with
  | nil => simp [isAbsUnix]
  | cons c cs =>
      unfold isAbsUnix
      have h : isSep false c = decide (c = chSlash) := by
        unfold isSep; simp
      simp [h, decide_eq_true_eq]

/-- Split on a single separator character over a reversed accumulator. -/
def splitGo (sep : Nat) (rev : Str) : Str → List Str
  | [] => [rev.reverse]
  | c :: cs =>
      if c = sep then rev.reverse :: splitGo sep [] cs
      else splitGo sep (c :: rev) cs

def splitSep (sep : Nat) (s : Str) : List Str := splitGo sep [] s

theorem splitGo_ne_nil (sep : Nat) (rev : Str) (s : Str) : splitGo sep rev s ≠ [] := by
  induction s generalizing rev with
  | nil => simp [splitGo]
  | cons c cs ih =>
      unfold splitGo
      by_cases hc : c = sep
      · simp [hc]
      · simp only [hc, ↓reduceIte]
        exact ih (c :: rev)

theorem splitGo_prefix (sep : Nat) (a : Str) (s rev : Str)
    (ha : ∀ c ∈ a, c ≠ sep) :
    splitGo sep rev (a ++ s) = splitGo sep (a.reverse ++ rev) s := by
  induction a generalizing rev with
  | nil => simp
  | cons x xs ih =>
      have hx : x ≠ sep := ha x (by simp)
      have hxs : ∀ c ∈ xs, c ≠ sep := fun c hc => ha c (by simp [hc])
      rw [List.cons_append]
      have hstep : splitGo sep rev (x :: (xs ++ s)) = splitGo sep (x :: rev) (xs ++ s) := by
        show (if x = sep then rev.reverse :: splitGo sep [] (xs ++ s) else splitGo sep (x :: rev) (xs ++ s)) = _
        rw [ite_eq_right hx]
      rw [hstep]
      have hih := ih (x :: rev) hxs
      rw [hih]
      rw [List.reverse_cons]
      simp [List.append_assoc]

theorem splitGo_flush (sep : Nat) (a : Str) (rest rev : Str)
    (ha : ∀ c ∈ a, c ≠ sep) :
    splitGo sep rev (a ++ sep :: rest) =
      (a.reverse ++ rev).reverse :: splitGo sep [] rest := by
  rw [splitGo_prefix sep a (sep :: rest) rev ha]
  have hstep : splitGo sep (a.reverse ++ rev) (sep :: rest) =
      (a.reverse ++ rev).reverse :: splitGo sep [] rest := by
    show (if sep = sep then (a.reverse ++ rev).reverse :: splitGo sep [] rest else _) = _
    rw [ite_eq_left rfl]
  rw [hstep]

theorem splitSep_concat_sep (sep : Nat) (a rest : Str)
    (hnd : ∀ c ∈ a, c ≠ sep) :
    splitSep sep (a ++ sep :: rest) = a :: splitSep sep rest := by
  unfold splitSep
  rw [splitGo_flush sep a rest [] hnd]
  simp

theorem splitSep_nosep_list (sep : Nat) (a : Str) (hnd : ∀ c ∈ a, c ≠ sep) :
    splitSep sep a = [a] := by
  unfold splitSep
  rw [show a = a ++ [] from (List.append_nil a).symm]
  rw [splitGo_prefix sep a [] [] hnd]
  simp [splitGo]

/-- Nonempty components of a slash-separated string (`path_clean_style`). -/
def compsU (s : Str) : List Str := (splitSep chSlash s).filter (fun c => decide (c ≠ []))

theorem compsU_ne_nil_elem (s : Str) : ∀ c ∈ compsU s, c ≠ [] := by
  intro c hc
  unfold compsU at hc
  rw [List.mem_filter] at hc
  simpa using hc.2

theorem splitSep_noslash (a : Str) (h : ∀ c ∈ a, c ≠ chSlash) : splitSep chSlash a = [a] :=
  splitSep_nosep_list chSlash a h

/-- Component stack fold of `path_clean_style`: `.` dropped, `..` cancels a
    previous non-`..` component, relative leading `..` retained. -/
def cleanStep (absolute : Bool) (st : List Str) (c : Str) : List Str :=
  if c = [chDot] then st
  else if c = [chDot, chDot] then
    match st with
    | p :: ps => if p = [chDot, chDot] then (if absolute then st else c :: st) else ps
    | [] => if absolute then [] else [c]
  else c :: st

def cleanFold (absolute : Bool) (cs : List Str) : List Str :=
  cs.foldl (cleanStep absolute) []

theorem cleanStep_nonempty (absolute : Bool) (st : List Str) (c : Str)
    (hc : c ≠ []) :
    (∀ x ∈ st, x ≠ []) → ∀ x ∈ cleanStep absolute st c, x ≠ [] := by
  intro hst x hx
  unfold cleanStep at hx
  by_cases h1 : c = [chDot]
  · rw [ite_eq_left h1] at hx; exact hst x hx
  rw [ite_eq_right h1] at hx
  by_cases h2 : c = [chDot, chDot]
  · rw [ite_eq_left h2] at hx
    cases st with
    | nil =>
        by_cases ha : absolute
        · rw [ite_eq_left ha] at hx
          simp at hx
        · rw [ite_eq_right ha] at hx
          rw [List.mem_singleton] at hx
          rw [hx]; exact hc
    | cons p ps =>
        dsimp only at hx
        by_cases hp : p = [chDot, chDot]
        · rw [ite_eq_left hp] at hx
          by_cases ha : absolute
          · rw [ite_eq_left ha] at hx
            rw [List.mem_cons] at hx
            rcases hx with h | h
            · exact hst x (by rw [h]; simp)
            · exact hst x (List.mem_cons_of_mem p h)
          · rw [ite_eq_right ha] at hx
            rw [List.mem_cons] at hx
            rcases hx with h | h
            · rw [h]; exact hc
            · rw [List.mem_cons] at h
              rcases h with h1' | h1'
              · exact hst x (by rw [h1']; simp)
              · exact hst x (List.mem_cons_of_mem p h1')
        · rw [ite_eq_right hp] at hx
          exact hst x (List.mem_cons_of_mem p hx)
  · rw [ite_eq_right h2] at hx
    rw [List.mem_cons] at hx
    rcases hx with h | h
    · rw [h]; exact hc
    · exact hst x h

theorem cleanFold_nonempty (absolute : Bool) (cs : List Str)
    (hcs : ∀ c ∈ cs, c ≠ []) :
    ∀ x ∈ cleanFold absolute cs, x ≠ [] := by
  unfold cleanFold
  have hgen : ∀ (l : List Str) (st : List Str), (∀ c ∈ l, c ≠ []) →
      (∀ x ∈ st, x ≠ []) → ∀ x ∈ l.foldl (cleanStep absolute) st, x ≠ [] := by
    intro l
    induction l with
    | nil =>
        intro st _ hst x hx
        exact hst x hx
    | cons c cs ih =>
        intro st hc hst
        rw [List.foldl_cons]
        apply ih
        · intro x hx; exact hc x (by simp [hx])
        · exact cleanStep_nonempty absolute st c (hc c (by simp)) hst
  exact hgen cs [] hcs (by simp)

theorem cleanStep_abs_no_dotdot (st : List Str) (c : Str)
    (h : ∀ x ∈ st, x ≠ [chDot, chDot]) :
    ∀ x ∈ cleanStep true st c, x ≠ [chDot, chDot] := by
  intro x hx
  unfold cleanStep at hx
  by_cases h1 : c = [chDot]
  · rw [ite_eq_left h1] at hx; exact h x hx
  rw [ite_eq_right h1] at hx
  by_cases h2 : c = [chDot, chDot]
  · rw [ite_eq_left h2] at hx
    cases st with
    | nil => rw [ite_eq_left rfl] at hx; simp at hx
    | cons p ps =>
        dsimp only at hx
        by_cases hp : p = [chDot, chDot]
        · rw [ite_eq_left hp] at hx
          rw [ite_eq_left rfl] at hx
          rw [List.mem_cons] at hx
          rcases hx with hx0 | hx0
          · rw [hx0]; exact h p (by simp)
          · exact h x (List.mem_cons_of_mem p hx0)
        · rw [ite_eq_right hp] at hx
          exact h x (List.mem_cons_of_mem p hx)
  · rw [ite_eq_right h2] at hx
    rw [List.mem_cons] at hx
    rcases hx with hx0 | hx0
    · rw [hx0]; exact h2
    · exact h x hx0

theorem cleanFold_abs_no_dotdot (cs : List Str) :
    ∀ x ∈ cleanFold true cs, x ≠ [chDot, chDot] := by
  unfold cleanFold
  have hgen : ∀ (l : List Str) (st : List Str),
      (∀ x ∈ st, x ≠ [chDot, chDot]) →
      ∀ x ∈ l.foldl (cleanStep true) st, x ≠ [chDot, chDot] := by
    intro l
    induction l with
    | nil => intro st h x hx; exact h x hx
    | cons c cs ih =>
        intro st h
        rw [List.foldl_cons]
        exact ih _ (cleanStep_abs_no_dotdot st c h)
  exact hgen cs [] (by simp)

/-- Output of Unix `path_clean`: root `/` when absolute; relative output joins
    the stack; empty output becomes `.`. -/
def cleanUnixStr (st : List Str) : Str :=
  match st.reverse with
  | [] => []
  | c :: cs => c ++ cs.foldl (fun acc x => acc ++ chSlash :: x) []

def cleanUnix (s : Str) : Str :=
  if isAbsUnix s then
    let st := cleanFold true (compsU s)
    let body := cleanUnixStr st
    chSlash :: body
  else
    let st := cleanFold false (compsU s)
    let body := cleanUnixStr st
    if body = [] then [chDot] else body

theorem cleanUnix_empty : cleanUnix [] = [chDot] := by decide
theorem cleanUnix_slash : cleanUnix [chSlash] = [chSlash] := by decide
theorem cleanUnix_abs_dotdot : cleanUnix (chSlash :: chSlash :: chDot :: chDot :: []) = [chSlash] := by decide
theorem cleanUnix_examples :
    cleanUnix [chSlash, 97, chSlash, chDot, chSlash, 98] = [chSlash, 97, chSlash, 98] ∧
    cleanUnix [97, chSlash, chDot, chSlash, 98, chSlash, chDot, chDot, chSlash, 99] = [97, chSlash, 99] ∧
    cleanUnix [chDot, chDot, chSlash, 97] = [chDot, chDot, chSlash, 97] ∧
    cleanUnix [97, chSlash, chDot, chDot, chSlash, chDot, chDot, chSlash, 98] = [chDot, chDot, chSlash, 98] := by decide

end Path2

namespace TimeEpoch2
open TimeEpoch

theorem floorDiv_add_400 (y : Int) : floorDiv (y + 400) 400 = floorDiv y 400 + 1 := by
  unfold floorDiv
  rw [Int.fdiv_eq_ediv, Int.fdiv_eq_ediv]
  have h1 : 0 ≤ (400 : Int) ∨ (400 : Int) ∣ y := Or.inl (by decide)
  have h2 : 0 ≤ (400 : Int) ∨ (400 : Int) ∣ y + 400 := Or.inl (by decide)
  simp [h1, h2]
  omega

theorem daysFromCivil_add_400 (y m d : Int) :
    daysFromCivil (y + 400) m d = daysFromCivil y m d + 146097 := by
  unfold daysFromCivil
  by_cases h : m ≤ 2
  · have h' : ¬ (2 < m) := by omega
    simp only [h, h', ↓reduceIte]
    have hd : floorDiv (y + 400 - 1) 400 = floorDiv (y - 1) 400 + 1 := by
      have : y + 400 - 1 = (y - 1) + 400 := by omega
      rw [this, floorDiv_add_400]
    rw [hd]
    omega
  · have h' : 2 < m := by omega
    simp only [h, h', ↓reduceIte]
    rw [floorDiv_add_400]
    omega


theorem dfc_2000_feb29_mar1 : daysFromCivil 2000 2 29 + 1 = daysFromCivil 2000 3 1 := by decide
theorem dfc_1900_not_leap : isLeap 1900 = false := by decide
theorem dfc_2000_leap : isLeap 2000 = true := by decide
theorem dfc_2024_mar1 : daysFromCivil 2024 3 1 = 19783 := by decide

theorem daysInMonth_examples :
    daysInMonth 2024 2 = 29 ∧ daysInMonth 2023 2 = 28 ∧
    daysInMonth 2000 2 = 29 ∧ daysInMonth 1900 2 = 28 ∧
    daysInMonth 2023 4 = 30 ∧ daysInMonth 2023 1 = 31 := by decide

/-- Seconds-of-day decomposition of `time_from_unix_seconds` (`time.x:258`). -/
def secOfDay (s : Int) : Int := floorMod s 86400
def hourOf (s : Int) : Int := secOfDay s / 3600
def minuteOf (s : Int) : Int := secOfDay s % 3600 / 60
def secondOf (s : Int) : Int := secOfDay s % 60

theorem time_fields_bounds (s : Int) :
    0 ≤ hourOf s ∧ hourOf s < 24 ∧ 0 ≤ minuteOf s ∧ minuteOf s < 60 ∧
    0 ≤ secondOf s ∧ secondOf s < 60 := by
  unfold hourOf minuteOf secondOf secOfDay
  rw [floorMod_eq_emod s (by decide : (0 : Int) < 86400)]
  have h0 : 0 ≤ s % 86400 := Int.emod_nonneg s (by decide)
  have h1 : s % 86400 < 86400 := Int.emod_lt_of_pos s (by decide)
  omega

theorem time_fields_reconstruct (s : Int) :
    hourOf s * 3600 + minuteOf s * 60 + secondOf s = secOfDay s := by
  unfold hourOf minuteOf secondOf secOfDay
  rw [floorMod_eq_emod s (by decide : (0 : Int) < 86400)]
  have h0 : 0 ≤ s % 86400 := Int.emod_nonneg s (by decide)
  have h1 : s % 86400 < 86400 := Int.emod_lt_of_pos s (by decide)
  omega

/-- Gregorian weekday (`time_weekday`): days from epoch modulo 7, 0 = Sunday? Source uses 1970-01-01 = Thursday. -/
def weekday (days : Int) : Int := floorMod (days + 4) 7

theorem weekday_bounds (days : Int) : 0 ≤ weekday days ∧ weekday days < 7 := by
  unfold weekday
  have h0 := floorMod_nonneg (days + 4) (by decide : (0 : Int) < 7)
  have h1 := floorMod_lt (days + 4) (by decide : (0 : Int) < 7)
  omega

theorem weekday_epoch : weekday 0 = 4 := by decide
theorem weekday_period (days : Int) : weekday (days + 7) = weekday days := by
  unfold weekday
  rw [floorMod_eq_emod _ (by decide : (0 : Int) < 7), floorMod_eq_emod _ (by decide : (0 : Int) < 7)]
  have : days + 7 + 4 = (days + 4) + 1 * 7 := by omega
  rw [this, Int.add_mul_emod_self_right]

/-- Inverse civil-date algorithm of `time_civil_from_days` (`time.x:253`). -/
def civilFromDays (days : Int) : Int × Int × Int :=
  let z := days + 719468
  let era := floorDiv z 146097
  let doe := z - era * 146097
  let yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y := yoe + era * 400
  let doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp := (5 * doy + 2) / 153
  let day := doy - (153 * mp + 2) / 5 + 1
  let month := if mp < 10 then mp + 3 else mp - 9
  if month ≤ 2 then (y + 1, month, day) else (y, month, day)

theorem civilFromDays_epoch : civilFromDays 0 = (1970, 1, 1) := by decide
theorem civilFromDays_examples :
    civilFromDays 1 = (1970, 1, 2) ∧ civilFromDays 11016 = (2000, 2, 29) ∧
    civilFromDays 19783 = (2024, 3, 1) ∧ civilFromDays (-1) = (1969, 12, 31) := by decide

theorem civilFromDays_roundtrip_examples :
    daysFromCivil (civilFromDays 0).1 (civilFromDays 0).2.1 (civilFromDays 0).2.2 = 0 ∧
    daysFromCivil (civilFromDays 19783).1 (civilFromDays 19783).2.1 (civilFromDays 19783).2.2 = 19783 := by decide

end TimeEpoch2



namespace NetIp2
open NetIp

/-- `netip_hex_digit` (`netip.x:47`) as an Option. -/
def hexDigit (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else none

theorem hexDigit_range (c v : Nat) (h : hexDigit c = some v) : v < 16 := by
  unfold hexDigit at h
  split at h
  · simp only [Option.some.injEq] at h; omega
  · split at h
    · simp only [Option.some.injEq] at h; omega
    · split at h
      · simp only [Option.some.injEq] at h; omega
      · cases h

theorem hexDigit_examples :
    hexDigit 48 = some 0 ∧ hexDigit 57 = some 9 ∧ hexDigit 97 = some 10 ∧
    hexDigit 102 = some 15 ∧ hexDigit 65 = some 10 ∧ hexDigit 70 = some 15 ∧
    hexDigit 47 = none ∧ hexDigit 71 = none ∧ hexDigit 103 = none := by decide

def stepHex (acc : Option Nat) (c : Nat) : Option Nat :=
  match acc, hexDigit c with
  | some v, some d => some (v * 16 + d)
  | _, _ => none

/-- Hex group parse (`netip_parse_v6_side` per token): 1..4 hex digits. -/
def parseHexGroup (cs : List Nat) : Option Nat :=
  if cs.isEmpty then none
  else if cs.length ≤ 4 then cs.foldl stepHex (some 0)
  else none

theorem parseHexGroup_examples :
    parseHexGroup [102, 102, 102, 102] = some 65535 ∧
    parseHexGroup [70, 70, 70, 70] = some 65535 ∧
    parseHexGroup [49, 50, 51, 52] = some 4660 ∧
    parseHexGroup [49, 50, 51, 52, 53] = none ∧
    parseHexGroup [] = none ∧ parseHexGroup [103] = none := by decide

/-- Fold bound: a 4-digit hex fold is always `< 16^4 = 65536`. -/
theorem foldHex_le (cs : List Nat) (k : Nat) :
    ∀ (acc : Option Nat) (n : Nat),
      (∀ v, acc = some v → v < 16 ^ n) →
      cs.length + n ≤ k →
      ∀ v, cs.foldl stepHex acc = some v → v < 16 ^ k := by
  induction cs with
  | nil =>
      intro acc n hk hlen v hv
      have h := hk v hv
      have : 16 ^ n ≤ 16 ^ k := Nat.pow_le_pow_right (by decide) (by omega)
      omega
  | cons c cs ih =>
      intro acc n hk hlen v hv
      rw [List.foldl_cons] at hv
      apply ih (stepHex acc c) (n + 1)
      · intro w hw
        cases acc with
        | none => simp [stepHex] at hw
        | some a =>
            cases hc : hexDigit c with
            | none => simp [stepHex, hc] at hw
            | some d =>
                simp [stepHex, hc] at hw
                have h1 := hk a rfl
                have h2 := hexDigit_range c d hc
                rw [← hw]
                calc a * 16 + d ≤ (16 ^ n - 1) * 16 + 15 := by
                      have : a * 16 ≤ (16 ^ n - 1) * 16 := Nat.mul_le_mul_right 16 (by omega)
                      omega
                  _ < 16 ^ (n + 1) := by
                      rw [Nat.pow_succ]
                      have hpos : 1 ≤ 16 ^ n := Nat.pow_pos (by decide)
                      have hmul : (16 ^ n - 1) * 16 = 16 ^ n * 16 - 16 := by
                        rw [Nat.sub_mul, Nat.one_mul, Nat.mul_comm (16 ^ n) 16]
                      rw [hmul]
                      have h16 : 16 ≤ 16 ^ n * 16 := by
                        have := Nat.mul_le_mul_right 16 hpos
                        simpa using this
                      omega
      · simp at hlen; omega
      · exact hv

theorem parseHexGroup_lt (cs : List Nat) (v : Nat)
    (h : parseHexGroup cs = some v) : v < 65536 := by
  unfold parseHexGroup at h
  by_cases he : cs.isEmpty
  · simp [he] at h
  rw [if_neg he] at h
  by_cases h4 : cs.length ≤ 4
  · rw [if_pos h4] at h
    have hb := foldHex_le cs 4 (some 0) 0 (by intro w hw; simp at hw; omega) (by omega) v h
    simpa using hb
  · rw [if_neg h4] at h; cases h

/-- 16-bit group → two big-endian bytes (`netip_groups_to_bytes`). -/
def groupsToBytes : List Nat → List Nat
  | [] => []
  | v :: vs => (v / 256 % 256) :: (v % 256) :: groupsToBytes vs

theorem groupsToBytes_length (gs : List Nat) :
    (groupsToBytes gs).length = 2 * gs.length := by
  induction gs with
  | nil => rfl
  | cons v vs ih =>
      simp only [groupsToBytes, List.length_cons, ih]
      omega

theorem groupsToBytes_bytes (gs : List Nat) (h : ∀ g ∈ gs, g < 65536) :
    ∀ b ∈ groupsToBytes gs, b < 256 := by
  induction gs with
  | nil => intro b hb; simp [groupsToBytes] at hb
  | cons v vs ih =>
      have hvs : ∀ g ∈ vs, g < 65536 := fun g hg => h g (by simp [hg])
      intro b hb
      simp only [groupsToBytes, List.mem_cons] at hb
      rcases hb with rfl | rfl | hb
      · exact Nat.mod_lt _ (by decide)
      · exact Nat.mod_lt _ (by decide)
      · exact ih hvs b hb

theorem groupsToBytes_eight (gs : List Nat) (hlen : gs.length = 8) :
    (groupsToBytes gs).length = 16 := by
  rw [groupsToBytes_length, hlen]

/-- Big-endian two-byte combination inverts `groupsToBytes` for a group. -/
theorem groupBytes_recombine (v : Nat) (hv : v < 65536) :
    (v / 256 % 256) * 256 + v % 256 = v := by
  have := Nat.div_add_mod v 256
  have hq : v / 256 < 256 := by rw [Nat.div_lt_iff_lt_mul (by decide)]; omega
  have hm : v / 256 % 256 = v / 256 := Nat.mod_eq_of_lt hq
  rw [hm]
  omega

/-- IPv6 left/right `::` split invariant: left.length + right.length ≤ 8 fills
    the middle with zero groups (`netip_parse_v6_body` `::` branch). -/
def v6Expand (left right : List Nat) : List Nat :=
  left ++ List.replicate (8 - left.length - right.length) 0 ++ right

theorem v6Expand_length (left right : List Nat)
    (h : left.length + right.length ≤ 8) :
    (v6Expand left right).length = 8 := by
  unfold v6Expand
  simp only [List.length_append, List.length_replicate]
  omega

theorem v6Expand_prefix (left right : List Nat) :
    (v6Expand left right).take left.length = left := by
  unfold v6Expand
  rw [List.append_assoc, List.take_left]

theorem v6Expand_right_take (left right : List Nat) (h : left.length + right.length ≤ 8) :
    (v6Expand left right).take (8 - right.length) =
      left ++ List.replicate (8 - left.length - right.length) 0 := by
  unfold v6Expand
  have h' : left ++ List.replicate (8 - left.length - right.length) 0 ++ right
      = left ++ (List.replicate (8 - left.length - right.length) 0 ++ right) := by
    rw [List.append_assoc]
  rw [h', List.take_append]
  have hzeros : (8 - right.length) - left.length = 8 - left.length - right.length := by omega
  rw [hzeros]
  have hlen : left.length ≤ 8 - right.length := by omega
  rw [List.take_of_length_le hlen]
  have htake2 : (List.replicate (8 - left.length - right.length) 0 ++ right).take
      (8 - left.length - right.length) = List.replicate (8 - left.length - right.length) 0 := by
    have hlen2 : (List.replicate (8 - left.length - right.length) 0).length =
        8 - left.length - right.length := List.length_replicate
    have htake : ∀ (a : List Nat), a.length = 8 - left.length - right.length →
        (a ++ right).take (8 - left.length - right.length) = a := by
      intro a ha
      rw [← ha, List.take_left]
    exact htake _ hlen2
  rw [htake2]

/-- `netip` prefix mask helper: masking a byte at a given number of kept bits. -/
def maskByte (kept : Nat) (b : Nat) : Nat :=
  if b = 0 then 0
  else if kept ≥ 8 then b
  else if kept = 0 then 0
  else (b / 2 ^ (8 - kept)) * 2 ^ (8 - kept)

theorem maskByte_lt (kept b : Nat) (hb : b < 256) : maskByte kept b < 256 := by
  unfold maskByte
  split
  · decide
  · split
    · exact hb
    · split
      · decide
      · have hle : b / 2 ^ (8 - kept) * 2 ^ (8 - kept) ≤ b := Nat.div_mul_le_self _ _
        omega

theorem maskByte_idem (kept b : Nat) (hb : b < 256) :
    maskByte kept (maskByte kept b) = maskByte kept b := by
  unfold maskByte
  by_cases hb0 : b = 0
  · subst hb0; rfl
  by_cases hk8 : kept ≥ 8
  · simp [hb0, hk8]
  by_cases hk0 : kept = 0
  · simp [hb0, hk8, hk0]
  simp only [hb0, hk8, hk0, ite_false]
  have hppos : 0 < 2 ^ (8 - kept) := Nat.pow_pos (by decide)
  have hdiv : b / 2 ^ (8 - kept) * 2 ^ (8 - kept) / 2 ^ (8 - kept) = b / 2 ^ (8 - kept) :=
    Nat.mul_div_cancel _ hppos
  by_cases hz : b / 2 ^ (8 - kept) = 0
  · have hz2 : b / 2 ^ (8 - kept) * 2 ^ (8 - kept) = 0 := by rw [hz, Nat.zero_mul]
    simp only [hz2, ite_true]
  · have hm : b / 2 ^ (8 - kept) * 2 ^ (8 - kept) ≠ 0 := by
      intro h
      apply hz
      have := congrArg (fun x => x / 2 ^ (8 - kept)) h
      simp only [Nat.zero_div] at this
      rw [Nat.mul_div_cancel _ hppos] at this
      exact this
    simp only [hm, ite_false]
    rw [hdiv]

/-- Byte-wise next address with carry (`netip_addr_next`), within an `n`-byte
    address. Returns `none` on overflow of all bytes. -/
def incBytes : List Nat → Option (List Nat)
  | [] => none
  | x :: xs =>
      if x < 255 then some ((x + 1) :: xs)
      else
        match incBytes xs with
        | some rest => some (0 :: rest)
        | none => none

theorem incBytes_length (bs out : List Nat) (h : incBytes bs = some out) :
    out.length = bs.length := by
  induction bs generalizing out with
  | nil => simp [incBytes] at h
  | cons x xs ih =>
      unfold incBytes at h
      by_cases hx : x < 255
      · simp only [hx, ite_true, Option.some.injEq] at h
        subst h; simp
      · simp only [hx, ite_false] at h
        cases hrec : incBytes xs with
        | none => simp [hrec] at h
        | some rest =>
            simp only [hrec, Option.some.injEq] at h
            subst h
            have := ih rest hrec
            simp only [List.length_cons, this]

theorem incBytes_bytes (bs out : List Nat) (h : incBytes bs = some out)
    (hb : ∀ b ∈ bs, b < 256) : ∀ b ∈ out, b < 256 := by
  induction bs generalizing out with
  | nil => simp [incBytes] at h
  | cons x xs ih =>
      unfold incBytes at h
      by_cases hx : x < 255
      · simp only [hx, ite_true, Option.some.injEq] at h
        subst h
        intro b hmem
        simp only [List.mem_cons] at hmem
        rcases hmem with rfl | hmem
        · omega
        · exact hb b (by simp [hmem])
      · simp only [hx, ite_false] at h
        cases hrec : incBytes xs with
        | none => simp [hrec] at h
        | some rest =>
            simp only [hrec, Option.some.injEq] at h
            subst h
            intro b hmem
            simp only [List.mem_cons] at hmem
            rcases hmem with rfl | hmem
            · decide
            · exact ih rest hrec (fun b' hb' => hb b' (by simp [hb'])) b hmem

/-- A byte list whose elements are all 255 overflows (`incBytes = none`). -/
theorem incBytes_all_ff_none (bs : List Nat) (h : ∀ b ∈ bs, b = 255) :
    incBytes bs = none := by
  induction bs with
  | nil => rfl
  | cons x xs ih =>
      have hx : x = 255 := h x (by simp)
      have hxs : ∀ b ∈ xs, b = 255 := fun b hb => h b (by simp [hb])
      unfold incBytes
      rw [if_neg (by omega : ¬ x < 255), ih hxs]

/-- `incLast`: increment the last non-255 byte scanning from the end. -/
def incLast (bs : List Nat) : Option (List Nat) := incBytes bs.reverse |>.map List.reverse

theorem incLast_length (bs out : List Nat) (h : incLast bs = some out) :
    out.length = bs.length := by
  unfold incLast at h
  cases hrec : incBytes bs.reverse with
  | none => simp [hrec] at h
  | some r =>
      simp only [hrec, Option.map_some, Option.some.injEq] at h
      subst h
      rw [List.length_reverse, incBytes_length _ _ hrec, List.length_reverse]

/-- Overflow of `incLast` iff every byte is 255. -/
theorem incLast_all_ff_none (bs : List Nat) (h : ∀ b ∈ bs, b = 255) :
    incLast bs = none := by
  unfold incLast
  have hrev : ∀ b ∈ bs.reverse, b = 255 := fun b hb => h b (by simpa using hb)
  rw [incBytes_all_ff_none bs.reverse hrev]
  rfl

end NetIp2


namespace NetUrl2
open NetUrl

/-- Port text parser (`neturl_parse_port_text`, `neturl.x:573`): empty -> 0,
    decimal digits only, accumulated value must stay `≤ 65535`. -/
def parsePortGo : Str → Option Nat → Option Nat
  | [], acc => acc
  | c :: cs, acc =>
      match acc with
      | some v =>
          if 48 ≤ c ∧ c ≤ 57 then
            let v' := v * 10 + (c - 48)
            if v' ≤ 65535 then parsePortGo cs (some v') else none
          else none
      | none => none

def portText (text : Str) : Option Nat :=
  if text.isEmpty then some 0 else parsePortGo text (some 0)

theorem portText_examples :
    portText [] = some 0 ∧ portText [56, 48] = some 80 ∧
    portText [52, 52, 51] = some 443 ∧
    portText [54, 53, 53, 51, 53] = some 65535 ∧
    portText [54, 53, 53, 51, 54] = none ∧
    portText [56, 48, 97] = none ∧
    portText [48, 48, 48, 48, 48, 48] = some 0 := by decide

theorem parsePortGo_lt (cs : Str) (acc : Option Nat) (a : Nat)
    (ha : acc = some a) (ha6 : a ≤ 65535) :
    ∀ v, parsePortGo cs acc = some v → v ≤ 65535 := by
  induction cs generalizing acc a with
  | nil =>
      intro v hv
      simp only [parsePortGo] at hv
      rw [ha] at hv
      simp only [Option.some.injEq] at hv
      omega
  | cons c cs ih =>
      intro v hv
      unfold parsePortGo at hv
      rw [ha] at hv
      simp only at hv
      by_cases hdig : 48 ≤ c ∧ c ≤ 57
      · rw [ite_eq_left hdig] at hv
        by_cases hfit : a * 10 + (c - 48) ≤ 65535
        · rw [ite_eq_left hfit] at hv
          exact ih (some (a * 10 + (c - 48))) (a * 10 + (c - 48)) rfl hfit v hv
        · rw [ite_eq_right hfit] at hv; cases hv
      · rw [ite_eq_right hdig] at hv; cases hv

theorem portText_lt (text : Str) (v : Nat)
    (h : portText text = some v) : v ≤ 65535 := by
  unfold portText at h
  by_cases he : text.isEmpty
  · rw [ite_eq_left he] at h
    simp only [Option.some.injEq] at h
    omega
  · rw [ite_eq_right he] at h
    exact parsePortGo_lt text (some 0) 0 rfl (by decide) v h

theorem portText_digit_some (text : Str) (v : Nat) (h : portText text = some v) :
    ∀ c ∈ text, 48 ≤ c ∧ c ≤ 57 := by
  unfold portText at h
  by_cases he : text.isEmpty
  · rw [ite_eq_left he] at h
    simp only [Option.some.injEq] at h
    have hnil : text = [] := List.isEmpty_iff.mp he
    subst hnil
    intro c hc; simp at hc
  · rw [ite_eq_right he] at h
    have hgen : ∀ (cs : Str) (acc : Option Nat) (a : Nat),
        acc = some a → ∀ w, parsePortGo cs acc = some w →
        ∀ b ∈ cs, 48 ≤ b ∧ b ≤ 57 := by
      intro cs
      induction cs with
      | nil => intro acc a _ w hw b hb; simp at hb
      | cons c cs ih =>
          intro acc a ha w hw b hb
          unfold parsePortGo at hw
          rw [ha] at hw
          simp only at hw
          by_cases hdig : 48 ≤ c ∧ c ≤ 57
          · rw [ite_eq_left hdig] at hw
            by_cases hfit : a * 10 + (c - 48) ≤ 65535
            · rw [ite_eq_left hfit] at hw
              rw [List.mem_cons] at hb
              rcases hb with rfl | hb
              · exact hdig
              · exact ih (some (a * 10 + (c - 48))) (a * 10 + (c - 48)) rfl w hw b hb
            · rw [ite_eq_right hfit] at hw; cases hw
          · rw [ite_eq_right hdig] at hw; cases hw
    exact hgen text (some 0) 0 rfl v h

/-- `neturl_valid_optional_port_text` (`neturl.x:593`). -/
def validOptionalPortText : Str → Bool
  | [] => true
  | 58 :: rest => rest.all (fun c => decide (48 ≤ c ∧ c ≤ 57))
  | _ => false

theorem validOptionalPortText_colon (rest : Str) :
    validOptionalPortText (58 :: rest) =
      rest.all (fun c => decide (48 ≤ c ∧ c ≤ 57)) := rfl

theorem validOptionalPortText_ne (c : Nat) (cs : Str) (hc : c ≠ 58) :
    validOptionalPortText (c :: cs) = false := by
  unfold validOptionalPortText
  split
  · rename_i h; simp at h
  · rename_i rest heq
    have hc58 : c = 58 := by injection heq
    exact absurd hc58 hc
  · rfl

theorem validOptionalPortText_examples :
    validOptionalPortText [] = true ∧
    validOptionalPortText [58] = true ∧
    validOptionalPortText [58, 56, 48] = true ∧
    validOptionalPortText [56, 48] = false ∧
    validOptionalPortText [58, 56, 97] = false := by decide

/-- `neturl_validate_escapes` core (`neturl.x:207`). -/
def validateEscapes : Str → Bool
  | [] => true
  | c :: cs =>
      if c = 37 then
        match cs with
        | h :: l :: rest =>
            if isHexDigit h && isHexDigit l then validateEscapes rest else false
        | _ => false
      else if c < 32 ∨ c = 127 then false
      else validateEscapes cs

theorem validateEscapes_cons_ctrl (c : Nat) (cs : Str) (hc : c < 32 ∨ c = 127)
    (hne : c ≠ 37) : validateEscapes (c :: cs) = false := by
  unfold validateEscapes
  rw [ite_eq_right hne]
  have hbad : (c < 32 ∨ c = 127) = true := by simp [hc]
  simp [hbad]

theorem validateEscapes_examples :
    validateEscapes [97, 98] = true ∧
    validateEscapes [37, 52, 49] = true ∧
    validateEscapes [37] = false ∧
    validateEscapes [37, 52] = false ∧
    validateEscapes [37, 52, 71] = false ∧
    validateEscapes [97, 0] = false ∧
    validateEscapes [127] = false := by decide

/-- Appending two percent-free strings preserves escape validation. -/
theorem validateEscapes_append_pct_free (a b : Str)
    (ha : validateEscapes a = true)
    (hnpct : ∀ c ∈ a, c ≠ 37)
    (hb : validateEscapes b = true) :
    validateEscapes (a ++ b) = true := by
  induction a with
  | nil => exact hb
  | cons c cs ih =>
      have hc : c ≠ 37 := hnpct c (by simp)
      by_cases hbad : c < 32 ∨ c = 127
      · have : validateEscapes (c :: cs) = false := by
          unfold validateEscapes
          rw [ite_eq_right hc, ite_eq_left hbad]
        rw [this] at ha; exact absurd ha (by simp)
      · have hcs' : validateEscapes cs = true := by
          unfold validateEscapes at ha
          rw [ite_eq_right hc, ite_eq_right hbad] at ha
          exact ha
        rw [List.cons_append]
        unfold validateEscapes
        rw [ite_eq_right hc, ite_eq_right hbad]
        exact ih hcs' (fun x hx => hnpct x (by simp [hx]))

end NetUrl2

namespace Mime2
open Mime

/-- `mime_linear_ws_only` (`mime.x:506`): blank/HTAB/CR/LF only. -/
def linearWsOnly : Str → Bool
  | [] => true
  | c :: cs => (c = 32 || c = 9 || c = 10 || c = 13) && linearWsOnly cs

theorem wsOr_iff (c : Nat) :
    (c = 32 || c = 9 || c = 10 || c = 13) = true ↔
      c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13 := by
  simp only [Bool.or_eq_true, decide_eq_true_eq, or_assoc]

theorem linearWsOnly_true_iff (s : Str) :
    linearWsOnly s = true ↔ ∀ c ∈ s, c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13 := by
  induction s with
  | nil => simp [linearWsOnly]
  | cons c cs ih =>
      rw [show linearWsOnly (c :: cs) =
        ((c = 32 || c = 9 || c = 10 || c = 13) && linearWsOnly cs) from rfl]
      rw [Bool.and_eq_true, wsOr_iff, ih]
      constructor
      · rintro ⟨hc, hcs⟩ x hx
        rcases List.mem_cons.mp hx with rfl | hx'
        · exact hc
        · exact hcs x hx'
      · intro h
        exact ⟨h c (List.mem_cons_self ..), fun x hx => h x (by simp [hx])⟩

theorem linearWsOnly_examples :
    linearWsOnly [] = true ∧ linearWsOnly [32, 9, 10, 13] = true ∧
    linearWsOnly [32, 65] = false ∧ linearWsOnly [11] = false := by decide

/-- `mime_hex_digit_value` (`mime.x:684`). -/
def mimeHexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else none

theorem mimeHexVal_lt16 (c v : Nat) (h : mimeHexVal c = some v) : v < 16 := by
  unfold mimeHexVal at h
  split at h
  · simp only [Option.some.injEq] at h; omega
  · split at h
    · simp only [Option.some.injEq] at h; omega
    · split at h
      · simp only [Option.some.injEq] at h; omega
      · cases h

/-- `mime_q_decode_bytes` (`mime.x:516`). -/
def qDecodeAux : Str → Option (List Nat)
  | [] => some []
  | c :: cs =>
      if c = 95 then
        match qDecodeAux cs with
        | some rest => some (32 :: rest)
        | none => none
      else if c = 61 then
        match cs with
        | h :: l :: rest =>
            match mimeHexVal h, mimeHexVal l with
            | some hi, some lo =>
                match qDecodeAux rest with
                | some r => some ((hi * 16 + lo) :: r)
                | none => none
            | _, _ => none
        | _ => none
      else if (32 ≤ c ∧ c ≤ 126) ∨ c = 9 ∨ c = 10 ∨ c = 13 then
        match qDecodeAux cs with
        | some rest => some (c :: rest)
        | none => none
      else none

def qDecode (s : Str) : Option (List Nat) := qDecodeAux s

theorem qDecode_examples :
    qDecode [97, 95, 98] = some [97, 32, 98] ∧
    qDecode [61, 52, 49] = some [65] ∧
    qDecode [61, 54, 49] = some [97] ∧
    qDecode [97, 61] = none ∧
    qDecode [61, 52] = none ∧
    qDecode [61, 71, 48] = none ∧
    qDecode [11] = none := by decide

theorem qDecodeAux_bytes_gen (n : Nat) :
    ∀ (s : Str), s.length ≤ n → ∀ (o : List Nat), qDecodeAux s = some o →
      ∀ b ∈ o, b < 256 := by
  induction n with
  | zero =>
      intro s hs o ho b hb
      cases s with
      | nil =>
          simp only [qDecodeAux, Option.some.injEq] at ho
          subst ho
          simp at hb
      | cons c cs => simp at hs
  | succ n ih =>
      intro s hs o ho b hb
      cases s with
      | nil =>
          simp only [qDecodeAux, Option.some.injEq] at ho
          subst ho
          simp at hb
      | cons c cs =>
          have hcs : cs.length ≤ n := by simp at hs; omega
          unfold qDecodeAux at ho
          by_cases h95 : c = 95
          · rw [ite_eq_left h95] at ho
            cases hrec : qDecodeAux cs with
            | none => rw [hrec] at ho; cases ho
            | some rest =>
                rw [hrec] at ho
                simp only [Option.some.injEq] at ho
                subst ho
                rw [List.mem_cons] at hb
                rcases hb with rfl | hb
                · decide
                · exact ih cs hcs rest hrec b hb
          · rw [ite_eq_right h95] at ho
            by_cases h61 : c = 61
            · rw [ite_eq_left h61] at ho
              match cs with
              | [] => simp at ho
              | [x] => simp at ho
              | x :: y :: rest =>
                  have hrest : rest.length ≤ n := by simp at hcs; omega
                  simp only at ho
                  cases hx : mimeHexVal x with
                  | none => rw [hx] at ho; simp at ho
                  | some hvx =>
                      cases hy : mimeHexVal y with
                      | none => rw [hx, hy] at ho; simp at ho
                      | some hvy =>
                          rw [hx, hy] at ho
                          simp only at ho
                          cases hrec : qDecodeAux rest with
                          | none => rw [hrec] at ho; cases ho
                          | some r =>
                              rw [hrec] at ho
                              simp only [Option.some.injEq] at ho
                              subst ho
                              rw [List.mem_cons] at hb
                              rcases hb with rfl | hb
                              · have h1 : hvx < 16 := mimeHexVal_lt16 x hvx (by assumption)
                                have h2 : hvy < 16 := mimeHexVal_lt16 y hvy (by assumption)
                                have : hvx * 16 + hvy < 256 := by omega
                                exact this
                              · exact ih rest hrest r hrec b hb
            · rw [ite_eq_right h61] at ho
              by_cases hpr : (32 ≤ c ∧ c ≤ 126) ∨ c = 9 ∨ c = 10 ∨ c = 13
              · rw [ite_eq_left hpr] at ho
                cases hrec : qDecodeAux cs with
                | none => rw [hrec] at ho; cases ho
                | some rest =>
                    rw [hrec] at ho
                    simp only [Option.some.injEq] at ho
                    subst ho
                    rw [List.mem_cons] at hb
                    rcases hb with rfl | hb
                    · rcases hpr with hpr | hpr | hpr | hpr <;> omega
                    · exact ih cs hcs rest hrec b hb
              · rw [ite_eq_right hpr] at ho; cases ho

theorem qDecodeAux_bytes (s : Str) (o : List Nat) (h : qDecodeAux s = some o) :
    ∀ b ∈ o, b < 256 :=
  qDecodeAux_bytes_gen s.length s (Nat.le_refl _) o h

theorem qDecode_bytes (s : Str) (out : List Nat) (h : qDecode s = some out) :
    ∀ b ∈ out, b < 256 := qDecodeAux_bytes s out h

/-- ASCII case helpers used by `mime_lower`. -/
def asciiLowerNat (c : Nat) : Nat := if 65 ≤ c ∧ c ≤ 90 then c + 32 else c
def asciiUpperNat (c : Nat) : Nat := if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

theorem asciiLowerNat_idempotent (c : Nat) :
    asciiLowerNat (asciiLowerNat c) = asciiLowerNat c := by
  unfold asciiLowerNat
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have hval : (if 65 ≤ c ∧ c ≤ 90 then c + 32 else c) = c + 32 := ite_eq_left h
    rw [hval]
    have h2 : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
    rw [ite_eq_right h2]
  · have hval : (if 65 ≤ c ∧ c ≤ 90 then c + 32 else c) = c := ite_eq_right h
    rw [hval]
    rw [ite_eq_right h]

theorem asciiLowerNat_lower (c : Nat) (h : 97 ≤ c ∧ c ≤ 122) : asciiLowerNat c = c := by
  unfold asciiLowerNat
  have h1 : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
  simp [h1]

theorem asciiUpperNat_upper (c : Nat) (h : 65 ≤ c ∧ c ≤ 90) : asciiUpperNat c = c := by
  unfold asciiUpperNat
  have h1 : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
  simp [h1]

theorem asciiLowerNat_upper (c : Nat) (h : 65 ≤ c ∧ c ≤ 90) : asciiLowerNat c = c + 32 := by
  unfold asciiLowerNat; simp [h]

theorem asciiUpperNat_lower (c : Nat) (h : 97 ≤ c ∧ c ≤ 122) : asciiUpperNat c = c - 32 := by
  unfold asciiUpperNat; simp [h]

end Mime2



namespace CommandLine2
open CommandLine

/-- `command_line_validate_specs` (`command_line.x:124`) duplicate-name/short
    checks: valid long names; nonempty short names valid; distinct long/short
    names across all specs. -/
def validateSpecs : List Spec → Bool
  | [] => true
  | sp :: rest =>
      validLongName sp.name &&
      (sp.short = [] || validShortName sp.short) &&
      rest.all (fun o => decide (o.name ≠ sp.name) && decide (sp.short = [] || o.short ≠ sp.short)) &&
      validateSpecs rest

theorem validateSpecs_cons_true (sp : Spec) (rest : List Spec)
    (h : validateSpecs (sp :: rest) = true) :
    validLongName sp.name = true ∧
    (sp.short = [] ∨ validShortName sp.short = true) ∧
    (∀ o ∈ rest, o.name ≠ sp.name ∧ (sp.short = [] ∨ o.short ≠ sp.short)) ∧
    validateSpecs rest = true := by
  unfold validateSpecs at h
  simp only [Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq, Bool.or_eq_true] at h
  exact ⟨h.1.1.1, h.1.1.2, h.1.2, h.2⟩

theorem validateSpecs_nil : validateSpecs [] = true := rfl

theorem validateSpecs_examples :
    validateSpecs [{ name := [118], short := [118], takesValue := false, repeatable := false, default := [] }] = true ∧
    validateSpecs [{ name := [118], short := [118], takesValue := false, repeatable := false, default := [] },
                   { name := [119], short := [118], takesValue := false, repeatable := false, default := [] }] = false ∧
    validateSpecs [{ name := [118], short := [], takesValue := false, repeatable := false, default := [] },
                   { name := [118], short := [], takesValue := false, repeatable := false, default := [] }] = false := by decide

/-- Split an argument body at the first `=` (`command_line_parse_long`). -/
def splitInline : Str → Str × Str × Bool
  | [] => ([], [], false)
  | c :: cs =>
      if c = 61 then ([], cs, true)
      else
        let r := splitInline cs
        (c :: r.1, r.2.1, r.2.2)

theorem splitInline_cons_ne (c : Nat) (cs : Str) (hc : c ≠ 61) :
    splitInline (c :: cs) = (c :: (splitInline cs).1, (splitInline cs).2.1, (splitInline cs).2.2) := by
  rw [show splitInline (c :: cs) = if c = 61 then ([], cs, true) else
        (c :: (splitInline cs).1, (splitInline cs).2.1, (splitInline cs).2.2) from rfl]
  rw [ite_eq_right hc]

theorem splitInline_cons_eq (cs : Str) :
    splitInline (61 :: cs) = ([], cs, true) := by rfl

theorem splitInline_concat (body : Str) :
    ∀ a b, splitInline body = (a, b, true) → body = a ++ 61 :: b := by
  induction body with
  | nil => intro a b h; simp [splitInline] at h
  | cons c cs ih =>
      intro a b h
      by_cases hc : c = 61
      · subst hc
        rw [splitInline_cons_eq cs] at h
        simp only [Prod.mk.injEq] at h
        obtain ⟨ha, hb, _⟩ := h
        subst ha; subst hb
        rfl
      · rw [splitInline_cons_ne c cs hc] at h
        simp only [Prod.mk.injEq] at h
        obtain ⟨ha, ⟨hb, ht⟩⟩ := h
        subst ha; subst hb
        have hpair : splitInline cs = ((splitInline cs).fst, (splitInline cs).snd.fst, true) :=
          Prod.ext rfl (Prod.ext rfl ht)
        have hcs : cs = (splitInline cs).fst ++ 61 :: (splitInline cs).snd.fst :=
          ih _ _ hpair
        exact congrArg (List.cons c) hcs

theorem splitInline_none_has_no_eq (body : Str) :
    (splitInline body).2.2 = false → ∀ c ∈ body, c ≠ 61 := by
  induction body with
  | nil => intro _ c hc; simp at hc
  | cons c cs ih =>
      unfold splitInline
      by_cases hc : c = 61
      · simp [hc]
      · simp only [hc, ite_false]
        intro hf x hx
        rw [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact hc
        · exact ih hf x hx

theorem splitInline_examples :
    splitInline [110, 97, 109, 101, 61, 118, 97, 108] = ([110, 97, 109, 101], [118, 97, 108], true) ∧
    splitInline [110, 97, 109, 101] = ([110, 97, 109, 101], [], false) ∧
    splitInline [61, 97] = ([], [97], true) := by decide

/-- Long option shape: more than 2 chars starting with `--`. -/
def isLongArg (arg : Str) : Bool :=
  decide (2 < arg.length) && arg.take 2 == [45, 45]

/-- Short option shape: at least 2 chars, leading `-`, not the `--` terminator. -/
def isShortArg (arg : Str) : Bool :=
  decide (2 ≤ arg.length) && arg.head? == some 45 && arg != [45, 45]

theorem isLongArg_examples :
    isLongArg [45, 45, 118] = true ∧ isLongArg [45, 45] = false ∧
    isLongArg [45, 118] = false ∧ isLongArg [118] = false := by decide

theorem isShortArg_examples :
    isShortArg [45, 118] = true ∧ isShortArg [45, 45] = false ∧
    isShortArg [45] = false ∧ isShortArg [118, 120] = false := by decide

/-- Short option body must be exactly one character. -/
def shortBodyOk (body : Str) : Bool := decide (body.length = 1)

theorem shortBodyOk_iff (body : Str) : shortBodyOk body = true ↔ body.length = 1 := by
  simp [shortBodyOk]

/-- First option record with the given name (`command_line_find_option_index`). -/
def findOption? (name : Str) (opts : List Opt) : Option Opt :=
  List.find? (fun o => decide (o.name = name)) opts

theorem findOption?_name (name : Str) (opts : List Opt) (o : Opt)
    (h : findOption? name opts = some o) : o.name = name := by
  unfold findOption? at h
  have hp := List.find?_some h
  simpa using hp

theorem findOption?_mem (name : Str) (opts : List Opt) (o : Opt)
    (h : findOption? name opts = some o) : o ∈ opts := by
  unfold findOption? at h
  exact List.mem_of_find?_eq_some h

theorem findOption?_none_iff (name : Str) (opts : List Opt) :
    findOption? name opts = none ↔ ∀ o ∈ opts, o.name ≠ name := by
  unfold findOption?
  rw [List.find?_eq_none]
  constructor
  · intro h o ho
    have := h o ho
    simpa using this
  · intro h o ho
    have := h o ho
    simpa using this

/-- `command_line_provided_count` from the existing model equals the number of
    option entries named `name` with `provided = true`. -/
theorem providedCount_eq_length_filter (name : Str) (opts : List Opt) :
    providedCount name opts =
      (opts.filter (fun o => decide (o.name = name) && o.provided)).length := rfl

/-- Parsing a `--` terminator: scanArgs returns no option bodies from rest. -/
theorem scanArgs_has_no_opts_after_terminator (rest : List Str)
    (r1 r2 : List Str) (h : scanArgs false ([45, 45] :: rest) = (r1, r2)) :
    r1 = [] ∧ r2 = rest := by
  have := scanArgs_terminator rest
  rw [this] at h
  injection h with h1 h2
  exact ⟨h1.symm, h2.symm⟩

end CommandLine2

