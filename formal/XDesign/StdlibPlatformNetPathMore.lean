/-
  XDesign.Stdlib.PlatformNetPathMore
  ----------------------------------
  Lean 4 contract models (core `Init` only, no Mathlib) for complementary
  uncovered pure slices of six stdlib/platform modules:

  * `stdlib/platform/fs/pathx.x`    — basename / parent / extension replacement
  * `stdlib/platform/net/neturl.x`  — encoded validation, userinfo, redaction,
                                       canonical path setting and join
  * `stdlib/platform/net/netip.x`   — binary marshalling of Addr/Prefix/AddrPort,
                                       IPv6 side parsing and expanded text
  * `stdlib/platform/net/netconn.x` — socket send-all and raw-connection loops
  * `stdlib/platform/time/time_ext.x` — binary time encoding/decoding, floor
                                       division and big-endian i64 reader
  * `stdlib/platform/os/user.x`     — text parse/find/group-id loop contracts

  Existing `StdlibPlatformNetSync`, `StdlibNet2b`, `StdlibNetPath`,
  `StdlibPlatformNetSync`, `StdlibTimeNetTextMore`, `StdlibPlatformSmallMore`
  and `StdlibPlatformFS` already cover neighboring pure pieces; this file
  deliberately targets the remaining slices listed in the accompanying ledger
  `formal/ProofLedgerPlatformNetPathMore.md`.

  Proof discipline: every proof is complete and kernel-checked, using only
  core tactics; branch reasoning uses `by_cases` with `ite_eq_left` /
  `ite_eq_right`, arithmetic uses `omega`, and no mutable list primitives
  are used.
-/

namespace XDesign.Stdlib.PlatformNetPathMore

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- Result model: success value or numeric error kind + message text. -/
inductive Res (α : Type) where
  | ok (value : α)
  | err (kind : Nat) (msg : Str)
deriving DecidableEq, Repr

/-- ASCII string literal as a code list. -/
def litM (s : String) : Str := s.toList.map (fun c => c.toNat)

-- error kind codes (matching `errors.kind_code` conventions in sibling ledgers)
def ekInvalidInput : Nat := 3
def ekInvalidData : Nat := 4
def ekOutOfRange : Nat := 5
def ekIOFailure : Nat := 9
def ekInvalidState : Nat := 10
def ekOther : Nat := 11

-- ===========================================================================
-- 1. stdlib/platform/fs/pathx.x — basename, parent and extension helpers
-- ===========================================================================

namespace PathxMore

def chSlash : Nat := 47
def chBackslash : Nat := 92
def chDot : Nat := 46

/-- `pathx_is_sep` (pathx.x lines 11-14): both slash kinds are separators. -/
def isSepX (c : Nat) : Bool := c = chSlash || c = chBackslash

theorem pathx_is_sep_iff (c : Nat) :
    isSepX c = true ↔ c = chSlash ∨ c = chBackslash := by
  unfold isSepX
  rw [Bool.or_eq_true]
  simp

/-- Drop trailing separators of `p` down to one character, as the source
    `end > 1` loops in `pathx_file_name` / `pathx_parent_part` do.  This is
    the reversed-string form of those loops. -/
def dropSepsKeepOne : Str → Str
  | [] => []
  | c :: rest =>
      if isSepX c = true then
        match rest with
        | [] => [c]
        | _ => dropSepsKeepOne rest
      else c :: rest

theorem dropSepsKeepOne_eq_self (s : Str)
    (h : ∀ c ∈ s, isSepX c = false) : dropSepsKeepOne s = s := by
  cases s with
  | nil => rfl
  | cons c cs =>
      have hc : isSepX c = false := h c (by simp)
      unfold dropSepsKeepOne
      rw [ite_eq_right (by simp [hc])]

/-- Trailing-separator-trimmed path (`pathx_file_name`/`parent_part` prefix). -/
def trimTrailing (p : Str) : Str := (dropSepsKeepOne p.reverse).reverse

/-- `pathx_last_sep_index` (pathx.x lines 16-24) as a split: returns the
    prefix through the last separator and the suffix after it. -/
def splitLastSep? : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      match splitLastSep? cs with
      | some p => some (c :: p.1, p.2)
      | none => if isSepX c = true then some ([c], cs) else none

def splitLastSep (s : Str) : Str × Str :=
  match splitLastSep? s with
  | some p => p
  | none => ([], s)

theorem splitLastSep?_none_iff (s : Str) :
    splitLastSep? s = none ↔ ∀ c ∈ s, isSepX c = false := by
  induction s with
  | nil => simp [splitLastSep?]
  | cons c cs ih =>
      unfold splitLastSep?
      cases h : splitLastSep? cs with
      | none =>
          dsimp only
          have hcs := (ih.mp h)
          by_cases hc : isSepX c = true
          · rw [ite_eq_left hc]
            constructor
            · intro hh
              cases hh
            · intro hall
              have hcf : isSepX c = false := hall c (by simp)
              rw [hcf] at hc
              cases hc
          · rw [ite_eq_right hc]
            constructor
            · intro _ x hx
              rcases List.mem_cons.mp hx with rfl | hx'
              · cases hcx : isSepX x with
                | false => rfl
                | true => exact absurd hcx hc
              · exact hcs x hx'
            · intro _; rfl
      | some p =>
          dsimp only
          have hcs : ¬ ∀ x ∈ cs, isSepX x = false := by
            intro hall
            have hnone : splitLastSep? cs = none := ih.mpr hall
            rw [hnone] at h
            cases h
          constructor
          · intro hh; cases hh
          · intro hall
            exact (hcs (fun x hx => hall x (by simp [hx]))).elim

