/-
  XDesign.Stdlib.Net2b
  --------------------
  Lean models and machine-checked laws for the remaining pure algorithmic code
  in X's networking / HTTP / mail / system standard library:

  * `stdlib/ext/http/cookiejar.x`  (rule matching, public suffix labels,
                                     default path, path/domain/host matching,
                                     cookie URL matching, longest-path sorting)
  * `stdlib/ext/http/textproto.x`  (trimming, code-line parsing, status code
                                     matching, dot blocks, pipeline state)
  * `stdlib/ext/http/websocket.x`  (opcodes, frame headers, masking, frame
                                     encode/parse roundtrips, accept header)
  * `stdlib/ext/http/mail.x`       (atext, unquoting, display names, comment
                                     stripping, address validation/splitting,
                                     header lookup, month/zone helpers)
  * `stdlib/platform/net/neturl.x` (escape validation, character sets,
                                     escape-with-mode, port/host:port parsing,
                                     scheme prefix, dot-segment removal,
                                     path merge, reference resolution)
  * `stdlib/platform/net/netdns.x` (reverse IPv4/IPv6 names, SRV query labels)
  * `stdlib/ext/system/gurlx.x`    (userinfo string/text, unescape_text,
                                     clean path, resolve path/reference)

  Complements `XDesign.Stdlib.NetPath` (which already models generic percent
  encode/decode and query escaping) and `XDesign.Stdlib.Net2` (multipart,
  qprint, html, guuid).

  Conventions
  * Text/bytes are `List Nat` of character codes (ASCII; only values < 256 are
    in the byte domain).  `Option` models `Result` when the error payload is
    irrelevant.  Loops are structural recursion mirroring source control flow.
  * All theorems are proved in Lean core: no Mathlib, no `sorry`, no custom
    axioms, no `native_decide`.  Gaps are documented in
    `formal/ProofLedgerNet2b.md`.
-/
import Init

namespace XDesign.Stdlib.Net2b

abbrev Str := List Nat

-- ===========================================================================
-- 0. Shared helpers
-- ===========================================================================

def strLit (s : String) : Str := s.toList.map Char.toNat

def chDot : Nat := 46
def chSlash : Nat := 47
def chColon : Nat := 58
def chAt : Nat := 64
def chQuote : Nat := 34
def chBackslash : Nat := 92
def chPercent : Nat := 37
def chPlus : Nat := 43
def chSpace : Nat := 32
def chTab : Nat := 9
def chLF : Nat := 10
def chCR : Nat := 13
def chComma : Nat := 44
def chSemi : Nat := 59
def chEq : Nat := 61
def chStar : Nat := 42
def chLPar : Nat := 40
def chRPar : Nat := 41
def chLt : Nat := 60
def chGt : Nat := 62
def chDash : Nat := 45
def chUnderscore : Nat := 95
def chMinus : Nat := 45

-- ASCII whitespace used by the `strings.trim` model beyond Net2: textproto
-- uses the same four bytes (space, tab, LF, CR).
def isWS (c : Nat) : Bool := c == 32 || c == 9 || c == 13 || c == 10

def trimL : Str → Str
  | [] => []
  | c :: cs => if isWS c then trimL cs else c :: cs

def trimR (s : Str) : Str := (trimL s.reverse).reverse

def trim (s : Str) : Str := trimR (trimL s)

def HeadOK (s : Str) : Prop :=
  s = [] ∨ ∃ c cs, s = c :: cs ∧ isWS c = false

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

/-- ASCII lowercase conversion (the stdlib's `strings.to_lower` delegates to a
    runtime Unicode lowering; the model is restricted to ASCII letters). -/
def lowerChar (c : Nat) : Nat := if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def lowerStr : Str → Str
  | [] => []
  | c :: cs => lowerChar c :: lowerStr cs

theorem lowerStr_length (s : Str) : (lowerStr s).length = s.length := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [lowerStr, ih]

theorem lowerStr_append (a b : Str) : lowerStr (a ++ b) = lowerStr a ++ lowerStr b := by
  induction a with
  | nil => rfl
  | cons c cs ih => simp [lowerStr, ih]

theorem lowerStr_idempotent (s : Str) : lowerStr (lowerStr s) = lowerStr s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : lowerChar (lowerChar c) = lowerChar c := by
        unfold lowerChar
        by_cases h : 65 ≤ c ∧ c ≤ 90 <;> simp [h] <;> omega
      simp [lowerStr, hc, ih]

def isPrefix : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | c :: cs, d :: ds => (c == d) && isPrefix cs ds

theorem isPrefix_append_self (p q : Str) : isPrefix p (p ++ q) = true := by
  induction p with
  | nil => rfl
  | cons c cs ih => simp [isPrefix, ih]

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

def isSuffix (p s : Str) : Bool := isPrefix p.reverse s.reverse

theorem isSuffix_append_self (p q : Str) : isSuffix p (q ++ p) = true := by
  unfold isSuffix
  rw [List.reverse_append]
  exact isPrefix_append_self p.reverse q.reverse

theorem isSuffix_iff_exists (p s : Str) :
    isSuffix p s = true ↔ ∃ pre, s = pre ++ p := by
  unfold isSuffix
  constructor
  · intro h
    rcases isPrefix_exists p.reverse s.reverse h with ⟨t, ht⟩
    refine ⟨t.reverse, ?_⟩
    have := congrArg List.reverse ht
    simpa [List.reverse_reverse] using this
  · rintro ⟨pre, rfl⟩
    exact isSuffix_append_self p pre

def nth : Str → Nat → Option Nat
  | [], _ => none
  | c :: _, 0 => some c
  | _ :: cs, i + 1 => nth cs i

theorem nth_append_prefix (a b : Str) {i : Nat} (h : i < a.length) :
    nth (a ++ b) i = nth a i := by
  induction a generalizing i with
  | nil => simp at h
  | cons c cs ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp only [List.cons_append]
          apply ih
          simp only [List.length_cons] at h
          omega

theorem nth_append_length (a : Str) (x : Nat) (rest : Str) :
    nth (a ++ x :: rest) a.length = some x := by
  induction a with
  | nil => rfl
  | cons c cs ih =>
      simp only [List.cons_append, List.length_cons]
      exact ih

theorem isPrefix_nth {p s : Str} (h : isPrefix p s = true) {i : Nat}
    (hi : i < p.length) : nth s i = nth p i := by
  rcases isPrefix_exists p s h with ⟨t, rfl⟩
  exact nth_append_prefix p t hi

def lastChar (s : Str) : Option Nat := s.getLast?

theorem lastChar_append_single (a : Str) (x : Nat) :
    lastChar (a ++ [x]) = some x := by
  unfold lastChar
  rw [List.getLast?_append]
  simp

-- ===========================================================================
-- 1. Cookie jar (`stdlib/ext/http/cookiejar.x`)
-- ===========================================================================

namespace Cookiejar

/-- One public-suffix rule, pre-split into labels.  `except` is true for rules
    written with a leading `!`; `parts` holds the labels of the exception
    (with `!` removed). -/
structure Rule where
  except : Bool
  parts : List Str

/-- Single label match: `*` matches any nonempty label, anything else is
    literal equality (`cookiejar_rule_matches`, lines 65-81). -/
def labelMatch (ruleLabel hostLabel : Str) : Bool :=
  if ruleLabel = [chStar] then hostLabel ≠ [] else ruleLabel = hostLabel

theorem labelMatch_star_iff (l : Str) :
    labelMatch [chStar] l = true ↔ l ≠ [] := by
  unfold labelMatch
  by_cases h : l = []
  · simp [h]
  · simp [h]

theorem labelMatch_literal_iff (r l : Str) (hr : r ≠ [chStar]) :
    labelMatch r l = true ↔ r = l := by
  unfold labelMatch
  simp [hr]

theorem labelMatch_star_nonempty (c : Nat) (cs : Str) :
    labelMatch [chStar] (c :: cs) = true := by
  unfold labelMatch
  simp

theorem labelMatch_star_empty : labelMatch [chStar] [] = false := by
  decide

/-- Compare rule labels against host labels from the right (the model takes
    the reversed label lists).  A rule of `m` parts matches when `m ≤ n` and
    each label matches (`cookiejar_rule_matches`, lines 65-81). -/
def ruleMatchFromRight : List Str → List Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | r :: rs, l :: ls => labelMatch r l && ruleMatchFromRight rs ls

theorem ruleMatchFromRight_cons_iff (r : Str) (rs ls : List Str) (l : Str) :
    ruleMatchFromRight (r :: rs) (l :: ls) = true ↔
      labelMatch r l = true ∧ ruleMatchFromRight rs ls = true := by
  simp [ruleMatchFromRight, Bool.and_eq_true]

theorem ruleMatchFromRight_length_le (rs ls : List Str)
    (h : ruleMatchFromRight rs ls = true) : rs.length ≤ ls.length := by
  induction rs generalizing ls with
  | nil => simp
  | cons r rs ih =>
      cases ls with
      | nil => simp [ruleMatchFromRight] at h
      | cons l ls =>
          simp only [ruleMatchFromRight, Bool.and_eq_true] at h
          have h' := ih ls h.2
          simp only [List.length_cons]
          omega

/-- Additional host labels farther to the left never disturb a match that
    already fits inside the existing labels. -/
theorem ruleMatchFromRight_prefix_mono (rs ls extra : List Str)
    (hlen : rs.length ≤ ls.length) :
    ruleMatchFromRight rs (ls ++ extra) = ruleMatchFromRight rs ls := by
  induction rs generalizing ls with
  | nil => rfl
  | cons r rs ih =>
      cases ls with
      | nil => simp at hlen
      | cons l ls =>
          have hlen' : rs.length ≤ ls.length := by
            simp only [List.length_cons] at hlen
            omega
          simp only [ruleMatchFromRight, List.cons_append]
          rw [ih ls hlen']

theorem ruleMatchFromRight_no_star_iff (rs ls : List Str)
    (h : ∀ r ∈ rs, r ≠ [chStar]) :
    ruleMatchFromRight rs ls = true ↔ ∃ extra, ls = rs ++ extra := by
  induction rs generalizing ls with
  | nil => exact ⟨fun _ => ⟨ls, by simp⟩, fun _ => rfl⟩
  | cons r rs ih =>
      have hr : r ≠ [chStar] := h r (by simp)
      have hrs : ∀ x ∈ rs, x ≠ [chStar] := fun x hx => h x (by simp [hx])
      cases ls with
      | nil =>
          constructor
          · simp [ruleMatchFromRight]
          · rintro ⟨extra, he⟩
            simp at he
      | cons l ls =>
          rw [ruleMatchFromRight_cons_iff, labelMatch_literal_iff r l hr, ih ls hrs]
          constructor
          · rintro ⟨hrl, extra, he⟩
            exact ⟨extra, by simp [hrl, he]⟩
          · rintro ⟨extra, he⟩
            simp only [List.cons_append] at he
            injection he with h1 h2
            exact ⟨h1.symm, extra, h2⟩

/-- Source `cookiejar_rule_matches (rule, labels, n)` on split labels: rules
    with zero parts never match; otherwise compare from the right. -/
def ruleMatches (rule labels : List Str) : Bool :=
  decide (rule ≠ []) && ruleMatchFromRight rule.reverse labels.reverse

theorem ruleMatches_nil (labels : List Str) : ruleMatches [] labels = false := by
  simp [ruleMatches]

theorem ruleMatches_length_le (rule labels : List Str)
    (h : ruleMatches rule labels = true) : rule.length ≤ labels.length := by
  unfold ruleMatches at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  have hrev := ruleMatchFromRight_length_le rule.reverse labels.reverse h.2
  rw [List.length_reverse, List.length_reverse] at hrev
  exact hrev

theorem ruleMatches_prefix_mono (rule labels extra : List Str)
    (hm : ruleMatches rule labels = true) :
    ruleMatches rule (extra ++ labels) = true := by
  unfold ruleMatches at hm ⊢
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hm ⊢
  refine ⟨hm.1, ?_⟩
  rw [List.reverse_append]
  have hlen : rule.reverse.length ≤ labels.reverse.length := by
    have := ruleMatchFromRight_length_le rule.reverse labels.reverse hm.2
    simpa using this
  rw [ruleMatchFromRight_prefix_mono rule.reverse labels.reverse extra.reverse hlen]
  exact hm.2

theorem ruleMatches_no_star_suffix (rule labels : List Str)
    (h : ∀ r ∈ rule, r ≠ [chStar]) :
    ruleMatches rule labels = true ↔
      rule ≠ [] ∧ ∃ extra, labels = extra ++ rule := by
  unfold ruleMatches
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  have hrev : ∀ r ∈ rule.reverse, r ≠ [chStar] := by
    intro r hr
    exact h r (List.mem_reverse.mp hr)
  have hiff := ruleMatchFromRight_no_star_iff rule.reverse labels.reverse hrev
  constructor
  · rintro ⟨hne, hm⟩
    rcases hiff.mp hm with ⟨extraRev, he⟩
    refine ⟨hne, extraRev.reverse, ?_⟩
    have := congrArg List.reverse he
    simpa [List.reverse_reverse] using this
  · rintro ⟨hne, extra, rfl⟩
    refine ⟨hne, ?_⟩
    apply hiff.mpr
    refine ⟨extra.reverse, ?_⟩
    simp [List.reverse_append]

/-- Take the last `k` labels (`labels[n-k .. n)` in the source). -/
def lastK (k : Nat) (xs : List Str) : List Str := xs.drop (xs.length - k)

theorem lastK_length (k : Nat) (xs : List Str) (hk : k ≤ xs.length) :
    (lastK k xs).length = k := by
  unfold lastK
  rw [List.length_drop]
  omega

theorem lastK_suffix (k : Nat) (xs : List Str) (hk : k ≤ xs.length) :
    ∃ pre, xs = pre ++ lastK k xs := by
  refine ⟨xs.take (xs.length - k), ?_⟩
  have h := List.take_append_drop (xs.length - k) xs
  have hk' : xs.length - (xs.length - k) = k := by omega
  simpa [lastK, hk'] using h

theorem lastK_one_snoc (pre : List Str) (x : Str) :
    lastK 1 (pre ++ [x]) = [x] := by
  unfold lastK
  have hlen : (pre ++ [x]).length - 1 = pre.length := by simp
  rw [hlen, List.drop_left]

theorem lastK_of_ge (k : Nat) (xs : List Str) (hk : xs.length ≤ k) :
    lastK k xs = xs := by
  unfold lastK
  have h : xs.length - k = 0 := by omega
  rw [h]
  simp

/-- Source exception loop (lines 95-113): first matching exception rule wins. -/
def exceptionLoop : List Rule → List Str → Option (List Str)
  | [], _ => none
  | r :: rs, labels =>
      if r.except = true then
        if 2 ≤ r.parts.length ∧ r.parts.length ≤ labels.length ∧
            ruleMatches r.parts labels = true then
          some (lastK (r.parts.length - 1) labels)
        else exceptionLoop rs labels
      else exceptionLoop rs labels

/-- Longest matching non-exception rule, by part count (lines 114-125). -/
def bestCount : List Rule → List Str → Nat
  | [], _ => 0
  | r :: rs, labels =>
      let b := bestCount rs labels
      if r.except = true then b
      else if ruleMatches r.parts labels = true then max r.parts.length b
      else b

/-- Labels of the public suffix (`cookiejar_public_suffix`, lines 83-137),
    return as a label list (joined with `.` in the source). -/
def publicSuffixLabels (rules : List Rule) (labels : List Str) : List Str :=
  match exceptionLoop rules labels with
  | some out => out
  | none =>
      if labels = [] then []
      else
        let b := bestCount rules labels
        if b = 0 then lastK 1 labels else lastK b labels

theorem exceptionLoop_some_spec (rules : List Rule) (labels : List Str)
    {out : List Str} (h : exceptionLoop rules labels = some out) :
    ∃ k, k ≤ labels.length ∧ out = lastK k labels := by
  induction rules with
  | nil => simp [exceptionLoop] at h
  | cons r rs ih =>
      simp only [exceptionLoop] at h
      cases hb : r.except with
      | false =>
          simp only [hb, Bool.false_eq_true, ↓reduceIte] at h
          exact ih h
      | true =>
          simp only [hb, ↓reduceIte] at h
          by_cases hm : 2 ≤ r.parts.length ∧ r.parts.length ≤ labels.length ∧
              ruleMatches r.parts labels = true
          · simp only [hm, ↓reduceIte] at h
            injection h with hout
            subst hout
            refine ⟨r.parts.length - 1, ?_, rfl⟩
            have hlen : r.parts.length ≤ labels.length :=
              ruleMatches_length_le r.parts labels hm.2.2
            omega
          · simp only [hm, ↓reduceIte] at h
            exact ih h

theorem exceptionLoop_nil (labels : List Str) : exceptionLoop [] labels = none := rfl

theorem exceptionLoop_exception_hit (r : Rule) (rs : List Rule) (labels : List Str)
    (he : r.except = true)
    (h2 : 2 ≤ r.parts.length)
    (hle : r.parts.length ≤ labels.length)
    (hm : ruleMatches r.parts labels = true) :
    exceptionLoop (r :: rs) labels = some (lastK (r.parts.length - 1) labels) := by
  unfold exceptionLoop
  simp [he, h2, hle, hm]

theorem exceptionLoop_skips_normal (r : Rule) (rs : List Rule) (labels : List Str)
    (he : r.except = false) :
    exceptionLoop (r :: rs) labels = exceptionLoop rs labels := by
  simp only [exceptionLoop]
  rw [if_neg]
  intro h
  rw [he] at h
  exact absurd h (by decide)

theorem exceptionLoop_skips_miss_exception (r : Rule) (rs : List Rule) (labels : List Str)
    (he : r.except = true)
    (hmiss : ¬ (2 ≤ r.parts.length ∧ r.parts.length ≤ labels.length ∧
        ruleMatches r.parts labels = true)) :
    exceptionLoop (r :: rs) labels = exceptionLoop rs labels := by
  simp only [exceptionLoop]
  rw [if_pos he]
  rw [if_neg hmiss]

theorem ruleMatches_nil_labels (rule : List Str) : ruleMatches rule [] = false := by
  cases hm : ruleMatches rule [] with
  | false => rfl
  | true =>
      have hle := ruleMatches_length_le rule [] hm
      have hlen : rule.length = 0 := Nat.eq_zero_of_le_zero (by simpa using hle)
      cases rule with
      | nil => simp [ruleMatches] at hm
      | cons r rs => simp at hlen

theorem bestCount_nil_labels (rules : List Rule) : bestCount rules [] = 0 := by
  induction rules with
  | nil => rfl
  | cons r rs ih =>
      simp only [bestCount, ih]
      cases hb : r.except with
      | true => simp
      | false =>
          simp only [Bool.false_eq_true, ↓reduceIte, ruleMatches_nil_labels]

theorem bestCount_le (rules : List Rule) (labels : List Str) :
    bestCount rules labels ≤ labels.length := by
  induction rules with
  | nil => simp [bestCount]
  | cons r rs ih =>
      simp only [bestCount]
      cases hb : r.except with
      | true =>
          simp only [hb, ↓reduceIte]
          exact ih
      | false =>
          simp only [hb, Bool.false_eq_true, ↓reduceIte]
          by_cases hm : ruleMatches r.parts labels = true
          · simp only [hm, ↓reduceIte]
            have hlen := ruleMatches_length_le r.parts labels hm
            omega
          · simp only [hm, ↓reduceIte]
            exact ih

theorem publicSuffix_exception_priority (r : Rule) (rs : List Rule) (labels : List Str)
    (he : r.except = true) (h2 : 2 ≤ r.parts.length)
    (hle : r.parts.length ≤ labels.length)
    (hm : ruleMatches r.parts labels = true) :
    publicSuffixLabels (r :: rs) labels = lastK (r.parts.length - 1) labels := by
  unfold publicSuffixLabels
  rw [exceptionLoop_exception_hit r rs labels he h2 hle hm]

theorem publicSuffix_normal (rules : List Rule) (labels : List Str)
    (hno : exceptionLoop rules labels = none) (hn : labels ≠ []) :
    publicSuffixLabels rules labels =
      (if bestCount rules labels = 0 then lastK 1 labels
       else lastK (bestCount rules labels) labels) := by
  unfold publicSuffixLabels
  rw [hno]
  simp [hn]

theorem publicSuffix_default_single (rules : List Rule) (labels : List Str)
    (hno : exceptionLoop rules labels = none)
    (hbest : bestCount rules labels = 0) (hn : labels ≠ []) :
    publicSuffixLabels rules labels = lastK 1 labels := by
  rw [publicSuffix_normal rules labels hno hn, if_pos hbest]

theorem publicSuffix_best (rules : List Rule) (labels : List Str)
    (hno : exceptionLoop rules labels = none)
    (hbest : bestCount rules labels ≠ 0) :
    publicSuffixLabels rules labels = lastK (bestCount rules labels) labels := by
  have hn : labels ≠ [] := by
    intro h
    subst h
    exact hbest (bestCount_nil_labels rules)
  rw [publicSuffix_normal rules labels hno hn, if_neg hbest]

theorem publicSuffixLabels_length_le (rules : List Rule) (labels : List Str) :
    (publicSuffixLabels rules labels).length ≤ labels.length := by
  unfold publicSuffixLabels
  cases h : exceptionLoop rules labels with
  | some out =>
      rcases exceptionLoop_some_spec rules labels h with ⟨k, hk, hout⟩
      rw [hout]
      rw [lastK_length k labels hk]
      exact hk
  | none =>
      by_cases hn : labels = []
      · simp [hn]
      · simp only [hn, ↓reduceIte]
        by_cases hb : bestCount rules labels = 0
        · simp only [hb, ↓reduceIte]
          have h1 : 1 ≤ labels.length := by
            cases labels with
            | nil => exact absurd rfl hn
            | cons x xs => simp
          rw [lastK_length 1 labels h1]
          exact h1
        · simp only [hb, ↓reduceIte]
          have hle := bestCount_le rules labels
          rw [lastK_length (bestCount rules labels) labels hle]
          exact hle

theorem publicSuffixLabels_suffix (rules : List Rule) (labels : List Str) :
    ∃ pre, labels = pre ++ publicSuffixLabels rules labels := by
  unfold publicSuffixLabels
  cases h : exceptionLoop rules labels with
  | some out =>
      rcases exceptionLoop_some_spec rules labels h with ⟨k, hk, hout⟩
      rw [hout]
      exact lastK_suffix k labels hk
  | none =>
      by_cases hn : labels = []
      · simp [hn]
      · simp only [hn, ↓reduceIte]
        by_cases hb : bestCount rules labels = 0
        · simp only [hb, ↓reduceIte]
          have h1 : 1 ≤ labels.length := by
            cases labels with
            | nil => exact absurd rfl hn
            | cons x xs => simp
          exact lastK_suffix 1 labels h1
        · simp only [hb, ↓reduceIte]
          exact lastK_suffix (bestCount rules labels) labels (bestCount_le rules labels)

/-- Normalized comparison used by `cookiejar_is_public_suffix` (lines 143-147),
    expressed on split labels: the domain is itself its public suffix and is
    nonempty. -/
def isPublicSuffixLabels (rules : List Rule) (labels : List Str) : Bool :=
  decide (publicSuffixLabels rules labels = labels) && decide (labels ≠ [])

theorem isPublicSuffixLabels_iff (rules : List Rule) (labels : List Str) :
    isPublicSuffixLabels rules labels = true ↔
      publicSuffixLabels rules labels = labels ∧ labels ≠ [] := by
  unfold isPublicSuffixLabels
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem isPublicSuffixLabels_empty_rules_iff (labels : List Str)
    (hn : labels ≠ []) :
    isPublicSuffixLabels [] labels = true ↔ labels.length = 1 := by
  have hlen1 : 1 ≤ labels.length := by
    cases labels with
    | nil => exact absurd rfl hn
    | cons x xs => simp
  have hpub : publicSuffixLabels [] labels = lastK 1 labels := by
    rw [publicSuffix_default_single [] labels rfl (bestCount_nil_labels []) hn]
  rw [isPublicSuffixLabels_iff, hpub]
  constructor
  · rintro ⟨heq, _⟩
    have h1 := congrArg List.length heq
    rw [lastK_length 1 labels hlen1] at h1
    exact h1.symm
  · intro hlen
    constructor
    · rw [lastK_of_ge 1 labels (by omega)]
    · exact hn

-- ---- default path (`cookiejar_default_path`, lines 149-161) ----------------

/-- Split at the last `/`: returns `(before, after)` where the slash itself is
    dropped (`before ++ [47] ++ after = input`) and `after` has no slash. -/
def splitLastSlash : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      match splitLastSlash cs with
      | some (a, b) => some (c :: a, b)
      | none => if c = chSlash then some ([], cs) else none

theorem splitLastSlash_member {s : Str} (h : splitLastSlash s = none)
    {c : Nat} (hm : c ∈ s) : c ≠ chSlash := by
  induction s with
  | nil => simp at hm
  | cons d ds ih =>
      simp only [splitLastSlash] at h
      cases hds : splitLastSlash ds with
      | some p =>
          rw [hds] at h
          cases h
      | none =>
          rw [hds] at h
          rcases List.mem_cons.mp hm with rfl | hmem
          · intro heq
            simp only [heq, ↓reduceIte] at h
            cases h
          · exact ih hds hmem

theorem splitLastSlash_spec {s : Str} {pre suf : Str}
    (h : splitLastSlash s = some (pre, suf)) :
    s = pre ++ chSlash :: suf ∧ chSlash ∉ suf := by
  induction s generalizing pre suf with
  | nil => simp [splitLastSlash] at h
  | cons c cs ih =>
      simp only [splitLastSlash] at h
      cases hcs : splitLastSlash cs with
      | some p =>
          rw [hcs] at h
          obtain ⟨a, b⟩ := p
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨hpre, hsuf⟩
          subst hpre; subst hsuf
          rcases ih hcs with ⟨heqs, hnos⟩
          constructor
          · simp [heqs]
          · exact hnos
      | none =>
          rw [hcs] at h
          by_cases hc : c = chSlash
          · subst hc
            simp only [↓reduceIte, Option.some.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, rfl⟩
            constructor
            · simp
            · intro hm
              exact absurd rfl (splitLastSlash_member hcs hm)
          · simp only [hc, ↓reduceIte] at h
            cases h

theorem splitLastSlash_exists_of_mem {s : Str} (hm : chSlash ∈ s) :
    ∃ pre suf, splitLastSlash s = some (pre, suf) := by
  cases h : splitLastSlash s with
  | some p => exact ⟨p.1, p.2, rfl⟩
  | none =>
      have := splitLastSlash_member h hm
      exact absurd rfl this

/-- Model of `cookiejar_default_path` (lines 149-161). -/
def defaultPath (p : Str) : Str :=
  match p with
  | [] => [chSlash]
  | c :: cs =>
      if c ≠ chSlash then [chSlash]
      else
        match splitLastSlash p with
        | none => [chSlash]
        | some (pre, _) => if pre = [] then [chSlash] else pre

theorem defaultPath_nil : defaultPath [] = [chSlash] := rfl

theorem defaultPath_no_leading_slash {c : Nat} {cs : Str} (h : c ≠ chSlash) :
    defaultPath (c :: cs) = [chSlash] := by
  unfold defaultPath
  simp [h]

theorem defaultPath_starts_slash (p : Str) :
    ∃ t, defaultPath p = chSlash :: t := by
  cases p with
  | nil => exact ⟨[], by simp [defaultPath]⟩
  | cons c cs =>
      by_cases hc : c = chSlash
      · subst hc
        unfold defaultPath
        simp only [ne_eq, not_true_eq_false, ↓reduceIte]
        split
        · exact ⟨[], rfl⟩
        · rename_i pre suf hsp
          rcases splitLastSlash_spec hsp with ⟨heq, _⟩
          by_cases hpre : pre = []
          · simp [hpre]
          · simp only [hpre, ↓reduceIte]
            cases pre with
            | nil => exact absurd rfl hpre
            | cons d ds =>
                have hpeq : chSlash :: cs = d :: (ds ++ chSlash :: suf) := by
                  rw [heq]
                  simp
                injection hpeq with hfirst _
                have hd : d = chSlash := hfirst.symm
                show ∃ t, d :: ds = chSlash :: t
                exact ⟨ds, by rw [hd]⟩
      · unfold defaultPath
        simp [hc]

theorem defaultPath_drops_last_segment (p : Str) (hp : p ≠ []) :
    defaultPath p ≠ [] ∧ (defaultPath p).length ≤ p.length := by
  have hs := defaultPath_starts_slash p
  constructor
  · rcases hs with ⟨t, ht⟩; rw [ht]; simp
  · cases p with
    | nil => exact absurd rfl hp
    | cons c cs =>
        by_cases hc : c = chSlash
        · subst hc
          unfold defaultPath
          simp only [ne_eq, not_true_eq_false, ↓reduceIte]
          cases hsp : splitLastSlash (chSlash :: cs) with
          | none => simp
          | some res =>
              obtain ⟨pre, suf⟩ := res
              simp only
              by_cases hpre : pre = []
              · simp [hpre]
              · simp only [hpre, ↓reduceIte]
                rcases splitLastSlash_spec hsp with ⟨heq, _⟩
                rw [heq]
                have hprepos : 0 < pre.length := by
                  cases pre with
                  | nil => exact absurd rfl hpre
                  | cons x xs => simp
                simp only [List.length_append, List.length_cons]
                omega
        · unfold defaultPath
          simp [hc]

theorem defaultPath_examples :
    defaultPath (strLit "/a/b") = strLit "/a" ∧
    defaultPath (strLit "/a/") = strLit "/a" ∧
    defaultPath (strLit "/a") = strLit "/" ∧
    defaultPath (strLit "/") = strLit "/" ∧
    defaultPath (strLit "abc") = strLit "/" ∧
    defaultPath (strLit "") = strLit "/" := by decide

-- ---- path matching (`cookiejar_path_matches`, lines 163-173) --------------

/-- Normalize the request path: empty or not starting with `/` becomes `/`. -/
def normReq : Str → Str
  | [] => [chSlash]
  | c :: cs => if c = chSlash then c :: cs else [chSlash]

def pathMatches (cookie req : Str) : Bool :=
  let r := normReq req
  if cookie = [] then true
  else if r = cookie then true
  else if isPrefix cookie r then
    (lastChar cookie == some chSlash) ||
      ((cookie.length < r.length) && (nth r cookie.length == some chSlash))
  else false

theorem normReq_ne_nil (s : Str) : normReq s ≠ [] := by
  cases s with
  | nil => simp [normReq]
  | cons c cs =>
      unfold normReq
      by_cases h : c = chSlash
      · simp [h]
      · simp [h]

theorem normReq_head_slash (s : Str) :
    ∃ t, normReq s = chSlash :: t := by
  cases s with
  | nil => exact ⟨[], rfl⟩
  | cons c cs =>
      unfold normReq
      by_cases h : c = chSlash
      · simp [h]
      · simp [h]

theorem pathMatches_empty_cookie (req : Str) : pathMatches [] req = true := by
  simp [pathMatches]

theorem pathMatches_normalizes_empty (cookie : Str) :
    pathMatches cookie [] = pathMatches cookie [chSlash] := by
  simp [pathMatches, normReq]

theorem pathMatches_normalizes_relative (cookie : Str) {c : Nat} {cs : Str}
    (h : c ≠ chSlash) :
    pathMatches cookie (c :: cs) = pathMatches cookie [chSlash] := by
  simp [pathMatches, normReq, h]

theorem pathMatches_exact (cookie req : Str) (h : normReq req = cookie) :
    pathMatches cookie req = true := by
  have hne : cookie ≠ [] := by rw [← h]; exact normReq_ne_nil req
  unfold pathMatches
  rw [h]
  simp [hne]

theorem pathMatches_prefix_slash' (cookie : Str) (rest : Str)
    (hc : cookie ≠ []) (hhead : cookie.head? = some chSlash) :
    pathMatches cookie (cookie ++ chSlash :: rest) = true := by
  have hnorm : normReq (cookie ++ chSlash :: rest) = cookie ++ chSlash :: rest := by
    cases cookie with
    | nil => exact absurd rfl hc
    | cons c cs =>
        simp only [List.cons_append] at hhead ⊢
        have hc' : c = chSlash := by simpa using hhead
        subst hc'
        rfl
  unfold pathMatches
  rw [hnorm]
  have hne : cookie ++ chSlash :: rest ≠ cookie := by
    intro he
    have := congrArg List.length he
    simp at this
  have hpre : isPrefix cookie (cookie ++ chSlash :: rest) = true :=
    isPrefix_append_self cookie (chSlash :: rest)
  have hnth : nth (cookie ++ chSlash :: rest) cookie.length = some chSlash :=
    nth_append_length cookie chSlash rest
  simp [hc, hne, hpre, hnth]

theorem pathMatches_prefix_trailing_slash (cookie : Str) (rest : Str)
    (hhead : cookie.head? = some chSlash)
    (hlast : lastChar cookie = some chSlash) :
    pathMatches cookie (cookie ++ rest) = true := by
  cases cookie with
  | nil => simp at hhead
  | cons c cs =>
      change some c = some chSlash at hhead
      injection hhead with hc0
      subst hc0
      have hnorm : normReq ((chSlash :: cs) ++ rest) = (chSlash :: cs) ++ rest := rfl
      have hpre : isPrefix (chSlash :: cs) ((chSlash :: cs) ++ rest) = true :=
        isPrefix_append_self (chSlash :: cs) rest
      unfold pathMatches
      rw [hnorm]
      by_cases hrest : rest = []
      · subst hrest
        simp [hlast]
      · have hne : (chSlash :: cs) ++ rest ≠ chSlash :: cs := by
          intro he
          have hlen := congrArg List.length he
          simp only [List.length_append, List.length_cons] at hlen
          have hpos : 0 < rest.length := by
            cases rest with
            | nil => exact absurd rfl hrest
            | cons d ds => simp
          omega
        have hpre' : isPrefix (chSlash :: cs) (chSlash :: (cs ++ rest)) = true := by
          simpa [List.cons_append] using hpre
        have hne' : chSlash :: (cs ++ rest) ≠ chSlash :: cs := by
          simpa [List.cons_append] using hne
        simp [hne', hpre', hlast]

theorem pathMatches_rejects_sibling_prefix (cookie : Str) (d : Nat) (rest : Str)
    (hc : cookie ≠ []) (hhead : cookie.head? = some chSlash)
    (hlast : lastChar cookie ≠ some chSlash) (hd : d ≠ chSlash) :
    pathMatches cookie (cookie ++ d :: rest) = false := by
  have hnorm : normReq (cookie ++ d :: rest) = cookie ++ d :: rest := by
    cases cookie with
    | nil => exact absurd rfl hc
    | cons c cs =>
        simp only [List.cons_append] at hhead ⊢
        have hc' : c = chSlash := by simpa using hhead
        subst hc'
        rfl
  unfold pathMatches
  rw [hnorm]
  have hne : cookie ++ d :: rest ≠ cookie := by
    intro he
    have := congrArg List.length he
    simp at this
  have hpre : isPrefix cookie (cookie ++ d :: rest) = true :=
    isPrefix_append_self cookie (d :: rest)
  have hnth : nth (cookie ++ d :: rest) cookie.length = some d :=
    nth_append_length cookie d rest
  have hneOpt : (nth (cookie ++ d :: rest) cookie.length == some chSlash) = false := by
    rw [hnth]
    simp [hd]
  have hlastb : (lastChar cookie == some chSlash) = false := by
    cases h : lastChar cookie <;> simp_all
  simp [hc, hne, hpre, hlastb, hneOpt]

theorem pathMatches_refl_iff (p : Str) :
    pathMatches p p = true ↔ p = [] ∨ p.head? = some chSlash := by
  cases p with
  | nil => simp [pathMatches]
  | cons c cs =>
      by_cases hc : c = chSlash
      · subst hc; simp [pathMatches, normReq]
      · have hnorm : normReq (c :: cs) = [chSlash] := by simp [normReq, hc]
        have hheadne : (c :: cs).head? ≠ some chSlash := by simp [hc]
        have hne : c :: cs ≠ [] := by simp
        have hnotEq : ¬ ([chSlash] = c :: cs) := by
          intro h; injection h with h1 _; exact hc h1.symm
        have hpre : isPrefix (c :: cs) [chSlash] = false := by
          cases cs with
          | nil => simp [isPrefix, hc]
          | cons d ds => simp [isPrefix, hc]
        simp [pathMatches, hnorm, hne, hnotEq, hpre, hheadne]
        exact hc

theorem pathMatches_length_le (cookie req : Str)
    (h : pathMatches cookie req = true) (hc : cookie ≠ []) :
    cookie.length ≤ (normReq req).length := by
  unfold pathMatches at h
  by_cases hreq : normReq req = cookie
  · rw [hreq]
    exact Nat.le_refl _
  · simp only [hc, ↓reduceIte, hreq, ↓reduceIte] at h
    split at h
    · rename_i hpre
      exact isPrefix_length_le cookie (normReq req) hpre
    · cases h

-- ---- domain matching (`cookiejar_domain_matches`, lines 175-179) ----------

/-- Raw boundary suffix helper retained for label-level reasoning; the
    hardened source canonicalizes case/dots and rejects IP suffix matching. -/
def domainMatchesLegacy (host cookieDomain : Str) : Bool :=
  (host == cookieDomain) || isSuffix (chDot :: cookieDomain) host

theorem domainMatchesLegacy_refl (d : Str) : domainMatchesLegacy d d = true := by
  unfold domainMatchesLegacy
  simp

theorem domainMatchesLegacy_subdomain (pre d : Str) :
    domainMatchesLegacy (pre ++ chDot :: d) d = true := by
  unfold domainMatchesLegacy
  have h : isSuffix (chDot :: d) (pre ++ chDot :: d) = true :=
    isSuffix_append_self (chDot :: d) pre
  simp [h]

theorem domainMatchesLegacy_iff (host d : Str) :
    domainMatchesLegacy host d = true ↔
      host = d ∨ ∃ pre, host = pre ++ chDot :: d := by
  unfold domainMatchesLegacy
  rw [Bool.or_eq_true, beq_iff_eq, isSuffix_iff_exists]

theorem domainMatchesLegacy_length_le (host d : Str)
    (h : domainMatchesLegacy host d = true) :
    d.length ≤ host.length := by
  rcases (domainMatchesLegacy_iff host d).mp h with rfl | ⟨pre, rfl⟩
  · exact Nat.le_refl _
  · simp only [List.length_append, List.length_cons]
    omega

theorem domainMatchesLegacy_rejects_nonboundary :
    domainMatchesLegacy (strLit "badexample.com") (strLit "example.com") = false := by
  decide

theorem domainMatchesLegacy_empty_domain_iff (host : Str) :
    domainMatchesLegacy host [] = true ↔ host = [] ∨ ∃ pre, host = pre ++ [chDot] :=
  domainMatchesLegacy_iff host []

-- ---- hardened canonicalization / IP / domain-text / domain matching -------

def dropLeadingDot : Str → Str
  | [] => []
  | c :: rest => if c = chDot then rest else c :: rest

def dropTrailingDot (s : Str) : Str :=
  match s.reverse with
  | c :: rest => if c = chDot then rest.reverse else s
  | [] => s

def canonicalHost (host : Str) : Str :=
  dropTrailingDot (lowerStr host)

def canonicalDomain (domain : Str) : Str :=
  dropTrailingDot (dropLeadingDot (lowerStr domain))

def byteIn (target : Nat) : Str → Bool
  | [] => false
  | c :: cs => if c = target then true else byteIn target cs

def splitDotsAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = chDot then cur.reverse :: splitDotsAux [] cs
      else splitDotsAux (c :: cur) cs

def splitDots (s : Str) : List Str := splitDotsAux [] s

def octetDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def octetValAux : Str → Nat → Nat
  | [], acc => acc
  | c :: cs, acc =>
      if octetDigit c = true then octetValAux cs (acc * 10 + (c - 48))
      else 999

def octetOK (s : Str) : Bool :=
  s ≠ [] ∧ s.length ≤ 3 ∧
    (s.length = 1 ∨ s.head? ≠ some 48) ∧
    s.all octetDigit = true ∧ octetValAux s 0 ≤ 255

/-- Strict dotted-quad or colon/percent IP host test (`cookiejar_host_is_ip`). -/
def hostIsIP (host : Str) : Bool :=
  byteIn 58 host || byteIn 37 host ||
    (match splitDots host with
     | [a, b, c, d] =>
         octetOK a && octetOK b && octetOK c && octetOK d
     | _ => false)

def domainByteOK (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    c = 45 ∨ c = 46 ∨ c = 95)

def noDoubleDot : Str → Bool
  | [] => true
  | [_] => true
  | c :: d :: ds => decide (¬ (c = chDot ∧ d = chDot)) && noDoubleDot (d :: ds)

def domainTextOK (d : Str) : Bool :=
  d ≠ [] ∧ d.head? ≠ some chDot ∧ d.getLast? ≠ some chDot ∧
    d.all domainByteOK = true ∧ noDoubleDot d

def domainMatches (host cookieDomain : Str) : Bool :=
  let h := canonicalHost host
  let d := canonicalDomain cookieDomain
  if d = [] then false
  else if h = d then true
  else if hostIsIP d then false
  else d.length < h.length && isSuffix (chDot :: d) h

theorem canonicalHost_examples :
    canonicalHost (strLit "API.Example.COM.") = strLit "api.example.com" ∧
      canonicalHost (strLit "example.com") = strLit "example.com" := by decide

theorem canonicalDomain_examples :
    canonicalDomain (strLit ".Example.COM.") = strLit "example.com" ∧
      canonicalDomain (strLit "..x") = strLit ".x" := by decide

theorem hostIsIP_examples :
    hostIsIP (strLit "127.0.0.1") = true ∧
      hostIsIP (strLit "::1") = true ∧
      hostIsIP (strLit "fe80::1%eth0") = true ∧
      hostIsIP (strLit "256.1.1.1") = false ∧
      hostIsIP (strLit "01.2.3.4") = false ∧
      hostIsIP (strLit "example.com") = false := by decide

theorem domainTextOK_examples :
    domainTextOK (strLit "example.com") = true ∧
      domainTextOK (strLit "sub-1.example.com") = true ∧
      domainTextOK (strLit ".example.com") = false ∧
      domainTextOK (strLit "example.com.") = false ∧
      domainTextOK (strLit "exa..mple.com") = false ∧
      domainTextOK (strLit "exa mple.com") = false ∧
      domainTextOK [] = false := by decide

theorem domainMatches_examples :
    domainMatches (strLit "A.Example.COM") (strLit "example.com") = true ∧
      domainMatches (strLit "api.example.com") (strLit ".Example.COM.") = true ∧
      domainMatches (strLit "example.com.") (strLit "example.com") = true ∧
      domainMatches (strLit "x.127.0.0.1") (strLit "127.0.0.1") = false ∧
      domainMatches (strLit "badexample.com") (strLit "example.com") = false ∧
      domainMatches (strLit "example.com") (strLit "") = false := by decide

theorem domainMatches_empty_domain (host : Str) :
    domainMatches host [] = false := by
  unfold domainMatches canonicalDomain dropLeadingDot dropTrailingDot lowerStr
  simp

theorem domainMatches_rejects_nonboundary :
    domainMatches (strLit "badexample.com") (strLit "example.com") = false := by
  decide

theorem domainMatches_ip_no_suffix :
    domainMatches (strLit "x.127.0.0.1") (strLit "127.0.0.1") = false := by
  decide

-- ---- host validation (`cookiejar_host_ok`, lines 181-190) -----------------

def hostCharOK (c : Nat) : Bool :=
  c != chSlash && c != chSpace && c != chTab && c != chColon

def hostOK (s : Str) : Bool := decide (s ≠ []) && s.all hostCharOK

theorem hostOK_iff (s : Str) :
    hostOK s = true ↔ s ≠ [] ∧ ∀ c ∈ s, hostCharOK c = true := by
  unfold hostOK
  rw [Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true]

theorem hostOK_nil : hostOK [] = false := by decide

theorem hostOK_char_props {s : Str} (h : hostOK s = true) :
    s ≠ [] ∧ ∀ c ∈ s, c ≠ chSlash ∧ c ≠ chSpace ∧ c ≠ chTab ∧ c ≠ chColon := by
  rcases (hostOK_iff s).mp h with ⟨hne, hall⟩
  refine ⟨hne, ?_⟩
  intro c hc
  have hcok := hall c hc
  unfold hostCharOK at hcok
  simp only [Bool.and_eq_true, bne_iff_ne] at hcok
  exact ⟨hcok.1.1.1, hcok.1.1.2, hcok.1.2, hcok.2⟩

theorem hostOK_rejects_slash (pre suf : Str) :
    hostOK (pre ++ chSlash :: suf) = false := by
  by_cases h : hostOK (pre ++ chSlash :: suf) = true
  · have hc := hostOK_char_props h
    have hm : chSlash ∈ pre ++ chSlash :: suf := by simp
    exact absurd rfl (hc.2 chSlash hm).1
  · cases hb : hostOK (pre ++ chSlash :: suf) <;> simp_all

theorem hostOK_examples :
    hostOK (strLit "example.com") = true ∧
    hostOK (strLit "127.0.0.1") = true ∧
    hostOK (strLit "[::1]") = false ∧
    hostOK (strLit "a b") = false ∧
    hostOK (strLit "") = false := by decide

-- ---- cookie URL matching (`cookiejar_cookie_matches_url`) and scheme ------

structure Cookie where
  secure : Bool
  hostOnly : Bool
  domain : Str
  path : Str

def cookieMatchesL (ck : Cookie) (hostL schemeL path : Str) : Bool :=
  (!ck.secure || schemeL == strLit "https") &&
  (if ck.hostOnly then canonicalHost hostL == canonicalDomain ck.domain
   else domainMatches hostL ck.domain) &&
  pathMatches ck.path path

def cookieMatches (ck : Cookie) (host scheme path : Str) : Bool :=
  cookieMatchesL ck (lowerStr host) (lowerStr scheme) path

theorem cookieMatchesL_secure_non_https (ck : Cookie) (hostL schemeL path : Str)
    (hs : ck.secure = true) (hne : schemeL ≠ strLit "https") :
    cookieMatchesL ck hostL schemeL path = false := by
  unfold cookieMatchesL
  simp [hs, hne]

theorem cookieMatchesL_secure_https (ck : Cookie) (hostL schemeL path : Str)
    (hs : ck.secure = true) (he : schemeL = strLit "https") :
    cookieMatchesL ck hostL schemeL path =
      ((if ck.hostOnly then canonicalHost hostL == canonicalDomain ck.domain
        else domainMatches hostL ck.domain) &&
        pathMatches ck.path path) := by
  unfold cookieMatchesL
  simp [hs, he]

theorem cookieMatchesL_host_only (ck : Cookie) (hostL schemeL path : Str)
    (ho : ck.hostOnly = true) (hs : ck.secure = false) :
    cookieMatchesL ck hostL schemeL path =
      ((canonicalHost hostL == canonicalDomain ck.domain) &&
        pathMatches ck.path path) := by
  unfold cookieMatchesL
  simp [ho, hs]

theorem cookieMatchesL_domain_subdomain (ck : Cookie) (pre schemeL path : Str)
    (ho : ck.hostOnly = false) (hs : ck.secure = false)
    (hdm : domainMatches (pre ++ chDot :: ck.domain) ck.domain = true) :
    cookieMatchesL ck (pre ++ chDot :: ck.domain) schemeL path =
      pathMatches ck.path path := by
  unfold cookieMatchesL
  simp [ho, hs, hdm]

theorem cookieMatchesL_domain_example :
    cookieMatchesL
        ({ secure := false, hostOnly := false,
           domain := strLit ".Example.COM", path := strLit "/x" } : Cookie)
        (strLit "api.example.com") (strLit "https") (strLit "/x/y") = true := by
  decide

def schemeAllowed (scheme : Str) : Bool :=
  let s := lowerStr scheme
  (s == strLit "http") || (s == strLit "https")

theorem schemeAllowed_iff (scheme : Str) :
    schemeAllowed scheme = true ↔ lowerStr scheme = strLit "http" ∨
      lowerStr scheme = strLit "https" := by
  unfold schemeAllowed
  simp [Bool.or_eq_true, beq_iff_eq]

theorem schemeAllowed_examples :
    schemeAllowed (strLit "http") = true ∧
    schemeAllowed (strLit "HTTPS") = true ∧
    schemeAllowed (strLit "ftp") = false ∧
    schemeAllowed (strLit "") = false := by decide

/-- Filtering stage of `cookiejar_jar_cookies` (lines 204-214): non-http(s)
    schemes return no cookies at all. -/
def filterCookies (ck : Cookie) (cookies : List Cookie) (host scheme path : Str) : List Cookie :=
  if schemeAllowed scheme then
    cookies.filter (fun c => cookieMatches c host scheme path)
  else []

theorem filterCookies_non_http (ck : Cookie) (cookies : List Cookie)
    (host scheme path : Str) (h : schemeAllowed scheme = false) :
    filterCookies ck cookies host scheme path = [] := by
  unfold filterCookies
  simp [h]

theorem filterCookies_length_le (ck : Cookie) (cookies : List Cookie)
    (host scheme path : Str) :
    (filterCookies ck cookies host scheme path).length ≤ cookies.length := by
  unfold filterCookies
  by_cases h : schemeAllowed scheme = true
  · simp only [h, ↓reduceIte]
    exact List.length_filter_le _ _
  · have hf : schemeAllowed scheme = false := by
      cases hb : schemeAllowed scheme with
      | true => exact absurd hb h
      | false => rfl
    simp [hf]

theorem filterCookies_mem (ck : Cookie) (cookies : List Cookie)
    (host scheme path : Str) (c : Cookie) :
    c ∈ filterCookies ck cookies host scheme path ↔
      schemeAllowed scheme = true ∧ c ∈ cookies ∧
        cookieMatches c host scheme path = true := by
  unfold filterCookies
  by_cases h : schemeAllowed scheme = true
  · simp [h, List.mem_filter]
  · have hf : schemeAllowed scheme = false := by
      cases hb : schemeAllowed scheme with
      | true => exact absurd hb h
      | false => rfl
    simp [hf]

-- ---- longest-path-first insertion sort (lines 215-226) --------------------

def pathLen (c : Cookie) : Nat := c.path.length

def insertByPath (cur : Cookie) : List Cookie → List Cookie
  | [] => [cur]
  | x :: xs =>
      if pathLen x < pathLen cur then cur :: x :: xs
      else x :: insertByPath cur xs

theorem insertByPath_length (cur : Cookie) (xs : List Cookie) :
    (insertByPath cur xs).length = xs.length + 1 := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      unfold insertByPath
      split
      · rfl
      · simp [ih]

theorem insertByPath_mem (cur : Cookie) (xs : List Cookie) (y : Cookie) :
    y ∈ insertByPath cur xs ↔ y = cur ∨ y ∈ xs := by
  induction xs with
  | nil => simp [insertByPath]
  | cons x xs ih =>
      unfold insertByPath
      split
      · simp
      · simp [ih, or_assoc, or_comm, or_left_comm]

def SortedByPath : List Cookie → Prop
  | [] => True
  | x :: xs => (∀ y ∈ xs, pathLen y ≤ pathLen x) ∧ SortedByPath xs

theorem sortedByPath_tail {x : Cookie} {xs : List Cookie}
    (h : SortedByPath (x :: xs)) :
    (∀ y ∈ xs, pathLen y ≤ pathLen x) ∧ SortedByPath xs := h

theorem insertByPath_sorted (cur : Cookie) (xs : List Cookie)
    (hs : SortedByPath xs) : SortedByPath (insertByPath cur xs) := by
  induction xs with
  | nil => simp [insertByPath, SortedByPath]
  | cons x xs ih =>
      unfold insertByPath
      by_cases hlt : pathLen x < pathLen cur
      · simp only [hlt, ↓reduceIte]
        rcases hs with ⟨hxall, hsxs⟩
        constructor
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · exact Nat.le_of_lt hlt
          · have := hxall y hy'
            omega
        · exact ⟨hxall, hsxs⟩
      · have hge : pathLen cur ≤ pathLen x := by omega
        simp only [hlt, ↓reduceIte]
        have ih' := ih hs.2
        constructor
        · intro y hy
          rw [insertByPath_mem cur xs y] at hy
          rcases hy with rfl | hy'
          · exact hge
          · exact hs.1 y hy'
        · exact ih'

def sortByPathAux : List Cookie → List Cookie → List Cookie
  | sorted, [] => sorted
  | sorted, x :: xs => sortByPathAux (insertByPath x sorted) xs

def sortByPath (xs : List Cookie) : List Cookie := sortByPathAux [] xs

theorem sortByPathAux_sorted (sorted xs : List Cookie)
    (hs : SortedByPath sorted) : SortedByPath (sortByPathAux sorted xs) := by
  induction xs generalizing sorted with
  | nil => exact hs
  | cons x xs ih =>
      unfold sortByPathAux
      exact ih (insertByPath x sorted) (insertByPath_sorted x sorted hs)

theorem sortByPath_sorted (xs : List Cookie) : SortedByPath (sortByPath xs) :=
  sortByPathAux_sorted [] xs trivial

theorem sortByPathAux_length (sorted xs : List Cookie) :
    (sortByPathAux sorted xs).length = sorted.length + xs.length := by
  induction xs generalizing sorted with
  | nil => simp [sortByPathAux]
  | cons x xs ih =>
      unfold sortByPathAux
      rw [ih (insertByPath x sorted), insertByPath_length]
      simp only [List.length_cons]
      omega

theorem sortByPath_length (xs : List Cookie) :
    (sortByPath xs).length = xs.length := by
  unfold sortByPath
  simpa using sortByPathAux_length [] xs

theorem sortByPathAux_mem (sorted xs : List Cookie) (y : Cookie) :
    y ∈ sortByPathAux sorted xs ↔ y ∈ sorted ∨ y ∈ xs := by
  induction xs generalizing sorted with
  | nil => simp [sortByPathAux]
  | cons x xs ih =>
      unfold sortByPathAux
      rw [ih (insertByPath x sorted), insertByPath_mem]
      simp only [List.mem_cons]
      constructor
      · rintro ((rfl | hs) | hxs)
        · exact Or.inr (Or.inl rfl)
        · exact Or.inl hs
        · exact Or.inr (Or.inr hxs)
      · rintro (hs | rfl | hxs)
        · exact Or.inl (Or.inr hs)
        · exact Or.inl (Or.inl rfl)
        · exact Or.inr hxs

theorem sortByPath_mem (xs : List Cookie) (y : Cookie) :
    y ∈ sortByPath xs ↔ y ∈ xs := by
  unfold sortByPath
  rw [sortByPathAux_mem]
  simp

theorem insertByPath_append_of_ge (cur : Cookie) (xs : List Cookie)
    (hge : ∀ x ∈ xs, pathLen cur ≤ pathLen x) :
    insertByPath cur xs = xs ++ [cur] := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      unfold insertByPath
      have hx : pathLen cur ≤ pathLen x := hge x (by simp)
      have hnot : ¬ (pathLen x < pathLen cur) := by omega
      simp only [hnot, ↓reduceIte]
      rw [ih (fun y hy => hge y (by simp [hy]))]
      simp

theorem sortedByPath_append_single_le (xs : List Cookie) (cur : Cookie)
    (hs : SortedByPath xs) (hge : ∀ x ∈ xs, pathLen cur ≤ pathLen x) :
    SortedByPath (xs ++ [cur]) := by
  induction xs with
  | nil => simp [SortedByPath]
  | cons x xs ih =>
      rcases hs with ⟨hxall, hsxs⟩
      have ih' := ih hsxs (fun y hy => hge y (by simp [hy]))
      constructor
      · intro y hy
        rcases List.mem_append.mp hy with hmem | hmem
        · exact hxall y hmem
        · simp at hmem
          subst hmem
          exact hge x (by simp)
      · exact ih'

theorem sortByPathAux_append_of_sorted (sorted xs : List Cookie)
    (hs : SortedByPath sorted) (hx : SortedByPath xs)
    (hge : ∀ s ∈ sorted, ∀ c ∈ xs, pathLen c ≤ pathLen s) :
    sortByPathAux sorted xs = sorted ++ xs := by
  induction xs generalizing sorted with
  | nil => simp [sortByPathAux]
  | cons x rest ih =>
      rcases hx with ⟨hxle, hxrest⟩
      have hxge : ∀ s ∈ sorted, pathLen x ≤ pathLen s :=
        fun s hsm => hge s hsm x (by simp)
      have hins : insertByPath x sorted = sorted ++ [x] :=
        insertByPath_append_of_ge x sorted hxge
      unfold sortByPathAux
      rw [hins]
      have hs' : SortedByPath (sorted ++ [x]) :=
        sortedByPath_append_single_le sorted x hs hxge
      have hge' : ∀ s ∈ sorted ++ [x], ∀ c ∈ rest, pathLen c ≤ pathLen s := by
        intro s hsm c hcm
        rcases List.mem_append.mp hsm with hsm' | hsm'
        · exact hge s hsm' c (by simp [hcm])
        · simp at hsm'
          subst hsm'
          exact hxle c hcm
      have ih' := ih (sorted ++ [x]) hs' hxrest hge'
      rw [ih']
      simp [List.append_assoc]

theorem sortByPath_eq_self_of_sorted (xs : List Cookie) (hs : SortedByPath xs) :
    sortByPath xs = xs := by
  unfold sortByPath
  have h := sortByPathAux_append_of_sorted [] xs trivial hs
    (by intro s hsm; simp at hsm)
  simpa using h

theorem sortByPath_idempotent (xs : List Cookie) :
    sortByPath (sortByPath xs) = sortByPath xs :=
  sortByPath_eq_self_of_sorted (sortByPath xs) (sortByPath_sorted xs)


-- ---- prefix / SameSite pure helpers --------------------------------------

def prefixValid (name : Str) (secure hasDomain hostOnly : Bool) (path : Str) : Bool :=
  if isPrefix (strLit "__Secure-") name then secure
  else if isPrefix (strLit "__Host-") name then
    secure && !hasDomain && hostOnly && path = [chSlash]
  else true

theorem prefixValid_examples :
    prefixValid (strLit "__Secure-a") true false true (strLit "/") = true ∧
      prefixValid (strLit "__Secure-a") false false true (strLit "/") = false ∧
      prefixValid (strLit "__Host-a") true false true (strLit "/") = true ∧
      prefixValid (strLit "__Host-a") false false true (strLit "/") = false ∧
      prefixValid (strLit "__Host-a") true true true (strLit "/") = false ∧
      prefixValid (strLit "__Host-a") true false true (strLit "/x") = false ∧
      prefixValid (strLit "plain") false true false (strLit "/x") = true := by decide

def parseSameSite (text : Str) : Str :=
  let lower := lowerStr (trim text)
  if lower = strLit "strict" then strLit "strict"
  else if lower = strLit "lax" then strLit "lax"
  else if lower = strLit "none" then strLit "none"
  else []

def sameSiteAllows (sameSite : Str) (isSameSite isTopLevel isSafeMethod isHttps : Bool) : Bool :=
  let mode := parseSameSite sameSite
  if mode = strLit "strict" then isSameSite
  else if mode = strLit "none" then
    if isSameSite then true else isHttps
  else
    if isSameSite then true else isTopLevel && isSafeMethod

theorem parseSameSite_examples :
    parseSameSite (strLit " LAX ") = strLit "lax" ∧
      parseSameSite (strLit "None") = strLit "none" ∧
      parseSameSite (strLit "bogus") = [] := by decide

theorem sameSiteAllows_examples :
    sameSiteAllows (strLit "strict") true true true true = true ∧
      sameSiteAllows (strLit "strict") false true true true = false ∧
      sameSiteAllows (strLit "lax") false true true true = true ∧
      sameSiteAllows (strLit "lax") false true false true = false ∧
      sameSiteAllows (strLit "none") false false false false = false ∧
      sameSiteAllows (strLit "none") false false false true = true ∧
      sameSiteAllows (strLit "") false true true false = true := by decide

-- ---- jar storage state loop (`cookiejar_jar_set_cookies`) -----------------

/-- Stored cookie with the fields updated by the jar loop: key (name, domain,
    path), security flags, and MaxAge (nonnegative inserts, negative deletes). -/
structure JarCookie where
  name : Str
  domain : Str
  path : Str
  secure : Bool
  hostOnly : Bool
  maxAge : Int
  deriving DecidableEq, Repr

def SameKey (a b : JarCookie) : Prop :=
  a.name = b.name ∧ a.domain = b.domain ∧ a.path = b.path

def sameKeyB (a b : JarCookie) : Bool :=
  (a.name == b.name) && (a.domain == b.domain) && (a.path == b.path)

theorem sameKeyB_iff (a b : JarCookie) :
    sameKeyB a b = true ↔ SameKey a b := by
  unfold sameKeyB SameKey
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

theorem sameKeyB_refl (a : JarCookie) : sameKeyB a a = true :=
  (sameKeyB_iff a a).mpr ⟨rfl, rfl, rfl⟩

/-- Remove any existing cookie with the same (name, domain, path). -/
def jarDropKey (c : JarCookie) (jar : List JarCookie) : List JarCookie :=
  jar.filter (fun x => !(sameKeyB x c))

/-- One iteration of the `jar_set_cookies` loop: replace same-key entries, then
    store the incoming cookie only when `max_age >= 0` (deletion otherwise). -/
def jarSetOne (jar : List JarCookie) (c : JarCookie) : List JarCookie :=
  let kept := jarDropKey c jar
  if 0 ≤ c.maxAge then kept ++ [c] else kept

theorem jarSetOne_eq_kept_append (jar : List JarCookie) (c : JarCookie)
    (hm : 0 ≤ c.maxAge) :
    jarSetOne jar c = jarDropKey c jar ++ [c] := by
  unfold jarSetOne
  dsimp only
  rw [if_pos hm]

theorem jarSetOne_same_key_only_new (jar : List JarCookie) (c x : JarCookie)
    (hx : x ∈ jarSetOne jar c) (hkey : SameKey x c) :
    x = c ∧ 0 ≤ c.maxAge := by
  unfold jarSetOne at hx
  dsimp only at hx
  by_cases hm : 0 ≤ c.maxAge
  · rw [if_pos hm] at hx
    rcases List.mem_append.mp hx with hkept | hnew
    · unfold jarDropKey at hkept
      rw [List.mem_filter] at hkept
      have hb : sameKeyB x c = true := (sameKeyB_iff x c).mpr hkey
      simp [hb] at hkept
    · simp only [List.mem_singleton] at hnew
      exact ⟨hnew, hm⟩
  · rw [if_neg hm] at hx
    unfold jarDropKey at hx
    rw [List.mem_filter] at hx
    have hb : sameKeyB x c = true := (sameKeyB_iff x c).mpr hkey
    simp [hb] at hx

theorem jarSetOne_inserts (jar : List JarCookie) (c : JarCookie)
    (hm : 0 ≤ c.maxAge) : c ∈ jarSetOne jar c := by
  unfold jarSetOne
  dsimp only
  rw [if_pos hm]
  simp

theorem jarSetOne_deletes (jar : List JarCookie) (c : JarCookie)
    (hm : ¬ (0 ≤ c.maxAge)) : jarSetOne jar c = jarDropKey c jar := by
  unfold jarSetOne
  dsimp only
  rw [if_neg hm]

theorem jarSetOne_preserves_unrelated (jar : List JarCookie) (c x : JarCookie)
    (hx : x ∈ jar) (hkey : ¬ SameKey x c) :
    x ∈ jarSetOne jar c := by
  have hb : sameKeyB x c = false := by
    cases h : sameKeyB x c with
    | false => rfl
    | true => exact absurd ((sameKeyB_iff x c).mp h) hkey
  have hfx : x ∈ jarDropKey c jar := by
    unfold jarDropKey
    rw [List.mem_filter]
    exact ⟨hx, by simp [hb]⟩
  unfold jarSetOne
  dsimp only
  by_cases hm : 0 ≤ c.maxAge
  · rw [if_pos hm]
    exact List.mem_append.mpr (Or.inl hfx)
  · rw [if_neg hm]
    exact hfx

theorem jarSetOne_drop_not_mem (jar : List JarCookie) (c x : JarCookie)
    (hkey : SameKey x c) (hne : x ≠ c) : x ∉ jarSetOne jar c := by
  intro hx
  exact hne (jarSetOne_same_key_only_new jar c x hx hkey).1

theorem jarSetOne_length_le (jar : List JarCookie) (c : JarCookie) :
    (jarSetOne jar c).length ≤ jar.length + 1 := by
  unfold jarSetOne
  dsimp only
  by_cases hm : 0 ≤ c.maxAge
  · rw [if_pos hm]
    have hf : (jarDropKey c jar).length ≤ jar.length := by
      unfold jarDropKey
      exact List.length_filter_le _ _
    simp only [List.length_append, List.length_singleton]
    omega
  · rw [if_neg hm]
    have hf : (jarDropKey c jar).length ≤ jar.length := by
      unfold jarDropKey
      exact List.length_filter_le _ _
    omega

theorem jarSetOne_length_deletion (jar : List JarCookie) (c : JarCookie)
    (hm : ¬ (0 ≤ c.maxAge)) : (jarSetOne jar c).length ≤ jar.length := by
  rw [jarSetOne_deletes jar c hm]
  exact List.length_filter_le _ _

theorem jarFilter_reapply (c : JarCookie) (jar : List JarCookie) :
    List.filter (fun x => !(sameKeyB x c)) (List.filter (fun x => !(sameKeyB x c)) jar) =
      List.filter (fun x => !(sameKeyB x c)) jar := by
  rw [List.filter_filter]
  induction jar with
  | nil => rfl
  | cons a as ih =>
      by_cases hb : sameKeyB a c = true
      · simp [hb]
      · simp [hb, ih]

theorem jarSetOne_idem (jar : List JarCookie) (c : JarCookie) :
    jarSetOne (jarSetOne jar c) c = jarSetOne jar c := by
  by_cases hm : 0 ≤ c.maxAge
  · rw [jarSetOne_eq_kept_append jar c hm, jarSetOne_eq_kept_append _ c hm]
    have hfilter : List.filter (fun x => !(sameKeyB x c))
        (jarDropKey c jar ++ [c]) = jarDropKey c jar := by
      rw [List.filter_append]
      have hnone : List.filter (fun x => !(sameKeyB x c)) [c] = [] := by
        simp [sameKeyB_refl c]
      rw [hnone, List.append_nil]
      exact jarFilter_reapply c jar
    unfold jarDropKey at hfilter ⊢
    rw [hfilter]
  · rw [jarSetOne_deletes jar c hm, jarSetOne_deletes _ c hm]
    unfold jarDropKey
    exact jarFilter_reapply c jar

/-- Fold over incoming cookies, mirroring the `while i < cookies.length` loop. -/
def jarSetAllAux (jar : List JarCookie) : List JarCookie → List JarCookie
  | [] => jar
  | c :: rest => jarSetAllAux (jarSetOne jar c) rest

def jarSetAll (jar : List JarCookie) (cookies : List JarCookie) : List JarCookie :=
  jarSetAllAux jar cookies

theorem jarSetAllAux_length_le (jar : List JarCookie) (cookies : List JarCookie) :
    (jarSetAllAux jar cookies).length ≤ jar.length + cookies.length := by
  induction cookies generalizing jar with
  | nil => simp [jarSetAllAux]
  | cons c rest ih =>
      rw [jarSetAllAux]
      have hrest := ih (jarSetOne jar c)
      have h := jarSetOne_length_le jar c
      simp only [List.length_cons]
      omega

theorem jarSetAll_length_le (jar : List JarCookie) (cookies : List JarCookie) :
    (jarSetAll jar cookies).length ≤ jar.length + cookies.length :=
  jarSetAllAux_length_le jar cookies

theorem jarSetAllAux_deletion_length (jar : List JarCookie) (cookies : List JarCookie)
    (hall : ∀ c ∈ cookies, c.maxAge < 0) :
    (jarSetAllAux jar cookies).length ≤ jar.length := by
  induction cookies generalizing jar with
  | nil => simp [jarSetAllAux]
  | cons c rest ih =>
      rw [jarSetAllAux]
      have hc : c.maxAge < 0 := hall c (by simp)
      have hlen : (jarSetOne jar c).length ≤ jar.length :=
        jarSetOne_length_deletion jar c (by omega)
      have hrest := ih (jarSetOne jar c) (fun x hx => hall x (by simp [hx]))
      omega

theorem jarSetAll_deletion_length (jar : List JarCookie) (cookies : List JarCookie)
    (hall : ∀ c ∈ cookies, c.maxAge < 0) :
    (jarSetAll jar cookies).length ≤ jar.length :=
  jarSetAllAux_deletion_length jar cookies hall

theorem jarSetAllAux_preserves_final (jar : List JarCookie) (cookies : List JarCookie)
    (x : JarCookie) (hx : x ∈ jar)
    (hkeep : ∀ c ∈ cookies, ¬ SameKey x c) :
    x ∈ jarSetAllAux jar cookies := by
  induction cookies generalizing jar with
  | nil => exact hx
  | cons c rest ih =>
      rw [jarSetAllAux]
      apply ih
      · exact jarSetOne_preserves_unrelated jar c x hx (hkeep c (by simp))
      · intro d hd
        exact hkeep d (by simp [hd])

theorem jarSetAll_preserves_untouched (jar : List JarCookie) (cookies : List JarCookie)
    (x : JarCookie) (hx : x ∈ jar)
    (hkeep : ∀ c ∈ cookies, ¬ SameKey x c) :
    x ∈ jarSetAll jar cookies :=
  jarSetAllAux_preserves_final jar cookies x hx hkeep

/-- Every member of the folded jar is either an untouched pre-existing cookie
    or an incoming cookie with nonnegative MaxAge (supporting the replacement /
    deletion contracts of `jar_set_cookies`). -/
theorem jarSetAllAux_mem_cases (jar : List JarCookie) (cookies : List JarCookie)
    (x : JarCookie) (hx : x ∈ jarSetAllAux jar cookies) :
    x ∈ jar ∨ ∃ c ∈ cookies, SameKey x c ∧ x = c ∧ 0 ≤ c.maxAge := by
  induction cookies generalizing jar with
  | nil => exact Or.inl hx
  | cons c rest ih =>
      rw [jarSetAllAux] at hx
      rcases ih (jarSetOne jar c) hx with hjar | ⟨d, hd, hkey, hxd, hma⟩
      · by_cases hkc : SameKey x c
        · have hres := jarSetOne_same_key_only_new jar c x hjar hkc
          refine Or.inr ⟨c, by simp, ?_, hres.1, hres.2⟩
          rw [hres.1]
          exact ⟨rfl, rfl, rfl⟩
        · left
          unfold jarSetOne at hjar
          dsimp only at hjar
          by_cases hm : 0 ≤ c.maxAge
          · rw [if_pos hm] at hjar
            rcases List.mem_append.mp hjar with hf | hnew
            · unfold jarDropKey at hf
              exact (List.mem_filter.mp hf).1
            · simp only [List.mem_singleton] at hnew
              have hb : sameKeyB c c = true := sameKeyB_refl c
              have hb' : sameKeyB x c = true := by rw [hnew]; exact hb
              exact absurd ((sameKeyB_iff x c).mp hb') hkc
          · rw [if_neg hm] at hjar
            unfold jarDropKey at hjar
            exact (List.mem_filter.mp hjar).1
      · exact Or.inr ⟨d, by simp [hd], hkey, hxd, hma⟩

theorem jarSetAll_mem_cases (jar : List JarCookie) (cookies : List JarCookie)
    (x : JarCookie) (hx : x ∈ jarSetAll jar cookies) :
    x ∈ jar ∨ ∃ c ∈ cookies, SameKey x c ∧ x = c ∧ 0 ≤ c.maxAge :=
  jarSetAllAux_mem_cases jar cookies x hx

end Cookiejar

-- ===========================================================================
-- 2. Text protocol helpers (`stdlib/ext/http/textproto.x`)
-- ===========================================================================

namespace Textproto

/-- `textproto_is_space_byte` (lines 86-88). -/
def isSpaceByte (b : Nat) : Bool := isWS b

theorem isSpaceByte_iff (b : Nat) :
    isSpaceByte b = true ↔ b = 32 ∨ b = 9 ∨ b = 10 ∨ b = 13 := by
  unfold isSpaceByte isWS
  simp only [Bool.or_eq_true, beq_iff_eq]
  constructor
  · rintro (((h | h) | h) | h)
    · exact Or.inl h
    · exact Or.inr (Or.inl h)
    · exact Or.inr (Or.inr (Or.inr h))
    · exact Or.inr (Or.inr (Or.inl h))
  · rintro (h | h | h | h)
    · exact Or.inl (Or.inl (Or.inl h))
    · exact Or.inl (Or.inl (Or.inr h))
    · exact Or.inr h
    · exact Or.inl (Or.inr h)

/-- `textproto_trim_bytes` / `textproto_trim_string` (lines 90-112) on the
    shared ASCII whitespace model. -/
def trimBytes (s : Str) : Str := trim s

theorem trimBytes_idempotent (s : Str) : trimBytes (trimBytes s) = trimBytes s :=
  trim_idempotent s

theorem trimBytes_length_le (s : Str) : (trimBytes s).length ≤ s.length :=
  trim_length_le s

theorem trimBytes_eq_self_of_no_ws (s : Str)
    (h : ∀ c ∈ s, isSpaceByte c = false) : trimBytes s = s := by
  apply trim_eq_self_of_no_ws
  intro c hc
  exact h c hc

-- ---- line reader (`textproto_read_line_bytes`, lines 256-297) -------------

/-- Pure model of `textproto_read_line_bytes` over the remaining input bytes.
    Returns the line content together with the unread remainder.  A line
    terminated by LF or CR (including CRLF) is returned even when empty;
    `none` is reserved for clean EOF on empty input.  A CR not followed by LF
    leaves the next byte unread, matching `reader.unread`. -/
def readLineGo (acc : Str) : Str → Option (Str × Str)
  | [] => if acc = [] then none else some (acc.reverse, [])
  | c :: cs =>
      if c = chLF then some (acc.reverse, cs)
      else if c = chCR then
        match cs with
        | [] => some (acc.reverse, [])
        | d :: ds =>
            if d = chLF then some (acc.reverse, ds)
            else some (acc.reverse, d :: ds)
      else readLineGo (c :: acc) cs

def readLine (s : Str) : Option (Str × Str) := readLineGo [] s

theorem readLineGo_some (acc s : Str) (h : acc ≠ [] ∨ s ≠ []) :
    ∃ line rest, readLineGo acc s = some (line, rest) := by
  induction s generalizing acc with
  | nil =>
      rcases h with hacc | hs
      · exact ⟨acc.reverse, [], by simp [readLineGo, hacc]⟩
      · exact absurd rfl hs
  | cons c cs ih =>
      unfold readLineGo
      by_cases hlf : c = chLF
      · rw [if_pos hlf]
        exact ⟨acc.reverse, cs, rfl⟩
      · rw [if_neg hlf]
        by_cases hcr : c = chCR
        · rw [if_pos hcr]
          cases cs with
          | nil => exact ⟨acc.reverse, [], rfl⟩
          | cons d ds =>
              dsimp only
              by_cases hdlf : d = chLF
              · rw [if_pos hdlf]
                exact ⟨acc.reverse, ds, rfl⟩
              · rw [if_neg hdlf]
                exact ⟨acc.reverse, d :: ds, rfl⟩
        · rw [if_neg hcr]
          exact ih (c :: acc) (Or.inl (by simp))

theorem readLine_nil : readLine [] = none := by decide

theorem readLine_some_of_ne_nil (s : Str) (h : s ≠ []) :
    ∃ line rest, readLine s = some (line, rest) :=
  readLineGo_some [] s (Or.inr h)

/-- A clean EOF is reported as `none` exactly when the input is empty; a
    nonempty input always yields a line (possibly empty for LF/CRLF). -/
theorem readLine_none_iff (s : Str) : readLine s = none ↔ s = [] := by
  constructor
  · intro hnone
    by_cases hnil : s = []
    · exact hnil
    · obtain ⟨line, rest, hs⟩ := readLine_some_of_ne_nil s hnil
      rw [hs] at hnone
      cases hnone
  · intro hs
    subst hs
    exact readLine_nil

theorem readLine_lf_blank : readLine [chLF] = some ([], []) := by decide

theorem readLine_crlf_blank : readLine [chCR, chLF] = some ([], []) := by decide

theorem readLine_cr_blank : readLine [chCR] = some ([], []) := by decide

theorem readLine_cr_unreads_next :
    readLine [chCR, 65] = some ([], [65]) := by decide

theorem readLine_lf_keeps_rest :
    readLine [65, chLF, 66] = some ([65], [66]) := by decide

theorem readLine_data_eof :
    readLine [65, 66] = some ([65, 66], []) := by decide

-- ---- dot blocks (`textproto_read_dot_lines`, lines 394-424) ----------------

def unstuffLine (line : Str) : Str :=
  if line.head? = some chDot then line.tail else line

def dotLines : List Str → Option (List Str)
  | [] => none
  | line :: rest =>
      if line = [chDot] then some []
      else
        match dotLines rest with
        | none => none
        | some tail => some (unstuffLine line :: tail)

theorem dotLines_nil : dotLines [] = none := rfl

theorem dotLines_terminator (rest : List Str) :
    dotLines ([chDot] :: rest) = some [] := by
  simp [dotLines, chDot]

theorem dotLines_cons_nonterm (line : Str) (rest tail : List Str)
    (hnt : line ≠ [chDot]) (ht : dotLines rest = some tail) :
    dotLines (line :: rest) = some (unstuffLine line :: tail) := by
  unfold dotLines
  simp [hnt, ht]

theorem dotLines_unstuff_dot (xs : Str) (rest tail : List Str) (hxs : xs ≠ [])
    (ht : dotLines rest = some tail) :
    dotLines ((chDot :: xs) :: rest) = some (xs :: tail) := by
  have hnt : chDot :: xs ≠ [chDot] := by
    intro h
    injection h with _ h2
    exact hxs h2
  rw [dotLines_cons_nonterm _ _ _ hnt ht]
  simp [unstuffLine]

theorem dotLines_some_length_lt (lines out : List Str)
    (h : dotLines lines = some out) : out.length < lines.length := by
  induction lines generalizing out with
  | nil => simp [dotLines] at h
  | cons line rest ih =>
      unfold dotLines at h
      by_cases hterm : line = [chDot]
      · simp only [hterm, ↓reduceIte, Option.some.injEq] at h
        subst h
        simp
      · simp only [hterm, ↓reduceIte] at h
        cases hrest : dotLines rest with
        | none =>
            rw [hrest] at h
            cases h
        | some tail =>
            rw [hrest] at h
            injection h with hout
            subst hout
            have := ih tail hrest
            simp only [List.length_cons]
            omega

theorem dotLines_no_terminator_none (lines : List Str)
    (h : ∀ l ∈ lines, l ≠ [chDot]) : dotLines lines = none := by
  induction lines with
  | nil => rfl
  | cons line rest ih =>
      have hline : line ≠ [chDot] := h line (by simp)
      have hrest : ∀ l ∈ rest, l ≠ [chDot] := fun l hl => h l (by simp [hl])
      unfold dotLines
      simp only [hline, ↓reduceIte]
      rw [ih hrest]

theorem dotLines_some_terminator_mem (lines out : List Str)
    (h : dotLines lines = some out) : [chDot] ∈ lines := by
  induction lines generalizing out with
  | nil => simp [dotLines] at h
  | cons line rest ih =>
      unfold dotLines at h
      by_cases hterm : line = [chDot]
      · simp [hterm]
      · simp only [hterm, ↓reduceIte] at h
        cases hrest : dotLines rest with
        | none =>
            rw [hrest] at h
            cases h
        | some tail =>
            rw [hrest] at h
            injection h with hout
            subst hout
            have := ih tail hrest
            simp [this]

/-- Fixed dot-block behaviour: an empty line before the terminator is kept as
    the empty string rather than mistaken for EOF. -/
theorem dotLines_blank_line : dotLines [[], [chDot]] = some [[]] := by decide

/-- Fuel-bounded model of `textproto_read_dot_lines` reading raw bytes with
    the fixed line reader.  `none` represents the `unexpected EOF in dot block`
    error (or exhausted fuel). -/
def readDotLinesFuel : Nat → Str → Option (List Str)
  | 0, _ => none
  | n + 1, s =>
      match readLine s with
      | none => none
      | some (line, rest) =>
          if line = [chDot] then some []
          else
            match readDotLinesFuel n rest with
            | none => none
            | some tail => some (unstuffLine line :: tail)

theorem readDotLinesFuel_eof : readDotLinesFuel 1 [] = none := by decide

theorem readDotLinesFuel_blank_line :
    readDotLinesFuel 4 [chCR, chLF, chDot, chCR, chLF] = some [[]] := by decide

theorem readDotLinesFuel_dot_stuffing :
    readDotLinesFuel 5 (strLit "..dot\r\n.\r\n") = some [strLit ".dot"] := by decide

theorem readDotLinesFuel_missing_terminator :
    readDotLinesFuel 4 (strLit "a\r\n") = none := by decide

-- ---- dot writer stuffing (`textproto_writer_dot_writer`, lines 700-742) ----

/-- Remove one trailing CR (the source strips a CR preceding LF). -/
def stripTrailingCR (line : Str) : Str :=
  if line.getLast? = some chCR then line.dropLast else line

def stuffLine (line : Str) : Str :=
  let l := stripTrailingCR line
  (if l.head? = some chDot then [chDot] else []) ++ l

theorem stripTrailingCR_no_cr (line : Str)
    (h : line.getLast? ≠ some chCR) : stripTrailingCR line = line := by
  unfold stripTrailingCR
  simp [h]

theorem stuffLine_dot (t : Str) (hcr : (chDot :: t).getLast? ≠ some chCR) :
    stuffLine (chDot :: t) = chDot :: chDot :: t := by
  unfold stuffLine
  rw [stripTrailingCR_no_cr _ hcr]
  simp

theorem stuffLine_plain (c : Nat) (t : Str) (hc : c ≠ chDot)
    (hcr : (c :: t).getLast? ≠ some chCR) :
    stuffLine (c :: t) = c :: t := by
  unfold stuffLine
  rw [stripTrailingCR_no_cr _ hcr]
  dsimp only
  have hne : ¬ ((c :: t).head? = some chDot) := by
    change ¬ (some c = some chDot)
    intro h
    injection h with h1
    exact hc h1
  rw [if_neg hne]
  rfl

theorem unstuffLine_stuffLine (line : Str)
    (hcr : line.getLast? ≠ some chCR) :
    unstuffLine (stuffLine line) = line := by
  cases line with
  | nil =>
      unfold stuffLine
      rw [stripTrailingCR_no_cr [] (by simp)]
      rfl
  | cons c cs =>
      unfold stuffLine
      rw [stripTrailingCR_no_cr (c :: cs) hcr]
      dsimp only
      by_cases hc : c = chDot
      · subst hc
        unfold unstuffLine
        simp
      · have hne : ¬ ((c :: cs).head? = some chDot) := by
          change ¬ (some c = some chDot)
          intro h
          injection h with h1
          exact hc h1
        rw [if_neg hne]
        simp only [List.nil_append]
        unfold unstuffLine
        rw [if_neg hne]

theorem stuffLine_plain_length (c : Nat) (t : Str) (hc : c ≠ chDot)
    (hcr : (c :: t).getLast? ≠ some chCR) :
    (stuffLine (c :: t)).length = (c :: t).length := by
  rw [stuffLine_plain c t hc hcr]

-- ---- whole-buffer dot writer (`textproto_writer_dot_writer`) --------------

/-- Split the input into lines the way the dot writer stream does: each LF
    ends a line (excluding the LF), and a nonempty remainder after the last LF
    is a final line.  An empty input produces no lines; a trailing LF does not
    create an extra empty final line. -/
def splitLinesGo (cur : Str) : Str → List Str
  | [] => if cur = [] then [] else [cur.reverse]
  | c :: cs =>
      if c = chLF then cur.reverse :: splitLinesGo [] cs
      else splitLinesGo (c :: cur) cs

def splitLines (s : Str) : List Str := splitLinesGo [] s

def emitDotLines : List Str → Str
  | [] => []
  | line :: rest => stuffLine line ++ [chCR, chLF] ++ emitDotLines rest

/-- Full fixed `textproto_writer_dot_writer` output for `data`: each line is
    stripped of a trailing CR if present and dot-stuffed, then terminated with
    CRLF; finally the `\.\r\n` terminator is appended.  Empty data therefore
    emits only `\.\r\n` (the old loop's non-advancing empty case is gone). -/
def dotWrite (s : Str) : Str :=
  emitDotLines (splitLines s) ++ [chDot, chCR, chLF]

theorem dotWrite_empty : dotWrite [] = [chDot, chCR, chLF] := by decide

theorem dotWrite_suffix (s : Str) :
    ∃ pref : Str, dotWrite s = pref ++ [chDot, chCR, chLF] :=
  ⟨emitDotLines (splitLines s), rfl⟩

theorem dotWrite_plain_no_trailing_newline :
    dotWrite (strLit "abc") = strLit "abc\r\n.\r\n" := by decide

theorem dotWrite_plain_trailing_newline :
    dotWrite (strLit "abc\n") = strLit "abc\r\n.\r\n" := by decide

theorem dotWrite_dot_stuffed_no_trailing_newline :
    dotWrite (strLit "a\n.b") = strLit "a\r\n..b\r\n.\r\n" := by decide

theorem dotWrite_dot_stuffed_trailing_newline :
    dotWrite (strLit "a\n.b\n") = strLit "a\r\n..b\r\n.\r\n" := by decide

theorem dotWrite_blank_lines :
    dotWrite (strLit "a\n\n.b\n") = strLit "a\r\n\r\n..b\r\n.\r\n" := by decide

-- ---- status code lines (`textproto_parse_code_line`, lines 537-558) --------

def isDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

theorem isDigit_spec {c : Nat} (h : isDigit c = true) : 48 ≤ c ∧ c ≤ 57 := by
  unfold isDigit at h
  simpa using h

def digitVal (c : Nat) : Nat := c - 48

structure CodeLine where
  code : Nat
  continued : Bool
  message : Str
  deriving DecidableEq, Repr

def parseCodeLine : Str → Option CodeLine
  | c0 :: c1 :: c2 :: sep :: rest =>
      if sep = 32 ∨ sep = 45 then
        if isDigit c0 = true ∧ isDigit c1 = true ∧ isDigit c2 = true then
          let code := digitVal c0 * 100 + digitVal c1 * 10 + digitVal c2
          if code < 100 then none
          else some ⟨code, sep == 45, rest⟩
        else none
      else none
  | _ => none

theorem parseCodeLine_some_spec {line : Str} {cl : CodeLine}
    (h : parseCodeLine line = some cl) :
    ∃ c0 c1 c2 sep rest, line = c0 :: c1 :: c2 :: sep :: rest ∧
      (sep = 32 ∨ sep = 45) ∧
      isDigit c0 = true ∧ isDigit c1 = true ∧ isDigit c2 = true ∧
      100 ≤ cl.code ∧ cl.code ≤ 999 ∧
      cl.code = digitVal c0 * 100 + digitVal c1 * 10 + digitVal c2 ∧
      cl.continued = (sep == 45) ∧ cl.message = rest := by
  cases line with
  | nil => simp [parseCodeLine] at h
  | cons c0 l1 =>
      cases l1 with
      | nil => simp [parseCodeLine] at h
      | cons c1 l2 =>
          cases l2 with
          | nil => simp [parseCodeLine] at h
          | cons c2 l3 =>
              cases l3 with
              | nil => simp [parseCodeLine] at h
              | cons sep rest =>
                  simp only [parseCodeLine] at h
                  by_cases hsep : sep = 32 ∨ sep = 45
                  · rw [if_pos hsep] at h
                    by_cases hdig : isDigit c0 = true ∧ isDigit c1 = true ∧
                        isDigit c2 = true
                    · rw [if_pos hdig] at h
                      by_cases hlt : digitVal c0 * 100 + digitVal c1 * 10 +
                          digitVal c2 < 100
                      · rw [if_pos hlt] at h
                        cases h
                      · rw [if_neg hlt] at h
                        change some ⟨digitVal c0 * 100 + digitVal c1 * 10 +
                          digitVal c2, sep == 45, rest⟩ = some cl at h
                        injection h with hcl
                        subst hcl
                        refine ⟨c0, c1, c2, sep, rest, rfl, hsep,
                          hdig.1, hdig.2.1, hdig.2.2, ?_, ?_, rfl, rfl, rfl⟩
                        · change 100 ≤ digitVal c0 * 100 + digitVal c1 * 10 + digitVal c2
                          have h0 := isDigit_spec hdig.1
                          have h1 := isDigit_spec hdig.2.1
                          have h2 := isDigit_spec hdig.2.2
                          unfold digitVal at hlt ⊢
                          omega
                        · change digitVal c0 * 100 + digitVal c1 * 10 + digitVal c2 ≤ 999
                          have h0 := isDigit_spec hdig.1
                          have h1 := isDigit_spec hdig.2.1
                          have h2 := isDigit_spec hdig.2.2
                          unfold digitVal
                          omega
                    · rw [if_neg hdig] at h
                      cases h
                  · rw [if_neg hsep] at h
                    cases h

theorem parseCodeLine_bounds {line : Str} {cl : CodeLine}
    (h : parseCodeLine line = some cl) :
    100 ≤ cl.code ∧ cl.code ≤ 999 := by
  rcases parseCodeLine_some_spec h with
    ⟨c0, c1, c2, sep, rest, _, _, _, _, _, hlo, hhi, _, _, _⟩
  exact ⟨hlo, hhi⟩

theorem parseCodeLine_message_length {line : Str} {cl : CodeLine}
    (h : parseCodeLine line = some cl) :
    cl.message.length + 4 = line.length := by
  rcases parseCodeLine_some_spec h with
    ⟨c0, c1, c2, sep, rest, hline, _hsep, _hd0, _hd1, _hd2,
      _hlo, _hhi, _hcode, _hcont, hmsg⟩
  rw [hline, hmsg]
  simp

theorem parseCodeLine_continued_iff {line : Str} {cl : CodeLine}
    (h : parseCodeLine line = some cl) :
    cl.continued = true ↔ (line.drop 3).head? = some chDash := by
  rcases parseCodeLine_some_spec h with
    ⟨c0, c1, c2, sep, rest, hline, _hsep, _hd0, _hd1, _hd2,
      _hlo, _hhi, _hcode, hcont, _hmsg⟩
  subst hline
  rw [hcont]
  simp [chDash, beq_iff_eq]

theorem parseCodeLine_rejects_bad_sep (c0 c1 c2 sep : Nat) (rest : Str)
    (h : ¬ (sep = 32 ∨ sep = 45)) :
    parseCodeLine (c0 :: c1 :: c2 :: sep :: rest) = none := by
  simp only [parseCodeLine]
  rw [if_neg h]

theorem parseCodeLine_rejects_leading_zero (c1 c2 sep : Nat) (rest : Str)
    (h1 : isDigit c1 = true) (h2 : isDigit c2 = true) :
    parseCodeLine (48 :: c1 :: c2 :: sep :: rest) = none := by
  cases hres : parseCodeLine (48 :: c1 :: c2 :: sep :: rest) with
  | none => rfl
  | some cl =>
      rcases parseCodeLine_some_spec hres with
        ⟨c0', a1, a2, s, r, hline, _hsep, _hd0, _hd1, _hd2,
          hlo, _hhi, hcode, _hcont, _hmsg⟩
      injection hline with e0 hrest
      injection hrest with e1 hrest2
      injection hrest2 with e2 hrest3
      injection hrest3 with es hrest4
      have hc0 : c0' = 48 := e0.symm
      have ha1 : a1 = c1 := e1.symm
      have ha2 : a2 = c2 := e2.symm
      have hs : s = sep := es.symm
      have hr : r = rest := hrest4.symm
      subst c0'; subst a1; subst a2; subst s; subst r
      have h1s := isDigit_spec h1
      have h2s := isDigit_spec h2
      rw [hcode] at hlo
      unfold digitVal at hlo
      omega

theorem parseCodeLine_examples :
    parseCodeLine (strLit "200 OK") = some ⟨200, false, strLit "OK"⟩ ∧
    parseCodeLine (strLit "404 ") = some ⟨404, false, strLit ""⟩ ∧
    parseCodeLine (strLit "500-Error") = some ⟨500, true, strLit "Error"⟩ := by
  decide

theorem parseCodeLine_short_examples :
    parseCodeLine (strLit "") = none ∧
    parseCodeLine (strLit "20") = none ∧
    parseCodeLine (strLit "200") = none ∧
    parseCodeLine (strLit "099 OK") = none ∧
    parseCodeLine (strLit "abc OK") = none ∧
    parseCodeLine (strLit "200_OK") = none := by decide

def digit3 (n : Nat) : Str :=
  [48 + n / 100, 48 + (n / 10) % 10, 48 + n % 10]

def formatCodeLine (code : Nat) (cont : Bool) (msg : Str) : Str :=
  digit3 code ++ (if cont then [chDash] else [chSpace]) ++ msg

theorem parseCodeLine_format (code : Nat) (cont : Bool) (msg : Str)
    (hlo : 100 ≤ code) (hhi : code ≤ 999) :
    parseCodeLine (formatCodeLine code cont msg) = some ⟨code, cont, msg⟩ := by
  have hd0 : 48 + code / 100 ≤ 57 := by
    have : code / 100 < 10 :=
      (Nat.div_lt_iff_lt_mul (by decide : 0 < 100)).mpr (by omega)
    omega
  have hd1 : 48 + (code / 10) % 10 ≤ 57 := by
    have : (code / 10) % 10 < 10 := Nat.mod_lt _ (by decide : 0 < 10)
    omega
  have hd2 : 48 + code % 10 ≤ 57 := by
    have : code % 10 < 10 := Nat.mod_lt _ (by decide : 0 < 10)
    omega
  have hdig0 : isDigit (48 + code / 100) = true := by
    unfold isDigit; apply decide_eq_true; omega
  have hdig1 : isDigit (48 + (code / 10) % 10) = true := by
    unfold isDigit; apply decide_eq_true; omega
  have hdig2 : isDigit (48 + code % 10) = true := by
    unfold isDigit; apply decide_eq_true; omega
  have hval0 : digitVal (48 + code / 100) = code / 100 := by unfold digitVal; omega
  have hval1 : digitVal (48 + (code / 10) % 10) = (code / 10) % 10 := by
    unfold digitVal; omega
  have hval2 : digitVal (48 + code % 10) = code % 10 := by unfold digitVal; omega
  have hrec : (code / 100) * 100 + ((code / 10) % 10) * 10 + code % 10 = code := by
    omega
  have hcode : ¬ ((code / 100) * 100 + ((code / 10) % 10) * 10 + code % 10 < 100) := by
    omega
  cases cont with
  | false =>
      have hsepok : chSpace = 32 ∨ chSpace = 45 := Or.inl rfl
      have hcontb : (chSpace == 45) = false := by decide
      unfold formatCodeLine
      simp only [Bool.false_eq_true, ↓reduceIte, digit3, List.cons_append,
        List.nil_append]
      unfold parseCodeLine
      dsimp only
      rw [if_pos hsepok]
      rw [if_pos ⟨hdig0, hdig1, hdig2⟩]
      rw [hval0, hval1, hval2]
      rw [if_neg hcode]
      simp [hrec, hcontb]
  | true =>
      have hsepok : chDash = 32 ∨ chDash = 45 := Or.inr rfl
      have hcontb : (chDash == 45) = true := by decide
      unfold formatCodeLine
      simp only [↓reduceIte, digit3, List.cons_append, List.nil_append]
      unfold parseCodeLine
      dsimp only
      rw [if_pos hsepok]
      rw [if_pos ⟨hdig0, hdig1, hdig2⟩]
      rw [hval0, hval1, hval2]
      rw [if_neg hcode]
      simp [hrec, hcontb]

-- ---- status-code matching (`textproto_code_matches`, lines 560-566) -------

def codeMatches (code expect : Nat) : Bool :=
  if expect = 0 then true
  else if expect < 10 then code / 100 == expect
  else if expect < 100 then code / 10 == expect
  else if expect < 1000 then code == expect
  else false

theorem codeMatches_zero (code : Nat) : codeMatches code 0 = true := by
  unfold codeMatches; simp

theorem codeMatches_class_iff (code k : Nat) (hk1 : 1 ≤ k) (hk2 : k ≤ 9) :
    codeMatches code k = true ↔ code / 100 = k := by
  unfold codeMatches
  have h0 : ¬ (k = 0) := by omega
  have h10 : k < 10 := by omega
  simp [h0, h10, beq_iff_eq]

theorem codeMatches_two_digit_iff (code k : Nat) (hk1 : 10 ≤ k) (hk2 : k ≤ 99) :
    codeMatches code k = true ↔ code / 10 = k := by
  unfold codeMatches
  have h0 : ¬ (k = 0) := by omega
  have h10 : ¬ (k < 10) := by omega
  have h100 : k < 100 := by omega
  simp [h0, h10, h100, beq_iff_eq]

theorem codeMatches_exact_iff (code k : Nat) (hk1 : 100 ≤ k) (hk2 : k ≤ 999) :
    codeMatches code k = true ↔ code = k := by
  unfold codeMatches
  have h0 : ¬ (k = 0) := by omega
  have h10 : ¬ (k < 10) := by omega
  have h100 : ¬ (k < 100) := by omega
  have h1000 : k < 1000 := by omega
  simp [h0, h10, h100, h1000, beq_iff_eq]

theorem codeMatches_rejects_large (code k : Nat) (hk : 1000 ≤ k) :
    codeMatches code k = false := by
  unfold codeMatches
  have h0 : ¬ (k = 0) := by omega
  have h10 : ¬ (k < 10) := by omega
  have h100 : ¬ (k < 100) := by omega
  have h1000 : ¬ (k < 1000) := by omega
  simp [h0, h10, h100, h1000]

theorem codeMatches_class2_bounds (code : Nat) :
    codeMatches code 2 = true ↔ 200 ≤ code ∧ code < 300 := by
  rw [codeMatches_class_iff code 2 (by decide) (by decide)]
  constructor
  · intro h
    have hdiv := Nat.div_add_mod code 100
    have hmod := Nat.mod_lt code (by decide : 0 < 100)
    rw [h] at hdiv
    omega
  · intro h
    have hlt3 : code / 100 < 3 :=
      (Nat.div_lt_iff_lt_mul (by decide : 0 < 100)).mpr (by omega)
    have hge2 : 2 ≤ code / 100 := by
      by_cases hlt : code / 100 < 2
      · have := (Nat.div_lt_iff_lt_mul (by decide : 0 < 100)).mp hlt
        omega
      · omega
    omega

-- ---- pipeline state (`textproto_pipeline_*`, lines 744-778) ----------------

structure Pipeline where
  nextId : Nat
  requestId : Nat
  responseId : Nat
  deriving DecidableEq, Repr

def pipelineNext (p : Pipeline) : Nat × Pipeline :=
  (p.nextId, { p with nextId := p.nextId + 1 })

def pipelineStartRequest (p : Pipeline) (id : Nat) : Option Pipeline :=
  if id = p.requestId then some p else none

def pipelineEndRequest (p : Pipeline) (id : Nat) : Option Pipeline :=
  if id = p.requestId then some { p with requestId := p.requestId + 1 } else none

def pipelineStartResponse (p : Pipeline) (id : Nat) : Option Pipeline :=
  if id = p.responseId then some p else none

def pipelineEndResponse (p : Pipeline) (id : Nat) : Option Pipeline :=
  if id = p.responseId then some { p with responseId := p.responseId + 1 } else none

theorem pipelineNext_id (p : Pipeline) :
    (pipelineNext p).1 = p.nextId ∧
      (pipelineNext p).2.nextId = p.nextId + 1 ∧
      (pipelineNext p).2.requestId = p.requestId ∧
      (pipelineNext p).2.responseId = p.responseId := by
  simp [pipelineNext]

theorem pipelineNext_twice (p : Pipeline) :
    (pipelineNext (pipelineNext p).2).1 = p.nextId + 1 := by
  simp [pipelineNext]

theorem pipelineNext_twice_next (p : Pipeline) :
    (pipelineNext (pipelineNext p).2).2.nextId = p.nextId + 2 := by
  simp [pipelineNext]

theorem pipelineStartRequest_iff (p q : Pipeline) (id : Nat) :
    pipelineStartRequest p id = some q ↔ id = p.requestId ∧ q = p := by
  unfold pipelineStartRequest
  by_cases h : id = p.requestId
  · rw [if_pos h]
    simp only [Option.some.injEq, h, eq_self_iff_true, true_and]
    constructor
    · intro hpq; exact hpq.symm
    · intro hpq; exact hpq.symm
  · rw [if_neg h]
    constructor
    · intro hnone; cases hnone
    · rintro ⟨hid, _⟩; exact absurd hid h

theorem pipelineStartRequest_rejects (p : Pipeline) (id : Nat)
    (h : id ≠ p.requestId) : pipelineStartRequest p id = none := by
  unfold pipelineStartRequest
  rw [if_neg h]

theorem pipelineEndRequest_iff (p q : Pipeline) (id : Nat) :
    pipelineEndRequest p id = some q ↔
      id = p.requestId ∧ q = { p with requestId := p.requestId + 1 } := by
  unfold pipelineEndRequest
  by_cases h : id = p.requestId
  · rw [if_pos h]
    constructor
    · intro hq
      injection hq with hq'
      exact ⟨h, hq'.symm⟩
    · rintro ⟨_, rfl⟩
      rfl
  · rw [if_neg h]
    constructor
    · intro hnone; cases hnone
    · rintro ⟨hid, _⟩; exact absurd hid h

theorem pipelineEndRequest_rejects (p : Pipeline) (id : Nat)
    (h : id ≠ p.requestId) : pipelineEndRequest p id = none := by
  unfold pipelineEndRequest
  rw [if_neg h]

theorem pipelineEndRequest_twice_same_fails (p q : Pipeline) (id : Nat)
    (h : pipelineEndRequest p id = some q) :
    pipelineEndRequest q id = none := by
  obtain ⟨hid, rfl⟩ := (pipelineEndRequest_iff p q id).mp h
  apply pipelineEndRequest_rejects
  show id ≠ p.requestId + 1
  omega

theorem pipelineEndRequest_then_next_ok (p q : Pipeline) (id : Nat)
    (h : pipelineEndRequest p id = some q) :
    ∃ q2, pipelineEndRequest q (id + 1) = some q2 ∧
      q2.requestId = p.requestId + 2 := by
  obtain ⟨hid, rfl⟩ := (pipelineEndRequest_iff p q id).mp h
  refine ⟨{ p with requestId := p.requestId + 1 + 1 }, ?_, ?_⟩
  · unfold pipelineEndRequest
    have hcond : id + 1 = p.requestId + 1 := by omega
    rw [if_pos hcond]
  · show p.requestId + 1 + 1 = p.requestId + 2
    omega

theorem pipelineStartResponse_iff (p q : Pipeline) (id : Nat) :
    pipelineStartResponse p id = some q ↔ id = p.responseId ∧ q = p := by
  unfold pipelineStartResponse
  by_cases h : id = p.responseId
  · rw [if_pos h]
    simp only [Option.some.injEq, h, eq_self_iff_true, true_and]
    constructor
    · intro hpq; exact hpq.symm
    · intro hpq; exact hpq.symm
  · rw [if_neg h]
    constructor
    · intro hnone; cases hnone
    · rintro ⟨hid, _⟩; exact absurd hid h

theorem pipelineEndResponse_iff (p q : Pipeline) (id : Nat) :
    pipelineEndResponse p id = some q ↔
      id = p.responseId ∧ q = { p with responseId := p.responseId + 1 } := by
  unfold pipelineEndResponse
  by_cases h : id = p.responseId
  · rw [if_pos h]
    constructor
    · intro hq
      injection hq with hq'
      exact ⟨h, hq'.symm⟩
    · rintro ⟨_, rfl⟩
      rfl
  · rw [if_neg h]
    constructor
    · intro hnone; cases hnone
    · rintro ⟨hid, _⟩; exact absurd hid h

theorem pipelineEndResponse_twice_same_fails (p q : Pipeline) (id : Nat)
    (h : pipelineEndResponse p id = some q) :
    pipelineEndResponse q id = none := by
  obtain ⟨hid, rfl⟩ := (pipelineEndResponse_iff p q id).mp h
  unfold pipelineEndResponse
  have hne : id ≠ p.responseId + 1 := by omega
  rw [if_neg hne]

theorem pipelineEndRequest_preserves_response (p q : Pipeline) (id : Nat)
    (h : pipelineEndRequest p id = some q) :
    q.responseId = p.responseId := by
  obtain ⟨_, rfl⟩ := (pipelineEndRequest_iff p q id).mp h
  rfl

theorem pipelineEndResponse_preserves_request (p q : Pipeline) (id : Nat)
    (h : pipelineEndResponse p id = some q) :
    q.requestId = p.requestId := by
  obtain ⟨_, rfl⟩ := (pipelineEndResponse_iff p q id).mp h
  rfl


-- ---- hardened MIME header helpers ----------------------------------------

/-- Token byte whitelist (`textproto_valid_field_byte`). -/
def validFieldByte (b : Nat) : Bool :=
  decide ((48 ≤ b ∧ b ≤ 57) ∨ (65 ≤ b ∧ b ≤ 90) ∨ (97 ≤ b ∧ b ≤ 122) ∨
    b = 33 ∨ b = 35 ∨ b = 36 ∨ b = 37 ∨ b = 38 ∨ b = 39 ∨
    b = 42 ∨ b = 43 ∨ b = 45 ∨ b = 46 ∨ b = 94 ∨ b = 95 ∨
    b = 96 ∨ b = 124 ∨ b = 126)

/-- Header value bytes: HTAB/SP, visible ASCII, and bytes >= 128 allowed;
    NUL/DEL and other controls rejected (`textproto_valid_value_byte`). -/
def validValueByte (b : Nat) : Bool :=
  decide (b = 9 ∨ b = 32 ∨ (33 ≤ b ∧ b ≤ 126) ∨ (128 ≤ b ∧ b ≤ 255))

theorem validByte_examples :
    validFieldByte 65 = true ∧ validFieldByte 45 = true ∧
      validFieldByte 32 = false ∧ validFieldByte 58 = false ∧
      validValueByte 9 = true ∧ validValueByte 32 = true ∧
      validValueByte 0 = false ∧ validValueByte 127 = false ∧
      validValueByte 200 = true := by decide

def canonicalTokenAux (upper : Bool) : Str → Str
  | [] => []
  | b :: bs =>
      let c :=
        if upper then (if 97 ≤ b ∧ b ≤ 122 then b - 32 else b)
        else (if 65 ≤ b ∧ b ≤ 90 then b + 32 else b)
      c :: canonicalTokenAux (c = 45) bs

/-- `textproto_canonical_mime_key`: empty or invalid byte -> none; keys with
    spaces but no other invalid bytes are returned unchanged; token keys are
    canonicalized (capitalize first and after `-`, lowercase otherwise). -/
def canonicalMimeKey (raw : Str) : Option Str :=
  if raw = [] then none
  else if raw.all (fun b => validFieldByte b || b = 32) = false then none
  else if raw.all validFieldByte = true then some (canonicalTokenAux true raw)
  else some raw

theorem canonicalMimeKey_examples :
    canonicalMimeKey (strLit "content-type") = some (strLit "Content-Type") ∧
      canonicalMimeKey (strLit "X-Foo-Bar") = some (strLit "X-Foo-Bar") ∧
      canonicalMimeKey (strLit "A b") = some (strLit "A b") ∧
      canonicalMimeKey (strLit "A:B") = none ∧
      canonicalMimeKey (strLit "A\tB") = none ∧
      canonicalMimeKey [] = none := by decide

def dropLeadingSpTab : Str → Str
  | [] => []
  | c :: cs => if c = 32 ∨ c = 9 then dropLeadingSpTab cs else c :: cs

def findMimeColonAux : Str → Nat → Option Nat
  | [], _ => none
  | c :: cs, i => if c = 58 then some i else findMimeColonAux cs (i + 1)

def findMimeColon (s : Str) : Option Nat := findMimeColonAux s 0

/-- Parse one already-unfolded logical MIME header line into canonical key and
    value; validated value bytes and colon presence mirror the source. -/
def parseMimeHeaderLine (line : Str) : Option (Str × Str) :=
  let s := trim line
  match findMimeColon s with
  | none => none
  | some pos =>
      if pos = 0 then none
      else
        let keyRaw := s.take pos
        let valRaw := s.drop (pos + 1)
        if valRaw.all validValueByte = true then
          match canonicalMimeKey keyRaw with
          | some key => some (key, dropLeadingSpTab valRaw)
          | none => none
        else none

theorem parseMimeHeaderLine_examples :
    parseMimeHeaderLine (strLit "Content-Type: text/plain") =
        some (strLit "Content-Type", strLit "text/plain") ∧
      parseMimeHeaderLine (strLit "content-type:text/plain") =
        some (strLit "Content-Type", strLit "text/plain") ∧
      parseMimeHeaderLine (strLit "A b: c") =
        some (strLit "A b", strLit "c") ∧
      parseMimeHeaderLine (strLit "A:  b") =
        some (strLit "A", strLit "b") ∧
      parseMimeHeaderLine (strLit "A:") =
        some (strLit "A", strLit "") ∧
      parseMimeHeaderLine (strLit "Bad line") = none ∧
      parseMimeHeaderLine (strLit ": value") = none := by decide

theorem parseMimeHeaderLine_rejects_nul :
    parseMimeHeaderLine (strLit "A: a" ++ [0] ++ strLit "b") = none := by decide

/-- Continuation folding: always append one SP plus the trimmed continuation,
    even when the continuation is empty (`textproto_read_mime_group`). -/
def foldContinuation (old cont : Str) : Str :=
  old ++ [32] ++ trim cont

theorem foldContinuation_examples :
    foldContinuation (strLit "A: b") [] = strLit "A: b " ∧
      foldContinuation (strLit "X:") (strLit " y") = strLit "X: y" ∧
      foldContinuation (strLit "A: b") (strLit "\t c ") = strLit "A: b c" := by decide

def isMimeContinuation : Str → Bool
  | c :: _ => decide (c = 32 ∨ c = 9)
  | [] => false

theorem isMimeContinuation_examples :
    isMimeContinuation (strLit " x") = true ∧
      isMimeContinuation (strLit "\tx") = true ∧
      isMimeContinuation (strLit "x ") = false ∧
      isMimeContinuation [] = false := by decide

/-- Initial header line cannot start with SP/HTAB (`textproto_read_mime_header`). -/
def initialMimeLineOK : Str → Bool
  | [] => false
  | c :: _ => decide (c ≠ 32 ∧ c ≠ 9)

theorem initialMimeLineOK_examples :
    initialMimeLineOK (strLit " A: b") = false ∧
      initialMimeLineOK (strLit "\tA: b") = false ∧
      initialMimeLineOK (strLit "A: b") = true ∧
      initialMimeLineOK [] = false := by decide

/-- Remaining room for a folded continuation (source checks `total + 1 >= limit`
    then raw continuation bytes against `limit - (total + 1)`). -/
def groupHasRoom (limit total rawLen : Nat) : Bool :=
  decide (total + 1 < limit) && decide (rawLen ≤ limit - (total + 1))

theorem groupHasRoom_examples :
    groupHasRoom 10 3 6 = true ∧
      groupHasRoom 10 9 0 = false ∧
      groupHasRoom 10 3 7 = false := by decide

theorem groupHasRoom_bounds {limit total rawLen : Nat}
    (h : groupHasRoom limit total rawLen = true) :
    total + 1 + rawLen ≤ limit := by
  unfold groupHasRoom at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  rcases h with ⟨hlt, hle⟩
  omega

/-- `max_headers` budget: after incrementing the count, count must not exceed
    the configured maximum (`remaining_headers < 0` is an error). -/
def headerBudgetOK (maxHeaders count : Nat) : Bool :=
  decide (count ≤ maxHeaders)

theorem headerBudgetOK_examples :
    headerBudgetOK 2 1 = true ∧ headerBudgetOK 2 2 = true ∧
      headerBudgetOK 2 3 = false ∧ headerBudgetOK 0 1 = false := by decide

/-- Memory accounting charge: new key costs key length + 200 overhead;
    repeated keys charge only the value bytes. -/
def headerMemoryCost (existing : Bool) (keyLen valueLen : Nat) : Nat :=
  (if existing then 0 else keyLen + 200) + valueLen

theorem headerMemoryCost_examples :
    headerMemoryCost false 10 5 = 215 ∧
      headerMemoryCost true 10 5 = 5 ∧
      headerMemoryCost true 0 0 = 0 := by decide

def headerMemoryFits (remaining : Int) (existing : Bool)
    (keyLen valueLen : Nat) : Bool :=
  decide (Int.ofNat (headerMemoryCost existing keyLen valueLen) ≤ remaining)

theorem headerMemoryFits_examples :
    headerMemoryFits 215 false 10 5 = true ∧
      headerMemoryFits 214 false 10 5 = false ∧
      headerMemoryFits 5 true 10 5 = true ∧
      headerMemoryFits 4 true 10 5 = false := by decide

-- ---- reader/writer loop contracts (line reader, unread, buffer, MIME group) --

/-- Reassembly contract of `readLineGo`: the consumed line plus the remainder
    tiles the original input with at most one CR/LF terminator removed. -/
theorem readLineGo_consumes (acc s : Str) {line rest : Str}
    (h : readLineGo acc s = some (line, rest)) :
    ∃ (mid w : Str), line = acc.reverse ++ w ∧
      s = w ++ mid ++ rest ∧
      (mid = [] ∨ mid = [chCR] ∨ mid = [chLF] ∨ mid = [chCR, chLF]) := by
  induction s generalizing acc line rest with
  | nil =>
      unfold readLineGo at h
      by_cases ha : acc = []
      · rw [if_pos ha] at h; cases h
      · rw [if_neg ha] at h
        injection h with hline
        injection hline with hline' hrest
        rcases hline' with rfl
        rcases hrest with rfl
        exact ⟨[], [], by simp, by simp, Or.inl rfl⟩
  | cons c cs ih =>
      unfold readLineGo at h
      by_cases hlf : c = chLF
      · rw [if_pos hlf] at h
        subst hlf
        injection h with hline
        injection hline with hline' hrest
        rcases hline' with rfl
        rcases hrest with rfl
        exact ⟨[chLF], [], by simp, by simp, Or.inr (Or.inr (Or.inl rfl))⟩
      · rw [if_neg hlf] at h
        by_cases hcr : c = chCR
        · subst hcr
          rw [if_pos rfl] at h
          cases cs with
          | nil =>
              injection h with hline
              injection hline with hline' hrest
              rcases hline' with rfl
              rcases hrest with rfl
              exact ⟨[chCR], [], by simp, by simp, Or.inr (Or.inl rfl)⟩
          | cons d ds =>
              dsimp only at h
              by_cases hdlf : d = chLF
              · rw [if_pos hdlf] at h
                subst hdlf
                injection h with hline
                injection hline with hline' hrest
                rcases hline' with rfl
                rcases hrest with rfl
                exact ⟨[chCR, chLF], [], by simp, by simp, Or.inr (Or.inr (Or.inr rfl))⟩
              · rw [if_neg hdlf] at h
                injection h with hline
                injection hline with hline' hrest
                rcases hline' with rfl
                rcases hrest with rfl
                exact ⟨[chCR], [], by simp, by simp, Or.inr (Or.inl rfl)⟩
        · rw [if_neg hcr] at h
          obtain ⟨mid, w, hline, hsplit, hmid⟩ := ih (c :: acc) h
          refine ⟨mid, c :: w, ?_, ?_, hmid⟩
          · rw [hline, List.reverse_cons, List.append_assoc]; rfl
          · rw [hsplit]; rfl

theorem readLine_rest_length_le (s : Str) {line rest : Str}
    (h : readLine s = some (line, rest)) : rest.length ≤ s.length := by
  unfold readLine at h
  obtain ⟨mid, w, _, hsplit, _⟩ := readLineGo_consumes [] s h
  rw [hsplit]
  simp
  omega

/-- Unread byte model: a byte peeked but not consumed is re-pushed by `unread`.
    We record the invariant that unread is only used for a single byte and that
    the stream remainder starts with it after a failed peek. -/
def unreadPush (b : Nat) (rest : Str) : Str := b :: rest

theorem unreadPush_length (b : Nat) (rest : Str) :
    (unreadPush b rest).length = rest.length + 1 := by
  simp [unreadPush]

theorem readLine_after_unreadPush (b : Nat) (rest : Str) :
    readLine (unreadPush b rest) = readLine (b :: rest) := rfl

/-- Writer buffer model (`TextprotoWriter.buffer` append accumulation). -/
structure WriterBuf where
  buf : Str

def writerAppend (w : WriterBuf) (data : Str) : WriterBuf :=
  { buf := w.buf ++ data }

def writerFinish (w : WriterBuf) : Str := w.buf

theorem writerAppend_buf (w : WriterBuf) (data : Str) :
    (writerAppend w data).buf = w.buf ++ data := rfl

theorem writerAppend_length (w : WriterBuf) (data : Str) :
    (writerAppend w data).buf.length = w.buf.length + data.length := by
  simp [writerAppend]

theorem writerAppend_assoc (w : WriterBuf) (a b : Str) :
    writerAppend (writerAppend w a) b = writerAppend w (a ++ b) := by
  simp [writerAppend, List.append_assoc]

theorem writerAppend_empty (w : WriterBuf) :
    writerAppend w [] = w := by
  cases w; simp [writerAppend]

theorem writerFinish_append (w : WriterBuf) (a b : Str) :
    writerFinish (writerAppend (writerAppend w a) b) = w.buf ++ (a ++ b) := by
  simp [writerFinish, writerAppend, List.append_assoc]

/-- `textproto_writer_printf_line` appends the line and CRLF separately. -/
def printfLineBuf (w : WriterBuf) (line : Str) : WriterBuf :=
  writerAppend (writerAppend w line) [chCR, chLF]

theorem printfLineBuf_buf (w : WriterBuf) (line : Str) :
    (printfLineBuf w line).buf = w.buf ++ line ++ [chCR, chLF] := by
  simp [printfLineBuf, writerAppend, List.append_assoc]

theorem printfLineBuf_length (w : WriterBuf) (line : Str) :
    (printfLineBuf w line).buf.length = w.buf.length + line.length + 2 := by
  simp [printfLineBuf, writerAppend, List.length_append]
  omega

/-- MIME header group folding loop (`textproto_read_mime_group`): the first
    line contributes trimmed content; each continuation contributes one SP and
    its trimmed content. -/
def mimeGroupFold (acc : Str) : List Str → Str
  | [] => acc
  | l :: ls => mimeGroupFold (acc ++ [32] ++ trim l) ls

theorem mimeGroupFold_nil (acc : Str) : mimeGroupFold acc [] = acc := rfl

theorem mimeGroupFold_cons (acc first : Str) (rest : List Str) :
    mimeGroupFold acc (first :: rest) =
      mimeGroupFold (acc ++ [32] ++ trim first) rest := rfl

theorem mimeGroupFold_append (acc : Str) (a b : List Str) :
    mimeGroupFold (mimeGroupFold acc a) b = mimeGroupFold acc (a ++ b) := by
  induction a generalizing acc with
  | nil => rfl
  | cons l ls ih =>
      simp only [mimeGroupFold_cons, List.cons_append]
      exact ih (acc ++ [32] ++ trim l)

theorem foldStep_add (lines : List Str) (b : Nat) :
    lines.foldl (fun n l => n + 1 + (trim l).length) b =
      lines.foldl (fun n l => n + 1 + (trim l).length) 0 + b := by
  induction lines generalizing b with
  | nil => simp
  | cons x xs ih =>
      simp only [List.foldl_cons]
      rw [ih (b + 1 + (trim x).length)]
      rw [ih (1 + (trim x).length)]
      omega

theorem mimeGroupFold_length_le (acc : Str) (lines : List Str) :
    (mimeGroupFold acc lines).length ≤
      acc.length + lines.foldl (fun n l => n + 1 + (trim l).length) 0 := by
  induction lines generalizing acc with
  | nil => simp [mimeGroupFold]
  | cons l ls ih =>
      rw [mimeGroupFold_cons]
      have h := ih (acc ++ [32] ++ trim l)
      simp only [List.foldl_cons]
      have hl : (acc ++ [32] ++ trim l).length = acc.length + 1 + (trim l).length := by
        simp [List.length_append]; omega
      rw [hl] at h
      have hadd : 0 + 1 + (trim l).length = 1 + (trim l).length := by omega
      rw [hadd]
      have hf := foldStep_add ls (1 + (trim l).length)
      rw [hf]
      omega

theorem mimeGroupFold_append_space (acc : Str) (l : Str) :
    mimeGroupFold acc [l] = acc ++ [32] ++ trim l := rfl

/-- Empty continuation line (just SP/HTAB) still appends one SP after
    trimming, matching `foldContinuation` and the group loop. -/
theorem mimeGroupFold_empty_cont (acc : Str) :
    mimeGroupFold acc [[]] = acc ++ [32] := by
  simp [mimeGroupFold, trim, trimR, trimL]

end Textproto

-- ===========================================================================
-- 3. WebSocket framing (`stdlib/ext/http/websocket.x`)
-- ===========================================================================

namespace Websocket

inductive Opcode
  | continuation
  | text
  | binary
  | close
  | ping
  | pong

def opcodeCode : Opcode → Nat
  | .continuation => 0
  | .text => 1
  | .binary => 2
  | .close => 8
  | .ping => 9
  | .pong => 10

def opcodeFromCode (code : Nat) : Opcode :=
  if code = 0 then .continuation
  else if code = 2 then .binary
  else if code = 8 then .close
  else if code = 9 then .ping
  else if code = 10 then .pong
  else .text

theorem opcodeFromCode_opcodeCode (op : Opcode) :
    opcodeFromCode (opcodeCode op) = op := by
  cases op <;> rfl

theorem opcodeCode_fromCode_valid (c : Nat)
    (h : c = 0 ∨ c = 1 ∨ c = 2 ∨ c = 8 ∨ c = 9 ∨ c = 10) :
    opcodeCode (opcodeFromCode c) = c := by
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl <;> rfl

theorem opcodeFromCode_unknown (c : Nat)
    (h0 : c ≠ 0) (h2 : c ≠ 2) (h8 : c ≠ 8) (h9 : c ≠ 9) (h10 : c ≠ 10) :
    opcodeFromCode c = .text := by
  unfold opcodeFromCode
  simp [h0, h2, h8, h9, h10]

theorem opcodeCode_control_iff (op : Opcode) :
    (8 ≤ opcodeCode op) ↔ op = .close ∨ op = .ping ∨ op = .pong := by
  cases op <;> simp [opcodeCode]

theorem opcodeCode_bounds (op : Opcode) :
    opcodeCode op ≤ 10 ∧ (3 ≤ opcodeCode op → 8 ≤ opcodeCode op) := by
  cases op <;> simp [opcodeCode]

-- ---- frame headers (`websocket_frame_header`, lines 135-165) --------------

def beByte (n k : Nat) : Nat := (n / 256 ^ k) % 256

def beBytes8 (n : Nat) : Str :=
  (List.range 8).map (fun j => beByte n (7 - j))

theorem beByte_lt_256 (n k : Nat) : beByte n k < 256 := by
  unfold beByte
  exact Nat.mod_lt _ (by decide : 0 < 256)

theorem beBytes8_length (n : Nat) : (beBytes8 n).length = 8 := by
  simp [beBytes8]

theorem beBytes8_lt_256 (n : Nat) : ∀ b ∈ beBytes8 n, b < 256 := by
  intro b hb
  unfold beBytes8 at hb
  rw [List.mem_map] at hb
  rcases hb with ⟨j, _, rfl⟩
  exact beByte_lt_256 n (7 - j)

/-- RFC 6455 header bytes as produced by `websocket_frame_header`, for
    nonnegative `payloadLen` (the `payloadLen < 0` error branch is captured
    separately by `frameHeaderChecked`). -/
def frameHeader (fin : Bool) (opcode len : Nat) (mask : Str) : Str :=
  (opcode % 16 + (if fin then 128 else 0)) ::
    ((if len < 126 then
        [(if mask.length = 4 then 128 else 0) + len]
      else if len < 65536 then
        [(if mask.length = 4 then 128 else 0) + 126, len / 256, len % 256]
      else
        ((if mask.length = 4 then 128 else 0) + 127) :: beBytes8 len) ++
      (if mask.length = 4 then mask else []))

def frameHeaderChecked (fin : Bool) (opcode : Nat) (payloadLen : Int)
    (mask : Str) : Option Str :=
  if payloadLen < 0 then none
  else some (frameHeader fin opcode payloadLen.toNat mask)

theorem frameHeaderChecked_negative (fin : Bool) (opcode : Nat) (len : Int)
    (mask : Str) (h : len < 0) :
    frameHeaderChecked fin opcode len mask = none := by
  unfold frameHeaderChecked
  simp [h]

theorem frameHeader_first_byte (fin : Bool) (opcode len : Nat) (mask : Str) :
    nth (frameHeader fin opcode len mask) 0 =
      some (opcode % 16 + (if fin then 128 else 0)) := by
  unfold frameHeader nth
  rfl

theorem frameHeader_length_short (fin : Bool) (opcode len : Nat) (mask : Str)
    (h : len < 126) :
    (frameHeader fin opcode len mask).length =
      2 + (if mask.length = 4 then 4 else 0) := by
  unfold frameHeader
  rw [if_pos h]
  by_cases hm : mask.length = 4 <;> simp [hm]

theorem frameHeader_length_medium (fin : Bool) (opcode len : Nat) (mask : Str)
    (h1 : ¬ len < 126) (h2 : len < 65536) :
    (frameHeader fin opcode len mask).length =
      4 + (if mask.length = 4 then 4 else 0) := by
  unfold frameHeader
  rw [if_neg h1]
  rw [if_pos h2]
  by_cases hm : mask.length = 4 <;> simp [hm]

theorem frameHeader_length_long (fin : Bool) (opcode len : Nat) (mask : Str)
    (h1 : ¬ len < 126) (h2 : ¬ len < 65536) :
    (frameHeader fin opcode len mask).length =
      10 + (if mask.length = 4 then 4 else 0) := by
  unfold frameHeader
  rw [if_neg h1]
  rw [if_neg h2]
  by_cases hm : mask.length = 4 <;> simp [hm, beBytes8_length]

theorem frameHeader_unmasked_ignores_mask (fin : Bool) (opcode len : Nat)
    (mask : Str) (hm : mask.length ≠ 4) :
    frameHeader fin opcode len mask = frameHeader fin opcode len [] := by
  unfold frameHeader
  have hm' : mask.length = 4 ↔ False := by
    constructor
    · intro h; exact hm h
    · intro h; exact h.elim
  simp [hm']

theorem frameHeader_short_byte_bounds (fin : Bool) (opcode len : Nat)
    (mask : Str) (hlen : len < 126)
    (hmask : ∀ b ∈ mask, b < 256) :
    ∀ b ∈ frameHeader fin opcode len mask, b < 256 := by
  unfold frameHeader
  rw [if_pos hlen]
  intro b hb
  simp only [List.mem_cons, List.mem_append, List.mem_singleton,
    List.not_mem_nil, or_false] at hb
  rcases hb with rfl | hb
  · split <;> omega
  · rcases hb with rfl | hb
    · split <;> omega
    · by_cases hm : mask.length = 4
      · simp only [hm, ↓reduceIte] at hb
        exact hmask b hb
      · simp only [hm, ↓reduceIte] at hb
        cases hb

-- ---- masking (`websocket_mask_bytes`, lines 167-176) ----------------------

def maskAt (i : Nat) (mask : Str) : Nat :=
  match nth mask (i % 4) with
  | some b => b % 256
  | none => 0

def maskBytesAux (i : Nat) (mask : Str) : Str → Str
  | [] => []
  | b :: bs =>
      Nat.xor (b % 256) (maskAt i mask) :: maskBytesAux (i + 1) mask bs

def maskBytes (payload mask : Str) : Str := maskBytesAux 0 mask payload

theorem maskAt_lt_256 (i : Nat) (mask : Str) : maskAt i mask < 256 := by
  unfold maskAt
  cases nth mask (i % 4) with
  | none => simp
  | some b => exact Nat.mod_lt b (by decide : 0 < 256)

theorem maskAt_add_four (i : Nat) (mask : Str) :
    maskAt (i + 4) mask = maskAt i mask := by
  unfold maskAt
  have h : (i + 4) % 4 = i % 4 := by
    rw [show i + 4 = i + 4 * 1 by omega, Nat.add_mul_mod_self_left]
  rw [h]

theorem xor_xor_cancel (a b : Nat) : Nat.xor (Nat.xor a b) b = a := by
  change (a ^^^ b) ^^^ b = a
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem maskBytesAux_length (i : Nat) (mask payload : Str) :
    (maskBytesAux i mask payload).length = payload.length := by
  induction payload generalizing i with
  | nil => rfl
  | cons b bs ih =>
      simp [maskBytesAux, ih]

theorem maskBytes_length (payload mask : Str) :
    (maskBytes payload mask).length = payload.length :=
  maskBytesAux_length 0 mask payload

theorem xor_lt_256 {a b : Nat} (ha : a < 256) (hb : b < 256) :
    Nat.xor a b < 256 := by
  have h : (2 : Nat) ^ 8 = 256 := by decide
  have ha' : a < 2 ^ 8 := by rw [h]; exact ha
  have hb' : b < 2 ^ 8 := by rw [h]; exact hb
  have := Nat.xor_lt_two_pow ha' hb'
  rwa [h] at this

theorem maskBytesAux_bytes_lt_256 (i : Nat) (mask payload : Str) :
    ∀ b ∈ maskBytesAux i mask payload, b < 256 := by
  induction payload generalizing i with
  | nil => intro b hb; cases hb
  | cons x xs ih =>
      intro b hb
      simp only [maskBytesAux, List.mem_cons] at hb
      rcases hb with rfl | hb
      · exact xor_lt_256 (Nat.mod_lt x (by decide : 0 < 256))
          (maskAt_lt_256 i mask)
      · exact ih (i + 1) b hb

theorem maskBytes_bytes_lt_256 (payload mask : Str) :
    ∀ b ∈ maskBytes payload mask, b < 256 :=
  maskBytesAux_bytes_lt_256 0 mask payload

theorem maskBytesAux_involutive (i : Nat) (mask payload : Str)
    (hb : ∀ b ∈ payload, b < 256) :
    maskBytesAux i mask (maskBytesAux i mask payload) = payload := by
  induction payload generalizing i with
  | nil => rfl
  | cons b bs ih =>
      have hb' : b < 256 := hb b (by simp)
      have hbs : ∀ x ∈ bs, x < 256 := fun x hx => hb x (by simp [hx])
      simp only [maskBytesAux]
      congr 1
      · have hbound : Nat.xor (b % 256) (maskAt i mask) < 256 :=
          xor_lt_256 (Nat.mod_lt b (by decide : 0 < 256)) (maskAt_lt_256 i mask)
        rw [Nat.mod_eq_of_lt hbound, xor_xor_cancel (b % 256) (maskAt i mask)]
        exact Nat.mod_eq_of_lt hb'
      · exact ih (i + 1) hbs

theorem maskBytes_involutive (payload mask : Str)
    (hb : ∀ b ∈ payload, b < 256) :
    maskBytes (maskBytes payload mask) mask = payload :=
  maskBytesAux_involutive 0 mask payload hb

theorem maskBytesAux_nil_mask (i : Nat) (payload : Str)
    (hb : ∀ b ∈ payload, b < 256) :
    maskBytesAux i [] payload = payload := by
  induction payload generalizing i with
  | nil => rfl
  | cons b bs ih =>
      have hb' : b < 256 := hb b (by simp)
      have hbs : ∀ x ∈ bs, x < 256 := fun x hx => hb x (by simp [hx])
      simp only [maskBytesAux, maskAt, nth]
      have hz : Nat.xor b 0 = b := Nat.xor_zero b
      rw [Nat.mod_eq_of_lt hb', hz]
      exact congrArg (fun t => b :: t) (ih (i + 1) hbs)

theorem maskBytes_nil_mask (payload : Str)
    (hb : ∀ b ∈ payload, b < 256) :
    maskBytes payload [] = payload :=
  maskBytesAux_nil_mask 0 payload hb

theorem maskBytes_example :
    maskBytes (strLit "\x00\x00\x00\x00\x00") [1, 2, 3, 4] =
      [1, 2, 3, 4, 1] := by decide

-- ---- frame encode / parse (lines 178-260, modelled) -----------------------

def encodeFrame (fin : Bool) (opcode : Nat) (payload mask : Str) : Str :=
  let masked := mask.length = 4
  frameHeader fin opcode payload.length mask ++
    (if masked then maskBytes payload mask else payload)

theorem encodeFrame_length (fin : Bool) (opcode : Nat) (payload mask : Str) :
    (encodeFrame fin opcode payload mask).length =
      (frameHeader fin opcode payload.length mask).length + payload.length := by
  unfold encodeFrame
  by_cases hm : mask.length = 4
  · simp [hm, maskBytes_length]
  · simp [hm]

structure ParsedFrame where
  fin : Bool
  opcode : Nat
  masked : Bool
  mask : Str
  payload : Str
  deriving DecidableEq, Repr

inductive ParseOutcome
  | incomplete
  | badMask
  | badFrame
  | ok (frame : ParsedFrame) (consumed : Nat)
  deriving DecidableEq, Repr

def readBE (data : Str) (pos : Nat) : Nat → Option Nat
  | 0 => some 0
  | k + 1 =>
      match nth data pos with
      | none => none
      | some b =>
          match readBE data (pos + 1) k with
          | none => none
          | some rest => some (b * 256 ^ k + rest)

def finishParse (data : Str) (expectMasked : Bool) (fin : Bool) (opcode : Nat)
    (masked : Bool) (len pos : Nat) : ParseOutcome :=
  if masked ≠ expectMasked then ParseOutcome.badMask
  else if masked then
    if data.length < pos + 4 then ParseOutcome.incomplete
    else
      let mask := (data.drop pos).take 4
      if data.length < pos + 4 + len then ParseOutcome.incomplete
      else
        let raw := ((data.drop pos).drop 4).take len
        ParseOutcome.ok ⟨fin, opcode, true, mask, maskBytes raw mask⟩ (pos + 4 + len)
  else
    if data.length < pos + len then ParseOutcome.incomplete
    else
      let payload := (data.drop pos).take len
      ParseOutcome.ok ⟨fin, opcode, false, [], payload⟩ (pos + len)

def validParseOpcode (c : Nat) : Bool :=
  decide (c = 0 ∨ c = 1 ∨ c = 2 ∨ c = 8 ∨ c = 9 ∨ c = 10)

def parseFrame (data : Str) (expectMasked : Bool) : ParseOutcome :=
  match nth data 0, nth data 1 with
  | some b0, some b1 =>
      let fin := 128 ≤ b0
      let opcode := b0 % 16
      let masked := 128 ≤ b1
      let l7 := b1 % 128
      if (b0 / 16) % 8 ≠ 0 then ParseOutcome.badFrame
      else if validParseOpcode opcode = false then ParseOutcome.badFrame
      else if 8 ≤ opcode ∧ (¬ fin ∨ 125 < l7) then ParseOutcome.badFrame
      else if l7 = 126 then
        match nth data 2, nth data 3 with
        | some b2, some b3 =>
            finishParse data expectMasked fin opcode masked (b2 * 256 + b3) 4
        | _, _ => ParseOutcome.incomplete
      else if l7 = 127 then
        match nth data 2 with
        | none => ParseOutcome.incomplete
        | some b2 =>
            if 128 ≤ b2 then ParseOutcome.badFrame
            else
              match readBE data 2 8 with
              | some len => finishParse data expectMasked fin opcode masked len 10
              | none => ParseOutcome.incomplete
      else
        finishParse data expectMasked fin opcode masked l7 2
  | _, _ => ParseOutcome.incomplete

theorem finishParse_mask_mismatch (data : Str) (expectMasked : Bool)
    (fin : Bool) (opcode : Nat) (masked : Bool) (len pos : Nat)
    (h : masked ≠ expectMasked) :
    finishParse data expectMasked fin opcode masked len pos = .badMask := by
  unfold finishParse
  rw [if_pos h]

theorem finishParse_unmasked_ok (data : Str) (fin : Bool) (opcode len pos : Nat)
    (hge : pos + len ≤ data.length) :
    finishParse data false fin opcode false len pos =
      ParseOutcome.ok ⟨fin, opcode, false, [], (data.drop pos).take len⟩
        (pos + len) := by
  unfold finishParse
  have hne : ¬ (false ≠ false) := by decide
  have hlt : ¬ (data.length < pos + len) := by omega
  rw [if_neg hne]
  simp only [Bool.false_eq_true, ↓reduceIte]
  rw [if_neg hlt]

theorem finishParse_masked_incomplete_short_mask (data : Str) (fin : Bool)
    (opcode len pos : Nat) (h : data.length < pos + 4) :
    finishParse data true fin opcode true len pos = .incomplete := by
  unfold finishParse
  have hne : ¬ (true ≠ true) := by decide
  rw [if_neg hne]
  simp only [↓reduceIte]
  rw [if_pos h]

theorem finishParse_masked_incomplete_payload (data : Str) (fin : Bool)
    (opcode len pos : Nat) (h4 : ¬ data.length < pos + 4)
    (h : data.length < pos + 4 + len) :
    finishParse data true fin opcode true len pos = .incomplete := by
  unfold finishParse
  have hne : ¬ (true ≠ true) := by decide
  rw [if_neg hne]
  simp only [↓reduceIte]
  rw [if_neg h4]
  rw [if_pos h]

theorem finishParse_unmasked_incomplete (data : Str) (fin : Bool)
    (opcode len pos : Nat) (h : data.length < pos + len) :
    finishParse data false fin opcode false len pos = .incomplete := by
  unfold finishParse
  have hne : ¬ (false ≠ false) := by decide
  rw [if_neg hne]
  simp only [Bool.false_eq_true, ↓reduceIte]
  rw [if_pos h]

-- ---- general frame length/mask/encode→parse laws -------------------------

def beBytesN (n : Nat) : Nat → Str
  | 0 => []
  | k + 1 => (n / 256 ^ k % 256) :: beBytesN n k

theorem beBytesN_eight (n : Nat) : beBytesN n 8 = beBytes8 n := rfl

theorem beBytes8_explicit (n : Nat) :
    beBytes8 n =
      [beByte n 7, beByte n 6, beByte n 5, beByte n 4,
       beByte n 3, beByte n 2, beByte n 1, beByte n 0] := rfl

theorem readBE_pos_cons (a : Nat) (s : Str) (pos k : Nat) :
    readBE (a :: s) (pos + 1) k = readBE s pos k := by
  induction k generalizing pos with
  | zero => rfl
  | succ k ih =>
      unfold readBE
      have hnth : nth (a :: s) (pos + 1) = nth s pos := by
        cases pos <;> rfl
      rw [hnth]
      cases h : nth s pos with
      | none => simp
      | some b =>
          simp only
          rw [ih (pos + 1)]

/-- Base-256 digit decomposition: splitting `n` at an arbitrary positive
    place value `A` yields the `A`-digit and the remainder modulo `A * 256`. -/
theorem digit_decomp_A (n A : Nat) (hApos : 0 < A) :
    (n / A % 256) * A + n % A = n % (A * 256) := by
  generalize hqdef : n / A = q
  generalize hrdef : n % A = r
  have hq : n = A * q + r := by
    rw [← hqdef, ← hrdef]
    exact (Nat.div_add_mod n A).symm
  have hr : r < A := by
    rw [← hrdef]
    exact Nat.mod_lt n hApos
  have hq2 : q = 256 * (q / 256) + q % 256 := (Nat.div_add_mod q 256).symm
  have hmod : q % 256 < 256 := Nat.mod_lt q (by decide)
  have hbound : (q % 256) * A + r < A * 256 := by
    have h1 : (q % 256) * A + r < (q % 256) * A + A := Nat.add_lt_add_left hr _
    have h2 : (q % 256) * A + A = (q % 256 + 1) * A := by
      rw [Nat.add_mul]
      simp
    have h3 : (q % 256 + 1) * A ≤ 256 * A :=
      Nat.mul_le_mul_right A (Nat.succ_le_of_lt hmod)
    have h4 : 256 * A = A * 256 := Nat.mul_comm 256 A
    omega
  have hqsplit : A * (256 * (q / 256) + q % 256) =
      A * (256 * (q / 256)) + A * (q % 256) := Nat.mul_add _ _ _
  have hexp : n = (q % 256) * A + r + (A * 256) * (q / 256) := by
    calc
      n = A * q + r := hq
      _ = A * (256 * (q / 256) + q % 256) + r := by
          exact congrArg (fun x => x + r) (congrArg (fun x => A * x) hq2)
      _ = A * (256 * (q / 256)) + A * (q % 256) + r := by rw [hqsplit]
      _ = (q % 256) * A + r + (A * 256) * (q / 256) := by
          rw [← Nat.mul_assoc, Nat.mul_comm A 256, Nat.mul_comm A (q % 256)]
          ac_rfl
  rw [hexp, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hbound]

theorem digit_decomp (n k : Nat) :
    (n / 256 ^ k % 256) * 256 ^ k + n % 256 ^ k = n % 256 ^ (k + 1) := by
  rw [Nat.pow_succ]
  exact digit_decomp_A n (256 ^ k) (Nat.pow_pos (by decide : 0 < 256))

theorem readBE_beBytesN (n k : Nat) :
    readBE (beBytesN n k) 0 k = some (n % 256 ^ k) := by
  induction k with
  | zero => simp [readBE, Nat.mod_one]
  | succ k ih =>
      unfold beBytesN readBE
      have hnth0 : nth ((n / 256 ^ k % 256) :: beBytesN n k) 0 =
          some (n / 256 ^ k % 256) := rfl
      rw [hnth0]
      simp only
      rw [readBE_pos_cons (n / 256 ^ k % 256) (beBytesN n k) 0 k]
      rw [ih]
      simp only
      rw [digit_decomp n k]

theorem readBE_beBytes8 (n : Nat) :
    readBE (beBytes8 n) 0 8 = some (n % 256 ^ 8) := by
  rw [← beBytesN_eight n]
  exact readBE_beBytesN n 8

theorem readBE_append_prefix (pre tail : Str) (k : Nat) :
    readBE (pre ++ tail) pre.length k = readBE tail 0 k := by
  induction pre with
  | nil => simp [readBE]
  | cons a as ih =>
      simp only [List.cons_append, List.length_cons]
      rw [readBE_pos_cons a (as ++ tail) as.length k]
      exact ih

theorem beByte7_lt128 (n : Nat) (h : n < 2 ^ 63) : beByte n 7 < 128 := by
  unfold beByte
  have hp : 2 ^ 63 = 128 * 256 ^ 7 := by decide
  have hlt : n < 128 * 256 ^ 7 := by rw [← hp]; exact h
  have hdiv : n / 256 ^ 7 < 128 := Nat.div_lt_of_lt_mul hlt
  have hmod : n / 256 ^ 7 % 256 = n / 256 ^ 7 := Nat.mod_eq_of_lt (by omega)
  omega

theorem finishParse_masked_ok (data : Str) (fin : Bool) (opcode len pos : Nat)
    (h4 : pos + 4 ≤ data.length) (hlen : pos + 4 + len ≤ data.length) :
    finishParse data true fin opcode true len pos =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := true,
          mask := (data.drop pos).take 4,
          payload := maskBytes (((data.drop pos).drop 4).take len) ((data.drop pos).take 4) }
        (pos + 4 + len) := by
  unfold finishParse
  have hne : ¬ (true ≠ true) := by decide
  rw [if_neg hne]
  simp only [↓reduceIte]
  have hns : ¬ data.length < pos + 4 := by omega
  rw [if_neg hns]
  have hns2 : ¬ data.length < pos + 4 + len := by omega
  rw [if_neg hns2]

theorem readBE_append_right (xs rest : Str) (pos k : Nat)
    (h : pos + k ≤ xs.length) :
    readBE (xs ++ rest) pos k = readBE xs pos k := by
  induction k generalizing pos with
  | zero => rfl
  | succ k ih =>
      unfold readBE
      have hpos : pos < xs.length := by omega
      have hnth : nth (xs ++ rest) pos = nth xs pos := nth_append_prefix xs rest hpos
      rw [hnth]
      cases hx : nth xs pos with
      | none => rfl
      | some b =>
          simp only
          rw [ih (pos + 1) (by omega)]

theorem frameHeader_short_eq (fin : Bool) (opcode len : Nat) (mask : Str)
    (h : len < 126) :
    frameHeader fin opcode len mask =
      [opcode % 16 + (if fin then 128 else 0),
       (if mask.length = 4 then 128 else 0) + len] ++
        (if mask.length = 4 then mask else []) := by
  unfold frameHeader
  rw [if_pos h]
  simp

theorem frameHeader_medium_eq (fin : Bool) (opcode len : Nat) (mask : Str)
    (h1 : ¬ len < 126) (h2 : len < 65536) :
    frameHeader fin opcode len mask =
      [opcode % 16 + (if fin then 128 else 0),
       (if mask.length = 4 then 128 else 0) + 126,
       len / 256, len % 256] ++
        (if mask.length = 4 then mask else []) := by
  unfold frameHeader
  rw [if_neg h1, if_pos h2]
  simp

theorem frameHeader_long_eq (fin : Bool) (opcode len : Nat) (mask : Str)
    (h1 : ¬ len < 126) (h2 : ¬ len < 65536) :
    frameHeader fin opcode len mask =
      ([opcode % 16 + (if fin then 128 else 0),
        (if mask.length = 4 then 128 else 0) + 127] ++ beBytes8 len) ++
        (if mask.length = 4 then mask else []) := by
  unfold frameHeader
  rw [if_neg h1, if_neg h2]
  simp

theorem opcode_mod16_of_valid (opcode : Nat)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10) :
    opcode % 16 = opcode := by
  rcases hop with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem opcode_lt16_of_valid (opcode : Nat)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10) :
    opcode < 16 := by
  rcases hop with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem validParseOpcode_of_valid (opcode : Nat)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10) :
    validParseOpcode (opcode % 16) = true := by
  rcases hop with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem reserved_zero_of_valid (fin : Bool) (opcode : Nat)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10) :
    ((opcode % 16 + (if fin then 128 else 0)) / 16) % 8 = 0 := by
  rcases hop with rfl | rfl | rfl | rfl | rfl | rfl <;> cases fin <;> decide

theorem parse_fin_byte_eq (fin : Bool) (opcode : Nat)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10) :
    decide (128 ≤ opcode % 16 + (if fin then 128 else 0)) = fin := by
  rcases hop with rfl | rfl | rfl | rfl | rfl | rfl <;> cases fin <;> decide

theorem take_drop_left_eq (pre tail : Str) :
    (List.drop pre.length (pre ++ tail)).take tail.length = tail := by
  rw [List.drop_left, List.take_length]

theorem b0_mod16 (fin : Bool) (opcode : Nat) :
    (opcode % 16 + (if fin then 128 else 0)) % 16 = opcode % 16 := by
  cases fin
  · simp only [Bool.false_eq_true, ↓reduceIte]
    rw [Nat.add_zero]
    exact Nat.mod_mod opcode 16
  · simp only [↓reduceIte]
    have h : opcode % 16 + 128 = opcode % 16 + 16 * 8 := by omega
    rw [h]
    simpa [Nat.mod_mod] using Nat.add_mul_mod_self_left (opcode % 16) 16 8

theorem parse_fin_iff (fin : Bool) (opcode : Nat)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10) :
    (128 ≤ opcode % 16 + (if fin then 128 else 0)) ↔ fin = true := by
  rcases hop with rfl | rfl | rfl | rfl | rfl | rfl <;> cases fin <;> decide

theorem parseFrame_encodeFrame_short_unmasked (fin : Bool) (opcode : Nat)
    (payload mask : Str)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10)
    (hfin : 8 ≤ opcode → fin = true)
    (hlen : 8 ≤ opcode → payload.length ≤ 125)
    (hsh : payload.length < 126) (hm : mask.length ≠ 4) :
    parseFrame (encodeFrame fin opcode payload mask) false =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := false, mask := [], payload := payload }
        (encodeFrame fin opcode payload mask).length := by
  let b0 := opcode % 16 + (if fin then 128 else 0)
  let b1 := (if mask.length = 4 then 128 else 0) + payload.length
  have henc : encodeFrame fin opcode payload mask = [b0, b1] ++ payload := by
    unfold encodeFrame
    rw [frameHeader_short_eq fin opcode payload.length mask hsh]
    simp [b0, b1, hm, List.append_assoc]
  rw [henc]
  have hn0 : nth ([b0, b1] ++ payload) 0 = some b0 := rfl
  have hn1 : nth ([b0, b1] ++ payload) 1 = some b1 := rfl
  have hb1 : b1 = payload.length := by simp [b1, hm]
  have hb1lt : ¬ (128 ≤ b1) := by rw [hb1]; omega
  have hb0mod : b0 % 16 = opcode % 16 := b0_mod16 fin opcode
  have hop16 : opcode % 16 = opcode := opcode_mod16_of_valid opcode hop
  have hres : (b0 / 16) % 8 = 0 := reserved_zero_of_valid fin opcode hop
  have hvalid : validParseOpcode (b0 % 16) = true := by
    rw [hb0mod]
    exact validParseOpcode_of_valid opcode hop
  have hfinb : decide (128 ≤ b0) = fin := parse_fin_byte_eq fin opcode hop
  have hmaskb : decide (128 ≤ b1) = false := by
    simp [hb1lt]
  have hl7 : b1 % 128 = payload.length := by
    rw [hb1]
    exact Nat.mod_eq_of_lt (by omega)
  have hnot126 : ¬ (b1 % 128 = 126) := by omega
  have hnot127 : ¬ (b1 % 128 = 127) := by omega
  have hcond : ¬ (8 ≤ b0 % 16 ∧ (¬ (128 ≤ b0) ∨ 125 < b1 % 128)) := by
    intro hc
    have h8le : 8 ≤ opcode := by
      rw [← hop16, ← hb0mod]
      exact hc.1
    by_cases h8 : 8 ≤ opcode
    · have hf := hfin h8
      have hl := hlen h8
      have hprop : 128 ≤ b0 := by
        rw [show b0 = opcode % 16 + (if fin then 128 else 0) from rfl]
        exact (parse_fin_iff fin opcode hop).2 (by simp [hf])
      rcases hc.2 with hnf | hgt
      · exact hnf hprop
      · rw [hl7] at hgt; omega
    · omega
  unfold parseFrame
  rw [hn0, hn1]
  simp only
  have hresne : ¬ ((b0 / 16) % 8 ≠ 0) := by rw [hres]; decide
  rw [if_neg hresne]
  rw [if_neg (by simp [hvalid])]
  rw [if_neg (by
    intro hc
    exact hcond hc)]
  rw [if_neg hnot126]
  rw [if_neg hnot127]
  rw [hfinb, hmaskb, hl7]
  rw [finishParse_unmasked_ok ([b0, b1] ++ payload) fin (b0 % 16) payload.length 2 (by
    simp only [List.length_append, List.length_cons, List.length_nil]
    omega)]
  have hdrop : List.drop 2 ([b0, b1] ++ payload) = payload := by
    simp
  rw [hdrop, List.take_length]
  simp only [List.length_append, List.length_cons, List.length_nil]
  have hop16b : b0 % 16 = opcode := by rw [hb0mod, hop16]
  simp [hop16b]

theorem parseFrame_encodeFrame_short_masked (fin : Bool) (opcode : Nat)
    (payload mask : Str)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10)
    (hfin : 8 ≤ opcode → fin = true)
    (hlen : 8 ≤ opcode → payload.length ≤ 125)
    (hpayload : ∀ b ∈ payload, b < 256)
    (hsh : payload.length < 126) (hm : mask.length = 4) :
    parseFrame (encodeFrame fin opcode payload mask) true =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := true, mask := mask, payload := payload }
        (encodeFrame fin opcode payload mask).length := by
  let b0 := opcode % 16 + (if fin then 128 else 0)
  let b1 := (if mask.length = 4 then 128 else 0) + payload.length
  let raw := maskBytes payload mask
  have henc : encodeFrame fin opcode payload mask = [b0, b1] ++ (mask ++ raw) := by
    unfold encodeFrame
    rw [frameHeader_short_eq fin opcode payload.length mask hsh]
    simp only [b0, b1, raw, hm, ↓reduceIte]
    rw [List.append_assoc]
  rw [henc]
  have hn0 : nth ([b0, b1] ++ (mask ++ raw)) 0 = some b0 := rfl
  have hn1 : nth ([b0, b1] ++ (mask ++ raw)) 1 = some b1 := rfl
  have hb1 : b1 = 128 + payload.length := by simp [b1, hm]
  have hb0mod : b0 % 16 = opcode % 16 := b0_mod16 fin opcode
  have hop16 : opcode % 16 = opcode := opcode_mod16_of_valid opcode hop
  have hres : (b0 / 16) % 8 = 0 := reserved_zero_of_valid fin opcode hop
  have hvalid : validParseOpcode (b0 % 16) = true := by
    rw [hb0mod]
    exact validParseOpcode_of_valid opcode hop
  have hfinb : decide (128 ≤ b0) = fin := parse_fin_byte_eq fin opcode hop
  have hmaskb : decide (128 ≤ b1) = true := by
    have : 128 ≤ b1 := by rw [hb1]; omega
    simp [this]
  have hl7 : b1 % 128 = payload.length := by
    rw [hb1]
    have h : payload.length + 128 = payload.length + 128 * 1 := by omega
    rw [Nat.add_comm 128 payload.length, h, Nat.add_mul_mod_self_left,
      Nat.mod_eq_of_lt (by omega)]
  have hnot126 : ¬ (b1 % 128 = 126) := by omega
  have hnot127 : ¬ (b1 % 128 = 127) := by omega
  have hcond : ¬ (8 ≤ b0 % 16 ∧ (¬ (128 ≤ b0) ∨ 125 < b1 % 128)) := by
    intro hc
    have h8le : 8 ≤ opcode := by
      rw [← hop16, ← hb0mod]
      exact hc.1
    have hf := hfin h8le
    have hl := hlen h8le
    have hprop : 128 ≤ b0 := by
      rw [show b0 = opcode % 16 + (if fin then 128 else 0) from rfl]
      exact (parse_fin_iff fin opcode hop).2 (by simp [hf])
    rcases hc.2 with hnf | hgt
    · exact hnf hprop
    · rw [hl7] at hgt; omega
  unfold parseFrame
  rw [hn0, hn1]
  simp only
  have hresne : ¬ ((b0 / 16) % 8 ≠ 0) := by rw [hres]; decide
  rw [if_neg hresne]
  rw [if_neg (by simp [hvalid])]
  rw [if_neg (by intro hc; exact hcond hc)]
  rw [if_neg hnot126]
  rw [if_neg hnot127]
  rw [hfinb, hmaskb, hl7]
  have hdatLen : ([b0, b1] ++ (mask ++ raw)).length = 6 + payload.length := by
    simp [raw, maskBytes_length, hm]
    omega
  have hfin4 : 2 + 4 ≤ ([b0, b1] ++ (mask ++ raw)).length := by
    rw [hdatLen]; omega
  have hfinlen : 2 + 4 + payload.length ≤ ([b0, b1] ++ (mask ++ raw)).length := by
    rw [hdatLen]; omega
  rw [finishParse_masked_ok ([b0, b1] ++ (mask ++ raw)) fin (b0 % 16)
    payload.length 2 hfin4 hfinlen]
  have hdrop2 : List.drop 2 ([b0, b1] ++ (mask ++ raw)) = mask ++ raw := by simp
  have htake4 : List.take 4 (mask ++ raw) = mask := by
    rw [← hm]
    exact List.take_left
  have hdrop4 : List.drop 4 (mask ++ raw) = raw := by
    rw [← hm]
    exact List.drop_left
  have htakeLen : List.take payload.length raw = raw := by
    rw [← maskBytes_length payload mask]
    exact List.take_length
  have hinv : maskBytes raw mask = payload := maskBytes_involutive payload mask hpayload
  rw [hdrop2, hdrop4, htakeLen, htake4, hinv]
  have hdatLen' : ([b0, b1] ++ (mask ++ raw)).length = 2 + (4 + payload.length) := by
    rw [hdatLen]; omega
  have hop16b : b0 % 16 = opcode := by rw [hb0mod, hop16]
  rw [hdatLen']
  simp [hop16b]
  omega

theorem parseFrame_encodeFrame_medium_unmasked (fin : Bool) (opcode : Nat)
    (payload mask : Str)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10)
    (hfin : 8 ≤ opcode → fin = true)
    (hlen : 8 ≤ opcode → payload.length ≤ 125)
    (hmed1 : ¬ payload.length < 126) (hmed2 : payload.length < 65536)
    (hm : mask.length ≠ 4) :
    parseFrame (encodeFrame fin opcode payload mask) false =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := false, mask := [], payload := payload }
        (encodeFrame fin opcode payload mask).length := by
  let b0 := opcode % 16 + (if fin then 128 else 0)
  let b1 := (if mask.length = 4 then 128 else 0) + 126
  let b2 := payload.length / 256
  let b3 := payload.length % 256
  have henc : encodeFrame fin opcode payload mask = [b0, b1, b2, b3] ++ payload := by
    unfold encodeFrame
    rw [frameHeader_medium_eq fin opcode payload.length mask hmed1 hmed2]
    simp [b0, b1, b2, b3, hm]
  rw [henc]
  have hn0 : nth ([b0, b1, b2, b3] ++ payload) 0 = some b0 := rfl
  have hn1 : nth ([b0, b1, b2, b3] ++ payload) 1 = some b1 := rfl
  have hn2 : nth ([b0, b1, b2, b3] ++ payload) 2 = some b2 := rfl
  have hn3 : nth ([b0, b1, b2, b3] ++ payload) 3 = some b3 := rfl
  have hb1 : b1 = 126 := by simp [b1, hm]
  have hb0mod : b0 % 16 = opcode % 16 := b0_mod16 fin opcode
  have hop16 : opcode % 16 = opcode := opcode_mod16_of_valid opcode hop
  have hres : (b0 / 16) % 8 = 0 := reserved_zero_of_valid fin opcode hop
  have hvalid : validParseOpcode (b0 % 16) = true := by
    rw [hb0mod]
    exact validParseOpcode_of_valid opcode hop
  have hfinb : decide (128 ≤ b0) = fin := parse_fin_byte_eq fin opcode hop
  have hmaskb : decide (128 ≤ b1) = false := by
    rw [hb1]; decide
  have hl7 : b1 % 128 = 126 := by rw [hb1]
  have hcond : ¬ (8 ≤ b0 % 16 ∧ (¬ (128 ≤ b0) ∨ 125 < b1 % 128)) := by
    intro hc
    have h8le : 8 ≤ opcode := by
      rw [← hop16, ← hb0mod]
      exact hc.1
    have hl := hlen h8le
    omega
  have hmedlen : b2 * 256 + b3 = payload.length := by
    have hdiv := Nat.div_add_mod payload.length 256
    rw [Nat.mul_comm 256] at hdiv
    simpa [b2, b3] using hdiv
  unfold parseFrame
  rw [hn0, hn1]
  simp only
  have hresne : ¬ ((b0 / 16) % 8 ≠ 0) := by rw [hres]; decide
  rw [if_neg hresne]
  rw [if_neg (by simp [hvalid])]
  rw [if_neg (by intro hc; exact hcond hc)]
  rw [if_pos hl7]
  rw [hn2, hn3]
  simp only
  rw [hfinb, hmaskb, hmedlen]
  rw [finishParse_unmasked_ok ([b0, b1, b2, b3] ++ payload) fin (b0 % 16)
    payload.length 4 (by
      simp only [List.length_append, List.length_cons, List.length_nil]
      omega)]
  have hdrop : List.drop 4 ([b0, b1, b2, b3] ++ payload) = payload := by
    simp
  rw [hdrop, List.take_length]
  have hdatLen : ([b0, b1, b2, b3] ++ payload).length = 4 + payload.length := by
    simp
    omega
  have hop16b : b0 % 16 = opcode := by rw [hb0mod, hop16]
  rw [hdatLen]
  simp [hop16b]

theorem parseFrame_encodeFrame_medium_masked (fin : Bool) (opcode : Nat)
    (payload mask : Str)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10)
    (hfin : 8 ≤ opcode → fin = true)
    (hlen : 8 ≤ opcode → payload.length ≤ 125)
    (hpayload : ∀ b ∈ payload, b < 256)
    (hmed1 : ¬ payload.length < 126) (hmed2 : payload.length < 65536)
    (hm : mask.length = 4) :
    parseFrame (encodeFrame fin opcode payload mask) true =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := true, mask := mask, payload := payload }
        (encodeFrame fin opcode payload mask).length := by
  let b0 := opcode % 16 + (if fin then 128 else 0)
  let b1 := (if mask.length = 4 then 128 else 0) + 126
  let b2 := payload.length / 256
  let b3 := payload.length % 256
  let raw := maskBytes payload mask
  have henc : encodeFrame fin opcode payload mask = [b0, b1, b2, b3] ++ (mask ++ raw) := by
    unfold encodeFrame
    rw [frameHeader_medium_eq fin opcode payload.length mask hmed1 hmed2]
    simp only [b0, b1, b2, b3, raw, hm, ↓reduceIte]
    rw [List.append_assoc]
  rw [henc]
  have hn0 : nth ([b0, b1, b2, b3] ++ (mask ++ raw)) 0 = some b0 := rfl
  have hn1 : nth ([b0, b1, b2, b3] ++ (mask ++ raw)) 1 = some b1 := rfl
  have hn2 : nth ([b0, b1, b2, b3] ++ (mask ++ raw)) 2 = some b2 := rfl
  have hn3 : nth ([b0, b1, b2, b3] ++ (mask ++ raw)) 3 = some b3 := rfl
  have hb1 : b1 = 254 := by simp [b1, hm]
  have hb0mod : b0 % 16 = opcode % 16 := b0_mod16 fin opcode
  have hop16 : opcode % 16 = opcode := opcode_mod16_of_valid opcode hop
  have hres : (b0 / 16) % 8 = 0 := reserved_zero_of_valid fin opcode hop
  have hvalid : validParseOpcode (b0 % 16) = true := by
    rw [hb0mod]
    exact validParseOpcode_of_valid opcode hop
  have hfinb : decide (128 ≤ b0) = fin := parse_fin_byte_eq fin opcode hop
  have hmaskb : decide (128 ≤ b1) = true := by
    rw [hb1]; decide
  have hl7 : b1 % 128 = 126 := by rw [hb1]
  have hcond : ¬ (8 ≤ b0 % 16 ∧ (¬ (128 ≤ b0) ∨ 125 < b1 % 128)) := by
    intro hc
    have h8le : 8 ≤ opcode := by
      rw [← hop16, ← hb0mod]
      exact hc.1
    have hl := hlen h8le
    omega
  have hmedlen : b2 * 256 + b3 = payload.length := by
    have hdiv := Nat.div_add_mod payload.length 256
    rw [Nat.mul_comm 256] at hdiv
    simpa [b2, b3] using hdiv
  unfold parseFrame
  rw [hn0, hn1]
  simp only
  have hresne : ¬ ((b0 / 16) % 8 ≠ 0) := by rw [hres]; decide
  rw [if_neg hresne]
  rw [if_neg (by simp [hvalid])]
  rw [if_neg (by intro hc; exact hcond hc)]
  rw [if_pos hl7]
  rw [hn2, hn3]
  simp only
  rw [hfinb, hmaskb, hmedlen]
  have hdatLen : ([b0, b1, b2, b3] ++ (mask ++ raw)).length = 8 + payload.length := by
    simp [raw, maskBytes_length, hm]
    omega
  have hfin4 : 4 + 4 ≤ ([b0, b1, b2, b3] ++ (mask ++ raw)).length := by
    rw [hdatLen]; omega
  have hfinlen : 4 + 4 + payload.length ≤ ([b0, b1, b2, b3] ++ (mask ++ raw)).length := by
    rw [hdatLen]; omega
  rw [finishParse_masked_ok ([b0, b1, b2, b3] ++ (mask ++ raw)) fin (b0 % 16)
    payload.length 4 hfin4 hfinlen]
  have hdrop4' : List.drop 4 ([b0, b1, b2, b3] ++ (mask ++ raw)) = mask ++ raw := by simp
  have htake4 : List.take 4 (mask ++ raw) = mask := by
    rw [← hm]
    exact List.take_left
  have hdrop4 : List.drop 4 (mask ++ raw) = raw := by
    rw [← hm]
    exact List.drop_left
  have htakeLen : List.take payload.length raw = raw := by
    rw [← maskBytes_length payload mask]
    exact List.take_length
  have hinv : maskBytes raw mask = payload := maskBytes_involutive payload mask hpayload
  rw [hdrop4', hdrop4, htakeLen, htake4, hinv]
  have hdatLen' : ([b0, b1, b2, b3] ++ (mask ++ raw)).length =
      4 + (4 + payload.length) := by
    rw [hdatLen]; omega
  have hop16b : b0 % 16 = opcode := by rw [hb0mod, hop16]
  rw [hdatLen']
  simp [hop16b]
  omega

theorem nth_long_prefix (b0 b1 n : Nat) (rest : Str) :
    nth ([b0, b1] ++ (beBytes8 n ++ rest)) 2 = some (beByte n 7) := by
  rw [beBytes8_explicit n]
  simp [nth]

theorem readBE_long_prefix (b0 b1 n : Nat) (rest : Str) :
    readBE ([b0, b1] ++ (beBytes8 n ++ rest)) 2 8 = some (n % 256 ^ 8) := by
  have h1 := readBE_append_prefix [b0, b1] (beBytes8 n ++ rest) 8
  rw [show ([b0, b1].length) = 2 from rfl] at h1
  rw [h1]
  rw [readBE_append_right (beBytes8 n) rest 0 8 (by simp [beBytes8_length])]
  exact readBE_beBytes8 n

theorem length_long_prefix (b0 b1 n : Nat) (rest : Str) :
    ([b0, b1] ++ (beBytes8 n ++ rest)).length = 10 + rest.length := by
  simp [beBytes8_length]
  omega

theorem drop10_long_prefix (b0 b1 n : Nat) (rest : Str) :
    List.drop 10 ([b0, b1] ++ (beBytes8 n ++ rest)) = rest := by
  rw [beBytes8_explicit n]
  simp [List.drop]

theorem parseFrame_encodeFrame_long_unmasked (fin : Bool) (opcode : Nat)
    (payload mask : Str)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10)
    (hfin : 8 ≤ opcode → fin = true)
    (hlen : 8 ≤ opcode → payload.length ≤ 125)
    (hlong1 : ¬ payload.length < 65536) (hlt : payload.length < 2 ^ 63)
    (hm : mask.length ≠ 4) :
    parseFrame (encodeFrame fin opcode payload mask) false =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := false, mask := [], payload := payload }
        (encodeFrame fin opcode payload mask).length := by
  let b0 := opcode % 16 + (if fin then 128 else 0)
  let b1 := (if mask.length = 4 then 128 else 0) + 127
  let len := payload.length
  have henc : encodeFrame fin opcode payload mask =
      [b0, b1] ++ (beBytes8 len ++ payload) := by
    unfold encodeFrame
    rw [frameHeader_long_eq fin opcode payload.length mask (by omega) hlong1]
    simp [b0, b1, len, hm, List.append_assoc]
  rw [henc]
  have hn0 : nth ([b0, b1] ++ (beBytes8 len ++ payload)) 0 = some b0 := rfl
  have hn1 : nth ([b0, b1] ++ (beBytes8 len ++ payload)) 1 = some b1 := rfl
  have hn2 : nth ([b0, b1] ++ (beBytes8 len ++ payload)) 2 =
      some (beByte len 7) := nth_long_prefix b0 b1 len payload
  have hrb : readBE ([b0, b1] ++ (beBytes8 len ++ payload)) 2 8 =
      some (len % 256 ^ 8) := readBE_long_prefix b0 b1 len payload
  have hmodlen : len % 256 ^ 8 = len := by
    exact Nat.mod_eq_of_lt (by
      have : 2 ^ 63 < 256 ^ 8 := by decide
      omega)
  have htop : ¬ (128 ≤ beByte len 7) := by
    have := beByte7_lt128 len hlt
    omega
  have hb1 : b1 = 127 := by simp [b1, hm]
  have hb0mod : b0 % 16 = opcode % 16 := b0_mod16 fin opcode
  have hop16 : opcode % 16 = opcode := opcode_mod16_of_valid opcode hop
  have hres : (b0 / 16) % 8 = 0 := reserved_zero_of_valid fin opcode hop
  have hvalid : validParseOpcode (b0 % 16) = true := by
    rw [hb0mod]
    exact validParseOpcode_of_valid opcode hop
  have hfinb : decide (128 ≤ b0) = fin := parse_fin_byte_eq fin opcode hop
  have hmaskb : decide (128 ≤ b1) = false := by
    rw [hb1]; decide
  have hl7 : b1 % 128 = 127 := by rw [hb1]
  have hnot126 : ¬ (b1 % 128 = 126) := by omega
  have hcond : ¬ (8 ≤ b0 % 16 ∧ (¬ (128 ≤ b0) ∨ 125 < b1 % 128)) := by
    intro hc
    have h8le : 8 ≤ opcode := by
      rw [← hop16, ← hb0mod]
      exact hc.1
    have hl := hlen h8le
    omega
  unfold parseFrame
  rw [hn0, hn1]
  simp only
  have hresne : ¬ ((b0 / 16) % 8 ≠ 0) := by rw [hres]; decide
  rw [if_neg hresne]
  rw [if_neg (by simp [hvalid])]
  rw [if_neg (by intro hc; exact hcond hc)]
  rw [if_neg hnot126]
  rw [if_pos hl7]
  rw [hn2]
  simp only
  rw [if_neg htop]
  rw [hrb]
  rw [hmodlen]
  dsimp only
  rw [hfinb, hmaskb]
  have hdatLen : ([b0, b1] ++ (beBytes8 len ++ payload)).length = 10 + len :=
    length_long_prefix b0 b1 len payload
  rw [finishParse_unmasked_ok ([b0, b1] ++ (beBytes8 len ++ payload)) fin
    (b0 % 16) payload.length 10 (by rw [hdatLen]; omega)]
  have hdrop : List.drop 10 ([b0, b1] ++ (beBytes8 len ++ payload)) = payload :=
    drop10_long_prefix b0 b1 len payload
  rw [hdrop, List.take_length]
  have hop16b : b0 % 16 = opcode := by rw [hb0mod, hop16]
  rw [hdatLen]
  simp [hop16b]
  omega

theorem parseFrame_encodeFrame_long_masked (fin : Bool) (opcode : Nat)
    (payload mask : Str)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10)
    (hfin : 8 ≤ opcode → fin = true)
    (hlen : 8 ≤ opcode → payload.length ≤ 125)
    (hpayload : ∀ b ∈ payload, b < 256)
    (hlong1 : ¬ payload.length < 65536) (hlt : payload.length < 2 ^ 63)
    (hm : mask.length = 4) :
    parseFrame (encodeFrame fin opcode payload mask) true =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := true, mask := mask, payload := payload }
        (encodeFrame fin opcode payload mask).length := by
  let b0 := opcode % 16 + (if fin then 128 else 0)
  let b1 := (if mask.length = 4 then 128 else 0) + 127
  let len := payload.length
  let raw := maskBytes payload mask
  have henc : encodeFrame fin opcode payload mask =
      [b0, b1] ++ (beBytes8 len ++ (mask ++ raw)) := by
    unfold encodeFrame
    rw [frameHeader_long_eq fin opcode payload.length mask (by omega) hlong1]
    simp only [b0, b1, len, raw, hm, ↓reduceIte]
    simp [List.append_assoc]
  rw [henc]
  have hn0 : nth ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))) 0 = some b0 := rfl
  have hn1 : nth ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))) 1 = some b1 := rfl
  have hn2 : nth ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))) 2 =
      some (beByte len 7) := nth_long_prefix b0 b1 len (mask ++ raw)
  have hrb : readBE ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))) 2 8 =
      some (len % 256 ^ 8) := readBE_long_prefix b0 b1 len (mask ++ raw)
  have hmodlen : len % 256 ^ 8 = len := by
    exact Nat.mod_eq_of_lt (by
      have : 2 ^ 63 < 256 ^ 8 := by decide
      omega)
  have htop : ¬ (128 ≤ beByte len 7) := by
    have := beByte7_lt128 len hlt
    omega
  have hb1 : b1 = 255 := by simp [b1, hm]
  have hb0mod : b0 % 16 = opcode % 16 := b0_mod16 fin opcode
  have hop16 : opcode % 16 = opcode := opcode_mod16_of_valid opcode hop
  have hres : (b0 / 16) % 8 = 0 := reserved_zero_of_valid fin opcode hop
  have hvalid : validParseOpcode (b0 % 16) = true := by
    rw [hb0mod]
    exact validParseOpcode_of_valid opcode hop
  have hfinb : decide (128 ≤ b0) = fin := parse_fin_byte_eq fin opcode hop
  have hmaskb : decide (128 ≤ b1) = true := by
    rw [hb1]; decide
  have hl7 : b1 % 128 = 127 := by rw [hb1]
  have hnot126 : ¬ (b1 % 128 = 126) := by omega
  have hcond : ¬ (8 ≤ b0 % 16 ∧ (¬ (128 ≤ b0) ∨ 125 < b1 % 128)) := by
    intro hc
    have h8le : 8 ≤ opcode := by
      rw [← hop16, ← hb0mod]
      exact hc.1
    have hl := hlen h8le
    omega
  unfold parseFrame
  rw [hn0, hn1]
  simp only
  have hresne : ¬ ((b0 / 16) % 8 ≠ 0) := by rw [hres]; decide
  rw [if_neg hresne]
  rw [if_neg (by simp [hvalid])]
  rw [if_neg (by intro hc; exact hcond hc)]
  rw [if_neg hnot126]
  rw [if_pos hl7]
  rw [hn2]
  simp only
  rw [if_neg htop]
  rw [hrb]
  rw [hmodlen]
  dsimp only
  rw [hfinb, hmaskb]
  have hdatLen : ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))).length =
      14 + payload.length := by
    rw [length_long_prefix]
    simp [raw, maskBytes_length, hm]
    omega
  have hfin4 : 10 + 4 ≤ ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))).length := by
    rw [hdatLen]; omega
  have hfinlen : 10 + 4 + payload.length ≤
      ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))).length := by
    rw [hdatLen]; omega
  rw [finishParse_masked_ok ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))) fin
    (b0 % 16) payload.length 10 hfin4 hfinlen]
  have hdrop10 : List.drop 10 ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))) =
      mask ++ raw := drop10_long_prefix b0 b1 len (mask ++ raw)
  have htake4 : List.take 4 (mask ++ raw) = mask := by
    rw [← hm]
    exact List.take_left
  have hdrop4 : List.drop 4 (mask ++ raw) = raw := by
    rw [← hm]
    exact List.drop_left
  have htakeLen : List.take payload.length raw = raw := by
    rw [← maskBytes_length payload mask]
    exact List.take_length
  have hinv : maskBytes raw mask = payload := maskBytes_involutive payload mask hpayload
  rw [hdrop10, hdrop4, htakeLen, htake4, hinv]
  have hdatLen' : ([b0, b1] ++ (beBytes8 len ++ (mask ++ raw))).length =
      10 + (4 + payload.length) := by
    rw [hdatLen]; omega
  have hop16b : b0 % 16 = opcode := by rw [hb0mod, hop16]
  rw [hdatLen']
  simp [hop16b]
  omega

/-- General short/medium/long, masked/unmasked encode→parse roundtrip:
    the header length encoding reconstructs the payload length (including the
    16-bit and 64-bit big-endian forms), masking is inverted, and the parse
    consumes the whole encoded frame. -/
theorem parseFrame_encodeFrame (fin : Bool) (opcode : Nat) (payload mask : Str)
    (hop : opcode = 0 ∨ opcode = 1 ∨ opcode = 2 ∨ opcode = 8 ∨ opcode = 9 ∨ opcode = 10)
    (hfin : 8 ≤ opcode → fin = true)
    (hlen : 8 ≤ opcode → payload.length ≤ 125)
    (hpayload : ∀ b ∈ payload, b < 256)
    (hlt : payload.length < 2 ^ 63) :
    parseFrame (encodeFrame fin opcode payload mask) (decide (mask.length = 4)) =
      ParseOutcome.ok
        { fin := fin, opcode := opcode, masked := decide (mask.length = 4),
          mask := (if mask.length = 4 then mask else []),
          payload := payload }
        (encodeFrame fin opcode payload mask).length := by
  by_cases hm : mask.length = 4
  · have hexp : decide (mask.length = 4) = true := by simp [hm]
    rw [hexp]
    by_cases hsh : payload.length < 126
    · simpa [hm] using parseFrame_encodeFrame_short_masked fin opcode payload mask
        hop hfin hlen hpayload hsh hm
    · by_cases hmed : payload.length < 65536
      · simpa [hm] using parseFrame_encodeFrame_medium_masked fin opcode payload mask
          hop hfin hlen hpayload hsh hmed hm
      · simpa [hm] using parseFrame_encodeFrame_long_masked fin opcode payload mask
          hop hfin hlen hpayload hmed hlt hm
  · have hexp : decide (mask.length = 4) = false := by simp [hm]
    rw [hexp]
    by_cases hsh : payload.length < 126
    · simpa [hm] using parseFrame_encodeFrame_short_unmasked fin opcode payload mask
        hop hfin hlen hsh hm
    · by_cases hmed : payload.length < 65536
      · simpa [hm] using parseFrame_encodeFrame_medium_unmasked fin opcode payload mask
          hop hfin hlen hsh hmed hm
      · simpa [hm] using parseFrame_encodeFrame_long_unmasked fin opcode payload mask
          hop hfin hlen hmed hlt hm

-- Concrete frame roundtrips and rejection witnesses (kernel `decide`).

theorem encode_parse_short_unmasked_example :
    parseFrame (encodeFrame true 1 (strLit "hello") []) false =
      ParseOutcome.ok ⟨true, 1, false, [], strLit "hello"⟩
        (encodeFrame true 1 (strLit "hello") []).length := by
  decide

theorem encode_parse_short_masked_example :
    parseFrame (encodeFrame true 2 (strLit "hello") (strLit "abcd")) true =
      ParseOutcome.ok ⟨true, 2, true, strLit "abcd", strLit "hello"⟩
        (encodeFrame true 2 (strLit "hello") (strLit "abcd")).length := by
  decide

theorem parse_masking_mismatch_example :
    parseFrame (encodeFrame true 1 (strLit "hello") []) true =
      ParseOutcome.badMask := by
  decide

theorem parse_truncated_example :
    parseFrame [129] false = ParseOutcome.incomplete := by
  decide

theorem parse_rejects_reserved_bits :
    parseFrame [193, 0] false = ParseOutcome.badFrame := by decide

theorem parse_rejects_unknown_opcode :
    parseFrame [131, 0] false = ParseOutcome.badFrame := by decide

theorem parse_rejects_fragmented_control :
    parseFrame [9, 0] false = ParseOutcome.badFrame := by decide

theorem parse_rejects_control_length :
    parseFrame [137, 126, 0, 1, 65] false = ParseOutcome.badFrame := by decide

theorem parse_rejects_long_msb_length :
    parseFrame ([130, 127, 128] ++ List.replicate 7 0) false =
      ParseOutcome.badFrame := by decide

theorem parse_long_truncated_example :
    parseFrame (frameHeader true 2 70000 []) false =
      ParseOutcome.incomplete := by decide

theorem parse_long_small_length_example :
    parseFrame ([130, 127, 0, 0, 0, 0, 0, 0, 0, 1, 65]) false =
      ParseOutcome.ok ⟨true, 2, false, [], [65]⟩ 11 := by decide

theorem encodeFrame_control_length_example :
    frameHeader true 9 126 [] =
      [137, 126, 0, 126] ∧
      (frameHeader true 2 70000 []).length = 10 := by decide

theorem maskBytes_short_mask_example :
    maskBytes (strLit "abcd") [1] =
      [96, 98, 99, 100] := by decide

theorem maskBytes_nonmultiple_mask_example :
    maskBytes (strLit "abcde") [1, 2, 3] =
      [96, 96, 96, 100, 100] := by decide

-- ---- accept header extraction (`websocket_parse_accept_header`) -----------

def dropWhileSpace : Str → Str
  | [] => []
  | 32 :: cs => dropWhileSpace cs
  | c :: cs => c :: cs

def takeUntilCRLF : Str → Str
  | [] => []
  | c :: cs =>
      if c = 13 ∨ c = 10 then [] else c :: takeUntilCRLF cs

def findSubstrFrom (needle : Str) : Str → Nat → Option Nat
  | [], _ => none
  | h :: t, i =>
      if isPrefix needle (h :: t) then some i
      else findSubstrFrom needle t (i + 1)

def findSubstr (needle hay : Str) : Option Nat :=
  findSubstrFrom needle hay 0

/-- Split HTTP header text into lines, removing LF and a trailing CR. -/
def wsSplitLinesAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | 10 :: cs => cur.reverse :: wsSplitLinesAux [] cs
  | c :: cs => wsSplitLinesAux (c :: cur) cs

def wsStripCR (s : Str) : Str :=
  match s.reverse with
  | 13 :: rest => rest.reverse
  | _ => s

def wsHeaderLines (text : Str) : List Str :=
  (wsSplitLinesAux [] text).map wsStripCR

def wsIsContinuation : Str → Bool
  | c :: _ => decide (c = 32 ∨ c = 9)
  | [] => false

def wsFindColonAux : Str → Nat → Option Nat
  | [], _ => none
  | c :: cs, i => if c = 58 then some i else wsFindColonAux cs (i + 1)

def wsSplitHeader (line : Str) : Option (Str × Str) :=
  match wsFindColonAux line 0 with
  | none => none
  | some pos => some (line.take pos, line.drop (pos + 1))

def wsTrimOWS (s : Str) : Str := trim s

def wsMergeValue (old add : Str) : Str :=
  if add = [] then old else if old = [] then add else old ++ [32] ++ add

/-- Unfolded values for one header name, rejecting matches after the blank
    line and folding a continuation only into the immediately preceding
    header (source fixed to track the last field). -/
def wsHeaderValuesRev (wanted : Str) : List Str → List Str → Bool → List Str
  | [], values, _ => values
  | line :: rest, values, last =>
      if line = [] then values
      else if wsIsContinuation line then
        if last then
          match values with
          | [] => wsHeaderValuesRev wanted rest values last
          | v :: vs =>
              wsHeaderValuesRev wanted rest
                (wsMergeValue v (wsTrimOWS line) :: vs) last
        else wsHeaderValuesRev wanted rest values last
      else
        match wsSplitHeader line with
        | none => wsHeaderValuesRev wanted rest values false
        | some (key, value) =>
            if lowerStr key = wanted then
              wsHeaderValuesRev wanted rest (wsTrimOWS value :: values) true
            else wsHeaderValuesRev wanted rest values false

def wsHeaderValues (text name : Str) : List Str :=
  (wsHeaderValuesRev (lowerStr name) (List.drop 1 (wsHeaderLines text)) [] false).reverse

def wsSplitCommaAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = 44 then cur.reverse :: wsSplitCommaAux [] cs
      else wsSplitCommaAux (c :: cur) cs

def wsHeaderHasToken (text name token : Str) : Bool :=
  let wanted := lowerStr token
  (wsHeaderValues text name).any (fun v =>
    (wsSplitCommaAux [] v).any (fun part => lowerStr (wsTrimOWS part) == wanted))

/-- `websocket_parse_accept_header`: first value of the real header field,
    ignoring status line, body text, and prefixed header names. -/
def parseAcceptHeader (text : Str) : Option Str :=
  match wsHeaderValues text (strLit "Sec-WebSocket-Accept") with
  | v :: _ => some v
  | [] => none

theorem takeUntilCRLF_no_crlf (s : Str) :
    13 ∉ takeUntilCRLF s ∧ 10 ∉ takeUntilCRLF s := by
  induction s with
  | nil => simp [takeUntilCRLF]
  | cons c cs ih =>
      unfold takeUntilCRLF
      by_cases h : c = 13 ∨ c = 10
      · simp [h]
      · simp only [h, ↓reduceIte]
        have h13 : c ≠ 13 := fun e => h (Or.inl e)
        have h10 : c ≠ 10 := fun e => h (Or.inr e)
        constructor
        · intro hm
          rcases List.mem_cons.mp hm with hEq | hm'
          · exact h13 hEq.symm
          · exact ih.1 hm'
        · intro hm
          rcases List.mem_cons.mp hm with hEq | hm'
          · exact h10 hEq.symm
          · exact ih.2 hm'

theorem dropWhileSpace_eq_self_of_no_space (s : Str) (h : 32 ∉ s) :
    dropWhileSpace s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 32 := fun e => h (by simp [e])
      have hcs : 32 ∉ cs := fun hm => h (by simp [hm])
      unfold dropWhileSpace
      simp [hc, ih hcs]

theorem dropWhileSpace_no_leading_space (s : Str) :
    dropWhileSpace s = [] ∨ (dropWhileSpace s).head? ≠ some 32 := by
  induction s with
  | nil => left; rfl
  | cons c cs ih =>
      by_cases hc : c = 32
      · subst hc
        unfold dropWhileSpace
        exact ih
      · unfold dropWhileSpace
        right
        simp [hc]

theorem parseAcceptHeader_examples :
    parseAcceptHeader (strLit "HTTP/1.1 101 Switching Protocols\r\nSec-WebSocket-Accept: abc=\r\n\r\n") =
      some (strLit "abc=") ∧
    parseAcceptHeader (strLit "HTTP/1.1 101\r\nsec-websocket-accept:   xyz\r\n") =
      some (strLit "xyz") ∧
    parseAcceptHeader (strLit "HTTP/1.1 200 OK\r\n\r\n") = none := by
  decide

theorem parseAcceptHeader_hardened_examples :
    parseAcceptHeader (strLit "HTTP/1.1 101\r\nX-Sec-WebSocket-Accept: fake\r\nSec-WebSocket-Accept: real\r\n\r\nbody Sec-WebSocket-Accept: fake") =
        some (strLit "real") ∧
      parseAcceptHeader (strLit "HTTP/1.1 101\r\n\r\nSec-WebSocket-Accept: body") = none ∧
      parseAcceptHeader (strLit "HTTP/1.1 101\r\nSec-WebSocket-Accept: a\r\nConnection: keep-alive,\r\n Upgrade\r\n\r\n") =
        some (strLit "a") := by
  decide

theorem wsHeaderHasToken_examples :
    wsHeaderHasToken (strLit "HTTP/1.1 101\r\nConnection: keep-alive, Upgrade\r\n\r\n") (strLit "Connection") (strLit "upgrade") = true ∧
      wsHeaderHasToken (strLit "HTTP/1.1 101\r\nX-Connection: Upgrade\r\n\r\n") (strLit "Connection") (strLit "upgrade") = false := by
  decide

/-- Continue folding only into the target field: a continuation after a
    non-target header must not be appended to an earlier target value. -/
theorem wsHeaderValues_unfold_last_only :
    wsHeaderValues
        (strLit "HTTP/1.1 101\r\nSec-WebSocket-Accept: a\r\nConnection: keep-alive,\r\n Upgrade\r\n\r\n")
        (strLit "Sec-WebSocket-Accept") = [strLit "a"] := by
  decide

theorem parse_accept_ignores_body_and_prefix :
    parseAcceptHeader (strLit "HTTP/1.1 101\r\n\r\nSec-WebSocket-Accept: x") = none ∧
      parseAcceptHeader (strLit "Sec-WebSocket-Accept: x\r\n") = none := by
  decide

/-- Handshake framing key length validation: base64 decode gives 16 bytes;
    model the strict length predicate and RFC accept check relation. -/
def validateKeyLen (decodedLen : Nat) : Bool :=
  decodedLen == 16

theorem validateKeyLen_examples :
    validateKeyLen 16 = true ∧ validateKeyLen 15 = false ∧
      validateKeyLen 17 = false ∧ validateKeyLen 0 = false := by decide

-- ---- strict frame state machine and header rules -------------------------

/-- Message-assembly state of `websocket_conn_read`: idle, or assembling a
    fragmented message with its initial data opcode and accumulated bytes. -/
inductive ReadState where
  | idle
  | assembling (opcode : Nat) (data : Str)
  deriving Repr

inductive ReadStep
  | needMore
  | error (reason : Nat)
  | text (s : Str)
  | binary (s : Str)
  | closed (code : Nat) (reason : Str)
  | ignore
  deriving Repr

def isControlOpcode (op : Nat) : Bool := decide (op = 8 ∨ op = 9 ∨ op = 10)
def isDataOpcode (op : Nat) : Bool := decide (op = 0 ∨ op = 1 ∨ op = 2)

/-- Strict transition for a decoded data/continuation frame (`websocket_conn_read`,
    lines 674-705): continuation without an active message errors; a new data
    frame while assembling errors; size cap enforced; fragmented start opens
    assembly; final continuation closes it. -/
def connStep (maxBytes : Nat) : ReadState → ParsedFrame → ReadStep := fun st fr =>
  if fr.opcode = 9 then .ignore
  else if fr.opcode = 10 then .ignore
  else if fr.opcode = 8 then .closed 1000 []
  else if fr.opcode = 1 ∨ fr.opcode = 2 then
    match st with
    | .assembling _ _ => .error 1
    | .idle =>
        if fr.fin then
          if fr.payload.length > maxBytes then .error 2
          else if fr.opcode = 1 then .text []
          else .binary []
        else
          if fr.payload.length > maxBytes then .error 2
          else .ignore
  else if fr.opcode = 0 then
    match st with
    | .idle => .error 3
    | .assembling op data =>
        if (data ++ fr.payload).length > maxBytes then .error 2
        else if fr.fin then
          if op = 1 then .text [] else .binary []
        else .ignore
  else .error 4

theorem connStep_continuation_idle_errors (maxBytes : Nat) (fr : ParsedFrame)
    (ho : fr.opcode = 0) :
    connStep maxBytes .idle fr = .error 3 := by
  unfold connStep
  simp [ho]

theorem connStep_new_data_during_assembly_errors (maxBytes : Nat)
    (op : Nat) (ds : Str) (fr : ParsedFrame)
    (ho : fr.opcode = 1 ∨ fr.opcode = 2) :
    connStep maxBytes (.assembling op ds) fr = .error 1 := by
  unfold connStep
  rcases ho with ho | ho <;> simp [ho]

theorem connStep_control_ignored (maxBytes : Nat) (st : ReadState) (fr : ParsedFrame)
    (ho : fr.opcode = 9 ∨ fr.opcode = 10) :
    connStep maxBytes st fr = .ignore := by
  unfold connStep
  rcases ho with ho | ho <;> simp [ho]

theorem connStep_close_returns_closed (maxBytes : Nat) (st : ReadState) (fr : ParsedFrame)
    (ho : fr.opcode = 8) :
    ∃ code r, connStep maxBytes st fr = .closed code r := by
  unfold connStep
  simp [ho]

theorem connStep_unknown_opcode_errors (maxBytes : Nat) (st : ReadState) (fr : ParsedFrame)
    (h0 : fr.opcode ≠ 8) (h1 : fr.opcode ≠ 9) (h2 : fr.opcode ≠ 10)
    (h3 : fr.opcode ≠ 0) (h4 : fr.opcode ≠ 1) (h5 : fr.opcode ≠ 2) :
    connStep maxBytes st fr = .error 4 := by
  unfold connStep
  simp [h0, h1, h2, h3, h4, h5]

/-- Strict header-level opcode/control rules applied by `parseFrame`: a control
    opcode (8, 9, 10) must be FIN and carry at most 125 payload bytes. -/
def controlRulesOK (fin : Bool) (opcode l7 : Nat) : Bool :=
  if 8 ≤ opcode then fin && decide (l7 ≤ 125) else true

theorem controlRulesOK_fragmented_control_fails (fin : Bool) (opcode l7 : Nat)
    (h8 : 8 ≤ opcode) (hfin : fin = false) :
    controlRulesOK fin opcode l7 = false := by
  unfold controlRulesOK
  simp [h8, hfin]

theorem controlRulesOK_oversize_control_fails (fin : Bool) (opcode l7 : Nat)
    (h8 : 8 ≤ opcode) (hbig : 125 < l7) :
    controlRulesOK fin opcode l7 = false := by
  unfold controlRulesOK
  simp [h8, show ¬ l7 ≤ 125 by omega]

theorem controlRulesOK_valid (fin : Bool) (opcode l7 : Nat)
    (h : ¬ (8 ≤ opcode ∧ (¬ fin ∨ 125 < l7))) :
    controlRulesOK fin opcode l7 = true := by
  unfold controlRulesOK
  by_cases h8 : 8 ≤ opcode
  · have hfin : fin = true := by
      cases hf : fin with
      | true => rfl
      | false => exact absurd (Or.inl (by simp [hf])) (fun hc => h ⟨h8, hc⟩)
    have hle : l7 ≤ 125 := by omega
    simp [h8, hfin, hle]
  · simp [h8]

end Websocket

-- ===========================================================================
-- 4. Mail address/header/date helpers (`stdlib/ext/http/mail.x`)
-- ===========================================================================

namespace Mail

-- ---- `mail_is_atext` (lines 47-59) -----------------------------------------

def isAtext (c : Nat) : Bool :=
  (decide (48 ≤ c) && decide (c ≤ 57)) ||
  (decide (65 ≤ c) && decide (c ≤ 90)) ||
  (decide (97 ≤ c) && decide (c ≤ 122)) ||
  c == 33 || c == 35 || c == 36 || c == 37 || c == 38 || c == 39 ||
  c == 42 || c == 43 || c == 45 || c == 47 || c == 61 || c == 63 ||
  c == 94 || c == 95 || c == 96 || c == 123 || c == 124 || c == 125 || c == 126

theorem isAtext_iff (c : Nat) :
    isAtext c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
      c = 33 ∨ c = 35 ∨ c = 36 ∨ c = 37 ∨ c = 38 ∨ c = 39 ∨
      c = 42 ∨ c = 43 ∨ c = 45 ∨ c = 47 ∨ c = 61 ∨ c = 63 ∨
      c = 94 ∨ c = 95 ∨ c = 96 ∨ c = 123 ∨ c = 124 ∨ c = 125 ∨ c = 126 := by
  unfold isAtext
  simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, or_assoc]

theorem isAtext_digit (c : Nat) (h1 : 48 ≤ c) (h2 : c ≤ 57) :
    isAtext c = true := by
  rw [isAtext_iff]
  exact Or.inl ⟨h1, h2⟩

theorem isAtext_upper (c : Nat) (h1 : 65 ≤ c) (h2 : c ≤ 90) :
    isAtext c = true := by
  rw [isAtext_iff]
  exact Or.inr (Or.inl ⟨h1, h2⟩)

theorem isAtext_lower (c : Nat) (h1 : 97 ≤ c) (h2 : c ≤ 122) :
    isAtext c = true := by
  rw [isAtext_iff]
  exact Or.inr (Or.inr (Or.inl ⟨h1, h2⟩))

theorem isAtext_examples :
    isAtext 48 = true ∧ isAtext 57 = true ∧
    isAtext 65 = true ∧ isAtext 90 = true ∧
    isAtext 97 = true ∧ isAtext 122 = true ∧
    isAtext 33 = true ∧ isAtext 35 = true ∧ isAtext 36 = true ∧
    isAtext 37 = true ∧ isAtext 38 = true ∧ isAtext 39 = true ∧
    isAtext 42 = true ∧ isAtext 43 = true ∧ isAtext 45 = true ∧
    isAtext 47 = true ∧ isAtext 61 = true ∧ isAtext 63 = true ∧
    isAtext 94 = true ∧ isAtext 95 = true ∧ isAtext 96 = true ∧
    isAtext 123 = true ∧ isAtext 124 = true ∧ isAtext 125 = true ∧
    isAtext 126 = true := by decide

theorem isAtext_rejects_examples :
    isAtext 0 = false ∧ isAtext 32 = false ∧ isAtext 34 = false ∧
    isAtext 40 = false ∧ isAtext 41 = false ∧ isAtext 44 = false ∧
    isAtext 46 = false ∧ isAtext 58 = false ∧ isAtext 59 = false ∧
    isAtext 60 = false ∧ isAtext 62 = false ∧ isAtext 64 = false ∧
    isAtext 91 = false ∧ isAtext 92 = false ∧ isAtext 93 = false ∧
    isAtext 127 = false := by decide

-- ---- `mail_unquote` / escaping (lines 61-79, 92-120) -----------------------

def unescapeQuotedAux : Str → Str
  | [] => []
  | 92 :: c :: rest => c :: unescapeQuotedAux rest
  | c :: rest => c :: unescapeQuotedAux rest

def escapeQuotedAux : Str → Str
  | [] => []
  | c :: cs =>
      if c = 92 ∨ c = 34 then 92 :: c :: escapeQuotedAux cs
      else c :: escapeQuotedAux cs

def dropLastC : Str → Str
  | [] => []
  | [_] => []
  | c :: cs => c :: dropLastC cs

theorem dropLastC_append_single (a : Str) (x : Nat) :
    dropLastC (a ++ [x]) = a := by
  induction a with
  | nil => rfl
  | cons c cs ih =>
      cases cs with
      | nil => rfl
      | cons d ds =>
          simp only [List.cons_append]
          change c :: dropLastC ((d :: ds) ++ [x]) = c :: d :: ds
          rw [ih]

theorem unescapeQuotedAux_nil : unescapeQuotedAux [] = [] := rfl

theorem unescapeQuotedAux_no_backslash (s : Str) (h : 92 ∉ s) :
    unescapeQuotedAux s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 92 := fun e => h (by simp [e])
      have hcs : 92 ∉ cs := fun hm => h (by simp [hm])
      cases cs with
      | nil =>
          simp [unescapeQuotedAux, hc]
      | cons d ds =>
          simp [unescapeQuotedAux, hc, ih hcs]

theorem unescapeQuotedAux_length_le (s : Str) :
    (unescapeQuotedAux s).length ≤ s.length := by
  induction s using unescapeQuotedAux.induct with
  | case1 => simp [unescapeQuotedAux]
  | case2 c rest ih =>
      simp only [unescapeQuotedAux, List.length_cons]
      omega
  | case3 c rest hnot ih =>
      cases rest with
      | nil => simp [unescapeQuotedAux]
      | cons d ds =>
          have hc : c ≠ 92 := fun e => hnot d ds e rfl
          simp only [unescapeQuotedAux, hc, ↓reduceIte, List.length_cons] at ih ⊢
          omega

theorem unescapeQuotedAux_escapeQuotedAux (s : Str) :
    unescapeQuotedAux (escapeQuotedAux s) = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      unfold escapeQuotedAux
      by_cases hc : c = 92 ∨ c = 34
      · rw [if_pos hc]
        rcases hc with rfl | rfl <;> simp [unescapeQuotedAux, ih]
      · rw [if_neg hc]
        have hc92 : c ≠ 92 := fun e => hc (Or.inl e)
        have hc34 : c ≠ 34 := fun e => hc (Or.inr e)
        simp [unescapeQuotedAux, hc92, ih]

theorem escapeQuotedAux_length_le (s : Str) :
    s.length ≤ (escapeQuotedAux s).length := by
  induction s with
  | nil => simp [escapeQuotedAux]
  | cons c cs ih =>
      unfold escapeQuotedAux
      by_cases hc : c = 92 ∨ c = 34
      · rw [if_pos hc]
        simp only [List.length_cons]
        omega
      · rw [if_neg hc]
        simp only [List.length_cons]
        omega

theorem escapeQuotedAux_mem (s : Str) (c : Nat) (hc : c ∈ s) :
    c ∈ escapeQuotedAux s := by
  induction s with
  | nil => cases hc
  | cons a as ih =>
      rcases List.mem_cons.mp hc with rfl | hmem
      · unfold escapeQuotedAux
        by_cases hcond : c = 92 ∨ c = 34
        · rw [if_pos hcond]
          simp
        · rw [if_neg hcond]
          simp
      · unfold escapeQuotedAux
        by_cases hcond : a = 92 ∨ a = 34
        · rw [if_pos hcond]
          simp only [List.mem_cons]
          exact Or.inr (Or.inr (ih hmem))
        · rw [if_neg hcond]
          simp only [List.mem_cons]
          exact Or.inr (ih hmem)

/-- `mail_unquote` (lines 61-79), with the source's `strings.trim` restricted to
    ASCII whitespace and a hand-written `dropLast`. -/
def unquote (s : Str) : Str :=
  let t := trim s
  match t with
  | [] => []
  | q :: rest =>
      if q = 34 then
        match rest.getLast? with
        | some l => if l = 34 then unescapeQuotedAux (dropLastC rest) else t
        | none => t
      else t

theorem trim_quoted_escape (esc : Str) :
    trim (34 :: (esc ++ [34])) = 34 :: (esc ++ [34]) := by
  have hhead : HeadOK (34 :: (esc ++ [34])) :=
    Or.inr ⟨34, esc ++ [34], rfl, by decide⟩
  have htail : TailOK (34 :: (esc ++ [34])) := by
    refine Or.inr ⟨34 :: esc, 34, ?_, by decide⟩
    simp
  unfold trim
  rw [trimL_eq_self_of_headOK _ hhead, trimR_eq_self_of_tailOK _ htail]

theorem unquote_quoted_escape (s : Str) :
    unquote (34 :: (escapeQuotedAux s ++ [34])) = s := by
  unfold unquote
  rw [trim_quoted_escape]
  have hlast : (escapeQuotedAux s ++ [34]).getLast? = some 34 :=
    lastChar_append_single (escapeQuotedAux s) 34
  have hdrop : dropLastC (escapeQuotedAux s ++ [34]) = escapeQuotedAux s :=
    dropLastC_append_single (escapeQuotedAux s) 34
  simp only [hlast, hdrop, ↓reduceIte]
  exact unescapeQuotedAux_escapeQuotedAux s

theorem unquote_examples :
    unquote [34, 34] = [] ∧
    unquote (strLit "  alice  ") = strLit "alice" ∧
    unquote (strLit "\"abc") = strLit "\"abc" ∧
    unquote (strLit "\"a\\\"b\"") = strLit "a\"b" ∧
    unquote (strLit "a\\b") = strLit "a\\b" := by decide

-- ---- `mail_address_string` (lines 81-120) ---------------------------------

def needsQuote : Str → Bool
  | [] => false
  | c :: cs =>
      ((!isAtext c) && c != 32 && c != 46) || needsQuote cs

theorem needsQuote_nil : needsQuote [] = false := rfl

theorem needsQuote_eq_false_iff (s : Str) :
    needsQuote s = false ↔
      ∀ c ∈ s, isAtext c = true ∨ c = 32 ∨ c = 46 := by
  induction s with
  | nil =>
      simp [needsQuote]
  | cons a as ih =>
      unfold needsQuote
      rw [Bool.or_eq_false_iff]
      constructor
      · rintro ⟨hhead, htail⟩
        have hprop : isAtext a = true ∨ a = 32 ∨ a = 46 := by
          by_cases ha : isAtext a = true
          · exact Or.inl ha
          · have haf : isAtext a = false := by cases h : isAtext a <;> simp_all
            by_cases h32 : a = 32
            · exact Or.inr (Or.inl h32)
            · by_cases h46 : a = 46
              · exact Or.inr (Or.inr h46)
              · exfalso
                have hb32 : (a == 32) = false := by
                  cases hb : (a == 32)
                  · rfl
                  · exact absurd (by simpa [beq_iff_eq] using hb) h32
                have hb46 : (a == 46) = false := by
                  cases hb : (a == 46)
                  · rfl
                  · exact absurd (by simpa [beq_iff_eq] using hb) h46
                have hleft : ((!isAtext a) && (a != 32) && (a != 46)) = true := by
                  simp [haf, bne_eq, hb32, hb46]
                rw [hleft] at hhead
                cases hhead
        intro c hc
        have hcm := List.mem_cons.mp hc
        rcases hcm with hEq | hmem
        · rw [hEq]; exact hprop
        · exact (ih.mp htail) c hmem
      · intro h
        constructor
        · have hprop := h a (by simp)
          rcases hprop with h1 | h2 | h3
          · simp [h1]
          · subst h2; simp
          · subst h3; simp
        · exact ih.mpr (fun c hc => h c (by simp [hc]))

theorem needsQuote_atext (s : Str) (h : ∀ c ∈ s, isAtext c = true) :
    needsQuote s = false := by
  rw [needsQuote_eq_false_iff]
  intro c hc
  exact Or.inl (h c hc)

def quoteName (name : Str) : Str :=
  if needsQuote name then 34 :: (escapeQuotedAux name ++ [34]) else name

def addressString (name addr : Str) : Str :=
  if name = [] then addr
  else quoteName name ++ [32, 60] ++ addr ++ [62]

theorem addressString_empty_name (addr : Str) :
    addressString [] addr = addr := by simp [addressString]

theorem addressString_plain (name addr : Str) (hne : name ≠ [])
    (hq : needsQuote name = false) :
    addressString name addr = name ++ [32, 60] ++ addr ++ [62] := by
  unfold addressString quoteName
  rw [if_neg hne]
  simp [hq]

theorem addressString_quoted (name addr : Str) (hne : name ≠ [])
    (hq : needsQuote name = true) :
    addressString name addr =
      34 :: (escapeQuotedAux name ++ (34 :: (32 :: (60 :: (addr ++ [62]))))) := by
  unfold addressString quoteName
  rw [if_neg hne]
  simp [hq]

theorem addressString_atext_plain (name addr : Str) (hne : name ≠ [])
    (h : ∀ c ∈ name, isAtext c = true) :
    addressString name addr = name ++ [32, 60] ++ addr ++ [62] :=
  addressString_plain name addr hne (needsQuote_atext name h)

theorem addressString_examples :
    addressString (strLit "Alice") (strLit "a@b.com") =
      strLit "Alice <a@b.com>" ∧
    addressString (strLit "Alice Smith") (strLit "a@b.com") =
      strLit "Alice Smith <a@b.com>" ∧
    addressString (strLit "A, B") (strLit "a@b.com") =
      strLit "\"A, B\" <a@b.com>" ∧
    addressString (strLit "A\"B") (strLit "a@b.com") =
      strLit "\"A\\\"B\" <a@b.com>" := by decide

theorem quoteName_quoted_unquote (name : Str) (h : needsQuote name = true) :
    unquote (quoteName name) = name := by
  unfold quoteName
  rw [if_pos h]
  exact unquote_quoted_escape name

-- ---- `mail_strip_comments` (lines 122-158) ---------------------------------

def stripAux (depth : Nat) (inQuote escaped : Bool) (out : Str) : Str → Option Str
  | [] => if depth = 0 ∧ inQuote = false then some out else none
  | c :: cs =>
      if escaped then
        stripAux depth inQuote false (if depth = 0 then out ++ [c] else out) cs
      else if inQuote then
        if c = 92 then stripAux depth true true (out ++ [c]) cs
        else if c = 34 then stripAux depth false false (out ++ [c]) cs
        else stripAux depth true false (out ++ [c]) cs
      else if c = 34 then stripAux depth true false (out ++ [c]) cs
      else if c = 40 then stripAux (depth + 1) false false out cs
      else if c = 41 then
        if depth = 0 then none else stripAux (depth - 1) false false out cs
      else if depth = 0 then stripAux depth false false (out ++ [c]) cs
      else stripAux depth false false out cs

def stripComments (s : Str) : Option Str := stripAux 0 false false [] s

theorem stripAux_plain (out s : Str)
    (h : ∀ c ∈ s, c ≠ 34 ∧ c ≠ 40 ∧ c ≠ 41) :
    stripAux 0 false false out s = some (out ++ s) := by
  induction s generalizing out with
  | nil => simp [stripAux]
  | cons c cs ih =>
      have hc := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 34 ∧ x ≠ 40 ∧ x ≠ 41 :=
        fun x hx => h x (by simp [hx])
      simp only [stripAux, hc.1, hc.2.1, hc.2.2, Bool.false_eq_true, ↓reduceIte]
      rw [ih (out ++ [c]) hcs]
      simp

theorem stripComments_plain (s : Str)
    (h : ∀ c ∈ s, c ≠ 34 ∧ c ≠ 40 ∧ c ≠ 41) :
    stripComments s = some s := by
  unfold stripComments
  have ht := stripAux_plain [] s h
  simpa using ht

theorem stripComments_examples :
    stripComments (strLit "a(b)c") = some (strLit "ac") ∧
    stripComments (strLit "a(b(c)d)e") = some (strLit "ae") ∧
    stripComments (strLit "(nested (x) y)") = some (strLit "") ∧
    stripComments (strLit "a\"(b)\"c") = some (strLit "a\"(b)\"c") ∧
    stripComments (strLit "a)b") = none ∧
    stripComments (strLit "a(b") = none ∧
    stripComments (strLit "\"abc") = none := by decide

-- ---- `mail_validate_address` (lines 160-185) ------------------------------

def badAddrChar (c : Nat) : Bool :=
  decide (c ≤ 32) || c == 127 || c == 60 || c == 62 || c == 44 ||
  c == 40 || c == 41 || c == 34

def hasBadAddrChar : Str → Bool
  | [] => false
  | c :: cs => badAddrChar c || hasBadAddrChar cs

def countAt : Str → Nat
  | [] => 0
  | c :: cs => (if c = 64 then 1 else 0) + countAt cs

def firstAtAux (s : Str) (i : Nat) : Option Nat :=
  match s with
  | [] => none
  | c :: cs => if c = 64 then some i else firstAtAux cs (i + 1)

def firstAt (s : Str) : Option Nat := firstAtAux s 0

def afterAt : Str → Option Str
  | [] => none
  | c :: cs => if c = 64 then some cs else afterAt cs

def noDoubleDot : Str → Bool
  | [] => true
  | [_] => true
  | a :: b :: rest =>
      !(decide (a = 46) && decide (b = 46)) && noDoubleDot (b :: rest)

def domainOK (d : Str) : Bool :=
  if d = [] then false
  else if d.head? = some 46 then false
  else if d.getLast? = some 46 then false
  else noDoubleDot d

def validAddress (addr : Str) : Bool :=
  if addr = [] then false
  else if hasBadAddrChar addr then false
  else if countAt addr ≠ 1 then false
  else
    match firstAt addr, afterAt addr with
    | some i, some dom =>
        if i = 0 ∨ i + 1 ≥ addr.length then false else domainOK dom
    | _, _ => false

theorem validAddress_empty : validAddress [] = false := by simp [validAddress]

theorem validAddress_false_of_bad (addr : Str)
    (h : hasBadAddrChar addr = true) : validAddress addr = false := by
  unfold validAddress
  by_cases hempty : addr = []
  · simp [hempty]
  · rw [if_neg hempty, if_pos h]

theorem validAddress_structure (addr : Str) (h : validAddress addr = true) :
    addr ≠ [] ∧ hasBadAddrChar addr = false ∧ countAt addr = 1 ∧
    ∃ i dom, firstAt addr = some i ∧ afterAt addr = some dom ∧
      0 < i ∧ i + 1 < addr.length ∧ domainOK dom = true := by
  unfold validAddress at h
  by_cases h1 : addr = []
  · rw [if_pos h1] at h; cases h
  · rw [if_neg h1] at h
    by_cases hb : hasBadAddrChar addr = true
    · rw [if_pos hb] at h; cases h
    · have hbf : hasBadAddrChar addr = false := by
        cases x : hasBadAddrChar addr <;> simp_all
      rw [if_neg hb] at h
      by_cases hc : countAt addr ≠ 1
      · rw [if_pos hc] at h; cases h
      · have hc1 : countAt addr = 1 := by omega
        rw [if_neg hc] at h
        cases hf : firstAt addr with
        | none =>
            simp only [hf] at h
            cases h
        | some i =>
            cases ha : afterAt addr with
            | none =>
                simp only [hf, ha] at h
                cases h
            | some dom =>
                simp only [hf, ha] at h
                by_cases hcond : i = 0 ∨ i + 1 ≥ addr.length
                · rw [if_pos hcond] at h; cases h
                · rw [if_neg hcond] at h
                  have hi0 : 0 < i := by omega
                  have hilen : i + 1 < addr.length := by omega
                  exact ⟨h1, hbf, hc1, i, dom, rfl, rfl, hi0, hilen, h⟩

theorem domainOK_nil : domainOK [] = false := by simp [domainOK]

theorem domainOK_imp_no_double_dot (d : Str) (h : domainOK d = true) :
    noDoubleDot d = true := by
  unfold domainOK at h
  by_cases h1 : d = []
  · rw [if_pos h1] at h; cases h
  · rw [if_neg h1] at h
    by_cases h2 : d.head? = some 46
    · rw [if_pos h2] at h; cases h
    · rw [if_neg h2] at h
      by_cases h3 : d.getLast? = some 46
      · rw [if_pos h3] at h; cases h
      · rw [if_neg h3] at h
        exact h

theorem domainOK_examples :
    domainOK (strLit "example.com") = true ∧
    domainOK (strLit "a.b") = true ∧
    domainOK (strLit ".com") = false ∧
    domainOK (strLit "com.") = false ∧
    domainOK (strLit "a..b") = false := by decide

theorem validAddress_examples :
    validAddress (strLit "user@example.com") = true ∧
    validAddress (strLit "a.b+c@x.y") = true ∧
    validAddress (strLit "u@d") = true ∧
    validAddress (strLit "a@b..c") = false ∧
    validAddress (strLit "a@.b") = false ∧
    validAddress (strLit "a@b.") = false ∧
    validAddress (strLit "a b@c") = false ∧
    validAddress (strLit "a@b@c") = false ∧
    validAddress (strLit "@b") = false ∧
    validAddress (strLit "a@") = false ∧
    validAddress (strLit "a<b@c") = false ∧
    validAddress (strLit "a,b@c") = false ∧
    validAddress (strLit "a(b)@c") = false ∧
    validAddress (strLit "a\"b@c") = false ∧
    validAddress [97, 127, 64, 98] = false := by decide

-- ---- `mail_split_addresses` (lines 253-294) -------------------------------

def splitAux (inQuote escaped : Bool) (angle paren : Nat)
    (cur : Str) (parts : List Str) : Str → List Str
  | [] =>
      let tail := trim cur
      if tail.length > 0 ∨ parts = [] then parts ++ [tail] else parts
  | ch :: rest =>
      if escaped then
        splitAux inQuote false angle paren (cur ++ [ch]) parts rest
      else if inQuote then
        if ch = 92 then splitAux true true angle paren (cur ++ [ch]) parts rest
        else if ch = 34 then splitAux false false angle paren (cur ++ [ch]) parts rest
        else splitAux true false angle paren (cur ++ [ch]) parts rest
      else if ch = 34 then splitAux true false angle paren (cur ++ [ch]) parts rest
      else if ch = 40 then
        splitAux false false angle (paren + 1) (cur ++ [ch]) parts rest
      else if ch = 41 then
        splitAux false false angle (if paren > 0 then paren - 1 else 0)
          (cur ++ [ch]) parts rest
      else if ch = 60 then
        splitAux false false (angle + 1) paren (cur ++ [ch]) parts rest
      else if ch = 62 then
        splitAux false false (if angle > 0 then angle - 1 else 0) paren
          (cur ++ [ch]) parts rest
      else if ch = 44 ∧ angle = 0 ∧ paren = 0 then
        splitAux false false 0 0 [] (parts ++ [trim cur]) rest
      else splitAux false false angle paren (cur ++ [ch]) parts rest

def splitAddresses (s : Str) : List Str :=
  splitAux false false 0 0 [] [] s

theorem splitAux_nonempty (s : Str) (inQuote escaped : Bool) (angle paren : Nat)
    (cur : Str) (parts : List Str) :
    splitAux inQuote escaped angle paren cur parts s ≠ [] := by
  induction s generalizing inQuote escaped angle paren cur parts with
  | nil =>
      unfold splitAux
      by_cases hcond : (trim cur).length > 0 ∨ parts = []
      · rw [if_pos hcond]
        intro hnil
        have hmem : trim cur ∈ parts ++ [trim cur] := by simp
        rw [hnil] at hmem
        cases hmem
      · rw [if_neg hcond]
        intro hnil
        exact (fun hp => hcond (Or.inr hp)) hnil
  | cons ch rest ih =>
      unfold splitAux
      repeat (first | split | exact ih _ _ _ _ _ _)

theorem splitAddresses_nonempty (s : Str) : splitAddresses s ≠ [] :=
  splitAux_nonempty s false false 0 0 [] []

theorem splitAddresses_examples :
    splitAddresses (strLit "a@b, c@d") = [strLit "a@b", strLit "c@d"] ∧
    splitAddresses (strLit "\"Doe, John\" <j@x>, k@y") =
      [strLit "\"Doe, John\" <j@x>", strLit "k@y"] ∧
    splitAddresses (strLit "<a,b@c>, d@e") =
      [strLit "<a,b@c>", strLit "d@e"] ∧
    splitAddresses (strLit "(a,b) <x@y>") = [strLit "(a,b) <x@y>"] ∧
    splitAddresses (strLit "a@b,") = [strLit "a@b"] ∧
    splitAddresses (strLit "") = [strLit ""] ∧
    splitAddresses (strLit "   ") = [strLit ""] := by decide

-- ---- header lookup and mutation (lines 357-410) ---------------------------

abbrev Header := List (Str × Str)

def keyEq (a b : Str) : Bool := lowerStr a == lowerStr b

theorem keyEq_iff (a b : Str) : keyEq a b = true ↔ lowerStr a = lowerStr b := by
  unfold keyEq
  exact beq_iff_eq

theorem keyEq_self (a : Str) : keyEq a a = true := by
  rw [keyEq_iff]

def headerGet : Header → Str → Option Str
  | [], _ => none
  | (k, v) :: rest, key => if keyEq k key then some v else headerGet rest key

def headerValues : Header → Str → List Str
  | [], _ => []
  | (k, v) :: rest, key =>
      if keyEq k key then v :: headerValues rest key else headerValues rest key

def headerHas : Header → Str → Bool
  | [], _ => false
  | (k, _) :: rest, key => if keyEq k key then true else headerHas rest key

def headerAdd (h : Header) (key value : Str) : Header := h ++ [(key, value)]

theorem headerHas_iff_values_ne_nil (h : Header) (key : Str) :
    headerHas h key = true ↔ headerValues h key ≠ [] := by
  induction h with
  | nil => simp [headerHas, headerValues]
  | cons e es ih =>
      rcases e with ⟨k, v⟩
      cases hb : keyEq k key <;>
        simp [headerHas, headerValues, hb, ih]

theorem headerGet_mem_values (h : Header) (key v : Str)
    (hg : headerGet h key = some v) : v ∈ headerValues h key := by
  induction h with
  | nil => simp [headerGet] at hg
  | cons e es ih =>
      rcases e with ⟨k, v0⟩
      cases hb : keyEq k key
      · simp [headerGet, headerValues, hb] at hg ⊢
        exact ih hg
      · simp [headerGet, headerValues, hb] at hg ⊢
        rw [hg]; simp

theorem headerGet_none_of_has_false (h : Header) (key : Str)
    (hh : headerHas h key = false) : headerGet h key = none := by
  induction h with
  | nil => rfl
  | cons e es ih =>
      rcases e with ⟨k, v⟩
      cases hb : keyEq k key
      · simp [headerHas, headerGet, hb] at hh ⊢
        exact ih hh
      · simp [headerHas, headerGet, hb] at hh

theorem headerGet_some_of_has_true (h : Header) (key : Str)
    (hh : headerHas h key = true) : ∃ v, headerGet h key = some v := by
  induction h with
  | nil => simp [headerHas] at hh
  | cons e es ih =>
      rcases e with ⟨k, v⟩
      cases hb : keyEq k key
      · simp [headerHas, headerGet, hb] at hh ⊢
        exact ih hh
      · exact ⟨v, by simp [headerGet, hb]⟩

theorem headerGet_some_of_values_cons (h : Header) (key v : Str) (vs : List Str)
    (hv : headerValues h key = v :: vs) : headerGet h key = some v := by
  induction h with
  | nil => simp [headerValues] at hv
  | cons e es ih =>
      rcases e with ⟨k, v0⟩
      cases hb : keyEq k key
      · simp [headerGet, headerValues, hb] at hv ⊢
        exact ih hv
      · simp [headerGet, headerValues, hb] at hv ⊢
        rcases hv with ⟨h0, _⟩
        rw [h0]

theorem headerGet_append_single (h : Header) (k v key : Str) :
    headerGet (h ++ [(k, v)]) key =
      match headerGet h key with
      | some x => some x
      | none => if keyEq k key then some v else none := by
  induction h with
  | nil => simp [headerGet]
  | cons e es ih =>
      rcases e with ⟨k0, v0⟩
      simp only [List.cons_append, headerGet]
      cases hb : keyEq k0 key <;> simp [headerGet, hb, ih]

theorem headerGet_add_same (h : Header) (key value : Str) :
    headerGet (headerAdd h key value) key =
      match headerGet h key with
      | some x => some x
      | none => some value := by
  unfold headerAdd
  rw [headerGet_append_single]
  cases hg : headerGet h key with
  | some x => rfl
  | none =>
      simp only
      rw [keyEq_self]
      simp

theorem headerValues_append (a b : Header) (key : Str) :
    headerValues (a ++ b) key = headerValues a key ++ headerValues b key := by
  induction a with
  | nil => simp [headerValues]
  | cons e es ih =>
      rcases e with ⟨k, v⟩
      cases hb : keyEq k key <;> simp [headerValues, hb, ih]

theorem headerHas_append_eq (a b : Header) (key : Str) :
    headerHas (a ++ b) key = (headerHas a key || headerHas b key) := by
  induction a with
  | nil => simp [headerHas]
  | cons e es ih =>
      rcases e with ⟨k, v⟩
      cases hb : keyEq k key <;> simp [headerHas, hb, ih]

theorem headerValues_add (h : Header) (key value k : Str) :
    headerValues (headerAdd h key value) k =
      headerValues h k ++ (if keyEq key k then [value] else []) := by
  unfold headerAdd
  rw [headerValues_append]
  simp [headerValues]

theorem headerAdd_has_self (h : Header) (key value : Str) :
    headerHas (headerAdd h key value) key = true := by
  rw [headerHas_iff_values_ne_nil, headerValues_add]
  simp [keyEq_self]

theorem headerGet_append_of_some (h tail : Header) (key v : Str)
    (hg : headerGet h key = some v) :
    headerGet (h ++ tail) key = some v := by
  induction h with
  | nil => simp [headerGet] at hg
  | cons e es ih =>
      rcases e with ⟨k0, v0⟩
      cases hb : keyEq k0 key <;> simp [headerGet, hb] at hg ⊢
      · exact ih hg
      · exact hg

theorem header_examples :
    headerGet [(strLit "From", strLit "a@b"), (strLit "from", strLit "c@d")]
        (strLit "FROM") = some (strLit "a@b") ∧
    headerValues [(strLit "From", strLit "a@b"), (strLit "from", strLit "c@d")]
        (strLit "from") = [strLit "a@b", strLit "c@d"] ∧
    headerHas [(strLit "Subject", strLit "hi")] (strLit "subject") = true ∧
    headerHas [(strLit "Subject", strLit "hi")] (strLit "from") = false ∧
    headerGet (headerAdd [(strLit "A", strLit "1")] (strLit "a") (strLit "2"))
        (strLit "A") = some (strLit "1") ∧
    headerValues (headerAdd [(strLit "A", strLit "1")] (strLit "a") (strLit "2"))
        (strLit "A") = [strLit "1", strLit "2"] := by decide

-- ---- month and timezone helpers (lines 420-512) ---------------------------

def monthNumber (name : Str) : Nat :=
  let l := lowerStr name
  if l = strLit "jan" then 1
  else if l = strLit "feb" then 2
  else if l = strLit "mar" then 3
  else if l = strLit "apr" then 4
  else if l = strLit "may" then 5
  else if l = strLit "jun" then 6
  else if l = strLit "jul" then 7
  else if l = strLit "aug" then 8
  else if l = strLit "sep" then 9
  else if l = strLit "oct" then 10
  else if l = strLit "nov" then 11
  else if l = strLit "dec" then 12
  else 0

theorem monthNumber_lower (name : Str) :
    monthNumber (lowerStr name) = monthNumber name := by
  unfold monthNumber
  rw [lowerStr_idempotent]

theorem monthNumber_bounds (name : Str) : monthNumber name ≤ 12 := by
  unfold monthNumber
  dsimp only
  repeat (first | split | omega)

theorem monthNumber_examples :
    monthNumber (strLit "jan") = 1 ∧ monthNumber (strLit "FEB") = 2 ∧
    monthNumber (strLit "Mar") = 3 ∧ monthNumber (strLit "apr") = 4 ∧
    monthNumber (strLit "may") = 5 ∧ monthNumber (strLit "jun") = 6 ∧
    monthNumber (strLit "jul") = 7 ∧ monthNumber (strLit "aug") = 8 ∧
    monthNumber (strLit "sep") = 9 ∧ monthNumber (strLit "oct") = 10 ∧
    monthNumber (strLit "nov") = 11 ∧ monthNumber (strLit "dec") = 12 ∧
    monthNumber (strLit "xyz") = 0 ∧ monthNumber (strLit "") = 0 := by decide

def twoDigitChars (n : Nat) : Str :=
  if n < 10 then [48, 48 + n] else [48 + n / 10, 48 + n % 10]

theorem twoDigitChars_length_two (n : Nat) (h : n < 100) :
    (twoDigitChars n).length = 2 := by
  unfold twoDigitChars
  by_cases h10 : n < 10
  · rw [if_pos h10]; rfl
  · rw [if_neg h10]; rfl

theorem twoDigitChars_examples :
    twoDigitChars 0 = strLit "00" ∧
    twoDigitChars 5 = strLit "05" ∧
    twoDigitChars 23 = strLit "23" ∧
    twoDigitChars 99 = strLit "99" := by decide

def twoDigitVal (a b : Nat) : Option Nat :=
  if 48 ≤ a ∧ a ≤ 57 ∧ 48 ≤ b ∧ b ≤ 57 then
    some ((a - 48) * 10 + (b - 48))
  else none

theorem twoDigitVal_bounds (a b v : Nat) (h : twoDigitVal a b = some v) :
    v ≤ 99 := by
  unfold twoDigitVal at h
  by_cases hc : 48 ≤ a ∧ a ≤ 57 ∧ 48 ≤ b ∧ b ≤ 57
  · rw [if_pos hc] at h
    injection h with hv
    subst hv
    have ha : a ≤ 57 := hc.2.1
    have hb : b ≤ 57 := hc.2.2.2
    omega
  · rw [if_neg hc] at h; cases h

theorem twoDigitVal_examples :
    twoDigitVal 48 53 = some 5 ∧
    twoDigitVal 50 51 = some 23 ∧
    twoDigitVal 48 58 = none ∧
    twoDigitVal 47 53 = none := by decide

def isLetter (c : Nat) : Bool :=
  decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))

def zoneOffset (zone : Str) : Option Str :=
  let l := lowerStr zone
  if l = strLit "ut" ∨ l = strLit "utc" ∨ l = strLit "gmt" ∨ l = strLit "z" then
    some (strLit "+00:00")
  else if l = strLit "est" then some (strLit "-05:00")
  else if l = strLit "edt" then some (strLit "-04:00")
  else if l = strLit "cst" then some (strLit "-06:00")
  else if l = strLit "cdt" then some (strLit "-05:00")
  else if l = strLit "mst" then some (strLit "-07:00")
  else if l = strLit "mdt" then some (strLit "-06:00")
  else if l = strLit "pst" then some (strLit "-08:00")
  else if l = strLit "pdt" then some (strLit "-07:00")
  else
    match zone with
    | sign :: a :: b :: c :: d :: [] =>
        if sign = 43 ∨ sign = 45 then
          match twoDigitVal a b, twoDigitVal c d with
          | some hh, some mm =>
              if hh ≤ 23 ∧ mm ≤ 59 then
                some (sign :: (twoDigitChars hh ++ (58 :: twoDigitChars mm)))
              else none
          | _, _ => none
        else if isLetter a = true ∧ isLetter b = true ∧ isLetter c = true ∧
            isLetter d = true then
          some (strLit "+00:00")
        else none
    | [a, b, c] =>
        if isLetter a = true ∧ isLetter b = true ∧ isLetter c = true then
          some (strLit "+00:00")
        else none
    | _ => none

theorem zoneOffset_examples :
    zoneOffset (strLit "UTC") = some (strLit "+00:00") ∧
    zoneOffset (strLit "gmt") = some (strLit "+00:00") ∧
    zoneOffset (strLit "Z") = some (strLit "+00:00") ∧
    zoneOffset (strLit "EST") = some (strLit "-05:00") ∧
    zoneOffset (strLit "pdt") = some (strLit "-07:00") ∧
    zoneOffset (strLit "+0530") = some (strLit "+05:30") ∧
    zoneOffset (strLit "-0800") = some (strLit "-08:00") ∧
    zoneOffset (strLit "+0000") = some (strLit "+00:00") ∧
    zoneOffset (strLit "+2400") = none ∧
    zoneOffset (strLit "+0060") = none ∧
    zoneOffset (strLit "+05a0") = none ∧
    zoneOffset (strLit "+530") = none ∧
    zoneOffset (strLit "xyz") = some (strLit "+00:00") ∧
    zoneOffset (strLit "ABC") = some (strLit "+00:00") ∧
    zoneOffset (strLit "xy") = none ∧
    zoneOffset (strLit "xyzz") = none := by decide




-- ---- hardened address / date / message pure helpers -----------------------

/-- Strict decimal parser (`mail_parse_digits`): nonempty ASCII digits only,
    with the source's 100000000 upper guard. -/
def parseDigitsStrict (text : Str) : Option Nat :=
  if text = [] then none
  else
    let rec go (s : Str) (acc : Nat) : Option Nat :=
      match s with
      | [] => if acc ≤ 100000000 then some acc else none
      | c :: cs =>
          if 48 ≤ c ∧ c ≤ 57 then
            let next := acc * 10 + (c - 48)
            if next ≤ 100000000 then go cs next else none
          else none
    go text 0

theorem parseDigitsStrict_examples :
    parseDigitsStrict (strLit "123") = some 123 ∧
      parseDigitsStrict (strLit "0") = some 0 ∧
      parseDigitsStrict [] = none ∧
      parseDigitsStrict (strLit "-1") = none ∧
      parseDigitsStrict (strLit "+1") = none ∧
      parseDigitsStrict (strLit "1 2") = none ∧
      parseDigitsStrict (strLit "12a") = none ∧
      parseDigitsStrict (strLit "999999999") = none := by decide

/-- `mail_parse_date` year expansion: 2-digit 00..68 -> 2000s, 69..99 -> 1900s;
    3-digit -> +1900; 4-digit unchanged; other lengths rejected. -/
def expandYear (year width : Nat) : Option Nat :=
  if width = 2 then
    some (if year < 69 then year + 2000 else year + 1900)
  else if width = 3 then some (year + 1900)
  else if width = 4 then some year
  else none

theorem expandYear_examples :
    expandYear 68 2 = some 2068 ∧
      expandYear 69 2 = some 1969 ∧
      expandYear 106 3 = some 2006 ∧
      expandYear 2006 4 = some 2006 ∧
      expandYear 5 1 = none ∧
      expandYear 12345 5 = none := by decide

def leapYear (year : Nat) : Bool :=
  decide (year % 4 = 0 ∧ (year % 100 ≠ 0 ∨ year % 400 = 0))

def daysInMonth (year month : Nat) : Nat :=
  if month = 2 then
    if leapYear year then 29 else 28
  else if month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11 then 30
  else 31

theorem calendar_examples :
    leapYear 2000 = true ∧ leapYear 1900 = false ∧
      leapYear 2024 = true ∧ leapYear 2023 = false ∧
      daysInMonth 2000 2 = 29 ∧ daysInMonth 2023 2 = 28 ∧
      daysInMonth 2023 4 = 30 ∧ daysInMonth 2023 1 = 31 := by decide

theorem daysInMonth_bounds (year month : Nat)
    (hm : 1 ≤ month ∧ month ≤ 12) :
    28 ≤ daysInMonth year month ∧ daysInMonth year month ≤ 31 := by
  unfold daysInMonth
  by_cases h2 : month = 2
  · subst h2
    by_cases h : leapYear year = true
    · simp [daysInMonth, h]
    · simp [daysInMonth, h]
  · by_cases h30 : month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11
    · simp [h2, h30]
    · simp [h2, h30]

/-- Weekday prefix validation (`mail_weekday_number`): -1 on invalid. -/
def weekdayNumber (name : Str) : Int :=
  let l := lowerStr (trim name)
  if l = strLit "sun" then 0
  else if l = strLit "mon" then 1
  else if l = strLit "tue" then 2
  else if l = strLit "wed" then 3
  else if l = strLit "thu" then 4
  else if l = strLit "fri" then 5
  else if l = strLit "sat" then 6
  else -1

theorem weekdayNumber_examples :
    weekdayNumber (strLit "Mon") = 1 ∧
      weekdayNumber (strLit " sun ") = 0 ∧
      weekdayNumber (strLit "Sunday") = -1 ∧
      weekdayNumber [] = -1 := by decide

/-- `mail_scan_quoted`: backslash escapes, optional tab/visible ASCII, closing
    quote required; control bytes or EOF are errors. -/
def scanQuotedAux : Str → Str → Option Str
  | [], _ => none
  | 92 :: [], _ => none
  | 92 :: c :: rest, acc =>
      if c = 9 ∨ (32 ≤ c ∧ c ≤ 126) then scanQuotedAux rest (c :: acc) else none
  | 34 :: _, acc => some acc.reverse
  | c :: rest, acc =>
      if c = 9 ∨ (32 ≤ c ∧ c ≤ 126) then scanQuotedAux rest (c :: acc) else none

def scanQuoted (s : Str) : Option Str :=
  match s with
  | 34 :: rest => scanQuotedAux rest []
  | _ => none

theorem scanQuoted_examples :
    scanQuoted (strLit "\"abc\"") = some (strLit "abc") ∧
      scanQuoted (strLit "\"a\\\"b\"") = some (strLit "a\"b") ∧
      scanQuoted (strLit "\"a\\b\"") = some (strLit "ab") ∧
      scanQuoted (strLit "\"abc") = none ∧
      scanQuoted (strLit "abc\"") = none ∧
      scanQuoted (strLit "\"a\\") = none ∧
      scanQuoted (34 :: [1, 34]) = none := by decide

/-- `mail_local_needs_quote`: empty or any non-atext byte outside an internal
    dot-atom separator requires quoting. -/
def prevNotDot (full : Str) (i : Nat) : Bool :=
  match nth full (i - 1) with
  | some x => decide (x ≠ 46)
  | none => false

def nextNotDot (full : Str) (i : Nat) : Bool :=
  match nth full (i + 1) with
  | some y => decide (y ≠ 46)
  | none => false

def localNeedsQuoteAux (full : Str) : Nat → Str → Bool
  | _, [] => false
  | i, c :: cs =>
      if isAtext c = true then localNeedsQuoteAux full (i + 1) cs
      else if c = 46 && decide (0 < i ∧ i + 1 < full.length) &&
          prevNotDot full i && nextNotDot full i then
        localNeedsQuoteAux full (i + 1) cs
      else true

def localNeedsQuote (loc : Str) : Bool :=
  decide (loc = []) || localNeedsQuoteAux loc 0 loc

theorem localNeedsQuote_examples :
    localNeedsQuote (strLit "john.doe") = false ∧
      localNeedsQuote (strLit "a+b") = false ∧
      localNeedsQuote (strLit "a b") = true ∧
      localNeedsQuote (strLit ".a") = true ∧
      localNeedsQuote (strLit "a.") = true ∧
      localNeedsQuote (strLit "a..b") = true ∧
      localNeedsQuote [] = true ∧
      localNeedsQuote (strLit "a@b") = true := by decide

def escapeLocalQuoted : Str → Str
  | [] => []
  | c :: cs =>
      if c = 92 ∨ c = 34 then 92 :: c :: escapeLocalQuoted cs
      else c :: escapeLocalQuoted cs

def formatLocal (loc : Str) : Str :=
  if localNeedsQuote loc then 34 :: (escapeLocalQuoted loc ++ [34])
  else loc

theorem formatLocal_examples :
    formatLocal (strLit "john.doe") = strLit "john.doe" ∧
      formatLocal (strLit "a b") = strLit "\"a b\"" ∧
      formatLocal (strLit "a\"b") = strLit "\"a\\\"b\"" ∧
      formatLocal (strLit "a\\b") = strLit "\"a\\\\b\"" ∧
      formatLocal [] = strLit "\"\"" := by decide

/-- `mail_split_header_bytes`: locate blank line CRLFCRLF/LFLF/LFCRLF; if no
    separator, whole input is header and body is empty. Returns
    `(header_end, body_start)`. -/
def findLFAttr (data : Str) : Nat → Nat → Option Nat
  | _, 0 => none
  | offset, k + 1 =>
      match nth data offset with
      | none => none
      | some c => if c = 10 then some offset else findLFAttr data (offset + 1) k

def findLF (data : Str) (offset : Nat) : Option Nat :=
  findLFAttr data offset (data.length + 1)

def splitHeaderLoop (data : Str) : Nat → Nat → Nat × Nat
  | fuel, pos =>
      match fuel with
      | 0 => (data.length, data.length)
      | f + 1 =>
          if data.length ≤ pos then (data.length, data.length)
          else
            match findLF data pos with
            | none => (data.length, data.length)
            | some lf =>
                let contentEnd :=
                  if pos < lf ∧ nth data (lf - 1) = some 13 then lf - 1 else lf
                if contentEnd = pos then (pos, lf + 1)
                else splitHeaderLoop data f (lf + 1)

def splitHeaderBytes (data : Str) : Nat × Nat :=
  splitHeaderLoop data (data.length + 1) 0

theorem splitHeaderBytes_examples :
    splitHeaderBytes (strLit "A: b\r\n\r\nbody") = (6, 8) ∧
      splitHeaderBytes (strLit "A: b\n\nbody") = (5, 6) ∧
      splitHeaderBytes (strLit "\r\nbody") = (0, 2) ∧
      splitHeaderBytes (strLit "Subject: hi") = (11, 11) ∧
      splitHeaderBytes [] = (0, 0) := by decide

/-- Message header continuation: empty continuation keeps the old value;
    otherwise append with one SP (or substitute when old is empty). -/
def mergeContinuation (old cont : Str) : Str :=
  if cont = [] then old
  else if old = [] then cont
  else old ++ [32] ++ cont

theorem mergeContinuation_examples :
    mergeContinuation (strLit "3") (strLit "cont") = strLit "3 cont" ∧
      mergeContinuation [] (strLit "folded") = strLit "folded" ∧
      mergeContinuation (strLit "keep") [] = strLit "keep" := by decide

/-- Local dot-atom predicate agrees with quoting: an unquoted local has no
    separators needed and quoting/escaping preserves characters other than
    added DQUOTE/backslash escapes. -/
theorem formatLocal_plain (loc : Str) (h : localNeedsQuote loc = false) :
    formatLocal loc = loc := by
  unfold formatLocal
  simp [h]

-- ---- split/date parser loop contracts -------------------------------------

/-- With no top-level comma present, the address splitter keeps the whole input
    as one trimmed entry (quote/comment/angle tracking only guards commas). -/
theorem splitAux_no_comma (s : Str) (inQuote escaped : Bool) (angle paren : Nat)
    (cur : Str) (h : 44 ∉ s) :
    splitAux inQuote escaped angle paren cur [] s = [trim (cur ++ s)] := by
  induction s generalizing inQuote escaped angle paren cur with
  | nil =>
      unfold splitAux
      have hcond : (trim cur).length > 0 ∨ ([] : List Str) = [] := Or.inr rfl
      rw [if_pos hcond]
      simp [List.append_nil]
  | cons ch rest ih =>
      have hc : ch ≠ 44 := fun e => h (by simp [e])
      have hrest : 44 ∉ rest := fun hm => h (by simp [hm])
      have hcons : cur ++ ch :: rest = (cur ++ [ch]) ++ rest := by
        simp [List.append_assoc]
      unfold splitAux
      by_cases hesc : escaped = true
      · rw [if_pos hesc]
        rw [ih inQuote false angle paren (cur ++ [ch]) hrest]
        rw [← hcons]
      · rw [if_neg hesc]
        by_cases hiq : inQuote = true
        · rw [if_pos hiq]
          by_cases h92 : ch = 92
          · rw [if_pos h92]
            rw [ih true true angle paren (cur ++ [ch]) hrest]
            rw [← hcons]
          · rw [if_neg h92]
            by_cases h34 : ch = 34
            · rw [if_pos h34]
              rw [ih false false angle paren (cur ++ [ch]) hrest]
              rw [← hcons]
            · rw [if_neg h34]
              rw [ih true false angle paren (cur ++ [ch]) hrest]
              rw [← hcons]
        · rw [if_neg hiq]
          by_cases h34 : ch = 34
          · rw [if_pos h34]
            rw [ih true false angle paren (cur ++ [ch]) hrest]
            rw [← hcons]
          · rw [if_neg h34]
            by_cases h40 : ch = 40
            · rw [if_pos h40]
              rw [ih false false angle (paren + 1) (cur ++ [ch]) hrest]
              rw [← hcons]
            · rw [if_neg h40]
              by_cases h41 : ch = 41
              · rw [if_pos h41]
                rw [ih false false angle (if paren > 0 then paren - 1 else 0)
                  (cur ++ [ch]) hrest]
                rw [← hcons]
              · rw [if_neg h41]
                by_cases h60 : ch = 60
                · rw [if_pos h60]
                  rw [ih false false (angle + 1) paren (cur ++ [ch]) hrest]
                  rw [← hcons]
                · rw [if_neg h60]
                  by_cases h62 : ch = 62
                  · rw [if_pos h62]
                    rw [ih false false (if angle > 0 then angle - 1 else 0) paren
                      (cur ++ [ch]) hrest]
                    rw [← hcons]
                  · rw [if_neg h62]
                    have hnot44 : ¬ (ch = 44 ∧ angle = 0 ∧ paren = 0) := fun hh => hc hh.1
                    rw [if_neg hnot44]
                    rw [ih false false angle paren (cur ++ [ch]) hrest]
                    rw [← hcons]

theorem splitAddresses_no_comma (s : Str) (h : 44 ∉ s) :
    splitAddresses s = [trim s] := by
  unfold splitAddresses
  have hlen : 44 ∉ ([] : Str) := by simp
  have := splitAux_no_comma s false false 0 0 [] h
  simpa using this

theorem splitAddresses_no_comma_examples :
    splitAddresses (strLit "a@b") = [strLit "a@b"] ∧
      splitAddresses (strLit " John <j@x> ") = [strLit "John <j@x>"] ∧
      splitAddresses (strLit "\\\"x\\\"@y") = [strLit "\\\"x\\\"@y"] := by decide

/-- Strict decimal parse result stays within the source's 100000000 cap. -/
theorem parseDigitsStrict_bounds (text : Str) (n : Nat)
    (h : parseDigitsStrict text = some n) : n ≤ 100000000 := by
  unfold parseDigitsStrict at h
  by_cases hempty : text = []
  · rw [if_pos hempty] at h; cases h
  · rw [if_neg hempty] at h
    have goBound : ∀ (s : Str) (acc : Nat),
        parseDigitsStrict.go s acc = some n → acc ≤ 100000000 → n ≤ 100000000 := by
      intro s
      induction s with
      | nil =>
          intro acc hg ha
          rw [parseDigitsStrict.go.eq_1] at hg
          by_cases hle : acc ≤ 100000000
          · rw [if_pos hle] at hg; injection hg with hn; omega
          · rw [if_neg hle] at hg; cases hg
      | cons c cs ih =>
          intro acc hg ha
          rw [parseDigitsStrict.go.eq_2] at hg
          by_cases hd : 48 ≤ c ∧ c ≤ 57
          · rw [if_pos hd] at hg
            by_cases hv : acc * 10 + (c - 48) ≤ 100000000
            · rw [if_pos hv] at hg
              exact ih (acc * 10 + (c - 48)) hg hv
            · rw [if_neg hv] at hg; cases hg
          · rw [if_neg hd] at hg; cases hg
    exact goBound text 0 h (Nat.zero_le _)

theorem parseDigitsStrict_nonempty (text : Str) (n : Nat)
    (h : parseDigitsStrict text = some n) : text ≠ [] := by
  intro he
  rw [parseDigitsStrict, if_pos he] at h
  cases h

theorem parseDigitsStrict_rejects_nondigit_head (c : Nat) (cs : Str)
    (h : ¬ (48 ≤ c ∧ c ≤ 57)) : parseDigitsStrict (c :: cs) = none := by
  unfold parseDigitsStrict
  simp only [List.cons_ne_nil, ↓reduceIte]
  unfold parseDigitsStrict.go
  simp [h]

theorem expandYear_width_cases (year width : Nat) (v : Nat)
    (h : expandYear year width = some v) :
    width = 2 ∨ width = 3 ∨ width = 4 := by
  unfold expandYear at h
  by_cases h2 : width = 2
  · exact Or.inl h2
  · rw [if_neg h2] at h
    by_cases h3 : width = 3
    · exact Or.inr (Or.inl h3)
    · rw [if_neg h3] at h
      by_cases h4 : width = 4
      · exact Or.inr (Or.inr h4)
      · rw [if_neg h4] at h; cases h

theorem expandYear_two_digit_bounds (year : Nat) (h : year < 100) :
    expandYear year 2 = some (if year < 69 then year + 2000 else year + 1900) := by
  simp [expandYear]

theorem expandYear_three_digit (year : Nat) (h : year < 1000) :
    expandYear year 3 = some (year + 1900) := by
  simp [expandYear]

theorem expandYear_four_digit (year : Nat) :
    expandYear year 4 = some year := by
  simp [expandYear]

/-- Zone offsets always render as a six-character `±HH:MM` (or `+00:00`)
    string. -/
theorem zoneOffset_length_six (zone : Str) (out : Str)
    (h : zoneOffset zone = some out) : out.length = 6 := by
  unfold zoneOffset at h
  dsimp only at h
  by_cases hnamed : lowerStr zone = strLit "ut" ∨ lowerStr zone = strLit "utc" ∨
      lowerStr zone = strLit "gmt" ∨ lowerStr zone = strLit "z"
  · rw [if_pos hnamed] at h
    injection h with hout
    subst hout
    decide
  · rw [if_neg hnamed] at h
    by_cases hest : lowerStr zone = strLit "est"
    · rw [if_pos hest] at h; injection h with hout; subst hout; decide
    · rw [if_neg hest] at h
      by_cases hed : lowerStr zone = strLit "edt"
      · rw [if_pos hed] at h; injection h with hout; subst hout; decide
      · rw [if_neg hed] at h
        by_cases hcst : lowerStr zone = strLit "cst"
        · rw [if_pos hcst] at h; injection h with hout; subst hout; decide
        · rw [if_neg hcst] at h
          by_cases hcdt : lowerStr zone = strLit "cdt"
          · rw [if_pos hcdt] at h; injection h with hout; subst hout; decide
          · rw [if_neg hcdt] at h
            by_cases hmst : lowerStr zone = strLit "mst"
            · rw [if_pos hmst] at h; injection h with hout; subst hout; decide
            · rw [if_neg hmst] at h
              by_cases hmdt : lowerStr zone = strLit "mdt"
              · rw [if_pos hmdt] at h; injection h with hout; subst hout; decide
              · rw [if_neg hmdt] at h
                by_cases hpst : lowerStr zone = strLit "pst"
                · rw [if_pos hpst] at h; injection h with hout; subst hout; decide
                · rw [if_neg hpst] at h
                  by_cases hpdt : lowerStr zone = strLit "pdt"
                  · rw [if_pos hpdt] at h; injection h with hout; subst hout; decide
                  · rw [if_neg hpdt] at h
                    match zone with
                    | sign :: a :: b :: c :: d :: [] =>
                        dsimp only at h
                        by_cases hsign : sign = 43 ∨ sign = 45
                        · rw [if_pos hsign] at h
                          cases hh : twoDigitVal a b with
                          | none => rw [hh] at h; cases h
                          | some hh' =>
                              cases hm : twoDigitVal c d with
                              | none => simp [hh, hm] at h
                              | some mm =>
                                simp only [hh, hm] at h
                                by_cases hlim : hh' ≤ 23 ∧ mm ≤ 59
                                · rw [if_pos hlim] at h
                                  have hhb := twoDigitVal_bounds a b hh' hh
                                  have hmb := twoDigitVal_bounds c d mm hm
                                  injection h with hout
                                  subst hout
                                  simp only [List.length_cons, List.length_append]
                                  rw [twoDigitChars_length_two hh' (by omega), twoDigitChars_length_two mm (by omega)]
                                · rw [if_neg hlim] at h; cases h
                        · rw [if_neg hsign] at h
                          by_cases hlet : isLetter a = true ∧ isLetter b = true ∧
                              isLetter c = true ∧ isLetter d = true
                          · rw [if_pos hlet] at h
                            injection h with hout
                            subst hout
                            decide
                          · rw [if_neg hlet] at h; cases h
                    | [a, b, c] =>
                        dsimp only at h
                        by_cases hlet : isLetter a = true ∧ isLetter b = true ∧ isLetter c = true
                        · rw [if_pos hlet] at h
                          injection h with hout
                          subst hout
                          decide
                        · rw [if_neg hlet] at h; cases h
                    | [] => simp at h
                    | sign :: a :: b :: c :: d :: e :: rest =>
                        simp at h
                    | sign :: [] => simp at h
                    | sign :: [a] => simp at h
                    | sign :: [a, b, c] => simp at h

/-- Every successful `zoneOffset` result begins with `+` or `-`. -/
theorem zoneOffset_sign (zone : Str) (out : Str)
    (h : zoneOffset zone = some out) : out.head? = some 43 ∨ out.head? = some 45 := by
  unfold zoneOffset at h
  dsimp only at h
  by_cases hnamed : lowerStr zone = strLit "ut" ∨ lowerStr zone = strLit "utc" ∨
      lowerStr zone = strLit "gmt" ∨ lowerStr zone = strLit "z"
  · rw [if_pos hnamed] at h; injection h with hout; subst hout; left; rfl
  · rw [if_neg hnamed] at h
    by_cases hest : lowerStr zone = strLit "est"
    · rw [if_pos hest] at h; injection h with hout; subst hout; right; rfl
    · rw [if_neg hest] at h
      by_cases hed : lowerStr zone = strLit "edt"
      · rw [if_pos hed] at h; injection h with hout; subst hout; right; rfl
      · rw [if_neg hed] at h
        by_cases hcst : lowerStr zone = strLit "cst"
        · rw [if_pos hcst] at h; injection h with hout; subst hout; right; rfl
        · rw [if_neg hcst] at h
          by_cases hcdt : lowerStr zone = strLit "cdt"
          · rw [if_pos hcdt] at h; injection h with hout; subst hout; right; rfl
          · rw [if_neg hcdt] at h
            by_cases hmst : lowerStr zone = strLit "mst"
            · rw [if_pos hmst] at h; injection h with hout; subst hout; right; rfl
            · rw [if_neg hmst] at h
              by_cases hmdt : lowerStr zone = strLit "mdt"
              · rw [if_pos hmdt] at h; injection h with hout; subst hout; right; rfl
              · rw [if_neg hmdt] at h
                by_cases hpst : lowerStr zone = strLit "pst"
                · rw [if_pos hpst] at h; injection h with hout; subst hout; right; rfl
                · rw [if_neg hpst] at h
                  by_cases hpdt : lowerStr zone = strLit "pdt"
                  · rw [if_pos hpdt] at h; injection h with hout; subst hout; right; rfl
                  · rw [if_neg hpdt] at h
                    match zone with
                    | sign :: a :: b :: c :: d :: [] =>
                        dsimp only at h
                        by_cases hsign : sign = 43 ∨ sign = 45
                        · rw [if_pos hsign] at h
                          cases hh : twoDigitVal a b with
                          | none => rw [hh] at h; cases h
                          | some hh' =>
                              cases hm : twoDigitVal c d with
                              | none => simp [hh, hm] at h
                              | some mm =>
                                  simp only [hh, hm] at h
                                  by_cases hlim : hh' ≤ 23 ∧ mm ≤ 59
                                  · rw [if_pos hlim] at h
                                    injection h with hout; subst hout
                                    rcases hsign with hs | hs
                                    · rw [hs]; left; rfl
                                    · rw [hs]; right; rfl
                                  · rw [if_neg hlim] at h; cases h
                        · rw [if_neg hsign] at h
                          by_cases hlet : isLetter a = true ∧ isLetter b = true ∧
                              isLetter c = true ∧ isLetter d = true
                          · rw [if_pos hlet] at h
                            injection h with hout
                            subst hout; left; rfl
                          · rw [if_neg hlet] at h; cases h
                    | [a, b, c] =>
                        dsimp only at h
                        by_cases hlet : isLetter a = true ∧ isLetter b = true ∧ isLetter c = true
                        · rw [if_pos hlet] at h
                          injection h with hout
                          subst hout; left; rfl
                        · rw [if_neg hlet] at h; cases h
                    | [] => dsimp only at h; simp at h
                    | [a] => dsimp only at h; simp at h
                    | [a, b] => dsimp only at h; simp at h
                    | [a, b, c, d] => dsimp only at h; simp at h
                    | sign :: a :: b :: c :: d :: e :: rest => dsimp only at h; simp at h

theorem nth_none_of_ge (s : Str) (i : Nat) (h : s.length ≤ i) : nth s i = none := by
  induction s generalizing i with
  | nil => rfl
  | cons c cs ih =>
      cases i with
      | zero => simp at h
      | succ k =>
          simp only [nth]
          apply ih
          simp at h ⊢
          omega

theorem splitHeaderLoop_bounds (data : Str) (fuel pos : Nat) :
    (splitHeaderLoop data fuel pos).1 ≤ (splitHeaderLoop data fuel pos).2 ∧
      (splitHeaderLoop data fuel pos).2 ≤ data.length := by
  induction fuel generalizing pos with
  | zero => simp [splitHeaderLoop]
  | succ f ih =>
      unfold splitHeaderLoop
      dsimp only
      by_cases hpos : data.length ≤ pos
      · rw [if_pos hpos]
        simp
      · rw [if_neg hpos]
        cases hlf : findLF data pos with
        | none => simp
        | some lf =>
            simp only [hlf]
            by_cases hempty : (if pos < lf ∧ nth data (lf - 1) = some 13 then lf - 1 else lf) = pos
            · rw [if_pos hempty]
              have hlfle : lf < data.length := by
                have hlf' : findLFAttr data pos (data.length + 1) = some lf := hlf
                unfold findLFAttr at hlf' 
                -- findLF success implies lf < data.length
                have aux : ∀ k off, findLFAttr data off k = some lf → lf < data.length := by
                  intro k
                  induction k with
                  | zero => intro off h; simp [findLFAttr] at h
                  | succ k ih =>
                      intro off h
                      unfold findLFAttr at h
                      match hn : nth data off with
                      | none => rw [hn] at h; cases h
                      | some c =>
                          simp only [hn] at h
                          by_cases hc : c = 10
                          · rw [if_pos hc] at h
                            injection h with h
                            subst h
                            by_cases hl : off < data.length
                            · exact hl
                            · have hnone : nth data off = none :=
                                nth_none_of_ge data off (by omega)
                              rw [hnone] at hn; cases hn
                          · rw [if_neg hc] at h
                            exact ih (off + 1) h
                exact aux (data.length + 1) pos hlf'
              dsimp only
              constructor
              · by_cases hc : pos < lf ∧ nth data (lf - 1) = some 13
                · rw [if_pos hc] at hempty; omega
                · rw [if_neg hc] at hempty; omega
              · omega
            · rw [if_neg hempty]
              exact ih (lf + 1)

end Mail

-- ===========================================================================
-- 5. URL escaping/parsing/resolution (`stdlib/platform/net/neturl.x`)
-- ===========================================================================

namespace NetUrl

def isHexDigit (c : Nat) : Bool :=
  (decide (48 ≤ c) && decide (c ≤ 57)) ||
  (decide (65 ≤ c) && decide (c ≤ 70)) ||
  (decide (97 ≤ c) && decide (c ≤ 102))

def validateEscapesAux : Str → Bool
  | [] => true
  | c :: cs =>
      if c = 37 then
        match cs with
        | d :: e :: rest =>
            if isHexDigit d && isHexDigit e then validateEscapesAux rest else false
        | _ => false
      else if c < 32 ∨ c = 127 then false
      else validateEscapesAux cs

def escapesOK (s : Str) : Bool := validateEscapesAux s

theorem escapesOK_nil : escapesOK [] = true := rfl

theorem escapesOK_pair (a b : Nat) (rest : Str)
    (ha : isHexDigit a = true) (hb : isHexDigit b = true)
    (hr : escapesOK rest = true) :
    escapesOK (37 :: a :: b :: rest) = true := by
  have hr' : validateEscapesAux rest = true := by simpa [escapesOK] using hr
  unfold escapesOK validateEscapesAux
  simp [ha, hb, hr']

theorem escapesOK_rejects_control (c : Nat) (cs : Str) (h : c < 32) :
    escapesOK (c :: cs) = false := by
  have hc : c ≠ 37 := by omega
  unfold escapesOK validateEscapesAux
  simp [hc, h]

theorem escapesOK_rejects_del (cs : Str) :
    escapesOK (127 :: cs) = false := by
  have hc : (127 : Nat) ≠ 37 := by decide
  unfold escapesOK validateEscapesAux
  simp [hc]

theorem escapesOK_plain (s : Str)
    (h : ∀ c ∈ s, 32 ≤ c ∧ c ≠ 127 ∧ c ≠ 37) : escapesOK s = true := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      have hcs : ∀ x ∈ cs, 32 ≤ x ∧ x ≠ 127 ∧ x ≠ 37 :=
        fun x hx => h x (by simp [hx])
      have hc37 : c ≠ 37 := hc.2.2
      have hor : ¬ (c < 32 ∨ c = 127) := by omega
      have hrec : validateEscapesAux cs = true := by
        simpa [escapesOK] using ih hcs
      unfold escapesOK validateEscapesAux
      simp [hc37, hor, hrec]

theorem escapesOK_examples :
    escapesOK (strLit "%20a%2Fb") = true ∧
    escapesOK (strLit "abcXYZ09-_.~") = true ∧
    escapesOK (strLit "") = true ∧
    escapesOK (strLit "%") = false ∧
    escapesOK (strLit "%2") = false ∧
    escapesOK (strLit "%zz") = false ∧
    escapesOK (strLit "a%2") = false ∧
    escapesOK [0, 37, 50, 48] = false ∧
    escapesOK [127] = false := by decide

-- ---- allowed character classes (lines 131-155) ----------------------------

def pathCharAllowed (c : Nat) : Bool :=
  let alnum := (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122)
  decide (alnum ∨ c = 36 ∨ c = 38 ∨ c = 43 ∨ c = 44 ∨ c = 45 ∨ c = 46 ∨
    c = 47 ∨ c = 58 ∨ c = 59 ∨ c = 61 ∨ c = 64 ∨ c = 95 ∨ c = 126)

/-- Fragment set: path set plus `! ( ) * ?` (Go `shouldEscape` fragment). -/
def fragmentCharAllowed (c : Nat) : Bool :=
  pathCharAllowed c || c == 33 || c == 40 || c == 41 || c == 42 || c == 63

/-- Userinfo set: `$ & + , - . ; = 0-9 A-Z _ a-z ~` (Go userinfo). -/
def userinfoCharAllowed (c : Nat) : Bool :=
  let alnum := (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122)
  decide (alnum ∨ c = 36 ∨ c = 38 ∨ c = 43 ∨ c = 44 ∨ c = 45 ∨ c = 46 ∨
    c = 59 ∨ c = 61 ∨ c = 95 ∨ c = 126)

/-- Host canonical-escape set (Go `shouldEscape` host). -/
def hostCharAllowed (c : Nat) : Bool :=
  let alnum := (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122)
  decide (alnum ∨ c = 33 ∨ c = 34 ∨ c = 36 ∨ c = 38 ∨ c = 39 ∨ c = 40 ∨
    c = 41 ∨ c = 42 ∨ c = 43 ∨ c = 44 ∨ c = 45 ∨ c = 46 ∨ c = 58 ∨
    c = 59 ∨ c = 60 ∨ c = 61 ∨ c = 62 ∨ c = 91 ∨ c = 93 ∨ c = 95 ∨ c = 126)

def hostCodeAllowed (b : Nat) : Bool :=
  decide (0 ≤ b ∧ b ≤ 127) && hostCharAllowed b

theorem fragmentCharAllowed_iff (c : Nat) :
    fragmentCharAllowed c = true ↔
      pathCharAllowed c = true ∨ c = 33 ∨ c = 40 ∨ c = 41 ∨ c = 42 ∨ c = 63 := by
  unfold fragmentCharAllowed
  simp only [Bool.or_eq_true, beq_iff_eq, or_assoc]

theorem charAllowed_examples :
    pathCharAllowed 47 = true ∧ pathCharAllowed 58 = true ∧
    pathCharAllowed 64 = true ∧ pathCharAllowed 45 = true ∧
    pathCharAllowed 36 = true ∧ pathCharAllowed 43 = true ∧
    pathCharAllowed 33 = false ∧ pathCharAllowed 39 = false ∧
    pathCharAllowed 40 = false ∧ pathCharAllowed 42 = false ∧
    pathCharAllowed 32 = false ∧ pathCharAllowed 63 = false ∧
    pathCharAllowed 92 = false ∧ pathCharAllowed 37 = false ∧
    fragmentCharAllowed 33 = true ∧ fragmentCharAllowed 40 = true ∧
    fragmentCharAllowed 63 = true ∧ fragmentCharAllowed 39 = false ∧
    userinfoCharAllowed 45 = true ∧ userinfoCharAllowed 58 = false ∧
    userinfoCharAllowed 64 = false ∧ userinfoCharAllowed 47 = false ∧
    userinfoCharAllowed 44 = true ∧ hostCharAllowed 91 = true ∧
    hostCharAllowed 33 = true ∧ hostCharAllowed 32 = false ∧
    hostCharAllowed 37 = false ∧ hostCharAllowed 47 = false := by decide

theorem userinfoCharAllowed_imp_path (c : Nat)
    (h : userinfoCharAllowed c = true) : pathCharAllowed c = true := by
  unfold userinfoCharAllowed pathCharAllowed at *
  simp only [decide_eq_true_eq] at h ⊢
  omega

-- ---- `neturl_escape_with_mode` (lines 157-200) ----------------------------

def hexDigitChar (v : Nat) : Nat :=
  if v < 10 then 48 + v else 65 + (v - 10)

def percentEncodeByte (b : Nat) : Str :=
  [37, hexDigitChar ((b / 16) % 16), hexDigitChar (b % 16)]

inductive EscapeMode
  | path
  | fragment
  | userinfo

def modeAllows : EscapeMode → Nat → Bool
  | .path, c => pathCharAllowed c
  | .fragment, c => fragmentCharAllowed c
  | .userinfo, c => userinfoCharAllowed c

def escapeAux (mode : EscapeMode) : Str → Str
  | [] => []
  | c :: [] =>
      if c = 37 then percentEncodeByte c
      else if modeAllows mode c = true ∧ 33 ≤ c ∧ c < 127 then [c]
      else percentEncodeByte c
  | c :: a :: [] =>
      if c = 37 then percentEncodeByte c ++ escapeAux mode [a]
      else if modeAllows mode c = true ∧ 33 ≤ c ∧ c < 127 then
        c :: escapeAux mode [a]
      else percentEncodeByte c ++ escapeAux mode [a]
  | c :: a :: b :: rest =>
      if c = 37 then
        if isHexDigit a = true ∧ isHexDigit b = true then
          37 :: a :: b :: escapeAux mode rest
        else percentEncodeByte c ++ escapeAux mode (a :: b :: rest)
      else if modeAllows mode c = true ∧ 33 ≤ c ∧ c < 127 then
        c :: escapeAux mode (a :: b :: rest)
      else percentEncodeByte c ++ escapeAux mode (a :: b :: rest)

def escapePath (s : Str) : Str := escapeAux .path s
def escapeFragment (s : Str) : Str := escapeAux .fragment s
def escapeUserinfo (s : Str) : Str := escapeAux .userinfo s

theorem percentEncodeByte_length (b : Nat) :
    (percentEncodeByte b).length = 3 := rfl

theorem modeAllows_percent (mode : EscapeMode) : modeAllows mode 37 = false := by
  cases mode <;> decide

theorem escapeAux_valid_escape (mode : EscapeMode) (a b : Nat) (rest : Str)
    (ha : isHexDigit a = true) (hb : isHexDigit b = true) :
    escapeAux mode (37 :: a :: b :: rest) =
      37 :: a :: b :: escapeAux mode rest := by
  cases rest with
  | nil => simp [escapeAux, ha, hb]
  | cons r rs =>
      cases rs with
      | nil => simp [escapeAux, ha, hb]
      | cons s ss =>
          cases ss with
          | nil => simp [escapeAux, ha, hb]
          | cons t ts => simp [escapeAux, ha, hb]

theorem escapeAux_allowed_keeps (mode : EscapeMode) (c : Nat) (cs : Str)
    (hnot : c ≠ 37) (hallowed : modeAllows mode c = true)
    (hcode : 33 ≤ c ∧ c < 127) :
    escapeAux mode (c :: cs) = c :: escapeAux mode cs := by
  cases cs with
  | nil =>
      simp [escapeAux, hnot, hallowed, hcode.1, hcode.2]
  | cons d ds =>
      cases ds with
      | nil =>
          simp [escapeAux, hnot, hallowed, hcode.1, hcode.2]
      | cons e es =>
          simp [escapeAux, hnot, hallowed, hcode.1, hcode.2]

theorem escapeAux_identity_of_safe (mode : EscapeMode) (s : Str)
    (h : ∀ c ∈ s, 33 ≤ c ∧ c < 127 ∧ modeAllows mode c = true) :
    escapeAux mode s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      have hcs : ∀ x ∈ cs, 33 ≤ x ∧ x < 127 ∧ modeAllows mode x = true :=
        fun x hx => h x (by simp [hx])
      have hnot : c ≠ 37 := by
        intro heq
        subst heq
        have hf := modeAllows_percent mode
        rw [hf] at hc
        cases hc.2.2
      rw [escapeAux_allowed_keeps mode c cs hnot hc.2.2 ⟨hc.1, hc.2.1⟩]
      rw [ih hcs]

theorem escapeAux_examples :
    escapePath (strLit "a b") = strLit "a%20b" ∧
    escapePath (strLit "a%2Fb") = strLit "a%2Fb" ∧
    escapePath (strLit "a%zz") = strLit "a%25zz" ∧
    escapePath (strLit "a:b@c") = strLit "a:b@c" ∧
    escapeUserinfo (strLit "a:b@c") = strLit "a%3Ab%40c" ∧
    escapePath (strLit "a?b") = strLit "a%3Fb" ∧
    escapeFragment (strLit "a?b") = strLit "a?b" ∧
    escapePath (strLit "[x]") = strLit "%5Bx%5D" ∧
    escapePath (escapePath (strLit "a b?c%d")) = escapePath (strLit "a b?c%d") := by
  decide

-- ---- port and host:port parsing (lines 436-539) ---------------------------

def parsePortAux : Nat → Str → Option Nat
  | acc, [] => some acc
  | acc, c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then
        let v := acc * 10 + (c - 48)
        if v ≤ 65535 then parsePortAux v cs else none
      else none

def parsePortText (s : Str) : Option Nat :=
  if s = [] then some 0 else parsePortAux 0 s

theorem parsePortText_nil : parsePortText [] = some 0 := by simp [parsePortText]

theorem parsePortAux_bounds (s : Str) (acc v : Nat)
    (hacc : acc ≤ 65535) (h : parsePortAux acc s = some v) : v ≤ 65535 := by
  induction s generalizing acc with
  | nil =>
      unfold parsePortAux at h
      injection h with hv
      subst hv
      exact hacc
  | cons c cs ih =>
      unfold parsePortAux at h
      by_cases hd : 48 ≤ c ∧ c ≤ 57
      · rw [if_pos hd] at h
        by_cases hb : acc * 10 + (c - 48) ≤ 65535
        · rw [if_pos hb] at h
          exact ih _ hb h
        · rw [if_neg hb] at h
          cases h
      · rw [if_neg hd] at h
        cases h

theorem parsePortText_bounds (s : Str) (v : Nat)
    (h : parsePortText s = some v) : v ≤ 65535 := by
  unfold parsePortText at h
  by_cases he : s = []
  · rw [if_pos he] at h
    injection h with hv
    subst hv
    decide
  · rw [if_neg he] at h
    exact parsePortAux_bounds s 0 v (by decide) h

theorem parsePortText_rejects_non_digit (c : Nat) (cs : Str)
    (h : ¬ (48 ≤ c ∧ c ≤ 57)) : parsePortText (c :: cs) = none := by
  unfold parsePortText parsePortAux
  simp [h]

theorem parsePortText_examples :
    parsePortText (strLit "") = some 0 ∧
    parsePortText (strLit "80") = some 80 ∧
    parsePortText (strLit "00080") = some 80 ∧
    parsePortText (strLit "65535") = some 65535 ∧
    parsePortText (strLit "65536") = none ∧
    parsePortText (strLit "999999") = none ∧
    parsePortText (strLit "8a") = none ∧
    parsePortText (strLit " 80") = none := by decide

def findChar (target : Nat) : Str → Option Nat
  | [] => none
  | c :: cs =>
      if c = target then some 0
      else
        match findChar target cs with
        | some i => some (i + 1)
        | none => none

def splitLastColon : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      match splitLastColon cs with
      | some (a, b) => some (c :: a, b)
      | none => if c = 58 then some ([], cs) else none

theorem splitLastColon_none_of_no_colon (s : Str) (h : 58 ∉ s) :
    splitLastColon s = none := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 58 := fun e => h (by simp [e])
      have hcs : 58 ∉ cs := fun hm => h (by simp [hm])
      simp [splitLastColon, ih hcs, hc]

def parseHostPort (hp : Str) : Option (Str × Nat) :=
  match hp with
  | [] => some ([], 0)
  | first :: rest =>
      if first = 91 then
        match findChar 93 rest with
        | none => none
        | some i =>
            let host := rest.take i
            let afterClose := rest.drop (i + 1)
            match afterClose with
            | [] => some (host, 0)
            | c :: cs =>
                if c = 58 then
                  match parsePortText cs with
                  | some p => some (host, p)
                  | none => none
                else none
      else
        match splitLastColon hp with
        | some (host, portText) =>
            match parsePortText portText with
            | some p => some (host, p)
            | none => none
        | none => some (hp, 0)

theorem parseHostPort_no_colon (first : Nat) (rest : Str)
    (hfirst : first ≠ 91) (hcolon : 58 ∉ first :: rest) :
    parseHostPort (first :: rest) = some (first :: rest, 0) := by
  unfold parseHostPort
  dsimp only
  rw [if_neg hfirst]
  have hnone := splitLastColon_none_of_no_colon (first :: rest) hcolon
  simp [hnone]

theorem parseHostPort_bounds (hp : Str) (host : Str) (port : Nat)
    (h : parseHostPort hp = some (host, port)) : port ≤ 65535 := by
  unfold parseHostPort at h
  cases hp with
  | nil =>
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, hport⟩
      omega
  | cons first rest =>
      dsimp only at h
      by_cases hbr : first = 91
      · rw [if_pos hbr] at h
        cases hf : findChar 93 rest with
        | none =>
            rw [hf] at h
            cases h
        | some i =>
            simp only [hf] at h
            cases hdrop : rest.drop (i + 1) with
            | nil =>
                simp only [hdrop, Option.some.injEq, Prod.mk.injEq] at h
                rcases h with ⟨_, hport⟩
                omega
            | cons c cs =>
                simp only [hdrop] at h
                by_cases hc : c = 58
                · rw [if_pos hc] at h
                  cases hpp : parsePortText cs with
                  | none =>
                      rw [hpp] at h
                      cases h
                  | some p =>
                      simp only [hpp, Option.some.injEq, Prod.mk.injEq] at h
                      rcases h with ⟨_, hport⟩
                      have hb := parsePortText_bounds cs p hpp
                      omega
                · rw [if_neg hc] at h
                  cases h
      · rw [if_neg hbr] at h
        cases hsc : splitLastColon (first :: rest) with
        | none =>
            simp only [hsc, Option.some.injEq, Prod.mk.injEq] at h
            rcases h with ⟨_, hport⟩
            omega
        | some ps =>
            rcases ps with ⟨h0, pt⟩
            simp only [hsc] at h
            cases hpp : parsePortText pt with
            | none =>
                rw [hpp] at h
                cases h
            | some p =>
                simp only [hpp, Option.some.injEq, Prod.mk.injEq] at h
                rcases h with ⟨_, hport⟩
                have hb := parsePortText_bounds pt p hpp
                omega

theorem parseHostPort_examples :
    parseHostPort (strLit "") = some (strLit "", 0) ∧
    parseHostPort (strLit "example.com:80") = some (strLit "example.com", 80) ∧
    parseHostPort (strLit "example.com") = some (strLit "example.com", 0) ∧
    parseHostPort (strLit "a:b:80") = some (strLit "a:b", 80) ∧
    parseHostPort (strLit "host:") = some (strLit "host", 0) ∧
    parseHostPort (strLit "[::1]:8080") = some (strLit "::1", 8080) ∧
    parseHostPort (strLit "[::1]") = some (strLit "::1", 0) ∧
    parseHostPort (strLit "[::1]:99999") = none ∧
    parseHostPort (strLit "[::1]x") = none ∧
    parseHostPort (strLit "[::1") = none ∧
    parseHostPort (strLit "host:abc") = none := by decide

-- ---- scheme prefix detection (lines 541-557) ------------------------------

def isAlphaChar (c : Nat) : Bool :=
  (decide (65 ≤ c) && decide (c ≤ 90)) ||
  (decide (97 ≤ c) && decide (c ≤ 122))

def isSchemeChar (c : Nat) : Bool :=
  isAlphaChar c || (decide (48 ≤ c) && decide (c ≤ 57)) ||
  c == 43 || c == 45 || c == 46

def schemeRestAux : Str → Nat → Option Nat
  | [], _ => none
  | c :: cs, i =>
      if c = 58 then some i
      else if isSchemeChar c = true then schemeRestAux cs (i + 1)
      else none

def hasSchemePrefix : Str → Option Nat
  | [] => none
  | c :: cs =>
      if isAlphaChar c = true then schemeRestAux cs 1 else none

theorem schemeRestAux_none_of_no_colon (rest : Str) (i : Nat) (h : 58 ∉ rest) :
    schemeRestAux rest i = none := by
  induction rest generalizing i with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 58 := fun e => h (by simp [e])
      have hcs : 58 ∉ cs := fun hm => h (by simp [hm])
      unfold schemeRestAux
      cases hb : isSchemeChar c <;> simp [hc, hb, ih _ hcs]

theorem hasSchemePrefix_none_of_no_colon (s : Str) (h : 58 ∉ s) :
    hasSchemePrefix s = none := by
  cases s with
  | nil => rfl
  | cons c cs =>
      have hcs : 58 ∉ cs := fun hm => h (by simp [hm])
      unfold hasSchemePrefix
      cases hb : isAlphaChar c <;> simp [hb, schemeRestAux_none_of_no_colon cs 1 hcs]

theorem schemeRestAux_bounds (rest : Str) (i j : Nat)
    (h : schemeRestAux rest i = some j) : i ≤ j ∧ j < i + rest.length := by
  induction rest generalizing i with
  | nil => simp [schemeRestAux] at h
  | cons c cs ih =>
      unfold schemeRestAux at h
      by_cases hc : c = 58
      · rw [if_pos hc] at h
        injection h with hj
        subst hj
        simp only [List.length_cons]
        omega
      · rw [if_neg hc] at h
        by_cases hs : isSchemeChar c = true
        · rw [if_pos hs] at h
          have hrec := ih (i + 1) h
          simp only [List.length_cons]
          omega
        · rw [if_neg hs] at h
          cases h

theorem hasSchemePrefix_bounds (s : Str) (i : Nat)
    (h : hasSchemePrefix s = some i) : 0 < i ∧ i < s.length := by
  cases s with
  | nil => simp [hasSchemePrefix] at h
  | cons c cs =>
      unfold hasSchemePrefix at h
      dsimp only at h
      by_cases ha : isAlphaChar c = true
      · rw [if_pos ha] at h
        have hb := schemeRestAux_bounds cs 1 i h
        simp only [List.length_cons]
        omega
      · rw [if_neg ha] at h
        cases h

theorem hasSchemePrefix_examples :
    hasSchemePrefix (strLit "http://x") = some 4 ∧
    hasSchemePrefix (strLit "HTTP://x") = some 4 ∧
    hasSchemePrefix (strLit "a:b") = some 1 ∧
    hasSchemePrefix (strLit "a+b-c.d:x") = some 7 ∧
    hasSchemePrefix (strLit "") = none ∧
    hasSchemePrefix (strLit "1abc:x") = none ∧
    hasSchemePrefix (strLit "abc") = none ∧
    hasSchemePrefix (strLit "ab@c:d") = none := by decide

-- ---- dot-segment removal (lines 695-737) ----------------------------------

def slashIndexAux : Str → Nat → Nat
  | [], offset => offset
  | c :: cs, offset =>
      if c = 47 then offset else slashIndexAux cs (offset + 1)

def concatSegs : List Str → Str
  | [] => []
  | s :: ss => s ++ concatSegs ss

theorem concatSegs_append (a b : List Str) :
    concatSegs (a ++ b) = concatSegs a ++ concatSegs b := by
  induction a with
  | nil => simp [concatSegs]
  | cons x xs ih => simp [concatSegs, ih, List.append_assoc]

theorem slashIndexAux_bounds (s : Str) (offset : Nat) :
    slashIndexAux s offset ≤ offset + s.length := by
  induction s generalizing offset with
  | nil => simp [slashIndexAux]
  | cons c cs ih =>
      unfold slashIndexAux
      by_cases hc : c = 47
      · rw [if_pos hc]
        simp only [List.length_cons]
        omega
      · rw [if_neg hc]
        have := ih (offset + 1)
        simp only [List.length_cons]
        omega

def dropLastSeg : List Str → List Str
  | [] => []
  | [_] => []
  | x :: xs => x :: dropLastSeg xs

def removeDotSegmentsFuel (input : Str) (out : List Str) : Nat → Str
  | 0 => concatSegs out
  | fuel + 1 =>
      if input = [] then concatSegs out
      else if isPrefix (strLit "../") input then
        removeDotSegmentsFuel (input.drop 3) out fuel
      else if isPrefix (strLit "./") input then
        removeDotSegmentsFuel (input.drop 2) out fuel
      else if isPrefix (strLit "/./") input then
        removeDotSegmentsFuel (47 :: input.drop 3) out fuel
      else if input = strLit "/." then
        removeDotSegmentsFuel (strLit "/") out fuel
      else if isPrefix (strLit "/../") input then
        let out' := if out = [] then out else dropLastSeg out
        removeDotSegmentsFuel (47 :: input.drop 4) out' fuel
      else if input = strLit "/.." then
        let out' := if out = [] then out else dropLastSeg out
        removeDotSegmentsFuel (strLit "/") out' fuel
      else if input = strLit "." ∨ input = strLit ".." then
        removeDotSegmentsFuel [] out fuel
      else
        let start := if input.head? = some 47 then 1 else 0
        let endIdx := start + slashIndexAux (input.drop start) 0
        let seg := input.take endIdx
        let rest := input.drop endIdx
        removeDotSegmentsFuel rest (out ++ [seg]) fuel

def removeDotSegments (path : Str) : Str :=
  removeDotSegmentsFuel path [] (path.length + 1)

theorem removeDotSegments_examples :
    removeDotSegments (strLit "") = strLit "" ∧
    removeDotSegments (strLit "/") = strLit "/" ∧
    removeDotSegments (strLit "/a/b/c/./../../g") = strLit "/a/g" ∧
    removeDotSegments (strLit "mid/content=5/../6") = strLit "mid/6" ∧
    removeDotSegments (strLit "/./") = strLit "/" ∧
    removeDotSegments (strLit "/../") = strLit "/" ∧
    removeDotSegments (strLit "/a/..") = strLit "/" ∧
    removeDotSegments (strLit "a/b/../../c") = strLit "/c" ∧
    removeDotSegments (strLit ".") = strLit "" ∧
    removeDotSegments (strLit "..") = strLit "" ∧
    removeDotSegments (strLit "/a//b") = strLit "/a//b" ∧
    removeDotSegments (removeDotSegments (strLit "/a/b/../c")) =
      removeDotSegments (strLit "/a/b/../c") := by decide

-- ---- path merging and reference resolution (lines 739-829) ----------------

def mergePath (base ref : Str) : Str :=
  if base = [] then 47 :: ref
  else
    match Cookiejar.splitLastSlash base with
    | some (pre, _) => pre ++ [47] ++ ref
    | none => ref

theorem mergePath_empty (ref : Str) : mergePath [] ref = 47 :: ref := by
  simp [mergePath]

theorem mergePath_no_slash (base ref : Str) (hne : base ≠ [])
    (hslash : 47 ∉ base) : mergePath base ref = ref := by
  unfold mergePath
  rw [if_neg hne]
  cases hs : Cookiejar.splitLastSlash base with
  | none => rfl
  | some p =>
      have hspec := Cookiejar.splitLastSlash_spec hs
      have hmem : 47 ∈ base := by
        rw [hspec.1]
        simp [chSlash]
      exact absurd hmem hslash

theorem mergePath_some (base pre suf ref : Str)
    (hs : Cookiejar.splitLastSlash base = some (pre, suf)) :
    mergePath base ref = pre ++ [47] ++ ref := by
  unfold mergePath
  have hne : base ≠ [] := by
    have hspec := Cookiejar.splitLastSlash_spec hs
    have hmem : 47 ∈ base := by rw [hspec.1]; simp [chSlash]
    intro he; rw [he] at hmem; cases hmem
  rw [if_neg hne]
  rw [hs]

theorem mergePath_examples :
    mergePath (strLit "") (strLit "a") = strLit "/a" ∧
    mergePath (strLit "a/b/c") (strLit "d") = strLit "a/b/d" ∧
    mergePath (strLit "a/b/") (strLit "d") = strLit "a/b/d" ∧
    mergePath (strLit "a") (strLit "b") = strLit "b" ∧
    mergePath (strLit "/a/b") (strLit "../c") = strLit "/a/../c" ∧
    mergePath (strLit "a/b") (strLit "/c") = strLit "a//c" := by decide

structure NUrl where
  scheme : Str
  opaquePart : Str
  user : Option Str
  host : Str
  port : Nat
  path : Str
  rawPath : Str
  omitHost : Bool
  forceQuery : Bool
  query : Str
  fragment : Str
  rawFragment : Str

def zeroUrl : NUrl :=
  { scheme := [], opaquePart := [], user := none, host := [], port := 0, path := [],
    rawPath := [], omitHost := false, forceQuery := false, query := [],
    fragment := [], rawFragment := [] }

def refHasAuthority (r : NUrl) : Prop :=
  r.host ≠ [] ∨ r.port > 0 ∨ r.user.isSome = true

instance refHasAuthorityDecidable (r : NUrl) : Decidable (refHasAuthority r) := by
  unfold refHasAuthority
  infer_instance

theorem refHasAuthority_examples :
    refHasAuthority { zeroUrl with host := [104] } ∧
    refHasAuthority { zeroUrl with port := 80 } ∧
    refHasAuthority { zeroUrl with user := some [] } ∧
    ¬ refHasAuthority zeroUrl := by
  simp [refHasAuthority, zeroUrl]

def processPath (r : NUrl) : Str :=
  if r.rawPath ≠ [] then removeDotSegments r.path else r.path

def resolveReference (base ref : NUrl) : NUrl :=
  if ref.scheme ≠ [] then
    { ref with path := processPath ref }
  else if refHasAuthority ref then
    { ref with scheme := base.scheme, opaquePart := base.opaquePart,
               path := processPath ref }
  else
    let target := { ref with scheme := base.scheme, opaquePart := base.opaquePart,
                             user := base.user, host := base.host,
                             port := base.port, omitHost := base.omitHost }
    if ref.path = [] then
      { target with
          path := base.path, rawPath := base.rawPath,
          query := (if ref.query ≠ [] ∨ ref.forceQuery then ref.query else base.query),
          forceQuery := (if ref.query ≠ [] ∨ ref.forceQuery then ref.forceQuery else base.forceQuery) }
    else if ref.path.head? = some 47 then
      { target with path := removeDotSegments ref.path, rawPath := [],
                      query := ref.query, forceQuery := ref.forceQuery }
    else
      { target with
          path := removeDotSegments (mergePath base.path ref.path), rawPath := [],
          query := ref.query, forceQuery := ref.forceQuery }

theorem resolve_absolute_scheme (base ref : NUrl) (h : ref.scheme ≠ []) :
    resolveReference base ref = { ref with path := processPath ref } := by
  unfold resolveReference
  rw [if_pos h]

theorem resolve_absolute_empty_raw (base ref : NUrl) (hs : ref.scheme ≠ [])
    (hr : ref.rawPath = []) : resolveReference base ref = ref := by
  rw [resolve_absolute_scheme base ref hs]
  have hp : processPath ref = ref.path := by
    unfold processPath
    rw [if_neg (by simp [hr])]
  rw [hp]

theorem resolve_absolute_raw_path (base ref : NUrl) (hs : ref.scheme ≠ [])
    (hr : ref.rawPath ≠ []) :
    (resolveReference base ref).path = removeDotSegments ref.path := by
  rw [resolve_absolute_scheme base ref hs]
  unfold processPath
  rw [if_pos hr]

theorem resolve_fragment_ref (base ref : NUrl) :
    (resolveReference base ref).fragment = ref.fragment ∧
    (resolveReference base ref).rawFragment = ref.rawFragment := by
  unfold resolveReference
  repeat (first | split | simp [processPath])

theorem resolve_no_scheme_sets_base_scheme (base ref : NUrl)
    (h : ref.scheme = []) : (resolveReference base ref).scheme = base.scheme := by
  unfold resolveReference
  rw [if_neg (by simp [h])]
  repeat (first | split | simp [processPath])

theorem resolve_authority_branch (base ref : NUrl) (hs : ref.scheme = [])
    (ha : refHasAuthority ref) :
    (resolveReference base ref).scheme = base.scheme ∧
    (resolveReference base ref).host = ref.host ∧
    (resolveReference base ref).port = ref.port ∧
    (resolveReference base ref).user = ref.user ∧
    (resolveReference base ref).rawPath = ref.rawPath ∧
    (resolveReference base ref).query = ref.query ∧
    (resolveReference base ref).forceQuery = ref.forceQuery ∧
    (resolveReference base ref).path = processPath ref := by
  unfold resolveReference
  rw [if_neg (by simp [hs]), if_pos ha]
  simp [processPath]

theorem resolve_no_authority_base_net (base ref : NUrl) (hs : ref.scheme = [])
    (ha : ¬ refHasAuthority ref) :
    (resolveReference base ref).scheme = base.scheme ∧
    (resolveReference base ref).opaquePart = base.opaquePart ∧
    (resolveReference base ref).host = base.host ∧
    (resolveReference base ref).port = base.port ∧
    (resolveReference base ref).user = base.user ∧
    (resolveReference base ref).omitHost = base.omitHost := by
  unfold resolveReference
  rw [if_neg (by simp [hs]), if_neg ha]
  repeat (first | split | simp [processPath])

theorem resolve_empty_path (base ref : NUrl) (hs : ref.scheme = [])
    (ha : ¬ refHasAuthority ref) (hp : ref.path = []) :
    (resolveReference base ref).path = base.path ∧
    (resolveReference base ref).rawPath = base.rawPath ∧
    (resolveReference base ref).fragment = ref.fragment ∧
    (resolveReference base ref).rawFragment = ref.rawFragment ∧
    (resolveReference base ref).query =
      (if ref.query ≠ [] ∨ ref.forceQuery then ref.query else base.query) ∧
    (resolveReference base ref).forceQuery =
      (if ref.query ≠ [] ∨ ref.forceQuery then ref.forceQuery else base.forceQuery) := by
  unfold resolveReference
  rw [if_neg (by simp [hs]), if_neg ha]
  rw [if_pos hp]
  simp

theorem resolve_absolute_path_ref (base ref : NUrl) (hs : ref.scheme = [])
    (ha : ¬ refHasAuthority ref) (hp : ref.path ≠ [])
    (hslash : ref.path.head? = some 47) :
    (resolveReference base ref).path = removeDotSegments ref.path ∧
    (resolveReference base ref).rawPath = [] ∧
    (resolveReference base ref).query = ref.query ∧
    (resolveReference base ref).forceQuery = ref.forceQuery ∧
    (resolveReference base ref).fragment = ref.fragment := by
  unfold resolveReference
  rw [if_neg (by simp [hs]), if_neg ha]
  rw [if_neg (by simp [hp])]
  rw [if_pos hslash]
  simp

theorem resolve_relative_path_ref (base ref : NUrl) (hs : ref.scheme = [])
    (ha : ¬ refHasAuthority ref) (hp : ref.path ≠ [])
    (hslash : ref.path.head? ≠ some 47) :
    (resolveReference base ref).path =
      removeDotSegments (mergePath base.path ref.path) ∧
    (resolveReference base ref).rawPath = [] ∧
    (resolveReference base ref).query = ref.query ∧
    (resolveReference base ref).forceQuery = ref.forceQuery ∧
    (resolveReference base ref).fragment = ref.fragment := by
  unfold resolveReference
  rw [if_neg (by simp [hs]), if_neg ha]
  rw [if_neg (by simp [hp])]
  rw [if_neg hslash]
  simp


-- ---- host/userinfo/unescape/scheme helpers (hardened source) -------------

/-- Percent-decoded byte restriction in host mode: ASCII bytes other than `%`
    are rejected; bytes >= 128 pass through for UTF-8 decoding. -/
def hostEscapeByteOK (b : Nat) : Bool :=
  decide (¬ (b < 128 ∧ b ≠ 37))

/-- Zone mode allows `%`, space, and host-allowed ASCII bytes. -/
def zoneEscapeByteOK (b : Nat) : Bool :=
  b == 37 || b == 32 || hostCodeAllowed b

/-- Parsed userinfo input bytes (`neturl_valid_userinfo`): includes `%`, `@`,
    colon and sub-delims; excludes space, `/`, `[`, `]`, `?`, `#`. -/
def validUserinfoInputByte (b : Nat) : Bool :=
  let alnum := (48 ≤ b ∧ b ≤ 57) ∨ (65 ≤ b ∧ b ≤ 90) ∨ (97 ≤ b ∧ b ≤ 122)
  decide (alnum ∨ b = 45 ∨ b = 46 ∨ b = 95 ∨ b = 58 ∨ b = 126 ∨
    b = 33 ∨ b = 36 ∨ b = 38 ∨ b = 39 ∨ b = 40 ∨ b = 41 ∨ b = 42 ∨
    b = 43 ∨ b = 44 ∨ b = 59 ∨ b = 61 ∨ b = 37 ∨ b = 64)

def hostRawByteOK (b : Nat) : Bool :=
  decide (128 ≤ b) || hostCharAllowed b

theorem unescapeModeByte_examples :
    hostEscapeByteOK 37 = true ∧ hostEscapeByteOK 200 = true ∧
      hostEscapeByteOK 65 = false ∧ hostEscapeByteOK 32 = false ∧
      zoneEscapeByteOK 37 = true ∧ zoneEscapeByteOK 32 = true ∧
      zoneEscapeByteOK 91 = true ∧ zoneEscapeByteOK 47 = false ∧
      hostRawByteOK 65 = true ∧ hostRawByteOK 33 = true ∧
      hostRawByteOK 47 = false ∧ hostRawByteOK 200 = true := by decide

theorem validUserinfoInputByte_examples :
    validUserinfoInputByte 64 = true ∧ validUserinfoInputByte 58 = true ∧
      validUserinfoInputByte 37 = true ∧ validUserinfoInputByte 43 = true ∧
      validUserinfoInputByte 32 = false ∧ validUserinfoInputByte 47 = false ∧
      validUserinfoInputByte 91 = false ∧ validUserinfoInputByte 63 = false := by decide

/-- Canonical host escaping (`neturl_escape_host`): every literal `%` is
    percent-encoded, host-allowed visible ASCII kept, others `%XX`. -/
def escapeHostCanonical : Str → Str
  | [] => []
  | c :: cs =>
      if hostCharAllowed c = true ∧ 33 ≤ c ∧ c < 127 then
        c :: escapeHostCanonical cs
      else percentEncodeByte c ++ escapeHostCanonical cs

theorem escapeHostCanonical_examples :
    escapeHostCanonical (strLit "exa%mple") = strLit "exa%25mple" ∧
      escapeHostCanonical (strLit "a b") = strLit "a%20b" ∧
      escapeHostCanonical (strLit "[::1]") = strLit "[::1]" ∧
      escapeHostCanonical (strLit "a/b") = strLit "a%2Fb" := by decide

def byteInNet (target : Nat) : Str → Bool
  | [] => false
  | c :: cs => if c = target then true else byteInNet target cs

def hostNeedsBracket (host : Str) : Bool :=
  byteInNet 58 host &&
    ¬(isPrefix (strLit "[") host = true ∧ isSuffix (strLit "]") host = true)

theorem hostNeedsBracket_examples :
    hostNeedsBracket (strLit "fe80::1") = true ∧
      hostNeedsBracket (strLit "[::1]") = false ∧
      hostNeedsBracket (strLit "example.com") = false := by decide

/-- Scheme-parsing outcome mirroring `neturl_get_scheme`, including the
    leading-colon `missing protocol scheme` error and first-char non-letter
    no-scheme fallback. -/
inductive SchemeOutcome
  | missingProtocol
  | noScheme
  | found (scheme rest : Str)
  deriving DecidableEq, Repr

def isSchemeLetter (c : Nat) : Bool :=
  decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))

def isSchemeRestByte (c : Nat) : Bool :=
  isSchemeLetter c || decide (48 ≤ c ∧ c ≤ 57) || c = 43 || c = 45 || c = 46

def getSchemeAux (whole : Str) : Nat → Nat → SchemeOutcome
  | 0, _ => SchemeOutcome.noScheme
  | fuel + 1, i =>
      match nth whole i with
      | none => SchemeOutcome.noScheme
      | some code =>
          if isSchemeLetter code = true then getSchemeAux whole fuel (i + 1)
          else if isSchemeRestByte code = true ∧ 0 < i then
            getSchemeAux whole fuel (i + 1)
          else if code = 58 then
            if i = 0 then SchemeOutcome.missingProtocol
            else SchemeOutcome.found (whole.take i) (whole.drop (i + 1))
          else SchemeOutcome.noScheme

def getScheme (text : Str) : SchemeOutcome :=
  getSchemeAux text text.length 0

theorem getScheme_examples :
    getScheme (strLit "http://x") = SchemeOutcome.found (strLit "http") (strLit "//x") ∧
      getScheme (strLit "a+b:x") = SchemeOutcome.found (strLit "a+b") (strLit "x") ∧
      getScheme (strLit ":foo") = SchemeOutcome.missingProtocol ∧
      getScheme (strLit "1abc:foo") = SchemeOutcome.noScheme ∧
      getScheme (strLit "abc") = SchemeOutcome.noScheme := by decide

end NetUrl

-- ===========================================================================
-- 6. DNS reverse names and SRV labels (`stdlib/platform/net/netdns.x`)
-- ===========================================================================

namespace NetDns

/-- Decimal rendering of a byte-size octet (source `string(octets[i])`). -/
def byteDecimal (n : Nat) : Str :=
  if n < 10 then [48 + n]
  else if n < 100 then [48 + n / 10, 48 + n % 10]
  else [48 + n / 100, 48 + (n / 10) % 10, 48 + n % 10]

theorem byteDecimal_length_le_three (n : Nat) (h : n < 256) :
    (byteDecimal n).length ≤ 3 := by
  unfold byteDecimal
  by_cases h1 : n < 10
  · rw [if_pos h1]; simp
  · rw [if_neg h1]
    by_cases h2 : n < 100
    · rw [if_pos h2]; simp
    · rw [if_neg h2]; simp

theorem byteDecimal_examples :
    byteDecimal 0 = strLit "0" ∧ byteDecimal 5 = strLit "5" ∧
    byteDecimal 42 = strLit "42" ∧ byteDecimal 100 = strLit "100" ∧
    byteDecimal 255 = strLit "255" := by decide

def v4Reverse (o0 o1 o2 o3 : Nat) : Str :=
  byteDecimal o3 ++ [46] ++ byteDecimal o2 ++ [46] ++
    byteDecimal o1 ++ [46] ++ byteDecimal o0 ++ strLit ".in-addr.arpa"

def nibbleHex (v : Nat) : Nat :=
  if v < 10 then 48 + v else 87 + v

def v6BytePart (b : Nat) : Str :=
  [nibbleHex (b % 16), 46, nibbleHex ((b / 16) % 16), 46]

def v6ReverseAux : List Nat → Str
  | [] => []
  | b :: bs => v6BytePart b ++ v6ReverseAux bs

def v6Reverse (octets : List Nat) : Str :=
  v6ReverseAux octets.reverse ++ strLit "ip6.arpa"

theorem v4Reverse_suffix (o0 o1 o2 o3 : Nat) :
    isSuffix (strLit ".in-addr.arpa") (v4Reverse o0 o1 o2 o3) = true := by
  rw [isSuffix_iff_exists]
  refine ⟨byteDecimal o3 ++ [46] ++ byteDecimal o2 ++ [46] ++
    byteDecimal o1 ++ [46] ++ byteDecimal o0, rfl⟩

theorem v6BytePart_length (b : Nat) : (v6BytePart b).length = 4 := rfl

theorem v6ReverseAux_length (bs : List Nat) :
    (v6ReverseAux bs).length = 4 * bs.length := by
  induction bs with
  | nil => rfl
  | cons b bs ih =>
      unfold v6ReverseAux
      simp only [List.length_append, v6BytePart_length, ih, List.length_cons]
      omega

theorem v6Reverse_suffix (octets : List Nat) :
    isSuffix (strLit "ip6.arpa") (v6Reverse octets) = true := by
  rw [isSuffix_iff_exists]
  exact ⟨v6ReverseAux octets.reverse, rfl⟩

theorem v6Reverse_length (octets : List Nat) :
    (v6Reverse octets).length = 4 * octets.length + 8 := by
  unfold v6Reverse
  rw [List.length_append]
  have h8 : (strLit "ip6.arpa").length = 8 := by decide
  rw [h8, v6ReverseAux_length, List.length_reverse]

def reverseNameFromOctets (octets : List Nat) : Option Str :=
  if octets.length = 4 then
    match octets with
    | [o0, o1, o2, o3] => some (v4Reverse o0 o1 o2 o3)
    | _ => none
  else if octets.length = 16 then some (v6Reverse octets)
  else none

theorem reverseNameFromOctets_v4 (o0 o1 o2 o3 : Nat) :
    reverseNameFromOctets [o0, o1, o2, o3] =
      some (v4Reverse o0 o1 o2 o3) := by
  simp [reverseNameFromOctets]

theorem reverseNameFromOctets_v6 (octets : List Nat)
    (h : octets.length = 16) :
    reverseNameFromOctets octets = some (v6Reverse octets) := by
  unfold reverseNameFromOctets
  rw [if_neg (by omega : ¬ octets.length = 4), if_pos h]

theorem reverseNameFromOctets_none (octets : List Nat)
    (h4 : octets.length ≠ 4) (h16 : octets.length ≠ 16) :
    reverseNameFromOctets octets = none := by
  unfold reverseNameFromOctets
  rw [if_neg h4, if_neg h16]

theorem reverseNameFromOctets_examples :
    reverseNameFromOctets [192, 0, 2, 1] =
      some (strLit "1.2.0.192.in-addr.arpa") ∧
    reverseNameFromOctets [127, 0, 0, 1] =
      some (strLit "1.0.0.127.in-addr.arpa") ∧
    reverseNameFromOctets [0, 0, 0, 0] =
      some (strLit "0.0.0.0.in-addr.arpa") ∧
    reverseNameFromOctets [255, 255, 255, 255] =
      some (strLit "255.255.255.255.in-addr.arpa") ∧
    reverseNameFromOctets [1, 2, 3] = none ∧
    reverseNameFromOctets [] = none ∧
    reverseNameFromOctets [1, 2, 3, 4, 5] = none := by decide

theorem reverseNameFromOctets_v6_suffix (octets : List Nat)
    (h : octets.length = 16) :
    ∃ s, reverseNameFromOctets octets = some s ∧
      isSuffix (strLit "ip6.arpa") s = true := by
  rw [reverseNameFromOctets_v6 octets h]
  exact ⟨v6Reverse octets, rfl, v6Reverse_suffix octets⟩

-- ---- SRV query label (`netdns_lookup_srv`, lines 161-165) -----------------

def srvQueryName (service proto name : Str) : Str :=
  if service ≠ [] ∨ proto ≠ [] then
    strLit "_" ++ service ++ strLit "._" ++ proto ++ strLit "." ++ name
  else name

theorem srvQueryName_empty (name : Str) :
    srvQueryName [] [] name = name := by simp [srvQueryName]

theorem srvQueryName_nonempty (service proto name : Str)
    (h : service ≠ [] ∨ proto ≠ []) :
    srvQueryName service proto name =
      strLit "_" ++ service ++ strLit "._" ++ proto ++ strLit "." ++ name := by
  unfold srvQueryName
  rw [if_pos h]

theorem srvQueryName_starts_underscore (service proto name : Str)
    (h : service ≠ [] ∨ proto ≠ []) :
    (srvQueryName service proto name).head? = some 95 := by
  rw [srvQueryName_nonempty service proto name h]
  rfl

theorem srvQueryName_suffix_name (service proto name : Str)
    (h : service ≠ [] ∨ proto ≠ []) :
    isSuffix name (srvQueryName service proto name) = true := by
  rw [srvQueryName_nonempty service proto name h]
  rw [isSuffix_iff_exists]
  refine ⟨strLit "_" ++ service ++ strLit "._" ++ proto ++ strLit ".", ?_⟩
  simp [List.append_assoc]

theorem srvQueryName_examples :
    srvQueryName (strLit "sip") (strLit "tcp") (strLit "example.com") =
      strLit "_sip._tcp.example.com" ∧
    srvQueryName [] (strLit "tcp") (strLit "x") = strLit "_._tcp.x" ∧
    srvQueryName (strLit "sip") [] (strLit "x") = strLit "_sip._.x" ∧
    srvQueryName [] [] (strLit "x") = strLit "x" := by decide


-- ---- hardened DNS record parsing / literal lookup helpers ----------------

/-- Strict unsigned-16 parser (`netdns_parse_u16`): nonempty digits only,
    value <= 65535. -/
def parseU16 : Str → Option Nat
  | [] => none
  | s =>
      let rec go (xs : Str) (acc : Nat) : Option Nat :=
        match xs with
        | [] => some acc
        | c :: cs =>
            if 48 ≤ c ∧ c ≤ 57 then
              let v := acc * 10 + (c - 48)
              if v ≤ 65535 then go cs v else none
            else none
      go s 0

theorem parseU16_examples :
    parseU16 (strLit "0") = some 0 ∧
      parseU16 (strLit "65535") = some 65535 ∧
      parseU16 (strLit "65536") = none ∧
      parseU16 (strLit "00080") = some 80 ∧
      parseU16 [] = none ∧
      parseU16 (strLit "+1") = none ∧
      parseU16 (strLit "-1") = none ∧
      parseU16 (strLit "12a") = none := by decide

def splitByte (sep : Nat) : Str → List Str
  | [] => [[]]
  | c :: cs =>
      if c = sep then [] :: splitByte sep cs
      else
        match splitByte sep cs with
        | [] => [[c]]
        | head :: rest => (c :: head) :: rest

/-- MX record line `pref|host` (`netdns_lookup_mx`): exactly two fields,
    strict preference u16, nonempty host. -/
def parseMXLine (line : Str) : Option (Nat × Str) :=
  match splitByte 124 line with
  | [a, b] =>
      match parseU16 a with
      | some pref => if b = [] then none else some (pref, b)
      | none => none
  | _ => none

/-- SRV record line `priority|weight|port|target`: exactly four fields,
    strict u16 numbers, nonempty target. -/
def parseSRVLine (line : Str) : Option (Nat × Nat × Nat × Str) :=
  match splitByte 124 line with
  | [a, b, c, d] =>
      if d = [] then none
      else
        match parseU16 a, parseU16 b, parseU16 c with
        | some p, some w, some port => some (p, w, port, d)
        | _, _, _ => none
  | _ => none

theorem parseMXLine_examples :
    parseMXLine (strLit "10|mail.example.com") = some (10, strLit "mail.example.com") ∧
      parseMXLine (strLit "10|") = none ∧
      parseMXLine (strLit "65536|mail") = none ∧
      parseMXLine (strLit "1|a|b") = none ∧
      parseMXLine (strLit "x|mail") = none := by decide

theorem parseSRVLine_examples :
    parseSRVLine (strLit "1|2|443|srv.example.com") =
        some (1, 2, 443, strLit "srv.example.com") ∧
      parseSRVLine (strLit "1|2|443|") = none ∧
      parseSRVLine (strLit "1|2|70000|srv") = none ∧
      parseSRVLine (strLit "1|2|443") = none ∧
      parseSRVLine (strLit "1|2|443|srv|x") = none := by decide

/-- IPv4-mapped IPv6 (10 zero bytes + FF FF + 4 IPv4 octets) must reverse as
    IPv4, not IPv6 nibbles (`netdns_reverse_name` unmaps before branching). -/
def mappedV4Octets : List Nat → Option (List Nat)
  | [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255, o0, o1, o2, o3] =>
      some [o0, o1, o2, o3]
  | _ => none

def reverseNameHardened (octets : List Nat) : Option Str :=
  match mappedV4Octets octets with
  | some [o0, o1, o2, o3] => some (v4Reverse o0 o1 o2 o3)
  | _ => reverseNameFromOctets octets

theorem reverseNameHardened_mapped_example :
    reverseNameHardened [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255, 192, 0, 2, 1] =
      some (strLit "1.2.0.192.in-addr.arpa") := by decide

theorem reverseNameHardened_v4_example :
    reverseNameHardened [192, 0, 2, 1] =
      some (strLit "1.2.0.192.in-addr.arpa") := by decide

/-- Literal host fast path: empty errors, an IP literal returns the original
    string in a singleton list without DNS; no canonical rewriting. -/
def lookupHostLiteral (host : Str) : Option (List Str) :=
  if host = [] then none else some [host]

theorem lookupHostLiteral_examples :
    lookupHostLiteral (strLit "192.0.2.7") = some [strLit "192.0.2.7"] ∧
      lookupHostLiteral (strLit "2001:DB8::1") = some [strLit "2001:DB8::1"] ∧
      lookupHostLiteral [] = none := by decide

-- ---- strict u16 / MX / SRV correctness (gaps closed) ----------------------

/-- Explicit loop form of `parseU16`'s local recursive helper. -/
def parseU16Loop : Str → Nat → Option Nat
  | [], acc => some acc
  | c :: cs, acc =>
      if 48 ≤ c ∧ c ≤ 57 then
        let v := acc * 10 + (c - 48)
        if v ≤ 65535 then parseU16Loop cs v else none
      else none

theorem parseU16Loop_nil (acc : Nat) : parseU16Loop [] acc = some acc := rfl

theorem parseU16Loop_cons (c : Nat) (cs : Str) (acc : Nat) :
    parseU16Loop (c :: cs) acc =
      (if 48 ≤ c ∧ c ≤ 57 then
        let v := acc * 10 + (c - 48)
        if v ≤ 65535 then parseU16Loop cs v else none
       else none) := rfl

/-- The source's inner `go` loop (and our `parseU16Loop`) is definitionally
    the recursive helper invoked by `parseU16` on a nonempty string. -/
theorem parseU16_eq_loop (s : Str) (hne : s ≠ []) :
    parseU16 s = parseU16Loop s 0 := by
  cases s with
  | nil => contradiction
  | cons c cs =>
      unfold parseU16
      dsimp only
      have : ∀ (xs : Str) (acc : Nat),
          parseU16.go xs acc = parseU16Loop xs acc := by
        intro xs
        induction xs with
        | nil => intro acc; rfl
        | cons d ds ih =>
            intro acc
            unfold parseU16.go parseU16Loop
            by_cases hd : 48 ≤ d ∧ d ≤ 57
            · rw [if_pos hd, if_pos hd]
              by_cases hv : acc * 10 + (d - 48) ≤ 65535
              · rw [if_pos hv, if_pos hv]
                exact ih _
              · rw [if_neg hv, if_neg hv]
            · rw [if_neg hd, if_neg hd]
      exact this (c :: cs) 0

theorem parseU16_loop_bounds (s : Str) (acc n : Nat)
    (hacc : acc ≤ 65535) (hres : parseU16Loop s acc = some n) : n ≤ 65535 := by
  induction s generalizing acc n with
  | nil =>
      simp only [parseU16Loop, Option.some.injEq] at hres
      subst hres
      exact hacc
  | cons c cs ih =>
      rw [parseU16Loop_cons] at hres
      by_cases hd : 48 ≤ c ∧ c ≤ 57
      · rw [if_pos hd] at hres
        dsimp only at hres
        by_cases hv : acc * 10 + (c - 48) ≤ 65535
        · rw [if_pos hv] at hres
          exact ih _ n hv hres
        · rw [if_neg hv] at hres
          cases hres
      · rw [if_neg hd] at hres
        cases hres

theorem parseU16_bounds (s : Str) (n : Nat) (h : parseU16 s = some n) : n ≤ 65535 := by
  cases s with
  | nil => simp [parseU16] at h
  | cons c cs =>
      rw [parseU16_eq_loop (c :: cs) (by simp)] at h
      exact parseU16_loop_bounds (c :: cs) 0 n (by decide) h

theorem parseU16_none_of_non_digit_head (c : Nat) (cs : Str)
    (h : ¬ (48 ≤ c ∧ c ≤ 57)) : parseU16 (c :: cs) = none := by
  rw [parseU16_eq_loop (c :: cs) (by simp), parseU16Loop_cons]
  simp [h]

theorem parseU16_nil : parseU16 [] = none := rfl

theorem parseU16Loop_bounds_from (s : Str) (acc n : Nat)
    (hres : parseU16Loop s acc = some n) : acc ≤ n := by
  induction s generalizing acc n with
  | nil =>
      simp only [parseU16Loop, Option.some.injEq] at hres
      subst hres
      exact Nat.le_refl acc
  | cons c cs ih =>
      rw [parseU16Loop_cons] at hres
      by_cases hd : 48 ≤ c ∧ c ≤ 57
      · rw [if_pos hd] at hres
        dsimp only at hres
        by_cases hv : acc * 10 + (c - 48) ≤ 65535
        · rw [if_pos hv] at hres
          have hrec := ih _ n hres
          omega
        · rw [if_neg hv] at hres; cases hres
      · rw [if_neg hd] at hres; cases hres

theorem parseU16Loop_digits (s : Str) (acc n : Nat)
    (hres : parseU16Loop s acc = some n) :
    ∀ c ∈ s, 48 ≤ c ∧ c ≤ 57 := by
  induction s generalizing acc n with
  | nil => intro c hc; cases hc
  | cons c cs ih =>
      intro d hd
      rw [parseU16Loop_cons] at hres
      by_cases hc : 48 ≤ c ∧ c ≤ 57
      · rw [if_pos hc] at hres
        dsimp only at hres
        by_cases hv : acc * 10 + (c - 48) ≤ 65535
        · rw [if_pos hv] at hres
          rcases List.mem_cons.mp hd with rfl | hmem
          · exact hc
          · exact ih _ n hres d hmem
        · rw [if_neg hv] at hres; cases hres
      · rw [if_neg hc] at hres; cases hres

theorem parseU16_digits (s : Str) (n : Nat) (h : parseU16 s = some n) :
    ∀ c ∈ s, 48 ≤ c ∧ c ≤ 57 := by
  cases s with
  | nil => simp [parseU16] at h
  | cons c cs =>
      rw [parseU16_eq_loop (c :: cs) (by simp)] at h
      exact parseU16Loop_digits (c :: cs) 0 n h

theorem parseU16_some_digit_head (c : Nat) (cs : Str)
    (h : parseU16 (c :: cs) ≠ none) : 48 ≤ c ∧ c ≤ 57 := by
  cases hn : parseU16 (c :: cs) with
  | none => exact absurd hn h
  | some n => exact parseU16_digits (c :: cs) n hn c (by simp)

theorem parseU16_roundtrip (s : Str) (n : Nat)
    (hs : s ≠ []) (h : parseU16 s = some n) : parseU16Loop s 0 = some n := by
  rw [← parseU16_eq_loop s hs]
  exact h

-- splitByte shape helpers for MX/SRV lines

theorem splitByte_nil (sep : Nat) : splitByte sep [] = [[]] := rfl

theorem splitByte_cons_sep (sep : Nat) (c : Nat) (cs : Str) (h : c = sep) :
    splitByte sep (c :: cs) = [] :: splitByte sep cs := by
  subst h
  simp [splitByte]

theorem splitByte_cons_ne (sep c : Nat) (cs : Str) (h : c ≠ sep) :
    splitByte sep (c :: cs) =
      match splitByte sep cs with
      | [] => [[c]]
      | head :: rest => (c :: head) :: rest := by
  simp [splitByte, h]

theorem splitByte_single_of_no_sep (sep : Nat) (s : Str)
    (h : ∀ x ∈ s, x ≠ sep) : splitByte sep s = [s] := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ sep := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ sep := fun x hx => h x (by simp [hx])
      rw [splitByte_cons_ne sep c cs hc, ih hcs]

theorem splitByte_pair_of_no_sep (sep : Nat) (a b : Str)
    (ha : ∀ x ∈ a, x ≠ sep) (hb : ∀ x ∈ b, x ≠ sep) :
    splitByte sep (a ++ sep :: b) = [a, b] := by
  induction a with
  | nil => rw [List.nil_append, splitByte_cons_sep sep sep b rfl,
      splitByte_single_of_no_sep sep b hb]
  | cons c cs ih =>
      have hc : c ≠ sep := ha c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ sep := fun x hx => ha x (by simp [hx])
      rw [List.cons_append, splitByte_cons_ne sep c (cs ++ sep :: b) hc]
      rw [ih hcs]

theorem splitByte_nonempty (sep : Nat) (s : Str) : splitByte sep s ≠ [] := by
  cases s with
  | nil => simp [splitByte]
  | cons c cs =>
      by_cases hc : c = sep
      · rw [splitByte_cons_sep sep c cs hc]; simp
      · rw [splitByte_cons_ne sep c cs hc]
        cases splitByte sep cs with
        | nil => simp
        | cons x xs => simp

theorem splitByte_parts_length_le (sep : Nat) (s : Str)
    (x : Str) (hx : x ∈ splitByte sep s) : x.length ≤ s.length := by
  induction s generalizing x with
  | nil =>
      simp [splitByte] at hx
      subst hx
      simp
  | cons c cs ih =>
      by_cases hc : c = sep
      · rw [splitByte_cons_sep sep c cs hc] at hx
        rcases List.mem_cons.mp hx with rfl | hx'
        · simp
        · have := ih x hx'
          simp only [List.length_cons]; omega
      · rw [splitByte_cons_ne sep c cs hc] at hx
        cases hs : splitByte sep cs with
        | nil =>
            rw [hs] at hx; simp at hx; subst hx; simp
        | cons head rest =>
            rw [hs] at hx
            rcases List.mem_cons.mp hx with rfl | hx'
            · have h1 : head.length ≤ cs.length := ih head (by simp [hs])
              simp only [List.length_cons]
              omega
            · have h1 : x.length ≤ cs.length := ih x (by simp [hs, hx'])
              simp only [List.length_cons]
              omega

theorem parseMXLine_some_spec (line : Str) (p : Nat) (h : Str)
    (hres : parseMXLine line = some (p, h)) :
    ∃ a b, splitByte 124 line = [a, b] ∧ parseU16 a = some p ∧ b ≠ [] ∧ h = b := by
  unfold parseMXLine at hres
  cases hs : splitByte 124 line with
  | nil => simp [hs] at hres
  | cons a t1 =>
      cases t1 with
      | nil => simp [hs] at hres
      | cons b t2 =>
          cases t2 with
          | cons _ _ => simp [hs] at hres
          | nil =>
              rw [hs] at hres
              cases hpa : parseU16 a with
              | none => simp [hpa] at hres
              | some pref =>
                  simp only [hpa] at hres
                  by_cases hb : b = []
                  · rw [if_pos hb] at hres; cases hres
                  · rw [if_neg hb] at hres
                    simp only [Option.some.injEq, Prod.mk.injEq] at hres
                    rcases hres with ⟨rfl, rfl⟩
                    exact ⟨a, b, rfl, hpa, hb, rfl⟩

theorem parseMXLine_eq_some_iff (line : Str) (p : Nat) (h : Str) :
    parseMXLine line = some (p, h) ↔
      ∃ a b, splitByte 124 line = [a, b] ∧ parseU16 a = some p ∧ b ≠ [] ∧ h = b := by
  constructor
  · exact parseMXLine_some_spec line p h
  · rintro ⟨a, b, hparts, hpa, hb, rfl⟩
    unfold parseMXLine
    rw [hparts]
    simp [hpa, hb]

theorem parseMXLine_bounds (line : Str) (p : Nat) (h : Str)
    (hres : parseMXLine line = some (p, h)) : p ≤ 65535 ∧ h ≠ [] := by
  obtain ⟨a, b, _, hpa, hb, rfl⟩ := parseMXLine_some_spec line p h hres
  exact ⟨parseU16_bounds a p hpa, hb⟩

theorem parseMXLine_rejects_non_digit_pref (c : Nat) (cs : Str) (rest : Str)
    (ha : ∀ x ∈ c :: cs, x ≠ 124) (hb : ∀ x ∈ rest, x ≠ 124)
    (hcd : ¬ (48 ≤ c ∧ c ≤ 57)) :
    parseMXLine ((c :: cs) ++ 124 :: rest) = none := by
  unfold parseMXLine
  rw [splitByte_pair_of_no_sep 124 (c :: cs) rest ha hb]
  have hpa : parseU16 (c :: cs) = none := parseU16_none_of_non_digit_head c cs hcd
  simp [hpa]

theorem parseSRVLine_some_spec (line : Str) (p w port : Nat) (t : Str)
    (hres : parseSRVLine line = some (p, w, port, t)) :
    ∃ a b c d, splitByte 124 line = [a, b, c, d] ∧
      parseU16 a = some p ∧ parseU16 b = some w ∧ parseU16 c = some port ∧
      d ≠ [] ∧ t = d := by
  unfold parseSRVLine at hres
  cases hs : splitByte 124 line with
  | nil => simp [hs] at hres
  | cons a t1 =>
      cases t1 with
      | nil => simp [hs] at hres
      | cons b t2 =>
          cases t2 with
          | nil => simp [hs] at hres
          | cons x t3 =>
              cases t3 with
              | nil => simp [hs] at hres
              | cons d t4 =>
                  cases t4 with
                  | cons _ _ => simp [hs] at hres
                  | nil =>
                      rw [hs] at hres
                      dsimp only at hres
                      by_cases hd : d = []
                      · rw [if_pos hd] at hres; cases hres
                      · rw [if_neg hd] at hres
                        cases hpa : parseU16 a with
                        | none => simp [hpa] at hres
                        | some pa =>
                            cases hpb : parseU16 b with
                            | none => simp [hpa, hpb] at hres
                            | some pb =>
                                cases hpc : parseU16 x with
                                | none => simp [hpa, hpb, hpc] at hres
                                | some pc =>
                                    simp only [hpa, hpb, hpc] at hres
                                    simp only [Option.some.injEq, Prod.mk.injEq] at hres
                                    rcases hres with ⟨rfl, rfl, rfl, rfl⟩
                                    exact ⟨a, b, x, d, rfl, hpa, hpb, hpc, hd, rfl⟩

theorem parseSRVLine_eq_some_iff (line : Str) (p w port : Nat) (t : Str) :
    parseSRVLine line = some (p, w, port, t) ↔
      ∃ a b c d, splitByte 124 line = [a, b, c, d] ∧
        parseU16 a = some p ∧ parseU16 b = some w ∧ parseU16 c = some port ∧
        d ≠ [] ∧ t = d := by
  constructor
  · exact parseSRVLine_some_spec line p w port t
  · rintro ⟨a, b, c, d, hparts, hpa, hpb, hpc, hd, rfl⟩
    unfold parseSRVLine
    rw [hparts]
    dsimp only
    simp [hd, hpa, hpb, hpc]

theorem parseSRVLine_bounds (line : Str) (p w port : Nat) (t : Str)
    (hres : parseSRVLine line = some (p, w, port, t)) :
    p ≤ 65535 ∧ w ≤ 65535 ∧ port ≤ 65535 ∧ t ≠ [] := by
  obtain ⟨a, b, c, d, _, hpa, hpb, hpc, hd, rfl⟩ := parseSRVLine_some_spec line p w port t hres
  exact ⟨parseU16_bounds a p hpa, parseU16_bounds b w hpb,
    parseU16_bounds c port hpc, hd⟩

/-- Stable insertion sort of MX records by ascending preference, mirroring
    the `while j < result.length` insertion loop in `netdns_lookup_mx`. -/
def insertMX (host : Str) (pref : Nat) : List (Nat × Str) → List (Nat × Str)
  | [] => [(pref, host)]
  | e :: es => if pref < e.1 then (pref, host) :: e :: es else e :: insertMX host pref es

def MXSorted : List (Nat × Str) → Prop
  | [] => True
  | x :: xs => (∀ y ∈ xs, x.1 ≤ y.1) ∧ MXSorted xs

theorem insertMX_length (host : Str) (pref : Nat) (xs : List (Nat × Str)) :
    (insertMX host pref xs).length = xs.length + 1 := by
  induction xs with
  | nil => rfl
  | cons e es ih =>
      unfold insertMX
      split
      · rfl
      · simp [ih]

theorem insertMX_mem (host : Str) (pref : Nat) (xs : List (Nat × Str))
    (y : Nat × Str) :
    y ∈ insertMX host pref xs ↔ y = (pref, host) ∨ y ∈ xs := by
  induction xs with
  | nil => simp [insertMX]
  | cons e es ih =>
      unfold insertMX
      split
      · simp
      · simp [ih, or_assoc, or_comm]

theorem insertMX_sorted (host : Str) (pref : Nat) (xs : List (Nat × Str))
    (hs : MXSorted xs) : MXSorted (insertMX host pref xs) := by
  induction xs with
  | nil => simp [insertMX, MXSorted]
  | cons e es ih =>
      unfold insertMX
      by_cases hlt : pref < e.1
      · simp only [hlt, ↓reduceIte]
        rcases hs with ⟨hall, hrest⟩
        constructor
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · exact Nat.le_of_lt hlt
          · have := hall y hy'
            omega
        · exact ⟨hall, hrest⟩
      · have hge : e.1 ≤ pref := by omega
        simp only [hlt, ↓reduceIte]
        have ih' := ih hs.2
        constructor
        · intro y hy
          rw [insertMX_mem host pref es y] at hy
          rcases hy with rfl | hy'
          · exact hge
          · exact hs.1 y hy'
        · exact ih'

theorem insertMX_append_of_ge (host : Str) (pref : Nat) (xs : List (Nat × Str))
    (hge : ∀ x ∈ xs, x.1 ≤ pref) :
    insertMX host pref xs = xs ++ [(pref, host)] := by
  induction xs with
  | nil => rfl
  | cons e es ih =>
      unfold insertMX
      have he : e.1 ≤ pref := hge e (by simp)
      have hnot : ¬ (pref < e.1) := by omega
      rw [if_neg hnot]
      rw [ih (fun y hy => hge y (by simp [hy]))]
      simp

/-- Fold that inserts each parsed MX record into the running result, exactly
    mirroring the per-record insertion loop in `netdns_lookup_mx`. -/
def mxSortFoldAux : List (Nat × Str) → List (Nat × Str) → List (Nat × Str)
  | acc, [] => acc
  | acc, (p, h) :: rest => mxSortFoldAux (insertMX h p acc) rest

def mxSortFold (hosts : List (Nat × Str)) : List (Nat × Str) :=
  mxSortFoldAux [] hosts

theorem mxSortFoldAux_sorted (hosts acc : List (Nat × Str))
    (hs : MXSorted acc) : MXSorted (mxSortFoldAux acc hosts) := by
  induction hosts generalizing acc with
  | nil => exact hs
  | cons x rest ih =>
      obtain ⟨p, h⟩ := x
      exact ih (insertMX h p acc) (insertMX_sorted h p acc hs)

theorem mxSortFold_sorted (hosts : List (Nat × Str)) : MXSorted (mxSortFold hosts) :=
  mxSortFoldAux_sorted hosts [] trivial

theorem mxSortFoldAux_length (hosts acc : List (Nat × Str)) :
    (mxSortFoldAux acc hosts).length = acc.length + hosts.length := by
  induction hosts generalizing acc with
  | nil => simp [mxSortFoldAux]
  | cons x rest ih =>
      obtain ⟨p, h⟩ := x
      rw [mxSortFoldAux, ih (insertMX h p acc), insertMX_length]
      simp only [List.length_cons]
      omega

theorem mxSortFold_length (hosts : List (Nat × Str)) :
    (mxSortFold hosts).length = hosts.length := by
  unfold mxSortFold
  simpa using mxSortFoldAux_length hosts []

theorem mxSortFoldAux_mem (hosts acc : List (Nat × Str)) (y : Nat × Str) :
    y ∈ mxSortFoldAux acc hosts ↔ y ∈ acc ∨ y ∈ hosts := by
  induction hosts generalizing acc with
  | nil => simp [mxSortFoldAux]
  | cons x rest ih =>
      obtain ⟨p, h⟩ := x
      rw [mxSortFoldAux, ih (insertMX h p acc), insertMX_mem]
      simp only [List.mem_cons]
      constructor
      · rintro ((rfl | hacc) | hrest)
        · exact Or.inr (Or.inl rfl)
        · exact Or.inl hacc
        · exact Or.inr (Or.inr hrest)
      · rintro (hacc | rfl | hrest)
        · exact Or.inl (Or.inr hacc)
        · exact Or.inl (Or.inl rfl)
        · exact Or.inr hrest

theorem mxSortFold_mem (hosts : List (Nat × Str)) (y : Nat × Str) :
    y ∈ mxSortFold hosts ↔ y ∈ hosts := by
  unfold mxSortFold
  rw [mxSortFoldAux_mem]
  simp

end NetDns

-- ===========================================================================
-- 7. Userinfo, path cleaning/resolution (`stdlib/ext/system/gurlx.x`)
-- ===========================================================================

namespace Gurlx

def isUnreservedHttp (c : Nat) : Bool :=
  (decide (48 ≤ c) && decide (c ≤ 57)) ||
  (decide (65 ≤ c) && decide (c ≤ 90)) ||
  (decide (97 ≤ c) && decide (c ≤ 122)) ||
  c == 45 || c == 95 || c == 46 || c == 126

theorem isUnreservedHttp_iff (c : Nat) :
    isUnreservedHttp c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
      c = 45 ∨ c = 95 ∨ c = 46 ∨ c = 126 := by
  unfold isUnreservedHttp
  simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
    beq_iff_eq, or_assoc]

theorem isUnreservedHttp_ne_percent {c : Nat} (h : isUnreservedHttp c = true) :
    c ≠ 37 := by
  have := (isUnreservedHttp_iff c).mp h
  rcases this with h | h | h | h | h | h | h <;> omega

theorem isUnreservedHttp_ne_plus {c : Nat} (h : isUnreservedHttp c = true) :
    c ≠ 43 := by
  have := (isUnreservedHttp_iff c).mp h
  rcases this with h | h | h | h | h | h | h <;> omega

def hexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else none

theorem hexVal_hexChar (v : Nat) (hv : v < 16) :
    hexVal (NetUrl.hexDigitChar v) = some v := by
  unfold NetUrl.hexDigitChar hexVal
  by_cases h : v < 10
  · rw [if_pos h]
    have h1 : 48 ≤ 48 + v ∧ 48 + v ≤ 57 := by omega
    have hsub : 48 + v - 48 = v := by omega
    simp [h1, hsub]
  · rw [if_neg h]
    have h1 : ¬ (48 ≤ 65 + (v - 10) ∧ 65 + (v - 10) ≤ 57) := by omega
    have h2 : 65 ≤ 65 + (v - 10) ∧ 65 + (v - 10) ≤ 70 := by omega
    have hsub : 65 + (v - 10) - 55 = v := by omega
    simp [h1, h2, hsub]

def httpPercentEncode (keepSlash : Bool) : Str → Str
  | [] => []
  | c :: cs =>
      if isUnreservedHttp c = true ∨ (keepSlash = true ∧ c = 47) then
        c :: httpPercentEncode keepSlash cs
      else
        37 :: NetUrl.hexDigitChar ((c / 16) % 16) ::
          NetUrl.hexDigitChar (c % 16) :: httpPercentEncode keepSlash cs

def httpPercentDecode : Str → Option Str
  | [] => some []
  | c :: cs =>
      if c = 37 then
        match cs with
        | h :: l :: rest =>
            match hexVal h, hexVal l with
            | some hi, some lo =>
                match httpPercentDecode rest with
                | some tail => some ((hi * 16 + lo) :: tail)
                | none => none
            | _, _ => none
        | _ => none
      else if c = 43 then
        match httpPercentDecode cs with
        | some tail => some (32 :: tail)
        | none => none
      else
        match httpPercentDecode cs with
        | some tail => some (c :: tail)
        | none => none

theorem httpPercentDecode_encode (s : Str)
    (hbytes : ∀ c ∈ s, c < 256) :
    httpPercentDecode (httpPercentEncode false s) = some s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c < 256 := hbytes c (by simp)
      have hcs : ∀ x ∈ cs, x < 256 := fun x hx => hbytes x (by simp [hx])
      have ih' := ih hcs
      unfold httpPercentEncode
      by_cases hu : isUnreservedHttp c = true
      · have hkeep : isUnreservedHttp c = true ∨ (false = true ∧ c = 47) :=
          Or.inl hu
        rw [if_pos hkeep]
        have hc37 := isUnreservedHttp_ne_percent hu
        have hc43 := isUnreservedHttp_ne_plus hu
        unfold httpPercentDecode
        rw [if_neg hc37, if_neg hc43]
        simp only [ih']
      · have huf : isUnreservedHttp c = false := by
          cases x : isUnreservedHttp c <;> simp_all
        have hkeep : ¬ (isUnreservedHttp c = true ∨
            (false = true ∧ c = 47)) := by simp [huf]
        rw [if_neg hkeep]
        have hhi : (c / 16) % 16 < 16 := Nat.mod_lt _ (by decide : 0 < 16)
        have hlo : c % 16 < 16 := Nat.mod_lt _ (by decide : 0 < 16)
        have hhiEq : hexVal (NetUrl.hexDigitChar ((c / 16) % 16)) =
            some ((c / 16) % 16) := hexVal_hexChar _ hhi
        have hloEq : hexVal (NetUrl.hexDigitChar (c % 16)) =
            some (c % 16) := hexVal_hexChar _ hlo
        have hdivlt : c / 16 < 16 :=
          (Nat.div_lt_iff_lt_mul (by decide : 0 < 16)).mpr (by omega)
        have hmodhi : (c / 16) % 16 = c / 16 := Nat.mod_eq_of_lt hdivlt
        have hdm := Nat.div_add_mod c 16
        rw [Nat.mul_comm] at hdm
        have harith : ((c / 16) % 16) * 16 + c % 16 = c := by
          rw [hmodhi]
          omega
        unfold httpPercentDecode
        simp only [↓reduceIte, hhiEq, hloEq, ih']
        rw [harith]

def httpQueryEscape (s : Str) : Str := httpPercentEncode false s
def httpQueryUnescape (s : Str) : Option Str := httpPercentDecode s

/-- Protect raw `+` so query-unescape does not convert it to space;
    percent-encoded `%2B` is left untouched and still decodes to `+`. -/
def protectPlus : Str → Str
  | [] => []
  | 43 :: cs => 37 :: 50 :: 66 :: protectPlus cs
  | c :: cs => c :: protectPlus cs

theorem protectPlus_eq_self_of_no_plus (s : Str) (h : 43 ∉ s) :
    protectPlus s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 43 := fun e => h (by simp [e])
      have hcs : 43 ∉ cs := fun hm => h (by simp [hm])
      simp [protectPlus, hc, ih hcs]

theorem httpPercentEncode_no_plus (keepSlash : Bool) (s : Str) :
    43 ∉ httpPercentEncode keepSlash s := by
  induction s with
  | nil => simp [httpPercentEncode]
  | cons c cs ih =>
      unfold httpPercentEncode
      by_cases h : isUnreservedHttp c = true ∨ (keepSlash = true ∧ c = 47)
      · rw [if_pos h]
        intro hm
        rcases List.mem_cons.mp hm with hc | hcs
        · rcases h with hu | hk
          · exact isUnreservedHttp_ne_plus hu hc.symm
          · rw [← hc] at hk
            omega
        · exact ih hcs
      · rw [if_neg h]
        intro hm
        rcases List.mem_cons.mp hm with h37 | hm1
        · omega
        · rcases List.mem_cons.mp hm1 with hhi | hm2
          · unfold NetUrl.hexDigitChar at hhi
            split at hhi <;> omega
          · rcases List.mem_cons.mp hm2 with hlo | hcs
            · unfold NetUrl.hexDigitChar at hlo
              split at hlo <;> omega
            · exact ih hcs

def gurlxUnescapeText (text : Str) : Str :=
  match httpPercentDecode (protectPlus text) with
  | some decoded => decoded
  | none => text

theorem gurlxUnescapeText_queryEscape (s : Str)
    (hbytes : ∀ c ∈ s, c < 256) :
    gurlxUnescapeText (httpQueryEscape s) = s := by
  unfold gurlxUnescapeText httpQueryEscape
  rw [protectPlus_eq_self_of_no_plus (httpPercentEncode false s)
    (httpPercentEncode_no_plus false s)]
  rw [httpPercentDecode_encode s hbytes]

theorem httpQuery_examples :
    httpQueryEscape (strLit "a b+c") = strLit "a%20b%2Bc" ∧
    httpQueryEscape (strLit "a/b") = strLit "a%2Fb" ∧
    httpQueryUnescape (strLit "a%20b%2Bc") = some (strLit "a b+c") ∧
    httpQueryUnescape (strLit "a+b") = some (strLit "a b") ∧
    httpQueryUnescape (strLit "a%2") = none ∧
    httpQueryUnescape (strLit "a%zz") = none ∧
    gurlxUnescapeText (strLit "a%zz") = strLit "a%zz" ∧
    gurlxUnescapeText (strLit "a+b") = strLit "a+b" ∧
    gurlxUnescapeText (strLit "a%2Bb") = strLit "a+b" ∧
    gurlxUnescapeText (strLit "a%20b") = strLit "a b" := by decide

-- ---- userinfo (lines 37-82) ------------------------------------------------

structure GurlUserinfo where
  username : Str
  password : Str
  hasPassword : Bool
  deriving DecidableEq, Repr

def userinfo (username : Str) : GurlUserinfo :=
  { username := username, password := [], hasPassword := false }

def userPassword (username password : Str) : GurlUserinfo :=
  { username := username, password := password, hasPassword := true }

/-- `gurlx_userinfo_string` encoder (`gurlx.x:84-101`): allowed raw bytes
    `$ & + , - . ; = 0-9 A-Z _ a-z ~`, others percent-encoded (UTF-8 bytes). -/
def userinfoEncode : Str → Str
  | [] => []
  | c :: cs =>
      if NetUrl.userinfoCharAllowed c = true then c :: userinfoEncode cs
      else 37 :: NetUrl.hexDigitChar ((c / 16) % 16) ::
        NetUrl.hexDigitChar (c % 16) :: userinfoEncode cs

theorem userinfoEncode_examples :
    userinfoEncode (strLit "a b") = strLit "a%20b" ∧
      userinfoEncode (strLit "p@ss:w/rd+$&,;=%") =
        strLit "p%40ss%3Aw%2Frd+$&,;=%25" ∧
      userinfoEncode [195, 169] = strLit "%C3%A9" := by decide

def userinfoString (info : GurlUserinfo) : Str :=
  let name := userinfoEncode info.username
  if info.hasPassword then name ++ [58] ++ userinfoEncode info.password
  else name

def userinfoFromText (text : Str) : GurlUserinfo :=
  match NetUrl.findChar 58 text with
  | some pos =>
      userPassword (gurlxUnescapeText (text.take pos))
        (gurlxUnescapeText (text.drop (pos + 1)))
  | none => userinfo (gurlxUnescapeText text)

theorem userinfoString_no_password (u : Str) :
    userinfoString (userinfo u) = userinfoEncode u := by
  simp [userinfoString, userinfo]

theorem userinfoString_password (u p : Str) :
    userinfoString (userPassword u p) =
      userinfoEncode u ++ [58] ++ userinfoEncode p := by
  simp [userinfoString, userPassword]

theorem userinfo_examples :
    userinfoFromText (strLit "alice:secret") =
      userPassword (strLit "alice") (strLit "secret") ∧
    userinfoFromText (strLit "alice") = userinfo (strLit "alice") ∧
    userinfoFromText (strLit "a%20b:c%2Bd") =
      userPassword (strLit "a b") (strLit "c+d") ∧
    userinfoFromText (strLit "a+b") = userinfo (strLit "a+b") ∧
    userinfoFromText (strLit "a:b:c") =
      userPassword (strLit "a") (strLit "b:c") ∧
    userinfoString (userPassword (strLit "a b") (strLit "c+d")) =
      strLit "a%20b:c+d" ∧
    userinfoString (userinfo (strLit "u:x@y")) =
      strLit "u%3Ax%40y" ∧
    userinfoString (userinfo []) = [] ∧
    userinfoString (userPassword (strLit "a+b") (strLit "c+d")) =
      strLit "a+b:c+d" ∧
    userinfoFromText (userinfoString
        (userPassword (strLit "a b") (strLit "c+d"))) =
      userPassword (strLit "a b") (strLit "c+d") ∧
    userinfoFromText (userinfoString (userinfo (strLit "u:x@y"))) =
      userinfo (strLit "u:x@y") := by decide

theorem userinfoString_utf8_roundtrip :
    userinfoFromText (userinfoString (userPassword [195, 169] [226, 152, 131])) =
      userPassword [195, 169] [226, 152, 131] := by decide

-- ---- path cleaning and resolution (lines 113-159) -------------------------

def splitSlashAux (cur : Str) (acc : List Str) : Str → List Str
  | [] => acc ++ [cur]
  | c :: cs =>
      if c = 47 then splitSlashAux [] (acc ++ [cur]) cs
      else splitSlashAux (cur ++ [c]) acc cs

def splitSlash (s : Str) : List Str := splitSlashAux [] [] s

def cleanPathFold (stack : List Str) : List Str → List Str
  | [] => stack
  | seg :: segs =>
      if seg = strLit "." ∨ seg = [] then cleanPathFold stack segs
      else if seg = strLit ".." then
        cleanPathFold (if stack = [] then stack else NetUrl.dropLastSeg stack) segs
      else cleanPathFold (stack ++ [seg]) segs

def joinSegments : List Str → Str
  | [] => []
  | s :: [] => s
  | s :: ss => s ++ (47 :: joinSegments ss)

def cleanPath (path : Str) : Str :=
  47 :: joinSegments (cleanPathFold [] (splitSlash path))

theorem cleanPath_head (path : Str) : (cleanPath path).head? = some 47 := by
  simp [cleanPath]

theorem cleanPath_nonempty (path : Str) : cleanPath path ≠ [] := by
  simp [cleanPath]

theorem splitSlash_examples :
    splitSlash (strLit "") = [strLit ""] ∧
    splitSlash (strLit "a/b") = [strLit "a", strLit "b"] ∧
    splitSlash (strLit "/a/") = [strLit "", strLit "a", strLit ""] ∧
    splitSlash (strLit "a//b") = [strLit "a", strLit "", strLit "b"] := by
  decide

theorem cleanPath_examples :
    cleanPath (strLit "") = strLit "/" ∧
    cleanPath (strLit "/") = strLit "/" ∧
    cleanPath (strLit "a//b") = strLit "/a/b" ∧
    cleanPath (strLit "/a/./b") = strLit "/a/b" ∧
    cleanPath (strLit "/a/b/../c") = strLit "/a/c" ∧
    cleanPath (strLit "/../a") = strLit "/a" ∧
    cleanPath (strLit "a/b/../../c") = strLit "/c" ∧
    cleanPath (strLit "a/b/../../../c") = strLit "/c" ∧
    cleanPath (strLit "/a/b/") = strLit "/a/b" ∧
    cleanPath (strLit "/.") = strLit "/" ∧
    cleanPath (strLit "/..") = strLit "/" ∧
    cleanPath (strLit ".") = strLit "/" ∧
    cleanPath (strLit "..") = strLit "/" ∧
    cleanPath (strLit "//a///b//") = strLit "/a/b" ∧
    cleanPath (cleanPath (strLit "/a/./b/../c")) =
      cleanPath (strLit "/a/./b/../c") := by decide

/-- `gurlx_resolve_path` (lines 113-131). -/
def resolvePath (basePath refPath : Str) : Str :=
  if refPath = [] then
    if basePath = [] then [47] else basePath
  else if refPath.head? = some 47 then
    cleanPath refPath
  else if basePath = [] then
    cleanPath (47 :: refPath)
  else
    let dir :=
      match Cookiejar.splitLastSlash basePath with
      | some (pre, _) => pre ++ [47]
      | none => [47]
    cleanPath (dir ++ refPath)

theorem resolvePath_empty_ref_nil : resolvePath [] [] = [47] := by
  decide

theorem resolvePath_empty_ref_nonempty (base : Str) (h : base ≠ []) :
    resolvePath base [] = base := by
  unfold resolvePath
  simp [h]

theorem resolvePath_absolute_ref (base ref : Str) (h : ref ≠ [])
    (hs : ref.head? = some 47) :
    resolvePath base ref = cleanPath ref := by
  unfold resolvePath
  rw [if_neg h, if_pos hs]

theorem resolvePath_base_empty_relative (ref : Str) (h : ref ≠ [])
    (hs : ref.head? ≠ some 47) :
    resolvePath [] ref = cleanPath (47 :: ref) := by
  unfold resolvePath
  rw [if_neg h, if_neg hs]
  simp

theorem resolvePath_head_of_nonempty_ref (base ref : Str) (h : ref ≠ []) :
    (resolvePath base ref).head? = some 47 := by
  unfold resolvePath
  rw [if_neg h]
  by_cases hs : ref.head? = some 47
  · rw [if_pos hs]
    exact cleanPath_head ref
  · rw [if_neg hs]
    by_cases hb : base = []
    · rw [if_pos hb]
      exact cleanPath_head (47 :: ref)
    · rw [if_neg hb]
      exact cleanPath_head _

theorem resolvePath_examples :
    resolvePath (strLit "") (strLit "") = strLit "/" ∧
    resolvePath (strLit "/a/b") (strLit "") = strLit "/a/b" ∧
    resolvePath (strLit "/a/b") (strLit "c") = strLit "/a/c" ∧
    resolvePath (strLit "/a/b/") (strLit "c") = strLit "/a/b/c" ∧
    resolvePath (strLit "/a/b") (strLit "/c/../d") = strLit "/d" ∧
    resolvePath (strLit "file") (strLit "x") = strLit "/x" ∧
    resolvePath (strLit "") (strLit "x") = strLit "/x" ∧
    resolvePath (strLit "/a/b") (strLit "../c") = strLit "/c" ∧
    resolvePath (strLit "/a/b") (strLit "./c") = strLit "/a/c" ∧
    resolvePath (strLit "/a/b/") (strLit "../c") = strLit "/a/c" := by
  decide

-- ---- reference resolution for `http.Url` (lines 161-188) ------------------

structure GUrl where
  scheme : Str
  host : Str
  port : Nat
  path : Str
  query : Str
  fragment : Str
  deriving DecidableEq, Repr

/-- `gurlx_resolve_reference` on the six `Url` fields it reads/writes. -/
def resolveRef (base ref : GUrl) : GUrl :=
  if ref.scheme ≠ [] then
    { scheme := ref.scheme, host := ref.host, port := ref.port,
      path := ref.path, query := ref.query, fragment := ref.fragment }
  else if ref.host ≠ [] then
    { scheme := base.scheme, host := ref.host, port := ref.port,
      path := ref.path, query := ref.query, fragment := ref.fragment }
  else
    { scheme := base.scheme, host := base.host, port := base.port,
      path := (if ref.path ≠ [] then resolvePath base.path ref.path else base.path),
      query := (if ref.query ≠ [] then ref.query else base.query),
      fragment := ref.fragment }

theorem resolveRef_fragment (base ref : GUrl) :
    (resolveRef base ref).fragment = ref.fragment := by
  unfold resolveRef
  by_cases hs : ref.scheme ≠ []
  · rw [if_pos hs]
  · rw [if_neg hs]
    by_cases hh : ref.host ≠ []
    · rw [if_pos hh]
    · rw [if_neg hh]
    all_goals rfl

theorem resolveRef_absolute_scheme (base ref : GUrl) (h : ref.scheme ≠ []) :
    resolveRef base ref =
      { scheme := ref.scheme, host := ref.host, port := ref.port,
        path := ref.path, query := ref.query, fragment := ref.fragment } := by
  unfold resolveRef
  rw [if_pos h]

theorem resolveRef_absolute_host (base ref : GUrl) (hs : ref.scheme = [])
    (hh : ref.host ≠ []) :
    resolveRef base ref =
      { scheme := base.scheme, host := ref.host, port := ref.port,
        path := ref.path, query := ref.query, fragment := ref.fragment } := by
  unfold resolveRef
  rw [if_neg (by simp [hs]), if_pos hh]

theorem resolveRef_relative_path (base ref : GUrl) (hs : ref.scheme = [])
    (hh : ref.host = []) (hp : ref.path ≠ []) :
    (resolveRef base ref).path = resolvePath base.path ref.path := by
  unfold resolveRef
  rw [if_neg (by simp [hs]), if_neg (by simp [hh])]
  simp [hp]

theorem resolveRef_relative_empty_path (base ref : GUrl) (hs : ref.scheme = [])
    (hh : ref.host = []) (hp : ref.path = []) :
    (resolveRef base ref).path = base.path ∧
    (resolveRef base ref).scheme = base.scheme ∧
    (resolveRef base ref).host = base.host ∧
    (resolveRef base ref).port = base.port := by
  unfold resolveRef
  rw [if_neg (by simp [hs]), if_neg (by simp [hh])]
  simp [hp]

theorem resolveRef_relative_query (base ref : GUrl) (hs : ref.scheme = [])
    (hh : ref.host = []) (hq : ref.query ≠ []) :
    (resolveRef base ref).query = ref.query := by
  unfold resolveRef
  rw [if_neg (by simp [hs]), if_neg (by simp [hh])]
  simp [hq]

theorem resolveRef_relative_query_absent (base ref : GUrl)
    (hs : ref.scheme = []) (hh : ref.host = []) (hq : ref.query = []) :
    (resolveRef base ref).query = base.query := by
  unfold resolveRef
  rw [if_neg (by simp [hs]), if_neg (by simp [hh])]
  simp [hq]

theorem resolveRef_examples :
    resolveRef
      { scheme := strLit "http", host := strLit "a", port := 80,
        path := strLit "/x/y", query := strLit "q=1", fragment := strLit "f0" }
      { scheme := strLit "https", host := strLit "b", port := 443,
        path := strLit "/z", query := strLit "q=2", fragment := strLit "f1" } =
      { scheme := strLit "https", host := strLit "b", port := 443,
        path := strLit "/z", query := strLit "q=2", fragment := strLit "f1" } ∧
    resolveRef
      { scheme := strLit "http", host := strLit "a", port := 80,
        path := strLit "/x/y", query := strLit "q=1", fragment := strLit "f0" }
      { scheme := [], host := strLit "", port := 0,
        path := strLit "rel", query := [], fragment := strLit "f2" } =
      { scheme := strLit "http", host := strLit "a", port := 80,
        path := strLit "/x/rel", query := strLit "q=1", fragment := strLit "f2" } ∧
    resolveRef
      { scheme := strLit "http", host := strLit "a", port := 80,
        path := strLit "/x/y", query := strLit "q=1", fragment := strLit "f0" }
      { scheme := [], host := strLit "", port := 0,
        path := [], query := strLit "k=v", fragment := [] } =
      { scheme := strLit "http", host := strLit "a", port := 80,
        path := strLit "/x/y", query := strLit "k=v", fragment := [] } := by
  decide

end Gurlx

-- ===========================================================================
-- 8. MIME media-type / RFC 2047 word helpers (`stdlib/ext/http/mime.x`)
-- ===========================================================================

namespace Mime

def isTokenChar (c : Nat) : Bool :=
  decide (33 ≤ c ∧ c ≤ 126 ∧
    c ≠ 40 ∧ c ≠ 41 ∧ c ≠ 60 ∧ c ≠ 62 ∧ c ≠ 64 ∧ c ≠ 44 ∧ c ≠ 59 ∧
    c ≠ 58 ∧ c ≠ 92 ∧ c ≠ 34 ∧ c ≠ 47 ∧ c ≠ 91 ∧ c ≠ 93 ∧ c ≠ 63 ∧ c ≠ 61)

def isToken (s : Str) : Bool :=
  decide (s ≠ []) && s.all isTokenChar = true

theorem isToken_examples :
    isToken (strLit "text") = true ∧
      isToken (strLit "vnd.api+json") = true ∧
      isToken [] = false ∧
      isToken (strLit "text/plain") = false ∧
      isToken (strLit "a b") = false ∧
      isToken (strLit "a=b") = false ∧
      isToken (strLit "a\"b") = false := by decide

/-- First `/` split into type/subtype tokens, both lowered
    (`mime_parse_media_type`). -/
def mediaTypeTokens (s : Str) : Option (Str × Str) :=
  match NetUrl.findChar 47 s with
  | none => none
  | some pos =>
      if 0 < pos ∧ pos + 1 < s.length then
        let typ := lowerStr (s.take pos)
        let sub := lowerStr (s.drop (pos + 1))
        if isToken typ = true ∧ isToken sub = true then some (typ, sub) else none
      else none

theorem mediaTypeTokens_examples :
    mediaTypeTokens (strLit "Text/Plain") = some (strLit "text", strLit "plain") ∧
      mediaTypeTokens (strLit "application/vnd.api+json") =
        some (strLit "application", strLit "vnd.api+json") ∧
      mediaTypeTokens (strLit "text / plain") = none ∧
      mediaTypeTokens (strLit "text/plain/extra") = none ∧
      mediaTypeTokens (strLit "text/") = none ∧
      mediaTypeTokens (strLit "/plain") = none ∧
      mediaTypeTokens (strLit "text") = none := by decide

/-- Unterminated-quote prescan over a parameter list: backslash escapes next
    char, closing quote leaves quoted mode; returns true iff quote closed. -/
def quoteTerminatedAux : Bool → Str → Bool
  | inQ, [] => !inQ
  | inQ, 92 :: c :: cs => if inQ then quoteTerminatedAux true cs else quoteTerminatedAux false (c :: cs)
  | inQ, 92 :: [] => !inQ
  | inQ, c :: cs =>
      if c = 34 then quoteTerminatedAux (!inQ) cs else quoteTerminatedAux inQ cs

def quoteTerminated (s : Str) : Bool := quoteTerminatedAux false s

theorem quoteTerminated_examples :
    quoteTerminated (strLit "text/plain; a=\"x y\"") = true ∧
      quoteTerminated (strLit "text/plain; a=\"x\\\"y\"") = true ∧
      quoteTerminated (strLit "text/plain; a=\"x") = false ∧
      quoteTerminated (strLit "text/plain") = true := by decide

/-- Duplicate parameter-key check for lowercased keys. -/
def keysUnique : List Str → Bool
  | [] => true
  | k :: ks => ks.all (fun x => decide (x ≠ k)) && keysUnique ks

theorem keysUnique_examples :
    keysUnique [strLit "a", strLit "b"] = true ∧
      keysUnique [strLit "a", strLit "b", strLit "a"] = false ∧
      keysUnique [strLit "a", strLit "a"] = false ∧
      keysUnique [] = true := by decide

def hexUpper (v : Nat) : Nat := if v < 10 then 48 + v else 55 + v

theorem hexUpper_ne_43 (v : Nat) : hexUpper v ≠ 43 := by
  unfold hexUpper
  split <;> omega

/-- Q-encoding body (`mime_word_encoder_encode`): space -> `_`, allowed
    printable bytes except `= ? _` raw, others `=XX` uppercase. -/
def qEncodeBody : Str → Str
  | [] => []
  | b :: bs =>
      if b = 32 then 95 :: qEncodeBody bs
      else if 33 ≤ b ∧ b ≤ 126 ∧ b ≠ 61 ∧ b ≠ 63 ∧ b ≠ 95 then
        b :: qEncodeBody bs
      else
        61 :: hexUpper ((b / 16) % 16) :: hexUpper (b % 16) :: qEncodeBody bs

def qEncodeWord (s : Str) : Str :=
  strLit "=?utf-8?Q?" ++ qEncodeBody s ++ strLit "?="

theorem qEncodeBody_examples :
    qEncodeBody (strLit "a b") = strLit "a_b" ∧
      qEncodeBody [195, 169] = strLit "=C3=A9" ∧
      qEncodeBody (strLit "a_b?c=d") = strLit "a=5Fb=3Fc=3Dd" ∧
      qEncodeWord (strLit "a b") = strLit "=?utf-8?Q?a_b?=" := by decide

def mimeHexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else none

def qDecodeBody : Str → Option Str
  | [] => some []
  | 95 :: cs =>
      match qDecodeBody cs with
      | some t => some (32 :: t)
      | none => none
  | 61 :: h :: l :: cs =>
      match mimeHexVal h, mimeHexVal l with
      | some hi, some lo =>
          match qDecodeBody cs with
          | some t => some ((hi * 16 + lo) :: t)
          | none => none
      | _, _ => none
  | 61 :: _ => none
  | c :: cs =>
      if 33 ≤ c ∧ c ≤ 126 ∧ c ≠ 63 then
        match qDecodeBody cs with
        | some t => some (c :: t)
        | none => none
      else none

theorem qDecodeBody_examples :
    qDecodeBody (strLit "a_b") = some (strLit "a b") ∧
      qDecodeBody (strLit "=C3=A9") = some [195, 169] ∧
      qDecodeBody (strLit "a=5Fb=3Fc=3Dd") = some (strLit "a_b?c=d") ∧
      qDecodeBody (strLit "=G1") = none ∧
      qDecodeBody (strLit "=4") = none ∧
      qDecodeBody (qEncodeBody (strLit "a b")) = some (strLit "a b") := by decide

/-- Encoding an ASCII space/visible Q text always produces a body whose
    visible bytes exclude raw `=` except as escape introducer and exclude `_`
    except as space marker (checked via roundtrip examples). -/
theorem qEncodeBody_roundtrip_examples :
    qDecodeBody (qEncodeBody (strLit "hello_world")) = some (strLit "hello_world") ∧
      qDecodeBody (qEncodeBody (strLit "=?UTF-8?Q?x?=")) =
        some (strLit "=?UTF-8?Q?x?=") ∧
      qDecodeBody (qEncodeBody [0, 10, 13, 127]) = some [0, 10, 13, 127] := by decide

end Mime

end XDesign.Stdlib.Net2b
