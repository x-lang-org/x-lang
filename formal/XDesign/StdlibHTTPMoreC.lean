/-
  XDesign.Stdlib.HTTPMoreC
  ------------------------
  Complementary Lean 4 contract models (core/Init only, no Mathlib) for pure
  algorithmic slices of seven `stdlib/ext/http` modules, chosen to avoid the
  contracts already proved in `StdlibHTTP2`, `StdlibNet2`, `StdlibNet2b`,
  `StdlibHTTPSmallMore`, `StdlibHTTPPlatformMore`, `StdlibNetHTTPMoreB`,
  `StdlibTimeNetTextMore` and `StdlibExtMop`:

  * `stdlib/ext/http/http.x`       - header validity/trim/lower helpers, port,
    chunk-size and Content-Length parsers, immutable header list algebra,
    body framing branch logic;
  * `stdlib/ext/http/httputil.x`   - hex nibble, chunk-size line parsing,
    chunked body decoder and chunked-reader slicing;
  * `stdlib/ext/http/textproto.x`  - buffered byte reader, colon search,
    field/value byte predicates, writer priority and printf-line append;
  * `stdlib/ext/http/rpc.x`        - client call state/result selection, close
    idempotence, call-record construction, sync slot appends, serve-request
    composition;
  * `stdlib/ext/http/mail.x`       - last-at search, header/body split bounds,
    full date parser (weekday/month/year/time/zone, comments, CRLF folding);
  * `stdlib/ext/http/multipart.x`  - file read/read-at/seek, writer boundary
    validation, part/field emission, ReadForm count/memory/collection laws;
  * `stdlib/ext/http/websocket.x`  - key validation, accept verification,
    send/close branch order, message frame reassembly state machine.

  Conventions
  * Text/bytes are `List Nat` of character/byte codes (ASCII; bytes < 256).
  * `Except Str α` models `Result<T, Error>` with diagnostic text; `Option`
    is used where only presence/absence matters.  Runtime, streams, sockets,
    FFI, base64/SHA-1 and callbacks are abstract parameters.
  * Loops are structural or fuel-indexed counterparts of source control flow.
  * All proofs are complete in Lean core: no incomplete proofs, no extra
    assumptions, no host-side evaluation, and no split/overwrite tactics.
    Gaps and source line references are documented in
    `formal/ProofLedgerHTTPMoreC.md`.
-/
import Init

set_option maxRecDepth 8000

namespace XDesign.Stdlib.HTTPMoreC

abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

def natDigitsAux : Nat → Nat → Str
  | 0, n => [48 + n % 10]
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else natDigitsAux fuel (n / 10) ++ [48 + n % 10]

def natStr (n : Nat) : Str := natDigitsAux (n + 1) n

def inRange (c lo hi : Nat) : Bool := decide (lo ≤ c) && decide (c ≤ hi)

def isOwsByte (c : Nat) : Bool := c == 32 || c == 9

def isWsByte (c : Nat) : Bool := c == 32 || inRange c 9 13

def isLowerByte (c : Nat) : Bool := inRange c 97 122

def isUpperByte (c : Nat) : Bool := inRange c 65 90

def lowerByte (c : Nat) : Nat := if isUpperByte c then c + 32 else c

def lowerStr (s : Str) : Str := s.map lowerByte

-- ===========================================================================
-- Shared ASCII helpers
-- ===========================================================================

def trimOwsL : Str → Str
  | [] => []
  | c :: cs => if isOwsByte c then trimOwsL cs else c :: cs

def trimOwsR (s : Str) : Str := (trimOwsL s.reverse).reverse

def trimOws (s : Str) : Str := trimOwsR (trimOwsL s)

-- ===========================================================================
-- 1. stdlib/ext/http/http.x
-- ===========================================================================

namespace HttpMoreC

def isTokenByte (c : Nat) : Bool :=
  inRange c 48 57 || inRange c 65 90 || inRange c 97 122 ||
  c == 33 || c == 35 || c == 36 || c == 37 || c == 38 || c == 39 ||
  c == 42 || c == 43 || c == 45 || c == 46 || c == 94 || c == 95 ||
  c == 96 || c == 124 || c == 126

def validToken (s : Str) : Bool := !s.isEmpty && s.all isTokenByte

def isHeaderValueByte (c : Nat) : Bool := c == 9 || (32 ≤ c ∧ c ≠ 127)

def validHeaderValue (s : Str) : Bool := s.all isHeaderValueByte

-- ---------------------------------------------------------------- parsers

def decAux : Str → Nat → Option Nat
  | [], acc => some acc
  | c :: cs, acc =>
      if 48 ≤ c ∧ c ≤ 57 then decAux cs (acc * 10 + (c - 48)) else none

def parsePortModel (s : Str) : Option Nat :=
  if s.length = 0 ∨ s.length > 5 then none
  else
    match decAux s 0 with
    | none => none
    | some v => if 1 ≤ v ∧ v ≤ 65535 then some v else none

def hexDigitVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 65 + 10)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 97 + 10)
  else none

def hexFold : Str → Nat → Option Nat
  | [], acc => some acc
  | c :: cs, acc =>
      match hexDigitVal c with
      | none => none
      | some d =>
          if acc > 268435455 then none
          else hexFold cs (acc * 16 + d)

def parseHexSize (s : Str) : Option Nat :=
  if s.length = 0 ∨ s.length > 8 then none else hexFold s 0

def clFold : Str → Nat → Option Nat
  | [], acc => some acc
  | c :: cs, acc =>
      if 48 ≤ c ∧ c ≤ 57 then
        if acc > 922337203685477580 then none
        else clFold cs (acc * 10 + (c - 48))
      else none

def parseContentLength (s : Str) : Option Nat :=
  let t := trimOws s
  if t.length = 0 then none else clFold t 0

-- ---------------------------------------------------------------- headers

abbrev Headers := List (Str × Str)

def hdrKeyEq (a b : Str) : Bool := lowerStr a == lowerStr b

def headersGetAll : Headers → Str → List Str
  | [], _ => []
  | (k, v) :: rest, name =>
      if hdrKeyEq k name then v :: headersGetAll rest name else headersGetAll rest name

def headersHas : Headers → Str → Bool
  | [], _ => false
  | (k, _) :: rest, name => if hdrKeyEq k name then true else headersHas rest name

def headersAdd (hs : Headers) (k v : Str) : Headers := hs ++ [(k, v)]

def headersAdd? (hs : Headers) (k v : Str) : Option Headers :=
  if validToken k = true ∧ validHeaderValue v = true then some (headersAdd hs k v) else none

def headersRemove : Headers → Str → Headers
  | [], _ => []
  | (k, v) :: rest, name =>
      if hdrKeyEq k name then headersRemove rest name else (k, v) :: headersRemove rest name

def headersSet? (hs : Headers) (name value : Str) : Option Headers :=
  if validToken name = true ∧ validHeaderValue value = true then
    some (headersAdd (headersRemove hs name) name value)
  else none

def headersGet (hs : Headers) (name : Str) : Option Str :=
  match headersGetAll hs name with
  | [] => none
  | v :: _ => some v

def headersSingle (hs : Headers) (name : Str) : Except Unit (Option Str) :=
  match headersGetAll hs name with
  | [] => Except.ok none
  | [v] => Except.ok (some v)
  | _ :: _ :: _ => Except.error ()

inductive FramingKind where
  | none
  | contentLength (n : Nat)
  | chunked
  deriving DecidableEq

def bodyFramingFrom (transfers lengths : List Str) : Except Str FramingKind :=
  if transfers.length > 0 then
    if lengths.length > 0 then
      Except.error (lit "http: both Transfer-Encoding and Content-Length are present")
    else
      match transfers with
      | [t] =>
          if lowerStr (trimOws t) = lit "chunked" then Except.ok .chunked
          else Except.error (lit "http: unsupported Transfer-Encoding")
      | _ => Except.error (lit "http: multiple Transfer-Encoding headers are not supported")
  else if lengths.length > 0 then
    match lengths with
    | [l] =>
        match parseContentLength l with
        | some n => Except.ok (.contentLength n)
        | none => Except.error (lit "http: invalid Content-Length")
    | _ => Except.error (lit "http: multiple Content-Length headers")
  else Except.ok .none

theorem sharedLower_laws :
    (∀ c : Nat, lowerByte (lowerByte c) = lowerByte c) ∧
    (∀ s : Str, lowerStr (lowerStr s) = lowerStr s) ∧
    (∀ s : Str, (lowerStr s).length = s.length) ∧
    (∀ s : Str, (∀ c ∈ s, isUpperByte c = false) → lowerStr s = s) ∧
    lowerStr (lit "AbC-09") = lit "abc-09" := by
  have hUp : ∀ c : Nat, isUpperByte c = true ↔ 65 ≤ c ∧ c ≤ 90 := by
    intro c
    unfold isUpperByte inRange
    simp only [Bool.and_eq_true, decide_eq_true_eq]
  have hUpFalse : ∀ c : Nat, isUpperByte c = false ↔ ¬ (65 ≤ c ∧ c ≤ 90) := by
    intro c
    cases h : isUpperByte c with
    | false =>
        constructor
        · intro _ hc
          have ht : isUpperByte c = true := (hUp c).mpr hc
          rw [h] at ht; cases ht
        · intro _; rfl
    | true =>
        constructor
        · intro hf; cases hf
        · intro hnc
          exact absurd ((hUp c).mp h) hnc
  have hLowIdem : ∀ c : Nat, lowerByte (lowerByte c) = lowerByte c := by
    intro c
    by_cases h : isUpperByte c = true
    · have hP : 65 ≤ c ∧ c ≤ 90 := (hUp c).mp h
      have hn : isUpperByte (c + 32) = false := by
        rw [hUpFalse]; omega
      simp [lowerByte, h, hn]
    · simp [lowerByte, h]
  have hStrIdem : ∀ s : Str, lowerStr (lowerStr s) = lowerStr s := by
    intro s
    unfold lowerStr
    rw [List.map_map]
    have hcomp : (lowerByte ∘ lowerByte) = lowerByte := by
      funext c
      exact hLowIdem c
    rw [hcomp]
  have hLen : ∀ s : Str, (lowerStr s).length = s.length := by
    intro s; unfold lowerStr; simp
  have hNoUp : ∀ s : Str, (∀ c ∈ s, isUpperByte c = false) → lowerStr s = s := by
    intro s
    induction s with
    | nil => intro _; rfl
    | cons c cs ih =>
        intro h
        have hc : isUpperByte c = false := h c (by simp)
        have hcs : ∀ x ∈ cs, isUpperByte x = false := by
          intro x hx; exact h x (by simp [hx])
        have hcVal : lowerByte c = c := by simp [lowerByte, hc]
        have hIh : List.map lowerByte cs = cs := ih hcs
        unfold lowerStr
        simp only [List.map_cons, hcVal, hIh]
  refine ⟨hLowIdem, hStrIdem, hLen, hNoUp, ?_⟩
  decide

theorem sharedTrimOws_laws :
    (∀ s : Str, (trimOws s).length ≤ s.length) ∧
    (∀ s : Str, (∀ c ∈ s, isOwsByte c = false) → trimOws s = s) ∧
    trimOws (lit " \t hi \t ") = lit "hi" ∧
    trimOws (lit " \t ") = [] := by
  have hLenL : ∀ s : Str, (trimOwsL s).length ≤ s.length := by
    intro s
    induction s with
    | nil => simp [trimOwsL]
    | cons c cs ih =>
        unfold trimOwsL
        by_cases h : isOwsByte c = true
        · rw [ite_eq_left h]
          simp only [List.length_cons]
          omega
        · rw [ite_eq_right h]
          simp
  have hEqL : ∀ s : Str, (∀ c ∈ s, isOwsByte c = false) → trimOwsL s = s := by
    intro s
    induction s with
    | nil => intro _; rfl
    | cons c cs ih =>
        intro h
        have hc : isOwsByte c = false := h c (by simp)
        have hcs : ∀ x ∈ cs, isOwsByte x = false := by
          intro x hx; exact h x (by simp [hx])
        unfold trimOwsL
        rw [ite_eq_right (show ¬ isOwsByte c = true by simp [hc])]
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro s
    unfold trimOws trimOwsR
    have h1 := hLenL s
    have h3 := hLenL (trimOwsL s).reverse
    simp only [List.length_reverse] at h3 ⊢
    omega
  · intro s h
    unfold trimOws trimOwsR
    have hLs : trimOwsL s = s := hEqL s h
    rw [hLs]
    have hrev : ∀ c ∈ s.reverse, isOwsByte c = false := by
      intro c hc
      have hc' : c ∈ s := by simpa using hc
      exact h c hc'
    have hR : trimOwsL s.reverse = s.reverse := hEqL s.reverse hrev
    rw [hR, List.reverse_reverse]
  · decide
  · decide

theorem httpBytePredicate_laws :
    (∀ c : Nat, isTokenByte c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
      c = 33 ∨ c = 35 ∨ c = 36 ∨ c = 37 ∨ c = 38 ∨ c = 39 ∨
      c = 42 ∨ c = 43 ∨ c = 45 ∨ c = 46 ∨ c = 94 ∨ c = 95 ∨
      c = 96 ∨ c = 124 ∨ c = 126) ∧
    (∀ s : Str, validToken s = true ↔ s ≠ [] ∧ ∀ c ∈ s, isTokenByte c = true) ∧
    (∀ c : Nat, isHeaderValueByte c = true ↔ c = 9 ∨ (32 ≤ c ∧ c ≠ 127)) ∧
    (∀ s : Str, validHeaderValue s = true ↔
      ∀ c ∈ s, c = 9 ∨ (32 ≤ c ∧ c ≠ 127)) := by
  have hRange : ∀ c lo hi : Nat, inRange c lo hi = true ↔ lo ≤ c ∧ c ≤ hi := by
    intro c lo hi
    unfold inRange
    simp only [Bool.and_eq_true, decide_eq_true_eq]
  have hTok : ∀ c : Nat, isTokenByte c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
      c = 33 ∨ c = 35 ∨ c = 36 ∨ c = 37 ∨ c = 38 ∨ c = 39 ∨
      c = 42 ∨ c = 43 ∨ c = 45 ∨ c = 46 ∨ c = 94 ∨ c = 95 ∨
      c = 96 ∨ c = 124 ∨ c = 126 := by
    intro c
    unfold isTokenByte
    simp only [Bool.or_eq_true, hRange, beq_iff_eq, or_assoc]
  have hHdr : ∀ c : Nat, isHeaderValueByte c = true ↔
      c = 9 ∨ (32 ≤ c ∧ c ≠ 127) := by
    intro c
    unfold isHeaderValueByte
    by_cases h9 : c = 9
    · simp [h9]
    · by_cases h32 : 32 ≤ c
      · by_cases h127 : c = 127
        · simp [h127]
        · simp [h9, h32, h127]
      · simp [h9, h32]
  have hValidTok : ∀ s : Str, validToken s = true ↔
      s ≠ [] ∧ ∀ c ∈ s, isTokenByte c = true := by
    intro s
    unfold validToken
    cases s with
    | nil => simp
    | cons c cs =>
        simp only [List.isEmpty_cons, Bool.not_false, Bool.true_and,
          List.all_eq_true]
        constructor
        · intro h; exact ⟨by simp, fun x hx => h x hx⟩
        · rintro ⟨_, h⟩ x hx; exact h x hx
  have hValidVal : ∀ s : Str, validHeaderValue s = true ↔
      ∀ c ∈ s, c = 9 ∨ (32 ≤ c ∧ c ≠ 127) := by
    intro s
    unfold validHeaderValue
    rw [List.all_eq_true]
    constructor
    · intro h c hc; exact (hHdr c).mp (h c hc)
    · intro h c hc; exact (hHdr c).mpr (h c hc)
  exact ⟨hTok, hValidTok, hHdr, hValidVal⟩

theorem httpParsePort_laws :
    (∀ (s : Str) (v : Nat), parsePortModel s = some v → 1 ≤ v ∧ v ≤ 65535) ∧
    (∀ s : Str, s.length = 0 ∨ s.length > 5 → parsePortModel s = none) ∧
    (∀ s : Str, (∃ c ∈ s, ¬ (48 ≤ c ∧ c ≤ 57)) → parsePortModel s = none) ∧
    parsePortModel (lit "80") = some 80 ∧
    parsePortModel (lit "00080") = some 80 ∧
    parsePortModel (lit "65535") = some 65535 ∧
    parsePortModel (lit "65536") = none ∧
    parsePortModel (lit "0") = none ∧
    parsePortModel (lit "") = none ∧
    parsePortModel (lit "8a") = none := by
  have hDecNone : ∀ (s : Str) (acc : Nat),
      decAux s acc = none ↔ ∃ c ∈ s, ¬ (48 ≤ c ∧ c ≤ 57) := by
    intro s
    induction s with
    | nil => intro acc; simp [decAux]
    | cons c cs ih =>
        intro acc
        unfold decAux
        by_cases hc : 48 ≤ c ∧ c ≤ 57
        · rw [ite_eq_left hc, ih]
          constructor
          · rintro ⟨x, hx, hnx⟩
            exact ⟨x, by simp [hx], hnx⟩
          · rintro ⟨x, hx, hnx⟩
            rcases List.mem_cons.mp hx with rfl | hx
            · exact absurd hc hnx
            · exact ⟨x, hx, hnx⟩
        · rw [ite_eq_right hc]
          constructor
          · intro _; exact ⟨c, by simp, hc⟩
          · intro _; rfl
  have hBounds : ∀ (s : Str) (v : Nat), parsePortModel s = some v → 1 ≤ v ∧ v ≤ 65535 := by
    intro s v h
    unfold parsePortModel at h
    by_cases hl : s.length = 0 ∨ s.length > 5
    · rw [ite_eq_left hl] at h; cases h
    · rw [ite_eq_right hl] at h
      cases hd : decAux s 0 with
      | none => rw [hd] at h; cases h
      | some x =>
          rw [hd] at h
          dsimp only at h
          by_cases hr : 1 ≤ x ∧ x ≤ 65535
          · rw [ite_eq_left hr] at h
            injection h with hv
            subst hv
            exact hr
          · rw [ite_eq_right hr] at h; cases h
  have hRejLen : ∀ s : Str, s.length = 0 ∨ s.length > 5 → parsePortModel s = none := by
    intro s h
    unfold parsePortModel
    rw [ite_eq_left h]
  have hRejNon : ∀ s : Str,
      (∃ c ∈ s, ¬ (48 ≤ c ∧ c ≤ 57)) → parsePortModel s = none := by
    intro s h
    unfold parsePortModel
    by_cases hl : s.length = 0 ∨ s.length > 5
    · rw [ite_eq_left hl]
    · rw [ite_eq_right hl]
      have hd : decAux s 0 = none := (hDecNone s 0).mpr h
      rw [hd]
  refine ⟨hBounds, hRejLen, hRejNon, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> decide