theorem splitLastSep?_some_spec (s : Str) (pre suf : Str)
    (h : splitLastSep? s = some (pre, suf)) :
    s = pre ++ suf ∧
    (∃ pre0 c, pre = pre0 ++ [c] ∧ isSepX c = true) ∧
    ∀ x ∈ suf, isSepX x = false := by
  induction s generalizing pre suf with
  | nil => simp [splitLastSep?] at h
  | cons c cs ih =>
      unfold splitLastSep? at h
      cases hcs : splitLastSep? cs with
      | none =>
          rw [hcs] at h
          by_cases hc : isSepX c = true
          · rw [ite_eq_left hc] at h
            simp only [Option.some.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, rfl⟩
            refine ⟨by simp, ?_, ?_⟩
            · exact ⟨[], c, by simp, hc⟩
            · intro x hx
              exact ((splitLastSep?_none_iff cs).mp hcs) x hx
          · rw [ite_eq_right hc] at h
            cases h
      | some p =>
          rw [hcs] at h
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          rcases p with ⟨p1, p2⟩
          rcases h with ⟨rfl, rfl⟩
          have hspec := ih p1 p2 hcs
          rcases hspec with ⟨hcat, hpre, hsuf⟩
          refine ⟨by simp [hcat], ?_, hsuf⟩
          rcases hpre with ⟨pre0, x, hpx, hx⟩
          exact ⟨c :: pre0, x, by simp [hpx], hx⟩

theorem splitLastSep_concat (s : Str) :
    (splitLastSep s).1 ++ (splitLastSep s).2 = s := by
  unfold splitLastSep
  cases h : splitLastSep? s with
  | none => simp
  | some p =>
      rcases p with ⟨pre, suf⟩
      exact (splitLastSep?_some_spec s pre suf h).1.symm

theorem splitLastSep_suffix_no_sep (s : Str) :
    ∀ x ∈ (splitLastSep s).2, isSepX x = false := by
  unfold splitLastSep
  cases h : splitLastSep? s with
  | none =>
      intro x hx
      exact ((splitLastSep?_none_iff s).mp h) x hx
  | some p =>
      rcases p with ⟨pre, suf⟩
      exact (splitLastSep?_some_spec s pre suf h).2.2

theorem splitLastSep_prefix_empty_or_ends_sep (s : Str) :
    (splitLastSep s).1 = [] ∨
      ∃ pre c, (splitLastSep s).1 = pre ++ [c] ∧ isSepX c = true := by
  unfold splitLastSep
  cases h : splitLastSep? s with
  | none => left; simp
  | some p =>
      rcases p with ⟨pre, suf⟩
      right
      exact (splitLastSep?_some_spec s pre suf h).2.1

theorem trimTrailing_of_no_sep (p : Str)
    (h : ∀ c ∈ p, isSepX c = false) : trimTrailing p = p := by
  unfold trimTrailing
  have hr : ∀ c ∈ p.reverse, isSepX c = false := by
    intro c hc
    rw [List.mem_reverse] at hc
    exact h c hc
  rw [dropSepsKeepOne_eq_self p.reverse hr, List.reverse_reverse]

/-- `pathx_file_name` (pathx.x lines 26-36). -/
def pathxFileName (p : Str) : Str :=
  (splitLastSep (trimTrailing p)).2

/-- `pathx_parent_part` (pathx.x lines 38-48). -/
def pathxParentPart (p : Str) : Str :=
  (splitLastSep (trimTrailing p)).1

theorem parent_file_decompose (p : Str) :
    pathxParentPart p ++ pathxFileName p = trimTrailing p := by
  unfold pathxParentPart pathxFileName
  exact splitLastSep_concat (trimTrailing p)

theorem fileName_no_sep (p : Str) :
    ∀ x ∈ pathxFileName p, isSepX x = false := by
  unfold pathxFileName
  exact splitLastSep_suffix_no_sep (trimTrailing p)

theorem parentPart_empty_or_ends_sep (p : Str) :
    pathxParentPart p = [] ∨
      ∃ pre c, pathxParentPart p = pre ++ [c] ∧ isSepX c = true := by
  unfold pathxParentPart
  exact splitLastSep_prefix_empty_or_ends_sep (trimTrailing p)

theorem fileName_no_sep_input (p : Str)
    (h : ∀ c ∈ p, isSepX c = false) : pathxFileName p = p := by
  unfold pathxFileName
  rw [trimTrailing_of_no_sep p h]
  have hnone : splitLastSep? p = none := (splitLastSep?_none_iff p).mpr h
  unfold splitLastSep
  rw [hnone]

theorem parentPart_no_sep_input (p : Str)
    (h : ∀ c ∈ p, isSepX c = false) : pathxParentPart p = [] := by
  unfold pathxParentPart
  rw [trimTrailing_of_no_sep p h]
  have hnone : splitLastSep? p = none := (splitLastSep?_none_iff p).mpr h
  unfold splitLastSep
  rw [hnone]

/-- `pathx_with_file_name` (pathx.x lines 50-53). -/
def withFileName (p name : Str) : Str :=
  let parent := pathxParentPart p
  parent ++ name

theorem withFileName_no_sep_input (p name : Str)
    (h : ∀ c ∈ p, isSepX c = false) :
    withFileName p name = name := by
  unfold withFileName
  rw [parentPart_no_sep_input p h]
  simp

/-- `splitLastDot?` finds the last `.` in a basename, excluding the dot from
    the prefix (`.` at position 0 yields an empty prefix). -/
def splitLastDot? : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      match splitLastDot? cs with
      | some p => some (c :: p.1, p.2)
      | none => if c = chDot then some ([], cs) else none

/-- `pathx_without_extension` (pathx.x lines 59-75): drops the last dot
    suffix only when the dot is not the first basename character. -/
def withoutExtension (p : Str) : Str :=
  let name := pathxFileName p
  match splitLastDot? name with
  | some p' => if p'.1 = [] then p else pathxParentPart p ++ p'.1
  | none => p

theorem withoutExtension_strip (p : Str) (pre post : Str)
    (hdot : splitLastDot? (pathxFileName p) = some (pre, post))
    (hpre : pre ≠ []) :
    withoutExtension p = pathxParentPart p ++ pre := by
  unfold withoutExtension
  dsimp only
  rw [hdot]
  dsimp only
  rw [ite_eq_right hpre]

/-- `pathx_with_extension` (pathx.x lines 77-82). -/
def withExtension (p ext : Str) : Str :=
  let base := withoutExtension p
  match ext with
  | [] => base
  | c :: cs =>
      if c = chDot then base ++ (c :: cs)
      else base ++ (chDot :: (c :: cs))

theorem withExtension_dot (p rest : Str) :
    withExtension p (chDot :: rest) =
      withoutExtension p ++ (chDot :: rest) := by
  unfold withExtension
  simp

theorem withExtension_plain (p : Str) (c : Nat) (rest : Str) (hc : c ≠ chDot) :
    withExtension p (c :: rest) =
      withoutExtension p ++ (chDot :: c :: rest) := by
  unfold withExtension
  dsimp only
  rw [ite_eq_right (by simp [hc])]

end PathxMore

-- ===========================================================================
-- 2. stdlib/platform/net/neturl.x — validation, escaping, redaction, path ops
-- ===========================================================================

namespace NetUrlMore

/-- Abstract escaping mode; the source switches on the string values
    "path", "fragment", "userinfo", "host"/"zone", defaulting to path. -/
inductive UrlMode
  | path
  | fragment
  | userinfo
  | host
  | zone
deriving DecidableEq, Repr

def isAlnumM (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))

/-- `neturl_path_char_allowed` (neturl.x lines 108-115). -/
def pathCharAllowedM (c : Nat) : Bool :=
  isAlnumM c || c = 45 || c = 95 || c = 46 || c = 126 ||
    c = 36 || c = 38 || c = 43 || c = 44 || c = 47 ||
    c = 58 || c = 59 || c = 61 || c = 64

/-- `neturl_fragment_char_allowed` (neturl.x lines 117-122). -/
def fragmentCharAllowedM (c : Nat) : Bool :=
  pathCharAllowedM c || c = 33 || c = 40 || c = 41 || c = 42 || c = 63

/-- `neturl_userinfo_char_allowed` (neturl.x lines 124-130). -/
def userinfoCharAllowedM (c : Nat) : Bool :=
  isAlnumM c || c = 45 || c = 95 || c = 46 || c = 126 ||
    c = 36 || c = 38 || c = 43 || c = 44 || c = 59 || c = 61

/-- `neturl_host_char_allowed` (neturl.x lines 93-101). -/
def hostCharAllowedM (c : Nat) : Bool :=
  isAlnumM c || c = 33 || c = 34 || c = 36 || c = 38 || c = 39 ||
    c = 40 || c = 41 || c = 42 || c = 43 || c = 44 || c = 45 ||
    c = 46 || c = 58 || c = 59 || c = 60 || c = 61 || c = 62 ||
    c = 91 || c = 93 || c = 95 || c = 126

/-- `neturl_mode_allows` (neturl.x lines 229-237). -/
def modeAllows : UrlMode → Nat → Bool
  | .path, c => pathCharAllowedM c
  | .fragment, c => fragmentCharAllowedM c
  | .userinfo, c => userinfoCharAllowedM c
  | .host, c => hostCharAllowedM c
  | .zone, c => hostCharAllowedM c

theorem modeAllows_percent_false (m : UrlMode) : modeAllows m 37 = false := by
  cases m <;> decide

