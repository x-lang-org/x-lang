/-
  XDesign.Stdlib.LangDataMore
  ---------------------------
  Lean 4 models and machine-checked laws for three X standard library
  modules not given dedicated models, in the style of the `Stdlib*More`
  family:

  * `stdlib/core/lang/doclink.x`  (Markdown-style inline span parsing/rendering)
  * `stdlib/core/data/jsonx.x`    (JSON integer-form number predicates)
  * `stdlib/core/lang/memx.x`     (alignment, slice copy/diff/collapse/concat)

  Conventions
  * Text is `List Nat` of character codes (`Str`).
  * Generic slice/memory helpers are modelled over arbitrary `List α` with
    `DecidableEq α` where the source uses `==`/`!=`.
  * Alignment uses `Int` and truncating remainder `Int.tmod`, matching X's
    signed `%` (negative-address behaviour is documented and tested).
  * No Mathlib; every declaration is checked directly by the Lean kernel.
-/
import Init

namespace XDesign.Stdlib.LangDataMore

abbrev Str := List Nat

def cs (s : String) : Str := s.toList.map (fun c => c.toNat)

/-! =========================================================================
    1. doclink (`stdlib/core/lang/doclink.x`)
    ========================================================================= -/

structure DocSpanList where
  kinds : List Nat
  texts : List Str
  urls : List Str
  extra : List Str
  deriving DecidableEq

def docSpanEmpty : DocSpanList := ⟨[], [], [], []⟩

def doclinkSpanList : DocSpanList := docSpanEmpty

def pushSpan (sp : DocSpanList) (kind : Nat) (text url extra : Str) : DocSpanList :=
  { kinds := sp.kinds ++ [kind]
    texts := sp.texts ++ [text]
    urls := sp.urls ++ [url]
    extra := sp.extra ++ [extra] }

def DocSpanList.WellFormed (sp : DocSpanList) : Prop :=
  sp.kinds.length = sp.texts.length ∧
  sp.texts.length = sp.urls.length ∧
  sp.urls.length = sp.extra.length

structure DocSpanLink where
  text : Str
  url : Str
  auto : Bool
  deriving DecidableEq

def doclinkSpanLink (l : DocSpanLink) : DocSpanLink := l

def docConcat : List Str → Str
  | [] => []
  | x :: xs => x ++ docConcat xs

def doclinkSpansText (sp : DocSpanList) : Str := docConcat sp.texts

theorem docSpanEmpty_wellFormed : docSpanEmpty.WellFormed := by
  simp [docSpanEmpty, DocSpanList.WellFormed]

theorem pushSpan_wellFormed (sp : DocSpanList) (h : sp.WellFormed)
    (kind : Nat) (text url extra : Str) :
    (pushSpan sp kind text url extra).WellFormed := by
  rcases sp with ⟨kinds, texts, urls, extras⟩
  change kinds.length = texts.length ∧
    texts.length = urls.length ∧ urls.length = extras.length at h
  rcases h with ⟨h1, h2, h3⟩
  show (kinds ++ [kind]).length = (texts ++ [text]).length ∧
    (texts ++ [text]).length = (urls ++ [url]).length ∧
    (urls ++ [url]).length = (extras ++ [extra]).length
  simp only [List.length_append, List.length_singleton]
  refine ⟨?_, ?_, ?_⟩ <;> omega

theorem docConcat_append_single (xs : List Str) (a : Str) :
    docConcat (xs ++ [a]) = docConcat xs ++ a := by
  induction xs with
  | nil => simp [docConcat]
  | cons x xs ih =>
      simp only [List.cons_append, docConcat, ih, List.append_assoc]

theorem doclinkSpansText_empty : doclinkSpansText docSpanEmpty = [] := rfl

theorem doclinkSpansText_pushSpan (sp : DocSpanList) (kind : Nat)
    (text url extra : Str) :
    doclinkSpansText (pushSpan sp kind text url extra) =
      doclinkSpansText sp ++ text := by
  unfold doclinkSpansText pushSpan
  exact docConcat_append_single sp.texts text

theorem doclink_span_link_id (l : DocSpanLink) : doclinkSpanLink l = l := rfl

theorem doclink_span_list_fields :
    doclinkSpanList.kinds = [] ∧ doclinkSpanList.texts = [] ∧
    doclinkSpanList.urls = [] ∧ doclinkSpanList.extra = [] := by
  simp [doclinkSpanList, docSpanEmpty]

/-- Split `s` at the first character satisfying `stop`; the stop character,
    if any, starts the second component (`doclink_parse_inline` scan loops). -/
def doclinkBreakStop (stop : Nat → Bool) : Str → Str × Str
  | [] => ([], [])
  | c :: cs =>
      if stop c = true then ([], c :: cs)
      else
        let p := doclinkBreakStop stop cs
        (c :: p.1, p.2)

theorem doclinkBreakStop_append (stop : Nat → Bool) (s : Str) :
    (doclinkBreakStop stop s).1 ++ (doclinkBreakStop stop s).2 = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      dsimp only [doclinkBreakStop]
      by_cases h : stop c = true
      · rw [ite_eq_left h]
        simp
      · rw [ite_eq_right h]
        dsimp only
        rw [List.cons_append, ih]

theorem doclinkBreakStop_fst_forall (stop : Nat → Bool) (s : Str) :
    ∀ x ∈ (doclinkBreakStop stop s).1, stop x = false := by
  induction s with
  | nil => intro x hx; simp [doclinkBreakStop] at hx
  | cons c cs ih =>
      intro x hx
      dsimp only [doclinkBreakStop] at hx
      by_cases h : stop c = true
      · rw [ite_eq_left h] at hx
        simp at hx
      · rw [ite_eq_right h] at hx
        dsimp only at hx
        rw [List.mem_cons] at hx
        rcases hx with hxeq | hx
        · rw [hxeq]
          cases hb : stop c with
          | false => rfl
          | true => exact absurd hb h
        · exact ih x hx

theorem doclinkBreakStop_snd (stop : Nat → Bool) (s : Str) :
    (doclinkBreakStop stop s).2 = [] ∨
      ∃ x xs, (doclinkBreakStop stop s).2 = x :: xs ∧ stop x = true := by
  induction s with
  | nil => left; rfl
  | cons c cs ih =>
      dsimp only [doclinkBreakStop]
      by_cases h : stop c = true
      · rw [ite_eq_left h]
        right
        exact ⟨c, cs, rfl, h⟩
      · rw [ite_eq_right h]
        exact ih

def doclinkStarStop (c : Nat) : Bool := c = 42 ∨ c = 10
def doclinkBracketStop (c : Nat) : Bool := c = 93 ∨ c = 10
def doclinkParenStop (c : Nat) : Bool := c = 41 ∨ c = 10
def doclinkSpaceStop (c : Nat) : Bool := c = 32 ∨ c = 10 ∨ c = 9

def doclinkHttpsPrefix : Str := [104, 116, 116, 112, 115, 58, 47, 47]
def doclinkHttpPrefix : Str := [104, 116, 116, 112, 58, 47, 47]

/-- Length of a leading `https://` (8) or `http://` (7) scheme, else 0.
    Equivalent to the source's two bounded slice comparisons at `i`. -/
def doclinkUrlLen (s : Str) : Nat :=
  if s.take 8 = doclinkHttpsPrefix then 8
  else if s.take 7 = doclinkHttpPrefix then 7
  else 0

/-- Italic opener match (`*word*`), returning `(inner, tail)`. -/
def doclinkMatchStar (rest : Str) : Option (Str × Str) :=
  match rest with
  | [] => none
  | r :: _ =>
      if r = 32 then none
      else
        let p := doclinkBreakStop doclinkStarStop rest
        match p.2 with
        | 42 :: tail => if p.1 = [] then none else some (p.1, tail)
        | _ => none

inductive DocBracketMatch where
  | noMatch
  | docLink (label tail : Str)
  | link (label url tail : Str)
  deriving DecidableEq