theorem httpParseHexSize_laws :
    (∀ c d : Nat, hexDigitVal c = some d → d ≤ 15) ∧
    (∀ s : Str, s.length = 0 ∨ s.length > 8 → parseHexSize s = none) ∧
    (∀ s : Str, (∃ c ∈ s, hexDigitVal c = none) → parseHexSize s = none) ∧
    parseHexSize (lit "0") = some 0 ∧
    parseHexSize (lit "a") = some 10 ∧
    parseHexSize (lit "FF") = some 255 ∧
    parseHexSize (lit "ffffffff") = some 4294967295 ∧
    parseHexSize (lit "") = none ∧
    parseHexSize (lit "123456789") = none ∧
    parseHexSize (lit "g") = none := by
  have hDigitLt : ∀ c d : Nat, hexDigitVal c = some d → d ≤ 15 := by
    intro c d h
    unfold hexDigitVal at h
    by_cases h1 : 48 ≤ c ∧ c ≤ 57
    · rw [ite_eq_left h1] at h; injection h with hd; omega
    · rw [ite_eq_right h1] at h
      by_cases h2 : 65 ≤ c ∧ c ≤ 70
      · rw [ite_eq_left h2] at h; injection h with hd; omega
      · rw [ite_eq_right h2] at h
        by_cases h3 : 97 ≤ c ∧ c ≤ 102
        · rw [ite_eq_left h3] at h; injection h with hd; omega
        · rw [ite_eq_right h3] at h; cases h
  have hFoldNone : ∀ (s : Str) (acc : Nat),
      (∃ c ∈ s, hexDigitVal c = none) → hexFold s acc = none := by
    intro s
    induction s with
    | nil => intro acc h; rcases h with ⟨c, hc, _⟩; simp at hc
    | cons c cs ih =>
        intro acc h
        rcases h with ⟨x, hx, hxd⟩
        unfold hexFold
        rcases List.mem_cons.mp hx with rfl | hx
        · simp only [hxd]
        · cases hd : hexDigitVal c with
          | none => rfl
          | some d =>
              change (if acc > 268435455 then none else hexFold cs (acc * 16 + d)) = none
              by_cases hg : acc > 268435455
              · rw [ite_eq_left hg]
              · rw [ite_eq_right hg]
                exact ih (acc * 16 + d) ⟨x, hx, hxd⟩
  have hRejLen : ∀ s : Str, s.length = 0 ∨ s.length > 8 → parseHexSize s = none := by
    intro s h
    unfold parseHexSize
    rw [ite_eq_left h]
  have hRejBad : ∀ s : Str,
      (∃ c ∈ s, hexDigitVal c = none) → parseHexSize s = none := by
    intro s h
    unfold parseHexSize
    by_cases hl : s.length = 0 ∨ s.length > 8
    · rw [ite_eq_left hl]
    · rw [ite_eq_right hl]
      exact hFoldNone s 0 h
  refine ⟨hDigitLt, hRejLen, hRejBad, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> decide

theorem httpParseContentLength_laws :
    (∀ s : Str, trimOws s = [] → parseContentLength s = none) ∧
    (∀ s : Str, (∃ c ∈ trimOws s, ¬ (48 ≤ c ∧ c ≤ 57)) → parseContentLength s = none) ∧
    parseContentLength (lit "42") = some 42 ∧
    parseContentLength (lit " \t 7 \t") = some 7 ∧
    parseContentLength (lit "0") = some 0 ∧
    parseContentLength (lit "") = none ∧
    parseContentLength (lit " \t ") = none ∧
    parseContentLength (lit "12a") = none ∧
    parseContentLength (lit "-1") = none := by
  have hClNone : ∀ (s : Str) (acc : Nat),
      (∃ c ∈ s, ¬ (48 ≤ c ∧ c ≤ 57)) → clFold s acc = none := by
    intro s
    induction s with
    | nil => intro acc h; rcases h with ⟨c, hc, _⟩; simp at hc
    | cons c cs ih =>
        intro acc h
        rcases h with ⟨x, hx, hxd⟩
        unfold clFold
        rcases List.mem_cons.mp hx with rfl | hx
        · rw [ite_eq_right hxd]
        · by_cases hc : 48 ≤ c ∧ c ≤ 57
          · rw [ite_eq_left hc]
            by_cases hg : acc > 922337203685477580
            · rw [ite_eq_left hg]
            · rw [ite_eq_right hg]
              exact ih (acc * 10 + (c - 48)) ⟨x, hx, hxd⟩
          · rw [ite_eq_right hc]
  have hRejEmpty : ∀ s : Str, trimOws s = [] → parseContentLength s = none := by
    intro s h
    unfold parseContentLength
    rw [h]
    rfl
  have hRejBad : ∀ s : Str,
      (∃ c ∈ trimOws s, ¬ (48 ≤ c ∧ c ≤ 57)) → parseContentLength s = none := by
    intro s h
    unfold parseContentLength
    have ht : ¬ (trimOws s).length = 0 := by
      intro h0
      rcases h with ⟨c, hc, _⟩
      rw [List.length_eq_zero_iff.mp h0] at hc
      simp at hc
    rw [ite_eq_right ht]
    exact hClNone (trimOws s) 0 h
  refine ⟨hRejEmpty, hRejBad, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> decide


theorem httpHeaders_list_laws :
    (∀ hs rest : Headers, ∀ name : Str, headersGetAll (hs ++ rest) name =
        headersGetAll hs name ++ headersGetAll rest name) ∧
    (∀ hs : Headers, ∀ k v : Str, (headersAdd hs k v).length = hs.length + 1) ∧
    (∀ hs : Headers, ∀ k v name : Str, headersGetAll (headersAdd hs k v) name =
        headersGetAll hs name ++ (if hdrKeyEq k name then [v] else [])) ∧
    (∀ hs : Headers, ∀ k : Str, headersGetAll (headersRemove hs k) k = []) ∧
    (∀ hs : Headers, ∀ k x : Str, hdrKeyEq k x = false →
        headersGetAll (headersRemove hs k) x = headersGetAll hs x) := by
  have hGetCons : ∀ (k v : Str) (rest : Headers) (name : Str),
      headersGetAll ((k, v) :: rest) name =
        if hdrKeyEq k name then v :: headersGetAll rest name
        else headersGetAll rest name := fun _ _ _ _ => rfl
  have hRemCons : ∀ (k v : Str) (rest : Headers) (name : Str),
      headersRemove ((k, v) :: rest) name =
        if hdrKeyEq k name then headersRemove rest name
        else (k, v) :: headersRemove rest name := fun _ _ _ _ => rfl
  have hKeyIff : ∀ a b : Str, hdrKeyEq a b = true ↔ lowerStr a = lowerStr b := by
    intro a b
    unfold hdrKeyEq
    exact beq_iff_eq
  have hKeyFalse : ∀ a b c : Str, hdrKeyEq a b = true → hdrKeyEq b c = false →
      hdrKeyEq a c = false := by
    intro a b c h1 h2
    cases h : hdrKeyEq a c with
    | false => rfl
    | true =>
        have e1 := (hKeyIff a b).mp h1
        have e2 := (hKeyIff a c).mp h
        have hbc : hdrKeyEq b c = true := (hKeyIff b c).mpr (e1.symm.trans e2)
        rw [hbc] at h2
        cases h2
  have hAppend : ∀ hs rest : Headers, ∀ name : Str, headersGetAll (hs ++ rest) name =
      headersGetAll hs name ++ headersGetAll rest name := by
    intro hs
    induction hs with
    | nil => intro rest name; rfl
    | cons kv hs ih =>
        intro rest name
        rcases kv with ⟨k, v⟩
        rw [List.cons_append, hGetCons, hGetCons, ih]
        by_cases h : hdrKeyEq k name = true
        · rw [ite_eq_left h, ite_eq_left h]
          rfl
        · rw [ite_eq_right h, ite_eq_right h]
  have hAddLen : ∀ hs : Headers, ∀ k v : Str, (headersAdd hs k v).length = hs.length + 1 := by
    intro hs k v
    unfold headersAdd
    simp
  have hAddGetAll : ∀ hs : Headers, ∀ k v name : Str, headersGetAll (headersAdd hs k v) name =
      headersGetAll hs name ++ (if hdrKeyEq k name then [v] else []) := by
    intro hs k v name
    unfold headersAdd
    rw [hAppend, hGetCons]
    rw [show headersGetAll ([] : Headers) name = [] from rfl]
  have hRemSelf : ∀ hs : Headers, ∀ k : Str, headersGetAll (headersRemove hs k) k = [] := by
    intro hs
    induction hs with
    | nil => intro k; rfl
    | cons kv hs ih =>
        intro k
        rcases kv with ⟨k', v'⟩
        rw [hRemCons]
        by_cases h : hdrKeyEq k' k = true
        · rw [ite_eq_left h]
          exact ih k
        · rw [ite_eq_right h, hGetCons, ite_eq_right h]
          exact ih k
  have hRemOther : ∀ hs : Headers, ∀ k x : Str, hdrKeyEq k x = false →
      headersGetAll (headersRemove hs k) x = headersGetAll hs x := by
    intro hs
    induction hs with
    | nil => intro k x h; rfl
    | cons kv hs ih =>
        intro k x h
        rcases kv with ⟨k', v'⟩
        rw [hRemCons, hGetCons]
        by_cases hk : hdrKeyEq k' k = true
        · rw [ite_eq_left hk]
          have hx : hdrKeyEq k' x = false := hKeyFalse k' k x hk h
          rw [ite_eq_right (show ¬ hdrKeyEq k' x = true by simp [hx])]
          exact ih k x h
        · rw [ite_eq_right hk]
          by_cases hx : hdrKeyEq k' x = true
          · rw [ite_eq_left hx, hGetCons, ite_eq_left hx]
            rw [ih k x h]
          · rw [ite_eq_right hx, hGetCons, ite_eq_right hx]
            exact ih k x h
  exact ⟨hAppend, hAddLen, hAddGetAll, hRemSelf, hRemOther⟩

theorem httpHeaders_add_laws :
    (∀ hs : Headers, ∀ k v : Str, ∀ h : Headers, headersAdd? hs k v = some h ↔
        validToken k = true ∧ validHeaderValue v = true ∧
        h = headersAdd hs k v) ∧
    (∀ hs : Headers, ∀ k v : Str, headersAdd? hs k v = none ↔
        ¬ (validToken k = true ∧ validHeaderValue v = true)) ∧
    headersAdd? [] (lit "Host") (lit "x") = some [(lit "Host", lit "x")] ∧
    headersAdd? [] (lit "Bad Name") (lit "x") = none ∧
    headersAdd? [] (lit "Host") [98, 97, 100, 10] = none := by
  have hSome : ∀ hs : Headers, ∀ k v : Str, ∀ h : Headers, headersAdd? hs k v = some h ↔
      validToken k = true ∧ validHeaderValue v = true ∧ h = headersAdd hs k v := by
    intro hs k v h
    unfold headersAdd?
    by_cases hv : validToken k = true ∧ validHeaderValue v = true
    · rw [ite_eq_left hv]
      simp only [Option.some.injEq]
      constructor
      · intro he
        exact ⟨hv.1, hv.2, he.symm⟩
      · rintro ⟨_, _, rfl⟩
        rfl
    · rw [ite_eq_right hv]
      constructor
      · intro hnone; cases hnone
      · rintro ⟨h1, h2, _⟩
        exact absurd ⟨h1, h2⟩ hv
  have hNone : ∀ hs : Headers, ∀ k v : Str, headersAdd? hs k v = none ↔
      ¬ (validToken k = true ∧ validHeaderValue v = true) := by
    intro hs k v
    unfold headersAdd?
    by_cases hv : validToken k = true ∧ validHeaderValue v = true
    · rw [ite_eq_left hv]
      constructor
      · intro he; cases he
      · intro hn; exact absurd hv hn
    · rw [ite_eq_right hv]
      constructor
      · intro _; exact hv
      · intro _; rfl
  refine ⟨hSome, hNone, ?_, ?_, ?_⟩ <;> decide

theorem httpHeaders_set_laws :
    (∀ hs : Headers, ∀ name value : Str, ∀ h : Headers,
        headersSet? hs name value = some h ↔
        validToken name = true ∧ validHeaderValue value = true ∧
        h = headersAdd (headersRemove hs name) name value) ∧
    (∀ hs : Headers, ∀ name value : Str, headersSet? hs name value = none ↔
        ¬ (validToken name = true ∧ validHeaderValue value = true)) ∧
    (∀ hs : Headers, ∀ name value : Str,
        headersGetAll (headersAdd (headersRemove hs name) name value) name = [value]) ∧
    (∀ hs : Headers, ∀ name value other : Str, hdrKeyEq name other = false →
        headersGetAll (headersAdd (headersRemove hs name) name value) other =
          headersGetAll hs other) ∧
    headersSet? [(lit "A", lit "1")] (lit "a") (lit "2") =
      some [(lit "a", lit "2")] := by
  have hSome : ∀ hs : Headers, ∀ name value : Str, ∀ h : Headers,
      headersSet? hs name value = some h ↔
      validToken name = true ∧ validHeaderValue value = true ∧
      h = headersAdd (headersRemove hs name) name value := by
    intro hs name value h
    unfold headersSet?
    by_cases hv : validToken name = true ∧ validHeaderValue value = true
    · rw [ite_eq_left hv]
      simp only [Option.some.injEq]
      constructor
      · intro he
        exact ⟨hv.1, hv.2, he.symm⟩
      · rintro ⟨_, _, rfl⟩
        rfl
    · rw [ite_eq_right hv]
      constructor
      · intro hnone; cases hnone
      · rintro ⟨h1, h2, _⟩
        exact absurd ⟨h1, h2⟩ hv
  have hNone : ∀ hs : Headers, ∀ name value : Str, headersSet? hs name value = none ↔
      ¬ (validToken name = true ∧ validHeaderValue value = true) := by
    intro hs name value
    unfold headersSet?
    by_cases hv : validToken name = true ∧ validHeaderValue value = true
    · rw [ite_eq_left hv]
      constructor
      · intro he; cases he
      · intro hn; exact absurd hv hn
    · rw [ite_eq_right hv]
      constructor
      · intro _; exact hv
      · intro _; rfl
  have hAddGetAll := httpHeaders_list_laws.2.2.1
  have hRemSelf := httpHeaders_list_laws.2.2.2.1
  have hRemOther := httpHeaders_list_laws.2.2.2.2
  have hSelfEq : ∀ name : Str, hdrKeyEq name name = true := by
    intro name
    unfold hdrKeyEq
    rw [beq_iff_eq]
  refine ⟨hSome, hNone, ?_, ?_, ?_⟩
  · intro hs name value
    rw [hAddGetAll (headersRemove hs name) name value name, hRemSelf hs name,
      ite_eq_left (hSelfEq name)]
    simp
  · intro hs name value other hne
    rw [hAddGetAll (headersRemove hs name) name value other, hRemOther hs name other hne]
    rw [ite_eq_right (show ¬ hdrKeyEq name other = true by simp [hne])]
    simp
  · decide

theorem httpHeaders_lookup_laws :
    (∀ hs : Headers, ∀ name : Str,
        headersHas hs name = true ↔ headersGetAll hs name ≠ []) ∧
    (∀ hs : Headers, ∀ name : Str,
        headersGetAll hs name = [] → headersSingle hs name = Except.ok none) ∧
    (∀ hs : Headers, ∀ name v : Str,
        headersGetAll hs name = [v] → headersSingle hs name = Except.ok (some v)) ∧
    (∀ hs : Headers, ∀ name v : Str, ∀ vs : List Str,
        headersGetAll hs name = v :: vs → vs ≠ [] →
        headersSingle hs name = Except.error ()) := by
  have hHasCons : ∀ (k v : Str) (rest : Headers) (name : Str),
      headersHas ((k, v) :: rest) name =
        if hdrKeyEq k name then true else headersHas rest name := fun _ _ _ _ => rfl
  have hGetCons : ∀ (k v : Str) (rest : Headers) (name : Str),
      headersGetAll ((k, v) :: rest) name =
        if hdrKeyEq k name then v :: headersGetAll rest name
        else headersGetAll rest name := fun _ _ _ _ => rfl
  have hHas : ∀ hs : Headers, ∀ name : Str,
      headersHas hs name = true ↔ headersGetAll hs name ≠ [] := by
    intro hs
    induction hs with
    | nil => intro name; simp [headersHas, headersGetAll]
    | cons kv hs ih =>
        intro name
        rcases kv with ⟨k, v⟩
        rw [hHasCons, hGetCons]
        by_cases h : hdrKeyEq k name = true
        · rw [ite_eq_left h, ite_eq_left h]
          simp
        · rw [ite_eq_right h, ite_eq_right h]
          exact ih name
  refine ⟨hHas, ?_, ?_, ?_⟩
  · intro hs name h
    unfold headersSingle
    rw [h]
  · intro hs name v h
    unfold headersSingle
    rw [h]
  · intro hs name v vs h hne
    unfold headersSingle
    rw [h]
    cases vs with
    | nil => exact absurd rfl hne
    | cons w ws => rfl

theorem httpBodyFraming_laws :
    (∀ t : Str, lowerStr (trimOws t) = lit "chunked" →
        bodyFramingFrom [t] [] = Except.ok .chunked) ∧
    (∀ t l : Str, bodyFramingFrom [t] [l] =
        Except.error (lit "http: both Transfer-Encoding and Content-Length are present")) ∧
    (∀ t1 t2 : Str, bodyFramingFrom [t1, t2] [] =
        Except.error (lit "http: multiple Transfer-Encoding headers are not supported")) ∧
    (∀ t : Str, lowerStr (trimOws t) ≠ lit "chunked" →
        bodyFramingFrom [t] [] =
          Except.error (lit "http: unsupported Transfer-Encoding")) ∧
    (∀ (l : Str) (n : Nat), parseContentLength l = some n →
        bodyFramingFrom [] [l] = Except.ok (.contentLength n)) ∧
    (∀ l : Str, parseContentLength l = none →
        bodyFramingFrom [] [l] = Except.error (lit "http: invalid Content-Length")) ∧
    (∀ l1 l2 : Str, bodyFramingFrom [] [l1, l2] =
        Except.error (lit "http: multiple Content-Length headers")) ∧
    bodyFramingFrom [] [] = Except.ok .none ∧
    bodyFramingFrom [lit "CHUNKED"] [] = Except.ok .chunked ∧
    bodyFramingFrom [] [lit "42"] = Except.ok (.contentLength 42) ∧
    bodyFramingFrom [lit "gzip"] [] =
      Except.error (lit "http: unsupported Transfer-Encoding") := by
  have hTE : ∀ t : Str, bodyFramingFrom [t] [] =
      if lowerStr (trimOws t) = lit "chunked" then Except.ok .chunked
      else Except.error (lit "http: unsupported Transfer-Encoding") := by
    intro t; unfold bodyFramingFrom; simp
  have hCL : ∀ l : Str, bodyFramingFrom [] [l] =
      match parseContentLength l with
      | some n => Except.ok (.contentLength n)
      | none => Except.error (lit "http: invalid Content-Length") := by
    intro l; unfold bodyFramingFrom; simp
  have hTECL : ∀ t l : Str, bodyFramingFrom [t] [l] =
      Except.error (lit "http: both Transfer-Encoding and Content-Length are present") := by
    intro t l; unfold bodyFramingFrom; simp
  have hTEMul : ∀ t1 t2 : Str, bodyFramingFrom [t1, t2] [] =
      Except.error (lit "http: multiple Transfer-Encoding headers are not supported") := by
    intro t1 t2; unfold bodyFramingFrom; simp
  have hCLMul : ∀ l1 l2 : Str, bodyFramingFrom [] [l1, l2] =
      Except.error (lit "http: multiple Content-Length headers") := by
    intro l1 l2; unfold bodyFramingFrom; simp
  have hNil : bodyFramingFrom [] [] = Except.ok .none := by
    unfold bodyFramingFrom; simp
  refine ⟨?_, hTECL, hTEMul, ?_, ?_, ?_, hCLMul, hNil, ?_, ?_, ?_⟩
  · intro t h
    rw [hTE t, ite_eq_left h]
  · intro t h
    rw [hTE t, ite_eq_right h]
  · intro l n h
    rw [hCL l, h]
  · intro l h
    rw [hCL l, h]
  · have h : lowerStr (trimOws (lit "CHUNKED")) = lit "chunked" := by decide
    rw [hTE (lit "CHUNKED"), ite_eq_left h]
  · have h : parseContentLength (lit "42") = some 42 := by decide
    rw [hCL (lit "42"), h]
  · have h : lowerStr (trimOws (lit "gzip")) ≠ lit "chunked" := by decide
    rw [hTE (lit "gzip"), ite_eq_right h]

end HttpMoreC

-- ===========================================================================
-- 2. stdlib/ext/http/httputil.x
-- ===========================================================================

namespace HttputilMoreC

def hexNibble? (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 65 + 10)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 97 + 10)
  else none

def msgInvalidEncoding : Str := lit "httputil: invalid chunked encoding"
def msgInvalidChunkSize : Str := lit "httputil: invalid chunk size"
def msgMissingChunkSize : Str := lit "httputil: missing chunk size"
def msgShortChunkBody : Str := lit "httputil: short chunk body"
def msgFuel : Str := lit "httputil: chunked decode fuel exhausted"

theorem httputilHexNibble_laws :
    (∀ c d : Nat, hexNibble? c = some d → d ≤ 15) ∧
    (∀ c : Nat, 48 ≤ c ∧ c ≤ 57 → hexNibble? c = some (c - 48)) ∧
    (∀ c : Nat, 65 ≤ c ∧ c ≤ 70 → hexNibble? c = some (c - 65 + 10)) ∧
    (∀ c : Nat, 97 ≤ c ∧ c ≤ 102 → hexNibble? c = some (c - 97 + 10)) ∧
    (∀ c : Nat, (¬ (48 ≤ c ∧ c ≤ 57)) → (¬ (65 ≤ c ∧ c ≤ 70)) →
        (¬ (97 ≤ c ∧ c ≤ 102)) → hexNibble? c = none) ∧
    hexNibble? 48 = some 0 ∧
    hexNibble? 57 = some 9 ∧
    hexNibble? 65 = some 10 ∧
    hexNibble? 70 = some 15 ∧
    hexNibble? 97 = some 10 ∧
    hexNibble? 102 = some 15 ∧
    hexNibble? 47 = none ∧
    hexNibble? 58 = none ∧
    hexNibble? 103 = none := by
  have hRange : ∀ c d : Nat, hexNibble? c = some d → d ≤ 15 := by
    intro c d h
    unfold hexNibble? at h
    by_cases h1 : 48 ≤ c ∧ c ≤ 57
    · rw [ite_eq_left h1] at h; injection h with hd; omega
    · rw [ite_eq_right h1] at h
      by_cases h2 : 65 ≤ c ∧ c ≤ 70
      · rw [ite_eq_left h2] at h; injection h with hd; omega
      · rw [ite_eq_right h2] at h
        by_cases h3 : 97 ≤ c ∧ c ≤ 102
        · rw [ite_eq_left h3] at h; injection h with hd; omega
        · rw [ite_eq_right h3] at h; cases h
  have hDigit : ∀ c : Nat, 48 ≤ c ∧ c ≤ 57 → hexNibble? c = some (c - 48) := by
    intro c h; unfold hexNibble?; rw [ite_eq_left h]
  have hUpper : ∀ c : Nat, 65 ≤ c ∧ c ≤ 70 → hexNibble? c = some (c - 65 + 10) := by
    intro c h
    have h1 : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
    unfold hexNibble?
    rw [ite_eq_right h1, ite_eq_left h]
  have hLower : ∀ c : Nat, 97 ≤ c ∧ c ≤ 102 → hexNibble? c = some (c - 97 + 10) := by
    intro c h
    have h1 : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
    have h2 : ¬ (65 ≤ c ∧ c ≤ 70) := by omega
    unfold hexNibble?
    rw [ite_eq_right h1, ite_eq_right h2, ite_eq_left h]
  have hNone : ∀ c : Nat, (¬ (48 ≤ c ∧ c ≤ 57)) → (¬ (65 ≤ c ∧ c ≤ 70)) →
      (¬ (97 ≤ c ∧ c ≤ 102)) → hexNibble? c = none := by
    intro c h1 h2 h3
    unfold hexNibble?
    rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3]
  exact ⟨hRange, hDigit, hUpper, hLower, hNone, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide⟩