/-- Parsed userinfo byte predicate (`neturl_valid_userinfo`, lines 132-147). -/
def validUserinfoByte (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122)) ||
    c = 45 || c = 46 || c = 95 || c = 58 || c = 126 ||
    c = 33 || c = 36 || c = 38 || c = 39 || c = 40 || c = 41 ||
    c = 42 || c = 43 || c = 44 || c = 59 || c = 61 || c = 37 || c = 64

/-- `neturl_valid_userinfo` loop (lines 132-147) as a structural scan. -/
def validUserinfoAux : Str → Bool
  | [] => true
  | c :: cs => validUserinfoByte c && validUserinfoAux cs

theorem neturl_validUserinfo_iff (s : Str) :
    validUserinfoAux s = true ↔ ∀ c ∈ s, validUserinfoByte c = true := by
  induction s with
  | nil => simp [validUserinfoAux]
  | cons c cs ih =>
      unfold validUserinfoAux
      rw [Bool.and_eq_true, ih]
      constructor
      · intro h x hx
        rcases List.mem_cons.mp hx with rfl | hx'
        · exact h.1
        · exact h.2 x hx'
      · intro hall
        exact ⟨hall c (by simp), fun x hx => hall x (by simp [hx])⟩

/-- Characters accepted directly by `neturl_valid_encoded` (neturl.x
    lines 284-300): sub-delims, pchar extras, `[`/`]` and `%`. -/
def isSubDelimPct (c : Nat) : Bool :=
  c = 33 || c = 36 || c = 38 || c = 39 || c = 40 || c = 41 ||
    c = 42 || c = 43 || c = 44 || c = 59 || c = 61 || c = 58 ||
    c = 64 || c = 91 || c = 93 || c = 37

def validEncodedByte (m : UrlMode) (c : Nat) : Bool :=
  decide (c < 128) && decide (33 ≤ c) && decide (c ≠ 127) &&
    (isSubDelimPct c || modeAllows m c)

theorem validEncodedByte_true_iff (m : UrlMode) (c : Nat) :
    validEncodedByte m c = true ↔
      33 ≤ c ∧ c < 127 ∧
        (isSubDelimPct c = true ∨ modeAllows m c = true) := by
  unfold validEncodedByte
  simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨⟨hlt, hge⟩, hne⟩, hor⟩
    refine ⟨hge, ?_, hor⟩
    omega
  · rintro ⟨hge, hlt, hor⟩
    refine ⟨⟨⟨by omega, hge⟩, by omega⟩, hor⟩

/-- `neturl_valid_encoded` (neturl.x lines 284-300) as a structural scan. -/
def validEncodedAux (m : UrlMode) : Str → Bool
  | [] => true
  | c :: cs => validEncodedByte m c && validEncodedAux m cs

theorem neturl_validEncoded_iff (m : UrlMode) (s : Str) :
    validEncodedAux m s = true ↔
      ∀ c ∈ s, 33 ≤ c ∧ c < 127 ∧
        (isSubDelimPct c = true ∨ modeAllows m c = true) := by
  induction s with
  | nil => simp [validEncodedAux]
  | cons c cs ih =>
      unfold validEncodedAux
      rw [Bool.and_eq_true, validEncodedByte_true_iff, ih]
      constructor
      · intro h x hx
        rcases List.mem_cons.mp hx with rfl | hx'
        · exact h.1
        · exact h.2 x hx'
      · intro hall
        exact ⟨hall c (by simp), fun x hx => hall x (by simp [hx])⟩

/-- Lowercase hex digit digit renderer (ASCII). -/
def hexDigitLower (v : Nat) : Nat :=
  if v < 10 then 48 + v else 87 + v

def pctEncodeByte (c : Nat) : Str :=
  [37, hexDigitLower ((c / 16) % 16), hexDigitLower (c % 16)]

theorem pctEncodeByte_percent : pctEncodeByte 37 = [37, 50, 53] := by decide

/-- `neturl_escape_canonical` (neturl.x lines 239-253): every literal `%`
    is encoded; allowed visible ASCII is kept, others become `%XX` bytes.
    Char codes are modelled as byte values (non-ASCII UTF-8 expansion is
    outside this model; see ledger). -/
def escapeCanonicalAux (m : UrlMode) : Str → Str
  | [] => []
  | c :: cs =>
      if modeAllows m c = true ∧ 33 ≤ c ∧ c < 127 then
        c :: escapeCanonicalAux m cs
      else pctEncodeByte c ++ escapeCanonicalAux m cs

theorem neturl_escapeCanonical_percent (m : UrlMode) (cs : Str) :
    escapeCanonicalAux m (37 :: cs) =
      [37, 50, 53] ++ escapeCanonicalAux m cs := by
  simp only [escapeCanonicalAux]
  have hnot : ¬ (modeAllows m 37 = true ∧ 33 ≤ (37 : Nat) ∧ 37 < 127) := by
    intro h
    rw [modeAllows_percent_false] at h
    exact Bool.noConfusion h.1
  rw [ite_eq_right hnot]
  rw [pctEncodeByte_percent]

theorem neturl_escapeCanonical_keeps (m : UrlMode) (c : Nat) (cs : Str)
    (hallowed : modeAllows m c = true) (hlo : 33 ≤ c) (hhi : c < 127) :
    escapeCanonicalAux m (c :: cs) = c :: escapeCanonicalAux m cs := by
  simp only [escapeCanonicalAux]
  have hcond : modeAllows m c = true ∧ 33 ≤ c ∧ c < 127 := ⟨hallowed, hlo, hhi⟩
  rw [ite_eq_left hcond]

/-- Source `NeturlUrl` record restricted to fields touched by the modelled
    helpers. -/
structure UserInfoM where
  username : Str
  password : Option Str
deriving DecidableEq, Repr

structure UrlM where
  scheme : Str
  opaquePart : Str
  user : Option UserInfoM
  host : Str
  port : Int
  path : Str
  rawPath : Str
  omitHost : Bool
  forceQuery : Bool
  query : Str
  fragment : Str
  rawFragment : Str
deriving DecidableEq, Repr

def maskPasswordM : Str := [120, 120, 120, 120, 120]

/-- Userinfo password masking in `neturl_redacted` (neturl.x lines 528-540). -/
def redactUserM : Option UserInfoM → Option UserInfoM
  | none => none
  | some ui =>
      match ui.password with
      | none => some ui
      | some _ => some { ui with password := some maskPasswordM }

def redactedUrlM (u : UrlM) : UrlM :=
  { u with user := redactUserM u.user }

theorem neturl_redacted_password_replaced (u : UrlM) (ui : UserInfoM)
    (pw : Str) (hu : u.user = some ui) (hpw : ui.password = some pw) :
    (redactedUrlM u).user =
      some { username := ui.username, password := some maskPasswordM } := by
  unfold redactedUrlM redactUserM
  rw [hu]
  dsimp only
  rw [hpw]

/-- `neturl_set_path` (neturl.x lines 818-833) with abstract unescape/escape
    implementations, matching the source's canonical-raw-path rule. -/
def setPathM (unescape : Str → Res Str) (escape : Str → Str)
    (u : UrlM) (raw : Str) : Res UrlM :=
  match unescape raw with
  | Res.err k m => Res.err k m
  | Res.ok decoded =>
      let canonical := escape decoded
      let rawPath := if raw = canonical then [] else raw
      Res.ok { u with path := decoded, rawPath := rawPath }

