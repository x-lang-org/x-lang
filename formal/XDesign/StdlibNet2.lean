/-
  XDesign.Stdlib.Net2
  -------------------
  Second-round Lean models and machine-checked laws for pure algorithmic code
  in X's networking / HTTP / mail / system standard library:

  * `stdlib/ext/http/multipart.x`  (header lookup/parse, parameters, boundary
                                     search, dot/framing helpers)
  * `stdlib/ext/http/qprint.x`     (quoted-printable encode/decode roundtrip)
  * `stdlib/ext/http/cookiejar.x`  (domain/path matching, public suffix,
                                     defaults, longest-path ordering)
  * `stdlib/ext/http/nethttp.x`    (cookie quoting/parse helpers used next to
                                     cookiejar; scope noted in the ledger)
  * `stdlib/ext/http/textproto.x`  (MIME header lines/continuations, code lines,
                                     dot blocks, trimming)
  * `stdlib/ext/http/websocket.x`  (frame headers, masking, frame parse/encode,
                                     opcode and close payload handling)
  * `stdlib/ext/http/html.x`       (HTML escape/unescape and entity numbers)
  * `stdlib/ext/http/http.x`       (token/header validation, OWS trim, ASCII
                                     lower, canonical header key, port/host)
  * `stdlib/ext/http/mail.x`       (address validation/quoting, comments, dates)
  * `stdlib/platform/net/neturl.x` (validate escapes, char sets, dot-segment
                                     removal, merge/resolve, port/scheme)
  * `stdlib/platform/net/netdns.x` (reverse IPv4/IPv6 names)
  * `stdlib/ext/system/guuid.x`    (UUID parse/format/version-variant bits)
  * `stdlib/ext/system/gurlx.x`    (clean/resolve path, userinfo text)

  Conventions
  * Text/bytes are modelled as `List Nat` of character codes (ASCII; e.g.
    '/' = 47, '.' = 46).  Only bytes `< 256` are in the byte domain.
  * `Option` models `Result.ok`/`Result.error` where the error payload is
    irrelevant to the proven contract.
  * Loops are expressed as structural recursion with the same control flow
    and constants as the source.  Deliberate restrictions and unmodelled
    pieces are recorded in `formal/ProofLedgerNet2.md`.
  * All theorems are proved in Lean core: no Mathlib, no `sorry`, no custom
    axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.Net2

abbrev Str := List Nat

-- ===========================================================================
-- 0. Shared character / string helpers
-- ===========================================================================

/-- ASCII whitespace used by the source's `strings.trim` model:
    space, tab, CR, LF. -/
def isWS (c : Nat) : Bool := c == 32 || c == 9 || c == 13 || c == 10

/-- Drop leading whitespace. -/
def trimL : Str → Str
  | [] => []
  | c :: cs => if isWS c then trimL cs else c :: cs

/-- Drop trailing whitespace (by reversing twice). -/
def trimR (s : Str) : Str := (trimL s.reverse).reverse

/-- Trim both ends. -/
def trim (s : Str) : Str := trimR (trimL s)

/-- `s` is empty or begins with a non-whitespace character. -/
def HeadOK (s : Str) : Prop :=
  s = [] ∨ ∃ c cs, s = c :: cs ∧ isWS c = false

/-- `s` is empty or ends with a non-whitespace character. -/
def TailOK (s : Str) : Prop :=
  s = [] ∨ ∃ a c, s = a ++ [c] ∧ isWS c = false

theorem trimL_headOK (s : Str) : HeadOK (trimL s) := by
  induction s with
  | nil => left; rfl
  | cons c cs ih =>
      unfold trimL
      by_cases h : isWS c = true
      · simp only [h, ↓reduceIte]; exact ih
      · have hf : isWS c = false := by cases hh : isWS c <;> simp_all
        simp only [hf, Bool.false_eq_true, ↓reduceIte]
        exact Or.inr ⟨c, cs, rfl, hf⟩

theorem headOK_reverse_iff (s : Str) : HeadOK s.reverse ↔ TailOK s := by
  unfold HeadOK TailOK
  constructor
  · rintro (h | ⟨c, cs, heq, hc⟩)
    · left
      have := congrArg List.reverse h
      simpa using this
    · right
      refine ⟨cs.reverse, c, ?_, hc⟩
      have := congrArg List.reverse heq
      simpa using this
  · rintro (h | ⟨a, c, heq, hc⟩)
    · left
      have := congrArg List.reverse h
      simpa using this
    · right
      refine ⟨c, a.reverse, ?_, hc⟩
      have := congrArg List.reverse heq
      simp only [List.reverse_append, List.reverse_singleton, List.singleton_append] at this
      exact this

theorem tailOK_reverse_iff (s : Str) : TailOK s.reverse ↔ HeadOK s := by
  have h := headOK_reverse_iff s.reverse
  simpa using h.symm

theorem trimL_preserves_tailOK (s : Str) (h : TailOK s) : TailOK (trimL s) := by
  induction s with
  | nil => exact h
  | cons c cs ih =>
      rcases h with hnil | ⟨a, d, heq, hd⟩
      · simp at hnil
      · cases a with
        | nil =>
            simp only [List.nil_append] at heq
            injection heq with hcd hcs
            have hcf : isWS c = false := by rw [hcd]; exact hd
            unfold trimL
            simp only [hcf, Bool.false_eq_true, ↓reduceIte]
            refine Or.inr ⟨[], c, ?_, hcf⟩
            simp [hcs]
        | cons e a' =>
            have hcsEq : cs = a' ++ [d] := by
              have heq' : c :: cs = e :: (a' ++ [d]) := by simpa using heq
              injection heq' with _ hrest
            have hcs : TailOK cs := Or.inr ⟨a', d, hcsEq, hd⟩
            unfold trimL
            by_cases hw : isWS c = true
            · simp only [hw, ↓reduceIte]
              exact ih hcs
            · have hf : isWS c = false := by cases hh : isWS c <;> simp_all
              simp only [hf, Bool.false_eq_true, ↓reduceIte]
              exact Or.inr ⟨e :: a', d, heq, hd⟩

theorem trimR_tailOK (s : Str) : TailOK (trimR s) := by
  unfold trimR
  exact (tailOK_reverse_iff (trimL s.reverse)).mpr (trimL_headOK s.reverse)

theorem trimR_preserves_headOK (s : Str) (h : HeadOK s) : HeadOK (trimR s) := by
  unfold trimR
  have htail : TailOK s.reverse := (tailOK_reverse_iff s).mpr h
  have h' := trimL_preserves_tailOK s.reverse htail
  exact (headOK_reverse_iff (trimL s.reverse)).mpr h'

theorem trim_headOK (s : Str) : HeadOK (trim s) :=
  trimR_preserves_headOK (trimL s) (trimL_headOK s)

theorem trim_tailOK (s : Str) : TailOK (trim s) :=
  trimR_tailOK (trimL s)

theorem trimL_eq_self_of_headOK (s : Str) (h : HeadOK s) : trimL s = s := by
  rcases h with rfl | ⟨c, cs, rfl, hc⟩
  · rfl
  · unfold trimL
    simp [hc]

theorem trimR_eq_self_of_tailOK (s : Str) (h : TailOK s) : trimR s = s := by
  unfold trimR
  have hhead : HeadOK s.reverse := (headOK_reverse_iff s).mpr h
  rw [trimL_eq_self_of_headOK _ hhead, List.reverse_reverse]

theorem headOK_of_no_ws (s : Str) (h : ∀ c ∈ s, isWS c = false) : HeadOK s := by
  cases s with
  | nil => left; rfl
  | cons c cs => right; exact ⟨c, cs, rfl, h c (by simp)⟩

theorem tailOK_of_no_ws (s : Str) (h : ∀ c ∈ s, isWS c = false) : TailOK s := by
  induction s with
  | nil => left; rfl
  | cons c cs ih =>
      cases cs with
      | nil => right; exact ⟨[], c, by simp, h c (by simp)⟩
      | cons d ds =>
          have ih' : TailOK (d :: ds) :=
            ih (fun x hx => h x (by simp [hx]))
          rcases ih' with hnil | ⟨a, x, heq, hx⟩
          · simp at hnil
          · right
            refine ⟨c :: a, x, ?_, hx⟩
            simp only [List.cons_append]
            rw [heq]

theorem trim_eq_self_of_no_ws (s : Str) (h : ∀ c ∈ s, isWS c = false) : trim s = s := by
  unfold trim
  rw [trimL_eq_self_of_headOK s (headOK_of_no_ws s h),
      trimR_eq_self_of_tailOK s (tailOK_of_no_ws s h)]

theorem trim_idempotent (s : Str) : trim (trim s) = trim s := by
  unfold trim
  have hh : HeadOK (trimR (trimL s)) :=
    trimR_preserves_headOK (trimL s) (trimL_headOK s)
  have ht : TailOK (trimR (trimL s)) := trimR_tailOK (trimL s)
  rw [trimL_eq_self_of_headOK _ hh, trimR_eq_self_of_tailOK _ ht]

theorem trimL_length_le (s : Str) : (trimL s).length ≤ s.length := by
  induction s with
  | nil => simp [trimL]
  | cons c cs ih =>
      unfold trimL
      by_cases h : isWS c = true
      · simp only [h, ↓reduceIte]
        exact Nat.le_trans ih (Nat.le_succ cs.length)
      · have hf : isWS c = false := by cases hh : isWS c <;> simp_all
        simp only [hf, Bool.false_eq_true, ↓reduceIte]
        exact Nat.le_refl _

theorem trim_length_le (s : Str) : (trim s).length ≤ s.length := by
  unfold trim trimR
  rw [List.length_reverse]
  have h1 : (trimL (trimL s).reverse).length ≤ (trimL s).reverse.length := trimL_length_le _
  rw [List.length_reverse] at h1
  exact Nat.le_trans h1 (trimL_length_le s)

/-- ASCII lowercase conversion. -/
def lowerChar (c : Nat) : Nat := if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

/-- ASCII uppercase conversion. -/
def upperChar (c : Nat) : Nat := if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

def lowerStr : Str → Str
  | [] => []
  | c :: cs => lowerChar c :: lowerStr cs

def upperStr : Str → Str
  | [] => []
  | c :: cs => upperChar c :: upperStr cs

theorem lowerChar_idempotent (c : Nat) : lowerChar (lowerChar c) = lowerChar c := by
  unfold lowerChar
  by_cases h : 65 ≤ c ∧ c ≤ 90 <;> simp [h] <;> omega

theorem upperChar_idempotent (c : Nat) : upperChar (upperChar c) = upperChar c := by
  unfold upperChar
  by_cases h : 97 ≤ c ∧ c ≤ 122 <;> simp [h] <;> omega

theorem lowerChar_upperChar (c : Nat) : lowerChar (upperChar c) = lowerChar c := by
  unfold lowerChar upperChar
  by_cases hlo : 97 ≤ c ∧ c ≤ 122
  · have h1 : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
    have h2 : 65 ≤ c - 32 ∧ c - 32 ≤ 90 := by omega
    simp [hlo, h1, h2]
    omega
  · by_cases hup : 65 ≤ c ∧ c ≤ 90
    · simp [hlo, hup]
    · simp [hlo, hup]

theorem upperChar_lowerChar (c : Nat) : upperChar (lowerChar c) = upperChar c := by
  unfold lowerChar upperChar
  by_cases hup : 65 ≤ c ∧ c ≤ 90
  · have h1 : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
    have h2 : 97 ≤ c + 32 ∧ c + 32 ≤ 122 := by omega
    simp [hup, h1, h2]
  · by_cases hlo : 97 ≤ c ∧ c ≤ 122
    · simp [hup, hlo]
    · simp [hup, hlo]

theorem lowerStr_idempotent (s : Str) : lowerStr (lowerStr s) = lowerStr s := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [lowerStr, lowerChar_idempotent, ih]

theorem lowerStr_upperStr (s : Str) : lowerStr (upperStr s) = lowerStr s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      simp [upperStr, lowerStr, lowerChar_upperChar, ih]

theorem lowerStr_length (s : Str) : (lowerStr s).length = s.length := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [lowerStr, ih]

