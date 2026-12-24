/-
  XDesign.Stdlib.NetHTTPMoreD
  ---------------------------
  Lean 4 contract model (Init/core only, no Mathlib) for additional pure
  function families in `stdlib/ext/http/nethttp.x` that are complementary to
  `StdlibNetHTTPMoreC`, `StdlibNetHTTPMoreB`, `StdlibHTTP2`, `StdlibHTTPMoreC`,
  `StdlibHTTPSmallMore`, `StdlibHTTPPlatformMore`, `StdlibNet2`, `StdlibNet2b`
  and `StdlibExtMop`:

  * Cookie parsing/validation, tolerant Cookie-header parsing, Set-Cookie
    attribute folding, cookie <-> cookie-jar conversion and Cookie header
    rendering (`nethttp_cookie_valid`, `nethttp_parse_cookie`,
    `nethttp_parse_cookie_header_tolerant`, `nethttp_parse_same_site`,
    `nethttp_parse_set_cookie`, `nethttp_cookie_to_jar_cookie`,
    `nethttp_cookie_from_jar_cookie`, `nethttp_cookie_header_from_jar`).
  * Multipart request Content-Type boundary extraction and static-file
    content-type selection / MIME-by-extension table
    (`nethttp_multipart_boundary`, `nethttp_mime_by_extension`,
    `nethttp_dir_serve_content_type`).
  * Content sniffing (`nethttp_detect_content_type`), including the HTML
    whitespace-prefix signature table, magic prefixes, BOM checks and the
    512-byte UTF-8/text heuristic.
  * Inline byte-range and If-Modified-Since handling in
    `nethttp_serve_content`, plus Content-Range / payload shaping.
  * Listen-address splitting, host/port formatting and the HTTP/2 session key
    (`nethttp_split_listen_addr`, `nethttp_format_host_port`,
    `nethttp_h2_session_key`).
  * CORS bypass path glob matching (`nethttp_path_pattern_match`).
  * HTTP date helpers (`nethttp_format_time`, `nethttp_month_number`,
    `nethttp_parse_clock_token`).
  * Protocol-version comparison, request replay/close predicates, server
    keep-alive, response reuse, protocol configuration / ALPN and response
    writer finish action (`nethttp_request_proto_at_least`,
    `nethttp_request_wants_close`, `nethttp_request_is_replayable`,
    `nethttp_server_request_keep_alive`, `nethttp_response_can_reuse`,
    `nethttp_protocols_allow_http2`, `nethttp_protocols_allow_h2c`,
    `nethttp_transport_alpn_protos`, `nethttp_response_writer_finish`).

  Conventions
  * Text and bytes are `List Nat` of character/byte codes; `lit` converts
    fixed string literals.  `Except Str α` models `Result<T, Error>` with
    diagnostic text; `Option` is used where only presence matters.
  * Runtime/parse/base64/URL/filesystem/clock boundaries are abstract or
    passed as parameters; only the pure record shaping, branching, scanning
    and arithmetic around them is proved.
  * Proofs are complete in Lean core without host-side evaluation, deprecated
    conditional eliminators, or list-index update helpers.  See
    `formal/ProofLedgerNetHTTPMoreD.md`.
-/
import Init

set_option maxRecDepth 8000

namespace XDesign.Stdlib.NetHTTPMoreD

abbrev Str := List Nat
abbrev Bytes := List Nat

def lit (s : String) : Str := s.toList.map Char.toNat

-- ===========================================================================
-- Shared ASCII/string helpers
-- ===========================================================================

def strPrefix : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => (a == b) && strPrefix as bs

def firstIs (c : Nat) : Str → Bool
  | [] => false
  | x :: _ => x == c

def lastIs (c : Nat) (s : Str) : Bool :=
  match s.reverse with
  | [] => false
  | x :: _ => x == c

def findChar (target : Nat) : Str → Option Nat
  | [] => none
  | c :: cs =>
      if c = target then some 0
      else match findChar target cs with
        | none => none
        | some i => some (i + 1)

def containsChar (target : Nat) : Str → Bool
  | [] => false
  | c :: cs => c == target || containsChar target cs

def lastIndexCharAux (c : Nat) : Str → Nat → Option Nat
  | [], _ => none
  | x :: xs, idx =>
      if x = c then
        match lastIndexCharAux c xs (idx + 1) with
        | some j => some j
        | none => some idx
      else lastIndexCharAux c xs (idx + 1)

def lastIndexChar (c : Nat) (s : Str) : Option Nat := lastIndexCharAux c s 0