theorem neturl_set_path_success_fields (unescape : Str → Res Str)
    (escape : Str → Str) (u : UrlM) (raw decoded : Str)
    (h : unescape raw = Res.ok decoded) :
    ∃ r : UrlM,
      setPathM unescape escape u raw = Res.ok r ∧
        r.path = decoded ∧
        r.rawPath = (if raw = escape decoded then [] else raw) ∧
        r.scheme = u.scheme ∧ r.host = u.host ∧ r.query = u.query := by
  unfold setPathM
  rw [h]
  dsimp only
  let rp : Str := if raw = escape decoded then [] else raw
  let r : UrlM := {
    scheme := u.scheme, opaquePart := u.opaquePart, user := u.user,
    host := u.host, port := u.port, path := decoded, rawPath := rp,
    omitHost := u.omitHost, forceQuery := u.forceQuery, query := u.query,
    fragment := u.fragment, rawFragment := u.rawFragment }
  refine ⟨r, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem neturl_set_path_error_propagates (unescape : Str → Res Str)
    (escape : Str → Str) (u : UrlM) (raw : Str) (k : Nat) (m : Str)
    (h : unescape raw = Res.err k m) :
    setPathM unescape escape u raw = Res.err k m := by
  unfold setPathM
  rw [h]

/-- `neturl_url_join_path` (neturl.x lines 1232-1237): clones the URL,
    replaces `path` via `http.join_path`, clears `raw_path`, and leaves the
    remaining fields untouched. -/
def joinPathM (join : Str → List Str → Str) (u : UrlM) (elements : List Str) : UrlM :=
  let copy := { u with path := join u.path elements }
  { copy with rawPath := [] }

theorem neturl_url_join_path_fields (join : Str → List Str → Str)
    (u : UrlM) (elements : List Str) :
    let r := joinPathM join u elements
    r.path = join u.path elements ∧ r.rawPath = [] ∧
      r.user = u.user ∧ r.host = u.host ∧ r.port = u.port ∧
      r.omitHost = u.omitHost ∧ r.forceQuery = u.forceQuery ∧
      r.query = u.query ∧ r.fragment = u.fragment := by
  unfold joinPathM
  dsimp only
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

end NetUrlMore

-- ===========================================================================
-- 3. stdlib/platform/net/netip.x — binary marshalling of Addr/Prefix/AddrPort
-- ===========================================================================

namespace NetIpMore

/-- Decoded address representation corresponding to `NetipAddrRaw`. -/
structure IpRaw where
  valid : Bool
  is6 : Bool
  octets : Bytes
  zone : Str
deriving DecidableEq, Repr

def invalidRawM : IpRaw :=
  { valid := false, is6 := false, octets := [], zone := [] }

def bitLengthM (r : IpRaw) : Int :=
  if r.valid = false then 0 else if r.is6 = true then 128 else 32

/-- `netip_addr_append_binary` + `netip_addr_marshal_binary` (netip.x
    lines 662-678).  Invalid addresses append nothing; IPv6 appends the zone
    bytes after the 16 octets. -/
def addrAppendBinary (r : IpRaw) (existing : Bytes) : Bytes :=
  if r.valid = true then
    if r.is6 = true then existing ++ r.octets ++ r.zone
    else existing ++ r.octets
  else existing

theorem netip_addrAppendBinary_length (r : IpRaw) (existing : Bytes) :
    (addrAppendBinary r existing).length =
      existing.length +
        (if r.valid = true then
           if r.is6 = true then r.octets.length + r.zone.length
           else r.octets.length
         else 0) := by
  unfold addrAppendBinary
  by_cases hv : r.valid = true
  · simp only [ite_eq_left hv]
    by_cases h6 : r.is6 = true
    · simp only [ite_eq_left h6]
      simp [List.length_append]
    · simp only [ite_eq_right h6]
      simp [List.length_append]
  · simp only [ite_eq_right hv]
    simp

/-- `netip_addr_unmarshal_binary` (netip.x lines 679-690). -/
def addrUnmarshalBinary (data : Bytes) : Option IpRaw :=
  if data.length = 0 then some invalidRawM
  else if data.length = 4 then
    some { valid := true, is6 := false, octets := data, zone := [] }
  else if data.length = 16 then
    some { valid := true, is6 := true, octets := data, zone := [] }
  else if 16 < data.length then
    some { valid := true, is6 := true,
           octets := data.take 16, zone := data.drop 16 }
  else none

theorem netip_addrUnmarshalBinary_rejects_bad_size (data : Bytes)
    (h : (1 ≤ data.length ∧ data.length < 4) ∨
         (4 < data.length ∧ data.length < 16)) :
    addrUnmarshalBinary data = none := by
  unfold addrUnmarshalBinary
  have h0 : ¬ data.length = 0 := by omega
  rw [ite_eq_right h0]
  have h4 : ¬ data.length = 4 := by omega
  rw [ite_eq_right h4]
  have h16 : ¬ data.length = 16 := by omega
  rw [ite_eq_right h16]
  have hgt : ¬ 16 < data.length := by omega
  rw [ite_eq_right hgt]

theorem netip_addrUnmarshalBinary_roundtrip_v4 (octets : Str)
    (ho : octets.length = 4) :
    addrUnmarshalBinary (addrAppendBinary ⟨true, false, octets, []⟩ []) =
      some ⟨true, false, octets, []⟩ := by
  unfold addrAppendBinary addrUnmarshalBinary
  simp [ho]

theorem netip_addrUnmarshalBinary_roundtrip_v6 (octets zone : Str)
    (ho : octets.length = 16) :
    addrUnmarshalBinary (addrAppendBinary ⟨true, true, octets, zone⟩ []) =
      some ⟨true, true, octets, zone⟩ := by
  have hdata : addrAppendBinary ⟨true, true, octets, zone⟩ [] =
      octets ++ zone := by
    unfold addrAppendBinary
    simp
  rw [hdata]
  unfold addrUnmarshalBinary
  by_cases hz : zone = []
  · subst hz
    simp [ho]
  · have hlen_eq : (octets ++ zone).length = 16 + zone.length := by
      rw [List.length_append, ho]
    have hzone_pos : 0 < zone.length := by
      have hne_len : zone.length ≠ 0 := by
        intro h0
        exact hz (List.length_eq_zero_iff.mp h0)
      omega
    have hne : (octets ++ zone).length ≠ 16 := by rw [hlen_eq]; omega
    have hgt : 16 < (octets ++ zone).length := by rw [hlen_eq]; omega
    have htake : (octets ++ zone).take 16 = octets := by
      rw [← ho]
      exact List.take_left
    have hdrop : (octets ++ zone).drop 16 = zone := by
      rw [← ho]
      exact List.drop_left
    have h0 : ¬ (octets ++ zone).length = 0 := by rw [hlen_eq]; omega
    have h4 : ¬ (octets ++ zone).length = 4 := by rw [hlen_eq]; omega
    rw [ite_eq_right h0]
    rw [ite_eq_right h4]
    rw [ite_eq_right hne]
    rw [ite_eq_left hgt]
    simp only [htake, hdrop]

/-- `NetipPrefix` decoded raw prefix. -/
structure PrefixM where
  addr : IpRaw
  bits : Int
  valid : Bool
deriving DecidableEq, Repr

def prefixFromM (r : IpRaw) (bits : Int) : PrefixM :=
  if r.valid = false ∨ bits < 0 ∨ bits > bitLengthM r then
    { addr := r, bits := -1, valid := false }
  else
    { addr := { r with zone := [] }, bits := bits, valid := true }

def prefixBitsM (p : PrefixM) : Int :=
  if p.valid = true then p.bits else -1

def byteOfIntM (x : Int) : Nat := (x % 256).toNat

/-- `netip_prefix_append_binary` (netip.x lines 980-1000). -/
def prefixAppendBinary (p : PrefixM) (existing : Bytes) : Bytes :=
  let cleanAddr : IpRaw :=
    if p.addr.valid = true ∧ p.addr.is6 = true then
      { p.addr with zone := [] }
    else p.addr
  addrAppendBinary cleanAddr existing ++ [byteOfIntM (prefixBitsM p)]