theorem lowerStr_eq_self_of_no_upper (s : Str)
    (h : ∀ c ∈ s, ¬ (65 ≤ c ∧ c ≤ 90)) : lowerStr s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : lowerChar c = c := by
        unfold lowerChar
        have hc' := h c (by simp)
        simp [hc']
      have ih' := ih (fun x hx => h x (by simp [hx]))
      simp [lowerStr, hc, ih']

/-- Character membership as Bool. -/
def memB (c : Nat) (s : Str) : Bool := s.any (fun x => x == c)

theorem memB_iff (c : Nat) (s : Str) : memB c s = true ↔ c ∈ s := by
  unfold memB
  rw [List.any_eq_true]
  constructor
  · rintro ⟨x, hx, hbeq⟩
    have : x = c := by simpa using hbeq
    subst this
    exact hx
  · intro h
    exact ⟨c, h, by simp⟩

theorem memB_eq_false_iff (c : Nat) (s : Str) : memB c s = false ↔ c ∉ s := by
  constructor
  · intro h hm
    have : memB c s = true := (memB_iff c s).mpr hm
    rw [h] at this
    cases this
  · intro h
    cases hb : memB c s with
    | false => rfl
    | true => exact absurd ((memB_iff c s).mp hb) h

-- Split on a single character, keeping empty segments (like strings.split). --
def splitOnAux (sep : Nat) : Str → Str → List Str
  | [], cur => [cur.reverse]
  | c :: cs, cur =>
      if c = sep then cur.reverse :: splitOnAux sep cs []
      else splitOnAux sep cs (c :: cur)

def splitOn (sep : Nat) (s : Str) : List Str := splitOnAux sep s []

theorem splitOnAux_ne_nil (sep : Nat) (s cur : Str) :
    splitOnAux sep s cur ≠ [] := by
  induction s generalizing cur with
  | nil => simp [splitOnAux]
  | cons c cs ih =>
      unfold splitOnAux
      split
      · simp
      · exact ih _

theorem splitOn_ne_nil (sep : Nat) (s : Str) : splitOn sep s ≠ [] :=
  splitOnAux_ne_nil sep s []

theorem splitOn_cons_sep (sep : Nat) (cs : Str) :
    splitOn sep (sep :: cs) = [] :: splitOn sep cs := by
  unfold splitOn
  simp [splitOnAux]

theorem splitOnAux_eq (sep : Nat) (s : Str) (cur : Str) :
    splitOnAux sep s cur =
      (match splitOn sep s with
       | [] => []
       | first :: rest => (cur.reverse ++ first) :: rest) := by
  induction s generalizing cur with
  | nil =>
      unfold splitOn splitOnAux
      simp
  | cons c cs ih =>
      by_cases hc : c = sep
      · have hsp : splitOn sep (c :: cs) = [] :: splitOn sep cs := by
          rw [hc]
          exact splitOn_cons_sep sep cs
        rw [hsp]
        have hlhs : splitOnAux sep (c :: cs) cur = cur.reverse :: splitOn sep cs := by
          unfold splitOnAux
          simp [hc, splitOn]
        rw [hlhs]
        simp
      · have hstep : splitOnAux sep (c :: cs) cur = splitOnAux sep cs (c :: cur) := by
          rw [show splitOnAux sep (c :: cs) cur =
              (if c = sep then cur.reverse :: splitOnAux sep cs []
               else splitOnAux sep cs (c :: cur)) from rfl]
          simp [hc]
        have hsp : splitOn sep (c :: cs) = splitOnAux sep cs [c] := by
          unfold splitOn
          simp [splitOnAux, hc]
        rw [hstep, ih (c :: cur)]
        rcases hsc : splitOn sep cs with _ | ⟨f, r⟩
        · exact absurd hsc (splitOn_ne_nil sep cs)
        · have hcse := ih [c]
          rw [hsc] at hcse
          simp at hcse
          have hsp' : splitOn sep (c :: cs) = (c :: f) :: r := by
            rw [hsp, hcse]
          rw [hsp']
          simp [List.reverse_cons, List.append_assoc]

theorem splitOn_cons_nonsep (sep c : Nat) (cs : Str) (hc : c ≠ sep) :
    splitOn sep (c :: cs) =
      (match splitOn sep cs with
       | [] => []
       | f :: r => (c :: f) :: r) := by
  have hsp : splitOn sep (c :: cs) = splitOnAux sep cs [c] := by
    unfold splitOn
    simp [splitOnAux, hc]
  rw [hsp, splitOnAux_eq sep cs [c]]
  rcases hsc : splitOn sep cs with _ | ⟨f, r⟩
  · exact absurd hsc (splitOn_ne_nil sep cs)
  · simp

theorem splitOn_no_sep (sep : Nat) (s : Str) (h : ∀ c ∈ s, c ≠ sep) :
    splitOn sep s = [s] := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ sep := h c (by simp)
      have hcs := ih (fun x hx => h x (by simp [hx]))
      rw [splitOn_cons_nonsep sep c cs hc, hcs]

/-- Index of first occurrence (source uses `-1` for none). -/
def findCharAux (c : Nat) : Str → Nat → Option Nat
  | [], _ => none
  | d :: ds, i => if d = c then some i else findCharAux c ds (i + 1)

def findChar (c : Nat) (s : Str) : Option Nat := findCharAux c s 0

theorem findChar_none_iff (c : Nat) (s : Str) : findChar c s = none ↔ c ∉ s := by
  unfold findChar
  suffices h : ∀ i, findCharAux c s i = none ↔ c ∉ s from h 0
  induction s with
  | nil =>
      intro i; simp [findCharAux]
  | cons d ds ih =>
      intro i
      unfold findCharAux
      by_cases hd : d = c
      · simp [hd]
      · simp only [hd, ↓reduceIte, ih]
        constructor
        · intro h hm
          rcases List.mem_cons.mp hm with rfl | hm'
          · exact hd rfl
          · exact h hm'
        · intro h hm
          exact h (by simp [hm])

theorem findChar_some_mem (c : Nat) (s : Str) {i : Nat}
    (h : findChar c s = some i) : c ∈ s := by
  by_cases hm : c ∈ s
  · exact hm
  · have := (findChar_none_iff c s).mpr hm
    rw [this] at h
    cases h

theorem lowerStr_append (a b : Str) : lowerStr (a ++ b) = lowerStr a ++ lowerStr b := by
  induction a with
  | nil => rfl
  | cons c cs ih => simp [lowerStr, ih]

/-- Literal model string from a Lean string (for concrete examples). -/
def strLit (s : String) : Str := s.toList.map Char.toNat

/-- Prefix test used by substring/boundary searches. -/
def isPrefix : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | c :: cs, d :: ds => (c == d) && isPrefix cs ds

theorem isPrefix_append_self (p q : Str) : isPrefix p (p ++ q) = true := by
  induction p with
  | nil => rfl
  | cons c cs ih => simp [isPrefix, ih]

theorem isPrefix_self (s : Str) : isPrefix s s = true := by
  simpa using isPrefix_append_self s []

theorem isPrefix_length_le (p s : Str) (h : isPrefix p s = true) :
    p.length ≤ s.length := by
  induction p generalizing s with
  | nil => simp
  | cons c cs ih =>
      cases s with
      | nil => simp [isPrefix] at h
      | cons d ds =>
          simp only [isPrefix, Bool.and_eq_true] at h
          have hcd : c = d := by simpa using h.1
          subst hcd
          have hrest := ih ds h.2
          simp only [List.length_cons]
          omega

theorem isPrefix_exists (p s : Str) (h : isPrefix p s = true) :
    ∃ t, s = p ++ t := by
  induction p generalizing s with
  | nil => exact ⟨s, by simp⟩
  | cons c cs ih =>
      cases s with
      | nil => simp [isPrefix] at h
      | cons d ds =>
          simp only [isPrefix, Bool.and_eq_true] at h
          have hcd : c = d := by simpa using h.1
          subst hcd
          rcases ih ds h.2 with ⟨t, ht⟩
          exact ⟨t, by simp [ht]⟩

-- ===========================================================================
-- 1. Multipart (`stdlib/ext/http/multipart.x`)
-- ===========================================================================

namespace Multipart

def chCR : Nat := 13
def chLF : Nat := 10
def chDash : Nat := 45
def chColon : Nat := 58
def chQuote : Nat := 34
def chSemi : Nat := 59
def chEq : Nat := 61

-- ---- header lookup (`multipart_header_get`) ----

def headerGetAux (lowerName : Str) : List (Str × Str) → Option Str
  | [] => none
  | (k, v) :: rest =>
      if lowerStr k = lowerName then some v else headerGetAux lowerName rest

def headerGet (header : List (Str × Str)) (name : Str) : Option Str :=
  headerGetAux (lowerStr name) header

theorem headerGet_nil (name : Str) : headerGet [] name = none := rfl

theorem headerGet_cons_hit (k v : Str) (rest : List (Str × Str)) (name : Str)
    (h : lowerStr k = lowerStr name) :
    headerGet ((k, v) :: rest) name = some v := by
  unfold headerGet
  change (if lowerStr k = lowerStr name then some v
    else headerGetAux (lowerStr name) rest) = some v
  simp [h]

theorem headerGet_cons_miss (k v : Str) (rest : List (Str × Str)) (name : Str)
    (h : lowerStr k ≠ lowerStr name) :
    headerGet ((k, v) :: rest) name = headerGet rest name := by
  unfold headerGet
  change (if lowerStr k = lowerStr name then some v
    else headerGetAux (lowerStr name) rest) = headerGetAux (lowerStr name) rest
  simp [h]

theorem headerGet_single_iff (k v : Str) (name : Str) :
    headerGet [(k, v)] name = some v ↔ lowerStr k = lowerStr name := by
  unfold headerGet
  change (if lowerStr k = lowerStr name then some v
    else headerGetAux (lowerStr name) []) = some v ↔ lowerStr k = lowerStr name
  by_cases h : lowerStr k = lowerStr name
  · simp [h]
  · simp [h, headerGetAux]

theorem headerGetAux_some_mem (ln : Str) (h : List (Str × Str)) {v : Str}
    (hg : headerGetAux ln h = some v) :
    ∃ k, (k, v) ∈ h ∧ lowerStr k = ln := by
  induction h with
  | nil =>
      change none = some v at hg
      cases hg
  | cons kv rest ih =>
      obtain ⟨k, val⟩ := kv
      change (if lowerStr k = ln then some val else headerGetAux ln rest) = some v at hg
      by_cases he : lowerStr k = ln
      · simp only [he, ↓reduceIte, Option.some.injEq] at hg
        exact ⟨k, by simp [hg], he⟩
      · simp only [he, ↓reduceIte] at hg
        rcases ih hg with ⟨k', hmem, hlow⟩
        exact ⟨k', by simp [hmem], hlow⟩

theorem headerGet_some_mem (h : List (Str × Str)) (name : Str) {v : Str}
    (hg : headerGet h name = some v) :
    ∃ k, (k, v) ∈ h ∧ lowerStr k = lowerStr name :=
  headerGetAux_some_mem (lowerStr name) h hg

-- ---- header line parsing (`multipart_header_parse`) ----

/-- Find the first colon, splitting without losing index-0 rejection. -/
def splitFirstColonAux : Str → Str → Option (Str × Str)
  | [], _ => none
  | c :: cs, acc =>
      if c = chColon then
        if acc = [] then none else some (acc.reverse, cs)
      else splitFirstColonAux cs (c :: acc)

def headerParseLine (line : Str) : Option (Str × Str) :=
  match splitFirstColonAux line [] with
  | none => none
  | some (k, v) => some (trim k, trim v)

def headerParse : List Str → List (Str × Str)
  | [] => []
  | line :: rest =>
      match headerParseLine line with
      | none => headerParse rest
      | some kv => kv :: headerParse rest

theorem splitFirstColonAux_no_colon (s acc : Str) (h : chColon ∉ s) :
    splitFirstColonAux s acc = none := by
  induction s generalizing acc with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ chColon := fun e => h (by simp [e])
      have hcs : chColon ∉ cs := fun hm => h (by simp [hm])
      unfold splitFirstColonAux
      simp [hc, ih _ hcs]

theorem splitFirstColonAux_append (k v acc : Str)
    (h : ∀ c ∈ k, c ≠ chColon) :
    splitFirstColonAux (k ++ chColon :: v) acc =
      (if k = [] ∧ acc = [] then none
       else some (acc.reverse ++ k, v)) := by
  induction k generalizing acc with
  | nil =>
      unfold splitFirstColonAux
      by_cases ha : acc = []
      · simp [ha]
      · simp [ha]
  | cons c cs ih =>
      have hc : c ≠ chColon := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ chColon := fun x hx => h x (by simp [hx])
      simp only [List.cons_append]
      unfold splitFirstColonAux
      simp only [hc, ↓reduceIte]
      rw [ih (c :: acc) hcs]
      simp [List.reverse_cons, List.append_assoc]

theorem headerParseLine_no_colon (line : Str) (h : chColon ∉ line) :
    headerParseLine line = none := by
  unfold headerParseLine
  rw [splitFirstColonAux_no_colon line [] h]

theorem headerParseLine_leading_colon (rest : Str) :
    headerParseLine (chColon :: rest) = none := by
  unfold headerParseLine splitFirstColonAux
  simp

theorem headerParseLine_split (k v : Str) (hk : k ≠ [])
    (hno : ∀ c ∈ k, c ≠ chColon) :
    headerParseLine (k ++ chColon :: v) = some (trim k, trim v) := by
  unfold headerParseLine
  rw [splitFirstColonAux_append k v [] hno]
  simp [hk]

theorem headerParse_nil : headerParse [] = [] := rfl

theorem headerParse_invalid_skip (line : Str) (rest : List Str)
    (h : headerParseLine line = none) :
    headerParse (line :: rest) = headerParse rest := by
  simp [headerParse, h]

theorem headerParse_valid_cons (line : Str) (rest : List Str) (kv : Str × Str)
    (h : headerParseLine line = some kv) :
    headerParse (line :: rest) = kv :: headerParse rest := by
  simp [headerParse, h]

theorem headerParse_mem_origin (lines : List Str) (p : Str × Str)
    (hp : p ∈ headerParse lines) :
    ∃ l ∈ lines, headerParseLine l = some p := by
  induction lines with
  | nil => simp [headerParse] at hp
  | cons line rest ih =>
      unfold headerParse at hp
      cases hl : headerParseLine line with
      | none =>
          rw [hl] at hp
          simp only [↓reduceIte] at hp
          rcases ih hp with ⟨l, hlmem, hlp⟩
          exact ⟨l, by simp [hlmem], hlp⟩
      | some kv =>
          rw [hl] at hp
          simp only at hp
          rcases List.mem_cons.mp hp with rfl | hp'
          · exact ⟨line, by simp, hl⟩
          · rcases ih hp' with ⟨l, hlmem, hlp⟩
            exact ⟨l, by simp [hlmem], hlp⟩

theorem headerParse_example :
    headerParse [strLit "Content-Disposition: form-data; name=\"x\"",
                 strLit "bad",
                 strLit ":nokey"] =
      [(strLit "Content-Disposition", strLit "form-data; name=\"x\"")] := by
  decide

/-- Merge one folded continuation line into the previous header value
    (`multipart_header_parse`, `multipart.x:96-107`). -/
def mergeHeaderValue (old cont : Str) : Str :=
  if cont = [] then old
  else if old = [] then cont
  else old ++ [32] ++ cont

theorem mergeHeaderValue_empty_cont (old : Str) :
    mergeHeaderValue old [] = old := by simp [mergeHeaderValue]

theorem mergeHeaderValue_empty_old (cont : Str) (hc : cont ≠ []) :
    mergeHeaderValue [] cont = cont := by simp [mergeHeaderValue, hc]

theorem mergeHeaderValue_nonempty (old cont : Str)
    (ho : old ≠ []) (hc : cont ≠ []) :
    mergeHeaderValue old cont = old ++ [32] ++ cont := by
  simp [mergeHeaderValue, ho, hc]

def isContinuationLine (line : Str) : Bool :=
  match line with
  | c :: _ => decide (c = 32 ∨ c = 9)
  | [] => false

def updateLastHeader : List (Str × Str) → Str → List (Str × Str)
  | [], _ => []
  | [(k, v)], cont => [(k, mergeHeaderValue v cont)]
  | kv :: rest, cont => kv :: updateLastHeader rest cont

def headerParseFoldAux (header : List (Str × Str)) : List Str → List (Str × Str)
  | [] => header
  | line :: rest =>
      if isContinuationLine line then
        headerParseFoldAux (updateLastHeader header (trim line)) rest
      else
        match headerParseLine line with
        | some kv => headerParseFoldAux (header ++ [kv]) rest
        | none => headerParseFoldAux header rest

/-- Folded continuation model of `multipart_header_parse`. -/
def headerParseFold (lines : List Str) : List (Str × Str) :=
  headerParseFoldAux [] lines

theorem headerParseFold_example :
    headerParseFold [strLit "A: 1", strLit "B: 2", strLit "A: 3",
                     strLit " cont", strLit "X:", strLit " y", strLit "Z: b",
                     strLit "\t"] =
      [(strLit "A", strLit "1"), (strLit "B", strLit "2"),
       (strLit "A", strLit "3 cont"), (strLit "X", strLit "y"),
       (strLit "Z", strLit "b")] := by decide

theorem headerParseFold_leading_continuation :
    headerParseFold [strLit " orphan", strLit "A: b"] =
      [(strLit "A", strLit "b")] := by decide

-- ---- parameter extraction (`multipart_param`) ----

def findSubstrAux (needle : Str) : Str → Nat → Option Nat
  | [], idx => if isPrefix needle [] then some idx else none
  | h :: rest, idx =>
      if isPrefix needle (h :: rest) then some idx
      else findSubstrAux needle rest (idx + 1)

def findSubstr (needle hay : Str) : Option Nat := findSubstrAux needle hay 0

theorem findSubstr_head (needle hay : Str) (h : isPrefix needle hay = true) :
    findSubstr needle hay = some 0 := by
  unfold findSubstr
  cases hay with
  | nil => simp [findSubstrAux, h]
  | cons x xs => simp [findSubstrAux, h]

def takeUntilQuote : Str → Str
  | [] => []
  | c :: cs => if c = chQuote then [] else c :: takeUntilQuote cs

def takeUntilSemi : Str → Str
  | [] => []
  | c :: cs => if c = chSemi then [] else c :: takeUntilSemi cs

theorem takeUntilQuote_of_no_quote (s : Str) (h : chQuote ∉ s) :
    takeUntilQuote s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ chQuote := fun e => h (by simp [e])
      have ih' := ih (fun hm => h (by simp [hm]))
      simp [takeUntilQuote, hc, ih']

theorem takeUntilQuote_append_quote (s : Str) (h : chQuote ∉ s) :
    takeUntilQuote (s ++ [chQuote]) = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ chQuote := fun e => h (by simp [e])
      have ih' := ih (fun hm => h (by simp [hm]))
      simp [takeUntilQuote, hc, ih']

theorem takeUntilSemi_of_no_semi (s : Str) (h : chSemi ∉ s) :
    takeUntilSemi s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ chSemi := fun e => h (by simp [e])
      have ih' := ih (fun hm => h (by simp [hm]))
      simp [takeUntilSemi, hc, ih']

def splitParamsAux (inQuote : Bool) (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if inQuote then
        if c = 92 then
          match cs with
          | [] => splitParamsAux true (c :: cur) []
          | d :: ds => splitParamsAux true (d :: c :: cur) ds
        else if c = 34 then splitParamsAux false (c :: cur) cs
        else splitParamsAux true (c :: cur) cs
      else
        if c = 34 then splitParamsAux true (c :: cur) cs
        else if c = chSemi then cur.reverse :: splitParamsAux false [] cs
        else splitParamsAux false (c :: cur) cs

/-- Split a header value at top-level `;`, respecting quoted strings and
    backslash escapes (source skips quoted `;`). -/
def splitParams (s : Str) : List Str := splitParamsAux false [] s

def takeQuotedParamValue : Str → Str → Str
  | [], acc => acc.reverse
  | 92 :: c :: cs, acc => takeQuotedParamValue cs (c :: acc)
  | c :: cs, acc =>
      if c = 34 then acc.reverse else takeQuotedParamValue cs (c :: acc)

/-- Parse one `key=value` parameter segment, trimming whitespace, lowering the
    key, and unescaping quoted values. -/
def parseParamSegment (seg : Str) : Option (Str × Str) :=
  let s := trim seg
  match findChar chEq s with
  | none => none
  | some pos =>
      let key := lowerStr (trim (s.take pos))
      let raw := trim (s.drop (pos + 1))
      let value :=
        match raw with
        | 34 :: rest => takeQuotedParamValue rest []
        | _ => raw
      some (key, value)

def lookupParamAux (lowerName : Str) : List Str → Option Str
  | [] => none
  | seg :: rest =>
      match parseParamSegment seg with
      | some (k, v) =>
          if k = lowerName then some v else lookupParamAux lowerName rest
      | none => lookupParamAux lowerName rest

/-- Segment-aware `multipart_param` (`multipart.x:118-175`): skip the
    disposition type, match keys only at parameter boundaries, and honor
    quoted semicolons/escapes. -/
def multipartParam (headerValue name : Str) : Option Str :=
  match splitParams headerValue with
  | _disposition :: params => lookupParamAux (lowerStr (trim name)) params
  | [] => none

theorem multipartParam_boundary_quoted :
    multipartParam (strLit "form-data; filename=\"name=x\"") (strLit "name") = none ∧
      multipartParam (strLit "form-data; filename=\"name=x\"; name=\"real\"")
          (strLit "name") = some (strLit "real") := by decide

theorem multipartParam_quoted :
    multipartParam (strLit "form-data; name=\"a;b\"") (strLit "name") =
      some (strLit "a;b") := by decide

theorem multipartParam_quoted_escape :
    multipartParam (strLit "form-data; filename=\"a\\\"b\"")
        (strLit "filename") = some (strLit "a\"b") := by decide

theorem multipartParam_unquoted :
    multipartParam (strLit "form-data; name=  value  ; x=y") (strLit "name") =
      some (strLit "value") := by decide

theorem multipartParam_case_insensitive :
    multipartParam (strLit "form-data; NAME=Foo") (strLit " Name ") =
      some (strLit "Foo") := by decide

theorem multipartParam_first_wins :
    multipartParam (strLit "form-data; a=1; b=2; a=3") (strLit "a") =
      some (strLit "1") := by decide

theorem multipartParam_disposition_only :
    multipartParam (strLit "form-data") (strLit "name") = none ∧
      multipartParam (strLit "form-data; flag") (strLit "name") = none ∧
      multipartParam (strLit "name=x") (strLit "name") = none := by decide

theorem splitParams_quoted_semicolon :
    splitParams (strLit "form-data; name=\"a;b\"") =
      [strLit "form-data", strLit " name=\"a;b\""] := by decide

-- ---- boundary search (`multipart_find_boundary`) ----

def findBoundaryAux (needle : Str) : Str → Nat → Option Nat
  | [], i => if needle = [] then none else if isPrefix needle [] then some i else none
  | h :: t, i =>
      if needle = [] then none
      else if isPrefix needle (h :: t) then some i
      else findBoundaryAux needle t (i + 1)

def findBoundary (data : Str) (start : Nat) (needle : Str) : Option Nat :=
  findBoundaryAux needle (data.drop start) start

theorem findBoundary_empty_needle (data : Str) (start : Nat) :
    findBoundary data start [] = none := by
  unfold findBoundary
  cases h : data.drop start with
  | nil => simp [findBoundaryAux]
  | cons x xs => simp [findBoundaryAux]

theorem findBoundary_at_head (data : Str) (start : Nat) (needle : Str)
    (hn : needle ≠ []) (hp : isPrefix needle (data.drop start) = true) :
    findBoundary data start needle = some start := by
  unfold findBoundary
  cases h : data.drop start with
  | nil =>
      rw [h] at hp
      -- nonempty needle cannot prefix []
      cases needle with
      | nil => exact absurd rfl hn
      | cons c cs => simp [isPrefix] at hp
  | cons x xs =>
      rw [h] at hp
      simp [findBoundaryAux, hn, hp]

theorem findBoundaryAux_some_ge (needle rest : Str) (i : Nat) {j : Nat}
    (h : findBoundaryAux needle rest i = some j) : i ≤ j := by
  induction rest generalizing i with
  | nil =>
      unfold findBoundaryAux at h
      split at h
      · cases h
      · split at h
        · injection h with hj; omega
        · cases h
  | cons x xs ih =>
      unfold findBoundaryAux at h
      split at h
      · cases h
      · split at h
        · injection h with hj; omega
        · exact Nat.le_trans (Nat.le_succ i) (ih (i + 1) h)

theorem findBoundary_some_ge (data : Str) (start : Nat) (needle : Str) {j : Nat}
    (h : findBoundary data start needle = some j) : start ≤ j :=
  findBoundaryAux_some_ge needle (data.drop start) start h

-- ---- line-anchored delimiter and boundary validation ----

def stripSpTab : Str → Str
  | [] => []
  | c :: cs => if c = 32 ∨ c = 9 then stripSpTab cs else c :: cs

def endOrLineBreak : Str → Bool
  | [] => true
  | c :: _ => decide (c = chCR ∨ c = chLF)

/-- Validate bytes after `--boundary` (or closing `--`): optional `--`,
    optional SP/HTAB transport padding, then CR/LF or EOF
    (`multipart_find_delimiter`, `multipart.x:328-372`). -/
def boundaryTailOK : Str → Bool
  | 45 :: 45 :: rest => endOrLineBreak (stripSpTab rest)
  | rest => endOrLineBreak (stripSpTab rest)

def boundaryMarker (boundary : Str) : Str :=
  chDash :: chDash :: boundary

def boundaryLineMatch (boundary line : Str) : Bool :=
  let marker := boundaryMarker boundary
  if isPrefix marker line then boundaryTailOK (line.drop marker.length) else false

def findLineBoundaryAux (boundary : Str) : List Str → Option Nat
  | [] => none
  | line :: rest =>
      if boundaryLineMatch boundary line then some 0
      else
        match findLineBoundaryAux boundary rest with
        | some n => some (n + 1)
        | none => none

def findLineBoundary (boundary : Str) (lines : List Str) : Option Nat :=
  findLineBoundaryAux boundary lines

theorem boundaryTailOK_examples :
    boundaryTailOK [] = true ∧
      boundaryTailOK (strLit "--") = true ∧
      boundaryTailOK (strLit "--extra") = false ∧
      boundaryTailOK (strLit "x") = false ∧
      boundaryTailOK (strLit " \t\r\n") = true ∧
      boundaryTailOK (strLit "  \t") = true := by decide

theorem boundaryLineMatch_examples :
    boundaryLineMatch (strLit "b") (strLit "--b") = true ∧
      boundaryLineMatch (strLit "b") (strLit "--b--") = true ∧
      boundaryLineMatch (strLit "b") (strLit "--b--extra") = false ∧
      boundaryLineMatch (strLit "b") (strLit "--bx") = false ∧
      boundaryLineMatch (strLit "b") (strLit "x--b") = false ∧
      boundaryLineMatch (strLit "b") (strLit "---b") = false ∧
      boundaryLineMatch (strLit "b") (strLit "--b \t\r\n") = true := by decide

theorem findLineBoundaryAux_some_mem (boundary : Str) (lines : List Str) {n : Nat}
    (h : findLineBoundaryAux boundary lines = some n) :
    ∃ line, line ∈ lines ∧ boundaryLineMatch boundary line = true := by
  induction lines generalizing n with
  | nil =>
      simp [findLineBoundaryAux] at h
  | cons line rest ih =>
      unfold findLineBoundaryAux at h
      by_cases hm : boundaryLineMatch boundary line = true
      · exact ⟨line, by simp, hm⟩
      · simp [hm] at h
        cases hr : findLineBoundaryAux boundary rest with
        | none => simp [hm, hr] at h
        | some m =>
            simp [hm, hr] at h
            rcases ih hr with ⟨l, hl, hlm⟩
            exact ⟨l, by simp [hl], hlm⟩

theorem findLineBoundary_some_mem (boundary : Str) (lines : List Str) {n : Nat}
    (h : findLineBoundary boundary lines = some n) :
    ∃ line, line ∈ lines ∧ boundaryLineMatch boundary line = true :=
  findLineBoundaryAux_some_mem boundary lines h

/-- Boundary character whitelist (`multipart_boundary_char_ok`). -/
def boundaryCharOK (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    c = 39 ∨ c = 40 ∨ c = 41 ∨ c = 43 ∨ c = 95 ∨ c = 44 ∨
    c = 45 ∨ c = 46 ∨ c = 47 ∨ c = 58 ∨ c = 61 ∨ c = 63 ∨ c = 32)

def boundaryTextOK (b : Str) : Bool :=
  0 < b.length ∧ b.length ≤ 70 ∧ b.all boundaryCharOK = true ∧
    b.getLast? ≠ some 32

theorem boundaryTextOK_examples :
    boundaryTextOK (strLit "abc-_.+") = true ∧
      boundaryTextOK [] = false ∧
      boundaryTextOK (strLit "a ") = false ∧
      boundaryTextOK (strLit "a b") = true ∧
      boundaryTextOK (strLit "a(b)c") = true ∧
      boundaryTextOK (strLit "a@b") = false ∧
      boundaryTextOK (List.replicate 70 65) = true ∧
      boundaryTextOK (List.replicate 71 65) = false := by decide

def boundaryNeedsQuote (b : Str) : Bool :=
  b.any (fun c => decide (c = 40 ∨ c = 41 ∨ c = 60 ∨ c = 62 ∨ c = 64 ∨
    c = 44 ∨ c = 59 ∨ c = 58 ∨ c = 92 ∨ c = 34 ∨ c = 47 ∨ c = 91 ∨
    c = 93 ∨ c = 63 ∨ c = 61 ∨ c = 32))

theorem boundaryNeedsQuote_examples :
    boundaryNeedsQuote (strLit "abc") = false ∧
      boundaryNeedsQuote (strLit "a b") = true ∧
      boundaryNeedsQuote (strLit "a=b") = true := by decide

def seekWhenceOK (whence : Int) : Bool :=
  decide (0 ≤ whence ∧ whence ≤ 2)

theorem seekWhenceOK_examples :
    seekWhenceOK 0 = true ∧ seekWhenceOK 2 = true ∧
      seekWhenceOK (-1) = false ∧ seekWhenceOK 3 = false := by decide

-- ---- header/body separation, writer framing ----

-- ---- writer framing ----

/-- Prefix emitted before a boundary: CRLF unless the buffer is empty. -/
def boundaryPrefix (buf : Str) : Str := if buf = [] then [] else [chCR, chLF]

def emitBoundary (buf boundary : Str) : Str :=
  boundaryPrefix buf ++ (chDash :: chDash :: (boundary ++ [chCR, chLF]))

def closeBody (buf boundary : Str) : Str :=
  boundaryPrefix buf ++
    (chDash :: chDash :: (boundary ++ [chDash, chDash, chCR, chLF]))

theorem emitBoundary_nonempty (buf boundary : Str) :
    emitBoundary buf boundary ≠ [] := by
  unfold emitBoundary boundaryPrefix
  cases buf <;> simp

theorem emitBoundary_marker (buf boundary : Str) :
    ∃ pre, emitBoundary buf boundary =
      pre ++ chDash :: chDash :: (boundary ++ [chCR, chLF]) := by
  unfold emitBoundary boundaryPrefix
  by_cases h : buf = []
  · exact ⟨[], by simp [h]⟩
  · exact ⟨[chCR, chLF], by simp [h]⟩

theorem emitBoundary_empty_starts_dash :
    emitBoundary [] [65] = chDash :: chDash :: (65 :: [chCR, chLF]) := by
  decide

theorem closeBody_nonempty (buf boundary : Str) :
    closeBody buf boundary ≠ [] := by
  unfold closeBody boundaryPrefix
  cases buf <;> simp

theorem closeBody_closing (buf boundary : Str) :
    ∃ pre, closeBody buf boundary =
      pre ++ chDash :: chDash :: (boundary ++ [chDash, chDash, chCR, chLF]) := by
  unfold closeBody boundaryPrefix
  by_cases h : buf = []
  · exact ⟨[], by simp [h]⟩
  · exact ⟨[chCR, chLF], by simp [h]⟩

theorem closeBody_nonempty_buf_prefix (buf boundary : Str) (hb : buf ≠ []) :
    ∃ suf, closeBody buf boundary = chCR :: chLF :: suf := by
  unfold closeBody boundaryPrefix
  refine ⟨chDash :: chDash :: (boundary ++ [chDash, chDash, chCR, chLF]), ?_⟩
  simp [hb]

theorem boundary_set_empty_rejected (b : Str) :
    (if b = [] then none else some b) = none ↔ b = [] := by
  by_cases h : b = []
  · simp [h]
  · simp [h]

end Multipart

-- ===========================================================================
-- 2. Quoted-printable (`stdlib/ext/http/qprint.x`)
-- ===========================================================================

namespace Qprint

def chEq : Nat := 61
def chCR : Nat := 13
def chLF : Nat := 10
def chTab : Nat := 9
def chSpace : Nat := 32

/-- `qprint_hex_value` (`qprint.x:19-25`): `-1` modelled as `none`. -/
def hexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else none

/-- Uppercase hex char emitted by `qprint_encode` (`qprint.x:139-150`). -/
def hexU (v : Nat) : Nat := if v < 10 then 48 + v else 55 + v

theorem hexVal_hexU (v : Nat) (hv : v < 16) : hexVal (hexU v) = some v := by
  unfold hexU
  by_cases h10 : v < 10
  · simp only [h10, ↓reduceIte]
    unfold hexVal
    have hc : 48 ≤ 48 + v ∧ 48 + v ≤ 57 := by omega
    simp [hc]
  · simp only [h10, ↓reduceIte]
    unfold hexVal
    have hlo : ¬ (48 ≤ 55 + v ∧ 55 + v ≤ 57) := by omega
    have hhi : 65 ≤ 55 + v ∧ 55 + v ≤ 70 := by omega
    simp [hlo, hhi]

theorem hexU_ge_48 (v : Nat) : 48 ≤ hexU v := by
  unfold hexU
  split <;> omega

theorem hexU_ne_specials (v : Nat) :
    hexU v ≠ 10 ∧ hexU v ≠ 13 ∧ hexU v ≠ 32 ∧ hexU v ≠ 9 := by
  have h := hexU_ge_48 v
  omega

theorem hexU_ne_eq (v : Nat) : hexU v ≠ chEq := by
  change hexU v ≠ 61
  unfold hexU
  split <;> omega

theorem chCR_ne_eq : chCR ≠ chEq := by decide
theorem chCR_ne_lf : chCR ≠ chLF := by decide
theorem chCR_ne_48 : chCR ≠ 48 := by decide
theorem chCR_ne_68 : chCR ≠ 68 := by decide

theorem chCR_ne_hexU (v : Nat) : chCR ≠ hexU v := by
  have h := hexU_ge_48 v
  show 13 ≠ hexU v
  omega

/-- `qprint_is_discard_ws` (`qprint.x:39-41`): LF, CR, space, tab. -/
def isDiscardWS (b : Nat) : Bool :=
  b == chLF || b == chCR || b == chSpace || b == chTab

theorem isDiscardWS_iff (b : Nat) :
    isDiscardWS b = true ↔ b = chLF ∨ b = chCR ∨ b = chSpace ∨ b = chTab := by
  unfold isDiscardWS
  simp only [Bool.or_eq_true, beq_iff_eq, chLF, chCR, chSpace, chTab, or_assoc]

/-- One physical line without line-break context: `qprint_decode_span`
    (`qprint.x:43-86`).  The trailing non-newline byte after `=` is literal,
    as are non-hex escapes; raw controls other than tab/CR/LF are errors. -/
def decodeSpanFuel : Nat → Str → Option Str
  | 0, _ => none
  | _ + 1, [] => some []
  | _ + 1, [b] =>
      if b = chEq then none
      else if b = chTab ∨ b = chCR ∨ b = chLF then some [b]
      else if 128 ≤ b then some [b]
      else if b < 32 ∨ 126 < b then none
      else some [b]
  | f + 1, b :: rest =>
      if b = chEq then
        match rest with
        | [] => none
        | nb :: r1 =>
            if nb = chCR ∨ nb = chLF then none
            else
              match r1 with
              | [] =>
                  match decodeSpanFuel f (nb :: r1) with
                  | some t => some (chEq :: t)
                  | none => none
              | lo :: r2 =>
                  match hexVal nb, hexVal lo with
                  | some hi, some loVal =>
                      match decodeSpanFuel f r2 with
                      | some t => some ((hi * 16 + loVal) :: t)
                      | none => none
                  | _, _ =>
                      match decodeSpanFuel f (nb :: lo :: r2) with
                      | some t => some (chEq :: t)
                      | none => none
      else if b = chTab ∨ b = chCR ∨ b = chLF then
        match decodeSpanFuel f rest with
        | some t => some (b :: t)
        | none => none
      else if 128 ≤ b then
        match decodeSpanFuel f rest with
        | some t => some (b :: t)
        | none => none
      else if b < 32 ∨ 126 < b then none
      else
        match decodeSpanFuel f rest with
        | some t => some (b :: t)
        | none => none

def decodeSpan (s : Str) : Option Str := decodeSpanFuel (s.length + 1) s

/-- Strip SP/TAB only (used after trimming a soft-break line). -/
def stripSpTab : Str → Str
  | [] => []
  | c :: cs => if c = chSpace ∨ c = chTab then stripSpTab cs else c :: cs

def startsLF : Str → Bool
  | c :: _ => decide (c = chLF)
  | [] => false

def endsCRLF (whole : Str) : Bool :=
  match whole.reverse with
  | c :: d :: _ => decide (c = chLF ∧ d = chCR)
  | _ => false

def startsCRLF : Str → Bool
  | chCR :: chLF :: _ => true
  | _ => false

def hasFinalLF (whole : Str) : Bool :=
  match whole.reverse with
  | c :: _ => decide (c = chLF)
  | [] => false

/-- Acceptability of bytes after a trimmed line ending in `=`:
    soft break (LF or CRLF after optional SP/TAB), or EOF with content before
    the `=` (`qprint_decode` `qprint.x:101-121`). -/
def softAfterOK (whole trimmed : Str) : Bool :=
  let rest := stripSpTab (whole.drop trimmed.length)
  startsLF rest || startsCRLF rest ||
    (rest = [] ∧ ¬ hasFinalLF whole ∧ 1 < trimmed.length)

/-- Decode one physical line (which may end in LF) per `qprint_decode`. -/
def decodeLine (whole : Str) : Option Str :=
  let trimmed := trimR whole
  if trimmed.getLast? = some chEq then
    if softAfterOK whole trimmed then
      match decodeSpan (trimmed.take (trimmed.length - 1)) with
      | some out => some out
      | none => none
    else none
  else
    match decodeSpan trimmed with
    | some out =>
        if hasFinalLF whole then
          if endsCRLF whole then some (out ++ [chCR, chLF])
          else some (out ++ [chLF])
        else some out
    | none => none

/-- Split input into physical lines, retaining the terminating LF on each. -/
def splitPhysicalAux (cur : Str) : Str → List Str
  | [] => if cur = [] then [] else [cur.reverse]
  | c :: cs =>
      if c = chLF then
        ((c :: cur).reverse) :: splitPhysicalAux [] cs
      else splitPhysicalAux (c :: cur) cs

def splitPhysical (s : Str) : List Str := splitPhysicalAux [] s

def qpDecodeLines : List Str → Option Str
  | [] => some []
  | line :: rest =>
      match decodeLine line, qpDecodeLines rest with
      | some out, some tail => some (out ++ tail)
      | _, _ => none

def qpDecode (s : Str) : Option Str := qpDecodeLines (splitPhysical s)

/-! Encoder model: exact 75-byte data-line wrap with soft `=\n`, trailing
    space/tab encoding, binary-vs-text tab distinction, and `=0D` for CR. -/
def atLineEnd (cs : Str) : Bool :=
  match cs with
  | [] => true
  | c :: _ => decide (c = chLF)

def needsEncode (binary : Bool) (b : Nat) (cs : Str) : Bool :=
  let trailing := (b = chSpace ∨ b = chTab) ∧ atLineEnd cs
  let base := trailing ∨ b = chEq ∨ b < 32 ∨ 127 ≤ b
  if binary = true ∧ b = chTab ∧ ¬ trailing then false else base

def qpEncodeAux (binary : Bool) : Nat → Str → Str
  | _, [] => []
  | lineLen, b :: cs =>
      if b = chLF then chLF :: qpEncodeAux binary 0 cs
      else if needsEncode binary b cs then
        if 75 < lineLen + 3 then
          chEq :: chLF :: chEq :: hexU (b / 16) :: hexU (b % 16) ::
            qpEncodeAux binary 3 cs
        else
          chEq :: hexU (b / 16) :: hexU (b % 16) ::
            qpEncodeAux binary (lineLen + 3) cs
      else
        if 75 < lineLen + 1 then
          chEq :: chLF :: b :: qpEncodeAux binary 1 cs
        else b :: qpEncodeAux binary (lineLen + 1) cs

def qpEncode (binary : Bool) (s : Str) : Str := qpEncodeAux binary 0 s

/-- Valid encoded token for one input byte: either a literal tab or printable
    non-`=` byte, or the uppercase `=XX` escape (bytes `< 256`). -/
def TokenOK (tok : Str) (b : Nat) : Prop :=
  (tok = [b] ∧ (b = chTab ∨ (32 ≤ b ∧ b ≤ 126 ∧ b ≠ chEq))) ∨
  (b < 256 ∧ tok = [chEq, hexU (b / 16), hexU (b % 16)])

theorem tokenOK_nonempty (tok : Str) (b : Nat) (h : TokenOK tok b) : tok ≠ [] := by
  rcases h with ⟨rfl, _⟩ | ⟨_, rfl⟩
  · simp
  · simp

theorem tokenOK_length (tok : Str) (b : Nat) (h : TokenOK tok b) : 1 ≤ tok.length := by
  rcases h with ⟨rfl, _⟩ | ⟨_, rfl⟩
  · simp
  · simp

/-- A valid single token consumes one fuel step and prepends its byte,
    independently of the fuel provided (as long as one step remains). -/
theorem decodeSpanFuel_token (tok : Str) (b f : Nat) (rest : Str)
    (hok : TokenOK tok b) (hf : 1 ≤ f) :
    decodeSpanFuel (f + 1) (tok ++ rest) =
      match decodeSpanFuel f rest with
      | some t => some (b :: t)
      | none => none := by
  rcases hok with ⟨rfl, hlit⟩ | ⟨hb256, rfl⟩
  · cases f with
    | zero => omega
    | succ f =>
      cases rest with
      | nil =>
          rcases hlit with rfl | ⟨h32, h126, hne⟩
          · simp [decodeSpanFuel, chTab, chEq]
          · have hne_tab : b ≠ chTab := by change b ≠ 9; omega
            have hne_cr : b ≠ chCR := by change b ≠ 13; omega
            have hne_lf : b ≠ chLF := by change b ≠ 10; omega
            have hnot_tab : ¬ (b = chTab ∨ b = chCR ∨ b = chLF) := by
              intro h; rcases h with h | h | h
              · exact hne_tab h
              · exact hne_cr h
              · exact hne_lf h
            have hge : ¬ (128 ≤ b) := by omega
            have hctrl : ¬ (b < 32 ∨ 126 < b) := by omega
            simp [decodeSpanFuel, hne, hnot_tab, hge, hctrl]
      | cons r rs =>
          rcases hlit with rfl | ⟨h32, h126, hne⟩
          · cases rs with
            | nil => cases f <;> simp [decodeSpanFuel, chTab, chEq]
            | cons s ss => cases f <;> simp [decodeSpanFuel, chTab, chEq]
          · have hne_tab : b ≠ chTab := by change b ≠ 9; omega
            have hne_cr : b ≠ chCR := by change b ≠ 13; omega
            have hne_lf : b ≠ chLF := by change b ≠ 10; omega
            have hnot_tab : ¬ (b = chTab ∨ b = chCR ∨ b = chLF) := by
              intro h; rcases h with h | h | h
              · exact hne_tab h
              · exact hne_cr h
              · exact hne_lf h
            have hge : ¬ (128 ≤ b) := by omega
            have hctrl : ¬ (b < 32 ∨ 126 < b) := by omega
            cases rs with
            | nil => cases f <;> simp [decodeSpanFuel, hne, hnot_tab, hge, hctrl]
            | cons s ss => cases f <;> simp [decodeSpanFuel, hne, hnot_tab, hge, hctrl]
  · cases f with
    | zero => omega
    | succ f =>
      have hhi : b / 16 < 16 := by omega
      have hlo : b % 16 < 16 := by omega
      have hdecomp : (b / 16) * 16 + b % 16 = b := by
        have h := Nat.div_add_mod b 16
        rw [Nat.mul_comm 16] at h
        exact h
      have hhi_ne_cr : hexU (b / 16) ≠ chCR := by
        have h := hexU_ge_48 (b / 16)
        change hexU (b / 16) ≠ 13
        omega
      have hhi_ne_lf : hexU (b / 16) ≠ chLF := by
        have h := hexU_ge_48 (b / 16)
        change hexU (b / 16) ≠ 10
        omega
      have hnotcrlf : ¬ (hexU (b / 16) = chCR ∨ hexU (b / 16) = chLF) := by
        intro h; rcases h with h | h
        · exact hhi_ne_cr h
        · exact hhi_ne_lf h
      cases rest with
      | nil =>
          simp [decodeSpanFuel, chEq, hexVal_hexU (b / 16) hhi,
            hexVal_hexU (b % 16) hlo, hnotcrlf, hdecomp]
      | cons r rs =>
          cases rs with
          | nil =>
              simp [decodeSpanFuel, chEq, hexVal_hexU (b / 16) hhi,
                hexVal_hexU (b % 16) hlo, hnotcrlf, hdecomp]
          | cons s ss =>
              simp [decodeSpanFuel, chEq, hexVal_hexU (b / 16) hhi,
                hexVal_hexU (b % 16) hlo, hnotcrlf, hdecomp]

def tcat : List (Str × Nat) → Str
  | [] => []
  | p :: ps => p.1 ++ tcat ps

def tbytes : List (Str × Nat) → Str
  | [] => []
  | p :: ps => p.2 :: tbytes ps

def toksOK (ts : List (Str × Nat)) : Prop :=
  ∀ p ∈ ts, TokenOK p.1 p.2

theorem tcat_append_snoc (ts : List (Str × Nat)) (p : Str × Nat) :
    tcat (ts ++ [p]) = tcat ts ++ p.1 := by
  induction ts with
  | nil => simp [tcat]
  | cons q qs ih =>
      simp only [List.cons_append, tcat]
      rw [ih, List.append_assoc]

theorem tbytes_append_snoc (ts : List (Str × Nat)) (p : Str × Nat) :
    tbytes (ts ++ [p]) = tbytes ts ++ [p.2] := by
  induction ts with
  | nil => simp [tbytes]
  | cons q qs ih =>
      simp only [List.cons_append, tbytes]
      rw [ih]

theorem tcat_eq_nil_iff (ts : List (Str × Nat)) (hOK : toksOK ts) :
    tcat ts = [] ↔ ts = [] := by
  constructor
  · cases ts with
    | nil => intro _; rfl
    | cons p ps =>
        intro h
        have hp : TokenOK p.1 p.2 := hOK p (by simp)
        have hne := tokenOK_nonempty p.1 p.2 hp
        simp only [tcat] at h
        cases h1 : p.1 with
        | nil => exact absurd h1 hne
        | cons c cs =>
            simp only [h1, List.cons_append] at h
            cases h
  · intro h; subst h; rfl

theorem decodeSpanFuel_tokens_ge (ts : List (Str × Nat)) (hOK : toksOK ts)
    (F : Nat) (hF : (tcat ts).length + 1 ≤ F) :
    decodeSpanFuel F (tcat ts) = some (tbytes ts) := by
  induction ts generalizing F with
  | nil =>
      cases F with
      | zero => simp [tcat] at hF
      | succ F => simp [tcat, tbytes, decodeSpanFuel]
  | cons p rest ih =>
      rcases p with ⟨tok, b⟩
      have hhead : TokenOK tok b := hOK (tok, b) (by simp)
      have hrestOK : toksOK rest := fun q hq => hOK q (by simp [hq])
      have htokpos : 1 ≤ tok.length := tokenOK_length tok b hhead
      cases F with
      | zero => simp [tcat] at hF
      | succ F' =>
          have hlen : (tcat ((tok, b) :: rest)).length =
              tok.length + (tcat rest).length := by
            simp [tcat, List.length_append]
          rw [hlen] at hF
          have hFpos : 1 ≤ F' := by omega
          have hFrest : (tcat rest).length + 1 ≤ F' := by omega
          simp only [tcat, tbytes]
          rw [decodeSpanFuel_token tok b F' (tcat rest) hhead hFpos]
          rw [ih hrestOK F' hFrest]

theorem decodeSpan_tcat (ts : List (Str × Nat)) (hOK : toksOK ts) :
    decodeSpan (tcat ts) = some (tbytes ts) :=
  decodeSpanFuel_tokens_ge ts hOK ((tcat ts).length + 1) (Nat.le_refl _)

theorem isWS_chLF_true : isWS chLF = true := by decide
theorem isWS_chCR_true : isWS chCR = true := by decide
theorem isWS_chEq_false : isWS chEq = false := by decide

theorem getLast?_append_single (a : Str) (c : Nat) :
    (a ++ [c]).getLast? = some c := by
  rw [List.getLast?_append]
  simp

theorem splitPhysicalAux_prepend_lf (cur w rest : Str) (h : chLF ∉ w) :
    splitPhysicalAux cur (w ++ chLF :: rest) =
      (cur.reverse ++ w ++ [chLF]) :: splitPhysicalAux [] rest := by
  induction w generalizing cur with
  | nil =>
      simp only [List.nil_append]
      have hstep : splitPhysicalAux cur (chLF :: rest) =
          ((chLF :: cur).reverse) :: splitPhysicalAux [] rest := by
        rw [splitPhysicalAux.eq_2]
        simp
      rw [hstep]
      simp [List.reverse_cons, List.append_assoc]
  | cons c cs ih =>
      have hc : c ≠ chLF := fun e => h (by simp [e])
      have hcs : chLF ∉ cs := fun hm => h (by simp [hm])
      simp only [List.cons_append]
      have hstep : splitPhysicalAux cur (c :: (cs ++ chLF :: rest)) =
          splitPhysicalAux (c :: cur) (cs ++ chLF :: rest) := by
        rw [splitPhysicalAux.eq_2]
        rw [if_neg hc]
      rw [hstep, ih (c :: cur) hcs]
      simp [List.reverse_cons, List.append_assoc]

theorem splitPhysical_prepend_lf (w rest : Str) (h : chLF ∉ w) :
    splitPhysical (w ++ chLF :: rest) =
      (w ++ [chLF]) :: splitPhysical rest := by
  unfold splitPhysical
  have hw := splitPhysicalAux_prepend_lf [] w rest h
  simpa using hw

theorem splitPhysicalAux_of_no_lf (cur s : Str) (h : chLF ∉ s) :
    splitPhysicalAux cur s =
      if cur = [] ∧ s = [] then [] else [cur.reverse ++ s] := by
  induction s generalizing cur with
  | nil =>
      rw [splitPhysicalAux.eq_1]
      by_cases hc : cur = []
      · simp [hc]
      · simp [hc]
  | cons c cs ih =>
      have hc : c ≠ chLF := fun e => h (by simp [e])
      have hcs : chLF ∉ cs := fun hm => h (by simp [hm])
      have hstep : splitPhysicalAux cur (c :: cs) =
          splitPhysicalAux (c :: cur) cs := by
        rw [splitPhysicalAux.eq_2]
        rw [if_neg hc]
      rw [hstep, ih (c :: cur) hcs]
      have hne1 : (c :: cur) ≠ [] := by simp
      have hne2 : (c :: cs) ≠ [] := by simp
      have hne3 : ¬ (cur = [] ∧ c :: cs = []) := by simp
      simp only [hne1, hne3, hne2, ↓reduceIte, false_and]
      simp [List.reverse_cons, List.append_assoc]

theorem splitPhysical_of_no_lf (s : Str) (h : chLF ∉ s) :
    splitPhysical s = if s = [] then [] else [s] := by
  unfold splitPhysical
  rw [splitPhysicalAux_of_no_lf [] s h]
  by_cases hs : s = []
  · simp [hs]
  · simp [hs]

theorem trimR_append_lf_of_tailOK (w : Str) (h : TailOK w) :
    trimR (w ++ [chLF]) = w := by
  have hhead : HeadOK w.reverse := (headOK_reverse_iff w).mpr h
  unfold trimR
  have hrev : (w ++ [chLF]).reverse = chLF :: w.reverse := by
    simp
  rw [hrev]
  unfold trimL
  simp only [isWS_chLF_true, ↓reduceIte]
  rw [trimL_eq_self_of_headOK w.reverse hhead]
  simp

theorem endsCRLF_append_false_of_tailOK (w : Str) (h : TailOK w) :
    endsCRLF (w ++ [chLF]) = false := by
  rcases h with rfl | ⟨a, c, rfl, hc⟩
  · simp [endsCRLF]
  · have hc_cr : c ≠ chCR := by
      intro h'
      subst h'
      have hcr : isWS chCR = true := by decide
      rw [hcr] at hc
      cases hc
    have hrev : (a ++ [c] ++ [chLF]).reverse = chLF :: c :: a.reverse := by
      simp [List.reverse_append]
    unfold endsCRLF
    rw [hrev]
    simp [hc_cr]

theorem hasFinalLF_append_true (w : Str) : hasFinalLF (w ++ [chLF]) = true := by
  unfold hasFinalLF
  simp

theorem hasFinalLF_false_of_no_lf (w : Str) (h : chLF ∉ w) :
    hasFinalLF w = false := by
  unfold hasFinalLF
  cases hrev : w.reverse with
  | nil => rfl
  | cons c cs =>
      have hc : c ≠ chLF := by
        intro he
        have hm : c ∈ w.reverse := by rw [hrev]; simp
        rw [List.mem_reverse] at hm
        exact h (he ▸ hm)
      simp [hc]

theorem decodeLine_soft (w d : Str) (hdec : decodeSpan w = some d) :
    decodeLine (w ++ [chEq, chLF]) = some d := by
  unfold decodeLine
  dsimp only
  have htrim : trimR (w ++ [chEq, chLF]) = w ++ [chEq] := by
    unfold trimR
    have hrev : (w ++ [chEq, chLF]).reverse = chLF :: chEq :: w.reverse := by
      simp [List.reverse_append]
    rw [hrev]
    simp [trimL, isWS_chLF_true, isWS_chEq_false]
  have hlast : (w ++ [chEq]).getLast? = some chEq := getLast?_append_single w chEq
  rw [htrim, if_pos hlast]
  have hsoft : softAfterOK (w ++ [chEq, chLF]) (w ++ [chEq]) = true := by
    have hd : (w ++ [chEq, chLF]).drop (w ++ [chEq]).length = [chLF] := by
      have hEq : (w ++ [chEq, chLF]) = (w ++ [chEq]) ++ [chLF] := by simp
      rw [hEq]
      exact List.drop_left
    unfold softAfterOK
    dsimp only
    rw [hd]
    have hsp : stripSpTab [chLF] = [chLF] := by decide
    rw [hsp]
    have hsl : startsLF [chLF] = true := by decide
    rw [hsl]
    simp
  rw [if_pos hsoft]
  have htake : (w ++ [chEq]).take ((w ++ [chEq]).length - 1) = w := by
    have hlenT : (w ++ [chEq]).length - 1 = w.length := by simp
    rw [hlenT]
    have ht := List.take_append_of_le_length (l₁ := w) (l₂ := [chEq])
      (i := w.length) (Nat.le_refl w.length)
    rw [ht, List.take_length]
  simp only [htake, hdec]

theorem decodeLine_lf (w d : Str) (hdec : decodeSpan w = some d)
    (htail : TailOK w) (hne : w.getLast? ≠ some chEq) :
    decodeLine (w ++ [chLF]) = some (d ++ [chLF]) := by
  unfold decodeLine
  dsimp only
  have htrim : trimR (w ++ [chLF]) = w := trimR_append_lf_of_tailOK w htail
  rw [htrim]
  rw [if_neg hne]
  have hfin := hasFinalLF_append_true w
  have hcr := endsCRLF_append_false_of_tailOK w htail
  simp only [hfin, hcr, hdec, Bool.false_eq_true, ↓reduceIte]

theorem decodeLine_final (w d : Str) (hdec : decodeSpan w = some d)
    (htail : TailOK w) (hne : w.getLast? ≠ some chEq)
    (hnolf : chLF ∉ w) :
    decodeLine w = some d := by
  unfold decodeLine
  dsimp only
  have htrim : trimR w = w := trimR_eq_self_of_tailOK w htail
  rw [htrim]
  rw [if_neg hne]
  have hfin := hasFinalLF_false_of_no_lf w hnolf
  simp only [hdec, hfin, Bool.false_eq_true, ↓reduceIte]

theorem needsEncode_false_lit (binary : Bool) (b : Nat) (cs : Str)
    (h : needsEncode binary b cs = false) :
    b = chTab ∨ (32 ≤ b ∧ b ≤ 126 ∧ b ≠ chEq) := by
  unfold needsEncode at h
  dsimp only at h
  by_cases hcond : binary = true ∧ b = chTab ∧
      ¬ ((b = chSpace ∨ b = chTab) ∧ atLineEnd cs = true)
  · rw [if_pos hcond] at h
    exact Or.inl hcond.2.1
  · rw [if_neg hcond] at h
    have hP : ¬ ((b = chSpace ∨ b = chTab) ∧ atLineEnd cs = true ∨
        b = chEq ∨ b < 32 ∨ 127 ≤ b) := by
      intro hp
      have htrue : decide ((b = chSpace ∨ b = chTab) ∧ atLineEnd cs = true ∨
          b = chEq ∨ b < 32 ∨ 127 ≤ b) = true := decide_eq_true hp
      rw [htrue] at h
      cases h
    have hneEq : b ≠ chEq := fun e => hP (Or.inr (Or.inl e))
    have hlt : ¬ b < 32 := fun e => hP (Or.inr (Or.inr (Or.inl e)))
    have hge : ¬ 127 ≤ b := fun e => hP (Or.inr (Or.inr (Or.inr e)))
    by_cases htab : b = chTab
    · exact Or.inl htab
    · right
      have hne61 : b ≠ 61 := by simpa [chEq] using hneEq
      exact ⟨by omega, by omega, hneEq⟩

theorem isWS_false_of_ge_33 (c : Nat) (h : 33 ≤ c) : isWS c = false := by
  unfold isWS
  have h1 : ¬ c = 32 := by omega
  have h2 : ¬ c = 9 := by omega
  have h3 : ¬ c = 13 := by omega
  have h4 : ¬ c = 10 := by omega
  simp [h1, h2, h3, h4]

theorem needsEncode_false_tail (binary : Bool) (b : Nat) (cs : Str)
    (h : needsEncode binary b cs = false) (hat : atLineEnd cs = true)
    (hbne : b ≠ chLF) :
    isWS b = false ∧ b ≠ chEq := by
  rcases needsEncode_false_lit binary b cs h with rfl | ⟨h32, h126, hne⟩
  · exfalso
    have htr : ((chTab = chSpace ∨ chTab = chTab) ∧ atLineEnd cs = true) := by
      constructor
      · exact Or.inr rfl
      · exact hat
    unfold needsEncode at h
    dsimp only at h
    have hcond : ¬ (binary = true ∧ chTab = chTab ∧
        ¬ ((chTab = chSpace ∨ chTab = chTab) ∧ atLineEnd cs = true)) := by
      intro hc
      exact hc.2.2 htr
    rw [if_neg hcond] at h
    have htrue : decide ((chTab = chSpace ∨ chTab = chTab) ∧ atLineEnd cs = true ∨
        chTab = chEq ∨ chTab < 32 ∨ 127 ≤ chTab) = true := by
      apply decide_eq_true
      exact Or.inl htr
    rw [htrue] at h
    cases h
  · constructor
    · have h33 : 33 ≤ b := by
        have hne32 : b ≠ chSpace := by
          intro hsp
          subst hsp
          have htr : ((chSpace = chSpace ∨ chSpace = chTab) ∧ atLineEnd cs = true) := by
            constructor
            · exact Or.inl rfl
            · exact hat
          unfold needsEncode at h
          dsimp only at h
          have hcond : ¬ (binary = true ∧ chSpace = chTab ∧
              ¬ ((chSpace = chSpace ∨ chSpace = chTab) ∧ atLineEnd cs = true)) := by
            intro hc
            exact hc.2.2 htr
          rw [if_neg hcond] at h
          have htrue : decide ((chSpace = chSpace ∨ chSpace = chTab) ∧ atLineEnd cs = true ∨
              chSpace = chEq ∨ chSpace < 32 ∨ 127 ≤ chSpace) = true := by
            apply decide_eq_true
            exact Or.inl htr
          rw [htrue] at h
          cases h
        have hne32' : b ≠ 32 := by simpa [chSpace] using hne32
        omega
      exact isWS_false_of_ge_33 b h33
    · exact hne

def encTok (binary : Bool) (b : Nat) (cs : Str) : Str :=
  if b = chLF then []
  else if needsEncode binary b cs = true then
    [chEq, hexU (b / 16), hexU (b % 16)]
  else [b]

theorem encTok_tokenOK (binary : Bool) (b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hb256 : b < 256) :
    TokenOK (encTok binary b cs) b := by
  unfold encTok
  rw [if_neg hbne]
  by_cases hn : needsEncode binary b cs = true
  · simp only [hn, ↓reduceIte]
    exact Or.inr ⟨hb256, rfl⟩
  · have hf : needsEncode binary b cs = false := by
      cases hh : needsEncode binary b cs <;> simp_all
    simp only [hf, Bool.false_eq_true, ↓reduceIte]
    exact Or.inl ⟨rfl, needsEncode_false_lit binary b cs hf⟩

theorem encTok_tail (binary : Bool) (b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hat : atLineEnd cs = true) :
    ∃ a c, encTok binary b cs = a ++ [c] ∧ isWS c = false ∧ c ≠ chEq := by
  unfold encTok
  rw [if_neg hbne]
  by_cases hn : needsEncode binary b cs = true
  · simp only [hn, ↓reduceIte]
    refine ⟨[chEq, hexU (b / 16)], hexU (b % 16), ?_, ?_, hexU_ne_eq _⟩
    · simp
    · have h := hexU_ge_48 (b % 16)
      exact isWS_false_of_ge_33 _ (by omega)
  · have hf : needsEncode binary b cs = false := by
      cases hh : needsEncode binary b cs <;> simp_all
    simp only [hf, Bool.false_eq_true, ↓reduceIte]
    obtain ⟨hws, hne⟩ := needsEncode_false_tail binary b cs hf hat hbne
    exact ⟨[], b, by simp, hws, hne⟩

theorem tokenOK_no_lf (tok : Str) (b : Nat) (h : TokenOK tok b) :
    chLF ∉ tok := by
  rcases h with ⟨rfl, hlit⟩ | ⟨_, rfl⟩
  · intro hm
    simp only [List.mem_singleton] at hm
    rcases hlit with htab | ⟨h32, _, _⟩
    · rw [htab] at hm
      change chLF = chTab at hm
      exact absurd hm (by decide)
    · have hch : chLF = 10 := rfl
      rw [hch] at hm
      omega
  · intro hm
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hm
    rcases hm with h | h | h
    · change chLF = chEq at h
      exact absurd h (by decide)
    · have hge := hexU_ge_48 (b / 16)
      have hch : chLF = 10 := rfl
      rw [hch] at h
      omega
    · have hge := hexU_ge_48 (b % 16)
      have hch : chLF = 10 := rfl
      rw [hch] at h
      omega

theorem encTok_no_lf (binary : Bool) (b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hb256 : b < 256) :
    chLF ∉ encTok binary b cs :=
  tokenOK_no_lf _ _ (encTok_tokenOK binary b cs hbne hb256)

theorem toksOK_append_single (ts : List (Str × Nat)) (p : Str × Nat)
    (hOK : toksOK ts) (hp : TokenOK p.1 p.2) : toksOK (ts ++ [p]) := by
  intro q hq
  rw [List.mem_append] at hq
  rcases hq with h | h
  · exact hOK q h
  · simp only [List.mem_singleton] at h
    subst h
    exact hp

theorem toksOK_single (p : Str × Nat) (hp : TokenOK p.1 p.2) : toksOK [p] := by
  intro q hq
  simp only [List.mem_singleton] at hq
  subst hq
  exact hp

theorem toksOK_no_lf_tcat (ts : List (Str × Nat)) (h : toksOK ts) :
    chLF ∉ tcat ts := by
  induction ts with
  | nil => simp [tcat]
  | cons p ps ih =>
      have hp := h p (by simp)
      have hps : toksOK ps := fun q hq => h q (by simp [hq])
      simp only [tcat]
      intro hm
      rw [List.mem_append] at hm
      rcases hm with h1 | h2
      · exact tokenOK_no_lf p.1 p.2 hp h1
      · exact ih hps h2

theorem atLineEnd_of_nil_or_head_lf (cs : Str)
    (h : cs = [] ∨ cs.head? = some chLF) : atLineEnd cs = true := by
  rcases h with rfl | hh
  · rfl
  · cases cs with
    | nil => simp at hh
    | cons c d =>
        have hc : c = chLF := by simpa using hh
        subst hc
        unfold atLineEnd
        simp

theorem tailOK_append_of_last (base tok a : Str) (c : Nat)
    (htok : tok = a ++ [c]) (hws : isWS c = false) (hne : c ≠ chEq) :
    TailOK (base ++ tok) ∧ (base ++ tok).getLast? ≠ some chEq := by
  constructor
  · right
    refine ⟨base ++ a, c, ?_, hws⟩
    rw [htok, List.append_assoc]
  · rw [htok, ← List.append_assoc, getLast?_append_single]
    intro h
    injection h with hc
    exact hne hc

theorem qpEncodeAux_lf_cons (binary : Bool) (lineLen : Nat) (cs : Str) :
    qpEncodeAux binary lineLen (chLF :: cs) =
      chLF :: qpEncodeAux binary 0 cs := by
  rw [qpEncodeAux.eq_2]
  simp

theorem qpEncodeAux_escape_wrap (binary : Bool) (lineLen b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hn : needsEncode binary b cs = true)
    (hw : 75 < lineLen + 3) :
    qpEncodeAux binary lineLen (b :: cs) =
      [chEq, chLF, chEq, hexU (b / 16), hexU (b % 16)] ++
        qpEncodeAux binary 3 cs := by
  rw [qpEncodeAux.eq_2]
  rw [if_neg hbne]
  simp [hn, hw]

theorem qpEncodeAux_escape_nowrap (binary : Bool) (lineLen b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hn : needsEncode binary b cs = true)
    (hw : ¬ 75 < lineLen + 3) :
    qpEncodeAux binary lineLen (b :: cs) =
      [chEq, hexU (b / 16), hexU (b % 16)] ++ qpEncodeAux binary (lineLen + 3) cs := by
  rw [qpEncodeAux.eq_2]
  rw [if_neg hbne]
  simp [hn, hw]

theorem qpEncodeAux_lit_wrap (binary : Bool) (lineLen b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hf : needsEncode binary b cs = false)
    (hw : 75 < lineLen + 1) :
    qpEncodeAux binary lineLen (b :: cs) =
      [chEq, chLF, b] ++ qpEncodeAux binary 1 cs := by
  rw [qpEncodeAux.eq_2]
  rw [if_neg hbne]
  have hnf : ¬ (needsEncode binary b cs = true) := by rw [hf]; decide
  simp [hnf, hw]

theorem qpEncodeAux_lit_nowrap (binary : Bool) (lineLen b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hf : needsEncode binary b cs = false)
    (hw : ¬ 75 < lineLen + 1) :
    qpEncodeAux binary lineLen (b :: cs) =
      [b] ++ qpEncodeAux binary (lineLen + 1) cs := by
  rw [qpEncodeAux.eq_2]
  rw [if_neg hbne]
  have hnf : ¬ (needsEncode binary b cs = true) := by rw [hf]; decide
  simp [hnf, hw]

theorem encTok_escape (binary : Bool) (b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hn : needsEncode binary b cs = true) :
    encTok binary b cs = [chEq, hexU (b / 16), hexU (b % 16)] := by
  unfold encTok
  rw [if_neg hbne]
  simp [hn]

theorem encTok_lit (binary : Bool) (b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hf : needsEncode binary b cs = false) :
    encTok binary b cs = [b] := by
  unfold encTok
  rw [if_neg hbne]
  have hnf : ¬ (needsEncode binary b cs = true) := by rw [hf]; decide
  simp [hnf]

def concatStrs : List Str → Str
  | [] => []
  | s :: ss => s ++ concatStrs ss

theorem qpDecodeLines_cons_some (line : Str) (rest : List Str) (out tailOut : Str)
    (h1 : decodeLine line = some out) (h2 : qpDecodeLines rest = some tailOut) :
    qpDecodeLines (line :: rest) = some (out ++ tailOut) := by
  rw [qpDecodeLines.eq_2, h1, h2]

theorem qpDecodeLines_pairs (ps : List (Str × Str))
    (h : ∀ p ∈ ps, decodeLine p.1 = some p.2) :
    qpDecodeLines (ps.map (fun p => p.1)) = some (concatStrs (ps.map (fun p => p.2))) := by
  induction ps with
  | nil =>
      rw [List.map_nil, qpDecodeLines.eq_1]
      rfl
  | cons p ps ih =>
      have hp : decodeLine p.1 = some p.2 := h p (by simp)
      have hps : ∀ q ∈ ps, decodeLine q.1 = some q.2 :=
        fun q hq => h q (by simp [hq])
      simp only [List.map_cons]
      rw [qpDecodeLines_cons_some p.1 (ps.map (fun p => p.1)) p.2
        (concatStrs (ps.map (fun p => p.2))) hp (ih hps)]
      rfl

theorem qpDecodeLines_pairs_final (ps : List (Str × Str)) (last dlast : Str)
    (hps : ∀ p ∈ ps, decodeLine p.1 = some p.2)
    (hlast : decodeLine last = some dlast) :
    qpDecodeLines (ps.map (fun p => p.1) ++ [last]) =
      some (concatStrs (ps.map (fun p => p.2)) ++ dlast) := by
  induction ps with
  | nil =>
      simp only [List.map_nil, List.nil_append]
      rw [qpDecodeLines_cons_some last [] dlast [] hlast qpDecodeLines.eq_1]
      simp [concatStrs]
  | cons p ps ih =>
      have hp : decodeLine p.1 = some p.2 := hps p (by simp)
      have hps' : ∀ q ∈ ps, decodeLine q.1 = some q.2 :=
        fun q hq => hps q (by simp [hq])
      simp only [List.map_cons, List.cons_append]
      rw [qpDecodeLines_cons_some p.1 (ps.map (fun p => p.1) ++ [last]) p.2
        (concatStrs (ps.map (fun p => p.2)) ++ dlast) hp (ih hps')]
      simp [concatStrs, List.append_assoc]

structure EncOut where
  lines : List (Str × Str)
  cur : List (Str × Nat)

def encDec (binary : Bool) : List (Str × Nat) → Str → EncOut
  | curToks, [] => { lines := [], cur := curToks }
  | curToks, b :: cs =>
      let lineLen := (tcat curToks).length
      if b = chLF then
        let r := encDec binary [] cs
        { lines := (tcat curToks ++ [chLF], tbytes curToks ++ [chLF]) :: r.lines
          cur := r.cur }
      else
        let tok : Str × Nat := (encTok binary b cs, b)
        if needsEncode binary b cs = true then
          if 75 < lineLen + 3 then
            let r := encDec binary [tok] cs
            { lines := (tcat curToks ++ [chEq, chLF], tbytes curToks) :: r.lines
              cur := r.cur }
          else
            encDec binary (curToks ++ [tok]) cs
        else
          if 75 < lineLen + 1 then
            let r := encDec binary [tok] cs
            { lines := (tcat curToks ++ [chEq, chLF], tbytes curToks) :: r.lines
              cur := r.cur }
          else
            encDec binary (curToks ++ [tok]) cs

theorem decodeSpan_escape_example :
    decodeSpan [chEq, 51, 68] = some [chEq] := by decide

theorem decodeSpan_truncated_eq : decodeSpan [chEq] = none := by decide

theorem decodeSpan_trailing_nonhex_literal :
    decodeSpan (strLit "=A") = some (strLit "=A") ∧
      decodeSpan (strLit "=zz") = some (strLit "=zz") := by decide

theorem decodeSpan_bad_after_equals_literal :
    decodeSpan (strLit "=AG") = some (strLit "=AG") := by decide

theorem decodeSpan_leading_zero_hex :
    decodeSpan [chEq, 48, 48] = some [0] := by decide

theorem decodeSpan_control_rejected :
    decodeSpan [1] = none ∧ decodeSpan [127] = none := by decide

theorem decodeSpan_high_byte_accepted :
    decodeSpan [200] = some [200] := by decide

theorem qpDecode_nil : qpDecode [] = some [] := by decide

theorem qpDecode_soft_lf :
    qpDecode (strLit "a=\nb") = some (strLit "ab") := by decide

theorem qpDecode_soft_spaces :
    qpDecode (strLit "a=  \nb") = some (strLit "ab") := by decide

theorem qpDecode_soft_crlf :
    qpDecode (strLit "a=\r\nb") = some (strLit "ab") := by decide

theorem qpDecode_trailing_ws_trimmed :
    qpDecode (strLit "a \r\n") = some (strLit "a\r\n") ∧
      qpDecode (strLit "a\t\n") = some (strLit "a\n") := by decide

theorem qpDecode_preserves_raw_crlf :
    qpDecode (strLit "a\r\nb\nc") = some (strLit "a\r\nb\nc") := by decide

theorem qpDecode_eof_soft_equals :
    qpDecode (strLit "abc=") = some (strLit "abc") ∧
      qpDecode (strLit "=") = none ∧
      qpDecode (strLit "= ") = none := by decide

theorem qpDecode_invalid_control :
    qpDecode [1, chLF] = none := by decide

theorem qpDecode_high_byte :
    qpDecode [200, chLF] = some [200, chLF] := by decide

theorem qpDecode_cr_lone :
    qpDecode (strLit "a\rb") = some (strLit "a\rb") := by decide

theorem needsEncode_text_tab (cs : Str) :
    needsEncode false chTab cs = true := by
  unfold needsEncode
  by_cases ht : (chTab = chSpace ∨ chTab = chTab) ∧ atLineEnd cs
  · simp [ht]
  · simp [ht, chTab]

theorem needsEncode_binary_tab_mid (c : Nat) (cs : Str) (hc : c ≠ chLF) :
    needsEncode true chTab (c :: cs) = false := by
  unfold needsEncode atLineEnd
  have hne : c ≠ chLF := hc
  simp [chTab, hne]

theorem needsEncode_binary_tab_end :
    needsEncode true chTab [] = true := by decide

theorem needsEncode_trailing_space :
    needsEncode false chSpace [] = true ∧
      needsEncode false chSpace [65] = false := by decide

theorem qpEncode_binary_tab_mid :
    qpEncode true [chTab, 65] = [chTab, 65] := by decide

theorem qpEncode_binary_tab_trailing :
    qpEncode true [chTab] = [61, 48, 57] := by decide

theorem qpEncode_text_tab :
    qpEncode false [chTab] = [61, 48, 57] := by decide

theorem qpEncode_equals :
    qpEncode false [chEq] = [61, 51, 68] := by decide

theorem qpEncode_trailing_space :
    qpEncode false [chSpace] = [61, 50, 48] ∧
      qpEncode false [chSpace, 65] = [32, 65] := by decide

theorem qpEncode_wrap_escape :
    qpEncodeAux false 73 [chEq] = [61, 10, 61, 51, 68] := by decide

theorem qpEncode_wrap_literal :
    qpEncodeAux false 75 [65] = [61, 10, 65] := by decide

theorem qpEncode_cr_lone :
    qpEncode false [chCR] = [61, 48, 68] ∧
      qpDecode (qpEncode false [chCR]) = some [chCR] := by decide

theorem qpEncode_cr_followed_a :
    qpEncode false [chCR, 65] = [61, 48, 68, 65] ∧
      qpDecode (qpEncode false [chCR, 65]) = some [chCR, 65] := by decide

theorem qpEncodeAux_no_cr (binary : Bool) (lineLen : Nat) (s : Str) :
    chCR ∉ qpEncodeAux binary lineLen s := by
  induction s generalizing lineLen with
  | nil => simp [qpEncodeAux]
  | cons b cs ih =>
      unfold qpEncodeAux
      by_cases hlf : b = chLF
      · rw [if_pos hlf]
        intro hm
        rcases List.mem_cons.mp hm with h1 | h2
        · exact chCR_ne_lf h1
        · exact ih 0 h2
      · rw [if_neg hlf]
        have hcr_needs : needsEncode binary chCR cs = true := by
          unfold needsEncode
          have ht : ¬ ((chCR = chSpace ∨ chCR = chTab) ∧ atLineEnd cs) := by
            intro h; rcases h.1 with hh | hh <;> simp [chCR, chSpace, chTab] at hh
          simp [ht, chCR, chSpace, chTab, chEq]
        by_cases hneeds : needsEncode binary b cs = true
        · rw [if_pos hneeds]
          by_cases hwrap : 75 < lineLen + 3
          · rw [if_pos hwrap]
            intro hm
            simp [List.mem_cons, chCR_ne_eq, chCR_ne_hexU, chCR_ne_lf,
              ih 3] at hm
          · rw [if_neg hwrap]
            intro hm
            simp [List.mem_cons, chCR_ne_eq, chCR_ne_hexU, ih (lineLen + 3)] at hm
        · rw [if_neg hneeds]
          by_cases hwrap : 75 < lineLen + 1
          · rw [if_pos hwrap]
            intro hm
            rcases List.mem_cons.mp hm with h1 | h2
            · exact chCR_ne_eq h1
            · rcases List.mem_cons.mp h2 with h2a | h2b
              · exact chCR_ne_lf h2a
              · rcases List.mem_cons.mp h2b with h2b1 | h2b2
                · exfalso
                  apply hneeds
                  rw [← h2b1]
                  exact hcr_needs
                · exact ih 1 h2b2
          · rw [if_neg hwrap]
            intro hm
            rcases List.mem_cons.mp hm with h1 | h2
            · exfalso
              apply hneeds
              rw [← h1]
              exact hcr_needs
            · exact ih (lineLen + 1) h2

theorem qpEncode_no_cr (binary : Bool) (s : Str) :
    chCR ∉ qpEncode binary s :=
  qpEncodeAux_no_cr binary 0 s


theorem splitPhysical_soft_prepend (w x : Str) (h : chLF ∉ w) :
    splitPhysical (w ++ ([chEq, chLF] ++ x)) =
      (w ++ [chEq, chLF]) :: splitPhysical x := by
  have hw : chLF ∉ w ++ [chEq] := by
    intro hm
    rw [List.mem_append] at hm
    rcases hm with h1 | h2
    · exact h h1
    · simp only [List.mem_singleton] at h2
      exact (by decide : chLF ≠ chEq) h2
  have hh := splitPhysical_prepend_lf (w ++ [chEq]) x hw
  simpa [List.append_assoc] using hh

theorem encDec_lf_eq (binary : Bool) (curToks : List (Str × Nat)) (cs : Str) :
    encDec binary curToks (chLF :: cs) =
      { lines := (tcat curToks ++ [chLF], tbytes curToks ++ [chLF]) ::
          (encDec binary [] cs).lines,
        cur := (encDec binary [] cs).cur } := by
  rw [encDec.eq_2]
  simp

theorem encDec_escape_wrap_eq (binary : Bool) (curToks : List (Str × Nat))
    (b : Nat) (cs : Str) (hbne : b ≠ chLF)
    (hn : needsEncode binary b cs = true)
    (hw : 75 < (tcat curToks).length + 3) :
    encDec binary curToks (b :: cs) =
      { lines := (tcat curToks ++ [chEq, chLF], tbytes curToks) ::
          (encDec binary [(encTok binary b cs, b)] cs).lines,
        cur := (encDec binary [(encTok binary b cs, b)] cs).cur } := by
  rw [encDec.eq_2]
  try dsimp only
  rw [if_neg hbne]
  rw [if_pos hn]
  try dsimp only
  rw [if_pos hw]

theorem encDec_escape_nowrap_eq (binary : Bool) (curToks : List (Str × Nat))
    (b : Nat) (cs : Str) (hbne : b ≠ chLF)
    (hn : needsEncode binary b cs = true)
    (hw : ¬ 75 < (tcat curToks).length + 3) :
    encDec binary curToks (b :: cs) =
      encDec binary (curToks ++ [(encTok binary b cs, b)]) cs := by
  rw [encDec.eq_2]
  try dsimp only
  rw [if_neg hbne]
  rw [if_pos hn]
  try dsimp only
  rw [if_neg hw]

theorem encDec_lit_wrap_eq (binary : Bool) (curToks : List (Str × Nat))
    (b : Nat) (cs : Str) (hbne : b ≠ chLF)
    (hf : needsEncode binary b cs = false)
    (hw : 75 < (tcat curToks).length + 1) :
    encDec binary curToks (b :: cs) =
      { lines := (tcat curToks ++ [chEq, chLF], tbytes curToks) ::
          (encDec binary [(encTok binary b cs, b)] cs).lines,
        cur := (encDec binary [(encTok binary b cs, b)] cs).cur } := by
  rw [encDec.eq_2]
  try dsimp only
  rw [if_neg hbne]
  have hnf : ¬ (needsEncode binary b cs = true) := by rw [hf]; decide
  rw [if_neg hnf]
  try dsimp only
  rw [if_pos hw]

theorem encDec_lit_nowrap_eq (binary : Bool) (curToks : List (Str × Nat))
    (b : Nat) (cs : Str) (hbne : b ≠ chLF)
    (hf : needsEncode binary b cs = false)
    (hw : ¬ 75 < (tcat curToks).length + 1) :
    encDec binary curToks (b :: cs) =
      encDec binary (curToks ++ [(encTok binary b cs, b)]) cs := by
  rw [encDec.eq_2]
  try dsimp only
  rw [if_neg hbne]
  have hnf : ¬ (needsEncode binary b cs = true) := by rw [hf]; decide
  rw [if_neg hnf]
  try dsimp only
  rw [if_neg hw]

theorem token_tail_single (binary : Bool) (b : Nat) (cs : Str)
    (hbne : b ≠ chLF) (hcs : cs = [] ∨ cs.head? = some chLF) :
    TailOK (tcat [(encTok binary b cs, b)]) ∧
      (tcat [(encTok binary b cs, b)]).getLast? ≠ some chEq := by
  have hat : atLineEnd cs = true := atLineEnd_of_nil_or_head_lf cs hcs
  obtain ⟨a, c, htokEq, hws, hne⟩ := encTok_tail binary b cs hbne hat
  have hbase := tailOK_append_of_last [] (encTok binary b cs) a c htokEq hws hne
  simpa [tcat] using hbase

theorem token_tail_appendToks (curToks : List (Str × Nat)) (binary : Bool)
    (b : Nat) (cs : Str) (hbne : b ≠ chLF)
    (hcs : cs = [] ∨ cs.head? = some chLF) :
    TailOK (tcat (curToks ++ [(encTok binary b cs, b)])) ∧
      (tcat (curToks ++ [(encTok binary b cs, b)])).getLast? ≠ some chEq := by
  have hat : atLineEnd cs = true := atLineEnd_of_nil_or_head_lf cs hcs
  obtain ⟨a, c, htokEq, hws, hne⟩ := encTok_tail binary b cs hbne hat
  have hbase := tailOK_append_of_last (tcat curToks) (encTok binary b cs) a c htokEq hws hne
  have hcat : tcat (curToks ++ [(encTok binary b cs, b)]) =
      tcat curToks ++ encTok binary b cs := by
    simpa using tcat_append_snoc curToks (encTok binary b cs, b)
  rw [hcat]
  exact hbase

theorem encDec_spec (binary : Bool) :
    ∀ (curToks : List (Str × Nat)) (s : Str),
      toksOK curToks →
      (∀ b ∈ s, b < 256) →
      ((s = [] ∨ s.head? = some chLF) →
        TailOK (tcat curToks) ∧ (tcat curToks).getLast? ≠ some chEq) →
      splitPhysical (tcat curToks ++ qpEncodeAux binary (tcat curToks).length s) =
        (encDec binary curToks s).lines.map (fun p => p.1) ++
          (if tcat (encDec binary curToks s).cur = [] then []
            else [tcat (encDec binary curToks s).cur]) ∧
      (∀ p ∈ (encDec binary curToks s).lines, decodeLine p.1 = some p.2) ∧
      toksOK (encDec binary curToks s).cur ∧
      (TailOK (tcat (encDec binary curToks s).cur) ∧
        (tcat (encDec binary curToks s).cur).getLast? ≠ some chEq) ∧
      concatStrs ((encDec binary curToks s).lines.map (fun p => p.2)) ++
        tbytes (encDec binary curToks s).cur = tbytes curToks ++ s := by
  intro curToks s
  induction s generalizing curToks with
  | nil =>
      intro hOK hBytes hEnd
      rw [encDec.eq_1]
      simp only [qpEncodeAux, List.append_nil, List.map_nil, List.nil_append]
      refine ⟨?_, ?_, hOK, hEnd (Or.inl rfl), ?_⟩
      · exact splitPhysical_of_no_lf (tcat curToks) (toksOK_no_lf_tcat curToks hOK)
      · intro p hp
        simp at hp
      · simp [tbytes, concatStrs]
  | cons b cs ih =>
      intro hOK hBytes hEnd
      have hb256 : b < 256 := hBytes b (by simp)
      have hcsBytes : ∀ x ∈ cs, x < 256 := by
        intro x hx
        exact hBytes x (by simp [hx])
      by_cases hbne : b = chLF
      · subst b
        have hpre : TailOK (tcat curToks) ∧ (tcat curToks).getLast? ≠ some chEq :=
          hEnd (Or.inr rfl)
        have hOKempty : toksOK ([] : List (Str × Nat)) := by
          intro p hp; simp at hp
        have hEndEmpty : ((cs = [] ∨ cs.head? = some chLF) →
            TailOK (tcat ([] : List (Str × Nat))) ∧
              (tcat ([] : List (Str × Nat))).getLast? ≠ some chEq) := by
          intro _
          constructor <;> simp [tcat, TailOK]
        obtain ⟨hA0, hB0, hD0, hE0, hF0⟩ := ih [] hOKempty hcsBytes hEndEmpty
        have hA0' : splitPhysical (qpEncodeAux binary 0 cs) =
            (encDec binary [] cs).lines.map (fun p => p.1) ++
              (if tcat (encDec binary [] cs).cur = [] then []
                else [tcat (encDec binary [] cs).cur]) := by
          simpa [tcat] using hA0
        have hF0' : concatStrs ((encDec binary [] cs).lines.map (fun p => p.2)) ++
            tbytes (encDec binary [] cs).cur = cs := by
          simpa [tbytes] using hF0
        rw [encDec_lf_eq]
        refine ⟨?_, ?_, hD0, hE0, ?_⟩
        · rw [qpEncodeAux_lf_cons]
          rw [splitPhysical_prepend_lf (tcat curToks) (qpEncodeAux binary 0 cs)
            (toksOK_no_lf_tcat curToks hOK)]
          rw [hA0']
          simp [List.append_assoc]
        · intro p hp
          simp only [List.mem_cons] at hp
          rcases hp with rfl | hp
          · exact decodeLine_lf (tcat curToks) (tbytes curToks)
              (decodeSpan_tcat curToks hOK) hpre.1 hpre.2
          · exact hB0 p hp
        · simp [concatStrs, List.append_assoc, hF0']
      · have htokOK : TokenOK (encTok binary b cs) b :=
          encTok_tokenOK binary b cs hbne hb256
        by_cases hn : needsEncode binary b cs = true
        · by_cases hw : 75 < (tcat curToks).length + 3
          · have hOK' : toksOK ([(encTok binary b cs, b)] : List (Str × Nat)) :=
              toksOK_single (encTok binary b cs, b) htokOK
            have hEnd' := token_tail_single binary b cs hbne
            obtain ⟨hA1, hB1, hD1, hE1, hF1⟩ := ih [(encTok binary b cs, b)] hOK' hcsBytes hEnd'
            have henc : encTok binary b cs =
                [chEq, hexU (b / 16), hexU (b % 16)] :=
              encTok_escape binary b cs hbne hn
            have hA1' : splitPhysical (encTok binary b cs ++ qpEncodeAux binary 3 cs) =
                (encDec binary [(encTok binary b cs, b)] cs).lines.map (fun p => p.1) ++
                  (if tcat (encDec binary [(encTok binary b cs, b)] cs).cur = [] then []
                    else [tcat (encDec binary [(encTok binary b cs, b)] cs).cur]) := by
              simpa [tcat, henc] using hA1
            have hF1' : concatStrs ((encDec binary [(encTok binary b cs, b)] cs).lines.map (fun p => p.2)) ++
                tbytes (encDec binary [(encTok binary b cs, b)] cs).cur = b :: cs := by
              simpa [tbytes] using hF1
            rw [encDec_escape_wrap_eq binary curToks b cs hbne hn hw]
            refine ⟨?_, ?_, hD1, hE1, ?_⟩
            · rw [qpEncodeAux_escape_wrap binary (tcat curToks).length b cs hbne hn hw]
              have haux : [chEq, chLF, chEq, hexU (b / 16), hexU (b % 16)] ++
                  qpEncodeAux binary 3 cs =
                  [chEq, chLF] ++ (encTok binary b cs ++ qpEncodeAux binary 3 cs) := by
                rw [henc]
                simp [List.append_assoc]
              rw [haux]
              rw [splitPhysical_soft_prepend (tcat curToks)
                (encTok binary b cs ++ qpEncodeAux binary 3 cs)
                (toksOK_no_lf_tcat curToks hOK)]
              rw [hA1']
              simp [List.append_assoc]
            · intro p hp
              simp only [List.mem_cons] at hp
              rcases hp with rfl | hp
              · exact decodeLine_soft (tcat curToks) (tbytes curToks)
                  (decodeSpan_tcat curToks hOK)
              · exact hB1 p hp
            · simp [concatStrs, List.append_assoc, hF1']
          · have hOK' : toksOK (curToks ++ [(encTok binary b cs, b)]) :=
              toksOK_append_single curToks (encTok binary b cs, b) hOK htokOK
            have hEnd' := token_tail_appendToks curToks binary b cs hbne
            obtain ⟨hA1, hB1, hD1, hE1, hF1⟩ :=
              ih (curToks ++ [(encTok binary b cs, b)]) hOK' hcsBytes hEnd'
            have henc : encTok binary b cs =
                [chEq, hexU (b / 16), hexU (b % 16)] :=
              encTok_escape binary b cs hbne hn
            have hcat : tcat (curToks ++ [(encTok binary b cs, b)]) =
                tcat curToks ++ encTok binary b cs := by
              simpa using tcat_append_snoc curToks (encTok binary b cs, b)
            have hlen : (tcat (curToks ++ [(encTok binary b cs, b)])).length =
                (tcat curToks).length + 3 := by
              rw [hcat, henc]
              simp [List.length_append]
            have hF1' : concatStrs ((encDec binary (curToks ++ [(encTok binary b cs, b)]) cs).lines.map (fun p => p.2)) ++
                tbytes (encDec binary (curToks ++ [(encTok binary b cs, b)]) cs).cur =
                tbytes curToks ++ (b :: cs) := by
              simpa [tbytes_append_snoc, List.append_assoc] using hF1
            rw [encDec_escape_nowrap_eq binary curToks b cs hbne hn hw]
            refine ⟨?_, ?_, hD1, hE1, ?_⟩
            · rw [qpEncodeAux_escape_nowrap binary (tcat curToks).length b cs hbne hn hw]
              rw [← List.append_assoc, ← henc, ← hcat, ← hlen]
              exact hA1
            · exact hB1
            · exact hF1'
        · have hf : needsEncode binary b cs = false := by
            cases hh : needsEncode binary b cs <;> simp_all
          by_cases hw : 75 < (tcat curToks).length + 1
          · have hOK' : toksOK ([(encTok binary b cs, b)] : List (Str × Nat)) :=
              toksOK_single (encTok binary b cs, b) htokOK
            have hEnd' := token_tail_single binary b cs hbne
            obtain ⟨hA1, hB1, hD1, hE1, hF1⟩ := ih [(encTok binary b cs, b)] hOK' hcsBytes hEnd'
            have henc : encTok binary b cs = [b] :=
              encTok_lit binary b cs hbne hf
            have hA1' : splitPhysical (encTok binary b cs ++ qpEncodeAux binary 1 cs) =
                (encDec binary [(encTok binary b cs, b)] cs).lines.map (fun p => p.1) ++
                  (if tcat (encDec binary [(encTok binary b cs, b)] cs).cur = [] then []
                    else [tcat (encDec binary [(encTok binary b cs, b)] cs).cur]) := by
              simpa [tcat, henc] using hA1
            have hF1' : concatStrs ((encDec binary [(encTok binary b cs, b)] cs).lines.map (fun p => p.2)) ++
                tbytes (encDec binary [(encTok binary b cs, b)] cs).cur = b :: cs := by
              simpa [tbytes] using hF1
            rw [encDec_lit_wrap_eq binary curToks b cs hbne hf hw]
            refine ⟨?_, ?_, hD1, hE1, ?_⟩
            · rw [qpEncodeAux_lit_wrap binary (tcat curToks).length b cs hbne hf hw]
              have haux : [chEq, chLF, b] ++ qpEncodeAux binary 1 cs =
                  [chEq, chLF] ++ (encTok binary b cs ++ qpEncodeAux binary 1 cs) := by
                rw [henc]
                simp [List.append_assoc]
              rw [haux]
              rw [splitPhysical_soft_prepend (tcat curToks)
                (encTok binary b cs ++ qpEncodeAux binary 1 cs)
                (toksOK_no_lf_tcat curToks hOK)]
              rw [hA1']
              simp [List.append_assoc]
            · intro p hp
              simp only [List.mem_cons] at hp
              rcases hp with rfl | hp
              · exact decodeLine_soft (tcat curToks) (tbytes curToks)
                  (decodeSpan_tcat curToks hOK)
              · exact hB1 p hp
            · simp [concatStrs, List.append_assoc, hF1']
          · have hOK' : toksOK (curToks ++ [(encTok binary b cs, b)]) :=
              toksOK_append_single curToks (encTok binary b cs, b) hOK htokOK
            have hEnd' := token_tail_appendToks curToks binary b cs hbne
            obtain ⟨hA1, hB1, hD1, hE1, hF1⟩ :=
              ih (curToks ++ [(encTok binary b cs, b)]) hOK' hcsBytes hEnd'
            have henc : encTok binary b cs = [b] :=
              encTok_lit binary b cs hbne hf
            have hcat : tcat (curToks ++ [(encTok binary b cs, b)]) =
                tcat curToks ++ encTok binary b cs := by
              simpa using tcat_append_snoc curToks (encTok binary b cs, b)
            have hlen : (tcat (curToks ++ [(encTok binary b cs, b)])).length =
                (tcat curToks).length + 1 := by
              rw [hcat, henc]
              simp [List.length_append]
            have hF1' : concatStrs ((encDec binary (curToks ++ [(encTok binary b cs, b)]) cs).lines.map (fun p => p.2)) ++
                tbytes (encDec binary (curToks ++ [(encTok binary b cs, b)]) cs).cur =
                tbytes curToks ++ (b :: cs) := by
              simpa [tbytes_append_snoc, List.append_assoc] using hF1
            rw [encDec_lit_nowrap_eq binary curToks b cs hbne hf hw]
            refine ⟨?_, ?_, hD1, hE1, ?_⟩
            · rw [qpEncodeAux_lit_nowrap binary (tcat curToks).length b cs hbne hf hw]
              rw [← List.append_assoc, ← henc, ← hcat, ← hlen]
              exact hA1
            · exact hB1
            · exact hF1'


theorem qpDecode_qpEncode (binary : Bool) (s : Str) (hBytes : ∀ b ∈ s, b < 256) :
    qpDecode (qpEncode binary s) = some s := by
  have hOKEmpty : toksOK ([] : List (Str × Nat)) := by
    intro p hp; simp at hp
  have hEndEmpty : ((s = [] ∨ s.head? = some chLF) →
      TailOK (tcat ([] : List (Str × Nat))) ∧
        (tcat ([] : List (Str × Nat))).getLast? ≠ some chEq) := by
    intro _
    constructor <;> simp [tcat, TailOK]
  obtain ⟨hA, hB, hD, hE, hF⟩ := encDec_spec binary [] s hOKEmpty hBytes hEndEmpty
  have hA' : splitPhysical (qpEncode binary s) =
      (encDec binary [] s).lines.map (fun p => p.1) ++
        (if tcat (encDec binary [] s).cur = [] then []
          else [tcat (encDec binary [] s).cur]) := by
    simpa [qpEncode, tcat] using hA
  have hF' : concatStrs ((encDec binary [] s).lines.map (fun p => p.2)) ++
      tbytes (encDec binary [] s).cur = s := by
    simpa [tbytes] using hF
  unfold qpDecode
  rw [hA']
  by_cases hcur : tcat (encDec binary [] s).cur = []
  · rw [if_pos hcur]
    have hnil : (encDec binary [] s).cur = [] :=
      (tcat_eq_nil_iff (encDec binary [] s).cur hD).mp hcur
    have hF'' : concatStrs ((encDec binary [] s).lines.map (fun p => p.2)) = s := by
      rw [hnil] at hF'
      simpa [tbytes] using hF'
    rw [List.append_nil]
    rw [qpDecodeLines_pairs (encDec binary [] s).lines hB]
    rw [hF'']
  · rw [if_neg hcur]
    have hlast : decodeLine (tcat (encDec binary [] s).cur) =
        some (tbytes (encDec binary [] s).cur) :=
      decodeLine_final (tcat (encDec binary [] s).cur)
        (tbytes (encDec binary [] s).cur)
        (decodeSpan_tcat (encDec binary [] s).cur hD)
        hE.1 hE.2 (toksOK_no_lf_tcat (encDec binary [] s).cur hD)
    rw [qpDecodeLines_pairs_final (encDec binary [] s).lines
      (tcat (encDec binary [] s).cur) (tbytes (encDec binary [] s).cur) hB hlast]
    rw [hF']

end Qprint

-- ===========================================================================
-- 3. HTML escaping / entities (`stdlib/ext/http/html.x`)
-- ===========================================================================

namespace Html

def chAmp : Nat := 38
def chApos : Nat := 39
def chLt : Nat := 60
def chGt : Nat := 62
def chQuot : Nat := 34
def chSemi : Nat := 59
def replacement : Nat := 65533   -- U+FFFD

/-- Per-character escape table of `html_escape_string` (`html.x:9-24`). -/
def escapeChar (c : Nat) : Str :=
  if c = chAmp then [38, 97, 109, 112, 59]        -- &amp;
  else if c = chApos then [38, 35, 51, 57, 59]    -- &#39;
  else if c = chLt then [38, 108, 116, 59]        -- &lt;
  else if c = chGt then [38, 103, 116, 59]        -- &gt;
  else if c = chQuot then [38, 35, 51, 52, 59]    -- &#34;
  else if c = 0 then [replacement]
  else [c]

def htmlEscape : Str → Str
  | [] => []
  | c :: cs => escapeChar c ++ htmlEscape cs

theorem escapeChar_nonempty (c : Nat) : escapeChar c ≠ [] := by
  unfold escapeChar
  repeat (split <;> try simp [replacement])

theorem escapeChar_length_ge (c : Nat) : 1 ≤ (escapeChar c).length := by
  have := escapeChar_nonempty c
  cases h : escapeChar c with
  | nil => exact absurd h this
  | cons x xs => simp

theorem escapeChar_no_zero (c : Nat) : 0 ∉ escapeChar c := by
  unfold escapeChar
  repeat (split <;> try simp [replacement])
  omega

theorem escapeChar_no_markup (c : Nat) :
    chLt ∉ escapeChar c ∧ chGt ∉ escapeChar c ∧
      chQuot ∉ escapeChar c ∧ chApos ∉ escapeChar c := by
  unfold escapeChar
  by_cases h1 : c = chAmp
  · rw [h1]; decide
  · by_cases h2 : c = chApos
    · rw [h2]; decide
    · by_cases h3 : c = chLt
      · rw [h3]; decide
      · by_cases h4 : c = chGt
        · rw [h4]; decide
        · by_cases h5 : c = chQuot
          · rw [h5]; decide
          · by_cases h6 : c = 0
            · rw [h6]; decide
            · rw [if_neg h1, if_neg h2, if_neg h3, if_neg h4, if_neg h5, if_neg h6]
              have hc1 : chLt ≠ c := fun h => h3 h.symm
              have hc2 : chGt ≠ c := fun h => h4 h.symm
              have hc3 : chQuot ≠ c := fun h => h5 h.symm
              have hc4 : chApos ≠ c := fun h => h2 h.symm
              simp [hc1, hc2, hc3, hc4]

theorem escapeChar_eq_self_of_safe (c : Nat)
    (h : c ≠ 0 ∧ c ≠ chQuot ∧ c ≠ chAmp ∧ c ≠ chApos ∧
      c ≠ chLt ∧ c ≠ chGt) : escapeChar c = [c] := by
  unfold escapeChar
  rw [if_neg h.2.2.1, if_neg h.2.2.2.1, if_neg h.2.2.2.2.1,
    if_neg h.2.2.2.2.2, if_neg h.2.1, if_neg h.1]

theorem htmlEscape_length_ge (s : Str) : s.length ≤ (htmlEscape s).length := by
  induction s with
  | nil => simp [htmlEscape]
  | cons c cs ih =>
      simp only [htmlEscape, List.length_append, List.length_cons]
      have h := escapeChar_length_ge c
      omega

theorem htmlEscape_no_nul (s : Str) : 0 ∉ htmlEscape s := by
  induction s with
  | nil => simp [htmlEscape]
  | cons c cs ih =>
      intro hm
      simp only [htmlEscape, List.mem_append] at hm
      rcases hm with h1 | h2
      · exact escapeChar_no_zero c h1
      · exact ih h2

theorem htmlEscape_no_raw_markup (s : Str) :
    chLt ∉ htmlEscape s ∧ chGt ∉ htmlEscape s ∧
      chQuot ∉ htmlEscape s ∧ chApos ∉ htmlEscape s := by
  induction s with
  | nil => simp [htmlEscape, chLt, chGt, chQuot, chApos]
  | cons c cs ih =>
      have hc := escapeChar_no_markup c
      simp only [htmlEscape, List.mem_append]
      refine ⟨?_, ?_, ?_, ?_⟩ <;> intro hm
      · rcases hm with h | h
        · exact hc.1 h
        · exact ih.1 h
      · rcases hm with h | h
        · exact hc.2.1 h
        · exact ih.2.1 h
      · rcases hm with h | h
        · exact hc.2.2.1 h
        · exact ih.2.2.1 h
      · rcases hm with h | h
        · exact hc.2.2.2 h
        · exact ih.2.2.2 h

theorem htmlEscape_eq_self_of_safe (s : Str)
    (h : ∀ c ∈ s, c ≠ 0 ∧ c ≠ chQuot ∧ c ≠ chAmp ∧ c ≠ chApos ∧
      c ≠ chLt ∧ c ≠ chGt) : htmlEscape s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc := escapeChar_eq_self_of_safe c (h c (by simp))
      have ih' := ih (fun x hx => h x (by simp [hx]))
      simp [htmlEscape, hc, ih']

theorem htmlEscape_example :
    htmlEscape (strLit "<a&b>") = strLit "&lt;a&amp;b&gt;" := by decide

/-- Digit value table of `parse_entity_number` (`html.x:265-283`). -/
def entityDigitVal (radix c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if radix = 16 ∧ 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else if radix = 16 ∧ 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else none

/-- Saturating numeric accumulation (`parse_entity_number`, `html.x:329-332`):
    once the value exceeds `0x10FFFF` it is clamped to `1114112` and stays
    there, avoiding Nat/exact-integer wraparound. -/
def stepEntityValue (radix acc d : Nat) : Nat :=
  if acc ≤ 1114111 then
    let v := acc * radix + d
    if 1114111 < v then 1114112 else v
  else acc

def parseEntityDigits (radix : Nat) : Nat → Str → Option Nat
  | acc, [] => some acc
  | acc, c :: cs =>
      match entityDigitVal radix c with
      | none => none
      | some d =>
          if d < radix then
            parseEntityDigits radix (stepEntityValue radix acc d) cs
          else none

/-- `parse_entity_number` (`html.x:253-292`) over names that include the
    leading `#`; an empty digit sequence (including `#x`) is an error. -/
def parseEntityNumber (name : Str) : Option Nat :=
  match name with
  | [] => none
  | _ :: rest =>
      match rest with
      | [] => none
      | x :: xs =>
          if x = 120 ∨ x = 88 then
            if xs = [] then none else parseEntityDigits 16 0 xs
          else
            parseEntityDigits 10 0 rest

/-- Named entity table mirrored from `html_named_codepoint` (`html.x:34-249`). -/
def namedTable : List (Str × Nat) := [
  (strLit "amp", 38), (strLit "lt", 60), (strLit "gt", 62), (strLit "quot", 34),
  (strLit "apos", 39), (strLit "nbsp", 160), (strLit "copy", 169), (strLit "reg", 174),
  (strLit "not", 172), (strLit "notin", 8713), (strLit "aacute", 225), (strLit "Aacute", 193),
  (strLit "eacute", 233), (strLit "Eacute", 201), (strLit "iacute", 237), (strLit "Iacute", 205),
  (strLit "oacute", 243), (strLit "Oacute", 211), (strLit "uacute", 250), (strLit "Uacute", 218),
  (strLit "agrave", 224), (strLit "Agrave", 192), (strLit "egrave", 232), (strLit "Egrave", 200),
  (strLit "igrave", 236), (strLit "Igrave", 204), (strLit "ograve", 242), (strLit "Ograve", 210),
  (strLit "ugrave", 249), (strLit "Ugrave", 217), (strLit "acirc", 226), (strLit "Acirc", 194),
  (strLit "ecirc", 234), (strLit "Ecirc", 202), (strLit "icirc", 238), (strLit "Icirc", 206),
  (strLit "ocirc", 244), (strLit "Ocirc", 212), (strLit "ucirc", 251), (strLit "Ucirc", 219),
  (strLit "auml", 228), (strLit "Auml", 196), (strLit "euml", 235), (strLit "Euml", 203),
  (strLit "iuml", 239), (strLit "Iuml", 207), (strLit "ouml", 246), (strLit "Ouml", 214),
  (strLit "uuml", 252), (strLit "Uuml", 220), (strLit "atilde", 227), (strLit "Atilde", 195),
  (strLit "ntilde", 241), (strLit "Ntilde", 209), (strLit "otilde", 245), (strLit "Otilde", 213),
  (strLit "ccedil", 231), (strLit "Ccedil", 199), (strLit "szlig", 223), (strLit "yuml", 255),
  (strLit "Yuml", 376), (strLit "trade", 8482), (strLit "euro", 8364), (strLit "pound", 163),
  (strLit "yen", 165), (strLit "cent", 162), (strLit "curren", 164), (strLit "brvbar", 166),
  (strLit "uml", 168), (strLit "ordf", 170), (strLit "laquo", 171), (strLit "shy", 173),
  (strLit "macr", 175), (strLit "deg", 176), (strLit "plusmn", 177), (strLit "sup2", 178),
  (strLit "sup3", 179), (strLit "acute", 180), (strLit "micro", 181), (strLit "para", 182),
  (strLit "middot", 183), (strLit "cedil", 184), (strLit "sup1", 185), (strLit "ordm", 186),
  (strLit "raquo", 187), (strLit "frac14", 188), (strLit "frac12", 189), (strLit "frac34", 190),
  (strLit "iquest", 191), (strLit "times", 215), (strLit "divide", 247), (strLit "iexcl", 161),
  (strLit "hellip", 8230), (strLit "mdash", 8212), (strLit "ndash", 8211), (strLit "lsquo", 8216),
  (strLit "rsquo", 8217), (strLit "ldquo", 8220), (strLit "rdquo", 8221), (strLit "bull", 8226),
  (strLit "dagger", 8224), (strLit "Dagger", 8225), (strLit "permil", 8240), (strLit "lsaquo", 8249),
  (strLit "rsaquo", 8250), (strLit "alpha", 945), (strLit "beta", 946), (strLit "gamma", 947),
  (strLit "delta", 948), (strLit "pi", 960), (strLit "sigma", 963), (strLit "omega", 969),
  (strLit "Delta", 916), (strLit "Omega", 937), (strLit "infin", 8734), (strLit "ne", 8800),
  (strLit "le", 8804), (strLit "ge", 8805), (strLit "larr", 8592), (strLit "rarr", 8594),
  (strLit "uarr", 8593), (strLit "darr", 8595), (strLit "harr", 8596)
]

def namedLookupAux (name : Str) : List (Str × Nat) → Option Nat
  | [] => none
  | (k, v) :: rest => if k = name then some v else namedLookupAux name rest

def namedCodepoint (name : Str) : Option Nat :=
  namedLookupAux name namedTable

/-- Windows-1252 remapping for numeric references 128..159
    (`html_code_to_string`, `html.x:257-304`). -/
def cp1252Code (x : Nat) : Nat :=
  if x = 128 then 8364
  else if x = 130 then 8218
  else if x = 131 then 402
  else if x = 132 then 8222
  else if x = 133 then 8230
  else if x = 134 then 8224
  else if x = 135 then 8225
  else if x = 136 then 710
  else if x = 137 then 8240
  else if x = 138 then 352
  else if x = 139 then 8249
  else if x = 140 then 338
  else if x = 142 then 381
  else if x = 145 then 8216
  else if x = 146 then 8217
  else if x = 147 then 8220
  else if x = 148 then 8221
  else if x = 149 then 8226
  else if x = 150 then 8211
  else if x = 151 then 8212
  else if x = 152 then 732
  else if x = 153 then 8482
  else if x = 154 then 353
  else if x = 155 then 8250
  else if x = 156 then 339
  else if x = 158 then 382
  else if x = 159 then 376
  else x

/-- `html_code_to_string`: invalid scalars -> U+FFFD, then CP1252 remap. -/
def htmlCode (code : Nat) : Nat :=
  let x := if code = 0 ∨ (55296 ≤ code ∧ code ≤ 57343) ∨ 1114111 < code then replacement else code
  cp1252Code x

/-- `html_unescape_entity` (`html.x:307-319`). -/
def unescapeEntity (name : Str) : Str :=
  match namedCodepoint name with
  | some v => [htmlCode v]
  | none =>
      match name with
      | h :: rest =>
          if h = 35 ∧ rest ≠ [] then
            match parseEntityNumber name with
            | some code => [htmlCode code]
            | none => []
          else []
      | [] => []

/-- `html_legacy_named` (`html.x:251-255`): not `apos`, codepoint 32..255. -/
def legacyNamed (name : Str) : Bool :=
  if name = strLit "apos" then false
  else
    match namedCodepoint name with
    | some v => decide (32 ≤ v ∧ v < 256)
    | none => false

theorem unescapeEntity_named_basic :
    unescapeEntity (strLit "amp") = [38] ∧
    unescapeEntity (strLit "lt") = [60] ∧
    unescapeEntity (strLit "gt") = [62] := by decide

theorem unescapeEntity_named_quotes :
    unescapeEntity (strLit "quot") = [34] ∧
    unescapeEntity (strLit "apos") = [39] := by decide

theorem unescapeEntity_named_extra :
    unescapeEntity (strLit "nbsp") = [160] ∧
    unescapeEntity (strLit "copy") = [169] ∧
    unescapeEntity (strLit "reg") = [174] := by decide

theorem unescapeEntity_named_extended :
    unescapeEntity (strLit "euro") = [8364] ∧
    unescapeEntity (strLit "not") = [172] ∧
    unescapeEntity (strLit "notin") = [8713] ∧
    unescapeEntity (strLit "alpha") = [945] := by decide

theorem unescapeEntity_unknown :
    unescapeEntity (strLit "foo") = [] ∧
    unescapeEntity (strLit "#") = [] ∧
    unescapeEntity (strLit "#xZZ") = [] ∧
    unescapeEntity (strLit "#x") = [] := by decide

theorem parseEntityNumber_decimal :
    parseEntityNumber (strLit "#39") = some 39 ∧
    parseEntityNumber (strLit "#34") = some 34 ∧
    parseEntityNumber (strLit "#1114111") = some 1114111 := by decide

theorem parseEntityNumber_hex :
    parseEntityNumber (strLit "#x41") = some 65 ∧
    parseEntityNumber (strLit "#X2a") = some 42 ∧
    parseEntityNumber (strLit "#x") = none := by decide

theorem parseEntityNumber_bad :
    parseEntityNumber (strLit "#xG") = none ∧
    parseEntityNumber (strLit "#12a") = none ∧
    parseEntityNumber [] = none := by decide

theorem parseEntityNumber_saturates :
    parseEntityNumber (strLit "#999999999999999999999") = some 1114112 ∧
      parseEntityNumber (strLit "#xFFFFFFFFFFFFFFFF") = some 1114112 := by decide

theorem unescapeEntity_decimal :
    unescapeEntity (strLit "#39") = [39] ∧
    unescapeEntity (strLit "#34") = [34] := by decide

theorem unescapeEntity_hex :
    unescapeEntity (strLit "#x41") = [65] := by decide

theorem unescapeEntity_zero_replacement :
    unescapeEntity (strLit "#0") = [65533] ∧
    unescapeEntity (strLit "#x0") = [65533] := by decide

theorem unescapeEntity_out_of_range :
    unescapeEntity (strLit "#1114112") = [65533] ∧
    unescapeEntity (strLit "#x110000") = [65533] := by decide

theorem htmlCode_laws :
    htmlCode 0 = 65533 ∧
      htmlCode 55296 = 65533 ∧
      htmlCode 57343 = 65533 ∧
      htmlCode 1114112 = 65533 ∧
      htmlCode 65 = 65 ∧
      htmlCode 128 = 8364 ∧
      htmlCode 159 = 376 ∧
      htmlCode 129 = 129 := by decide

theorem legacyNamed_examples :
    legacyNamed (strLit "apos") = false ∧
      legacyNamed (strLit "not") = true ∧
      legacyNamed (strLit "notin") = false ∧
      legacyNamed (strLit "euro") = false ∧
      legacyNamed (strLit "aacute") = true ∧
      legacyNamed (strLit "amp") = true := by decide

/-- ASCII alphanumeric scan of a named entity (`html.x:374-381`). -/
def isAlnumByte (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))

def spanAlnumAux : Str → Str → Str × Str
  | [], acc => (acc.reverse, [])
  | c :: cs, acc =>
      if isAlnumByte c then spanAlnumAux cs (c :: acc)
      else (acc.reverse, c :: cs)

def spanAlnum (s : Str) : Str × Str := spanAlnumAux s []

/-- Longest legacy named prefix shorter than the full name, scanning from
    `name.length-1` down while length > 1 (`html.x:404-414`, `425-436`). -/
def legacyPrefixAux (name : Str) : Nat → Option (Nat × Nat)
  | 0 => none
  | j + 1 =>
      if j + 1 ≤ 1 then none
      else
        let pref := name.take (j + 1)
        if legacyNamed pref = true then
          match namedCodepoint pref with
          | some v => some (v, j + 1)
          | none => legacyPrefixAux name j
        else legacyPrefixAux name j

def legacyPrefix (name : Str) : Option (Nat × Nat) :=
  legacyPrefixAux name (name.length - 1)

/-- Numeric reference scanner: consumes digits (saturating) and one optional
    trailing `;` (`html.x:346-369`). -/
def scanEntityDigits (radix : Nat) : Nat → Str → Nat × Str
  | value, [] => (value, [])
  | value, c :: cs =>
      match entityDigitVal radix c with
      | some d => scanEntityDigits radix (stepEntityValue radix value d) cs
      | none => if c = chSemi then (value, cs) else (value, c :: cs)

/-- `html_unescape_string` scanner (`html.x:294-438`): numeric quirks
    (remaining ≤ 3 literal, optional `;`, CP1252/surrogate/overflow), named
    longest-legacy prefix fallback, and semicolonless legacy entities. -/
def htmlUnescapeFuel : Nat → Str → Str
  | 0, _ => []
  | f + 1, [] => []
  | f + 1, c :: rest =>
      if c ≠ chAmp then c :: htmlUnescapeFuel f rest
      else
        match rest with
        | [] => [chAmp]
        | h :: r =>
            if h = 35 then
              let full := chAmp :: h :: r
              let parsed :=
                match r with
                | x :: xs =>
                    if x = 120 ∨ x = 88 then scanEntityDigits 16 0 xs
                    else scanEntityDigits 10 0 r
                | [] => ((0 : Nat), ([] : Str))
              let value := parsed.1
              let tail := parsed.2
              if full.length - tail.length ≤ 3 then
                chAmp :: htmlUnescapeFuel f rest
              else htmlCode value :: htmlUnescapeFuel f tail
            else
              let sp := spanAlnum rest
              let name := sp.1
              let tail := sp.2
              match tail with
              | semi :: after =>
                  if semi = chSemi then
                    match namedCodepoint name with
                    | some v => htmlCode v :: htmlUnescapeFuel f after
                    | none =>
                        match legacyPrefix name with
                        | some pair =>
                            htmlCode pair.1 ::
                              htmlUnescapeFuel f (name.drop pair.2 ++ tail)
                        | none => chAmp :: htmlUnescapeFuel f rest
                  else
                    if legacyNamed name = true then
                      match namedCodepoint name with
                      | some v => htmlCode v :: htmlUnescapeFuel f tail
                      | none => chAmp :: htmlUnescapeFuel f rest
                    else
                      match legacyPrefix name with
                      | some pair =>
                          htmlCode pair.1 ::
                            htmlUnescapeFuel f (name.drop pair.2 ++ tail)
                      | none => chAmp :: htmlUnescapeFuel f rest
              | [] =>
                  if legacyNamed name = true then
                    match namedCodepoint name with
                    | some v => htmlCode v :: htmlUnescapeFuel f tail
                    | none => chAmp :: htmlUnescapeFuel f rest
                  else
                    match legacyPrefix name with
                    | some pair =>
                        htmlCode pair.1 ::
                          htmlUnescapeFuel f (name.drop pair.2 ++ tail)
                    | none => chAmp :: htmlUnescapeFuel f rest

def htmlUnescape (s : Str) : Str := htmlUnescapeFuel (s.length + 1) s

theorem spanAlnum_amp (tail : Str) :
    spanAlnum (97 :: 109 :: 112 :: 59 :: tail) = ([97, 109, 112], 59 :: tail) := by
  simp [spanAlnum, spanAlnumAux, isAlnumByte]

theorem legacyPrefix_notit :
    legacyPrefix (strLit "notit") = some (172, 3) := by decide

theorem htmlUnescape_named_examples :
    htmlUnescape (strLit "&amp;") = [38] ∧
    htmlUnescape (strLit "a&lt;b&gt;c") = strLit "a<b>c" ∧
    htmlUnescape (strLit "&#39;&#34;") = [39, 34] := by decide

theorem htmlUnescape_hex_example :
    htmlUnescape (strLit "&#x41;&#x42;") = strLit "AB" := by decide

theorem htmlUnescape_unknown_preserved :
    htmlUnescape (strLit "&foo;bar") = strLit "&foo;bar" ∧
    htmlUnescape (strLit "a & b") = strLit "a & b" := by decide

theorem htmlUnescape_zero_and_replacement :
    htmlUnescape (strLit "&#0;") = [65533] ∧
    htmlUnescape [65533] = [65533] := by decide

theorem htmlUnescape_legacy_quirks :
    htmlUnescape (strLit "&amp") = [38] ∧
    htmlUnescape (strLit "&ampx") = strLit "&x" ∧
    htmlUnescape (strLit "&apos") = strLit "&apos" ∧
    htmlUnescape (strLit "&apos;") = [39] ∧
    htmlUnescape (strLit "&aacute") = [225] ∧
    htmlUnescape (strLit "&euro") = strLit "&euro" ∧
    htmlUnescape (strLit "&euro;") = [8364] ∧
    htmlUnescape (strLit "&notit;") = [172, 105, 116, 59] ∧
    htmlUnescape (strLit "&notin;") = [8713] := by decide

theorem htmlUnescape_numeric_quirks :
    htmlUnescape (strLit "&#6") = strLit "&#6" ∧
    htmlUnescape (strLit "&#;") = strLit "&#;" ∧
    htmlUnescape (strLit "&#x") = strLit "&#x" ∧
    htmlUnescape (strLit "&#x;") = [65533] ∧
    htmlUnescape (strLit "&#00065;") = [65] ∧
    htmlUnescape (strLit "&#65") = [65] ∧
    htmlUnescape (strLit "&#65x") = strLit "Ax" := by decide

theorem htmlUnescape_cp1252_quirks :
    htmlUnescape (strLit "&#128;") = [8364] ∧
    htmlUnescape (strLit "&#x9F;") = [376] ∧
    htmlUnescape (strLit "&#xD800;") = [65533] ∧
    htmlUnescape (strLit "&#x110000;") = [65533] ∧
    htmlUnescape (strLit "&#13;") = [13] := by decide

theorem htmlUnescape_longest_prefix_and_repeat :
    htmlUnescape (strLit "&&amp;") = [38, 38] ∧
    htmlUnescape (strLit "&#65&#66") = strLit "AB" := by decide

theorem htmlEscape_char_roundtrip :
    htmlUnescape (htmlEscape [chAmp]) = [chAmp] ∧
    htmlUnescape (htmlEscape [chApos]) = [chApos] ∧
    htmlUnescape (htmlEscape [chLt]) = [chLt] ∧
    htmlUnescape (htmlEscape [chGt]) = [chGt] ∧
    htmlUnescape (htmlEscape [chQuot]) = [chQuot] := by decide

/-- Safe characters survive unescape untouched (no `&` in the input). -/
theorem htmlUnescape_fuel_of_no_amp (fuel : Nat) (s : Str)
    (hlen : s.length ≤ fuel) (h : chAmp ∉ s) :
    htmlUnescapeFuel fuel s = s := by
  induction fuel generalizing s with
  | zero =>
      cases s with
      | nil => simp [htmlUnescapeFuel]
      | cons c cs => simp at hlen
  | succ f ih =>
      cases s with
      | nil => simp [htmlUnescapeFuel]
      | cons c cs =>
          have hc : c ≠ chAmp := fun e => h (by simp [e])
          have hcs : chAmp ∉ cs := fun hm => h (by simp [hm])
          have hlen' : cs.length ≤ f := by simp at hlen; omega
          simp [htmlUnescapeFuel, hc, ih cs hlen' hcs]

end Html

-- ===========================================================================
-- 4. UUID values (`stdlib/ext/system/guuid.x`)
-- ===========================================================================

namespace Guuid

def chDash : Nat := 45
def chLBrace : Nat := 123
def chRBrace : Nat := 125

def hexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else none

/-- Lowercase hex digit emitted by `guuid_append_hex_wrapped` (`guuid.x:120-125`). -/
def hexLow (v : Nat) : Nat := if v < 10 then 48 + v else 87 + v

theorem hexVal_hexLow (v : Nat) (hv : v < 16) : hexVal (hexLow v) = some v := by
  unfold hexLow
  by_cases h10 : v < 10
  · simp only [h10, ↓reduceIte]
    unfold hexVal
    have hc : 48 ≤ 48 + v ∧ 48 + v ≤ 57 := by omega
    simp [hc]
  · simp only [h10, ↓reduceIte]
    unfold hexVal
    have hlo : ¬ (48 ≤ 87 + v ∧ 87 + v ≤ 57) := by omega
    have hmid : ¬ (65 ≤ 87 + v ∧ 87 + v ≤ 70) := by omega
    have hhi : 97 ≤ 87 + v ∧ 87 + v ≤ 102 := by omega
    simp [hlo, hmid, hhi]

theorem hexLow_ge_48 (v : Nat) : 48 ≤ hexLow v := by
  unfold hexLow
  split <;> omega

theorem hexLow_ne_dash (v : Nat) : hexLow v ≠ chDash := by
  have h := hexLow_ge_48 v
  show hexLow v ≠ 45
  omega

theorem hexLow_lower_hex (v : Nat) (hv : v < 16) :
    (48 ≤ hexLow v ∧ hexLow v ≤ 57) ∨ (97 ≤ hexLow v ∧ hexLow v ≤ 102) := by
  unfold hexLow
  by_cases h : v < 10 <;> simp [h] <;> omega

def fmtByte (b : Nat) : Str := [hexLow (b / 16), hexLow (b % 16)]

def formatUuidAux : Nat → Str → Str
  | _, [] => []
  | i, b :: bs =>
      (if i = 4 ∨ i = 6 ∨ i = 8 ∨ i = 10 then [chDash] else []) ++
        fmtByte b ++ formatUuidAux (i + 1) bs

def formatUuid (bs : Str) : Str := formatUuidAux 0 bs

theorem formatUuidAux_chars (i : Nat) (bs : Str) (hb : ∀ b ∈ bs, b < 256) :
    ∀ c ∈ formatUuidAux i bs,
      c = chDash ∨ (48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) := by
  induction bs generalizing i with
  | nil => simp [formatUuidAux]
  | cons b rest ih =>
      have hb256 : b < 256 := hb b (by simp)
      have hrest256 : ∀ x ∈ rest, x < 256 := fun x hx => hb x (by simp [hx])
      intro c hc
      simp only [formatUuidAux, List.mem_append] at hc
      rcases hc with hpre | hrest
      · rcases hpre with hdash | hfmt
        · by_cases hcond : i = 4 ∨ i = 6 ∨ i = 8 ∨ i = 10
          · simp only [hcond, ↓reduceIte, List.mem_singleton] at hdash
            subst hdash
            exact Or.inl rfl
          · simp only [hcond, ↓reduceIte] at hdash
            cases hdash
        · unfold fmtByte at hfmt
          simp only [List.mem_cons, List.not_mem_nil, or_false] at hfmt
          rcases hfmt with rfl | rfl
          · exact Or.inr (hexLow_lower_hex (b / 16) (by omega))
          · exact Or.inr (hexLow_lower_hex (b % 16) (by omega))
      · exact ih (i + 1) hrest256 c hrest

def decodeHexPairs : Str → Option Str
  | [] => some []
  | hi :: lo :: rest =>
      match hexVal hi, hexVal lo with
      | some h, some l =>
          match decodeHexPairs rest with
          | some tail => some ((h * 16 + l) :: tail)
          | none => none
      | _, _ => none
  | [_] => none

theorem decodeHexPairs_fmtByte_append (b : Nat) (hb : b < 256) (rest : Str) :
    decodeHexPairs (fmtByte b ++ rest) =
      (match decodeHexPairs rest with
       | some tail => some (b :: tail)
       | none => none) := by
  have hhi : b / 16 < 16 := by omega
  have hlo : b % 16 < 16 := by omega
  have hdecomp : (b / 16) * 16 + b % 16 = b := by omega
  unfold fmtByte
  simp only [List.cons_append, List.nil_append]
  cases hd : decodeHexPairs rest with
  | none =>
      simp only [decodeHexPairs, hexVal_hexLow (b / 16) hhi,
        hexVal_hexLow (b % 16) hlo, hdecomp, hd]
  | some tail =>
      simp only [decodeHexPairs, hexVal_hexLow (b / 16) hhi,
        hexVal_hexLow (b % 16) hlo, hdecomp, hd]

def stripHyphensAux : Nat → Str → Option Str
  | _, [] => some []
  | i, c :: cs =>
      if c = chDash then
        if i = 8 ∨ i = 13 ∨ i = 18 ∨ i = 23 then stripHyphensAux (i + 1) cs
        else none
      else
        match stripHyphensAux (i + 1) cs with
        | some r => some (c :: r)
        | none => none

def stripHyphens (s : Str) : Option Str := stripHyphensAux 0 s

theorem stripHyphensAux_no_dash (i : Nat) (s : Str) (h : chDash ∉ s) :
    stripHyphensAux i s = some s := by
  induction s generalizing i with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ chDash := fun e => h (by simp [e])
      have hcs : chDash ∉ cs := fun hm => h (by simp [hm])
      unfold stripHyphensAux
      simp only [hc, ↓reduceIte]
      rw [ih (i + 1) hcs]

theorem stripHyphensAux_bad_dash (i : Nat) (cs : Str)
    (hi : ¬ (i = 8 ∨ i = 13 ∨ i = 18 ∨ i = 23)) :
    stripHyphensAux i (chDash :: cs) = none := by
  unfold stripHyphensAux
  simp [hi]

def headChar (s : Str) : Option Nat := s.head?
def lastChar (s : Str) : Option Nat := s.reverse.head?

/-- Wrapper stripping done by `guuid_raw_from_text` (`guuid.x:36-41`). -/
def unwrapUuid (clean : Str) : Str :=
  if clean.length = 38 ∧ headChar clean = some chLBrace ∧
      lastChar clean = some chRBrace then
    (clean.drop 1).take 36
  else if clean.length = 45 ∧
      lowerStr (clean.take 9) = strLit "urn:uuid:" then
    clean.drop 9
  else clean

/-- `guuid_raw_from_text` / `guuid_parse` (`guuid.x:35-77`). -/
def parseUuid (text : Str) : Option Str :=
  let clean := unwrapUuid (trim text)
  match stripHyphens clean with
  | none => none
  | some digits =>
      if digits.length = 32 then decodeHexPairs digits else none

-- Concrete canonical UUID: 550e8400-e29b-41d4-a716-446655440000
def sampleBytes : Str :=
  [85, 14, 132, 0, 226, 155, 65, 212, 167, 22, 68, 102, 85, 68, 0, 0]

theorem formatUuid_sample :
    formatUuid sampleBytes = strLit "550e8400-e29b-41d4-a716-446655440000" := by
  decide

theorem parseUuid_format_sample :
    parseUuid (formatUuid sampleBytes) = some sampleBytes := by decide

theorem parseUuid_accepts_uppercase :
    parseUuid (strLit "550E8400-E29B-41D4-A716-446655440000") =
      some sampleBytes := by decide

theorem parseUuid_accepts_braces :
    parseUuid (strLit "{550e8400-e29b-41d4-a716-446655440000}") =
      some sampleBytes := by decide

theorem parseUuid_accepts_urn :
    parseUuid (strLit "urn:uuid:550e8400-e29b-41d4-a716-446655440000") =
      some sampleBytes := by decide

theorem parseUuid_trims_whitespace :
    parseUuid (strLit "  550e8400-e29b-41d4-a716-446655440000\t") =
      some sampleBytes := by decide

theorem parseUuid_no_dash_form :
    parseUuid (strLit "550e8400e29b41d4a716446655440000") =
      some sampleBytes := by decide

theorem parseUuid_rejects_misplaced_dash :
    parseUuid (strLit "550e8400e-29b-41d4-a716-446655440000") = none := by decide

theorem parseUuid_rejects_short :
    parseUuid (strLit "550e8400-e29b-41d4-a716-44665544000") = none := by decide

theorem parseUuid_rejects_nonhex :
    parseUuid (strLit "550e8400-e29b-41d4-a716-44665544000g") = none := by decide

theorem parseUuid_nil :
    parseUuid (strLit "00000000-0000-0000-0000-000000000000") =
      some [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] := by decide

-- ---- version / variant bits (`guuid_set_version_variant`) ----

def getAt : Nat → Str → Nat
  | _, [] => 0
  | 0, c :: _ => c
  | i + 1, _ :: cs => getAt i cs

def setAt : Nat → Nat → Str → Str
  | _, _, [] => []
  | 0, v, _ :: cs => v :: cs
  | i + 1, v, c :: cs => c :: setAt i v cs

theorem setAt_length (i v : Nat) (s : Str) (h : i < s.length) :
    (setAt i v s).length = s.length := by
  induction i generalizing s with
  | zero =>
      cases s with
      | nil => simp at h
      | cons c cs => simp [setAt]
  | succ i ih =>
      cases s with
      | nil => simp at h
      | cons c cs =>
          simp only [setAt, List.length_cons] at h ⊢
          have h' : i < cs.length := by omega
          rw [ih cs h']

theorem getAt_setAt_same (i v : Nat) (s : Str) (h : i < s.length) :
    getAt i (setAt i v s) = v := by
  induction i generalizing s with
  | zero =>
      cases s with
      | nil => simp at h
      | cons c cs => simp [setAt, getAt]
  | succ i ih =>
      cases s with
      | nil => simp at h
      | cons c cs =>
          simp only [setAt, getAt] at h ⊢
          exact ih cs (by simpa using h)

theorem getAt_setAt_ne (i j v : Nat) (s : Str) (hij : i ≠ j) :
    getAt i (setAt j v s) = getAt i s := by
  induction i generalizing j s with
  | zero =>
      cases s with
      | nil => cases j <;> rfl
      | cons c cs =>
          cases j with
          | zero => exact absurd rfl hij
          | succ j => simp [setAt, getAt]
  | succ i ih =>
      cases s with
      | nil => cases j <;> rfl
      | cons c cs =>
          cases j with
          | zero => simp [setAt, getAt]
          | succ j =>
              simp only [setAt, getAt]
              exact ih j cs (fun e => hij (by omega))

/-- Byte-6 version nibble update shared by the 7..8-byte and >=9-byte
    branches of `guuid_set_version_variant` (`guuid.x:169-178`). -/
def setVersionVariantByte6 (raw : Str) (version : Nat) : Str :=
  let b6 := getAt 6 raw
  setAt 6 ((b6 % 16) + 16 * (version % 16)) raw

/-- `guuid_set_version_variant` (`guuid.x:169-178`), with the source's
    length guards: `raw.length ≤ 6` is unchanged; `7..8` sets only byte 6;
    `>= 9` sets byte 6 and byte 8 (`10xxxxxx`). -/
def setVersionVariant (raw : Str) (version : Nat) : Str :=
  if raw.length ≤ 6 then raw
  else
    let r1 := setVersionVariantByte6 raw version
    if r1.length ≤ 8 then r1
    else setAt 8 ((getAt 8 r1 % 64) + 128) r1

theorem setVersionVariant_eq_core (raw : Str) (version : Nat)
    (hlen : 9 ≤ raw.length) :
    setVersionVariant raw version =
      setAt 8 ((getAt 8 (setVersionVariantByte6 raw version) % 64) + 128)
        (setVersionVariantByte6 raw version) := by
  have h1 : ¬ raw.length ≤ 6 := by omega
  have h2 : ¬ (setVersionVariantByte6 raw version).length ≤ 8 := by
    unfold setVersionVariantByte6
    rw [setAt_length 6 _ raw (by omega)]
    omega
  unfold setVersionVariant
  simp [h1, h2]

theorem setVersionVariant_short_unchanged (raw : Str) (version : Nat)
    (hlen : raw.length ≤ 6) :
    setVersionVariant raw version = raw := by
  unfold setVersionVariant
  simp [hlen]

theorem setVersionVariant_len7_8 (raw : Str) (version : Nat)
    (hgt : 6 < raw.length) (hle : raw.length ≤ 8) :
    setVersionVariant raw version = setVersionVariantByte6 raw version := by
  have h1 : ¬ raw.length ≤ 6 := by omega
  have h2 : (setVersionVariantByte6 raw version).length ≤ 8 := by
    unfold setVersionVariantByte6
    rw [setAt_length 6 _ raw (by omega)]
    exact hle
  unfold setVersionVariant
  simp [h1, h2]

theorem setVersionVariant_version_nibble (raw : Str) (version : Nat)
    (hlen : 9 ≤ raw.length) :
    getAt 6 (setVersionVariant raw version) / 16 = version % 16 := by
  rw [setVersionVariant_eq_core raw version hlen]
  unfold setVersionVariantByte6
  have hlen' : 8 < (setAt 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw).length := by
    rw [setAt_length 6 _ raw (by omega)]
    exact hlen
  have hne : (6 : Nat) ≠ 8 := by decide
  rw [getAt_setAt_ne 6 8 _ _ hne]
  have hsame := getAt_setAt_same 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw (by omega)
  rw [hsame]
  have hlo : getAt 6 raw % 16 < 16 := Nat.mod_lt _ (by decide)
  have hv : version % 16 < 16 := Nat.mod_lt _ (by decide)
  rw [show (getAt 6 raw % 16) + 16 * (version % 16) = 16 * (version % 16) + getAt 6 raw % 16 by omega]
  rw [Nat.add_comm (16 * (version % 16)) (getAt 6 raw % 16)]
  rw [Nat.add_mul_div_left _ _ (by decide : 0 < 16)]
  rw [Nat.div_eq_of_lt hlo]
  omega

theorem setVersionVariant_low_nibble (raw : Str) (version : Nat)
    (hlen : 9 ≤ raw.length) :
    getAt 6 (setVersionVariant raw version) % 16 = getAt 6 raw % 16 := by
  rw [setVersionVariant_eq_core raw version hlen]
  unfold setVersionVariantByte6
  have hlen' : 8 < (setAt 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw).length := by
    rw [setAt_length 6 _ raw (by omega)]
    exact hlen
  have hne : (6 : Nat) ≠ 8 := by decide
  rw [getAt_setAt_ne 6 8 _ _ hne]
  rw [getAt_setAt_same 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw (by omega)]
  have hlo : getAt 6 raw % 16 < 16 := Nat.mod_lt _ (by decide)
  have hv : version % 16 < 16 := Nat.mod_lt _ (by decide)
  rw [show (getAt 6 raw % 16) + 16 * (version % 16) =
      (getAt 6 raw % 16) + 16 * (version % 16) by rfl]
  rw [Nat.add_mul_mod_self_left]
  exact Nat.mod_mod_of_dvd _ (by decide : 16 ∣ 16)

theorem setVersionVariant_variant_bits (raw : Str) (version : Nat)
    (hlen : 9 ≤ raw.length) :
    getAt 8 (setVersionVariant raw version) / 64 = 2 ∧
      getAt 8 (setVersionVariant raw version) % 64 = getAt 8 raw % 64 := by
  rw [setVersionVariant_eq_core raw version hlen]
  unfold setVersionVariantByte6
  have hlen6 : 6 < raw.length := by omega
  have hlen1 : 8 < (setAt 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw).length := by
    rw [setAt_length 6 _ raw hlen6]; omega
  rw [getAt_setAt_same 8 _ _ hlen1]
  have hb8 : getAt 8 (setAt 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw) = getAt 8 raw := by
    apply getAt_setAt_ne 8 6 _ raw (by decide)
  rw [hb8]
  have hmod : getAt 8 raw % 64 < 64 := Nat.mod_lt _ (by decide)
  constructor
  · rw [show (getAt 8 raw % 64) + 128 = getAt 8 raw % 64 + 64 * 2 by omega]
    rw [Nat.add_mul_div_left _ _ (by decide : 0 < 64), Nat.div_eq_of_lt hmod]
  · rw [show (getAt 8 raw % 64) + 128 = getAt 8 raw % 64 + 64 * 2 by omega]
    rw [Nat.add_mul_mod_self_left]
    exact Nat.mod_mod_of_dvd _ (by decide : 64 ∣ 64)

theorem setVersionVariant_preserves_other (raw : Str) (version j : Nat)
    (hlen : 9 ≤ raw.length) (hj6 : j ≠ 6) (hj8 : j ≠ 8) :
    getAt j (setVersionVariant raw version) = getAt j raw := by
  rw [setVersionVariant_eq_core raw version hlen]
  unfold setVersionVariantByte6
  have hlen6 : 6 < raw.length := by omega
  have hlen1 : 8 < (setAt 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw).length := by
    rw [setAt_length 6 _ raw hlen6]; omega
  rw [getAt_setAt_ne j 8 _ _ hj8]
  rw [getAt_setAt_ne j 6 _ _ hj6]

theorem parseUuid_accepts_urn_uppercase :
    parseUuid (strLit "URN:UUID:550e8400-e29b-41d4-a716-446655440000") =
      some sampleBytes := by decide

theorem setVersionVariant_len8_updates_byte6_only (raw : Str) (version : Nat)
    (hlen : raw.length = 8) :
    getAt 6 (setVersionVariant raw version) / 16 = version % 16 ∧
      getAt 8 (setVersionVariant raw version) = getAt 8 raw ∧
      (setVersionVariant raw version).length = raw.length := by
  have hgt : 6 < raw.length := by omega
  have hle : raw.length ≤ 8 := by omega
  rw [setVersionVariant_len7_8 raw version hgt hle]
  unfold setVersionVariantByte6
  have hlen6 : 6 < raw.length := by omega
  have hlen8 : 6 < raw.length := by omega
  constructor
  · have hsame := getAt_setAt_same 6 ((getAt 6 raw % 16) + 16 * (version % 16)) raw hlen6
    rw [hsame]
    have hlo : getAt 6 raw % 16 < 16 := Nat.mod_lt _ (by decide)
    rw [Nat.add_mul_div_left _ _ (by decide : 0 < 16)]
    rw [Nat.div_eq_of_lt hlo]
    omega
  constructor
  · apply getAt_setAt_ne 8 6 _ raw (by decide)
  · rw [setAt_length 6 _ raw hlen6]

end Guuid


/-! ==========================================================================
    5. Deepened qprint CR/line handling, multipart scanner, HTML reverse
       entities, and guuid version-byte contracts
    ========================================================================== -/

namespace QprintDeep

/-- Physical line split on LF only; CR stays content (`qprint_decode`). -/
def splitPhysicalCR : Str → List Str
  | [] => [[]]
  | 10 :: rest => [] :: splitPhysicalCR rest
  | c :: rest =>
      match splitPhysicalCR rest with
      | [] => [[c]]
      | l :: ls => (c :: l) :: ls

theorem splitPhysicalCR_cr_lf_example :
    splitPhysicalCR [97, 13, 10, 98] = [[97, 13], [98]] := by decide

theorem splitPhysicalCR_lone_cr :
    splitPhysicalCR [97, 13, 98] = [[97, 13, 98]] := by decide

theorem splitPhysicalCR_trailing_lf :
    splitPhysicalCR [97, 10] = [[97], []] := by decide

theorem splitPhysicalCR_nonempty (s : Str) : splitPhysicalCR s ≠ [] := by
  cases s with
  | nil => simp [splitPhysicalCR]
  | cons c rest =>
      by_cases h10 : c = 10
      · subst h10; simp [splitPhysicalCR]
      · have hstep : splitPhysicalCR (c :: rest) =
            (match splitPhysicalCR rest with
             | [] => [[c]]
             | l :: ls => (c :: l) :: ls) := by
          simp [splitPhysicalCR, h10]
        rw [hstep]
        cases h : splitPhysicalCR rest with
        | nil => simp
        | cons l ls => simp

/-- `qprint_encode` CR policy (`qprint.x:155-201`): CR always encoded `=0D`;
    only LF stays raw as the line break. -/
def qpEncodeCR : Str → Str
  | [] => []
  | 10 :: rest => 10 :: qpEncodeCR rest
  | 13 :: rest => [61, 48, 68] ++ qpEncodeCR rest
  | c :: rest => c :: qpEncodeCR rest

theorem qpEncodeCR_no_raw_cr (s : Str) : 13 ∉ qpEncodeCR s := by
  induction s with
  | nil => simp [qpEncodeCR]
  | cons c rest ih =>
      by_cases h10 : c = 10
      · subst h10
        change 13 ∉ 10 :: qpEncodeCR rest
        intro hm
        rcases List.mem_cons.mp hm with h | h
        · exact (by decide : (13 : Nat) ≠ 10) h
        · exact ih h
      · by_cases h13 : c = 13
        · subst h13
          rw [show qpEncodeCR (13 :: rest) = [61, 48, 68] ++ qpEncodeCR rest from by simp [qpEncodeCR]]
          intro hm
          rcases List.mem_append.mp hm with h | h
          · simp at h
          · exact ih h
        · have hstep : qpEncodeCR (c :: rest) = c :: qpEncodeCR rest := by
            simp [qpEncodeCR, h10, h13]
          rw [hstep]
          intro hm
          have hc' : 13 ≠ c := fun h => h13 h.symm
          rcases List.mem_cons.mp hm with h | h
          · exact hc' h
          · exact ih h

theorem qpEncodeCR_examples :
    qpEncodeCR [97, 13, 10, 98] = [97, 61, 48, 68, 10, 98] ∧
      qpEncodeCR [13] = [61, 48, 68] ∧
      qpEncodeCR [10] = [10] := by decide

structure QpWriterState where
  binary : Bool
  buffer : Str
  closed : Bool

def qpWriterNew (binary : Bool) : QpWriterState := ⟨binary, [], false⟩

def qpWriterWrite (w : QpWriterState) (data : Str) : Option (Nat × QpWriterState) :=
  if w.closed then none
  else some (data.length, { w with buffer := w.buffer ++ data })

def qpWriterClose (w : QpWriterState) : QpWriterState × Str :=
  ({ w with closed := true }, qpEncodeCR w.buffer)

theorem qpWriterWrite_after_close (w : QpWriterState) (h : w.closed = true) (data : Str) :
    qpWriterWrite w data = none := by
  simp [qpWriterWrite, h]

theorem qpWriterWrite_appends (w : QpWriterState) (h : w.closed = false) (data : Str) :
    (qpWriterWrite w data).map (fun p => p.2.buffer) = some (w.buffer ++ data) := by
  simp [qpWriterWrite, h]

theorem qpWriterClose_sets_closed (w : QpWriterState) :
    (qpWriterClose w).1.closed = true := rfl

theorem qpWriterClose_no_cr (w : QpWriterState) :
    13 ∉ (qpWriterClose w).2 :=
  qpEncodeCR_no_raw_cr w.buffer

end QprintDeep

namespace MultipartDeep

/-- Transport padding/line ending after a delimiter marker. -/
def mpDelimTail : Str → Bool
  | [] => true
  | 32 :: rest => mpDelimTail rest
  | 9 :: rest => mpDelimTail rest
  | 13 :: rest => mpDelimTail rest
  | 10 :: rest => mpDelimTail rest
  | _ => false

def mpDelimEndOK (tail : Str) : Bool :=
  mpDelimTail tail

theorem mpDelimTail_all_padding (tail : Str) (h : mpDelimTail tail = true) :
    ∀ c ∈ tail, c = 32 ∨ c = 9 ∨ c = 13 ∨ c = 10 := by
  induction tail with
  | nil => intro c hc; simp at hc
  | cons c rest ih =>
      by_cases h32 : c = 32
      · subst h32
        change mpDelimTail rest = true at h
        intro x hx; rcases List.mem_cons.mp hx with rfl | hx
        · exact Or.inl rfl
        · exact ih h x hx
      · by_cases h9 : c = 9
        · subst h9
          change mpDelimTail rest = true at h
          intro x hx; rcases List.mem_cons.mp hx with rfl | hx
          · exact Or.inr (Or.inl rfl)
          · exact ih h x hx
        · by_cases h13 : c = 13
          · subst h13
            change mpDelimTail rest = true at h
            intro x hx; rcases List.mem_cons.mp hx with rfl | hx
            · exact Or.inr (Or.inr (Or.inl rfl))
            · exact ih h x hx
          · by_cases h10 : c = 10
            · subst h10
              change mpDelimTail rest = true at h
              intro x hx; rcases List.mem_cons.mp hx with rfl | hx
              · exact Or.inr (Or.inr (Or.inr rfl))
              · exact ih h x hx
            · exfalso
              have hfalse : mpDelimTail (c :: rest) = false := by
                simp [mpDelimTail, h32, h9, h13, h10]
              rw [hfalse] at h; cases h

theorem mpDelimTail_rejects_text (c : Nat) (rest : Str)
    (h32 : c ≠ 32) (h9 : c ≠ 9) (h13 : c ≠ 13) (h10 : c ≠ 10) :
    mpDelimTail (c :: rest) = false := by
  simp [mpDelimTail, h32, h9, h13, h10]

theorem mpDelimEndOK_examples :
    mpDelimEndOK [] = true ∧
      mpDelimEndOK [13, 10] = true ∧
      mpDelimEndOK [32, 9, 10] = true ∧
      mpDelimEndOK [97] = false ∧
      mpDelimEndOK [13, 10, 97] = false := by decide

/-- `multipart_reader_next_part` state: `done` is sticky. -/
structure MpReader where
  pos : Nat
  done : Bool

def mpReaderNext (r : MpReader) : Option (MpReader × Nat) :=
  if r.done then none
  else some ({ r with pos := r.pos + 1 }, r.pos)

theorem mpReaderNext_done_sticky (r : MpReader) (h : r.done = true) :
    mpReaderNext r = none := by
  simp [mpReaderNext, h]

theorem mpReaderNext_pos_increases (r : MpReader) (h : r.done = false) :
    (mpReaderNext r).map (fun p => p.1.pos) = some (r.pos + 1) := by
  simp [mpReaderNext, h]

/-- Header/body split scanner (`multipart_parse_headers_and_body`). -/
def mpSplitHeaderBody : Str → Option (Str × Str)
  | 13 :: 10 :: rest => some ([], rest)
  | 10 :: rest => some ([], rest)
  | c :: rest =>
      match mpSplitHeaderBody rest with
      | some (h, b) => some (c :: h, b)
      | none => none
  | [] => none

theorem mpSplitHeaderBody_spec {data h b : Str}
    (hres : mpSplitHeaderBody data = some (h, b)) :
    data = h ++ [13, 10] ++ b ∨ data = h ++ [10] ++ b := by
  induction data generalizing h b with
  | nil => rw [mpSplitHeaderBody.eq_4] at hres; simp at hres
  | cons c rest ih =>
      by_cases hc13 : c = 13
      · subst hc13
        cases rest with
        | nil =>
            have hnone : mpSplitHeaderBody [13] = none := by
              rw [mpSplitHeaderBody.eq_3]
              · rfl
              · intro r h1 h2; injection h2
              · intro h1; omega
            rw [hnone] at hres; simp at hres
        | cons d ds =>
            by_cases hd10 : d = 10
            · subst hd10
              rw [mpSplitHeaderBody.eq_1 ds] at hres
              rcases hres with ⟨rfl, rfl⟩
              exact Or.inl (by simp)
            · have h1 : ∀ (rest_1 : List Nat), (13:Nat) = 13 → d :: ds = 10 :: rest_1 → False := by
                intro r _ h2
                injection h2 with h3
                exact hd10 h3
              have h2 : (13:Nat) = 10 → False := by omega
              have hstep := mpSplitHeaderBody.eq_3 13 (d :: ds) h1 h2
              rw [hstep] at hres
              cases hh : mpSplitHeaderBody (d :: ds) with
              | none => simp [hh] at hres
              | some p =>
                  rcases p with ⟨h', b'⟩
                  simp [hh] at hres
                  rcases hres with ⟨rfl, rfl⟩
                  rcases ih hh with hs | hs
                  · left; rw [hs]; simp [List.append_assoc]
                  · right; rw [hs]; simp [List.append_assoc]
      · by_cases hc10 : c = 10
        · subst hc10
          rw [mpSplitHeaderBody.eq_2 rest] at hres
          rcases hres with ⟨rfl, rfl⟩
          exact Or.inr (by simp)
        · have h1 : ∀ (rest_1 : List Nat), c = 13 → rest = 10 :: rest_1 → False := by
            intro r h3 _
            exact hc13 h3
          have h2 : c = 10 → False := fun h3 => hc10 h3
          have hstep := mpSplitHeaderBody.eq_3 c rest h1 h2
          rw [hstep] at hres
          cases hh : mpSplitHeaderBody rest with
          | none => simp [hh] at hres
          | some p =>
              rcases p with ⟨h', b'⟩
              simp [hh] at hres
              rcases hres with ⟨rfl, rfl⟩
              rcases ih hh with hs | hs
              · left; rw [hs]; simp [List.append_assoc]
              · right; rw [hs]; simp [List.append_assoc]

def mpIsPrefix : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => decide (a = b) && mpIsPrefix as bs

def mpFindSubstrAux (needle : Str) : Nat → Str → Nat → Option Nat
  | 0, hay, _ => (if mpIsPrefix needle hay then some 0 else none)
  | fuel + 1, hay, i =>
      if mpIsPrefix needle hay then some i
      else
        match hay with
        | [] => none
        | _ :: rest => mpFindSubstrAux needle fuel rest (i + 1)

def mpFindSubstr (needle hay : Str) : Option Nat := mpFindSubstrAux needle (hay.length + 1) hay 0

end MultipartDeep


namespace HtmlDeep

/-- Reverse entity table (`html_entity_name`, `html.x:26-38`). -/
def htmlEntityNameModel (code : Nat) : String :=
  if code = 38 then "amp"
  else if code = 39 then "#39"
  else if code = 60 then "lt"
  else if code = 62 then "gt"
  else if code = 34 then "#34"
  else if code = 160 then "nbsp"
  else if code = 169 then "copy"
  else if code = 174 then "reg"
  else ""

theorem htmlEntityNameModel_examples :
    htmlEntityNameModel 38 = "amp" ∧
      htmlEntityNameModel 60 = "lt" ∧
      htmlEntityNameModel 62 = "gt" ∧
      htmlEntityNameModel 63 = "" := by decide

theorem htmlEntityNameModel_empty_of_other (code : Nat)
    (h1 : code ≠ 38) (h2 : code ≠ 39) (h3 : code ≠ 60) (h4 : code ≠ 62)
    (h5 : code ≠ 34) (h6 : code ≠ 160) (h7 : code ≠ 169) (h8 : code ≠ 174) :
    htmlEntityNameModel code = "" := by
  simp [htmlEntityNameModel, h1, h2, h3, h4, h5, h6, h7, h8]

/-- `html_legacy_named` (`html.x:167-172`): named codepoint in [32,256) except
    `apos`. Uses the existing `namedCodepoint` in `nuance Html` namespace. -/
def htmlLegacyNamedModel : Str → Bool
  | [] => false
  | c :: rest =>
      if c = 97 ∧ rest = [112, 111, 115] then false
      else
        match Html.namedCodepoint (c :: rest) with
        | some v => decide (32 ≤ v ∧ v < 256)
        | none => false

theorem htmlLegacyNamedModel_examples :
    htmlLegacyNamedModel (strLit "amp") = true ∧
      htmlLegacyNamedModel (strLit "nbsp") = true ∧
      htmlLegacyNamedModel (strLit "apos") = false ∧
      htmlLegacyNamedModel (strLit "euro") = false ∧
      htmlLegacyNamedModel (strLit "zzz") = false := by decide

theorem htmlLegacyNamedModel_apos :
    htmlLegacyNamedModel (strLit "apos") = false := by decide

theorem htmlUnescape_trailing_amp :
    Html.htmlUnescape [Html.chAmp] = [Html.chAmp] ∧
      Html.htmlUnescape (strLit "x&") = strLit "x&" := by decide

theorem htmlUnescape_short_numeric :
    Html.htmlUnescape (strLit "&#6") = strLit "&#6" ∧
      Html.htmlUnescape (strLit "&#x") = strLit "&#x" := by decide

theorem htmlUnescape_entity_examples :
    Html.unescapeEntity (strLit "amp") = [38] ∧
      Html.unescapeEntity (strLit "#65") = [65] ∧
      Html.unescapeEntity (strLit "#x41") = [65] ∧
      Html.unescapeEntity (strLit "zzz") = [] := by decide

end HtmlDeep

namespace GuuidDeep

theorem guuid_v4_bits (raw : Str) (hlen : raw.length = 16) :
    Guuid.getAt 6 (Guuid.setVersionVariant raw 4) / 16 = 4 ∧
      Guuid.getAt 8 (Guuid.setVersionVariant raw 4) / 64 = 2 ∧
      Guuid.getAt 0 (Guuid.setVersionVariant raw 4) = Guuid.getAt 0 raw ∧
      (Guuid.setVersionVariant raw 4).length = 16 := by
  have h9 : 9 ≤ raw.length := by omega
  constructor
  · exact Guuid.setVersionVariant_version_nibble raw 4 h9
  constructor
  · exact (Guuid.setVersionVariant_variant_bits raw 4 h9).1
  constructor
  · exact Guuid.setVersionVariant_preserves_other raw 4 0 h9 (by decide) (by decide)
  · rw [Guuid.setVersionVariant_eq_core raw 4 h9]
    unfold Guuid.setVersionVariantByte6
    have h1 : 8 < (Guuid.setAt 6 ((Guuid.getAt 6 raw % 16) + 16 * (4 % 16)) raw).length := by
      rw [Guuid.setAt_length 6 _ raw (by omega)]; omega
    rw [Guuid.setAt_length 8 _ _ h1]
    rw [Guuid.setAt_length 6 _ raw (by omega)]
    exact hlen

/-- `guuid_new_v7` 48-bit big-endian millisecond timestamp bytes. -/
def guuidV7TimestampBytes (ms : Nat) : Str :=
  [ (ms >>> 40) &&& 255, (ms >>> 32) &&& 255, (ms >>> 24) &&& 255,
    (ms >>> 16) &&& 255, (ms >>> 8) &&& 255, ms &&& 255 ]

theorem guuidV7TimestampBytes_length (ms : Nat) : (guuidV7TimestampBytes ms).length = 6 := rfl

theorem guuidV7TimestampBytes_example :
    guuidV7TimestampBytes 0x010203040506 = [1, 2, 3, 4, 5, 6] := by decide

theorem guuidV7TimestampBytes_head (ms : Nat) :
    (guuidV7TimestampBytes ms).head? = some ((ms >>> 40) &&& 255) := rfl

/-- v7 raw layout: timestamp + 10 random bytes with version nibble 7 and
    variant bits `10` in byte 8. -/
def guuidV7Raw (ms : Nat) (rand10 : Str) : Str :=
  let base := guuidV7TimestampBytes ms ++ rand10
  let b6 := Guuid.getAt 6 base
  let b8 := Guuid.getAt 8 base
  Guuid.setAt 8 ((b8 % 64) + 128) (Guuid.setAt 6 ((b6 % 16) + 112) base)

theorem guuidV7Raw_version (ms : Nat) (rand10 : Str) (hr : rand10.length = 10) :
    Guuid.getAt 6 (guuidV7Raw ms rand10) / 16 = 7 := by
  have hts : (guuidV7TimestampBytes ms).length = 6 := rfl
  have hbase : (guuidV7TimestampBytes ms ++ rand10).length = 16 := by
    rw [List.length_append, hts, hr]
  have hset6 : 6 < (guuidV7TimestampBytes ms ++ rand10).length := by omega
  change Guuid.getAt 6
    (Guuid.setAt 8 ((Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64) + 128)
      (Guuid.setAt 6 ((Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112)
        (guuidV7TimestampBytes ms ++ rand10))) / 16 = 7
  have hset8len : 8 < (Guuid.setAt 6 ((Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112)
      (guuidV7TimestampBytes ms ++ rand10)).length := by
    rw [Guuid.setAt_length 6 _ _ hset6]; omega
  rw [Guuid.getAt_setAt_ne 6 8 _ _ (by decide)]
  rw [Guuid.getAt_setAt_same 6 _ _ hset6]
  have hlo : Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16 < 16 := Nat.mod_lt _ (by decide)
  rw [show (Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112 =
      (Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 16 * 7 by omega]
  rw [Nat.add_mul_div_left _ _ (by decide : 0 < 16), Nat.div_eq_of_lt hlo]

theorem guuidV7Raw_variant (ms : Nat) (rand10 : Str) (hr : rand10.length = 10) :
    Guuid.getAt 8 (guuidV7Raw ms rand10) / 64 = 2 ∧
      Guuid.getAt 8 (guuidV7Raw ms rand10) % 64 =
        Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64 := by
  change Guuid.getAt 8
    (Guuid.setAt 8 ((Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64) + 128)
      (Guuid.setAt 6 ((Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112)
        (guuidV7TimestampBytes ms ++ rand10))) / 64 = 2 ∧
    Guuid.getAt 8
      (Guuid.setAt 8 ((Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64) + 128)
        (Guuid.setAt 6 ((Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112)
          (guuidV7TimestampBytes ms ++ rand10))) % 64 =
      Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64
  have hbase16 : (guuidV7TimestampBytes ms ++ rand10).length = 16 := by
    rw [List.length_append]
    have hts : (guuidV7TimestampBytes ms).length = 6 := rfl
    rw [hts, hr]
  have hset6 : 6 < (guuidV7TimestampBytes ms ++ rand10).length := by omega
  have hset8len : 8 < (Guuid.setAt 6 ((Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112)
      (guuidV7TimestampBytes ms ++ rand10)).length := by
    rw [Guuid.setAt_length 6 _ _ hset6]; omega
  rw [Guuid.getAt_setAt_same 8 _ _ hset8len]
  have hmod : Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64 < 64 := Nat.mod_lt _ (by decide)
  have hsum : Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64 + 128 =
      Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64 + 64 * 2 := by omega
  constructor
  · rw [hsum, Nat.add_mul_div_left _ _ (by decide : 0 < 64), Nat.div_eq_of_lt hmod]
  · rw [hsum, Nat.add_mul_mod_self_left]
    exact Nat.mod_mod_of_dvd _ (by decide : 64 ∣ 64)

theorem guuidV7Raw_other_bytes (ms : Nat) (rand10 : Str) (hr : rand10.length = 10)
    (j : Nat) (hj6 : j ≠ 6) (hj8 : j ≠ 8) :
    Guuid.getAt j (guuidV7Raw ms rand10) = Guuid.getAt j (guuidV7TimestampBytes ms ++ rand10) := by
  change Guuid.getAt j
    (Guuid.setAt 8 ((Guuid.getAt 8 (guuidV7TimestampBytes ms ++ rand10) % 64) + 128)
      (Guuid.setAt 6 ((Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112)
        (guuidV7TimestampBytes ms ++ rand10))) =
    Guuid.getAt j (guuidV7TimestampBytes ms ++ rand10)
  have hbase16 : (guuidV7TimestampBytes ms ++ rand10).length = 16 := by
    rw [List.length_append]
    have hts : (guuidV7TimestampBytes ms).length = 6 := rfl
    rw [hts, hr]
  have hset6 : 6 < (guuidV7TimestampBytes ms ++ rand10).length := by omega
  have hset8len : 8 < (Guuid.setAt 6 ((Guuid.getAt 6 (guuidV7TimestampBytes ms ++ rand10) % 16) + 112)
      (guuidV7TimestampBytes ms ++ rand10)).length := by
    rw [Guuid.setAt_length 6 _ _ hset6]; omega
  rw [Guuid.getAt_setAt_ne j 8 _ _ hj8]
  rw [Guuid.getAt_setAt_ne j 6 _ _ hj6]

theorem setVersionVariant_v8_nibble (raw : Str) (hlen : 9 ≤ raw.length) :
    Guuid.getAt 6 (Guuid.setVersionVariant raw 8) / 16 = 8 :=
  Guuid.setVersionVariant_version_nibble raw 8 hlen

theorem setVersionVariant_v15_nibble (raw : Str) (hlen : 9 ≤ raw.length) :
    Guuid.getAt 6 (Guuid.setVersionVariant raw 15) / 16 = 15 :=
  Guuid.setVersionVariant_version_nibble raw 15 hlen

end GuuidDeep

end XDesign.Stdlib.Net2