def splitLineAux (line : Str) : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      if c = 10 then
        let line' := match line.reverse with
          | 13 :: rest => rest.reverse
          | _ => line
        some (line', cs)
      else splitLineAux (line ++ [c]) cs

def splitLine (s : Str) : Option (Str × Str) := splitLineAux [] s

def parseSizeAux : Str → Nat → Nat → Except Str Nat
  | [], size, digits =>
      if digits = 0 then Except.error msgMissingChunkSize else Except.ok size
  | c :: cs, size, digits =>
      if c = 59 then
        if digits = 0 then Except.error msgMissingChunkSize else Except.ok size
      else if c = 32 ∨ c = 9 then parseSizeAux cs size digits
      else
        match hexNibble? c with
        | none => Except.error msgInvalidChunkSize
        | some d => parseSizeAux cs (size * 16 + d) (digits + 1)

def parseSizeLine (line : Str) : Except Str Nat := parseSizeAux line 0 0

def stripOneCRLF : Str → Str
  | 13 :: 10 :: rest => rest
  | 13 :: rest => rest
  | 10 :: rest => rest
  | s => s

def chunkedDecodeAux : Nat → Str → Str → Except Str Str
  | 0, _, _ => Except.error msgFuel
  | fuel + 1, r, acc =>
      match splitLine r with
      | none => Except.error msgInvalidEncoding
      | some (line, after) =>
          match parseSizeLine line with
          | Except.error e => Except.error e
          | Except.ok size =>
              if size = 0 then Except.ok acc
              else if size > after.length then Except.error msgShortChunkBody
              else
                let body := after.take size
                let rest := after.drop size
                chunkedDecodeAux fuel (stripOneCRLF rest) (acc ++ body)

def chunkedDecode (data : Str) : Except Str Str :=
  chunkedDecodeAux (data.length + 1) data []

def crlf : Str := [13, 10]

theorem httputilParseSizeLine_laws :
    parseSizeLine [] = Except.error msgMissingChunkSize ∧
    parseSizeLine (lit "0") = Except.ok 0 ∧
    parseSizeLine (lit "5") = Except.ok 5 ∧
    parseSizeLine (lit "ff") = Except.ok 255 ∧
    parseSizeLine (lit "FF") = Except.ok 255 ∧
    parseSizeLine (lit " 1;ext") = Except.ok 1 ∧
    parseSizeLine (lit "2 ;ignored") = Except.ok 2 ∧
    parseSizeLine (lit ";") = Except.error msgMissingChunkSize ∧
    parseSizeLine (lit "g") = Except.error msgInvalidChunkSize ∧
    parseSizeLine (lit "1g") = Except.error msgInvalidChunkSize := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

def sZero : Str := [48]
def sOne : Str := [49]
def sTwo : Str := [50]
def sFive : Str := [53]
def sA : Str := [97]
def sHi : Str := [104, 105]
def sHello : Str := [104, 101, 108, 108, 111]
def sAbc : Str := [97, 98, 99]
def sABSpace : Str := [97, 32, 98]
def sABCSp : Str := [97, 32, 98, 99]
def sSpaceOneSemiExt : Str := [32, 49, 59, 101, 120, 116]
def sTwoSemiXY : Str := [50, 59, 120, 61, 121]
def sSpaceTwo : Str := [32, 50]
def sG : Str := [103]
def sFf : Str := [102, 102]
def sFF : Str := [70, 70]
def sSemi : Str := [59]
def sTwoSpaceSemi : Str := [50, 32, 59, 105, 103, 110, 111, 114, 101, 100]
def sOneG : Str := [49, 103]

theorem httputilChunkedDecode_examples :
    chunkedDecode [] = Except.error msgInvalidEncoding ∧
    chunkedDecode (sZero ++ crlf) = Except.ok [] ∧
    chunkedDecode (sFive ++ crlf ++ sHello ++ crlf ++ sZero ++ crlf ++ crlf) =
      Except.ok sHello ∧
    chunkedDecode ([51] ++ crlf ++ sABSpace ++ crlf ++ sSpaceOneSemiExt ++ crlf ++
      [99] ++ crlf ++ sZero ++ crlf ++ crlf) = Except.ok sABCSp ∧
    chunkedDecode (sTwoSemiXY ++ crlf ++ sHi ++ crlf ++ sZero ++ crlf ++ crlf) =
      Except.ok sHi ∧
    chunkedDecode (sOne ++ crlf ++ sA ++ [13] ++ sZero ++ crlf) = Except.ok sA ∧
    chunkedDecode (sSpaceTwo ++ crlf ++ sHi ++ crlf ++ sZero ++ crlf ++ crlf) =
      Except.ok sHi ∧
    chunkedDecode (sG ++ crlf) = Except.error msgInvalidChunkSize ∧
    chunkedDecode crlf = Except.error msgMissingChunkSize ∧
    chunkedDecode (sFive ++ crlf ++ sAbc) = Except.error msgShortChunkBody ∧
    chunkedDecode (sFive ++ crlf ++ sHello ++ crlf) = Except.error msgInvalidEncoding := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩


theorem httputilChunkedDecode_extends (fuel : Nat) (r acc out : Str)
    (h : chunkedDecodeAux fuel r acc = Except.ok out) :
    ∃ tail : Str, out = acc ++ tail := by
  induction fuel generalizing r acc with
  | zero => cases h
  | succ f ih =>
      unfold chunkedDecodeAux at h
      cases hl : splitLine r with
      | none => rw [hl] at h; cases h
      | some p =>
          rcases p with ⟨line, after⟩
          rw [hl] at h
          dsimp only at h
          cases hp : parseSizeLine line with
          | error e => rw [hp] at h; cases h
          | ok size =>
              rw [hp] at h
              dsimp only at h
              by_cases hz : size = 0
              · rw [ite_eq_left hz] at h
                cases h
                exact ⟨[], by simp⟩
              · rw [ite_eq_right hz] at h
                by_cases hbig : size > after.length
                · rw [ite_eq_left hbig] at h; cases h
                · rw [ite_eq_right hbig] at h
                  rcases ih (stripOneCRLF (after.drop size)) (acc ++ after.take size) h with ⟨tail, htail⟩
                  exact ⟨after.take size ++ tail, by rw [htail, List.append_assoc]⟩

theorem httputilChunkedDecode_unfold_laws (fuel : Nat) (r acc : Str) :
    (splitLine r = none →
        chunkedDecodeAux (fuel + 1) r acc = Except.error msgInvalidEncoding) ∧
    (∀ line after e : Str,
        splitLine r = some (line, after) →
        parseSizeLine line = Except.error e →
        chunkedDecodeAux (fuel + 1) r acc = Except.error e) ∧
    (∀ line after : Str, ∀ size : Nat,
        splitLine r = some (line, after) →
        parseSizeLine line = Except.ok size → size = 0 →
        chunkedDecodeAux (fuel + 1) r acc = Except.ok acc) ∧
    (∀ line after : Str, ∀ size : Nat,
        splitLine r = some (line, after) →
        parseSizeLine line = Except.ok size → size > 0 → size > after.length →
        chunkedDecodeAux (fuel + 1) r acc = Except.error msgShortChunkBody) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hl
    unfold chunkedDecodeAux
    rw [hl]
  · intro line after e hl hp
    unfold chunkedDecodeAux
    rw [hl]
    dsimp only
    rw [hp]
  · intro line after size hl hp hz
    unfold chunkedDecodeAux
    rw [hl]
    dsimp only
    rw [hp]
    dsimp only
    rw [ite_eq_left hz]
  · intro line after size hl hp hpos hbig
    unfold chunkedDecodeAux
    rw [hl]
    dsimp only
    rw [hp]
    dsimp only
    have hnz : ¬ size = 0 := by omega
    rw [ite_eq_right hnz, ite_eq_left hbig]


structure HtReader where
  data : Str
  offset : Nat
  decoded : Option Str
  done : Bool

structure HtSliceRes where
  piece : Str
  offset : Nat
  done : Bool

def htSlice (all : Str) (offset : Nat) (maxBytes : Int) : HtSliceRes :=
  if offset ≥ all.length then { piece := [], offset := offset, done := true }
  else
    let count : Nat := if maxBytes ≤ 0 then 65536 else maxBytes.toNat
    let finish : Nat := min all.length (offset + count)
    { piece := (all.drop offset).take (finish - offset),
      offset := finish,
      done := decide (finish ≥ all.length) }

def htReaderRead (r : HtReader) (maxBytes : Int) : Except Str (Str × HtReader) :=
  if r.done then Except.ok ([], r)
  else
    match r.decoded with
    | none =>
        match chunkedDecode r.data with
        | Except.error e => Except.error e
        | Except.ok all =>
            let s := htSlice all r.offset maxBytes
            Except.ok (s.piece, { r with decoded := some all, offset := s.offset, done := s.done })
    | some all =>
        let s := htSlice all r.offset maxBytes
        Except.ok (s.piece, { r with offset := s.offset, done := s.done })


theorem httputilChunkedReader_slice_laws (all : Str) (offset : Nat) (maxBytes : Int) :
    (offset ≥ all.length →
        htSlice all offset maxBytes = { piece := [], offset := offset, done := true }) ∧
    (offset < all.length → 0 < maxBytes →
        let off' := min all.length (offset + maxBytes.toNat)
        let piece := (all.drop offset).take (off' - offset)
        htSlice all offset maxBytes =
          { piece := piece, offset := off', done := decide (off' ≥ all.length) } ∧
        piece.length = off' - offset ∧ offset ≤ off' ∧ off' ≤ all.length) ∧
    (offset < all.length → maxBytes ≤ 0 →
        let off' := min all.length (offset + 65536)
        let piece := (all.drop offset).take (off' - offset)
        htSlice all offset maxBytes =
          { piece := piece, offset := off', done := decide (off' ≥ all.length) } ∧
        piece.length = off' - offset ∧ offset ≤ off' ∧ off' ≤ all.length) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold htSlice
    rw [ite_eq_left h]
  · intro hlt hpos
    have hne : ¬ offset ≥ all.length := by omega
    have hc : ¬ maxBytes ≤ 0 := by omega
    have hoffx : offset ≤ min all.length (offset + maxBytes.toNat) :=
      Nat.le_min.mpr ⟨Nat.le_of_lt hlt, Nat.le_add_right offset _⟩
    have hoffy : min all.length (offset + maxBytes.toNat) ≤ all.length :=
      Nat.min_le_left _ _
    constructor
    · unfold htSlice
      rw [ite_eq_right hne]
      rw [ite_eq_right hc]
    · constructor
      · rw [List.length_take, List.length_drop]
        rw [Nat.min_eq_left (Nat.sub_le_sub_right hoffy offset)]
      · exact ⟨hoffx, hoffy⟩
  · intro hlt hle
    have hne : ¬ offset ≥ all.length := by omega
    have hoffx : offset ≤ min all.length (offset + 65536) :=
      Nat.le_min.mpr ⟨Nat.le_of_lt hlt, Nat.le_add_right offset _⟩
    have hoffy : min all.length (offset + 65536) ≤ all.length :=
      Nat.min_le_left _ _
    constructor
    · unfold htSlice
      rw [ite_eq_right hne]
      rw [ite_eq_left hle]
    · constructor
      · rw [List.length_take, List.length_drop]
        rw [Nat.min_eq_left (Nat.sub_le_sub_right hoffy offset)]
      · exact ⟨hoffx, hoffy⟩

theorem httputilChunkedReader_read_laws :
    (∀ (r : HtReader) (m : Int), r.done = true → htReaderRead r m = Except.ok ([], r)) ∧
    (∀ (r : HtReader) (m : Int) (e : Str), r.done = false → r.decoded = none →
        chunkedDecode r.data = Except.error e → htReaderRead r m = Except.error e) ∧
    (∀ (r : HtReader) (m : Int) (all : Str), r.done = false → r.decoded = none →
        chunkedDecode r.data = Except.ok all →
        htReaderRead r m =
          (let s := htSlice all r.offset m
           Except.ok (s.piece, { r with decoded := some all, offset := s.offset, done := s.done }))) ∧
    (∀ (r : HtReader) (m : Int) (all : Str), r.done = false → r.decoded = some all →
        htReaderRead r m =
          (let s := htSlice all r.offset m
           Except.ok (s.piece, { r with offset := s.offset, done := s.done }))) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro r m h
    unfold htReaderRead
    rw [ite_eq_left h]
  · intro r m e hd hdec hc
    unfold htReaderRead
    have hd' : ¬ r.done = true := by simp [hd]
    rw [ite_eq_right hd']
    dsimp only
    rw [hdec]
    dsimp only
    rw [hc]
  · intro r m all hd hdec hc
    unfold htReaderRead
    have hd' : ¬ r.done = true := by simp [hd]
    rw [ite_eq_right hd']
    dsimp only
    rw [hdec]
    dsimp only
    rw [hc]
  · intro r m all hd hdec
    unfold htReaderRead
    have hd' : ¬ r.done = true := by simp [hd]
    rw [ite_eq_right hd']
    dsimp only
    rw [hdec]

end HttputilMoreC

-- ===========================================================================
-- 3. stdlib/ext/http/textproto.x
-- ===========================================================================

namespace TextprotoMoreC

structure TPReaderState where
  unread : Int
  data : Str
  pos : Nat

def tpReadByte (r : TPReaderState) : Except Str (Int × TPReaderState) :=
  if 0 ≤ r.unread then
    Except.ok (r.unread, { r with unread := -1 })
  else
    match r.data.drop r.pos with
    | [] => Except.ok (-1, r)
    | b :: _ => Except.ok (Int.ofNat (b % 256), { r with pos := r.pos + 1 })

theorem tpReadByte_laws :
    (∀ r : TPReaderState, 0 ≤ r.unread →
        tpReadByte r = Except.ok (r.unread, { r with unread := -1 })) ∧
    (∀ (r : TPReaderState) (b : Nat) (rest : Str), r.unread < 0 →
        r.data.drop r.pos = b :: rest →
        tpReadByte r = Except.ok (Int.ofNat (b % 256), { r with pos := r.pos + 1 })) ∧
    (∀ r : TPReaderState, r.unread < 0 → r.data.drop r.pos = [] →
        tpReadByte r = Except.ok (-1, r)) ∧
    tpReadByte { unread := 7, data := [65, 66], pos := 0 } =
      Except.ok (7, { unread := -1, data := [65, 66], pos := 0 }) ∧
    tpReadByte { unread := -1, data := [65, 66], pos := 1 } =
      Except.ok (66, { unread := -1, data := [65, 66], pos := 2 }) := by
  refine ⟨?_, ?_, ?_, rfl, rfl⟩
  · intro r h
    unfold tpReadByte
    rw [ite_eq_left h]
  · intro r b rest hlt hdrop
    unfold tpReadByte
    have hn : ¬ 0 ≤ r.unread := by omega
    rw [ite_eq_right hn]
    rw [hdrop]
  · intro r hlt hdrop
    unfold tpReadByte
    have hn : ¬ 0 ≤ r.unread := by omega
    rw [ite_eq_right hn]
    rw [hdrop]

def findColonAux (i : Nat) : Str → Option Nat
  | [] => none
  | c :: cs => if c % 256 = 58 then some i else findColonAux (i + 1) cs

def tpFindColon (s : Str) : Option Nat := findColonAux 0 s

theorem tpFindColon_laws :
    (∀ s : Str, tpFindColon s = none ↔ ∀ c ∈ s, c % 256 ≠ 58) ∧
    (∀ (s : Str) (i j : Nat), findColonAux i s = some j →
        i ≤ j ∧ ∃ (pre suf : Str) (c : Nat),
          s = pre ++ c :: suf ∧ pre.length = j - i ∧ c % 256 = 58) ∧
    tpFindColon [97, 98, 58, 99, 100] = some 2 ∧
    tpFindColon [97, 98, 99] = none ∧
    tpFindColon [] = none ∧
    tpFindColon [65, 58, 58] = some 1 := by
  have hNone : ∀ (s : Str) (i : Nat),
      findColonAux i s = none ↔ ∀ c ∈ s, c % 256 ≠ 58 := by
    intro s
    induction s with
    | nil => intro i; simp [findColonAux]
    | cons c cs ih =>
        intro i
        unfold findColonAux
        by_cases hc : c % 256 = 58
        · rw [ite_eq_left hc]
          constructor
          · intro hn; cases hn
          · intro h; exact absurd hc (h c (by simp))
        · rw [ite_eq_right hc, ih (i + 1)]
          constructor
          · intro h x hx
            rcases List.mem_cons.mp hx with rfl | hx
            · exact hc
            · exact h x hx
          · intro h x hx
            exact h x (by simp [hx])
  have hSome : ∀ (s : Str) (i j : Nat), findColonAux i s = some j →
      i ≤ j ∧ ∃ (pre suf : Str) (c : Nat),
        s = pre ++ c :: suf ∧ pre.length = j - i ∧ c % 256 = 58 := by
    intro s
    induction s with
    | nil => intro i j h; simp [findColonAux] at h
    | cons c cs ih =>
        intro i j h
        unfold findColonAux at h
        by_cases hc : c % 256 = 58
        · rw [ite_eq_left hc] at h
          injection h with hj
          subst hj
          exact ⟨Nat.le_refl i, [], cs, c, rfl, by simp, hc⟩
        · rw [ite_eq_right hc] at h
          rcases ih (i + 1) j h with ⟨hle, pre, suf, c', hdec, hlen, hc'⟩
          refine ⟨by omega, c :: pre, suf, c', ?_, ?_, hc'⟩
          · rw [hdec]
            simp only [List.cons_append]
          · simp only [List.length_cons]
            omega
  refine ⟨?_, hSome, rfl, rfl, rfl, rfl⟩
  intro s
  unfold tpFindColon
  exact hNone s 0


def tpValidFieldByte (b : Nat) : Bool :=
  inRange b 48 57 || inRange b 65 90 || inRange b 97 122 ||
  b == 33 || b == 35 || b == 36 || b == 37 || b == 38 || b == 39 ||
  b == 42 || b == 43 || b == 45 || b == 46 || b == 94 || b == 95 ||
  b == 96 || b == 124 || b == 126

def tpValidValueByte (b : Nat) : Bool :=
  b == 9 || b == 32 || inRange b 33 126 || inRange b 128 255

theorem tpBytePredicate_laws :
    (∀ b : Nat, tpValidFieldByte b = true ↔
      (48 ≤ b ∧ b ≤ 57) ∨ (65 ≤ b ∧ b ≤ 90) ∨ (97 ≤ b ∧ b ≤ 122) ∨
      b = 33 ∨ b = 35 ∨ b = 36 ∨ b = 37 ∨ b = 38 ∨ b = 39 ∨
      b = 42 ∨ b = 43 ∨ b = 45 ∨ b = 46 ∨ b = 94 ∨ b = 95 ∨
      b = 96 ∨ b = 124 ∨ b = 126) ∧
    (∀ b : Nat, tpValidValueByte b = true ↔
      b = 9 ∨ b = 32 ∨ (33 ≤ b ∧ b ≤ 126) ∨ (128 ≤ b ∧ b ≤ 255)) ∧
    (tpValidFieldByte 65 = true ∧ tpValidFieldByte 32 = false ∧
      tpValidFieldByte 64 = false ∧ tpValidFieldByte 126 = true ∧
      tpValidValueByte 9 = true ∧ tpValidValueByte 32 = true ∧
      tpValidValueByte 126 = true ∧ tpValidValueByte 127 = false ∧
      tpValidValueByte 128 = true ∧ tpValidValueByte 255 = true ∧
      tpValidValueByte 256 = false) := by
  have hRange : ∀ c lo hi : Nat, inRange c lo hi = true ↔ lo ≤ c ∧ c ≤ hi := by
    intro c lo hi
    unfold inRange
    simp only [Bool.and_eq_true, decide_eq_true_eq]
  refine ⟨?_, ?_, by decide⟩
  · intro b
    unfold tpValidFieldByte
    simp only [Bool.or_eq_true, hRange, beq_iff_eq, or_assoc]
  · intro b
    unfold tpValidValueByte
    simp only [Bool.or_eq_true, hRange, beq_iff_eq, or_assoc]

structure TPWriterState where
  tlsOut : Option (Str → Except Str Unit)
  handleOut : Option (Str → Except Str Unit)
  streamOut : Option (Str → Except Str Unit)
  buffer : Str

def tpWriteBytes (w : TPWriterState) (data : Str) : Except Str Unit × TPWriterState :=
  match w.tlsOut with
  | some sink => (sink data, w)
  | none =>
      match w.handleOut with
      | some sink => (sink data, w)
      | none =>
          match w.streamOut with
          | some sink => (sink data, w)
          | none => (Except.ok (), { w with buffer := w.buffer ++ data })

theorem tpWriteBytes_laws :
    (∀ (w : TPWriterState) (sink : Str → Except Str Unit) (data : Str),
        w.tlsOut = some sink → tpWriteBytes w data = (sink data, w)) ∧
    (∀ (w : TPWriterState) (sink : Str → Except Str Unit) (data : Str),
        w.tlsOut = none → w.handleOut = some sink →
        tpWriteBytes w data = (sink data, w)) ∧
    (∀ (w : TPWriterState) (sink : Str → Except Str Unit) (data : Str),
        w.tlsOut = none → w.handleOut = none → w.streamOut = some sink →
        tpWriteBytes w data = (sink data, w)) ∧
    (∀ (w : TPWriterState) (data : Str),
        w.tlsOut = none → w.handleOut = none → w.streamOut = none →
        tpWriteBytes w data = (Except.ok (), { w with buffer := w.buffer ++ data })) ∧
    tpWriteBytes { tlsOut := none, handleOut := none, streamOut := none, buffer := [65] } [66] =
      (Except.ok (), { tlsOut := none, handleOut := none, streamOut := none,
                        buffer := [65, 66] }) := by
  refine ⟨?_, ?_, ?_, ?_, rfl⟩
  · intro w sink data h
    unfold tpWriteBytes
    rw [h]
  · intro w sink data h1 h2
    unfold tpWriteBytes
    rw [h1, h2]
  · intro w sink data h1 h2 h3
    unfold tpWriteBytes
    rw [h1, h2, h3]
  · intro w data h1 h2 h3
    unfold tpWriteBytes
    rw [h1, h2, h3]

def tpWriterPrintfLine (w : TPWriterState) (line : Str) : Except Str Unit × TPWriterState :=
  match tpWriteBytes w line with
  | (Except.error e, w1) => (Except.error e, w1)
  | (Except.ok (), w1) => tpWriteBytes w1 [13, 10]

theorem tpWriterPrintfLine_laws :
    (∀ (w : TPWriterState) (line e : Str) (w1 : TPWriterState),
        tpWriteBytes w line = (Except.error e, w1) →
        tpWriterPrintfLine w line = (Except.error e, w1)) ∧
    (∀ (w : TPWriterState) (line : Str) (w1 : TPWriterState),
        tpWriteBytes w line = (Except.ok (), w1) →
        tpWriterPrintfLine w line = tpWriteBytes w1 [13, 10]) ∧
    (∀ (w : TPWriterState) (line : Str),
        w.tlsOut = none → w.handleOut = none → w.streamOut = none →
        tpWriterPrintfLine w line =
          (Except.ok (), { w with buffer := w.buffer ++ line ++ [13, 10] })) ∧
    tpWriterPrintfLine { tlsOut := none, handleOut := none, streamOut := none, buffer := [] } [65] =
      (Except.ok (), { tlsOut := none, handleOut := none, streamOut := none,
                        buffer := [65, 13, 10] }) := by
  have hNone := tpWriteBytes_laws.2.2.2.1
  refine ⟨?_, ?_, ?_, rfl⟩
  · intro w line e w1 h
    unfold tpWriterPrintfLine
    rw [h]
  · intro w line w1 h
    unfold tpWriterPrintfLine
    rw [h]
  · intro w line h1 h2 h3
    unfold tpWriterPrintfLine
    rw [hNone w line h1 h2 h3]
    dsimp only
    rw [hNone { w with buffer := w.buffer ++ line } [13, 10] h1 h2 h3]


def msgConnClosed : Str := lit "textproto: connection closed"

structure TPConnState where
  closed : Bool
  nextId : Nat

def tpConnCmdModel (st : TPConnState)
    (sr : Nat → Except Str TPConnState)
    (wl : TPConnState → Except Str TPConnState)
    (er : Nat → TPConnState → Except Str TPConnState) :
    Except Str (Nat × TPConnState) :=
  if st.closed then Except.error msgConnClosed
  else
    let id := st.nextId
    match sr id with
    | Except.error e => Except.error e
    | Except.ok st2 =>
        match wl st2 with
        | Except.error e => Except.error e
        | Except.ok st3 =>
            match er id st3 with
            | Except.error e => Except.error e
            | Except.ok st4 => Except.ok (id, st4)

theorem tpConnCmd_laws :
    (∀ st sr wl er, st.closed = true →
        tpConnCmdModel st sr wl er = Except.error msgConnClosed) ∧
    (∀ st sr wl er e, st.closed = false → sr st.nextId = Except.error e →
        tpConnCmdModel st sr wl er = Except.error e) ∧
    (∀ st sr wl er st2 e, st.closed = false →
        sr st.nextId = Except.ok st2 → wl st2 = Except.error e →
        tpConnCmdModel st sr wl er = Except.error e) ∧
    (∀ st sr wl er st2 st3 e, st.closed = false →
        sr st.nextId = Except.ok st2 → wl st2 = Except.ok st3 →
        er st.nextId st3 = Except.error e →
        tpConnCmdModel st sr wl er = Except.error e) ∧
    (∀ st sr wl er st2 st3 st4, st.closed = false →
        sr st.nextId = Except.ok st2 → wl st2 = Except.ok st3 →
        er st.nextId st3 = Except.ok st4 →
        tpConnCmdModel st sr wl er = Except.ok (st.nextId, st4)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro st sr wl er h
    unfold tpConnCmdModel
    rw [ite_eq_left h]
  · intro st sr wl er e hc hs
    unfold tpConnCmdModel
    have hnc : ¬ st.closed = true := by simp [hc]
    rw [ite_eq_right hnc]
    dsimp only
    rw [hs]
  · intro st sr wl er st2 e hc hs hw
    unfold tpConnCmdModel
    have hnc : ¬ st.closed = true := by simp [hc]
    rw [ite_eq_right hnc]
    dsimp only
    rw [hs]
    dsimp only
    rw [hw]
  · intro st sr wl er st2 st3 e hc hs hw he
    unfold tpConnCmdModel
    have hnc : ¬ st.closed = true := by simp [hc]
    rw [ite_eq_right hnc]
    dsimp only
    rw [hs]
    dsimp only
    rw [hw]
    dsimp only
    rw [he]
  · intro st sr wl er st2 st3 st4 hc hs hw he
    unfold tpConnCmdModel
    have hnc : ¬ st.closed = true := by simp [hc]
    rw [ite_eq_right hnc]
    dsimp only
    rw [hs]
    dsimp only
    rw [hw]
    dsimp only
    rw [he]

end TextprotoMoreC

-- ===========================================================================
-- 4. stdlib/ext/http/rpc.x
-- ===========================================================================

namespace RpcMoreC

def rpcShutdownText : Str := lit "connection is shut down"
def rpcMismatchText : Str := lit "rpc: response sequence mismatch"

structure RpcClientState where
  closed : Bool
  nextSeq : Nat

inductive RpcExchange where
  | failure (msg : Str)
  | eof
  | reply (respSeq : Nat) (errText : Str) (replyVal : Nat)

def rpcClientCallStep (st : RpcClientState) (ex : RpcExchange) :
    Except Str Nat × RpcClientState :=
  if st.closed then
    (Except.error rpcShutdownText, st)
  else
    let seq := st.nextSeq
    let st' := { st with nextSeq := seq + 1 }
    let res :=
      match ex with
      | RpcExchange.failure msg => Except.error msg
      | RpcExchange.eof => Except.error rpcShutdownText
      | RpcExchange.reply respSeq errText replyVal =>
          if errText.length > 0 then Except.error errText
          else if respSeq ≠ seq then Except.error rpcMismatchText
          else Except.ok replyVal
    (res, st')

theorem rpcClientCall_state_laws :
    (∀ (st : RpcClientState) (ex : RpcExchange), st.closed = true →
        rpcClientCallStep st ex = (Except.error rpcShutdownText, st)) ∧
    (∀ (st : RpcClientState) (ex : RpcExchange), st.closed = false →
        (rpcClientCallStep st ex).2 = { st with nextSeq := st.nextSeq + 1 }) ∧
    (∀ (st : RpcClientState) (ex : RpcExchange), st.closed = false →
        (rpcClientCallStep st ex).2.nextSeq = st.nextSeq + 1 ∧
        (rpcClientCallStep st ex).2.closed = st.closed) := by
  refine ⟨?_, ?_, ?_⟩
  · intro st ex h
    unfold rpcClientCallStep
    rw [ite_eq_left h]
  · intro st ex h
    unfold rpcClientCallStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
  · intro st ex h
    unfold rpcClientCallStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
    exact ⟨rfl, rfl⟩

theorem rpcClientCall_result_laws :
    (∀ (st : RpcClientState) (msg : Str), st.closed = false →
        rpcClientCallStep st (.failure msg) =
          (Except.error msg, { st with nextSeq := st.nextSeq + 1 })) ∧
    (∀ (st : RpcClientState), st.closed = false →
        rpcClientCallStep st .eof =
          (Except.error rpcShutdownText, { st with nextSeq := st.nextSeq + 1 })) ∧
    (∀ (st : RpcClientState) (respSeq : Nat) (errText : Str) (replyVal : Nat),
        st.closed = false → errText.length > 0 →
        rpcClientCallStep st (.reply respSeq errText replyVal) =
          (Except.error errText, { st with nextSeq := st.nextSeq + 1 })) ∧
    (∀ (st : RpcClientState) (respSeq : Nat) (errText : Str) (replyVal : Nat),
        st.closed = false → errText.length = 0 → respSeq ≠ st.nextSeq →
        rpcClientCallStep st (.reply respSeq errText replyVal) =
          (Except.error rpcMismatchText, { st with nextSeq := st.nextSeq + 1 })) ∧
    (∀ (st : RpcClientState) (respSeq : Nat) (errText : Str) (replyVal : Nat),
        st.closed = false → errText.length = 0 → respSeq = st.nextSeq →
        rpcClientCallStep st (.reply respSeq errText replyVal) =
          (Except.ok replyVal, { st with nextSeq := st.nextSeq + 1 })) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro st msg h
    unfold rpcClientCallStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
  · intro st h
    unfold rpcClientCallStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
  · intro st respSeq errText replyVal h hlen
    unfold rpcClientCallStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
    dsimp only
    rw [ite_eq_left hlen]
  · intro st respSeq errText replyVal h hlen hneq
    unfold rpcClientCallStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
    dsimp only
    have hlen' : ¬ errText.length > 0 := by omega
    rw [ite_eq_right hlen']
    rw [ite_eq_left hneq]
  · intro st respSeq errText replyVal h hlen heq
    unfold rpcClientCallStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
    dsimp only
    have hlen' : ¬ errText.length > 0 := by omega
    rw [ite_eq_right hlen']
    have hneq' : ¬ respSeq ≠ st.nextSeq := by omega
    rw [ite_eq_right hneq']


def rpcClientCloseStep (st : RpcClientState) (closeRes : Except Str Unit) :
    Except Str Unit × RpcClientState :=
  if st.closed then (Except.ok (), st)
  else (closeRes, { st with closed := true })

theorem rpcClientClose_laws :
    (∀ (st : RpcClientState) (closeRes : Except Str Unit), st.closed = true →
        rpcClientCloseStep st closeRes = (Except.ok (), st)) ∧
    (∀ (st : RpcClientState) (closeRes : Except Str Unit), st.closed = false →
        rpcClientCloseStep st closeRes = (closeRes, { st with closed := true })) ∧
    (∀ (st : RpcClientState) (closeRes : Except Str Unit),
        (rpcClientCloseStep st closeRes).2.nextSeq = st.nextSeq) ∧
    rpcClientCloseStep { closed := false, nextSeq := 3 } (Except.error [101]) =
      (Except.error [101], { closed := true, nextSeq := 3 }) := by
  refine ⟨?_, ?_, ?_, rfl⟩
  · intro st closeRes h
    unfold rpcClientCloseStep
    rw [ite_eq_left h]
  · intro st closeRes h
    unfold rpcClientCloseStep
    have hn : ¬ st.closed = true := by simp [h]
    rw [ite_eq_right hn]
  · intro st closeRes
    unfold rpcClientCloseStep
    by_cases h : st.closed = true
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]

structure RpcCallModel where
  service_method : Str
  args : Nat
  reply : Nat
  error : Str
  done : List Bool
  reply_slot : List Nat
  error_slot : List Str
  seq : Nat

def rpcCallNewModel (method : Str) (args : Nat) : RpcCallModel :=
  { service_method := method, args := args, reply := 0, error := [],
    done := [], reply_slot := [], error_slot := [], seq := 0 }

def rpcCallIsDone (c : RpcCallModel) : Bool := c.done.length > 0

theorem rpcCallNew_laws (method : Str) (args : Nat) :
    (rpcCallNewModel method args).service_method = method ∧
    (rpcCallNewModel method args).args = args ∧
    (rpcCallNewModel method args).reply = 0 ∧
    (rpcCallNewModel method args).error = [] ∧
    (rpcCallNewModel method args).done = [] ∧
    (rpcCallNewModel method args).reply_slot = [] ∧
    (rpcCallNewModel method args).error_slot = [] ∧
    (rpcCallNewModel method args).seq = 0 ∧
    rpcCallIsDone (rpcCallNewModel method args) = false ∧
    (∀ c : RpcCallModel, rpcCallIsDone c = true ↔ c.done ≠ []) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_⟩
  intro c
  unfold rpcCallIsDone
  cases c.done with
  | nil => simp
  | cons b bs => simp

structure RpcSlots where
  done : List Bool
  reply : List Nat
  error : List Str

def rpcGoRunSyncModel (nullVal : Nat) (outcome : Except Str Nat) (s : RpcSlots) : RpcSlots :=
  match outcome with
  | Except.ok v =>
      { done := s.done ++ [true], reply := s.reply ++ [v], error := s.error ++ [[]] }
  | Except.error msg =>
      { done := s.done ++ [true], reply := s.reply ++ [nullVal], error := s.error ++ [msg] }

theorem rpcGoRunSync_laws (nullVal : Nat) :
    (∀ (v : Nat) (s : RpcSlots), rpcGoRunSyncModel nullVal (Except.ok v) s =
        { done := s.done ++ [true], reply := s.reply ++ [v], error := s.error ++ [[]] }) ∧
    (∀ (msg : Str) (s : RpcSlots), rpcGoRunSyncModel nullVal (Except.error msg) s =
        { done := s.done ++ [true], reply := s.reply ++ [nullVal], error := s.error ++ [msg] }) ∧
    (∀ (outcome : Except Str Nat) (s : RpcSlots),
        (rpcGoRunSyncModel nullVal outcome s).done.length = s.done.length + 1 ∧
        (rpcGoRunSyncModel nullVal outcome s).reply.length = s.reply.length + 1 ∧
        (rpcGoRunSyncModel nullVal outcome s).error.length = s.error.length + 1) := by
  refine ⟨?_, ?_, ?_⟩
  · intro v s; unfold rpcGoRunSyncModel; rfl
  · intro msg s; unfold rpcGoRunSyncModel; rfl
  · intro outcome s
    cases outcome with
    | ok v => simp [rpcGoRunSyncModel]
    | error msg => simp [rpcGoRunSyncModel]

structure RpcReqModel where
  methodTag : Nat
  seq : Nat
  body : Nat

inductive RpcDecodeOutcome where
  | fail (msg : Str)
  | ok (req : RpcReqModel)

def rpcServeRequestModel
    (decode : Str → RpcDecodeOutcome)
    (dispatch : Nat → Nat → Except Str Nat)
    (encode : Nat → Nat → Str → Str)
    (nullVal : Nat) (requestText : Str) : Str :=
  match decode requestText with
  | RpcDecodeOutcome.fail msg => encode 0 nullVal msg
  | RpcDecodeOutcome.ok req =>
      match dispatch req.methodTag req.body with
      | Except.error msg => encode req.seq nullVal msg
      | Except.ok reply => encode req.seq reply []

theorem rpcServeRequest_laws
    (decode : Str → RpcDecodeOutcome)
    (dispatch : Nat → Nat → Except Str Nat)
    (encode : Nat → Nat → Str → Str)
    (nullVal : Nat) (requestText : Str) :
    (∀ msg : Str, decode requestText = RpcDecodeOutcome.fail msg →
        rpcServeRequestModel decode dispatch encode nullVal requestText =
          encode 0 nullVal msg) ∧
    (∀ (req : RpcReqModel) (reply : Nat),
        decode requestText = RpcDecodeOutcome.ok req →
        dispatch req.methodTag req.body = Except.ok reply →
        rpcServeRequestModel decode dispatch encode nullVal requestText =
          encode req.seq reply []) ∧
    (∀ (req : RpcReqModel) (msg : Str),
        decode requestText = RpcDecodeOutcome.ok req →
        dispatch req.methodTag req.body = Except.error msg →
        rpcServeRequestModel decode dispatch encode nullVal requestText =
          encode req.seq nullVal msg) := by
  refine ⟨?_, ?_, ?_⟩
  · intro msg h
    unfold rpcServeRequestModel
    rw [h]
  · intro req reply h1 h2
    unfold rpcServeRequestModel
    rw [h1]
    dsimp only
    rw [h2]
  · intro req msg h1 h2
    unfold rpcServeRequestModel
    rw [h1]
    dsimp only
    rw [h2]

end RpcMoreC

-- ===========================================================================
-- 5. stdlib/ext/http/mail.x
-- ===========================================================================

namespace MailMoreC

def mailContainsByte (target : Nat) : Str → Bool
  | [] => false
  | c :: cs => c == target || mailContainsByte target cs

def mailFindFrom (target : Nat) (i : Nat) : Str → Option Nat
  | [] => none
  | c :: cs => if c = target then some i else mailFindFrom target (i + 1) cs

def mailFindChar (target : Nat) (s : Str) : Option Nat := mailFindFrom target 0 s

def mailRemoveCRLF : Str → Str
  | 13 :: 10 :: rest => mailRemoveCRLF rest
  | c :: rest => c :: mailRemoveCRLF rest
  | [] => []

def mailStripAux (depth : Nat) (inQuote escaped : Bool) (out : Str) :
    Str → Except Str Str
  | [] =>
      if depth ≠ 0 then Except.error (lit "mail: unclosed comment")
      else if inQuote then Except.error (lit "mail: unclosed quoted string")
      else Except.ok out
  | c :: cs =>
      if escaped then
        let out' := if depth = 0 then out ++ [c] else out
        mailStripAux depth inQuote false out' cs
      else if inQuote then
        if c = 92 then mailStripAux depth true true (out ++ [c]) cs
        else if c = 34 then mailStripAux depth false false (out ++ [c]) cs
        else mailStripAux depth true false (out ++ [c]) cs
      else if c = 34 then mailStripAux depth true false (out ++ [c]) cs
      else if c = 40 then mailStripAux (depth + 1) false false out cs
      else if c = 41 then
        if depth = 0 then Except.error (lit "mail: unmatched ')'")
        else mailStripAux (depth - 1) false false out cs
      else if depth = 0 then mailStripAux depth false false (out ++ [c]) cs
      else mailStripAux depth false false out cs

def mailStripComments (s : Str) : Except Str Str :=
  mailStripAux 0 false false [] s

def mailIsWsByte (c : Nat) : Bool := c == 32 || inRange c 9 13

def mailTrimL : Str → Str
  | [] => []
  | c :: cs => if mailIsWsByte c then mailTrimL cs else c :: cs

def mailTrimR (s : Str) : Str := (mailTrimL s.reverse).reverse

def mailTrim (s : Str) : Str := mailTrimR (mailTrimL s)

def mailSplitOn (sep : Nat) : Str → List Str
  | [] => [[]]
  | c :: cs =>
      let rest := mailSplitOn sep cs
      if c = sep then [] :: rest
      else match rest with
        | r :: rs => (c :: r) :: rs
        | [] => [[c]]

def mailFieldsAux (cur : Str) (acc : List Str) : Str → List Str
  | [] => if cur = [] then acc.reverse else (cur :: acc).reverse
  | c :: cs =>
      if mailIsWsByte c then
        if cur = [] then mailFieldsAux [] acc cs
        else mailFieldsAux [] (cur :: acc) cs
      else mailFieldsAux (cur ++ [c]) acc cs

def mailFields (s : Str) : List Str := mailFieldsAux [] [] s

def mailParseDigitsAux (orig : Str) : Str → Nat → Except Str Nat
  | [], acc => Except.ok acc
  | c :: cs, acc =>
      if 48 ≤ c ∧ c ≤ 57 then
        let v := acc * 10 + (c - 48)
        if v > 100000000 then Except.error (lit "mail: invalid date number: " ++ orig)
        else mailParseDigitsAux orig cs v
      else Except.error (lit "mail: invalid date number: " ++ orig)

def mailParseDigitsE (text : Str) : Except Str Nat :=
  if text = [] then Except.error (lit "mail: invalid date number: " ++ text)
  else mailParseDigitsAux text text 0

def mailParseDigitsOpt (text : Str) : Option Nat :=
  match mailParseDigitsE text with
  | Except.ok v => some v
  | Except.error _ => none

def mailMonthNumber (name : Str) : Nat :=
  let l := lowerStr name
  if l = lit "jan" then 1
  else if l = lit "feb" then 2
  else if l = lit "mar" then 3
  else if l = lit "apr" then 4
  else if l = lit "may" then 5
  else if l = lit "jun" then 6
  else if l = lit "jul" then 7
  else if l = lit "aug" then 8
  else if l = lit "sep" then 9
  else if l = lit "oct" then 10
  else if l = lit "nov" then 11
  else if l = lit "dec" then 12
  else 0

def mailWeekdayOpt (name : Str) : Option Nat :=
  let l := lowerStr name
  if l = lit "sun" then some 0
  else if l = lit "mon" then some 1
  else if l = lit "tue" then some 2
  else if l = lit "wed" then some 3
  else if l = lit "thu" then some 4
  else if l = lit "fri" then some 5
  else if l = lit "sat" then some 6
  else none

def mailTwoDigits (v : Nat) : Str :=
  if v < 10 then [48] ++ natStr v else natStr v

def mailFourDigits (v : Nat) : Str :=
  if v < 10 then [48, 48, 48] ++ natStr v
  else if v < 100 then [48, 48] ++ natStr v
  else if v < 1000 then [48] ++ natStr v
  else natStr v

def mailLeapYear (y : Nat) : Bool :=
  y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)

def mailDaysInMonth (y m : Nat) : Nat :=
  if m = 2 then (if mailLeapYear y then 29 else 28)
  else if m = 4 ∨ m = 6 ∨ m = 9 ∨ m = 11 then 30 else 31

def mailIsLetter (c : Nat) : Bool := inRange c 65 90 || inRange c 97 122

def mailIsThreeLetters (s : Str) : Bool :=
  match s with
  | [a, b, c] => mailIsLetter a && mailIsLetter b && mailIsLetter c
  | _ => false

def mailZoneOffset (zone : Str) : Except Str Str :=
  let l := lowerStr zone
  if l = lit "ut" ∨ l = lit "utc" ∨ l = lit "gmt" ∨ l = lit "z" then
    Except.ok (lit "+00:00")
  else if l = lit "est" then Except.ok (lit "-05:00")
  else if l = lit "edt" then Except.ok (lit "-04:00")
  else if l = lit "cst" then Except.ok (lit "-06:00")
  else if l = lit "cdt" then Except.ok (lit "-05:00")
  else if l = lit "mst" then Except.ok (lit "-07:00")
  else if l = lit "mdt" then Except.ok (lit "-06:00")
  else if l = lit "pst" then Except.ok (lit "-08:00")
  else if l = lit "pdt" then Except.ok (lit "-07:00")
  else if zone.length = 5 then
    match zone with
    | [sign, a, b, c, d] =>
        if sign = 43 ∨ sign = 45 then
          match mailParseDigitsE [a, b] with
          | Except.error e => Except.error e
          | Except.ok hh =>
              match mailParseDigitsE [c, d] with
              | Except.error e => Except.error e
              | Except.ok mm =>
                  if hh > 23 ∨ mm > 59 then
                    Except.error (lit "mail: invalid timezone offset")
                  else
                    Except.ok ([sign] ++ mailTwoDigits hh ++ [58] ++ mailTwoDigits mm)
        else Except.error (lit "mail: unknown timezone: " ++ zone)
    | _ => Except.error (lit "mail: unknown timezone: " ++ zone)
  else if zone.length = 3 ∧ mailIsThreeLetters zone then
    Except.ok (lit "+00:00")
  else Except.error (lit "mail: unknown timezone: " ++ zone)

def mailTimePartsOK : List Str → Bool
  | [] => true
  | p :: ps => !(p = [] ∨ p.length > 2) && mailTimePartsOK ps

def mailFormatDate (y mo d h mi s : Nat) (offset : Str) : Str :=
  mailFourDigits y ++ [45] ++ mailTwoDigits mo ++ [45] ++ mailTwoDigits d ++ [84] ++
    mailTwoDigits h ++ [58] ++ mailTwoDigits mi ++ [58] ++ mailTwoDigits s ++ offset

def mailDateWithZone (y mo d h mi s : Nat) (restFields : List Str) : Except Str Str :=
  match restFields with
  | [] => Except.ok (mailFormatDate y mo d h mi s (lit "+00:00"))
  | [zone] =>
      match mailZoneOffset zone with
      | Except.ok off => Except.ok (mailFormatDate y mo d h mi s off)
      | Except.error e => Except.error e
  | _ => Except.error (lit "mail: trailing tokens in date")

def mailParseDateRest (orig rest : Str) : Except Str Str :=
  let fields := mailFields rest
  if fields.length < 4 then Except.error (lit "mail: malformed date: " ++ orig)
  else if fields.length > 5 then Except.error (lit "mail: trailing tokens in date")
  else
    match fields with
    | dayS :: monthS :: yearS :: timeS :: restFields =>
        if dayS.length = 0 ∨ dayS.length > 2 then
          Except.error (lit "mail: invalid day in date")
        else
          match mailParseDigitsOpt dayS with
          | none => Except.error (lit "mail: invalid day in date")
          | some day =>
              if day < 1 ∨ day > 31 then
                Except.error (lit "mail: invalid day in date")
              else
                let month := mailMonthNumber monthS
                if month = 0 then Except.error (lit "mail: invalid month in date")
                else if yearS.length < 2 ∨ yearS.length > 4 then
                  Except.error (lit "mail: invalid year in date")
                else
                  match mailParseDigitsOpt yearS with
                  | none => Except.error (lit "mail: invalid year in date")
                  | some y0 =>
                      let year :=
                        if yearS.length = 2 then (if y0 < 69 then y0 + 2000 else y0 + 1900)
                        else if yearS.length = 3 then y0 + 1900 else y0
                      if year < 1 ∨ year > 9999 then
                        Except.error (lit "mail: invalid year in date")
                      else if day > mailDaysInMonth year month then
                        Except.error (lit "mail: invalid day for month in date")
                      else
                        let timeParts := mailSplitOn 58 timeS
                        if timeParts.length < 2 ∨ timeParts.length > 3 then
                          Except.error (lit "mail: invalid time in date")
                        else if !(mailTimePartsOK timeParts) then
                          Except.error (lit "mail: invalid time in date")
                        else
                          match timeParts with
                          | [hS, mS] =>
                              match mailParseDigitsOpt hS, mailParseDigitsOpt mS with
                              | some hour, some minute =>
                                  if hour > 23 ∨ minute > 59 then
                                    Except.error (lit "mail: invalid time in date")
                                  else mailDateWithZone year month day hour minute 0 restFields
                              | _, _ => Except.error (lit "mail: invalid time in date")
                          | [hS, mS, sS] =>
                              match mailParseDigitsOpt hS, mailParseDigitsOpt mS,
                                  mailParseDigitsOpt sS with
                              | some hour, some minute, some second =>
                                  if hour > 23 ∨ minute > 59 ∨ second > 60 then
                                    Except.error (lit "mail: invalid time in date")
                                  else mailDateWithZone year month day hour minute second restFields
                              | _, _, _ => Except.error (lit "mail: invalid time in date")
                          | _ => Except.error (lit "mail: invalid time in date")
    | _ => Except.error (lit "mail: malformed date: " ++ orig)

def mailParseDate (text : Str) : Except Str Str :=
  let norm := mailRemoveCRLF text
  if mailContainsByte 13 norm || mailContainsByte 10 norm then
    Except.error (lit "mail: invalid newline in date")
  else
    match mailStripComments norm with
    | Except.error e => Except.error e
    | Except.ok stripped =>
        let trimmed := mailTrim stripped
        if trimmed = [] then Except.error (lit "mail: empty date")
        else
          match mailFindChar 44 trimmed with
          | some pos =>
              let weekday := mailTrim (trimmed.take pos)
              match mailWeekdayOpt weekday with
              | none => Except.error (lit "mail: invalid weekday in date: " ++ weekday)
              | some _ =>
                  let rest := mailTrim (trimmed.drop (pos + 1))
                  mailParseDateRest text rest
          | none => mailParseDateRest text trimmed


def mailLastAtAux (i : Nat) (found : Option Nat) : Str → Option Nat
  | [] => found
  | c :: cs => mailLastAtAux (i + 1) (if c = 64 then some i else found) cs

def mailLastAt (s : Str) : Option Nat := mailLastAtAux 0 none s

theorem mailLastAt_laws :
    (∀ s : Str, mailLastAt s = none ↔ ∀ c ∈ s, c ≠ 64) ∧
    (∀ (s : Str) (i : Nat), mailLastAt s = some i →
        i < s.length ∧ 64 ∈ s) ∧
    mailLastAt [64, 65, 64] = some 2 ∧
    mailLastAt [1, 64, 2] = some 1 ∧
    mailLastAt [64] = some 0 ∧
    mailLastAt [1, 2] = none ∧
    mailLastAt [] = none := by
  have hSomeFound : ∀ (s : Str) (i k : Nat),
      ∃ j, mailLastAtAux i (some k) s = some j := by
    intro s
    induction s with
    | nil => intro i k; exact ⟨k, rfl⟩
    | cons c cs ih =>
        intro i k
        unfold mailLastAtAux
        by_cases hc : c = 64
        · rw [ite_eq_left hc]
          exact ih (i + 1) i
        · rw [ite_eq_right hc]
          exact ih (i + 1) k
  have hNone : ∀ (s : Str) (i : Nat) (found : Option Nat),
      mailLastAtAux i found s = none ↔ found = none ∧ ∀ x ∈ s, x ≠ 64 := by
    intro s
    induction s with
    | nil => intro i found; simp [mailLastAtAux]
    | cons c cs ih =>
        intro i found
        unfold mailLastAtAux
        by_cases hc : c = 64
        · rw [ite_eq_left hc]
          rcases hSomeFound cs (i + 1) i with ⟨j, hj⟩
          rw [hj]
          constructor
          · intro h; cases h
          · intro h; exact absurd hc (h.2 c (by simp))
        · rw [ite_eq_right hc, ih (i + 1) found]
          constructor
          · rintro ⟨hfn, hno⟩
            exact ⟨hfn, fun x hx => by
              rcases List.mem_cons.mp hx with rfl | hx
              · exact hc
              · exact hno x hx⟩
          · rintro ⟨hfn, hno⟩
            exact ⟨hfn, fun x hx => hno x (by simp [hx])⟩
  have hBound : ∀ (s : Str) (i : Nat) (found : Option Nat),
      (∀ k, found = some k → k < i) → ∀ j,
        mailLastAtAux i found s = some j → j < i + s.length := by
    intro s
    induction s with
    | nil =>
        intro i found hinv j h
        unfold mailLastAtAux at h
        simpa using hinv j h
    | cons c cs ih =>
        intro i found hinv j h
        unfold mailLastAtAux at h
        by_cases hc : c = 64
        · rw [ite_eq_left hc] at h
          have hinv' : ∀ k, some i = some k → k < i + 1 := by
            intro k hk; injection hk with hk'; subst hk'; omega
          have hres := ih (i + 1) (some i) hinv' j h
          simp only [List.length_cons]
          omega
        · rw [ite_eq_right hc] at h
          have hinv' : ∀ k, found = some k → k < i + 1 := by
            intro k hk; have := hinv k hk; omega
          have hres := ih (i + 1) found hinv' j h
          simp only [List.length_cons]
          omega
  refine ⟨?_, ?_, rfl, rfl, rfl, rfl, rfl⟩
  · intro s
    unfold mailLastAt
    have := hNone s 0 none
    simpa using this
  · intro s i hi
    have hmem : 64 ∈ s := by
      by_cases hpos : 64 ∈ s
      · exact hpos
      · exfalso
        have hno : ∀ x ∈ s, x ≠ 64 := by
          intro x hx hx64
          exact hpos (hx64 ▸ hx)
        have hNoneRes : mailLastAt s = none := by
          unfold mailLastAt
          exact (hNone s 0 none).mpr ⟨rfl, hno⟩
        rw [hi] at hNoneRes
        cases hNoneRes
    have hb : i < s.length := by
      have hinv : ∀ k, (none : Option Nat) = some k → k < 0 := by
        intro k hk; cases hk
      unfold mailLastAt at hi
      simpa using hBound s 0 none hinv i hi
    exact ⟨hb, hmem⟩

theorem mailParseDate_newline_error (text : Str)
    (h : (mailContainsByte 13 (mailRemoveCRLF text) ||
          mailContainsByte 10 (mailRemoveCRLF text)) = true) :
    mailParseDate text = Except.error (lit "mail: invalid newline in date") := by
  unfold mailParseDate
  rw [ite_eq_left h]

theorem mailParseDate_empty_error (text stripped : Str)
    (hnew : (mailContainsByte 13 (mailRemoveCRLF text) ||
             mailContainsByte 10 (mailRemoveCRLF text)) = false)
    (hstrip : mailStripComments (mailRemoveCRLF text) = Except.ok stripped)
    (hempty : mailTrim stripped = []) :
    mailParseDate text = Except.error (lit "mail: empty date") := by
  unfold mailParseDate
  have hn : ¬ ((mailContainsByte 13 (mailRemoveCRLF text) ||
      mailContainsByte 10 (mailRemoveCRLF text)) = true) := by simp [hnew]
  rw [ite_eq_right hn]
  dsimp only
  rw [hstrip]
  dsimp only
  rw [ite_eq_left hempty]


theorem mailParseDate_valid_examples :
    mailParseDate (lit "Wed, 21 Oct 2015 07:28:00 GMT") =
      Except.ok (lit "2015-10-21T07:28:00+00:00") ∧
    mailParseDate (lit "21 Oct 2015 07:28:00 -0500") =
      Except.ok (lit "2015-10-21T07:28:00-05:00") ∧
    mailParseDate (lit "21 Oct 2015 07:28:00 +0200 (CEST)") =
      Except.ok (lit "2015-10-21T07:28:00+02:00") ∧
    mailParseDate (lit "1 Jan 68 00:00:00 UT") =
      Except.ok (lit "2068-01-01T00:00:00+00:00") ∧
    mailParseDate (lit "1 Jan 69 00:00:00 Z") =
      Except.ok (lit "1969-01-01T00:00:00+00:00") ∧
    mailParseDate (lit "1 Jan 106 00:00:00 UTC") =
      Except.ok (lit "2006-01-01T00:00:00+00:00") ∧
    mailParseDate (lit "29 Feb 2024 12:34:56 EST") =
      Except.ok (lit "2024-02-29T12:34:56-05:00") ∧
    mailParseDate (lit "31 Dec 2023 23:59:60 UTC") =
      Except.ok (lit "2023-12-31T23:59:60+00:00") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00 XYZ") =
      Except.ok (lit "2000-01-01T00:00:00+00:00") ∧
    mailParseDate (lit "Wed, 21 Oct 2015 " ++ [13, 10] ++ lit "07:28:00 GMT") =
      Except.ok (lit "2015-10-21T07:28:00+00:00") ∧
    mailParseDate (lit "1 Jan 2000 00:00 UTC") =
      Except.ok (lit "2000-01-01T00:00:00+00:00") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00") =
      Except.ok (lit "2000-01-01T00:00:00+00:00") := by
  repeat first | apply And.intro | rfl

theorem mailParseDate_error_examples :
    mailParseDate (lit "") = Except.error (lit "mail: empty date") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00 " ++ [10]) =
      Except.error (lit "mail: invalid newline in date") ∧
    mailParseDate (lit "Foo, 1 Jan 2000 00:00:00 UTC") =
      Except.error (lit "mail: invalid weekday in date: Foo") ∧
    mailParseDate (lit "1 Jan 2000") =
      Except.error (lit "mail: malformed date: 1 Jan 2000") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00 UTC extra") =
      Except.error (lit "mail: trailing tokens in date") ∧
    mailParseDate (lit "32 Jan 2000 00:00:00") =
      Except.error (lit "mail: invalid day in date") ∧
    mailParseDate (lit "1 Foo 2000 00:00:00") =
      Except.error (lit "mail: invalid month in date") ∧
    mailParseDate (lit "1 Jan 0000 00:00:00") =
      Except.error (lit "mail: invalid year in date") ∧
    mailParseDate (lit "31 Feb 2023 00:00:00") =
      Except.error (lit "mail: invalid day for month in date") ∧
    mailParseDate (lit "1 Jan 2000 25:00:00") =
      Except.error (lit "mail: invalid time in date") ∧
    mailParseDate (lit "1 Jan 2000 00:60:00") =
      Except.error (lit "mail: invalid time in date") ∧
    mailParseDate (lit "1 Jan 2000 00:00:61") =
      Except.error (lit "mail: invalid time in date") ∧
    mailParseDate (lit "1 Jan 2000 00::00") =
      Except.error (lit "mail: invalid time in date") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00 +2400") =
      Except.error (lit "mail: invalid timezone offset") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00 WXYZ") =
      Except.error (lit "mail: unknown timezone: WXYZ") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00 UTC (oops") =
      Except.error (lit "mail: unclosed comment") ∧
    mailParseDate (lit "1 Jan 2000 00:00:00 UTC )") =
      Except.error (lit "mail: unmatched ')'") ∧
    mailParseDate ([34] ++ lit "unclosed") =
      Except.error (lit "mail: unclosed quoted string") := by
  repeat first | apply And.intro | rfl

end MailMoreC

-- ===========================================================================
-- 6. stdlib/ext/http/multipart.x
-- ===========================================================================

namespace MultipartMoreC

def mpSlice (data : Str) (start finish : Nat) : Str :=
  (data.drop start).take (finish - start)

def mpFinish (pos total : Nat) (maxBytes : Int) : Nat :=
  if 0 ≤ maxBytes ∧ pos + maxBytes.toNat < total then pos + maxBytes.toNat else total

structure MPFile where
  content : Str
  pos : Nat
  closed : Bool

def mpFileRead (f : MPFile) (maxBytes : Int) : Except Str (Str × MPFile) :=
  if f.closed then Except.error (lit "multipart: file already closed")
  else if f.pos ≥ f.content.length then Except.ok ([], f)
  else
    let finish := mpFinish f.pos f.content.length maxBytes
    Except.ok (mpSlice f.content f.pos finish, { f with pos := finish })

theorem mpFileRead_laws (f : MPFile) (maxBytes : Int) :
    (f.closed = true →
        mpFileRead f maxBytes = Except.error (lit "multipart: file already closed")) ∧
    (f.closed = false → f.pos ≥ f.content.length →
        mpFileRead f maxBytes = Except.ok ([], f)) ∧
    (f.closed = false → f.pos < f.content.length → 0 ≤ maxBytes →
        mpFinish f.pos f.content.length maxBytes =
          min f.content.length (f.pos + maxBytes.toNat) ∧
        mpFileRead f maxBytes =
          Except.ok (mpSlice f.content f.pos (mpFinish f.pos f.content.length maxBytes),
                     { f with pos := mpFinish f.pos f.content.length maxBytes })) ∧
    (f.closed = false → f.pos < f.content.length → maxBytes < 0 →
        mpFinish f.pos f.content.length maxBytes = f.content.length ∧
        mpFileRead f maxBytes =
          Except.ok (mpSlice f.content f.pos f.content.length,
                     { f with pos := f.content.length })) ∧
    (mpFileRead { content := [97, 98, 99], pos := 0, closed := false } 2 =
      Except.ok ([97, 98], { content := [97, 98, 99], pos := 2, closed := false })) ∧
    (mpFileRead { content := [97, 98, 99], pos := 3, closed := false } 2 =
      Except.ok ([], { content := [97, 98, 99], pos := 3, closed := false })) ∧
    (mpFileRead { content := [97, 98, 99], pos := 0, closed := true } 2 =
      Except.error (lit "multipart: file already closed")) := by
  refine ⟨?_, ?_, ?_, ?_, rfl, rfl, rfl⟩
  · intro h
    unfold mpFileRead
    rw [ite_eq_left h]
  · intro hc hpos
    unfold mpFileRead
    have hn : ¬ f.closed = true := by simp [hc]
    rw [ite_eq_right hn]
    rw [ite_eq_left hpos]
  · intro hc hpos hnonneg
    unfold mpFinish
    constructor
    · by_cases hlt : f.pos + maxBytes.toNat < f.content.length
      · have hcond : 0 ≤ maxBytes ∧ f.pos + maxBytes.toNat < f.content.length :=
          ⟨hnonneg, hlt⟩
        rw [ite_eq_left hcond]
        exact (Nat.min_eq_right (Nat.le_of_lt hlt)).symm
      · have hcond : ¬ (0 ≤ maxBytes ∧ f.pos + maxBytes.toNat < f.content.length) := by
          intro hc'; exact hlt hc'.2
        rw [ite_eq_right hcond]
        have hge : f.content.length ≤ f.pos + maxBytes.toNat := Nat.le_of_not_lt hlt
        exact (Nat.min_eq_left hge).symm
    · unfold mpFileRead
      have hn : ¬ f.closed = true := by simp [hc]
      rw [ite_eq_right hn]
      have hposn : ¬ f.pos ≥ f.content.length := by omega
      rw [ite_eq_right hposn]
      dsimp only
      rfl
  · intro hc hpos hneg
    have hcond : ¬ (0 ≤ maxBytes ∧ f.pos + maxBytes.toNat < f.content.length) := by
      intro hc'; omega
    constructor
    · unfold mpFinish
      rw [ite_eq_right hcond]
    · unfold mpFileRead
      have hn : ¬ f.closed = true := by simp [hc]
      rw [ite_eq_right hn]
      have hposn : ¬ f.pos ≥ f.content.length := by omega
      rw [ite_eq_right hposn]
      unfold mpFinish
      rw [ite_eq_right hcond]

def mpFileReadAt (f : MPFile) (offset maxBytes : Int) : Except Str Str :=
  if f.closed then Except.error (lit "multipart: file already closed")
  else if offset < 0 then Except.error (lit "multipart: invalid offset")
  else
    let off := offset.toNat
    if off > f.content.length then Except.error (lit "multipart: invalid offset")
    else Except.ok (mpSlice f.content off (mpFinish off f.content.length maxBytes))

theorem mpFileReadAt_laws (f : MPFile) (offset maxBytes : Int) :
    (f.closed = true →
        mpFileReadAt f offset maxBytes = Except.error (lit "multipart: file already closed")) ∧
    (f.closed = false → offset < 0 →
        mpFileReadAt f offset maxBytes = Except.error (lit "multipart: invalid offset")) ∧
    (f.closed = false → 0 ≤ offset → offset.toNat > f.content.length →
        mpFileReadAt f offset maxBytes = Except.error (lit "multipart: invalid offset")) ∧
    (f.closed = false → 0 ≤ offset → offset.toNat ≤ f.content.length →
        mpFileReadAt f offset maxBytes =
          Except.ok (mpSlice f.content offset.toNat (mpFinish offset.toNat f.content.length maxBytes))) ∧
    (mpFileReadAt { content := [97, 98, 99], pos := 1, closed := false } 1 2 = Except.ok [98, 99]) ∧
    (mpFileReadAt { content := [97, 98, 99], pos := 0, closed := false } (-1) 2 =
      Except.error (lit "multipart: invalid offset")) ∧
    (mpFileReadAt { content := [97, 98, 99], pos := 0, closed := false } 4 2 =
      Except.error (lit "multipart: invalid offset")) := by
  refine ⟨?_, ?_, ?_, ?_, rfl, rfl, rfl⟩
  · intro h
    unfold mpFileReadAt
    rw [ite_eq_left h]
  · intro hc hneg
    unfold mpFileReadAt
    have hn : ¬ f.closed = true := by simp [hc]
    rw [ite_eq_right hn, ite_eq_left hneg]
  · intro hc hnonneg hbig
    unfold mpFileReadAt
    have hn : ¬ f.closed = true := by simp [hc]
    rw [ite_eq_right hn]
    have hne : ¬ offset < 0 := by omega
    rw [ite_eq_right hne]
    dsimp only
    rw [ite_eq_left hbig]
  · intro hc hnonneg hle
    unfold mpFileReadAt
    have hn : ¬ f.closed = true := by simp [hc]
    rw [ite_eq_right hn]
    have hne : ¬ offset < 0 := by omega
    rw [ite_eq_right hne]
    dsimp only
    have hnbig : ¬ offset.toNat > f.content.length := by omega
    rw [ite_eq_right hnbig]

def mpClampTarget (len : Nat) (raw : Int) : Nat :=
  let total : Int := Int.ofNat len
  let clamped : Int := if raw < 0 then 0 else if raw > total then total else raw
  clamped.toNat

def mpSeekRaw (f : MPFile) (offset whence : Int) : Int :=
  let total : Int := Int.ofNat f.content.length
  if whence = 1 then Int.ofNat f.pos + offset
  else if whence = 2 then total + offset else offset

def mpSeekTarget (f : MPFile) (offset whence : Int) : Nat :=
  mpClampTarget f.content.length (mpSeekRaw f offset whence)

def mpFileSeek (f : MPFile) (offset whence : Int) : Except Str (Nat × MPFile) :=
  if f.closed then Except.error (lit "multipart: file already closed")
  else if whence < 0 ∨ whence > 2 then Except.error (lit "multipart: invalid whence")
  else
    let target := mpSeekTarget f offset whence
    Except.ok (target, { f with pos := target })

theorem mpClampTarget_le (len : Nat) (raw : Int) : mpClampTarget len raw ≤ len := by
  unfold mpClampTarget
  dsimp only
  by_cases hneg : raw < 0
  · rw [ite_eq_left hneg]
    simp
  · rw [ite_eq_right hneg]
    by_cases hbig : raw > Int.ofNat len
    · rw [ite_eq_left hbig]
      simp
    · rw [ite_eq_right hbig]
      have hle : raw ≤ Int.ofNat len := by omega
      exact Int.toNat_le.mpr hle

theorem mpFileSeek_laws (f : MPFile) (offset whence : Int) :
    (f.closed = true →
        mpFileSeek f offset whence = Except.error (lit "multipart: file already closed")) ∧
    (f.closed = false → (whence < 0 ∨ whence > 2) →
        mpFileSeek f offset whence = Except.error (lit "multipart: invalid whence")) ∧
    (f.closed = false → 0 ≤ whence → whence ≤ 2 →
        mpFileSeek f offset whence =
          Except.ok (mpSeekTarget f offset whence, { f with pos := mpSeekTarget f offset whence }) ∧
        mpSeekTarget f offset whence ≤ f.content.length) ∧
    (f.closed = false → whence = 0 →
        mpSeekTarget f offset whence = mpClampTarget f.content.length offset) ∧
    (f.closed = false → whence = 1 →
        mpSeekTarget f offset whence =
          mpClampTarget f.content.length (Int.ofNat f.pos + offset)) ∧
    (f.closed = false → whence = 2 →
        mpSeekTarget f offset whence =
          mpClampTarget f.content.length (Int.ofNat f.content.length + offset)) ∧
    (mpFileSeek { content := [97, 98, 99], pos := 0, closed := false } (-5) 1 =
      Except.ok (0, { content := [97, 98, 99], pos := 0, closed := false })) ∧
    (mpFileSeek { content := [97, 98, 99], pos := 0, closed := false } 99 2 =
      Except.ok (3, { content := [97, 98, 99], pos := 3, closed := false })) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, rfl, rfl⟩
  · intro h
    unfold mpFileSeek
    rw [ite_eq_left h]
  · intro hc hinv
    unfold mpFileSeek
    have hn : ¬ f.closed = true := by simp [hc]
    rw [ite_eq_right hn, ite_eq_left hinv]
  · intro hc hge hle
    unfold mpFileSeek
    have hn : ¬ f.closed = true := by simp [hc]
    rw [ite_eq_right hn]
    have hnot : ¬ (whence < 0 ∨ whence > 2) := by omega
    rw [ite_eq_right hnot]
    exact ⟨rfl, mpClampTarget_le _ _⟩
  · intro hc hw
    unfold mpSeekTarget mpSeekRaw
    rw [ite_eq_right (show ¬ whence = 1 by omega)]
    rw [ite_eq_right (show ¬ whence = 2 by omega)]
  · intro hc hw
    unfold mpSeekTarget mpSeekRaw
    rw [ite_eq_left hw]
  · intro hc hw
    unfold mpSeekTarget mpSeekRaw
    rw [ite_eq_right (show ¬ whence = 1 by omega)]
    rw [ite_eq_left hw]

structure MPWriter where
  boundary : Str
  buffer : Str
  closed : Bool
  lastPartOpen : Bool

def mpBoundaryCharOk (c : Nat) : Bool :=
  inRange c 48 57 || inRange c 65 90 || inRange c 97 122 ||
  c == 39 || c == 40 || c == 41 || c == 43 || c == 95 || c == 44 ||
  c == 45 || c == 46 || c == 47 || c == 58 || c == 61 || c == 63 || c == 32

def mpBoundaryLoopOK : Str → Bool
  | [] => true
  | [c] => mpBoundaryCharOk c && !(c == 32)
  | c :: cs => mpBoundaryCharOk c && mpBoundaryLoopOK cs

def mpSetBoundary (w : MPWriter) (b : Str) : Except Str MPWriter :=
  if w.closed = true ∨ w.lastPartOpen = true then
    Except.error (lit "multipart: writer already used")
  else if b = [] then Except.error (lit "multipart: boundary is empty")
  else if b.length > 70 then Except.error (lit "multipart: invalid boundary length")
  else if ¬ mpBoundaryLoopOK b = true then
    Except.error (lit "multipart: invalid boundary character")
  else Except.ok { w with boundary := b }

theorem mpWriterSetBoundary_laws (w : MPWriter) (b : Str) :
    (w.closed = true ∨ w.lastPartOpen = true →
        mpSetBoundary w b = Except.error (lit "multipart: writer already used")) ∧
    (w.closed = false → w.lastPartOpen = false → b = [] →
        mpSetBoundary w b = Except.error (lit "multipart: boundary is empty")) ∧
    (w.closed = false → w.lastPartOpen = false → b ≠ [] → b.length > 70 →
        mpSetBoundary w b = Except.error (lit "multipart: invalid boundary length")) ∧
    (w.closed = false → w.lastPartOpen = false → b ≠ [] → b.length ≤ 70 →
        ¬ mpBoundaryLoopOK b = true →
        mpSetBoundary w b = Except.error (lit "multipart: invalid boundary character")) ∧
    (w.closed = false → w.lastPartOpen = false → b ≠ [] → b.length ≤ 70 →
        mpBoundaryLoopOK b = true →
        mpSetBoundary w b = Except.ok { w with boundary := b }) ∧
    mpSetBoundary { boundary := [], buffer := [], closed := false, lastPartOpen := false }
        (lit "abc") =
      Except.ok { boundary := lit "abc", buffer := [], closed := false, lastPartOpen := false } ∧
    mpSetBoundary { boundary := [], buffer := [], closed := false, lastPartOpen := false }
        (lit "abc ") =
      Except.error (lit "multipart: invalid boundary character") := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold mpSetBoundary
    rw [ite_eq_left h]
  · intro hc hl hb
    unfold mpSetBoundary
    have hfirst : ¬ (w.closed = true ∨ w.lastPartOpen = true) := by simp [hc, hl]
    rw [ite_eq_right hfirst, ite_eq_left hb]
  · intro hc hl hb hlen
    unfold mpSetBoundary
    have hfirst : ¬ (w.closed = true ∨ w.lastPartOpen = true) := by simp [hc, hl]
    rw [ite_eq_right hfirst]
    have hb' : ¬ b = [] := hb
    rw [ite_eq_right hb', ite_eq_left hlen]
  · intro hc hl hb hlen hloop
    unfold mpSetBoundary
    have hfirst : ¬ (w.closed = true ∨ w.lastPartOpen = true) := by simp [hc, hl]
    rw [ite_eq_right hfirst]
    have hb' : ¬ b = [] := hb
    rw [ite_eq_right hb']
    have hlen' : ¬ b.length > 70 := by omega
    rw [ite_eq_right hlen', ite_eq_left (show ¬ mpBoundaryLoopOK b = true from hloop)]
  · intro hc hl hb hlen hloop
    unfold mpSetBoundary
    have hfirst : ¬ (w.closed = true ∨ w.lastPartOpen = true) := by simp [hc, hl]
    rw [ite_eq_right hfirst]
    have hb' : ¬ b = [] := hb
    rw [ite_eq_right hb']
    have hlen' : ¬ b.length > 70 := by omega
    rw [ite_eq_right hlen']
    have hnloop : ¬ ¬ mpBoundaryLoopOK b = true := by simp [hloop]
    rw [ite_eq_right hnloop]
  · rfl
  · rfl


def mpEmitBoundary (buf boundary : Str) : Str :=
  buf ++ (if buf = [] then [] else [13, 10]) ++ lit "--" ++ boundary ++ [13, 10]

def mpHeaderLines : List (Str × Str) → Str
  | [] => []
  | (k, v) :: rest => k ++ [58, 32] ++ v ++ [13, 10] ++ mpHeaderLines rest

def mpWriterWritePart (w : MPWriter) (header : List (Str × Str)) (body : Str) :
    Except Str MPWriter :=
  if w.closed then Except.error (lit "multipart: writer is closed")
  else Except.ok { w with
    buffer := mpEmitBoundary w.buffer w.boundary ++ mpHeaderLines header ++ [13, 10] ++ body,
    lastPartOpen := true }

def mpWriterWriteField (w : MPWriter) (fieldName value : Str) : Except Str MPWriter :=
  mpWriterWritePart w
    [(lit "Content-Disposition", lit "form-data; name=" ++ [34] ++ fieldName ++ [34])]
    value

theorem mpWriterWritePart_laws (w : MPWriter) (header : List (Str × Str)) (body : Str) :
    (w.closed = true →
        mpWriterWritePart w header body = Except.error (lit "multipart: writer is closed")) ∧
    (w.closed = false → mpWriterWritePart w header body =
        Except.ok { w with
          buffer := mpEmitBoundary w.buffer w.boundary ++ mpHeaderLines header ++ [13, 10] ++ body,
          lastPartOpen := true }) := by
  refine ⟨?_, ?_⟩
  · intro h
    unfold mpWriterWritePart
    rw [ite_eq_left h]
  · intro h
    unfold mpWriterWritePart
    have hn : ¬ w.closed = true := by simp [h]
    rw [ite_eq_right hn]

theorem mpWriterWriteField_laws (w : MPWriter) (fieldName value : Str) :
    (w.closed = true →
        mpWriterWriteField w fieldName value =
          Except.error (lit "multipart: writer is closed")) ∧
    (w.closed = false → mpWriterWriteField w fieldName value =
        Except.ok { w with
          buffer := mpEmitBoundary w.buffer w.boundary ++
            mpHeaderLines [(lit "Content-Disposition",
              lit "form-data; name=" ++ [34] ++ fieldName ++ [34])] ++
            [13, 10] ++ value,
          lastPartOpen := true }) := by
  refine ⟨?_, ?_⟩
  · intro h
    unfold mpWriterWriteField
    exact (mpWriterWritePart_laws w _ value).1 h
  · intro h
    unfold mpWriterWriteField
    exact (mpWriterWritePart_laws w _ value).2 h

structure MPPartInfo where
  name : Str
  filename : Str
  body : Str
  textOK : Bool

structure MPFormModel where
  values : List (Str × List Str)
  files : List (Str × List Nat)

def mpMapGet {α : Type} (k : Str) : List (Str × List α) → List α
  | [] => []
  | (k', v) :: rest => if k' = k then v else mpMapGet k rest

def mpMapPut {α : Type} (k : Str) (v : List α) :
    List (Str × List α) → List (Str × List α)
  | [] => [(k, v)]
  | (k', v') :: rest => if k' = k then (k, v) :: rest else (k', v') :: mpMapPut k v rest

def mpReadFormFrom (effMax : Nat) : Nat → Nat → MPFormModel →
    List MPPartInfo → Except Str (Nat × MPFormModel)
  | _, memory, form, [] => Except.ok (memory, form)
  | count, memory, form, p :: ps =>
      let c' := count + 1
      if c' > 1000 then Except.error (lit "multipart: message too large")
      else if p.name = [] then mpReadFormFrom effMax c' memory form ps
      else if p.body.length > effMax - memory then
        Except.error (lit "multipart: message too large")
      else
        let memory' := memory + p.body.length
        if p.filename ≠ [] then
          let files' := mpMapPut p.name (mpMapGet p.name form.files ++ [p.body.length]) form.files
          mpReadFormFrom effMax c' memory' { form with files := files' } ps
        else
          let old := mpMapGet p.name form.values
          let vals := if p.textOK then old ++ [p.body] else old
          let values' := mpMapPut p.name vals form.values
          mpReadFormFrom effMax c' memory' { form with values := values' } ps

def mpReadForm (maxMemory : Int) (parts : List MPPartInfo) : Except Str MPFormModel :=
  let effMax := if maxMemory < 0 then 0 else maxMemory.toNat
  match mpReadFormFrom effMax 0 0 { values := [], files := [] } parts with
  | Except.ok (_, form) => Except.ok form
  | Except.error e => Except.error e


theorem mpReadForm_laws :
    mpReadForm 10 [] = Except.ok { values := [], files := [] } ∧
    mpReadForm 10 [{ name := [97], filename := [], body := [120], textOK := true }] =
      Except.ok { values := [([97], [[120]])], files := [] } ∧
    mpReadForm 10 [{ name := [102], filename := [102, 46, 116, 120, 116],
                     body := [49, 50, 51], textOK := true }] =
      Except.ok { values := [], files := [([102], [3])] } ∧
    mpReadForm 10 [{ name := [], filename := [], body := [97], textOK := true }] =
      Except.ok { values := [], files := [] } ∧
    mpReadForm 2 [{ name := [97], filename := [], body := [1, 2, 3], textOK := true }] =
      Except.error (lit "multipart: message too large") ∧
    (∀ (parts : List MPPartInfo) (eff c mem : Nat) (form : MPFormModel)
        (mem' : Nat) (form' : MPFormModel),
        c ≤ 1000 → mem ≤ eff →
        mpReadFormFrom eff c mem form parts = Except.ok (mem', form') →
          c + parts.length ≤ 1000 ∧ mem ≤ mem' ∧ mem' ≤ eff) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_⟩
  intro parts
  induction parts with
  | nil =>
      intro eff c mem form mem' form' hc0 hmem hres
      unfold mpReadFormFrom at hres
      injection hres with hpair
      have hm : mem = mem' := by injection hpair
      have hf : form = form' := by injection hpair
      subst hm
      subst hf
      exact ⟨by simpa using hc0, Nat.le_refl _, hmem⟩
  | cons p ps ih =>
      intro eff c mem form mem' form' hc0 hmem hres
      unfold mpReadFormFrom at hres
      dsimp only at hres
      by_cases hc : c + 1 > 1000
      · rw [ite_eq_left hc] at hres
        cases hres
      · rw [ite_eq_right hc] at hres
        have hc1 : c + 1 ≤ 1000 := by omega
        by_cases hn : p.name = []
        · rw [ite_eq_left hn] at hres
          rcases ih eff (c + 1) mem form mem' form' hc1 hmem hres with ⟨hl, hle, hfe⟩
          refine ⟨?_, hle, hfe⟩
          simp only [List.length_cons]
          omega
        · rw [ite_eq_right hn] at hres
          by_cases hbig : p.body.length > eff - mem
          · rw [ite_eq_left hbig] at hres
            cases hres
          · rw [ite_eq_right hbig] at hres
            have hmem2 : mem + p.body.length ≤ eff := by omega
            by_cases hfile : p.filename ≠ []
            · rw [ite_eq_left hfile] at hres
              have hrec := ih eff (c + 1) (mem + p.body.length) _ mem' form' hc1 hmem2 hres
              refine ⟨?_, ?_, hrec.2.2⟩
              · simp only [List.length_cons]; omega
              · omega
            · rw [ite_eq_right hfile] at hres
              have hrec := ih eff (c + 1) (mem + p.body.length) _ mem' form' hc1 hmem2 hres
              refine ⟨?_, ?_, hrec.2.2⟩
              · simp only [List.length_cons]; omega
              · omega

end MultipartMoreC

-- ===========================================================================
-- 7. stdlib/ext/http/websocket.x
-- ===========================================================================

namespace WebsocketMoreC

def wsValidateKey (b64decode : Str → Except Str (List Nat)) (key : Str) : Bool :=
  let t := trimOws key
  if t = [] then false
  else
    match b64decode t with
    | Except.ok raw => decide (raw.length = 16)
    | Except.error _ => false

theorem wsValidateKey_laws (b64decode : Str → Except Str (List Nat)) :
    (∀ key : Str, trimOws key = [] → wsValidateKey b64decode key = false) ∧
    (∀ (key raw : Str), trimOws key ≠ [] →
        b64decode (trimOws key) = Except.ok raw →
        wsValidateKey b64decode key = decide (raw.length = 16)) ∧
    (∀ (key : Str) (e : Str), trimOws key ≠ [] →
        b64decode (trimOws key) = Except.error e →
        wsValidateKey b64decode key = false) ∧
    wsValidateKey (fun _ => Except.ok [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15])
        [32, 97, 32] = true ∧
    wsValidateKey (fun _ => Except.ok [1, 2]) [97] = false ∧
    wsValidateKey (fun _ => Except.error [65]) [97] = false := by
  refine ⟨?_, ?_, ?_, rfl, rfl, rfl⟩
  · intro key h
    unfold wsValidateKey
    dsimp only
    rw [ite_eq_left h]
  · intro key raw hne hdec
    unfold wsValidateKey
    dsimp only
    have hn : ¬ trimOws key = [] := hne
    rw [ite_eq_right hn]
    rw [hdec]
  · intro key e hne herr
    unfold wsValidateKey
    dsimp only
    have hn : ¬ trimOws key = [] := hne
    rw [ite_eq_right hn]
    rw [herr]

def wsVerifyAccept (acceptKey : Str → Str) (clientKey accept : Str) : Bool :=
  trimOws accept == acceptKey clientKey

theorem wsVerifyAccept_laws (acceptKey : Str → Str) :
    (∀ (clientKey accept : Str),
        wsVerifyAccept acceptKey clientKey accept = true ↔
          trimOws accept = acceptKey clientKey) ∧
    (∀ (clientKey accept : Str),
        wsVerifyAccept acceptKey clientKey accept = false ↔
          trimOws accept ≠ acceptKey clientKey) ∧
    wsVerifyAccept (fun k => k ++ [33]) [97] [32, 97, 33, 32] = true ∧
    wsVerifyAccept (fun k => k ++ [33]) [97] [97, 34] = false := by
  refine ⟨?_, ?_, rfl, rfl⟩
  · intro clientKey accept
    unfold wsVerifyAccept
    exact beq_iff_eq
  · intro clientKey accept
    unfold wsVerifyAccept
    have h := beq_iff_eq (a := trimOws accept) (b := acceptKey clientKey)
    constructor
    · intro hf heq
      have ht : (trimOws accept == acceptKey clientKey) = true := h.mpr heq
      rw [hf] at ht
      cases ht
    · intro hne
      cases hb : (trimOws accept == acceptKey clientKey) with
      | false => rfl
      | true => exact absurd (h.mp hb) hne

def wsConnSendModel (maskRes : Except Str (List Nat))
    (encode : List Nat → Except Str (List Nat))
    (writeAll : List Nat → Except Str Unit) : Except Str Unit :=
  match maskRes with
  | Except.error e => Except.error e
  | Except.ok m =>
      match encode m with
      | Except.error e => Except.error e
      | Except.ok frame => writeAll frame

theorem wsConnSend_laws :
    (∀ (e : Str) (encode : List Nat → Except Str (List Nat))
        (writeAll : List Nat → Except Str Unit),
        wsConnSendModel (Except.error e) encode writeAll = Except.error e) ∧
    (∀ (m : List Nat) (encode : List Nat → Except Str (List Nat))
        (writeAll : List Nat → Except Str Unit) (e : Str),
        encode m = Except.error e →
        wsConnSendModel (Except.ok m) encode writeAll = Except.error e) ∧
    (∀ (m : List Nat) (encode : List Nat → Except Str (List Nat))
        (writeAll : List Nat → Except Str Unit) (frame : List Nat),
        encode m = Except.ok frame →
        wsConnSendModel (Except.ok m) encode writeAll = writeAll frame) := by
  refine ⟨?_, ?_, ?_⟩
  · intro e encode writeAll; rfl
  · intro m encode writeAll e h
    unfold wsConnSendModel
    dsimp only
    rw [h]
  · intro m encode writeAll frame h
    unfold wsConnSendModel
    dsimp only
    rw [h]

def wsConnCloseModel (maskRes : Except Str (List Nat))
    (encodeClose : List Nat → Except Str (List Nat))
    (writeAll : List Nat → Except Str Unit)
    (closeRes : Except Str Unit) : Except Str Unit × Bool × Bool :=
  match maskRes with
  | Except.error e => (Except.error e, false, false)
  | Except.ok m =>
      match encodeClose m with
      | Except.error e => (Except.error e, false, false)
      | Except.ok frame =>
          let sent := writeAll frame
          let res :=
            match sent with
            | Except.error e => Except.error e
            | Except.ok () =>
                match closeRes with
                | Except.error e => Except.error e
                | Except.ok () => Except.ok ()
          (res, true, true)

theorem wsConnClose_laws :
    (∀ (e : Str) (encodeClose : List Nat → Except Str (List Nat))
        (writeAll : List Nat → Except Str Unit) (closeRes : Except Str Unit),
        wsConnCloseModel (Except.error e) encodeClose writeAll closeRes =
          (Except.error e, false, false)) ∧
    (∀ (m : List Nat) (encodeClose : List Nat → Except Str (List Nat))
        (writeAll : List Nat → Except Str Unit) (closeRes : Except Str Unit) (e : Str),
        encodeClose m = Except.error e →
        wsConnCloseModel (Except.ok m) encodeClose writeAll closeRes =
          (Except.error e, false, false)) ∧
    (∀ (m : List Nat) (encodeClose : List Nat → Except Str (List Nat))
        (writeAll : List Nat → Except Str Unit) (closeRes : Except Str Unit)
        (frame : List Nat) (e : Str),
        encodeClose m = Except.ok frame → writeAll frame = Except.error e →
        wsConnCloseModel (Except.ok m) encodeClose writeAll closeRes =
          (Except.error e, true, true)) ∧
    (∀ (m : List Nat) (encodeClose : List Nat → Except Str (List Nat))
        (writeAll : List Nat → Except Str Unit) (closeRes : Except Str Unit)
        (frame : List Nat),
        encodeClose m = Except.ok frame → writeAll frame = Except.ok () →
        wsConnCloseModel (Except.ok m) encodeClose writeAll closeRes =
          (closeRes, true, true)) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro e encodeClose writeAll closeRes; rfl
  · intro m encodeClose writeAll closeRes e h
    unfold wsConnCloseModel
    dsimp only
    rw [h]
  · intro m encodeClose writeAll closeRes frame e henc hwrite
    unfold wsConnCloseModel
    dsimp only
    rw [henc]
    dsimp only
    rw [hwrite]
  · intro m encodeClose writeAll closeRes frame henc hwrite
    unfold wsConnCloseModel
    dsimp only
    rw [henc]
    dsimp only
    rw [hwrite]
    dsimp only
    cases closeRes with
    | error e => rfl
    | ok u => rfl


structure WsMsgState where
  assembling : Bool
  messageOpcode : Nat
  messageData : Str

inductive WsFrameOutcome where
  | text (s : Str)
  | binary (data : Str)
  | close (code : Nat) (reason : Str)
  | ping
  | pong
  | more (st : WsMsgState)
  | err (msg : Str)

def wsMsgNewData : Str := lit "websocket: new data frame inside fragmented message"
def wsMsgTooLarge : Str := lit "websocket: message exceeds max_bytes"
def wsMsgUnexpectedCont : Str := lit "websocket: unexpected continuation frame"
def wsMsgUnknownOpcode : Str := lit "websocket: unknown opcode"

def wsCloseInfo (decodeText : Str → Except Str Str) (payload : Str) : Nat × Str :=
  if payload.length ≥ 2 then
    match payload with
    | b0 :: b1 :: rest =>
        let code := (b0 % 256) * 256 + (b1 % 256)
        let reason :=
          if rest = [] then []
          else
            match decodeText rest with
            | Except.ok t => t
            | Except.error _ => []
        (code, reason)
    | _ => (1005, [])
  else (1005, [])

def wsDataStep (decodeText : Str → Except Str Str) (st : WsMsgState)
    (opcode : Nat) (fin : Bool) (payload : Str) (maxBytes : Nat) :
    WsFrameOutcome × WsMsgState :=
  if st.assembling then (WsFrameOutcome.err wsMsgNewData, st)
  else if fin then
    if payload.length > maxBytes then (WsFrameOutcome.err wsMsgTooLarge, st)
    else if opcode = 1 then
      match decodeText payload with
      | Except.ok s => (WsFrameOutcome.text s, st)
      | Except.error e => (WsFrameOutcome.err e, st)
    else (WsFrameOutcome.binary payload, st)
  else
    let st' := { st with assembling := true, messageOpcode := opcode, messageData := payload }
    (WsFrameOutcome.more st', st')

def wsContStep (decodeText : Str → Except Str Str) (st : WsMsgState)
    (fin : Bool) (payload : Str) (maxBytes : Nat) : WsFrameOutcome × WsMsgState :=
  if ¬ st.assembling then (WsFrameOutcome.err wsMsgUnexpectedCont, st)
  else
    let data := st.messageData ++ payload
    if data.length > maxBytes then (WsFrameOutcome.err wsMsgTooLarge, st)
    else if fin then
      let st' := { st with assembling := false, messageData := data }
      if st.messageOpcode = 1 then
        match decodeText data with
        | Except.ok s => (WsFrameOutcome.text s, st')
        | Except.error e => (WsFrameOutcome.err e, st')
      else (WsFrameOutcome.binary data, st')
    else
      let st' := { st with messageData := data }
      (WsFrameOutcome.more st', st')

def wsFrameStep (decodeText : Str → Except Str Str) (st : WsMsgState)
    (opcode : Nat) (fin : Bool) (payload : Str) (maxBytes : Nat) :
    WsFrameOutcome × WsMsgState :=
  if opcode = 9 then (WsFrameOutcome.ping, st)
  else if opcode = 10 then (WsFrameOutcome.pong, st)
  else if opcode = 8 then
    let info := wsCloseInfo decodeText payload
    (WsFrameOutcome.close info.1 info.2, st)
  else if opcode = 1 ∨ opcode = 2 then
    wsDataStep decodeText st opcode fin payload maxBytes
  else if opcode = 0 then
    wsContStep decodeText st fin payload maxBytes
  else (WsFrameOutcome.err wsMsgUnknownOpcode, st)

theorem wsFrameStep_message_laws (decodeText : Str → Except Str Str) :
    (∀ (st : WsMsgState) (payload sOut : Str) (maxBytes : Nat),
        st.assembling = false → payload.length ≤ maxBytes →
        decodeText payload = Except.ok sOut →
        wsDataStep decodeText st 1 true payload maxBytes =
          (WsFrameOutcome.text sOut, st)) ∧
    (∀ (st : WsMsgState) (payload : Str) (maxBytes : Nat),
        st.assembling = false → payload.length ≤ maxBytes →
        wsDataStep decodeText st 2 true payload maxBytes =
          (WsFrameOutcome.binary payload, st)) ∧
    (∀ (st : WsMsgState) (opcode : Nat) (payload : Str) (maxBytes : Nat),
        st.assembling = false → payload.length > maxBytes →
        wsDataStep decodeText st opcode true payload maxBytes =
          (WsFrameOutcome.err wsMsgTooLarge, st)) ∧
    (∀ (st : WsMsgState) (opcode : Nat) (fin : Bool) (payload : Str) (maxBytes : Nat),
        st.assembling = true →
        wsDataStep decodeText st opcode fin payload maxBytes =
          (WsFrameOutcome.err wsMsgNewData, st)) ∧
    (∀ (st : WsMsgState) (payload : Str) (maxBytes : Nat),
        wsFrameStep decodeText st 9 true payload maxBytes = (WsFrameOutcome.ping, st) ∧
        wsFrameStep decodeText st 10 true payload maxBytes = (WsFrameOutcome.pong, st)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro st payload sOut maxBytes hasm hlen hdec
    have hnlen : ¬ payload.length > maxBytes := by omega
    have hnasm : ¬ st.assembling = true := by simp [hasm]
    unfold wsDataStep
    rw [ite_eq_right hnasm]
    dsimp only
    rw [ite_eq_left rfl, ite_eq_right hnlen]
    rw [ite_eq_left (show (1 : Nat) = 1 from rfl), hdec]
  · intro st payload maxBytes hasm hlen
    have hnlen : ¬ payload.length > maxBytes := by omega
    have hnasm : ¬ st.assembling = true := by simp [hasm]
    unfold wsDataStep
    rw [ite_eq_right hnasm]
    dsimp only
    rw [ite_eq_left rfl, ite_eq_right hnlen]
    rw [ite_eq_right (show ¬ (2 : Nat) = 1 by decide)]
  · intro st opcode payload maxBytes hasm hbig
    have hnasm : ¬ st.assembling = true := by simp [hasm]
    unfold wsDataStep
    rw [ite_eq_right hnasm]
    dsimp only
    rw [ite_eq_left rfl, ite_eq_left hbig]
  · intro st opcode fin payload maxBytes hasm
    unfold wsDataStep
    rw [ite_eq_left hasm]
  · intro st payload maxBytes
    constructor
    · unfold wsFrameStep
      rw [ite_eq_left (show (9 : Nat) = 9 from rfl)]
    · unfold wsFrameStep
      rw [ite_eq_right (show ¬ (10 : Nat) = 9 by decide)]
      rw [ite_eq_left (show (10 : Nat) = 10 from rfl)]

theorem wsFrameStep_sequence_laws (decodeText : Str → Except Str Str) :
    (∀ (st : WsMsgState) (fin : Bool) (payload : Str) (maxBytes : Nat),
        st.assembling = false →
        wsContStep decodeText st fin payload maxBytes =
          (WsFrameOutcome.err wsMsgUnexpectedCont, st)) ∧
    (∀ (st : WsMsgState) (fin : Bool) (payload : Str) (maxBytes : Nat),
        st.assembling = true → (st.messageData ++ payload).length > maxBytes →
        wsContStep decodeText st fin payload maxBytes =
          (WsFrameOutcome.err wsMsgTooLarge, st)) ∧
    (∀ (st : WsMsgState) (payload : Str) (maxBytes : Nat),
        st.assembling = false →
        wsDataStep decodeText st 2 false payload maxBytes =
          (WsFrameOutcome.more { st with assembling := true, messageOpcode := 2, messageData := payload },
           { st with assembling := true, messageOpcode := 2, messageData := payload })) ∧
    (∀ (st : WsMsgState) (payload : Str) (maxBytes : Nat),
        st.assembling = true → st.messageOpcode = 2 →
        (st.messageData ++ payload).length ≤ maxBytes →
        wsContStep decodeText st true payload maxBytes =
          (WsFrameOutcome.binary (st.messageData ++ payload),
           { st with assembling := false, messageData := st.messageData ++ payload })) ∧
    (∀ (payload : Str), payload.length < 2 →
        wsCloseInfo decodeText payload = (1005, [])) ∧
    (∀ (b0 b1 : Nat) (rest : Str),
        wsCloseInfo decodeText (b0 :: b1 :: rest) =
          ((b0 % 256) * 256 + (b1 % 256),
           if rest = [] then []
           else match decodeText rest with
                | Except.ok t => t
                | Except.error _ => [])) ∧
    (∀ (st : WsMsgState) (payload : Str) (maxBytes : Nat),
        wsFrameStep decodeText st 8 true payload maxBytes =
          (let info := wsCloseInfo decodeText payload
           (WsFrameOutcome.close info.1 info.2, st))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro st fin payload maxBytes hasm
    unfold wsContStep
    rw [ite_eq_left (show ¬ st.assembling = true by simp [hasm])]
  · intro st fin payload maxBytes hasm hbig
    unfold wsContStep
    rw [ite_eq_right (show ¬ ¬ st.assembling = true by simp [hasm])]
    dsimp only
    rw [ite_eq_left hbig]
  · intro st payload maxBytes hasm
    unfold wsDataStep
    rw [ite_eq_right (show ¬ st.assembling = true by simp [hasm])]
    dsimp only
    rw [ite_eq_right (show ¬ false = true by decide)]
  · intro st payload maxBytes hasm hmop hlen
    have hnlen : ¬ (st.messageData ++ payload).length > maxBytes := by omega
    unfold wsContStep
    rw [ite_eq_right (show ¬ ¬ st.assembling = true by simp [hasm])]
    dsimp only
    rw [ite_eq_right hnlen]
    rw [ite_eq_left rfl]
    rw [ite_eq_right (show ¬ st.messageOpcode = 1 by omega)]
  · intro payload hlen
    unfold wsCloseInfo
    have hn : ¬ payload.length ≥ 2 := by omega
    rw [ite_eq_right hn]
  · intro b0 b1 rest
    unfold wsCloseInfo
    have hge : (b0 :: b1 :: rest).length ≥ 2 := by simp
    rw [ite_eq_left hge]
  · intro st payload maxBytes
    unfold wsFrameStep
    rw [ite_eq_right (show ¬ (8 : Nat) = 9 by decide)]
    rw [ite_eq_right (show ¬ (8 : Nat) = 10 by decide)]
    rw [ite_eq_left (show (8 : Nat) = 8 from rfl)]

end WebsocketMoreC

end XDesign.Stdlib.HTTPMoreC