theorem netip_prefixAppendBinary_length (p : PrefixM) (existing : Bytes)
    (ha : p.addr.valid = true)
    (hbytes : if p.addr.is6 = true then p.addr.octets.length = 16
              else p.addr.octets.length = 4) :
    (prefixAppendBinary p existing).length =
      existing.length + (if p.addr.is6 = true then 17 else 5) := by
  unfold prefixAppendBinary
  by_cases h6 : p.addr.is6 = true
  · have hcond : p.addr.valid = true ∧ p.addr.is6 = true := ⟨ha, h6⟩
    simp only [ite_eq_left hcond]
    have hb := hbytes
    rw [ite_eq_left h6] at hb
    have hred : addrAppendBinary ({ p.addr with zone := [] } : IpRaw) existing =
        existing ++ p.addr.octets := by
      unfold addrAppendBinary
      dsimp only
      rw [ite_eq_left ha, ite_eq_left h6]
      simp
    rw [hred]
    simp [List.length_append, hb, h6]
  · have hb := hbytes
    rw [ite_eq_right h6] at hb
    have hcond : ¬ (p.addr.valid = true ∧ p.addr.is6 = true) := by
      intro h
      exact h6 h.2
    simp only [ite_eq_right hcond]
    have hred : addrAppendBinary p.addr existing = existing ++ p.addr.octets := by
      unfold addrAppendBinary
      rw [ite_eq_left ha, ite_eq_right h6]
    rw [hred]
    simp [List.length_append, hb, h6]

/-- `netip_prefix_unmarshal_binary` (netip.x lines 1005-1019). -/
def prefixUnmarshalBinary (data : Bytes) : Option PrefixM :=
  match data.reverse with
  | [] => none
  | b :: rest =>
      match addrUnmarshalBinary rest.reverse with
      | none => none
      | some r => some (prefixFromM r ((b % 256 : Nat) : Int))

theorem netip_prefixUnmarshalBinary_rejects_empty :
    prefixUnmarshalBinary [] = none := rfl

/-- `SocketAddress` (AddrPort) with a nonnegative port. -/
structure AddrPortM where
  ip : IpRaw
  port : Nat
deriving DecidableEq, Repr

/-- `netip_addr_port_append_binary` (netip.x lines 1126-1135). -/
def addrPortAppendBinary (ap : AddrPortM) (existing : Bytes) : Bytes :=
  addrAppendBinary ap.ip existing ++
    [ap.port % 256, (ap.port / 256) % 256]

theorem netip_addrPortAppendBinary_length (ap : AddrPortM) (existing : Bytes) :
    (addrPortAppendBinary ap existing).length =
      (addrAppendBinary ap.ip existing).length + 2 := by
  unfold addrPortAppendBinary
  simp [List.length_append]

/-- `netip_addr_port_unmarshal_binary` (netip.x lines 1141-1154) reading the
    port's low byte then high byte from the end of the slice. -/
def addrPortUnmarshalBinary (data : Bytes) : Option AddrPortM :=
  if data.length < 2 then none
  else
    match data.reverse with
    | [] => none
    | [_] => none
    | high :: low :: rest =>
        match addrUnmarshalBinary rest.reverse with
        | none => none
        | some ip => some { ip := ip, port := low + high * 256 }

theorem netip_addrPortUnmarshalBinary_rejects_short (data : Bytes)
    (h : data.length < 2) : addrPortUnmarshalBinary data = none := by
  unfold addrPortUnmarshalBinary
  rw [ite_eq_left h]

theorem netip_addrPortUnmarshalBinary_roundtrip_pair (pref : Bytes)
    (low high : Nat) (ip : IpRaw)
    (ha : addrUnmarshalBinary pref = some ip) :
    addrPortUnmarshalBinary (pref ++ [low, high]) =
      some { ip := ip, port := low + high * 256 } := by
  unfold addrPortUnmarshalBinary
  have hlen : ¬ (pref ++ [low, high]).length < 2 := by simp
  rw [ite_eq_right hlen]
  have hrev : (pref ++ [low, high]).reverse =
      high :: low :: pref.reverse := by
    simp [List.reverse_append]
  rw [hrev]
  have hpre : pref.reverse.reverse = pref := List.reverse_reverse pref
  simp only [hpre]
  rw [ha]

end NetIpMore

-- ===========================================================================
-- 4. stdlib/platform/net/netconn.x — send-all and raw-connection loops
-- ===========================================================================

namespace NetConnMore

def closedMsgM : Str := litM "use of closed network connection"
def noProgressMsgM : Str := litM "net: write made no progress"

/-- `netconn_socket_send_all` (netconn.x lines 173-191), fuel-indexed.  The
    source loop advances `written` by the callback count until the buffer is
    consumed.  Fuel 0 with work remaining is a model-only exhaustion error and
    is never claimed as a source behaviour. -/
def sendAllAux (send : Bytes → Res Int) : Nat → Nat → Bytes → Res Int
  | 0, written, data =>
      if written < data.length then
        Res.err ekIOFailure (litM "netconn: send-all fuel exhausted")
      else Res.ok (Int.ofNat written)
  | fuel + 1, written, data =>
      if written < data.length then
        match send (data.drop written) with
        | Res.err k m => Res.err k m
        | Res.ok count =>
            if count ≤ 0 then Res.err ekIOFailure noProgressMsgM
            else sendAllAux send fuel (written + count.toNat) data
      else Res.ok (Int.ofNat written)

theorem netconn_send_all_empty (send : Bytes → Res Int) (fuel : Nat) :
    sendAllAux send fuel 0 [] = Res.ok 0 := by
  cases fuel with
  | zero => simp [sendAllAux]
  | succ f => simp [sendAllAux]

theorem netconn_send_all_errors (send : Bytes → Res Int)
    (data : Bytes) (hne : data ≠ []) (fuel : Nat)
    (k : Nat) (m : Str) (c : Int) :
    (send data = Res.ok c → c ≤ 0 →
      sendAllAux send (fuel + 1) 0 data =
        Res.err ekIOFailure noProgressMsgM) ∧
    (send data = Res.err k m →
      sendAllAux send (fuel + 1) 0 data = Res.err k m) := by
  have hlen : 0 < data.length := by
    cases data with
    | nil => exact absurd rfl hne
    | cons d ds => simp
  constructor
  · intro hok hc
    unfold sendAllAux
    rw [ite_eq_left hlen]
    rw [show List.drop 0 data = data from rfl]
    rw [hok]
    dsimp only
    rw [ite_eq_left hc]
  · intro herr
    unfold sendAllAux
    rw [ite_eq_left hlen]
    rw [show List.drop 0 data = data from rfl]
    rw [herr]