def lowerChar (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def upperChar (c : Nat) : Nat :=
  if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

def lowerStr : Str → Str
  | [] => []
  | c :: cs => lowerChar c :: lowerStr cs

def upperStr : Str → Str
  | [] => []
  | c :: cs => upperChar c :: upperStr cs

def splitOnAux (sep : Nat) (curRev : Str) (rest : Str) (out : List Str) : List Str :=
  match rest with
  | [] => (curRev.reverse :: out).reverse
  | c :: cs =>
      if c = sep then splitOnAux sep [] cs (curRev.reverse :: out)
      else splitOnAux sep (c :: curRev) cs out

def splitOn (sep : Nat) (s : Str) : List Str := splitOnAux sep [] s []

def isAsciiSpace (c : Nat) : Bool :=
  c == 32 || c == 9 || c == 10 || c == 13

def trimLeftAscii : Str → Str
  | [] => []
  | c :: cs => if isAsciiSpace c then trimLeftAscii cs else c :: cs

def trimRightAscii (s : Str) : Str := (trimLeftAscii s.reverse).reverse

def trimAscii (s : Str) : Str := trimRightAscii (trimLeftAscii s)

def natStrAux : Nat → Nat → Str
  | 0, n => [48 + n % 10]
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else natStrAux fuel (n / 10) ++ [48 + n % 10]

def natStr (n : Nat) : Str := natStrAux (n + 1) n

@[simp] theorem ite_same_self (p : Prop) [Decidable p] {α : Type} (a : α) :
    (if p then a else a) = a := by
  by_cases h : p
  · rw [ite_eq_left h]
  · rw [ite_eq_right h]

theorem moreD_lowerChar_upperChar (c : Nat) : lowerChar (upperChar c) = lowerChar c := by
  unfold lowerChar upperChar
  by_cases hup : 97 ≤ c ∧ c ≤ 122
  · have hnot : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
    have hlow : 65 ≤ c - 32 ∧ c - 32 ≤ 90 := by omega
    rw [ite_eq_left hup]
    rw [ite_eq_left hlow]
    rw [ite_eq_right hnot]
    omega
  · rw [ite_eq_right hup]

theorem moreD_lowerStr_upperStr (s : Str) : lowerStr (upperStr s) = lowerStr s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      simp only [upperStr, lowerStr]
      rw [moreD_lowerChar_upperChar c, ih]

-- ===========================================================================
-- 1. Cookies: validation, Cookie header parsing, Set-Cookie, jar rules
-- ===========================================================================

def isTokenChar (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57) || decide (65 ≤ c ∧ c ≤ 90) ||
    decide (97 ≤ c ∧ c ≤ 122) ||
    decide (c = 33 ∨ c = 35 ∨ c = 36 ∨ c = 37 ∨ c = 38) ||
    decide (c = 39 ∨ c = 42 ∨ c = 43 ∨ c = 45 ∨ c = 46) ||
    decide (c = 94 ∨ c = 95 ∨ c = 96 ∨ c = 124 ∨ c = 126)

def validToken (s : Str) : Bool := !s.isEmpty && s.all isTokenChar

theorem validToken_true_iff (s : Str) :
    validToken s = true ↔ s ≠ [] ∧ ∀ c ∈ s, isTokenChar c = true := by
  cases s with
  | nil => simp [validToken]
  | cons c cs => simp [validToken, List.all_eq_true]

def isHeaderValueByte (c : Nat) : Bool :=
  c == 9 || (decide (32 ≤ c) && !(c == 127))

def validHeaderValue (s : Str) : Bool := s.all isHeaderValueByte

theorem validHeaderValue_true_iff (s : Str) :
    validHeaderValue s = true ↔ ∀ c ∈ s, c = 9 ∨ (32 ≤ c ∧ c ≠ 127) := by
  unfold validHeaderValue
  rw [List.all_eq_true]
  constructor
  · intro h c hc
    have hc' := h c hc
    unfold isHeaderValueByte at hc'
    by_cases h9 : c = 9
    · exact Or.inl h9
    · have hbeq : (c == 9) = false := by simp [h9]
      rw [hbeq] at hc'
      simp only [Bool.false_or] at hc'
      rw [Bool.and_eq_true] at hc'
      rcases hc' with ⟨h1, h2⟩
      refine Or.inr ⟨of_decide_eq_true h1, ?_⟩
      intro h127
      rw [h127] at h2
      simp at h2
  · intro h c hc
    unfold isHeaderValueByte
    by_cases h9 : c = 9
    · subst h9
      simp
    · have hbeq : (c == 9) = false := by simp [h9]
      rw [hbeq]
      have hc' := h c hc
      rcases hc' with h9' | ⟨hle, hne⟩
      · exact absurd h9' h9
      · simp [decide_eq_true hle, hne]

def isCookieValueOk (x : Nat) : Bool :=
  !(decide (x < 32) || (x == 127))

theorem cookieValueOk_true_iff (v : Str) :
    v.all isCookieValueOk = true ↔ ∀ x ∈ v, ¬(x < 32 ∨ x = 127) := by
  rw [List.all_eq_true]
  constructor
  · intro h x hx
    have hx' := h x hx
    unfold isCookieValueOk at hx'
    by_cases hlt : x < 32
    · simp [decide_eq_true hlt] at hx'
    · by_cases hx127 : x = 127
      · subst hx127
        simp at hx'
      · intro hor
        rcases hor with hlt' | h127'
        · exact hlt hlt'
        · exact hx127 h127'
  · intro h x hx
    unfold isCookieValueOk
    have hx' := h x hx
    have hnotlt : ¬ x < 32 := fun hlt => hx' (Or.inl hlt)
    have hne : x ≠ 127 := fun he => hx' (Or.inr he)
    have hd : decide (x < 32) = false := by simp [hnotlt]
    have h127 : (x == 127) = false := by simp [hne]
    simp [hd, h127]

inductive SameSite where
  | default
  | lax
  | strict
  | none
  deriving DecidableEq, Repr

def parseSameSite (t : Str) : SameSite :=
  let l := lowerStr t
  if l = lit "lax" then .lax
  else if l = lit "strict" then .strict
  else if l = lit "none" then .none
  else .default

structure Cookie where
  name : Str
  value : Str
  quoted : Bool
  path : Str
  domain : Str
  expires : Str
  rawExpires : Str
  maxAge : Int
  secure : Bool
  httpOnly : Bool
  sameSite : SameSite
  partitioned : Bool
  raw : Str
  unparsed : List Str
  deriving DecidableEq, Repr

def blankCookie (name value : Str) : Cookie :=
  { name := name, value := value, quoted := false, path := [],
    domain := [], expires := [], rawExpires := [], maxAge := 0,
    secure := false, httpOnly := false, sameSite := .default,
    partitioned := false, raw := [], unparsed := [] }

def mkCookie (name value raw : Str) (quoted : Bool) : Cookie :=
  { blankCookie name value with quoted := quoted, raw := raw }

def setCookieBase (line name value : Str) (quoted : Bool) : Cookie :=
  { blankCookie name value with quoted := quoted, raw := line }

structure JarCookie where
  name : Str
  value : Str
  domain : Str
  path : Str
  secure : Bool
  httpOnly : Bool
  expires : Str
  maxAge : Int
  hostOnly : Bool
  deriving DecidableEq, Repr

/-- `nethttp_cookie_valid` (`nethttp.x:664-690`). -/
def cookieValid (c : Cookie) : Except Str Unit :=
  if c.name = [] then .error (lit "http: invalid Cookie.Name")
  else if ¬ (validToken c.name = true) then .error (lit "http: invalid Cookie.Name")
  else if ¬ (c.value.all isCookieValueOk = true) then .error (lit "http: invalid Cookie.Value")
  else if ¬ (validHeaderValue c.path = true) then .error (lit "http: invalid Cookie.Path")
  else if ¬ (validHeaderValue c.domain = true) then .error (lit "http: invalid Cookie.Domain")
  else if c.maxAge < 0 ∧ c.maxAge ≠ -1 then .error (lit "http: invalid Cookie.MaxAge")
  else .ok ()

theorem nethttp_cookieValid_ok_iff (c : Cookie) :
    cookieValid c = .ok () ↔
      c.name ≠ [] ∧ validToken c.name = true ∧
      c.value.all isCookieValueOk = true ∧
      validHeaderValue c.path = true ∧
      validHeaderValue c.domain = true ∧
      ¬(c.maxAge < 0 ∧ c.maxAge ≠ -1) := by
  unfold cookieValid
  by_cases hn : c.name = []
  · simp [hn]
  · rw [ite_eq_right hn]
    by_cases ht : validToken c.name = true
    · rw [ite_eq_right (fun h => h ht)]
      by_cases hv : c.value.all isCookieValueOk = true
      · rw [ite_eq_right (fun h => h hv)]
        by_cases hp : validHeaderValue c.path = true
        · rw [ite_eq_right (fun h => h hp)]
          by_cases hd : validHeaderValue c.domain = true
          · rw [ite_eq_right (fun h => h hd)]
            by_cases hm : c.maxAge < 0 ∧ c.maxAge ≠ -1
            · rw [ite_eq_left hm]
              simp [hn, ht, hv, hp, hd, hm]
            · rw [ite_eq_right hm]
              simp [hn, ht, hv, hp, hd, hm]
          · rw [ite_eq_left hd]
            simp [hn, ht, hv, hp, hd]
        · rw [ite_eq_left hp]
          simp [hn, ht, hv, hp]
      · rw [ite_eq_left hv]
        simp [hn, ht, hv]
    · rw [ite_eq_left ht]
      simp [hn, ht]

theorem nethttp_cookieValid_examples :
    cookieValid (blankCookie (lit "sid") (lit "abc")) = .ok () ∧
    cookieValid (blankCookie [] (lit "x")) =
        .error (lit "http: invalid Cookie.Name") ∧
    cookieValid (blankCookie (lit "a b") (lit "x")) =
        .error (lit "http: invalid Cookie.Name") ∧
    cookieValid (blankCookie (lit "a") [97, 1, 98]) =
        .error (lit "http: invalid Cookie.Value") ∧
    cookieValid (blankCookie (lit "a") [97, 127]) =
        .error (lit "http: invalid Cookie.Value") ∧
    cookieValid
        { blankCookie (lit "a") (lit "x") with path := [13] } =
        .error (lit "http: invalid Cookie.Path") ∧
    cookieValid
        { blankCookie (lit "a") (lit "x") with domain := [10] } =
        .error (lit "http: invalid Cookie.Domain") ∧
    cookieValid
        { blankCookie (lit "a") (lit "x") with maxAge := -2 } =
        .error (lit "http: invalid Cookie.MaxAge") ∧
    cookieValid
        { blankCookie (lit "a") (lit "x") with maxAge := -1 } = .ok () ∧
    cookieValid
        { blankCookie (lit "a") [32, 126] with
          path := [9, 65], domain := lit "example.com",
          maxAge := 3600 } = .ok () := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

def needsQuoteChar (c : Nat) : Bool :=
  c < 33 || c = 34 || c = 44 || c = 59 || c = 92 || c = 127

def quoteBody : Str → Str
  | [] => []
  | c :: cs =>
      if c = 34 ∨ c = 92 then 92 :: c :: quoteBody cs
      else if 32 ≤ c ∧ c < 127 then c :: quoteBody cs
      else quoteBody cs

/-- `nethttp_cookie_quote_value` (`nethttp.x:692-719`).  Quoting laws
    themselves are covered by `StdlibNetHTTPMoreC`; this is the local helper
    used by response/serialization models here. -/
def cookieQuote (v : Str) : Str :=
  if v.any needsQuoteChar then 34 :: quoteBody v ++ [34] else v

def unquoteBody : Str → Str
  | [] => []
  | c :: cs =>
      if c = 92 then
        match cs with
        | [] => [92]
        | d :: ds => d :: unquoteBody ds
      else c :: unquoteBody cs

def cookieUnquoteValue (t : Str) : Str × Bool :=
  if 2 ≤ t.length && firstIs 34 t && lastIs 34 t then
    ((t.drop 1).take (t.length - 2) |> unquoteBody, true)
  else (t, false)

def parseCookieParts : List Str → Except Str (List Cookie)
  | [] => .ok []
  | p :: ps =>
      let part := trimAscii p
      if part = [] then parseCookieParts ps
      else
        match findChar 61 part with
        | none => .error (lit "http: invalid cookie")
        | some pos =>
            let name := trimAscii (part.take pos)
            let rawValue := trimAscii (part.drop (pos + 1))
            if name = [] ∨ ¬ (validToken name = true) then
              .error (lit "http: invalid Cookie.Name")
            else
              match parseCookieParts ps with
              | .error e => .error e
              | .ok rest =>
                  let (v, q) := cookieUnquoteValue rawValue
                  .ok (mkCookie name v part q :: rest)

/-- `nethttp_parse_cookie` (`nethttp.x:779-811`). -/
def parseCookie (line : Str) : Except Str (List Cookie) :=
  if trimAscii line = [] then
    .error (lit "http: invalid Cookie header")
  else
    parseCookieParts (splitOn 59 line)

theorem nethttp_parseCookie_empty (line : Str) (h : trimAscii line = []) :
    parseCookie line = .error (lit "http: invalid Cookie header") := by
  unfold parseCookie
  rw [ite_eq_left h]

theorem nethttp_parseCookie_examples :
    parseCookie (lit "a=1; b=two") =
        .ok [mkCookie (lit "a") (lit "1") (lit "a=1") false,
             mkCookie (lit "b") (lit "two") (lit "b=two") false] ∧
    parseCookie (lit "a=\"x y\"; ; b=z") =
        .ok [mkCookie (lit "a") (lit "x y") (lit "a=\"x y\"") true,
             mkCookie (lit "b") (lit "z") (lit "b=z") false] ∧
    parseCookie (lit "a=\"x\\\"y\"") =
        .ok [mkCookie (lit "a") (lit "x\"y") (lit "a=\"x\\\"y\"") true] ∧
    parseCookie (lit "  ") =
        .error (lit "http: invalid Cookie header") ∧
    parseCookie (lit "novalue") =
        .error (lit "http: invalid cookie") ∧
    parseCookie (lit "a=1; bad") =
        .error (lit "http: invalid cookie") ∧
    parseCookie (lit "a b=1") =
        .error (lit "http: invalid Cookie.Name") ∧
    parseCookie (lit "a=1; =2") =
        .error (lit "http: invalid Cookie.Name") := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

def parseTolerantPart (p : Str) : Option Cookie :=
  let part := trimAscii p
  if part = [] then none
  else
    match findChar 61 part with
    | none => none
    | some pos =>
        let name := trimAscii (part.take pos)
        let rawValue := trimAscii (part.drop (pos + 1))
        if name = [] ∨ ¬ (validToken name = true) then none
        else
          let (v, q) := cookieUnquoteValue rawValue
          some (mkCookie name v part q)

def tolerantParts : List Str → List Cookie
  | [] => []
  | p :: ps =>
      match parseTolerantPart p with
      | none => tolerantParts ps
      | some c => c :: tolerantParts ps

/-- `nethttp_parse_cookie_header_tolerant` (`nethttp.x:1853-1879`). -/
def parseCookieHeaderTolerant (line : Str) : List Cookie :=
  tolerantParts (splitOn 59 line)

theorem nethttp_parseCookieHeader_examples :
    parseCookieHeaderTolerant (lit "a=1; ; bad; b=\"x y\"; =z; c=3") =
      [mkCookie (lit "a") (lit "1") (lit "a=1") false,
       mkCookie (lit "b") (lit "x y") (lit "b=\"x y\"") true,
       mkCookie (lit "c") (lit "3") (lit "c=3") false] ∧
    parseCookieHeaderTolerant [] = [] ∧
    parseCookieHeaderTolerant (lit ";;") = [] := by
  exact ⟨rfl, rfl, rfl⟩

theorem nethttp_parseCookieHeader_names (line : Str) :
    ∀ c ∈ parseCookieHeaderTolerant line,
      c.name ≠ [] ∧ validToken c.name = true := by
  unfold parseCookieHeaderTolerant
  have hpart : ∀ p c, parseTolerantPart p = some c →
      c.name ≠ [] ∧ validToken c.name = true := by
    intro p c h
    unfold parseTolerantPart at h
    by_cases hemp : trimAscii p = []
    · rw [ite_eq_left hemp] at h; simp at h
    · rw [ite_eq_right hemp] at h
      cases hfind : findChar 61 (trimAscii p) with
      | none => simp [hfind] at h
      | some pos =>
          simp only [hfind] at h
          by_cases hbad : trimAscii ((trimAscii p).take pos) = [] ∨
              ¬ (validToken (trimAscii ((trimAscii p).take pos)) = true)
          · rw [ite_eq_left hbad] at h; simp at h
          · rw [ite_eq_right hbad] at h
            have hne : trimAscii ((trimAscii p).take pos) ≠ [] := by
              intro he; exact hbad (Or.inl he)
            have ht : validToken (trimAscii ((trimAscii p).take pos)) = true := by
              by_cases hv : validToken (trimAscii ((trimAscii p).take pos)) = true
              · exact hv
              · exact False.elim (hbad (Or.inr hv))
            simp only [Option.some.injEq] at h
            constructor
            · rw [← h]; exact hne
            · rw [← h]; exact ht
  generalize splitOn 59 line = parts
  induction parts with
  | nil => intro c hc; simp [tolerantParts] at hc
  | cons p ps ih =>
      intro c hc
      unfold tolerantParts at hc
      cases hp : parseTolerantPart p with
      | none =>
          simp only [hp] at hc
          exact ih c hc
      | some ck =>
          simp only [hp] at hc
          rcases List.mem_cons.mp hc with hceq | hmem
          · subst c
            exact hpart p ck hp
          · exact ih c hmem

theorem nethttp_parseSameSite_examples :
    parseSameSite (lit "lax") = .lax ∧
    parseSameSite (lit "LAX") = .lax ∧
    parseSameSite (lit "Strict") = .strict ∧
    parseSameSite (lit "NONE") = .none ∧
    parseSameSite (lit "default") = .default ∧
    parseSameSite [] = .default := by decide

def decAux : Str → Nat → Bool → Option Nat
  | [], acc, _seen => if _seen then some acc else none
  | c :: cs, acc, _seen =>
      if 48 ≤ c ∧ c ≤ 57 then decAux cs (acc * 10 + (c - 48)) true
      else none

/-- Base-10 `parse.integer` shape for ordinary small inputs (sign + digits);
    overflow bounds are not modeled. -/
def parseIntDec (s : Str) : Option Int :=
  match s with
  | [] => none
  | 43 :: rest =>
      match decAux rest 0 false with
      | some n => some (Int.ofNat n)
      | none => none
  | 45 :: rest =>
      match decAux rest 0 false with
      | some n => some (-(Int.ofNat n))
      | none => none
  | _ =>
      match decAux s 0 false with
      | some n => some (Int.ofNat n)
      | none => none

def applySetAttr (parseInt : Str → Option Int) (c : Cookie) (p : Str) : Cookie :=
  let part := trimAscii p
  if part = [] then c
  else
    match findChar 61 part with
    | some apos =>
        let attr := lowerStr (trimAscii (part.take apos))
        let attrValue := trimAscii (part.drop (apos + 1))
        if attr = lit "path" then { c with path := attrValue }
        else if attr = lit "domain" then { c with domain := attrValue }
        else if attr = lit "expires" then
          { c with expires := attrValue, rawExpires := attrValue }
        else if attr = lit "max-age" then
          match parseInt attrValue with
          | some seconds => { c with maxAge := seconds }
          | none => { c with unparsed := c.unparsed ++ [part] }
        else if attr = lit "samesite" then
          { c with sameSite := parseSameSite attrValue }
        else { c with unparsed := c.unparsed ++ [part] }
    | none =>
        let attr := lowerStr part
        if attr = lit "secure" then { c with secure := true }
        else if attr = lit "httponly" then { c with httpOnly := true }
        else if attr = lit "partitioned" then { c with partitioned := true }
        else { c with unparsed := c.unparsed ++ [part] }

def applySetAttrs (parseInt : Str → Option Int) : Cookie → List Str → Cookie
  | c, [] => c
  | c, p :: ps => applySetAttrs parseInt (applySetAttr parseInt c p) ps

def parseSetCookieWith (parseInt : Str → Option Int) (line : Str) : Except Str Cookie :=
  match splitOn 59 line with
  | [] => .error (lit "http: invalid Set-Cookie header")
  | firstRaw :: rest =>
      let first := trimAscii firstRaw
      match findChar 61 first with
      | none => .error (lit "http: invalid Set-Cookie header")
      | some pos =>
          let name := trimAscii (first.take pos)
          let rawValue := trimAscii (first.drop (pos + 1))
          if name = [] ∨ ¬ (validToken name = true) then
            .error (lit "http: invalid Cookie.Name")
          else
            let (v, q) := cookieUnquoteValue rawValue
            let c0 := { (blankCookie name v) with quoted := q, raw := line }
            .ok (applySetAttrs parseInt c0 rest)

/-- `nethttp_parse_set_cookie` (`nethttp.x:821-890`) with the decimal
    `.max-age` parser abstracted by the `parseInt` parameter. -/
def parseSetCookie (line : Str) : Except Str Cookie :=
  parseSetCookieWith parseIntDec line

theorem nethttp_parseSetCookie_examples :
    parseSetCookie (lit "sid=xyz") =
      .ok (setCookieBase (lit "sid=xyz") (lit "sid") (lit "xyz") false) ∧
    parseSetCookie (lit "sid=\"a b\"; Path=/app; Domain=ex.com; Expires=Wed; Max-Age=60; Secure; HttpOnly; Partitioned; SameSite=Strict") =
      .ok { (setCookieBase (lit "sid=\"a b\"; Path=/app; Domain=ex.com; Expires=Wed; Max-Age=60; Secure; HttpOnly; Partitioned; SameSite=Strict") (lit "sid") (lit "a b") true) with
        path := lit "/app", domain := lit "ex.com",
        expires := lit "Wed", rawExpires := lit "Wed",
        maxAge := 60, secure := true, httpOnly := true,
        partitioned := true, sameSite := .strict } ∧
    parseSetCookie (lit "a=1; Foo=bar; Flag; Max-Age=abc; samesite=lax") =
      .ok { (setCookieBase (lit "a=1; Foo=bar; Flag; Max-Age=abc; samesite=lax") (lit "a") (lit "1") false) with
        sameSite := .lax,
        unparsed := [lit "Foo=bar", lit "Flag", lit "Max-Age=abc"] } ∧
    parseSetCookie (lit " SID = val ; PATH = /p ; Secure ") =
      .ok { (setCookieBase (lit " SID = val ; PATH = /p ; Secure ") (lit "SID") (lit "val") false) with
        path := lit "/p", secure := true } := by
  exact ⟨rfl, rfl, rfl, rfl⟩

theorem nethttp_parseSetCookie_errors :
    parseSetCookie [] = .error (lit "http: invalid Set-Cookie header") ∧
    parseSetCookie (lit "novalue") =
        .error (lit "http: invalid Set-Cookie header") ∧
    parseSetCookie (lit " =x") =
        .error (lit "http: invalid Cookie.Name") ∧
    parseSetCookie (lit "a b=x") =
        .error (lit "http: invalid Cookie.Name") := by
  exact ⟨rfl, rfl, rfl, rfl⟩

def cookieToJar (c : Cookie) : JarCookie :=
  { name := c.name, value := c.value, domain := c.domain, path := c.path,
    secure := c.secure, httpOnly := c.httpOnly,
    expires := if c.expires = [] then c.rawExpires else c.expires,
    maxAge := c.maxAge, hostOnly := c.domain = [] }

theorem nethttp_cookieToJar_laws (c : Cookie) :
    (cookieToJar c).hostOnly = (c.domain = []) ∧
    (cookieToJar c).expires =
      (if c.expires = [] then c.rawExpires else c.expires) ∧
    (cookieToJar c).name = c.name ∧
    (cookieToJar c).value = c.value ∧
    (cookieToJar c).path = c.path ∧
    (cookieToJar c).secure = c.secure ∧
    (cookieToJar c).httpOnly = c.httpOnly ∧
    (cookieToJar c).maxAge = c.maxAge := by
  simp [cookieToJar]

def cookieFromJar (jc : JarCookie) : Cookie :=
  { blankCookie jc.name jc.value with
    path := jc.path, domain := jc.domain, secure := jc.secure,
    httpOnly := jc.httpOnly, expires := jc.expires,
    rawExpires := jc.expires, maxAge := jc.maxAge }

theorem nethttp_cookieJar_roundtrip (jc : JarCookie)
    (h : jc.hostOnly = (jc.domain = [])) :
    cookieToJar (cookieFromJar jc) = jc := by
  cases jc with
  | mk name value domain path secure httpOnly expires maxAge hostOnly =>
      cases hostOnly <;> simp_all [cookieFromJar, cookieToJar, blankCookie]
      all_goals exact ite_same_self (expires = []) expires

def cookieHeader : List Cookie → Str
  | [] => []
  | c :: cs =>
      c.name ++ [61] ++ cookieQuote c.value ++
        (match cs with
          | [] => []
          | _ => lit "; " ++ cookieHeader cs)

theorem nethttp_cookieHeader_laws :
    cookieHeader [] = [] ∧
    (∀ c : Cookie,
      cookieHeader [c] = c.name ++ [61] ++ cookieQuote c.value) ∧
    cookieHeader [mkCookie (lit "a") (lit "1") (lit "a=1") false,
                  mkCookie (lit "b") (lit "x y") (lit "b=\"x y\"") true] =
      lit "a=1; b=\"x y\"" := by
  constructor
  · rfl
  constructor
  · intro c
    simp [cookieHeader]
  · decide

-- ===========================================================================
-- 2. Multipart boundary extraction, MIME-by-extension, sniffing
-- ===========================================================================

def unquoteQuoted (raw : Str) : Str :=
  if 2 ≤ raw.length ∧ firstIs 34 raw ∧ lastIs 34 raw then
    (raw.drop 1).take (raw.length - 2)
  else raw

def findBoundaryParam : List Str → Option Str
  | [] => none
  | p :: ps =>
      let param := trimAscii p
      match findChar 61 param with
      | none => findBoundaryParam ps
      | some epos =>
          let name := lowerStr (trimAscii (param.take epos))
          if name = lit "boundary" then
            let v := unquoteQuoted (trimAscii (param.drop (epos + 1)))
            if v = [] then findBoundaryParam ps else some v
          else findBoundaryParam ps

/-- `nethttp_multipart_boundary` (`nethttp.x:1750-1785`). -/
def multipartBoundary (contentType : Str) : Option Str :=
  if !strPrefix (lit "multipart/") (lowerStr contentType) then none
  else
    match findChar 59 contentType with
    | none => none
    | some pos =>
        findBoundaryParam (splitOn 59 (contentType.drop (pos + 1)))

theorem findBoundaryParam_some_nonempty (params : List Str) (b : Str)
    (h : findBoundaryParam params = some b) : b ≠ [] := by
  induction params with
  | nil => simp [findBoundaryParam] at h
  | cons p ps ih =>
      unfold findBoundaryParam at h
      dsimp only at h
      cases hf : findChar 61 (trimAscii p) with
      | none =>
          simp only [hf] at h
          exact ih h
      | some epos =>
          simp only [hf] at h
          by_cases hn : lowerStr (trimAscii ((trimAscii p).take epos)) = lit "boundary"
          · rw [ite_eq_left hn] at h
            by_cases hv : unquoteQuoted (trimAscii ((trimAscii p).drop (epos + 1))) = []
            · rw [ite_eq_left hv] at h
              exact ih h
            · rw [ite_eq_right hv] at h
              simp only [Option.some.injEq] at h
              rw [← h]
              exact hv
          · rw [ite_eq_right hn] at h
            exact ih h

theorem nethttp_multipartBoundary_examples :
    multipartBoundary (lit "multipart/form-data; boundary=abc") =
        some (lit "abc") ∧
    multipartBoundary (lit "MULTIPART/mixed; boundary=\"abc def\"") =
        some (lit "abc def") ∧
    multipartBoundary (lit "multipart/form-data; charset=utf-8; Boundary = xyz ; foo=1") =
        some (lit "xyz") ∧
    multipartBoundary (lit "multipart/form-data; boundary=one; boundary=two") =
        some (lit "one") ∧
    multipartBoundary (lit "multipart/form-data; boundary=; boundary=ok") =
        some (lit "ok") ∧
    multipartBoundary (lit "multipart/form-data; boundary=\"\"; boundary=ok") =
        some (lit "ok") ∧
    multipartBoundary (lit "multipart/form-data; boundary; boundary=z") =
        some (lit "z") ∧
    multipartBoundary (lit "multipart/form-data; boundary=abc;") =
        some (lit "abc") ∧
    multipartBoundary (lit "application/json; boundary=x") = none ∧
    multipartBoundary (lit "multipart/form-data") = none ∧
    multipartBoundary (lit "multipart/form-data; boundary=\"\"") = none ∧
    multipartBoundary [] = none := by decide

theorem nethttp_multipartBoundary_some_nonempty (contentType b : Str)
    (h : multipartBoundary contentType = some b) : b ≠ [] := by
  unfold multipartBoundary at h
  by_cases hpre : (!strPrefix (lit "multipart/") (lowerStr contentType)) = true
  · rw [ite_eq_left hpre] at h
    simp at h
  · rw [ite_eq_right hpre] at h
    cases hf : findChar 59 contentType with
    | none => simp [hf] at h
    | some pos =>
        simp only [hf] at h
        exact findBoundaryParam_some_nonempty _ b h

-- ------------------------------------------------------------------- MIME map

/-- `nethttp_mime_by_extension` (`nethttp.x:3372-3395`). -/
def mimeByExtension (ext : Str) : Str :=
  let lower := lowerStr ext
  if lower = lit ".html" || lower = lit ".htm" then lit "text/html; charset=utf-8"
  else if lower = lit ".css" then lit "text/css; charset=utf-8"
  else if lower = lit ".js" || lower = lit ".mjs" then lit "text/javascript; charset=utf-8"
  else if lower = lit ".json" then lit "application/json"
  else if lower = lit ".xml" then lit "application/xml"
  else if lower = lit ".txt" then lit "text/plain; charset=utf-8"
  else if lower = lit ".svg" then lit "image/svg+xml"
  else if lower = lit ".png" then lit "image/png"
  else if lower = lit ".jpg" || lower = lit ".jpeg" then lit "image/jpeg"
  else if lower = lit ".gif" then lit "image/gif"
  else if lower = lit ".webp" then lit "image/webp"
  else if lower = lit ".ico" then lit "image/x-icon"
  else if lower = lit ".pdf" then lit "application/pdf"
  else if lower = lit ".wasm" then lit "application/wasm"
  else if lower = lit ".zip" then lit "application/zip"
  else if lower = lit ".gz" then lit "application/gzip"
  else if lower = lit ".mp3" then lit "audio/mpeg"
  else if lower = lit ".mp4" then lit "video/mp4"
  else if lower = lit ".woff" then lit "font/woff"
  else if lower = lit ".woff2" then lit "font/woff2"
  else lit "application/octet-stream"

theorem nethttp_mimeByExtension_examples :
    mimeByExtension (lit ".html") = lit "text/html; charset=utf-8" ∧
    mimeByExtension (lit ".HTM") = lit "text/html; charset=utf-8" ∧
    mimeByExtension (lit ".css") = lit "text/css; charset=utf-8" ∧
    mimeByExtension (lit ".mjs") = lit "text/javascript; charset=utf-8" ∧
    mimeByExtension (lit ".JSON") = lit "application/json" ∧
    mimeByExtension (lit ".jpeg") = lit "image/jpeg" ∧
    mimeByExtension (lit ".woff2") = lit "font/woff2" ∧
    mimeByExtension (lit ".bin") = lit "application/octet-stream" ∧
    mimeByExtension [] = lit "application/octet-stream" := by decide

theorem nethttp_mimeByExtension_case (ext : Str) :
    mimeByExtension (upperStr ext) = mimeByExtension ext := by
  unfold mimeByExtension
  rw [moreD_lowerStr_upperStr]

-- ----------------------------------------------------------------- sniffing

def sniffBytesMatch (data : Bytes) (offset : Nat) (pattern : Str) : Bool :=
  if data.length < offset + pattern.length then false
  else (data.drop offset).take pattern.length == pattern

def sniffBytesMatchCI (data : Bytes) (offset : Nat) (pattern : Str) : Bool :=
  if data.length < offset + pattern.length then false
  else
    ((data.drop offset).take pattern.length).map lowerChar ==
      pattern.map lowerChar

def isSniffWs (b : Nat) : Bool :=
  b == 9 || b == 10 || b == 12 || b == 13 || b == 32

def skipSniffWsAux (data : Bytes) : Nat → Nat → Nat
  | 0, i => i
  | fuel + 1, i =>
      if i < data.length then
        if isSniffWs (data.getD i 0) then skipSniffWsAux data fuel (i + 1)
        else i
      else i

def skipSniffWs (data : Bytes) : Nat :=
  skipSniffWsAux data (data.length + 1) 0

def htmlTags : List Str :=
  [lit "<!DOCTYPE HTML", lit "<HTML", lit "<HEAD", lit "<SCRIPT",
   lit "<IFRAME", lit "<H1", lit "<DIV", lit "<FONT", lit "<TABLE",
   lit "<A", lit "<STYLE", lit "<TITLE", lit "<B", lit "<BODY", lit "<BR",
   lit "<P", lit "<!--"]

def isSniffBinary (b : Nat) : Bool :=
  (decide (b < 32) && !(b == 9) && !(b == 10) && !(b == 12) && !(b == 13)) ||
    (b == 127)

def utf8SeqLen (b : Nat) : Nat :=
  if 194 ≤ b ∧ b ≤ 223 then 2
  else if 224 ≤ b ∧ b ≤ 239 then 3
  else if 240 ≤ b ∧ b ≤ 244 then 4
  else 0

def contCheckAux (data : Bytes) (j : Nat) : Nat → Nat → Bool
  | 0, _ => true
  | fuel + 1, k =>
      if j + k ≥ data.length then true
      else
        let c := data.getD (j + k) 0
        if c < 128 || c > 191 then false
        else contCheckAux data j fuel (k + 1)

def sniffTextAux (data : Bytes) : Nat → Nat → Bool
  | 0, _ => true
  | fuel + 1, j =>
      let limit := Nat.min data.length 512
      if j ≥ limit then true
      else
        let b := data.getD j 0
        if isSniffBinary b then false
        else if b < 128 then sniffTextAux data fuel (j + 1)
        else
          let seq := utf8SeqLen b
          if seq = 0 then false
          else if contCheckAux data j (seq - 1) 1 then
            sniffTextAux data fuel (j + seq)
          else false

def sniffTextLike (data : Bytes) : Bool :=
  sniffTextAux data (Nat.min data.length 512 + 1) 0

def mPdf : Str := lit "%PDF-"
def mPs : Str := lit "%!PS-Adobe-"
def mGif87 : Str := lit "GIF87a"
def mGif89 : Str := lit "GIF89a"
def mPng : Str := [137, 80, 78, 71, 13, 10, 26, 10]
def mJpeg : Str := [255, 216, 255]
def mPk : Str := [80, 75, 3, 4]
def mRar : Str := [82, 97, 114, 33, 26, 7]
def mGzip : Str := [31, 139, 8]
def mWasm : Str := [0, 97, 115, 109]
def mTtf : Str := [0, 1, 0, 0]
def mWebm : Str := [26, 69, 223, 163]
def mBom8 : Str := [239, 187, 191]
def mBomBE : Str := [254, 255]
def mBomLE : Str := [255, 254]

/-- `nethttp_detect_content_type` (`nethttp.x:3397-3485`). -/
def detectContentType (data : Bytes) : Str :=
  let n := data.length
  if n = 0 then lit "text/plain; charset=utf-8"
  else
    let i := skipSniffWs data
    if htmlTags.any (fun tag => sniffBytesMatchCI data i tag) then
      lit "text/html; charset=utf-8"
    else if sniffBytesMatchCI data 0 (lit "<?xml") then
      lit "text/xml; charset=utf-8"
    else if sniffBytesMatch data 0 mPdf then lit "application/pdf"
    else if sniffBytesMatch data 0 mPs then lit "application/postscript"
    else if sniffBytesMatch data 0 mGif87 || sniffBytesMatch data 0 mGif89 then
      lit "image/gif"
    else if sniffBytesMatch data 0 mPng then lit "image/png"
    else if decide (3 ≤ n) && sniffBytesMatch data 0 mJpeg then
      lit "image/jpeg"
    else if sniffBytesMatch data 0 (lit "BM") then lit "image/bmp"
    else if sniffBytesMatch data 0 (lit "RIFF") &&
        sniffBytesMatch data 8 (lit "WEBP") then lit "image/webp"
    else if sniffBytesMatch data 0 (lit "MThd") then lit "audio/midi"
    else if sniffBytesMatch data 0 (lit "ID3") then lit "audio/mpeg"
    else if sniffBytesMatch data 0 (lit "OggS") then lit "application/ogg"
    else if sniffBytesMatch data 0 (lit "RIFF") &&
        sniffBytesMatch data 8 (lit "WAVE") then lit "audio/wave"
    else if sniffBytesMatch data 0 (lit "RIFF") &&
        sniffBytesMatch data 8 (lit "AVI ") then lit "video/avi"
    else if sniffBytesMatch data 0 mPk then lit "application/zip"
    else if sniffBytesMatch data 0 mRar then lit "application/x-rar-compressed"
    else if sniffBytesMatch data 0 mGzip then lit "application/x-gzip"
    else if sniffBytesMatch data 0 mWasm then lit "application/wasm"
    else if sniffBytesMatch data 0 (lit "wOFF") then lit "font/woff"
    else if sniffBytesMatch data 0 (lit "wOF2") then lit "font/woff2"
    else if sniffBytesMatch data 0 (lit "OTTO") then lit "font/otf"
    else if sniffBytesMatch data 0 mTtf then lit "font/ttf"
    else if sniffBytesMatch data 0 mWebm then lit "video/webm"
    else if decide (12 ≤ n) && sniffBytesMatch data 4 (lit "ftyp") then
      lit "video/mp4"
    else if sniffBytesMatch data 0 mBom8 then lit "text/plain; charset=utf-8"
    else if sniffBytesMatch data 0 mBomBE then
      lit "text/plain; charset=utf-16be"
    else if sniffBytesMatch data 0 mBomLE then
      lit "text/plain; charset=utf-16le"
    else if sniffTextLike data then lit "text/plain; charset=utf-8"
    else lit "application/octet-stream"

theorem nethttp_detectContentType_empty_html :
    detectContentType [] = lit "text/plain; charset=utf-8" ∧
    detectContentType (lit "hello\nworld") = lit "text/plain; charset=utf-8" ∧
    detectContentType (lit "\t\r\n   ") = lit "text/plain; charset=utf-8" ∧
    detectContentType (lit "<!DOCTYPE html><html>") =
        lit "text/html; charset=utf-8" ∧
    detectContentType (lit " \t\n<HtMl><body>") =
        lit "text/html; charset=utf-8" ∧
    detectContentType (lit "<!-- comment") =
        lit "text/html; charset=utf-8" ∧
    detectContentType (lit "<body class=x>") =
        lit "text/html; charset=utf-8" ∧
    detectContentType (lit "plain <html> not at start") =
        lit "text/plain; charset=utf-8" := by decide

theorem nethttp_detectContentType_magic_bom :
    detectContentType (lit "<?xml version=\"1.0\"?>") =
        lit "text/xml; charset=utf-8" ∧
    detectContentType (lit "%PDF-1.7") = lit "application/pdf" ∧
    detectContentType (lit "%!PS-Adobe-3.0") = lit "application/postscript" ∧
    detectContentType (lit "GIF87a123") = lit "image/gif" ∧
    detectContentType (lit "GIF89a123") = lit "image/gif" ∧
    detectContentType (mPng ++ [1, 2, 3]) = lit "image/png" ∧
    detectContentType (mJpeg ++ [1]) = lit "image/jpeg" ∧
    detectContentType (lit "BM123") = lit "image/bmp" ∧
    detectContentType (lit "RIFF" ++ [0, 0, 0, 0] ++ lit "WEBP") =
        lit "image/webp" ∧
    detectContentType (lit "RIFF" ++ [0, 0, 0, 0] ++ lit "WAVE") =
        lit "audio/wave" ∧
    detectContentType (lit "RIFF" ++ [0, 0, 0, 0] ++ lit "AVI ") =
        lit "video/avi" ∧
    detectContentType (lit "MThd....") = lit "audio/midi" ∧
    detectContentType (lit "ID3xxxx") = lit "audio/mpeg" ∧
    detectContentType (lit "OggSxxxx") = lit "application/ogg" ∧
    detectContentType (mPk ++ [9]) = lit "application/zip" ∧
    detectContentType (mRar ++ [9]) = lit "application/x-rar-compressed" ∧
    detectContentType (mGzip ++ [9]) = lit "application/x-gzip" ∧
    detectContentType (mWasm ++ [9]) = lit "application/wasm" ∧
    detectContentType (lit "wOFFxxxx") = lit "font/woff" ∧
    detectContentType (lit "wOF2xxxx") = lit "font/woff2" ∧
    detectContentType (lit "OTTOxxxx") = lit "font/otf" ∧
    detectContentType (mTtf ++ [9]) = lit "font/ttf" ∧
    detectContentType (mWebm ++ [9]) = lit "video/webm" ∧
    detectContentType ([0, 0, 0, 0] ++ lit "ftyp" ++ [0, 0, 0, 0]) =
        lit "video/mp4" ∧
    detectContentType mBom8 = lit "text/plain; charset=utf-8" ∧
    detectContentType mBomBE = lit "text/plain; charset=utf-16be" ∧
    detectContentType mBomLE = lit "text/plain; charset=utf-16le" := by decide

theorem nethttp_detectContentType_text_binary :
    detectContentType (lit "abc\tdef\r\n" ++ [12]) =
        lit "text/plain; charset=utf-8" ∧
    detectContentType [0] = lit "application/octet-stream" ∧
    detectContentType [1] = lit "application/octet-stream" ∧
    detectContentType [11] = lit "application/octet-stream" ∧
    detectContentType [127] = lit "application/octet-stream" ∧
    detectContentType [128] = lit "application/octet-stream" ∧
    detectContentType [193] = lit "application/octet-stream" ∧
    detectContentType [194, 128] = lit "text/plain; charset=utf-8" ∧
    detectContentType [195] = lit "text/plain; charset=utf-8" ∧
    detectContentType [195, 32] = lit "application/octet-stream" ∧
    detectContentType [226, 130, 172] = lit "text/plain; charset=utf-8" ∧
    detectContentType [244, 143, 191, 191] = lit "text/plain; charset=utf-8" ∧
    detectContentType [245, 128, 128, 128] = lit "application/octet-stream" ∧
    detectContentType ([0, 0, 0, 0] ++ lit "ftyp") =
        lit "application/octet-stream" := by decide

/-- `nethttp_dir_serve_content_type` (`nethttp.x:3683-3690`), with
    `path.extension` abstracted by an already-extracted extension parameter. -/
def dirServeContentType (ext : Str) (content : Bytes) : Str :=
  let ctype := mimeByExtension ext
  if ext = [] ∨ ctype = lit "application/octet-stream" then
    detectContentType content
  else ctype

theorem nethttp_dirServeContentType_examples :
    dirServeContentType (lit ".txt") [0] =
        lit "text/plain; charset=utf-8" ∧
    dirServeContentType (lit ".json") [0] = lit "application/json" ∧
    dirServeContentType (lit ".bin") (lit "<HTML>") =
        lit "text/html; charset=utf-8" ∧
    dirServeContentType [] mPng = lit "image/png" ∧
    dirServeContentType (lit ".bin") [] =
        lit "text/plain; charset=utf-8" := by decide

-- ===========================================================================
-- 3. Byte-range / conditional handling in nethttp_serve_content
-- ===========================================================================

inductive RangeOutcome where
  | full
  | slice (start stop : Nat)
  | unsatisfiable
  deriving DecidableEq, Repr

def parseRangeFirst (spec : Str) : Str :=
  match findChar 44 spec with
  | some pos => spec.take pos
  | none => spec

def rangeFinish (total : Int) (s e : Int) (valid0 : Bool) : RangeOutcome :=
  if valid0 = true ∧ ¬ (s < 0 ∨ s ≥ total ∨ e < s) then
    let e2 := if e ≥ total then total - 1 else e
    .slice s.toNat e2.toNat
  else .unsatisfiable

/-- Inline range parser from `nethttp_serve_content` (`nethttp.x:3710-3768`).
    `total` is the content length (nonnegative in source), kept as `Int` to
    mirror the source's `e = total - 1` initialization on empty content. -/
def parseRange (hdr : Str) (total : Int) : RangeOutcome :=
  if !strPrefix (lit "bytes=") hdr then .full
  else
    let first := parseRangeFirst (hdr.drop 6)
    match findChar 45 first with
    | none => .full
    | some pos =>
        let startText := trimAscii (first.take pos)
        let endText := trimAscii (first.drop (pos + 1))
        let (s, e, valid0) :=
          if startText = [] then
            match parseIntDec endText with
            | some suffix =>
                if suffix ≤ 0 then (0, total - 1, false)
                else if suffix < total then (total - suffix, total - 1, true)
                else (0, total - 1, true)
            | none => (0, total - 1, false)
          else
            match parseIntDec startText with
            | none => (0, total - 1, false)
            | some sv =>
                if endText = [] then (sv, total - 1, true)
                else
                  match parseIntDec endText with
                  | some ev => (sv, ev, true)
                  | none => (0, total - 1, false)
        rangeFinish total s e valid0

def rangePayload (content : Bytes) : RangeOutcome → Bytes
  | .slice s e => (content.drop s).take (e + 1 - s)
  | _ => content

def rangeStatus : RangeOutcome → Nat
  | .full => 200
  | .slice _ _ => 206
  | .unsatisfiable => 416

def rangeContentRange (total : Nat) : RangeOutcome → Option Str
  | .full => none
  | .slice s e =>
      some (lit "bytes " ++ natStr s ++ [45] ++ natStr e ++ [47] ++ natStr total)
  | .unsatisfiable => some (lit "bytes */" ++ natStr total)

def modifiedSinceStatus (ims formatted : Str) : Option Nat :=
  if ims ≠ [] ∧ ims = formatted then some 304 else none

theorem nethttp_parseRange_examples :
    parseRange [] 10 = .full ∧
    parseRange (lit "range=0-1") 10 = .full ∧
    parseRange (lit "bytes=") 10 = .full ∧
    parseRange (lit "bytes=0-4") 10 = .slice 0 4 ∧
    parseRange (lit "bytes=2-") 10 = .slice 2 9 ∧
    parseRange (lit "bytes=0-") 10 = .slice 0 9 ∧
    parseRange (lit "bytes=-3") 10 = .slice 7 9 ∧
    parseRange (lit "bytes=-10") 10 = .slice 0 9 ∧
    parseRange (lit "bytes=-20") 10 = .slice 0 9 ∧
    parseRange (lit "bytes=0-0") 1 = .slice 0 0 ∧
    parseRange (lit "bytes=5-100") 10 = .slice 5 9 ∧
    parseRange (lit "bytes= 1 - 3 ") 10 = .slice 1 3 ∧
    parseRange (lit "bytes=0-1, 5-6") 10 = .slice 0 1 := by decide

theorem nethttp_parseRange_invalid :
    parseRange (lit "bytes=10-12") 10 = .unsatisfiable ∧
    parseRange (lit "bytes=5-2") 10 = .unsatisfiable ∧
    parseRange (lit "bytes=-0") 10 = .unsatisfiable ∧
    parseRange (lit "bytes=-") 10 = .unsatisfiable ∧
    parseRange (lit "bytes=a-b") 10 = .unsatisfiable ∧
    parseRange (lit "bytes=1-2-3") 10 = .unsatisfiable ∧
    parseRange (lit "bytes=0-4") 0 = .unsatisfiable ∧
    parseRange (lit "bytes=-5") 0 = .unsatisfiable := by decide

theorem nethttp_rangeOutput_laws :
    (∀ (content : Bytes) (s e : Nat),
      s ≤ e → e < content.length →
      (rangePayload content (.slice s e)).length = e + 1 - s) ∧
    rangePayload (lit "abcdef") .full = lit "abcdef" ∧
    rangePayload (lit "abcdef") (.slice 2 4) = lit "cde" ∧
    rangeStatus .full = 200 ∧
    rangeStatus (.slice 0 4) = 206 ∧
    rangeStatus .unsatisfiable = 416 ∧
    rangeContentRange 10 (.slice 0 4) = some (lit "bytes 0-4/10") ∧
    rangeContentRange 10 .unsatisfiable = some (lit "bytes */10") ∧
    rangeContentRange 10 .full = none ∧
    modifiedSinceStatus [] (lit "Mon") = none ∧
    modifiedSinceStatus (lit "Mon") (lit "Mon") = some 304 ∧
    modifiedSinceStatus (lit "Tue") (lit "Mon") = none := by
  constructor
  · intro content s e hs he
    unfold rangePayload
    rw [List.length_take, List.length_drop]
    have hle : e + 1 - s ≤ content.length - s := by omega
    rw [Nat.min_eq_left hle]
  · decide

theorem nethttp_parseRange_partial_bounds (hdr : Str) (total : Int) (s e : Nat)
    (htotal : 0 ≤ total)
    (h : parseRange hdr total = .slice s e) :
    s ≤ e ∧ (e : Int) < total ∧ (s : Int) < total := by
  have hfin : ∀ (s0 e0 : Int) (v0 : Bool),
      rangeFinish total s0 e0 v0 = .slice s e →
      s ≤ e ∧ (e : Int) < total ∧ (s : Int) < total := by
    intro s0 e0 v0 hh
    unfold rangeFinish at hh
    by_cases hv : (v0 = true ∧ ¬ (s0 < 0 ∨ s0 ≥ total ∨ e0 < s0))
    · rw [ite_eq_left hv] at hh
      dsimp only at hh
      have hs0 : 0 ≤ s0 := by omega
      have hst : s0 < total := by omega
      have hse : s0 ≤ e0 := by omega
      by_cases hclamp : e0 ≥ total
      · rw [ite_eq_left hclamp] at hh
        injection hh with hs he
        have hsI : (s : Int) = s0 := by
          rw [← hs]
          exact Int.toNat_of_nonneg hs0
        have heI : (e : Int) = total - 1 := by
          rw [← he]
          exact Int.toNat_of_nonneg (by omega)
        exact ⟨by omega, by omega, by omega⟩
      · rw [ite_eq_right hclamp] at hh
        injection hh with hs he
        have hsI : (s : Int) = s0 := by
          rw [← hs]
          exact Int.toNat_of_nonneg hs0
        have heI : (e : Int) = e0 := by
          rw [← he]
          exact Int.toNat_of_nonneg (by omega)
        exact ⟨by omega, by omega, by omega⟩
    · rw [ite_eq_right hv] at hh
      simp at hh
  unfold parseRange at h
  by_cases hpre : (!strPrefix (lit "bytes=") hdr) = true
  · rw [ite_eq_left hpre] at h
    simp at h
  · rw [ite_eq_right hpre] at h
    cases hf : findChar 45 (parseRangeFirst (hdr.drop 6)) with
    | none =>
        simp only [hf] at h
        simp at h
    | some pos =>
        simp only [hf] at h
        exact hfin _ _ _ h

-- ===========================================================================
-- 4. Listen address, host:port formatting and HTTP/2 session key
-- ===========================================================================

def formatHostPort (host : Str) (port : Nat) : Str :=
  if containsChar 58 host then
    lit "[" ++ host ++ lit "]:" ++ natStr port
  else host ++ lit ":" ++ natStr port

def parseListenPort (host portText : Str) : Except Str (Str × Nat) :=
  if portText = lit "http" then .ok (host, 80)
  else if portText = lit "https" then .ok (host, 443)
  else
    match parseIntDec portText with
    | some p =>
        if 0 ≤ p ∧ p ≤ 65535 then .ok (host, p.toNat)
        else .error (lit "http: invalid listen port")
    | none => .error (lit "http: invalid listen port")

/-- `nethttp_split_listen_addr` (`nethttp.x:11490-11531`). -/
def splitListenAddrText (text : Str) : Except Str (Str × Nat) :=
  if firstIs 91 text then
    match findChar 93 text with
    | none => .error (lit "http: invalid listen address")
    | some pos =>
        let host := (text.drop 1).take (pos - 1)
        let portText :=
          if pos + 1 < text.length ∧ text.getD (pos + 1) 0 = 58 then
            text.drop (pos + 2)
          else []
        parseListenPort host portText
  else
    match lastIndexChar 58 text with
    | none => .error (lit "http: missing port in address")
    | some pos =>
        let host := text.take pos
        let portText := text.drop (pos + 1)
        parseListenPort host portText

def splitListenAddr (addr : Str) : Except Str (Str × Nat) :=
  splitListenAddrText (if addr = [] then lit ":http" else addr)

/-- `nethttp_h2_session_key` (`nethttp.x:6421-6425`). -/
def h2SessionKey (scheme host protocol : Str) (port : Nat) (isTls : Bool) : Str :=
  scheme ++ lit "://" ++ host ++ [58] ++ natStr port ++ [124] ++ protocol ++
    [124] ++ (if isTls then [49] else [48])

theorem nethttp_formatHostPort_laws :
    formatHostPort (lit "example.com") 80 = lit "example.com:80" ∧
    formatHostPort (lit "::1") 8080 = lit "[::1]:8080" ∧
    formatHostPort (lit "") 0 = lit ":0" ∧
    (∀ host port, containsChar 58 host = true →
       formatHostPort host port = lit "[" ++ host ++ lit "]:" ++ natStr port) ∧
    (∀ host port, containsChar 58 host = false →
       formatHostPort host port = host ++ lit ":" ++ natStr port) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · decide
  · decide
  · decide
  · intro host port h
    unfold formatHostPort
    rw [ite_eq_left h]
  · intro host port h
    unfold formatHostPort
    have hnot : ¬ (containsChar 58 host = true) := by
      intro hh
      rw [h] at hh
      simp at hh
    rw [ite_eq_right hnot]

theorem nethttp_h2SessionKey_laws :
    h2SessionKey (lit "https") (lit "example.com") (lit "h2") 443 true =
        lit "https://example.com:443|h2|1" ∧
    h2SessionKey (lit "http") (lit "h") (lit "h2c") 80 false =
        lit "http://h:80|h2c|0" ∧
    (∀ scheme host protocol port tls,
      (h2SessionKey scheme host protocol port tls).length =
        scheme.length + 3 + host.length + 1 + (natStr port).length + 1 +
        protocol.length + 1 + 1) := by
  refine ⟨?_, ?_, ?_⟩
  · decide
  · decide
  · intro scheme host protocol port tls
    cases tls <;> simp [h2SessionKey, List.length_append, lit] <;> omega

theorem nethttp_splitListenAddr_examples :
    splitListenAddr [] = .ok ([], 80) ∧
    splitListenAddr (lit ":http") = .ok ([], 80) ∧
    splitListenAddr (lit ":https") = .ok ([], 443) ∧
    splitListenAddr (lit ":8080") = .ok ([], 8080) ∧
    splitListenAddr (lit "localhost:0") = .ok (lit "localhost", 0) ∧
    splitListenAddr (lit "127.0.0.1:65535") =
        .ok (lit "127.0.0.1", 65535) ∧
    splitListenAddr (lit "::1:80") = .ok (lit "::1", 80) ∧
    splitListenAddr (lit "[::1]:8080") = .ok (lit "::1", 8080) ∧
    splitListenAddr (lit "[::1]:https") = .ok (lit "::1", 443) := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem nethttp_splitListenAddr_errors :
    splitListenAddr (lit "localhost") =
        .error (lit "http: missing port in address") ∧
    splitListenAddr (lit "[::1") =
        .error (lit "http: invalid listen address") ∧
    splitListenAddr (lit ":65536") =
        .error (lit "http: invalid listen port") ∧
    splitListenAddr (lit ":-1") =
        .error (lit "http: invalid listen port") ∧
    splitListenAddr (lit ":abc") =
        .error (lit "http: invalid listen port") ∧
    splitListenAddr (lit ":") =
        .error (lit "http: invalid listen port") ∧
    splitListenAddr (lit "[::1]") =
        .error (lit "http: invalid listen port") := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem nethttp_splitListenAddr_port_bound (addr host : Str) (port : Nat)
    (h : splitListenAddr addr = .ok (host, port)) : port ≤ 65535 := by
  have hlp : ∀ host0 portText hostOut port0,
      parseListenPort host0 portText = .ok (hostOut, port0) → port0 ≤ 65535 := by
    intro host0 portText hostOut port0 hp
    unfold parseListenPort at hp
    by_cases hh : portText = lit "http"
    · rw [ite_eq_left hh] at hp
      injection hp with hpair
      injection hpair with _ hport
      omega
    · rw [ite_eq_right hh] at hp
      by_cases hs : portText = lit "https"
      · rw [ite_eq_left hs] at hp
        injection hp with hpair
        injection hpair with _ hport
        omega
      · rw [ite_eq_right hs] at hp
        cases hparse : parseIntDec portText with
        | none =>
            rw [hparse] at hp
            simp at hp
        | some p =>
            rw [hparse] at hp
            dsimp only at hp
            by_cases hrange : 0 ≤ p ∧ p ≤ 65535
            · rw [ite_eq_left hrange] at hp
              injection hp with hpair
              injection hpair with _ hport
              have hpl : p.toNat ≤ 65535 := by omega
              omega
            · rw [ite_eq_right hrange] at hp
              simp at hp
  have htext : ∀ text host0 port0,
      splitListenAddrText text = .ok (host0, port0) → port0 ≤ 65535 := by
    intro text host0 port0 ht
    unfold splitListenAddrText at ht
    by_cases hbr : firstIs 91 text = true
    · rw [ite_eq_left hbr] at ht
      cases hf : findChar 93 text with
      | none =>
          rw [hf] at ht
          simp at ht
      | some pos =>
          rw [hf] at ht
          dsimp only at ht
          exact hlp _ _ _ _ ht
    · rw [ite_eq_right hbr] at ht
      cases hc : lastIndexChar 58 text with
      | none =>
          rw [hc] at ht
          simp at ht
      | some pos =>
          rw [hc] at ht
          dsimp only at ht
          exact hlp _ _ _ _ ht
  unfold splitListenAddr at h
  exact htext _ _ _ h

-- ===========================================================================
-- 5. CORS bypass path pattern matching (glob)
-- ===========================================================================

/-- Glob matcher for `nethttp_path_pattern_match` (`nethttp.x:2902-2927`);
    `'*'` is byte 42.  The source uses an in-place two-pointer/backtrack loop;
    this recursive specification is observationally equivalent on patterns and
    targets (the same classic glob language). -/
def globMatch : Str → Str → Bool
  | [], t => t.isEmpty
  | 42 :: ps, t =>
      globMatch ps t ||
        (match t with
          | [] => false
          | _ :: cs => globMatch (42 :: ps) cs)
  | _ :: _, [] => false
  | p :: ps, c :: cs => (p == c) && globMatch ps cs
termination_by p t => p.length + t.length
decreasing_by
  all_goals (simp_wf <;> try omega)
  all_goals omega

theorem nethttp_pathPatternMatch_single_star (t : Str) :
    globMatch [42] t = true := by
  induction t with
  | nil => simp [globMatch]
  | cons c cs ih => simp [globMatch, ih]

theorem nethttp_pathPatternMatch_no_star (p t : Str) (h : ¬ 42 ∈ p) :
    globMatch p t = (p == t) := by
  induction p generalizing t with
  | nil =>
      cases t with
      | nil => simp [globMatch]
      | cons c cs => simp [globMatch]
  | cons c cs ih =>
      have hc : c ≠ 42 := by
        intro hc; exact h (by simp [hc])
      have hcs : ¬ 42 ∈ cs := by
        intro hmem; exact h (by simp [hmem])
      cases t with
      | nil => simp [globMatch]
      | cons d ds => simp [globMatch, ih ds hcs]

theorem nethttp_pathPatternMatch_examples :
    globMatch [] [] = true ∧
    globMatch [] (lit "a") = false ∧
    globMatch (lit "*") [] = true ∧
    globMatch (lit "*") (lit "abc") = true ∧
    globMatch (lit "a") (lit "a") = true ∧
    globMatch (lit "a") (lit "b") = false ∧
    globMatch (lit "/api/*") (lit "/api/v1/x") = true ∧
    globMatch (lit "/api/*") (lit "/api/") = true ∧
    globMatch (lit "/api/*") (lit "/other") = false ∧
    globMatch (lit "*.js") (lit "app.js") = true ∧
    globMatch (lit "*.js") (lit ".js") = true ∧
    globMatch (lit "*.js") (lit "app.jsx") = false ∧
    globMatch (lit "a*b*c") (lit "axxbyyc") = true ∧
    globMatch (lit "a*b*c") (lit "axxbyy") = false ∧
    globMatch (lit "/api/*/edit") (lit "/api/a/b/edit") = true ∧
    globMatch (lit "/api/*/edit") (lit "/api/edit") = false ∧
    globMatch (lit "**") (lit "abc") = true ∧
    globMatch (lit "*a*b*") (lit "xxaxxbzz") = true ∧
    globMatch (lit "*a*b*") (lit "xxaxx") = false := by
  simp [globMatch, lit]

-- ===========================================================================
-- 6. HTTP date formatting / clock parsing helpers
-- ===========================================================================

structure TimeParts where
  weekday : Nat
  day : Nat
  month : Nat
  year : Nat
  hour : Nat
  minute : Nat
  second : Nat
  deriving DecidableEq, Repr

def weekdayName : Nat → Str
  | 0 => lit "Sun"
  | 1 => lit "Mon"
  | 2 => lit "Tue"
  | 3 => lit "Wed"
  | 4 => lit "Thu"
  | 5 => lit "Fri"
  | 6 => lit "Sat"
  | _ => []

def monthName : Nat → Str
  | 1 => lit "Jan"
  | 2 => lit "Feb"
  | 3 => lit "Mar"
  | 4 => lit "Apr"
  | 5 => lit "May"
  | 6 => lit "Jun"
  | 7 => lit "Jul"
  | 8 => lit "Aug"
  | 9 => lit "Sep"
  | 10 => lit "Oct"
  | 11 => lit "Nov"
  | 12 => lit "Dec"
  | _ => []

def pad2 (n : Nat) : Str :=
  if n < 10 then [48, 48 + n] else natStr n

/-- `nethttp_format_time` (`nethttp.x:1294-1314`); `time.weekday` and the
    `DateTime` fields are supplied through `TimeParts`. -/
def formatTime (t : TimeParts) : Str :=
  weekdayName t.weekday ++ lit ", " ++ pad2 t.day ++ [32] ++
    monthName t.month ++ [32] ++ natStr t.year ++ [32] ++
    pad2 t.hour ++ [58] ++ pad2 t.minute ++ [58] ++ pad2 t.second ++
    lit " GMT"

/-- `nethttp_month_number` (`nethttp.x:1316-1331`). -/
def monthNumber (text : Str) : Nat :=
  let lower := lowerStr text
  if lower = lit "jan" then 1
  else if lower = lit "feb" then 2
  else if lower = lit "mar" then 3
  else if lower = lit "apr" then 4
  else if lower = lit "may" then 5
  else if lower = lit "jun" then 6
  else if lower = lit "jul" then 7
  else if lower = lit "aug" then 8
  else if lower = lit "sep" then 9
  else if lower = lit "oct" then 10
  else if lower = lit "nov" then 11
  else if lower = lit "dec" then 12
  else 0

/-- `nethttp_parse_clock_token` (`nethttp.x:1333-1355`). -/
def parseClockToken (text : Str) : Option (Int × Int × Int) :=
  let parts := splitOn 58 text
  if parts.length = 3 then
    match parts with
    | hp :: mp :: sp :: [] =>
        match parseIntDec hp with
        | some h =>
            match parseIntDec mp with
            | some m =>
                match parseIntDec sp with
                | some s => some (h, m, s)
                | none => none
            | none => none
        | none => none
    | _ => none
  else none

theorem nethttp_formatTime_laws :
    formatTime ⟨4, 2, 1, 2006, 15, 4, 5⟩ =
        lit "Thu, 02 Jan 2006 15:04:05 GMT" ∧
    formatTime ⟨6, 5, 9, 2020, 3, 7, 9⟩ =
        lit "Sat, 05 Sep 2020 03:07:09 GMT" ∧
    formatTime ⟨0, 31, 12, 1999, 23, 59, 59⟩ =
        lit "Sun, 31 Dec 1999 23:59:59 GMT" ∧
    (∀ n, n < 10 → pad2 n = [48, 48 + n] ∧ (pad2 n).length = 2) := by
  refine ⟨by decide, by decide, by decide, ?_⟩
  intro n hn
  unfold pad2
  rw [ite_eq_left hn]
  exact ⟨rfl, rfl⟩

theorem nethttp_monthNumber_examples :
    monthNumber (lit "Jan") = 1 ∧ monthNumber (lit "feb") = 2 ∧
    monthNumber (lit "MAR") = 3 ∧ monthNumber (lit "Apr") = 4 ∧
    monthNumber (lit "may") = 5 ∧ monthNumber (lit "JUN") = 6 ∧
    monthNumber (lit "jul") = 7 ∧ monthNumber (lit "Aug") = 8 ∧
    monthNumber (lit "SEP") = 9 ∧ monthNumber (lit "oct") = 10 ∧
    monthNumber (lit "NOV") = 11 ∧ monthNumber (lit "dec") = 12 ∧
    monthNumber (lit "sept") = 0 ∧ monthNumber [] = 0 ∧
    monthNumber (lit " jan") = 0 := by decide

theorem nethttp_parseClockToken_laws :
    parseClockToken (lit "15:04:05") = some (15, 4, 5) ∧
    parseClockToken (lit "00:00:00") = some (0, 0, 0) ∧
    parseClockToken (lit "1:2:3") = some (1, 2, 3) ∧
    parseClockToken (lit "-1:2:3") = some (-1, 2, 3) ∧
    parseClockToken (lit "1:2") = none ∧
    parseClockToken (lit "1:2:3:4") = none ∧
    parseClockToken (lit "1:a:3") = none ∧
    parseClockToken [] = none ∧
    parseClockToken (lit " 1:2:3") = none ∧
    (∀ text hms, parseClockToken text = some hms →
       (splitOn 58 text).length = 3) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
          by decide, by decide, by decide, ?_⟩
  intro text hms h
  unfold parseClockToken at h
  dsimp only at h
  by_cases hp : (splitOn 58 text).length = 3
  · exact hp
  · rw [ite_eq_right hp] at h
    simp at h

-- ===========================================================================
-- 7. Protocol / client / server / writer state predicates
-- ===========================================================================

def headerValues (headers : List (Str × Str)) (name : Str) : List Str :=
  (headers.filter (fun kv => lowerStr kv.1 == lowerStr name)).map Prod.snd

def headerTokenPresent (headers : List (Str × Str)) (name token : Str) : Bool :=
  let wanted := lowerStr token
  (headerValues headers name).any (fun v =>
    (splitOn 44 v).any (fun part => lowerStr (trimAscii part) == wanted))

structure Version where
  major : Nat
  minor : Nat
  deriving DecidableEq, Repr

/-- Shared model of `nethttp_request_proto_at_least` (`nethttp.x:1984-1988`)
    and `nethttp_response_proto_at_least` (`nethttp.x:2237-2241`). -/
def protoAtLeast (got want : Version) : Bool :=
  if got.major > want.major then true
  else if got.major < want.major then false
  else decide (got.minor ≥ want.minor)

def methodIsSafeForReplay (m : Str) : Bool :=
  let u := upperStr m
  u = lit "GET" || u = lit "HEAD" || u = lit "OPTIONS" ||
    u = lit "TRACE" || u = lit "PUT" || u = lit "DELETE"

structure ReqState where
  method : Str
  bodyLen : Nat
  close : Bool
  headers : List (Str × Str)
  hasGetBody : Bool
  deriving DecidableEq, Repr

def requestWantsClose (r : ReqState) : Bool :=
  r.close || headerTokenPresent r.headers (lit "Connection") (lit "close")

def requestIsReplayable (r : ReqState) : Bool :=
  if r.bodyLen = 0 then true
  else methodIsSafeForReplay r.method || r.hasGetBody

structure ServerKeepState where
  keepAlives : Bool
  reqClose : Bool
  proto : Str
  headers : List (Str × Str)
  deriving DecidableEq, Repr

def serverRequestKeepAlive (s : ServerKeepState) : Bool :=
  if s.keepAlives = false then false
  else if s.reqClose = true then false
  else if headerTokenPresent s.headers (lit "Connection") (lit "close") = true then false
  else if s.proto = lit "HTTP/1.0" then
    headerTokenPresent s.headers (lit "Connection") (lit "keep-alive")
  else true

structure RespReuseState where
  requestKeepAlive : Bool
  respClose : Bool
  statusCode : Nat
  reqMethod : Str
  headers : List (Str × Str)
  deriving DecidableEq, Repr

def responseIsBodyless (method : Str) (status : Nat) : Bool :=
  upperStr method = lit "HEAD" ||
    (decide (100 ≤ status ∧ status < 200) || status = 204 || status = 304)

def responseCanReuse (r : RespReuseState) : Bool :=
  if r.requestKeepAlive = false then false
  else if r.respClose = true then false
  else if r.statusCode = 101 then false
  else if responseIsBodyless r.reqMethod r.statusCode then true
  else if headerTokenPresent r.headers (lit "Transfer-Encoding") (lit "chunked") then true
  else if (headerValues r.headers (lit "Content-Length")).length > 0 then true
  else false

structure ProtocolConfig where
  protocols : Option (Bool × Bool)
  forceAttemptHttp2 : Bool
  hasTlsClientConfig : Bool
  deriving DecidableEq, Repr

def wantHttp2 (t : ProtocolConfig) : Bool :=
  match t.protocols with
  | some (h2, _) => h2
  | none => if t.forceAttemptHttp2 = true then true else !t.hasTlsClientConfig

def protocolsAllowHttp2 (t : ProtocolConfig) : Bool := wantHttp2 t

def protocolsAllowH2c (t : ProtocolConfig) : Bool :=
  match t.protocols with
  | some (_, h2c) => h2c
  | none => false

def transportAlpnProtos (t : ProtocolConfig) : List Str :=
  if wantHttp2 t = true then [lit "h2", lit "http/1.1"]
  else [lit "http/1.1"]

inductive FinishAction where
  | noop
  | sendChunkTerminator
  | sendFinal (includeBody : Bool)
  deriving DecidableEq, Repr

structure WriterState where
  streamHandleZero : Bool
  hijacked : Bool
  sentHeader : Bool
  headersSentChunked : Bool
  headOnly : Bool
  bodyAllowed : Bool
  deriving DecidableEq, Repr

def writerFinishAction (w : WriterState) : FinishAction :=
  if w.streamHandleZero = true ∨ w.hijacked = true then .noop
  else if w.sentHeader = true ∧ w.headersSentChunked = true then
    .sendChunkTerminator
  else if w.sentHeader = true then .noop
  else .sendFinal (!w.headOnly && w.bodyAllowed)

theorem nethttp_protoAtLeast_laws :
    (∀ got want, protoAtLeast got want = true ↔
       want.major < got.major ∨
         (got.major = want.major ∧ want.minor ≤ got.minor)) ∧
    protoAtLeast ⟨1, 1⟩ ⟨1, 0⟩ = true ∧
    protoAtLeast ⟨1, 0⟩ ⟨1, 1⟩ = false ∧
    protoAtLeast ⟨2, 0⟩ ⟨1, 9⟩ = true ∧
    protoAtLeast ⟨1, 9⟩ ⟨2, 0⟩ = false ∧
    protoAtLeast ⟨1, 1⟩ ⟨1, 1⟩ = true := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide⟩
  intro got want
  unfold protoAtLeast
  by_cases hgt : got.major > want.major
  · rw [ite_eq_left hgt]
    simp [hgt]
  · rw [ite_eq_right hgt]
    by_cases hlt : got.major < want.major
    · rw [ite_eq_left hlt]
      have hR : ¬ (want.major < got.major ∨
          (got.major = want.major ∧ want.minor ≤ got.minor)) := by
        intro h
        rcases h with hx | ⟨hx, _⟩ <;> omega
      simp [hR]
    · rw [ite_eq_right hlt]
      have heq : got.major = want.major := by omega
      have h1 : ¬ (want.major < got.major) := by omega
      constructor
      · intro h
        refine Or.inr ⟨heq, ?_⟩
        exact of_decide_eq_true h
      · intro h
        rcases h with hx | ⟨_, hle⟩
        · exact absurd hx h1
        · exact decide_eq_true hle

theorem nethttp_requestWantsClose_laws :
    (∀ r : ReqState, requestWantsClose r = true ↔
       r.close = true ∨
         headerTokenPresent r.headers (lit "Connection") (lit "close") = true) ∧
    requestWantsClose ⟨[], 0, true, [], false⟩ = true ∧
    requestWantsClose
        ⟨[], 0, false, [(lit "Connection", lit "close")], false⟩ = true ∧
    requestWantsClose
        ⟨[], 0, false, [(lit "Connection", lit "keep-alive")], false⟩ = false ∧
    requestWantsClose ⟨[], 0, false, [], false⟩ = false := by
  refine ⟨?_, by decide, by decide, by decide, by decide⟩
  intro r
  unfold requestWantsClose
  cases r.close <;> simp

theorem nethttp_requestIsReplayable_laws :
    (∀ r : ReqState, requestIsReplayable r = true ↔
       r.bodyLen = 0 ∨ methodIsSafeForReplay r.method = true ∨
         r.hasGetBody = true) ∧
    (requestIsReplayable ⟨lit "POST", 10, false, [], false⟩ = false ∧
     requestIsReplayable ⟨lit "GET", 5, false, [], false⟩ = true ∧
     requestIsReplayable ⟨lit "get", 5, false, [], false⟩ = true ∧
     requestIsReplayable ⟨lit "HEAD", 1, false, [], false⟩ = true ∧
     requestIsReplayable ⟨lit "PUT", 1, false, [], false⟩ = true ∧
     requestIsReplayable ⟨lit "DELETE", 1, false, [], false⟩ = true ∧
     requestIsReplayable ⟨lit "OPTIONS", 1, false, [], false⟩ = true ∧
     requestIsReplayable ⟨lit "TRACE", 1, false, [], false⟩ = true ∧
     requestIsReplayable ⟨lit "POST", 1, false, [], true⟩ = true ∧
     requestIsReplayable ⟨lit "PATCH", 1, false, [], false⟩ = false ∧
     requestIsReplayable ⟨lit "POST", 0, false, [], false⟩ = true) := by
  refine ⟨?_, by decide⟩
  intro r
  unfold requestIsReplayable
  by_cases hzero : r.bodyLen = 0
  · rw [ite_eq_left hzero]
    simp [hzero]
  · rw [ite_eq_right hzero]
    constructor
    · intro h
      by_cases hm : methodIsSafeForReplay r.method = true
      · exact Or.inr (Or.inl hm)
      · have hmf : methodIsSafeForReplay r.method = false := by simpa using hm
        have hg : r.hasGetBody = true := by
          rw [hmf] at h
          simpa using h
        exact Or.inr (Or.inr hg)
    · intro h
      rcases h with hz | hm | hg
      · exact absurd hz hzero
      · rw [hm]
        simp
      · rw [hg]
        simp

theorem nethttp_serverRequestKeepAlive_laws :
    (∀ s : ServerKeepState, serverRequestKeepAlive s = true ↔
       s.keepAlives = true ∧ s.reqClose = false ∧
       headerTokenPresent s.headers (lit "Connection") (lit "close") = false ∧
       (s.proto = lit "HTTP/1.0" →
         headerTokenPresent s.headers (lit "Connection") (lit "keep-alive") = true)) ∧
    (serverRequestKeepAlive ⟨true, false, lit "HTTP/1.1", []⟩ = true ∧
     serverRequestKeepAlive ⟨false, false, lit "HTTP/1.1", []⟩ = false ∧
     serverRequestKeepAlive ⟨true, true, lit "HTTP/1.1", []⟩ = false ∧
     serverRequestKeepAlive ⟨true, false, lit "HTTP/1.0", []⟩ = false ∧
     serverRequestKeepAlive
        ⟨true, false, lit "HTTP/1.0",
         [(lit "Connection", lit "Keep-Alive")]⟩ = true ∧
     serverRequestKeepAlive
        ⟨true, false, lit "HTTP/1.1",
         [(lit "Connection", lit "close")]⟩ = false) := by
  refine ⟨?_, by decide⟩
  intro s
  unfold serverRequestKeepAlive
  by_cases hk : s.keepAlives = false
  · rw [ite_eq_left hk]
    simp [hk]
  · rw [ite_eq_right hk]
    have hkt : s.keepAlives = true := by
      cases h : s.keepAlives with
      | false => exact absurd h hk
      | true => rfl
    by_cases hrc : s.reqClose = true
    · rw [ite_eq_left hrc]
      simp [hkt, hrc]
    · rw [ite_eq_right hrc]
      have hrcf : s.reqClose = false := by simpa using hrc
      by_cases hcl : headerTokenPresent s.headers (lit "Connection") (lit "close") = true
      · rw [ite_eq_left hcl]
        simp [hkt, hrcf, hcl]
      · rw [ite_eq_right hcl]
        have hclf : headerTokenPresent s.headers (lit "Connection") (lit "close") = false := by
          simpa using hcl
        by_cases h10 : s.proto = lit "HTTP/1.0"
        · rw [ite_eq_left h10]
          simp [hkt, hrcf, hclf, h10]
        · rw [ite_eq_right h10]
          simp [hkt, hrcf, hclf, h10]

theorem nethttp_responseCanReuse_laws :
    (∀ r : RespReuseState, responseCanReuse r = true ↔
       r.requestKeepAlive = true ∧ r.respClose = false ∧
       r.statusCode ≠ 101 ∧
       (responseIsBodyless r.reqMethod r.statusCode = true ∨
        headerTokenPresent r.headers (lit "Transfer-Encoding") (lit "chunked") = true ∨
        (headerValues r.headers (lit "Content-Length")).length > 0)) ∧
    (responseCanReuse ⟨true, false, 101, lit "HEAD", []⟩ = false ∧
     responseCanReuse ⟨true, false, 200, lit "HEAD", []⟩ = true ∧
     responseCanReuse ⟨true, false, 204, lit "GET", []⟩ = true ∧
     responseCanReuse ⟨true, false, 304, lit "GET", []⟩ = true ∧
     responseCanReuse
        ⟨true, false, 200, lit "GET",
         [(lit "Transfer-Encoding", lit "chunked")]⟩ = true ∧
     responseCanReuse
        ⟨true, false, 200, lit "GET",
         [(lit "Content-Length", lit "5")]⟩ = true ∧
     responseCanReuse ⟨true, false, 200, lit "GET", []⟩ = false ∧
     responseCanReuse ⟨false, false, 200, lit "HEAD", []⟩ = false ∧
     responseCanReuse ⟨true, true, 200, lit "HEAD", []⟩ = false) := by
  refine ⟨?_, by decide⟩
  intro r
  unfold responseCanReuse
  by_cases hka : r.requestKeepAlive = false
  · rw [ite_eq_left hka]
    simp [hka]
  · rw [ite_eq_right hka]
    have hkat : r.requestKeepAlive = true := by
      cases h : r.requestKeepAlive with
      | false => exact absurd h hka
      | true => rfl
    by_cases hcl : r.respClose = true
    · rw [ite_eq_left hcl]
      simp [hkat, hcl]
    · rw [ite_eq_right hcl]
      have hclf : r.respClose = false := by simpa using hcl
      by_cases h101 : r.statusCode = 101
      · rw [ite_eq_left h101]
        simp [hkat, hclf, h101]
      · rw [ite_eq_right h101]
        by_cases hbl : responseIsBodyless r.reqMethod r.statusCode = true
        · rw [ite_eq_left hbl]
          simp [hkat, hclf, h101, hbl]
        · rw [ite_eq_right hbl]
          have hblf : responseIsBodyless r.reqMethod r.statusCode = false := by
            simpa using hbl
          by_cases hck : headerTokenPresent r.headers (lit "Transfer-Encoding") (lit "chunked") = true
          · rw [ite_eq_left hck]
            simp [hkat, hclf, h101, hblf, hck]
          · rw [ite_eq_right hck]
            have hckf : headerTokenPresent r.headers (lit "Transfer-Encoding") (lit "chunked") = false := by
              simpa using hck
            by_cases hlen : (headerValues r.headers (lit "Content-Length")).length > 0
            · rw [ite_eq_left hlen]
              simp [hkat, hclf, h101, hblf, hckf, hlen]
            · rw [ite_eq_right hlen]
              simp [hkat, hclf, h101, hblf, hckf, hlen]

theorem nethttp_protocolConfig_laws :
    protocolsAllowHttp2
        { protocols := some (true, false), forceAttemptHttp2 := false,
          hasTlsClientConfig := true } = true ∧
    protocolsAllowHttp2
        { protocols := some (false, true), forceAttemptHttp2 := true,
          hasTlsClientConfig := false } = false ∧
    protocolsAllowHttp2
        { protocols := none, forceAttemptHttp2 := true,
          hasTlsClientConfig := true } = true ∧
    protocolsAllowHttp2
        { protocols := none, forceAttemptHttp2 := false,
          hasTlsClientConfig := false } = true ∧
    protocolsAllowHttp2
        { protocols := none, forceAttemptHttp2 := false,
          hasTlsClientConfig := true } = false ∧
    protocolsAllowH2c
        { protocols := some (true, true), forceAttemptHttp2 := false,
          hasTlsClientConfig := false } = true ∧
    protocolsAllowH2c
        { protocols := none, forceAttemptHttp2 := true,
          hasTlsClientConfig := false } = false ∧
    (∀ t : ProtocolConfig,
      (wantHttp2 t = true → transportAlpnProtos t = [lit "h2", lit "http/1.1"]) ∧
      (wantHttp2 t = false → transportAlpnProtos t = [lit "http/1.1"]) ∧
      (transportAlpnProtos t).length ≥ 1) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
          by decide, ?_⟩
  intro t
  unfold transportAlpnProtos
  constructor
  · intro h
    rw [ite_eq_left h]
  constructor
  · intro h
    have hnot : ¬ (wantHttp2 t = true) := by
      intro ht
      rw [h] at ht
      simp at ht
    rw [ite_eq_right hnot]
  · by_cases h : wantHttp2 t = true
    · rw [ite_eq_left h]
      simp
    · rw [ite_eq_right h]
      simp

theorem nethttp_writerFinishAction_laws :
    (∀ w : WriterState,
      (w.streamHandleZero = true ∨ w.hijacked = true) →
        writerFinishAction w = .noop) ∧
    (∀ w : WriterState,
      w.streamHandleZero = false → w.hijacked = false →
      w.sentHeader = true → w.headersSentChunked = true →
        writerFinishAction w = .sendChunkTerminator) ∧
    (∀ w : WriterState,
      w.streamHandleZero = false → w.hijacked = false →
      w.sentHeader = true → w.headersSentChunked = false →
        writerFinishAction w = .noop) ∧
    (∀ w : WriterState,
      w.streamHandleZero = false → w.hijacked = false →
      w.sentHeader = false →
        writerFinishAction w = .sendFinal (!w.headOnly && w.bodyAllowed)) ∧
    (writerFinishAction ⟨true, false, false, false, false, true⟩ = .noop ∧
     writerFinishAction ⟨false, false, true, true, false, true⟩ =
        .sendChunkTerminator ∧
     writerFinishAction ⟨false, false, true, false, false, true⟩ = .noop ∧
     writerFinishAction ⟨false, false, false, false, false, true⟩ =
        .sendFinal true ∧
     writerFinishAction ⟨false, false, false, false, true, true⟩ =
        .sendFinal false) := by
  refine ⟨?_, ?_, ?_, ?_, by decide⟩
  · intro w h
    unfold writerFinishAction
    rw [ite_eq_left h]
  · intro w hz hh hsh hck
    unfold writerFinishAction
    have h1 : ¬ (w.streamHandleZero = true ∨ w.hijacked = true) := by
      intro hor
      rcases hor with h | h
      · rw [hz] at h; simp at h
      · rw [hh] at h; simp at h
    rw [ite_eq_right h1]
    rw [ite_eq_left (show w.sentHeader = true ∧ w.headersSentChunked = true from ⟨hsh, hck⟩)]
  · intro w hz hh hsh hck
    unfold writerFinishAction
    have h1 : ¬ (w.streamHandleZero = true ∨ w.hijacked = true) := by
      intro hor
      rcases hor with h | h
      · rw [hz] at h; simp at h
      · rw [hh] at h; simp at h
    rw [ite_eq_right h1]
    have h2 : ¬ (w.sentHeader = true ∧ w.headersSentChunked = true) := by
      intro hp
      rcases hp with ⟨hp1, hp2⟩
      rw [hck] at hp2
      simp at hp2
    rw [ite_eq_right h2]
    rw [ite_eq_left hsh]
  · intro w hz hh hsh
    unfold writerFinishAction
    have h1 : ¬ (w.streamHandleZero = true ∨ w.hijacked = true) := by
      intro hor
      rcases hor with h | h
      · rw [hz] at h; simp at h
      · rw [hh] at h; simp at h
    rw [ite_eq_right h1]
    have h2 : ¬ (w.sentHeader = true ∧ w.headersSentChunked = true) := by
      intro hp
      rcases hp with ⟨hp1, hp2⟩
      rw [hsh] at hp1
      simp at hp1
    rw [ite_eq_right h2]
    have h3 : ¬ (w.sentHeader = true) := by
      intro hs
      rw [hsh] at hs
      simp at hs
    rw [ite_eq_right h3]

end XDesign.Stdlib.NetHTTPMoreD