/-- Bracket construct: `[label](url)`, or fallback doc link `[label]`. -/
def doclinkMatchBracket (rest : Str) : DocBracketMatch :=
  let p := doclinkBreakStop doclinkBracketStop rest
  match p.2 with
  | 93 :: tail =>
      match tail with
      | 40 :: parenRest =>
          let q := doclinkBreakStop doclinkParenStop parenRest
          match q.2 with
          | 41 :: tail2 => DocBracketMatch.link p.1 q.1 tail2
          | _ => DocBracketMatch.docLink p.1 tail
      | _ => DocBracketMatch.docLink p.1 tail
  | _ => DocBracketMatch.noMatch

/-- Auto-URL match at a leading `h`; returns `(url, tail)`. -/
def doclinkMatchUrl (s : Str) : Option (Str × Str) :=
  if doclinkUrlLen s = 0 then none
  else
    let p := doclinkBreakStop doclinkSpaceStop s
    some (p.1, p.2)

def doclinkFlush (pending : Str) (spans : DocSpanList) : DocSpanList :=
  if pending = [] then spans else pushSpan spans 0 pending [] []

def doclinkParseLoop (fuel : Nat) (pending : Str) (text : Str)
    (spans : DocSpanList) : DocSpanList :=
  match fuel with
  | 0 => doclinkFlush pending spans
  | fuel + 1 =>
      match text with
      | [] => doclinkFlush pending spans
      | c :: rest =>
          if c = 42 then
            match doclinkMatchStar rest with
            | some p =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop fuel [] p.2 (pushSpan sp 1 p.1 [] [])
            | none =>
                doclinkParseLoop fuel (pending ++ [c]) rest spans
          else if c = 91 then
            match doclinkMatchBracket rest with
            | DocBracketMatch.link label url tail =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop fuel [] tail (pushSpan sp 2 label url [])
            | DocBracketMatch.docLink label tail =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop fuel [] tail (pushSpan sp 3 label [] label)
            | DocBracketMatch.noMatch =>
                doclinkParseLoop fuel (pending ++ [c]) rest spans
          else if c = 104 then
            match doclinkMatchUrl (c :: rest) with
            | some p =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop fuel [] p.2 (pushSpan sp 2 p.1 p.1 [])
            | none =>
                doclinkParseLoop fuel (pending ++ [c]) rest spans
          else
            doclinkParseLoop fuel (pending ++ [c]) rest spans

def doclinkParseInline (text : Str) : DocSpanList :=
  doclinkParseLoop (text.length + 1) [] text docSpanEmpty

theorem doclinkFlush_wellFormed (pending : Str) (spans : DocSpanList)
    (h : spans.WellFormed) : (doclinkFlush pending spans).WellFormed := by
  unfold doclinkFlush
  by_cases hp : pending = []
  · rw [ite_eq_left hp]
    exact h
  · rw [ite_eq_right hp]
    exact pushSpan_wellFormed spans h 0 pending [] []

theorem doclinkSpansText_flush (pending : Str) (spans : DocSpanList) :
    doclinkSpansText (doclinkFlush pending spans) =
      doclinkSpansText spans ++ pending := by
  unfold doclinkFlush
  by_cases hp : pending = []
  · rw [ite_eq_left hp]
    simp [hp]
  · rw [ite_eq_right hp]
    rw [doclinkSpansText_pushSpan]

theorem doclinkParseLoop_wellFormed :
    ∀ (fuel : Nat) (pending : Str) (text : Str) (spans : DocSpanList),
      spans.WellFormed → (doclinkParseLoop fuel pending text spans).WellFormed := by
  intro fuel
  induction fuel with
  | zero =>
      intro pending text spans h
      simp [doclinkParseLoop]
      exact doclinkFlush_wellFormed pending spans h
  | succ fuel ih =>
      intro pending text spans h
      cases text with
      | nil =>
          simp [doclinkParseLoop]
          exact doclinkFlush_wellFormed pending spans h
      | cons c rest =>
          have hred : doclinkParseLoop (fuel + 1) pending (c :: rest) spans =
              (if c = 42 then
                match doclinkMatchStar rest with
                | some p =>
                    let sp := doclinkFlush pending spans
                    doclinkParseLoop fuel [] p.2 (pushSpan sp 1 p.1 [] [])
                | none =>
                    doclinkParseLoop fuel (pending ++ [c]) rest spans
              else if c = 91 then
                match doclinkMatchBracket rest with
                | DocBracketMatch.link label url tail =>
                    let sp := doclinkFlush pending spans
                    doclinkParseLoop fuel [] tail (pushSpan sp 2 label url [])
                | DocBracketMatch.docLink label tail =>
                    let sp := doclinkFlush pending spans
                    doclinkParseLoop fuel [] tail (pushSpan sp 3 label [] label)
                | DocBracketMatch.noMatch =>
                    doclinkParseLoop fuel (pending ++ [c]) rest spans
              else if c = 104 then
                match doclinkMatchUrl (c :: rest) with
                | some p =>
                    let sp := doclinkFlush pending spans
                    doclinkParseLoop fuel [] p.2 (pushSpan sp 2 p.1 p.1 [])
                | none =>
                    doclinkParseLoop fuel (pending ++ [c]) rest spans
              else
                doclinkParseLoop fuel (pending ++ [c]) rest spans) := rfl
          rw [hred]
          by_cases h42 : c = 42
          · rw [ite_eq_left h42]
            cases hm : doclinkMatchStar rest with
            | none =>
                exact ih (pending ++ [c]) rest spans h
            | some p =>
                rcases p with ⟨inner, tail⟩
                exact ih [] tail (pushSpan (doclinkFlush pending spans) 1 inner [] [])
                  (pushSpan_wellFormed _ (doclinkFlush_wellFormed pending spans h) _ _ _ _)
          · rw [ite_eq_right h42]
            by_cases h91 : c = 91
            · rw [ite_eq_left h91]
              cases hm : doclinkMatchBracket rest with
              | noMatch =>
                  exact ih (pending ++ [c]) rest spans h
              | link label url tail =>
                  exact ih [] tail (pushSpan (doclinkFlush pending spans) 2 label url [])
                    (pushSpan_wellFormed _ (doclinkFlush_wellFormed pending spans h) _ _ _ _)
              | docLink label tail =>
                  exact ih [] tail (pushSpan (doclinkFlush pending spans) 3 label [] label)
                    (pushSpan_wellFormed _ (doclinkFlush_wellFormed pending spans h) _ _ _ _)
            · rw [ite_eq_right h91]
              by_cases h104 : c = 104
              · rw [ite_eq_left h104]
                cases hm : doclinkMatchUrl (c :: rest) with
                | none =>
                    exact ih (pending ++ [c]) rest spans h
                | some p =>
                    rcases p with ⟨url, tail⟩
                    exact ih [] tail (pushSpan (doclinkFlush pending spans) 2 url url [])
                      (pushSpan_wellFormed _ (doclinkFlush_wellFormed pending spans h) _ _ _ _)
              · rw [ite_eq_right h104]
                exact ih (pending ++ [c]) rest spans h

theorem doclinkParseInline_wellFormed (text : Str) :
    (doclinkParseInline text).WellFormed := by
  unfold doclinkParseInline
  exact doclinkParseLoop_wellFormed _ _ _ _ docSpanEmpty_wellFormed

theorem doclinkParseInline_nil :
    doclinkParseInline [] = docSpanEmpty := by
  decide

theorem doclinkParseInline_examples :
    doclinkParseInline (cs "hi") =
      ⟨[0], [cs "hi"], [[]], [[]]⟩ ∧
    doclinkParseInline (cs "a *b*") =
      ⟨[0, 1], [cs "a ", cs "b"], [[], []], [[], []]⟩ ∧
    doclinkParseInline (cs "[txt](url)") =
      ⟨[2], [cs "txt"], [cs "url"], [[]]⟩ ∧
    doclinkParseInline (cs "[fmt.Println]") =
      ⟨[3], [cs "fmt.Println"], [[]], [cs "fmt.Println"]⟩ ∧
    doclinkParseInline (cs "https://a") =
      ⟨[2], [cs "https://a"], [cs "https://a"], [[]]⟩ ∧
    doclinkParseInline (cs "a *b") =
      ⟨[0], [cs "a *b"], [[]], [[]]⟩ ∧
    doclinkParseInline (cs "* x*") =
      ⟨[0], [cs "* x*"], [[]], [[]]⟩ ∧
    doclinkParseInline (cs "**") =
      ⟨[0], [cs "**"], [[]], [[]]⟩ ∧
    doclinkParseInline (cs "[a](b") =
      ⟨[3, 0], [cs "a", cs "(b"], [[], []], [cs "a", []]⟩ ∧
    doclinkParseInline (cs "see https://x/y now") =
      ⟨[0, 2, 0], [cs "see ", cs "https://x/y", cs " now"], [[], cs "https://x/y", []], [[], [], []]⟩ := by
  decide