theorem netconn_send_all_positive_progress
    (send : Bytes → Res Int)
    (hpos : ∀ chunk : Bytes, chunk ≠ [] →
      ∃ k : Nat, 0 < k ∧ send chunk = Res.ok (Int.ofNat k)) :
    ∀ (fuel written : Nat) (data : Bytes),
      data.length ≤ written + fuel →
      ∃ w : Nat, sendAllAux send fuel written data = Res.ok (Int.ofNat w) ∧
        written ≤ w ∧ data.length ≤ w := by
  intro fuel
  induction fuel with
  | zero =>
      intro written data hle
      have hnot : ¬ written < data.length := by omega
      refine ⟨written, ?_, Nat.le_refl written, by omega⟩
      unfold sendAllAux
      rw [ite_eq_right hnot]
  | succ f ih =>
      intro written data hle
      by_cases hlt : written < data.length
      · have hne : data.drop written ≠ [] := by
          intro hdrop_nil
          have hlen0 : (data.drop written).length = 0 := by simp [hdrop_nil]
          have hlenDrop : (data.drop written).length = data.length - written :=
            List.length_drop
          omega
        rcases hpos (data.drop written) hne with ⟨k, hkpos, hk⟩
        have hle' : data.length ≤ written + k + f := by omega
        rcases ih (written + k) data hle' with ⟨w, hw, hwk, hwlen⟩
        refine ⟨w, ?_, by omega, hwlen⟩
        unfold sendAllAux
        rw [ite_eq_left hlt]
        rw [hk]
        dsimp only
        have hnotle : ¬ (Int.ofNat k ≤ 0) := by
          show ¬ ((k : Int) ≤ 0)
          omega
        rw [ite_eq_right hnotle]
        exact hw
      · have hnot : ¬ written < data.length := hlt
        refine ⟨written, ?_, Nat.le_refl written, by omega⟩
        unfold sendAllAux
        rw [ite_eq_right hnot]

/-- Shared loop of `netconn_raw_conn_read` / `netconn_raw_conn_write`
    (netconn.x lines 85-110): each iteration checks the shared closed flag
    then calls `hook(fd)`; `ok true` finishes, `ok false` repeats, errors
    propagate.  `iter` is the iteration index for stateful hooks. -/
def rawLoopAux (closed : Bool) (fd : Nat)
    (hook : Nat → Nat → Res Bool) : Nat → Nat → Res Unit
  | 0, _ => Res.err ekInvalidState (litM "netconn: raw callback loop fuel exhausted")
  | fuel + 1, iter =>
      if closed = true then Res.err ekInvalidState closedMsgM
      else
        match hook fd iter with
        | Res.err k m => Res.err k m
        | Res.ok true => Res.ok ()
        | Res.ok false => rawLoopAux closed fd hook fuel (iter + 1)

theorem netconn_raw_loop_closed (fd : Nat) (hook : Nat → Nat → Res Bool)
    (fuel iter : Nat) :
    rawLoopAux true fd hook (fuel + 1) iter =
      Res.err ekInvalidState closedMsgM := by
  unfold rawLoopAux
  simp

theorem netconn_raw_loop_contract (fd : Nat) (k : Nat) (m : Str) :
    (rawLoopAux false fd (fun _ _ => Res.ok true) 1 0 = Res.ok ()) ∧
    (rawLoopAux false fd
        (fun _ i => if i = 0 then Res.ok false else Res.ok true) 2 0 =
      Res.ok ()) ∧
    (rawLoopAux false fd (fun _ _ => Res.err k m) 1 0 = Res.err k m) := by
  refine ⟨?_, ?_, ?_⟩
  · unfold rawLoopAux; simp
  · unfold rawLoopAux; simp [rawLoopAux]
  · unfold rawLoopAux; simp

end NetConnMore

-- ===========================================================================
-- 5. stdlib/platform/time/time_ext.x — floor div, i64 reader, binary time
-- ===========================================================================

namespace TimeExtMore

/-- `time_ext_floor_div` (time_ext.x lines 240-247), with the non-truncated
    remainder sign simplified to the dividend sign (equivalent for truncating
    division when the remainder is nonzero). -/
def floorDivX (a b : Int) : Int :=
  if Int.tmod a b ≠ 0 ∧ ((a < 0) ≠ (b < 0)) then Int.tdiv a b - 1
  else Int.tdiv a b

theorem time_ext_floor_div_eq_fdiv (a : Int) {b : Int} (hb : 0 < b) :
    floorDivX a b = a.fdiv b := by
  unfold floorDivX
  have hf : a.fdiv b = a / b := by
    rw [Int.fdiv_eq_ediv]
    have h : 0 ≤ b ∨ b ∣ a := Or.inl (Int.le_of_lt hb)
    simp [h]
  rw [hf, Int.ediv_eq_tdiv, Int.sign_eq_one_of_pos hb]
  have hbnot : ¬ (b < 0) := by omega
  by_cases h : 0 ≤ a ∨ b ∣ a
  · have hcond : ¬ (a.tmod b ≠ 0 ∧ ((a < 0) ≠ (b < 0))) := by
      intro hc
      rcases h with h0 | hd
      · have han : ¬ (a < 0) := by omega
        exact hc.2 (by simp [han, hbnot])
      · have hz : a.tmod b = 0 := Int.tmod_eq_zero_of_dvd hd
        exact hc.1 hz
    rw [ite_eq_right hcond, ite_eq_left h]
    omega
  · have hcond : a.tmod b ≠ 0 ∧ ((a < 0) ≠ (b < 0)) := by
      have h0 : ¬ 0 ≤ a := fun h0 => h (Or.inl h0)
      have han : a < 0 := by omega
      have hnd : ¬ b ∣ a := fun hd => h (Or.inr hd)
      have hne : a.tmod b ≠ 0 :=
        fun hz => hnd (Int.dvd_of_tmod_eq_zero hz)
      refine ⟨hne, ?_⟩
      simp [han, hbnot]
    rw [ite_eq_left hcond, ite_eq_right h]

/-- `time_ext_read_u32_be` (time_ext.x lines 559-561). -/
def readU32BE (data : Bytes) (off : Nat) : Int :=
  (data.getD off 0 : Int) * 16777216 +
    (data.getD (off + 1) 0 : Int) * 65536 +
    (data.getD (off + 2) 0 : Int) * 256 +
    (data.getD (off + 3) 0 : Int)

/-- `time_ext_read_i64_be` (time_ext.x lines 571-579). -/
def readI64BE (data : Bytes) (off : Nat) : Int :=
  let high := readU32BE data off
  let low := readU32BE data (off + 4)
  let signedHigh := if high ≥ 2147483648 then high - 4294967296 else high
  signedHigh * 4294967296 + low

theorem time_ext_read_i64_be_bounds
    (b0 b1 b2 b3 b4 b5 b6 b7 : Nat)
    (h0 : b0 ≤ 255) (h1 : b1 ≤ 255) (h2 : b2 ≤ 255) (h3 : b3 ≤ 255)
    (h4 : b4 ≤ 255) (h5 : b5 ≤ 255) (h6 : b6 ≤ 255) (h7 : b7 ≤ 255) :
    -9223372036854775808 ≤ readI64BE [b0, b1, b2, b3, b4, b5, b6, b7] 0 ∧
      readI64BE [b0, b1, b2, b3, b4, b5, b6, b7] 0 < 9223372036854775808 := by
  unfold readI64BE readU32BE
  simp only [List.getD_cons_zero, List.getD_cons_succ]
  by_cases hsign : (b0 : Int) * 16777216 + (b1 : Int) * 65536 +
      (b2 : Int) * 256 + (b3 : Int) ≥ 2147483648
  · simp only [ite_eq_left hsign]
    omega
  · simp only [ite_eq_right hsign]
    omega

/-- Byte extraction helpers for the `time_ext_*_binary` encoders. -/
def u8OfInt (x : Int) : Nat := (Int.emod x 256).toNat

def encU16BE (x : Int) : Bytes :=
  let u := (Int.emod x 65536).toNat
  [u / 256, u % 256]

def encU32BE (x : Int) : Bytes :=
  let u := (Int.emod x 4294967296).toNat
  [u / 16777216 % 256, u / 65536 % 256, u / 256 % 256, u % 256]

def encI64BE (x : Int) : Bytes :=
  let u := (Int.emod x 18446744073709551616).toNat
  [u / 72057594037927936 % 256, u / 281474976710656 % 256,
   u / 1099511627776 % 256, u / 4294967296 % 256,
   u / 16777216 % 256, u / 65536 % 256, u / 256 % 256, u % 256]

/-- Offset version/byte determination in `time_ext_datetime_append_binary`
    (time_ext.x lines 871-897), including the source's `-1` minute rejection
    and `offset == 0` sentinel branch. -/
def offsetEncoding (offset : Int) : Res (Nat × Bytes) :=
  if offset = 0 then Res.ok (1, [255, 255])
  else
    let q := Int.tdiv offset 60
    let r := Int.tmod offset 60
    let version := if r ≠ 0 then 2 else 1
    if q < -32768 ∨ q = -1 ∨ q > 32767 then
      Res.err ekOutOfRange (litM "Time.MarshalBinary: unexpected zone offset")
    else
      let base := encU16BE q
      if version = 2 then Res.ok (version, base ++ [u8OfInt r])
      else Res.ok (version, base)

/-- `time_ext_datetime_append_binary` (time_ext.x lines 871-914) over
    `(seconds, nanos, offset_seconds)` after `datetime_to_unix_nanoseconds`. -/
def appendBinaryTime (seconds nanos offset : Int) (existing : Bytes) : Res Bytes :=
  match offsetEncoding offset with
  | Res.err k m => Res.err k m
  | Res.ok (version, offBytes) =>
      Res.ok (existing ++ [version] ++ encI64BE seconds ++ encU32BE nanos ++ offBytes)

theorem time_ext_append_binary_offset_rules (seconds nanos : Int) :
    (∃ out, appendBinaryTime seconds nanos 0 [] = Res.ok out ∧
      out.length = 15 ∧ out.getD 0 0 = 1 ∧ out.drop 13 = [255, 255]) ∧
    (∃ out, appendBinaryTime seconds nanos 60 [] = Res.ok out ∧
      out.length = 15 ∧ out.getD 0 0 = 1 ∧ out.drop 13 = [0, 1]) ∧
    (∃ out, appendBinaryTime seconds nanos 61 [] = Res.ok out ∧
      out.length = 16 ∧ out.getD 0 0 = 2 ∧ out.getD 15 0 = 1) ∧
    (appendBinaryTime seconds nanos (-60) [] =
      Res.err ekOutOfRange (litM "Time.MarshalBinary: unexpected zone offset")) := by
  have h0 : offsetEncoding 0 = Res.ok (1, [255, 255]) := by decide
  have h60 : offsetEncoding 60 = Res.ok (1, [0, 1]) := by decide
  have h61 : offsetEncoding 61 = Res.ok (2, [0, 1, 1]) := by decide
  have hm60 : offsetEncoding (-60) =
      Res.err ekOutOfRange (litM "Time.MarshalBinary: unexpected zone offset") := by
    decide
  refine ⟨?_, ?_, ?_, ?_⟩
  · refine ⟨[1] ++ encI64BE seconds ++ encU32BE nanos ++ [255, 255], ?_, ?_, ?_, ?_⟩
    · unfold appendBinaryTime
      rw [h0]
      rfl
    · simp [encI64BE, encU32BE]
    · simp
    · simp [encI64BE, encU32BE]
  · refine ⟨[1] ++ encI64BE seconds ++ encU32BE nanos ++ [0, 1], ?_, ?_, ?_, ?_⟩
    · unfold appendBinaryTime
      rw [h60]
      rfl
    · simp [encI64BE, encU32BE]
    · simp
    · simp [encI64BE, encU32BE]
  · refine ⟨[2] ++ encI64BE seconds ++ encU32BE nanos ++ [0, 1, 1], ?_, ?_, ?_, ?_⟩
    · unfold appendBinaryTime
      rw [h61]
      rfl
    · simp [encI64BE, encU32BE]
    · simp
    · simp [encI64BE, encU32BE]
  · unfold appendBinaryTime
    rw [hm60]

structure TimeBinM where
  seconds : Int
  nanos : Int
  offset : Int
deriving DecidableEq, Repr

/-- Body decoding of `time_ext_datetime_unmarshal_binary` (time_ext.x
    lines 920-956), including the signed offset-minute bytes, signed version-2
    offset seconds, and the `-60 -> 0` alias. -/
def decodeBody (data : Bytes) (version : Nat) : TimeBinM :=
  let secs := readI64BE data 1
  let nanos := readU32BE data 9
  let raw : Int := (data.getD 13 0 : Int) * 256 + (data.getD 14 0 : Int)
  let offMin : Int := if raw ≥ 32768 then raw - 65536 else raw
  let base : Int := offMin * 60
  let offset : Int :=
    if version = 2 then
      let b : Int := (data.getD 15 0 : Int)
      let sb : Int := if b ≥ 128 then b - 256 else b
      base + sb
    else base
  let offset : Int := if offset = -60 then 0 else offset
  { seconds := secs, nanos := nanos, offset := offset }

/-- `time_ext_datetime_unmarshal_binary` (time_ext.x lines 920-956) with the
    source's exact version/length error messages. -/
def decodeTimeBinary (data : Bytes) : Res TimeBinM :=
  if data.length = 0 then
    Res.err ekInvalidInput (litM "Time.UnmarshalBinary: no data")
  else
    let ver := data.getD 0 0
    if ver = 1 then
      if data.length = 15 then Res.ok (decodeBody data 1)
      else Res.err ekInvalidInput (litM "Time.UnmarshalBinary: invalid length")
    else if ver = 2 then
      if data.length = 16 then Res.ok (decodeBody data 2)
      else Res.err ekInvalidInput (litM "Time.UnmarshalBinary: invalid length")
    else Res.err ekInvalidInput (litM "Time.UnmarshalBinary: unsupported version")

theorem time_ext_unmarshal_binary_rejects (v : Nat) (rest : Bytes) :
    decodeTimeBinary [] =
      Res.err ekInvalidInput (litM "Time.UnmarshalBinary: no data") ∧
    (v ≠ 1 → v ≠ 2 →
      decodeTimeBinary (v :: rest) =
        Res.err ekInvalidInput (litM "Time.UnmarshalBinary: unsupported version")) ∧
    (v = 1 → rest.length ≠ 14 →
      decodeTimeBinary (v :: rest) =
        Res.err ekInvalidInput (litM "Time.UnmarshalBinary: invalid length")) ∧
    (v = 2 → rest.length ≠ 15 →
      decodeTimeBinary (v :: rest) =
        Res.err ekInvalidInput (litM "Time.UnmarshalBinary: invalid length")) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · unfold decodeTimeBinary
    simp
  · intro hv1 hv2
    unfold decodeTimeBinary
    have hlen0 : ¬ (v :: rest).length = 0 := by simp
    rw [ite_eq_right hlen0]
    simp only [List.getD_cons_zero]
    rw [ite_eq_right hv1]
    rw [ite_eq_right hv2]
  · intro hv hrest
    subst hv
    unfold decodeTimeBinary
    have hlen0 : ¬ (1 :: rest).length = 0 := by simp
    rw [ite_eq_right hlen0]
    simp only [List.getD_cons_zero, ↓reduceIte]
    have hlen : ¬ (1 :: rest).length = 15 := by
      simp only [List.length_cons]
      omega
    rw [ite_eq_right hlen]
  · intro hv hrest
    subst hv
    simp [decodeTimeBinary, hrest]

theorem time_ext_unmarshal_binary_offset_alias :
    decodeTimeBinary [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255] =
      Res.ok { seconds := 0, nanos := 0, offset := 0 } := by
  decide

end TimeExtMore