theorem doclinkParseInline_spansText_examples :
    doclinkSpansText (doclinkParseInline (cs "a *b* [c](u)")) = cs "a b c" ∧
    doclinkSpansText (doclinkParseInline (cs "https://x")) = cs "https://x" ∧
    doclinkSpansText (doclinkParseInline (cs "[pkg.Sym] tail")) = cs "pkg.Sym tail" := by
  decide

theorem doclinkParseLoop_plain (text pending : Str) (spans : DocSpanList)
    (hstar : ∀ c ∈ text, c ≠ 42)
    (hbr : ∀ c ∈ text, c ≠ 91)
    (hurl : ∀ c ∈ text, c ≠ 104) :
    doclinkParseLoop (text.length + 1) pending text spans =
      doclinkFlush (pending ++ text) spans := by
  induction text generalizing pending spans with
  | nil =>
      simp [doclinkParseLoop]
  | cons c rest ih =>
      have hc42 : c ≠ 42 := hstar c (by simp)
      have hc91 : c ≠ 91 := hbr c (by simp)
      have hc104 : c ≠ 104 := hurl c (by simp)
      have hstar' : ∀ x ∈ rest, x ≠ 42 := fun x hx => hstar x (by simp [hx])
      have hbr' : ∀ x ∈ rest, x ≠ 91 := fun x hx => hbr x (by simp [hx])
      have hurl' : ∀ x ∈ rest, x ≠ 104 := fun x hx => hurl x (by simp [hx])
      have hred : doclinkParseLoop (rest.length + 1 + 1) pending (c :: rest) spans =
          (if c = 42 then
            match doclinkMatchStar rest with
            | some p =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop (rest.length + 1) [] p.2 (pushSpan sp 1 p.1 [] [])
            | none =>
                doclinkParseLoop (rest.length + 1) (pending ++ [c]) rest spans
          else if c = 91 then
            match doclinkMatchBracket rest with
            | DocBracketMatch.link label url tail =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop (rest.length + 1) [] tail (pushSpan sp 2 label url [])
            | DocBracketMatch.docLink label tail =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop (rest.length + 1) [] tail (pushSpan sp 3 label [] label)
            | DocBracketMatch.noMatch =>
                doclinkParseLoop (rest.length + 1) (pending ++ [c]) rest spans
          else if c = 104 then
            match doclinkMatchUrl (c :: rest) with
            | some p =>
                let sp := doclinkFlush pending spans
                doclinkParseLoop (rest.length + 1) [] p.2 (pushSpan sp 2 p.1 p.1 [])
            | none =>
                doclinkParseLoop (rest.length + 1) (pending ++ [c]) rest spans
          else
            doclinkParseLoop (rest.length + 1) (pending ++ [c]) rest spans) := rfl
      rw [show (c :: rest).length + 1 = rest.length + 1 + 1 by simp]
      rw [hred]
      have h42r : ¬ (c = 42) := hc42
      have h91r : ¬ (c = 91) := hc91
      have h104r : ¬ (c = 104) := hc104
      rw [ite_eq_right h42r, ite_eq_right h91r, ite_eq_right h104r]
      rw [ih (pending ++ [c]) spans hstar' hbr' hurl']
      have happ : (pending ++ [c]) ++ rest = pending ++ (c :: rest) := by
        rw [List.append_assoc]
        rfl
      rw [happ]

theorem doclinkParseInline_plain (text : Str)
    (hstar : ∀ c ∈ text, c ≠ 42)
    (hbr : ∀ c ∈ text, c ≠ 91)
    (hurl : ∀ c ∈ text, c ≠ 104) :
    doclinkParseInline text = doclinkFlush text docSpanEmpty ∧
    doclinkSpansText (doclinkParseInline text) = text := by
  have hloop := doclinkParseLoop_plain text [] docSpanEmpty hstar hbr hurl
  have hparse : doclinkParseInline text = doclinkFlush text docSpanEmpty := by
    unfold doclinkParseInline
    simpa using hloop
  constructor
  · exact hparse
  · rw [hparse, doclinkSpansText_flush]
    rw [doclinkSpansText_empty]
    simp

/-! =========================================================================
    2. jsonx (`stdlib/core/data/jsonx.x`)
    ========================================================================= -/

def jsonxIsDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

/-- `jsonx_is_number_formatted_like_integer` unsigned part: `"0"` or a
    non-zero digit followed only by digits (`jsonx.x:33-40`). -/
def jsonxUnsignedInteger : Str → Bool
  | [] => false
  | c :: rest =>
      if c = 48 then decide (rest = [])
      else jsonxIsDigit c && rest.all jsonxIsDigit

/-- `jsonx_is_number_formatted_like_integer` (`jsonx.x:15-41`). -/
def jsonxNumberLike : Str → Bool
  | [] => false
  | c :: rest =>
      if c = 45 then jsonxUnsignedInteger rest
      else jsonxUnsignedInteger (c :: rest)

theorem jsonx_is_digit_iff (c : Nat) :
    jsonxIsDigit c = true ↔ 48 ≤ c ∧ c ≤ 57 := by
  unfold jsonxIsDigit
  exact decide_eq_true_iff

theorem jsonx_is_digit_examples :
    jsonxIsDigit 47 = false ∧ jsonxIsDigit 48 = true ∧
    jsonxIsDigit 57 = true ∧ jsonxIsDigit 58 = false ∧
    jsonxIsDigit 0 = false := by decide

theorem jsonx_all_digits_iff (rest : Str) :
    rest.all jsonxIsDigit = true ↔
      ∀ c ∈ rest, 48 ≤ c ∧ c ≤ 57 := by
  rw [List.all_eq_true]
  constructor
  · intro h c hc
    exact (jsonx_is_digit_iff c).mp (h c hc)
  · intro h c hc
    exact (jsonx_is_digit_iff c).mpr (h c hc)

theorem jsonx_unsigned_true_iff (s : Str) :
    jsonxUnsignedInteger s = true ↔
      s = [48] ∨
        ∃ h t, s = h :: t ∧ 49 ≤ h ∧ h ≤ 57 ∧
          ∀ c ∈ t, 48 ≤ c ∧ c ≤ 57 := by
  cases s with
  | nil => simp [jsonxUnsignedInteger]
  | cons c rest =>
      by_cases h0 : c = 48
      · subst c
        cases rest with
        | nil => simp [jsonxUnsignedInteger]
        | cons d ds => simp [jsonxUnsignedInteger]
      · have hstep : jsonxUnsignedInteger (c :: rest) =
            (jsonxIsDigit c && rest.all jsonxIsDigit) := by
          rw [jsonxUnsignedInteger.eq_2, ite_eq_right h0]
        rw [hstep]
        by_cases hd : jsonxIsDigit c = true
        · rw [hd]
          simp only [Bool.true_and]
          rw [jsonx_all_digits_iff]
          constructor
          · intro hall
            right
            refine ⟨c, rest, rfl, ?_, ?_, hall⟩
            · have := (jsonx_is_digit_iff c).mp hd
              omega
            · exact ((jsonx_is_digit_iff c).mp hd).2
          · intro hR
            rcases hR with hnil | ⟨h, t, hs, h1, h2, hall⟩
            · simp at hnil
              exact absurd hnil.1 h0
            · simp only [List.cons.injEq] at hs
              rcases hs with ⟨rfl, rfl⟩
              exact hall
        · have hdf : jsonxIsDigit c = false := by
            cases h : jsonxIsDigit c <;> simp_all
          rw [hdf]
          have hL : (false && rest.all jsonxIsDigit) = true ↔ False := by
            simp
          rw [hL]
          constructor
          · intro hf
            exact False.elim hf
          · intro hR
            rcases hR with hnil | ⟨h, t, hs, h1, h2, hall⟩
            · simp at hnil
              exact absurd hnil.1 h0
            · simp only [List.cons.injEq] at hs
              rcases hs with ⟨rfl, rfl⟩
              have hdig : jsonxIsDigit c = true := by
                rw [jsonx_is_digit_iff]
                omega
              exact absurd hdig hd

theorem jsonx_number_like_true_iff (s : Str) :
    jsonxNumberLike s = true ↔
      s = [48] ∨
        (∃ h t, s = h :: t ∧ 49 ≤ h ∧ h ≤ 57 ∧
          ∀ c ∈ t, 48 ≤ c ∧ c ≤ 57) ∨
        (∃ rest, s = 45 :: rest ∧ jsonxUnsignedInteger rest = true) := by
  cases s with
  | nil => simp [jsonxNumberLike]
  | cons c rest =>
      by_cases h45 : c = 45
      · subst c
        have hstep : jsonxNumberLike (45 :: rest) =
            jsonxUnsignedInteger rest := by
          rw [jsonxNumberLike.eq_2, ite_eq_left rfl]
        rw [hstep]
        constructor
        · intro hu
          right
          right
          exact ⟨rest, rfl, hu⟩
        · intro hR
          rcases hR with hnil | hu | ⟨rest', heq, hu'⟩
          · simp at hnil
          · rcases hu with ⟨h, t, hs, h1, h2, hall⟩
            simp only [List.cons.injEq] at hs
            rcases hs with ⟨rfl, rfl⟩
            omega
          · simp only [List.cons.injEq] at heq
            rcases heq with ⟨_, rfl⟩
            exact hu'
      · have hstep : jsonxNumberLike (c :: rest) =
            jsonxUnsignedInteger (c :: rest) := by
          rw [jsonxNumberLike.eq_2, ite_eq_right h45]
        rw [hstep]
        constructor
        · intro hu
          have hchar := (jsonx_unsigned_true_iff (c :: rest)).mp hu
          rcases hchar with hnil | hpref
          · left
            exact hnil
          · right
            left
            exact hpref
        · intro hR
          rcases hR with hnil | hpref | ⟨rest', heq, hu'⟩
          · exact (jsonx_unsigned_true_iff (c :: rest)).mpr (Or.inl hnil)
          · exact (jsonx_unsigned_true_iff (c :: rest)).mpr (Or.inr hpref)
          · simp only [List.cons.injEq] at heq
            exact absurd heq.1 h45

theorem jsonx_leading_zero_rejected (c : Nat) (rest : Str) :
    jsonxNumberLike (48 :: c :: rest) = false ∧
    jsonxNumberLike (45 :: 48 :: c :: rest) = false := by
  have hzero : jsonxNumberLike (48 :: c :: rest) = false := by
    have h : jsonxUnsignedInteger (48 :: c :: rest) = false := by
      rw [jsonxUnsignedInteger.eq_2, ite_eq_left rfl]
      have hne : (c :: rest) ≠ [] := by simp
      simp [hne]
    rw [jsonxNumberLike.eq_2, ite_eq_right (by decide : ¬ (48 = 45))]
    exact h
  constructor
  · exact hzero
  · rw [jsonxNumberLike.eq_2, ite_eq_left rfl]
    exact hzero

theorem jsonx_plus_and_bare_minus_rejected :
    (∀ rest : Str, jsonxNumberLike (43 :: rest) = false) ∧
    jsonxNumberLike [45] = false := by
  constructor
  · intro rest
    have h : jsonxIsDigit 43 = false := by decide
    rw [jsonxNumberLike.eq_2, ite_eq_right (by decide : ¬ (43 = 45))]
    rw [jsonxUnsignedInteger.eq_2, ite_eq_right (by decide : ¬ (43 = 48))]
    simp [h]
  · decide

theorem jsonx_number_examples :
    jsonxNumberLike (cs "0") = true ∧
    jsonxNumberLike (cs "-0") = true ∧
    jsonxNumberLike (cs "7") = true ∧
    jsonxNumberLike (cs "-42") = true ∧
    jsonxNumberLike (cs "1234567890") = true ∧
    jsonxNumberLike (cs "") = false ∧
    jsonxNumberLike (cs "00") = false ∧
    jsonxNumberLike (cs "01") = false ∧
    jsonxNumberLike (cs "-01") = false ∧
    jsonxNumberLike (cs "-") = false ∧
    jsonxNumberLike (cs "+1") = false ∧
    jsonxNumberLike (cs "1.0") = false ∧
    jsonxNumberLike (cs "1e3") = false ∧
    jsonxNumberLike (cs " 1") = false := by decide

/-! =========================================================================
    3. memx (`stdlib/core/lang/memx.x`)
    ========================================================================= -/

def memxAlignBackward (address alignment : Int) : Int :=
  if alignment ≤ 0 then address
  else address - address.tmod alignment

def memxAlignForward (address alignment : Int) : Int :=
  if alignment ≤ 0 then address
  else
    let remainder := address.tmod alignment
    if remainder = 0 then address
    else address + (alignment - remainder)

def memxAlignBackwardAnyAlign (address alignment : Int) : Int :=
  memxAlignBackward address alignment

def memxAlignForwardAnyAlign (address alignment : Int) : Int :=
  memxAlignForward address alignment

theorem memx_align_basic (address alignment : Int) :
    (alignment ≤ 0 → memxAlignBackward address alignment = address) ∧
    (alignment ≤ 0 → memxAlignForward address alignment = address) ∧
    memxAlignBackwardAnyAlign address alignment =
      memxAlignBackward address alignment ∧
    memxAlignForwardAnyAlign address alignment =
      memxAlignForward address alignment := by
  constructor
  · intro h
    unfold memxAlignBackward
    rw [ite_eq_left h]
  constructor
  · intro h
    unfold memxAlignForward
    rw [ite_eq_left h]
  constructor
  · rfl
  · rfl

theorem memx_align_tmod_zero (address alignment : Int) (hpos : 0 < alignment) :
    (memxAlignForward address alignment).tmod alignment = 0 ∧
    (memxAlignBackward address alignment).tmod alignment = 0 := by
  have hnot : ¬ alignment ≤ 0 := by omega
  have hq := Int.tmod_add_mul_tdiv address alignment
  constructor
  · have hf : memxAlignForward address alignment =
        (if address.tmod alignment = 0 then address
         else address + (alignment - address.tmod alignment)) := by
      unfold memxAlignForward
      rw [ite_eq_right hnot]
    rw [hf]
    by_cases hr : address.tmod alignment = 0
    · rw [ite_eq_left hr]
      exact hr
    · rw [ite_eq_right hr]
      have hres : address + (alignment - address.tmod alignment) =
          alignment * (address.tdiv alignment + 1) := by
        rw [Int.mul_add, Int.mul_one]
        omega
      rw [hres, Int.mul_tmod_right]
  · have hb : memxAlignBackward address alignment =
        address - address.tmod alignment := by
      unfold memxAlignBackward
      rw [ite_eq_right hnot]
    rw [hb]
    have hres : address - address.tmod alignment =
        alignment * address.tdiv alignment := by
      omega
    rw [hres, Int.mul_tmod_right]

theorem memx_align_idempotent (address alignment : Int) (hpos : 0 < alignment) :
    memxAlignForward (memxAlignForward address alignment) alignment =
      memxAlignForward address alignment ∧
    memxAlignBackward (memxAlignBackward address alignment) alignment =
      memxAlignBackward address alignment := by
  have hz := memx_align_tmod_zero address alignment hpos
  have hnot : ¬ alignment ≤ 0 := by omega
  constructor
  · have hfd : ∀ x : Int, memxAlignForward x alignment =
        (if x.tmod alignment = 0 then x
         else x + (alignment - x.tmod alignment)) := by
      intro x
      unfold memxAlignForward
      rw [ite_eq_right hnot]
    rw [hfd (memxAlignForward address alignment), hz.1, ite_eq_left rfl]
  · have hbd : ∀ x : Int, memxAlignBackward x alignment =
        x - x.tmod alignment := by
      intro x
      unfold memxAlignBackward
      rw [ite_eq_right hnot]
    rw [hbd (memxAlignBackward address alignment), hz.2]
    simp

theorem memx_align_bounds (address alignment : Int) (hpos : 0 < alignment) :
    address ≤ memxAlignForward address alignment ∧
    (0 ≤ address → memxAlignBackward address alignment ≤ address) := by
  have hnot : ¬ alignment ≤ 0 := by omega
  constructor
  · unfold memxAlignForward
    rw [ite_eq_right hnot]
    dsimp only
    by_cases hr : address.tmod alignment = 0
    · rw [ite_eq_left hr]
      omega
    · rw [ite_eq_right hr]
      have hlt := Int.tmod_lt_of_pos address hpos
      omega
  · intro ha
    unfold memxAlignBackward
    rw [ite_eq_right hnot]
    have hnn := Int.tmod_nonneg alignment ha
    omega

def memxPow2Nat : Nat → Int
  | 0 => 1
  | n + 1 => 2 * memxPow2Nat n

def memxPow2 (exponent : Int) : Int :=
  if exponent ≤ 0 then 1 else memxPow2Nat exponent.toNat

theorem memx_pow2_laws :
    (∀ exponent : Int, exponent ≤ 0 → memxPow2 exponent = 1) ∧
    (∀ exponent : Int, 0 < memxPow2 exponent) ∧
    (∀ n : Nat, memxPow2Nat (n + 1) = 2 * memxPow2Nat n) ∧
    (memxPow2 0 = 1 ∧ memxPow2 (-3) = 1 ∧ memxPow2 1 = 2 ∧
      memxPow2 2 = 4 ∧ memxPow2 10 = 1024) := by
  have hposNat : ∀ n : Nat, 0 < memxPow2Nat n := by
    intro n
    induction n with
    | zero => simp [memxPow2Nat]
    | succ n ih => simp only [memxPow2Nat]; omega
  constructor
  · intro e he
    unfold memxPow2
    rw [ite_eq_left he]
  constructor
  · intro e
    unfold memxPow2
    by_cases he : e ≤ 0
    · rw [ite_eq_left he]
      decide
    · rw [ite_eq_right he]
      exact hposNat e.toNat
  constructor
  · intro n
    rfl
  · decide

def memxAlignForwardLog2 (address log2Alignment : Int) : Int :=
  if log2Alignment ≤ 0 then address
  else memxAlignForward address (memxPow2 log2Alignment)

def memxAlignBackwardLog2 (address log2Alignment : Int) : Int :=
  if log2Alignment ≤ 0 then address
  else memxAlignBackward address (memxPow2 log2Alignment)

theorem memx_align_log2_nonpos (address log2Alignment : Int)
    (h : log2Alignment ≤ 0) :
    memxAlignForwardLog2 address log2Alignment = address ∧
    memxAlignBackwardLog2 address log2Alignment = address := by
  constructor
  · unfold memxAlignForwardLog2
    rw [ite_eq_left h]
  · unfold memxAlignBackwardLog2
    rw [ite_eq_left h]

def memxAlignPointer (address alignment : Int) : Option Int :=
  if alignment ≤ 0 then none
  else some (memxAlignForward address alignment)

theorem memx_align_pointer_cases (address alignment : Int) :
    (alignment ≤ 0 → memxAlignPointer address alignment = none) ∧
    (0 < alignment → memxAlignPointer address alignment =
      some (memxAlignForward address alignment)) := by
  constructor
  · intro h
    unfold memxAlignPointer
    rw [ite_eq_left h]
  · intro hpos
    have hnot : ¬ alignment ≤ 0 := by omega
    unfold memxAlignPointer
    rw [ite_eq_right hnot]

theorem memx_align_examples :
    memxAlignForward 9 8 = 16 ∧
    memxAlignForward 16 8 = 16 ∧
    memxAlignForward 0 8 = 0 ∧
    memxAlignForward 7 0 = 7 ∧
    memxAlignBackward 9 8 = 8 ∧
    memxAlignBackward 17 8 = 16 ∧
    memxAlignBackward 7 0 = 7 ∧
    memxAlignForward 9 (-1) = 9 ∧
    memxAlignForwardLog2 9 3 = 16 ∧
    memxAlignBackwardLog2 9 3 = 8 ∧
    memxAlignForwardLog2 9 0 = 9 ∧
    memxAlignBackwardLog2 9 (-1) = 9 ∧
    memxAlignPointer 9 8 = some 16 ∧
    memxAlignPointer 9 0 = none ∧
    memxAlignForward (-9) 8 = 0 ∧
    memxAlignForward (-1) 16 = 16 ∧
    memxAlignBackward (-9) 8 = -8 := by
  decide

def memxCopyForwards {α : Type} (dest source : List α) : List α :=
  let count := Nat.min dest.length source.length
  source.take count ++ dest.drop count

def memxCopyBackwards {α : Type} (dest source : List α) : List α :=
  let count := Nat.min dest.length source.length
  source.take count ++ dest.drop count

theorem memx_copy_laws {α : Type} (dest source : List α) :
    (memxCopyForwards dest source).length = dest.length ∧
    (memxCopyBackwards dest source).length = dest.length ∧
    memxCopyBackwards dest source = memxCopyForwards dest source ∧
    (memxCopyForwards dest source).take
        (Nat.min dest.length source.length) =
      source.take (Nat.min dest.length source.length) ∧
    (memxCopyForwards dest source).drop
        (Nat.min dest.length source.length) =
      dest.drop (Nat.min dest.length source.length) ∧
    memxCopyForwards [] source = [] ∧
    memxCopyForwards dest [] = dest := by
  have hlen : ∀ (d s : List α),
      (s.take (Nat.min d.length s.length) ++
        d.drop (Nat.min d.length s.length)).length = d.length := by
    intro d s
    rw [List.length_append, List.length_take, List.length_drop]
    have hleS : Nat.min d.length s.length ≤ s.length := Nat.min_le_right _ _
    have hleD : Nat.min d.length s.length ≤ d.length := Nat.min_le_left _ _
    simp only [Nat.min_eq_left hleS]
    omega
  have hpref : ∀ (d s : List α),
      (s.take (Nat.min d.length s.length)).length =
        Nat.min d.length s.length := by
    intro d s
    rw [List.length_take]
    have hleS : Nat.min d.length s.length ≤ s.length := Nat.min_le_right _ _
    exact Nat.min_eq_left hleS
  constructor
  · unfold memxCopyForwards
    dsimp only
    exact hlen dest source
  constructor
  · unfold memxCopyBackwards
    dsimp only
    exact hlen dest source
  constructor
  · rfl
  constructor
  · unfold memxCopyForwards
    dsimp only
    have hlen' := hpref dest source
    have htake := List.take_left (l₁ := source.take (Nat.min dest.length source.length))
      (l₂ := dest.drop (Nat.min dest.length source.length))
    rwa [hlen'] at htake
  constructor
  · unfold memxCopyForwards
    dsimp only
    have hlen' := hpref dest source
    have hdrop := List.drop_left (l₁ := source.take (Nat.min dest.length source.length))
      (l₂ := dest.drop (Nat.min dest.length source.length))
    rwa [hlen'] at hdrop
  constructor
  · simp [memxCopyForwards]
  · simp [memxCopyForwards]

theorem memx_copy_examples :
    memxCopyForwards [1, 2, 3] [9, 8] = [9, 8, 3] ∧
    memxCopyForwards [1] ([9, 8] : List Int) = [9] ∧
    memxCopyBackwards [1, 2, 3] [9, 8] = [9, 8, 3] ∧
    memxCopyBackwards ([] : List Int) [9] = [] ∧
    memxCopyForwards ([] : List Int) [9, 8] = [] ∧
    memxCopyForwards [1, 2] ([] : List Int) = [1, 2] := by
  decide

def memxFindDiffAux {α : Type} [DecidableEq α] (i : Nat) :
    List α → List α → Option Nat
  | [], _ => none
  | _ :: _, [] => none
  | a :: as, b :: bs =>
      if a = b then memxFindDiffAux (i + 1) as bs else some i

def memxFindDiff {α : Type} [DecidableEq α] (first second : List α) : Option Nat :=
  match memxFindDiffAux 0 first second with
  | some i => some i
  | none =>
      if first.length = second.length then none
      else some (Nat.min first.length second.length)

theorem memx_find_diff_spec {α : Type} [DecidableEq α] :
    (∀ first second : List α, memxFindDiff first second = none ↔ first = second) ∧
    (∀ (first second : List α) (i : Nat),
      memxFindDiff first second = some i →
        i ≤ Nat.min first.length second.length ∧
        ∀ j < i, first[j]? = second[j]?) := by
  have aux_none : ∀ (i : Nat) (as bs : List α),
      memxFindDiffAux i as bs = none ↔
        ∀ j < Nat.min as.length bs.length, as[j]? = bs[j]? := by
    intro i as
    revert i
    induction as with
    | nil =>
        intro i bs
        simp [memxFindDiffAux]
    | cons a as' ih =>
        intro i bs
        cases bs with
        | nil => simp [memxFindDiffAux]
        | cons b bs' =>
            simp only [memxFindDiffAux]
            by_cases hab : a = b
            · rw [ite_eq_left hab]
              rw [ih (i + 1) bs']
              have hmin : Nat.min (a :: as').length (b :: bs').length =
                  Nat.min as'.length bs'.length + 1 := by
                simp [Nat.succ_min_succ]
              constructor
              · intro h j hj
                cases j with
                | zero => simp [hab]
                | succ k =>
                    rw [hmin] at hj
                    have hk : k < Nat.min as'.length bs'.length := by omega
                    simpa using h k hk
              · intro h k hk
                have hj : k + 1 <
                    Nat.min (a :: as').length (b :: bs').length := by
                  rw [hmin]
                  omega
                simpa using h (k + 1) hj
            · rw [ite_eq_right hab]
              constructor
              · intro h
                simp at h
              · intro h
                have hj0 : 0 <
                    Nat.min (a :: as').length (b :: bs').length := by
                  rw [Nat.lt_min]
                  constructor <;> simp
                have h0 := h 0 hj0
                simp only [List.getElem?_cons_zero] at h0
                exact False.elim (hab (Option.some.inj h0))
  have aux_some : ∀ (i : Nat) (as bs : List α) (k : Nat),
      memxFindDiffAux i as bs = some k →
        i ≤ k ∧ ∃ j, k = i + j ∧
          j < Nat.min as.length bs.length ∧
          as[j]? ≠ bs[j]? ∧ ∀ t < j, as[t]? = bs[t]? := by
    intro i as
    revert i
    induction as with
    | nil =>
        intro i bs k h
        simp [memxFindDiffAux] at h
    | cons a as' ih =>
        intro i bs k h
        cases bs with
        | nil => simp [memxFindDiffAux] at h
        | cons b bs' =>
            simp only [memxFindDiffAux] at h
            by_cases hab : a = b
            · rw [ite_eq_left hab] at h
              obtain ⟨hik, j, hk, hjmin, hne, hpre⟩ :=
                ih (i + 1) bs' k h
              refine ⟨?_, j + 1, ?_, ?_, ?_, ?_⟩
              · omega
              · omega
              · have hmin : Nat.min (a :: as').length (b :: bs').length =
                    Nat.min as'.length bs'.length + 1 := by
                  simp [Nat.succ_min_succ]
                rw [hmin]
                omega
              · simp only [List.getElem?_cons_succ]
                exact hne
              · intro t ht
                cases t with
                | zero => simp [hab]
                | succ u =>
                    have hu : u < j := by omega
                    simp only [List.getElem?_cons_succ]
                    exact hpre u hu
            · rw [ite_eq_right hab] at h
              simp only [Option.some.injEq] at h
              subst k
              refine ⟨Nat.le_refl i, 0, ?_, ?_, ?_, ?_⟩
              · omega
              · rw [Nat.lt_min]
                constructor <;> simp
              · simp only [List.getElem?_cons_zero]
                intro heq
                exact hab (Option.some.inj heq)
              · intro t ht
                omega
  constructor
  · intro first second
    unfold memxFindDiff
    cases ha : memxFindDiffAux 0 first second with
    | some k =>
        simp only [reduceCtorEq, false_iff]
        intro heq
        subst second
        obtain ⟨_, j, _, _, hne, _⟩ :=
          aux_some 0 first first k ha
        exact hne rfl
    | none =>
        by_cases hlen : first.length = second.length
        · rw [ite_eq_left hlen]
          simp only [true_iff]
          apply List.ext_getElem?
          intro j
          by_cases hj : j < first.length
          · have hpre := (aux_none 0 first second).mp ha
            have hmin : Nat.min first.length second.length = first.length :=
              Nat.min_eq_left (by omega)
            have h := hpre j (by rw [hmin]; exact hj)
            exact h
          · have h1 : first.length ≤ j := by omega
            have h2 : second.length ≤ j := by omega
            rw [List.getElem?_eq_none_iff.mpr h1,
              List.getElem?_eq_none_iff.mpr h2]
        · rw [ite_eq_right hlen]
          simp only [reduceCtorEq, false_iff]
          intro heq
          subst second
          exact hlen rfl
  · intro first second i h
    unfold memxFindDiff at h
    cases ha : memxFindDiffAux 0 first second with
    | some k =>
        rw [ha] at h
        simp only [Option.some.injEq] at h
        subst i
        obtain ⟨_, j, hk, hjmin, hne, hpre⟩ :=
          aux_some 0 first second k ha
        have hkj : k = j := by omega
        constructor
        · omega
        · intro t ht
          have ht' : t < j := by omega
          exact hpre t ht'
    | none =>
        rw [ha] at h
        by_cases hlen : first.length = second.length
        · rw [ite_eq_left hlen] at h
          simp at h
        · rw [ite_eq_right hlen] at h
          simp only [Option.some.injEq] at h
          subst i
          have hpre := (aux_none 0 first second).mp ha
          constructor
          · exact Nat.le_refl _
          · intro t ht
            exact hpre t ht

theorem memx_find_diff_examples :
    memxFindDiff [1, 2, 3] [1, 9, 3] = some 1 ∧
    memxFindDiff [1, 2] [1, 2, 3] = some 2 ∧
    memxFindDiff [1, 2, 3] [1, 2] = some 2 ∧
    memxFindDiff [] [1] = some 0 ∧
    memxFindDiff [1] [] = some 0 ∧
    memxFindDiff [1, 2] [1, 2] = none ∧
    memxFindDiff ([] : List Int) [] = none := by
  decide

def memxCollapseStep {α : Type} [DecidableEq α] (element : α)
    (out : List α) (x : α) : List α :=
  if x = element ∧ out.getLast? = some element then out else out ++ [x]

def memxCollapseRepeats {α : Type} [DecidableEq α]
    (items : List α) (element : α) : List α :=
  items.foldl (memxCollapseStep element) []

theorem memx_collapse_repeats_laws {α : Type} [DecidableEq α] (element : α) :
    (∀ items : List α,
      (memxCollapseRepeats items element).length ≤ items.length) ∧
    (∀ (items : List α) (x : α),
      x ∈ memxCollapseRepeats items element ↔ x ∈ items) ∧
    (∀ items : List α,
      (∀ x ∈ items, x ≠ element) →
        memxCollapseRepeats items element = items) := by
  have hlen : ∀ (items out : List α),
      (items.foldl (memxCollapseStep element) out).length ≤
        out.length + items.length := by
    intro items
    induction items with
    | nil =>
        intro out
        simp [List.foldl]
    | cons x xs ih =>
        intro out
        have hfold : (x :: xs).foldl (memxCollapseStep element) out =
            xs.foldl (memxCollapseStep element)
              (memxCollapseStep element out x) := rfl
        rw [hfold]
        have hstep : (memxCollapseStep element out x).length ≤
            out.length + 1 := by
          unfold memxCollapseStep
          by_cases hc : x = element ∧ out.getLast? = some element
          · rw [ite_eq_left hc]
            omega
          · rw [ite_eq_right hc]
            simp only [List.length_append, List.length_singleton]
            omega
        have hrec := ih (memxCollapseStep element out x)
        simp only [List.length_cons] at hrec ⊢
        omega
  have hmem : ∀ (items out : List α) (y : α),
      y ∈ items.foldl (memxCollapseStep element) out ↔
        y ∈ out ∨ y ∈ items := by
    intro items
    induction items with
    | nil =>
        intro out y
        simp [List.foldl]
    | cons x xs ih =>
        intro out y
        have hfold : (x :: xs).foldl (memxCollapseStep element) out =
            xs.foldl (memxCollapseStep element)
              (memxCollapseStep element out x) := rfl
        rw [hfold, ih]
        have hstep : y ∈ memxCollapseStep element out x ↔
            y ∈ out ∨ y = x := by
          unfold memxCollapseStep
          by_cases hc : x = element ∧ out.getLast? = some element
          · rw [ite_eq_left hc]
            constructor
            · intro hy
              left; exact hy
            · intro hy
              rcases hy with hy | rfl
              · exact hy
              · have hlast : element ∈ out := by
                  have hll := List.getLast?_eq_some_iff.mp hc.2
                  rcases hll with ⟨ys, hys⟩
                  rw [hys]
                  simp
                rw [hc.1]
                exact hlast
          · rw [ite_eq_right hc]
            simp only [List.mem_append, List.mem_singleton]
        rw [hstep]
        constructor
        · intro hy
          rcases hy with hy | hyxs
          · rcases hy with hyo | hyx
            · left; exact hyo
            · right
              rw [List.mem_cons]
              left; exact hyx
          · right
            rw [List.mem_cons]
            right; exact hyxs
        · intro hy
          rcases hy with hyo | hcons
          · left; left; exact hyo
          · rw [List.mem_cons] at hcons
            rcases hcons with hyx | hyxs
            · left; right; exact hyx
            · right; exact hyxs
  have hno : ∀ (items out : List α),
      (∀ x ∈ items, x ≠ element) →
        items.foldl (memxCollapseStep element) out = out ++ items := by
    intro items
    induction items with
    | nil =>
        intro out _
        simp [List.foldl]
    | cons x xs ih =>
        intro out h
        have hx : x ≠ element := h x (by simp)
        have hxs : ∀ y ∈ xs, y ≠ element :=
          fun y hy => h y (by simp [hy])
        have hfold : (x :: xs).foldl (memxCollapseStep element) out =
            xs.foldl (memxCollapseStep element)
              (memxCollapseStep element out x) := rfl
        rw [hfold]
        have hstep : memxCollapseStep element out x = out ++ [x] := by
          unfold memxCollapseStep
          have hcond : ¬ (x = element ∧ out.getLast? = some element) := by
            intro hc
            exact hx hc.1
          rw [ite_eq_right hcond]
        rw [hstep, ih (out ++ [x]) hxs]
        rw [List.append_assoc]
        rfl
  constructor
  · intro items
    have h := hlen items []
    simpa [memxCollapseRepeats] using h
  constructor
  · intro items x
    have h := hmem items [] x
    simpa [memxCollapseRepeats] using h
  · intro items h
    have h' := hno items [] h
    simpa [memxCollapseRepeats] using h'

theorem memx_collapse_repeats_examples :
    memxCollapseRepeats [1, 1, 2, 1, 1, 1, 3] 1 = [1, 2, 1, 3] ∧
    memxCollapseRepeats [1, 1, 1] 1 = [1] ∧
    memxCollapseRepeats [2, 2, 2] 1 = [2, 2, 2] ∧
    memxCollapseRepeats ([] : List Int) 1 = [] ∧
    memxCollapseRepeats [1, 2, 1, 1] 1 = [1, 2, 1] := by
  decide

def memxMatchesAt (haystack needle : List Int) (i : Nat) : Bool :=
  decide ((haystack.drop i).take needle.length = needle)

def memxSearchLoop (haystack needle : List Int) (expectedCount found : Int) :
    Nat → Nat → Bool
  | 0, _ => false
  | fuel + 1, i =>
      if i + needle.length ≤ haystack.length then
        if memxMatchesAt haystack needle i then
          if expectedCount ≤ found + 1 then true
          else memxSearchLoop haystack needle expectedCount (found + 1)
            fuel (i + needle.length)
        else memxSearchLoop haystack needle expectedCount found fuel (i + 1)
      else false

def memxContainsAtLeastIntegers (haystack : List Int) (expectedCount : Int)
    (needle : List Int) : Bool :=
  if expectedCount ≤ 0 then true
  else if needle.length = 0 then true
  else memxSearchLoop haystack needle expectedCount 0 (haystack.length + 1) 0

theorem memx_contains_at_least_simple :
    (∀ (haystack needle : List Int) (expectedCount : Int),
      expectedCount ≤ 0 →
      memxContainsAtLeastIntegers haystack expectedCount needle = true) ∧
    (∀ (haystack : List Int) (expectedCount : Int),
      memxContainsAtLeastIntegers haystack expectedCount [] = true) ∧
    (∀ (haystack needle : List Int) (expectedCount : Int),
      0 < expectedCount → needle ≠ [] →
      haystack.length < needle.length →
      memxContainsAtLeastIntegers haystack expectedCount needle = false) := by
  constructor
  · intro haystack needle expectedCount h
    unfold memxContainsAtLeastIntegers
    rw [ite_eq_left h]
  constructor
  · intro haystack expectedCount
    unfold memxContainsAtLeastIntegers
    by_cases h : expectedCount ≤ 0
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      simp
  · intro haystack needle expectedCount hpos hne hlong
    unfold memxContainsAtLeastIntegers
    have hnot : ¬ expectedCount ≤ 0 := by omega
    rw [ite_eq_right hnot]
    have hn0 : needle.length ≠ 0 := by
      intro hlen
      exact hne (List.length_eq_zero_iff.mp hlen)
    rw [ite_eq_right hn0]
    have hcond : ¬ (0 + needle.length ≤ haystack.length) := by omega
    simp only [memxSearchLoop]
    rw [ite_eq_right hcond]

theorem memx_contains_at_least_examples :
    memxContainsAtLeastIntegers [1, 2, 1, 2] 2 [1, 2] = true ∧
    memxContainsAtLeastIntegers [1, 2, 1, 2] 3 [1, 2] = false ∧
    memxContainsAtLeastIntegers [1, 2, 1, 2] 1 [2, 1] = true ∧
    memxContainsAtLeastIntegers [1, 1, 1] 2 [1, 1] = false ∧
    memxContainsAtLeastIntegers [1, 1, 1] 1 [1, 1] = true ∧
    memxContainsAtLeastIntegers [1, 2] 5 [] = true ∧
    memxContainsAtLeastIntegers [1, 2] 0 [9] = true ∧
    memxContainsAtLeastIntegers [1, 2] 1 [9, 8, 7] = false ∧
    memxContainsAtLeastIntegers [] 1 [1] = false := by
  decide

def memxConcatSlices {α : Type} : List (List α) → List α
  | [] => []
  | s :: rest => s ++ memxConcatSlices rest

def memxSliceLenSum {α : Type} : List (List α) → Nat
  | [] => 0
  | s :: rest => s.length + memxSliceLenSum rest

def memxConcatWithSentinel {α : Type} (slices : List (List α))
    (sentinel : α) : List α :=
  memxConcatSlices slices ++ [sentinel]

theorem memx_concat_with_sentinel_laws {α : Type}
    (slices : List (List α)) (sentinel : α) :
    (memxConcatWithSentinel slices sentinel).length =
      memxSliceLenSum slices + 1 ∧
    sentinel ∈ memxConcatWithSentinel slices sentinel ∧
    (∀ x : α, x ∈ memxConcatWithSentinel slices sentinel ↔
      x = sentinel ∨ ∃ part ∈ slices, x ∈ part) := by
  have hlen : ∀ (sl : List (List α)),
      (memxConcatSlices sl).length = memxSliceLenSum sl := by
    intro sl
    induction sl with
    | nil => rfl
    | cons s rest ih =>
        simp only [memxConcatSlices, memxSliceLenSum, List.length_append, ih]
  have hmem : ∀ (sl : List (List α)) (x : α),
      x ∈ memxConcatSlices sl ↔ ∃ part ∈ sl, x ∈ part := by
    intro sl
    induction sl with
    | nil =>
        intro x
        simp [memxConcatSlices]
    | cons s rest ih =>
        intro x
        have hstep : x ∈ memxConcatSlices (s :: rest) ↔
            x ∈ s ∨ x ∈ memxConcatSlices rest := by
          simp only [memxConcatSlices, List.mem_append]
        rw [hstep, ih]
        constructor
        · intro h
          rcases h with hx | ⟨part, hmem, hpx⟩
          · exact ⟨s, by simp, hx⟩
          · exact ⟨part, by simp [hmem], hpx⟩
        · intro h
          rcases h with ⟨part, hpmem, hpx⟩
          rw [List.mem_cons] at hpmem
          rcases hpmem with rfl | hpmem
          · left; exact hpx
          · right; exact ⟨part, hpmem, hpx⟩
  constructor
  · unfold memxConcatWithSentinel
    rw [List.length_append, hlen slices]
    simp
  constructor
  · unfold memxConcatWithSentinel
    simp
  · intro x
    unfold memxConcatWithSentinel
    rw [List.mem_append, hmem slices x]
    simp [or_comm]

theorem memx_concat_with_sentinel_examples :
    memxConcatWithSentinel [[1, 2], [3], [], []] 9 = [1, 2, 3, 9] ∧
    memxConcatWithSentinel ([] : List (List Int)) 9 = [9] ∧
    memxSliceLenSum ([[1, 2], [3]] : List (List Int)) = 3 := by
  decide

def memxIsValidAlign (alignment : Int) : Bool :=
  if alignment ≤ 0 then false
  else decide (Nat.land alignment.toNat (alignment.toNat - 1) = 0)

def memxIsAligned (address alignment : Int) : Bool :=
  if memxIsValidAlign alignment = false then false
  else decide (address.tmod alignment = 0)

theorem memx_valid_align_and_aligned_iff :
    (∀ alignment : Int, alignment ≤ 0 → memxIsValidAlign alignment = false) ∧
    (∀ alignment : Int, memxIsValidAlign alignment = true ↔
      0 < alignment ∧ Nat.land alignment.toNat (alignment.toNat - 1) = 0) ∧
    (∀ address alignment : Int, memxIsAligned address alignment = true ↔
      memxIsValidAlign alignment = true ∧ address.tmod alignment = 0) := by
  constructor
  · intro alignment h
    unfold memxIsValidAlign
    rw [ite_eq_left h]
  constructor
  · intro alignment
    unfold memxIsValidAlign
    by_cases h : alignment ≤ 0
    · rw [ite_eq_left h]
      constructor
      · intro hf
        simp at hf
      · intro hr
        omega
    · rw [ite_eq_right h]
      have hpos : 0 < alignment := by omega
      rw [decide_eq_true_iff]
      constructor
      · intro hp
        exact ⟨hpos, hp⟩
      · intro hp
        exact hp.2
  · intro address alignment
    unfold memxIsAligned
    by_cases hv : memxIsValidAlign alignment = false
    · rw [ite_eq_left hv]
      constructor
      · intro hf
        simp at hf
      · intro h
        have htrue : memxIsValidAlign alignment = true := h.1
        rw [hv] at htrue
        simp at htrue
    · rw [ite_eq_right hv]
      have htrue : memxIsValidAlign alignment = true := by
        cases hb : memxIsValidAlign alignment with
        | true => rfl
        | false => exact absurd hb hv
      rw [decide_eq_true_iff]
      constructor
      · intro hr
        exact ⟨htrue, hr⟩
      · intro h
        exact h.2

theorem memx_valid_aligned_examples :
    memxIsValidAlign 1 = true ∧ memxIsValidAlign 2 = true ∧
    memxIsValidAlign 4 = true ∧ memxIsValidAlign 8 = true ∧
    memxIsValidAlign 64 = true ∧ memxIsValidAlign 0 = false ∧
    memxIsValidAlign (-1) = false ∧ memxIsValidAlign 3 = false ∧
    memxIsValidAlign 6 = false ∧ memxIsValidAlign 12 = false ∧
    memxIsAligned 16 8 = true ∧ memxIsAligned 17 8 = false ∧
    memxIsAligned 0 8 = true ∧ memxIsAligned 8 4 = true ∧
    memxIsAligned 16 3 = false ∧ memxIsAligned 16 0 = false ∧
    memxIsAligned 16 (-8) = false := by
  decide

def memxAlignOfLoopNat (size : Nat) : Nat → Nat → Nat
  | value, 0 => value
  | value, fuel + 1 =>
      if value < size then memxAlignOfLoopNat size (value * 2) fuel else value

def memxAlignmentOf (size : Int) : Int :=
  if size ≤ 1 then 1
  else (memxAlignOfLoopNat size.toNat 1 (size.toNat + 1) : Int)

theorem memx_alignment_of_laws :
    (∀ (size : Nat) (value fuel : Nat),
      size ≤ value * 2 ^ fuel →
        size ≤ memxAlignOfLoopNat size value fuel) ∧
    (∀ size : Int, size ≤ 1 → memxAlignmentOf size = 1) ∧
    (∀ size : Int, 2 ≤ size → size ≤ memxAlignmentOf size) ∧
    (memxAlignmentOf (-4) = 1 ∧ memxAlignmentOf 0 = 1 ∧
      memxAlignmentOf 1 = 1 ∧ memxAlignmentOf 2 = 2 ∧
      memxAlignmentOf 3 = 4 ∧ memxAlignmentOf 5 = 8 ∧
      memxAlignmentOf 8 = 8 ∧ memxAlignmentOf 9 = 16 ∧
      memxAlignmentOf 17 = 32) := by
  have hloop : ∀ (size : Nat) (value fuel : Nat),
      size ≤ value * 2 ^ fuel →
        size ≤ memxAlignOfLoopNat size value fuel := by
    intro size value fuel
    induction fuel generalizing value with
    | zero =>
        intro h
        simp only [memxAlignOfLoopNat] at h ⊢
        simpa using h
    | succ fuel ih =>
        intro h
        simp only [memxAlignOfLoopNat]
        by_cases hv : value < size
        · rw [ite_eq_left hv]
          apply ih (value * 2)
          have hp : 2 ^ (fuel + 1) = 2 ^ fuel * 2 := Nat.pow_succ 2 fuel
          rw [hp] at h
          have heq : (value * 2) * 2 ^ fuel = value * (2 ^ fuel * 2) := by
            ac_rfl
          rw [heq]
          exact h
        · rw [ite_eq_right hv]
          omega
  constructor
  · exact hloop
  constructor
  · intro size h
    unfold memxAlignmentOf
    rw [ite_eq_left h]
  constructor
  · intro size h2
    unfold memxAlignmentOf
    have hnot : ¬ size ≤ 1 := by omega
    rw [ite_eq_right hnot]
    have h0 : 0 ≤ size := by omega
    have hcast : (size.toNat : Int) = size := Int.toNat_of_nonneg h0
    have hpow : size.toNat ≤ 2 ^ (size.toNat + 1) := by
      have hp : 2 ^ (size.toNat + 1) = 2 ^ size.toNat * 2 :=
        Nat.pow_succ 2 size.toNat
      rw [hp]
      have ht : size.toNat < 2 ^ size.toNat := Nat.lt_two_pow_self
      have h1 : 1 ≤ 2 ^ size.toNat := Nat.one_le_two_pow
      omega
    have hloop' := hloop size.toNat 1 (size.toNat + 1) (by
      simpa using hpow)
    rw [← hcast]
    exact Int.ofNat_le.mpr hloop'
  · decide

def memxMin (a b : Int) : Int := if a < b then a else b

theorem memx_min_laws :
    (∀ a b : Int, memxMin a b ≤ a) ∧
    (∀ a b : Int, memxMin a b ≤ b) ∧
    (∀ a b : Int, a ≤ b → memxMin a b = a) ∧
    (∀ a b : Int, b ≤ a → memxMin a b = b) := by
  constructor
  · intro a b
    unfold memxMin
    by_cases h : a < b
    · rw [ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      omega
  constructor
  · intro a b
    unfold memxMin
    by_cases h : a < b
    · rw [ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      omega
  constructor
  · intro a b hab
    unfold memxMin
    by_cases h : a < b
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      omega
  · intro a b hba
    unfold memxMin
    by_cases h : a < b
    · omega
    · rw [ite_eq_right h]

end XDesign.Stdlib.LangDataMore