-- ===========================================================================
-- 6. stdlib/platform/os/user.x — passwd/group text parsing and finder laws
-- ===========================================================================

namespace UserMore

def chHashM : Nat := 35
def chColonM : Nat := 58
def chCommaM : Nat := 44
def chSpaceM : Nat := 32
def chLFM : Nat := 10
def chCRM : Nat := 13

structure UserRecM where
  uid : Str
  gid : Str
  username : Str
  name : Str
  homeDir : Str
deriving DecidableEq, Repr

structure GroupRecM where
  gid : Str
  name : Str
deriving DecidableEq, Repr

/-- `user_split_colon` (user.x lines 193-205). -/
def splitColonAuxM (curRev : Str) : Str → List Str
  | [] => [curRev.reverse]
  | c :: cs =>
      if c = chColonM then curRev.reverse :: splitColonAuxM [] cs
      else splitColonAuxM (c :: curRev) cs

def splitColonM (s : Str) : List Str := splitColonAuxM [] s

/-- `user_parse_passwd_line` field mapping (user.x lines 207-224). -/
def parsePasswdPartsM : List Str → Option UserRecM
  | p0 :: _p1 :: p2 :: p3 :: p4 :: p5 :: _ =>
      if p0 = [] ∨ p2 = [] then none
      else some { uid := p2, gid := p3, username := p0,
                  name := p4, homeDir := p5 }
  | _ => none

def parseGroupPartsM : List Str → Option GroupRecM
  | p0 :: _p1 :: p2 :: _ =>
      if p0 = [] ∨ p2 = [] then none
      else some { gid := p2, name := p0 }
  | _ => none

def parsePasswdLineM (line : Str) : Option UserRecM :=
  match line with
  | [] => none
  | c :: _ =>
      if c = chHashM then none
      else parsePasswdPartsM (splitColonM line)

def parseGroupLineM (line : Str) : Option GroupRecM :=
  match line with
  | [] => none
  | c :: _ =>
      if c = chHashM then none
      else parseGroupPartsM (splitColonM line)

/-- Trailing CR stripping used by `user_parse_passwd_text` / `_group_text`
    (user.x lines 240-280). -/
def stripCRM (line : Str) : Str :=
  match line.reverse with
  | c :: rest =>
      if c = chCRM then rest.reverse else line
  | [] => line

/-- Line splitter of the source loops: a line ends at LF or at end of text;
    an empty trailing line is emitted after a final LF, matching the mutable
    `start`/`index` loop. -/
def splitLinesAuxM (curRev : Str) : Str → List Str
  | [] => [stripCRM curRev.reverse]
  | c :: cs =>
      if c = chLFM then
        stripCRM curRev.reverse :: splitLinesAuxM [] cs
      else splitLinesAuxM (c :: curRev) cs

def splitLinesM (text : Str) : List Str := splitLinesAuxM [] text

def parsePasswdTextM (text : Str) : List UserRecM :=
  (splitLinesM text).filterMap parsePasswdLineM

def parseGroupTextM (text : Str) : List GroupRecM :=
  (splitLinesM text).filterMap parseGroupLineM

def trimLeftSpM : Str → Str
  | [] => []
  | c :: cs => if c = chSpaceM then trimLeftSpM cs else c :: cs

def trimSpacesM (s : Str) : Str :=
  let l := trimLeftSpM s
  (trimLeftSpM l.reverse).reverse

def splitCommaAuxM (curRev : Str) : Str → List Str
  | [] => [curRev.reverse]
  | c :: cs =>
      if c = chCommaM then curRev.reverse :: splitCommaAuxM [] cs
      else splitCommaAuxM (c :: curRev) cs

def splitCommaM (s : Str) : List Str := splitCommaAuxM [] s

def memberTrimmedM (username : Str) : List Str → Bool
  | [] => false
  | m :: ms => (trimSpacesM m == username) || memberTrimmedM username ms

/-- `user_group_line_gid_if_member` (user.x lines 330-359) line framing
    plus trimmed comma-separated membership. -/
def groupLineGidM (line username : Str) : Option Str :=
  if line = [] ∨ line.getD 0 0 = chHashM then none
  else
    match splitColonM line with
    | _ :: _ :: gid :: members :: _ =>
        if gid = [] ∨ username = [] then none
        else if memberTrimmedM username (splitCommaM members) then some gid
        else none
    | _ => none

/-- `user_group_ids_from_text` (user.x lines 361-380). -/
def groupIdsFromTextM (username text : Str) : List Str :=
  (splitLinesM text).filterMap (fun line => groupLineGidM line username)

def findUserByNameM (users : List UserRecM) (username : Str) : Option UserRecM :=
  match users with
  | [] => none
  | u :: us => if u.username = username then some u else findUserByNameM us username

theorem user_parse_text_mem_iff (username : Str) (text : Str) :
    (∀ u : UserRecM, u ∈ parsePasswdTextM text ↔
      ∃ line ∈ splitLinesM text, parsePasswdLineM line = some u) ∧
    (∀ g : GroupRecM, g ∈ parseGroupTextM text ↔
      ∃ line ∈ splitLinesM text, parseGroupLineM line = some g) ∧
    (∀ gid : Str, gid ∈ groupIdsFromTextM username text ↔
      ∃ line ∈ splitLinesM text, groupLineGidM line username = some gid) := by
  refine ⟨?_, ?_, ?_⟩
  · intro u
    unfold parsePasswdTextM
    rw [List.mem_filterMap]
  · intro g
    unfold parseGroupTextM
    rw [List.mem_filterMap]
  · intro gid
    unfold groupIdsFromTextM
    rw [List.mem_filterMap]

theorem user_parse_text_length_le (username : Str) (text : Str) :
    (parsePasswdTextM text).length ≤ (splitLinesM text).length ∧
    (parseGroupTextM text).length ≤ (splitLinesM text).length ∧
    (groupIdsFromTextM username text).length ≤ (splitLinesM text).length := by
  unfold parsePasswdTextM parseGroupTextM groupIdsFromTextM
  refine ⟨?_, ?_, ?_⟩
  · exact List.length_filterMap_le _ _
  · exact List.length_filterMap_le _ _
  · exact List.length_filterMap_le _ _

theorem user_find_user_in_text_none_iff (text username : Str) :
    findUserByNameM (parsePasswdTextM text) username = none ↔
      ∀ line ∈ splitLinesM text, ∀ u : UserRecM,
        parsePasswdLineM line = some u → u.username ≠ username := by
  have hlist : ∀ users : List UserRecM,
      findUserByNameM users username = none ↔
        ∀ u ∈ users, u.username ≠ username := by
    intro users
    induction users with
    | nil => simp [findUserByNameM]
    | cons u us ih =>
        unfold findUserByNameM
        by_cases h : u.username = username
        · rw [ite_eq_left h]
          constructor
          · intro hh; cases hh
          · intro hall
            exact ((hall u (by simp)) h).elim
        · rw [ite_eq_right h]
          rw [ih]
          constructor
          · intro hall v hv
            rcases List.mem_cons.mp hv with rfl | hv'
            · exact h
            · exact hall v hv'
          · intro hall v hv
            exact hall v (List.mem_cons.mpr (Or.inr hv))
  rw [hlist]
  constructor
  · intro hall line hline u hparse
    exact hall u (((user_parse_text_mem_iff username text).1 u).mpr
      ⟨line, hline, hparse⟩)
  · intro hall u hu
    rcases (((user_parse_text_mem_iff username text).1 u).mp hu) with
      ⟨line, hline, hparse⟩
    exact hall line hline u hparse

end UserMore

end XDesign.Stdlib.PlatformNetPathMore
