/-
  XDesign.Stdlib.NetHTTPMoreB
  ---------------------------
  Additional machine-checked models for pure algorithmic contracts in X's
  HTTP/extension and platform/net standard library modules that were only
  partially covered by `StdlibNet2`, `StdlibNet2b`, `StdlibHTTP2`,
  `StdlibHTTPSmallMore`, `StdlibHTTPPlatformMore`, `StdlibExtMop`,
  `StdlibTimeNetTextMore` and `StdlibPlatformNetSync`:

  * `stdlib/ext/http/textproto.x`   (continued-line fold, multi-line response fold)
  * `stdlib/ext/http/rpc.x`         (server registry/find/dispatch, HTTP routing,
                                     call-result slot selection)
  * `stdlib/ext/http/mail.x`        (domain-literal lexical scanner)
  * `stdlib/ext/http/multipart.x`   (part read/read-from state, content-type quote,
                                     disposition builders)
  * `stdlib/ext/http/smtp.x`        (multi-line reply reader, MAIL/RCPT command text)
  * `stdlib/ext/http/websocket.x`   (upgrade request/response text, close payload,
                                     server-handshake check order)
  * `stdlib/ext/http/fcgi.x`        (record framing, size coding, name-value pair
                                     framing, chunk sizes, request state, CGI output)
  * `stdlib/platform/net/netunix.x` (conn guard precedence, write-msg, addr fallback)
  * `stdlib/platform/net/netext.x`  (interface line record projection, lookup map)
  * `stdlib/platform/net/network.x` (write-all progress, shutdown direction, resolve rows)
  * `stdlib/platform/net/netsock.x` (sockaddr parsing, limit clamp, Unix path scan)
  * `stdlib/platform/net/netraw.x`  (socket family choice, listen plan)

  Conventions
  * Text/bytes are `List Nat` of character/byte codes (ASCII; only values < 256
    are in the byte domain).  `Except Str α` models `Result<T, Error>` with
    diagnostic text; runtime/system/FFI boundaries are abstract parameters.
  * Loops are expressed as structural recursion mirroring source control flow.
  * All proofs are complete in Lean core: no Mathlib, no incomplete proofs, no
    extra assumptions, no host-side evaluation.  Gaps and source line
    references are documented in `formal/ProofLedgerNetHTTPMoreB.md`.
-/
import Init

namespace XDesign.Stdlib.NetHTTPMoreB

abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

/-- Prefix check mirroring `strings.starts_with`. -/
def strPrefix : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => decide (a = b) && strPrefix as bs

/-- Last element, matching X `slot[slot.length() - 1]` when non-empty. -/
def lastMaybe {α : Type} : List α → Option α
  | [] => none
  | x :: [] => some x
  | _ :: xs => lastMaybe xs

inductive Fam where
  | v4
  | v6
  deriving DecidableEq, Repr

def famCode : Fam → Nat
  | .v4 => 4
  | .v6 => 6

def natDigitsAux : Nat → Nat → Str
  | 0, n => [48 + n % 10]
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else natDigitsAux fuel (n / 10) ++ [48 + n % 10]

def natStr (n : Nat) : Str := natDigitsAux (n + 1) n

-- ===========================================================================
-- 1. stdlib/ext/http/textproto.x
-- ===========================================================================

namespace TextprotoMore

def chSpace : Nat := 32
def chTab : Nat := 9
def chLF : Nat := 10
def chCR : Nat := 13

def isTpSpace (c : Nat) : Bool := c == 32 || c == 9 || c == 10 || c == 13

def trimL : Str → Str
  | [] => []
  | c :: cs => if isTpSpace c then trimL cs else c :: cs

def trimR (s : Str) : Str := (trimL s.reverse).reverse

def trimTp (s : Str) : Str := trimR (trimL s)

/-- Fold continuation lines: the first physical line is trimmed, and every
    continuation contributes one SP plus its trimmed content (source
    `textproto_read_continued_line_bytes`, lines 316-374). -/
def joinCont : Str → List Str → Str
  | acc, [] => acc
  | acc, c :: cs => joinCont (acc ++ [32] ++ trimTp c) cs

def continuedLine (first : Str) (rest : List Str) : Str := joinCont (trimTp first) rest

theorem tp_continuedLine_spec :
    (∀ first : Str, continuedLine first [] = trimTp first) ∧
    (∀ (first c : Str) (cs : List Str),
      continuedLine first (c :: cs) =
        joinCont (trimTp first ++ [32] ++ trimTp c) cs) ∧
    (∀ (acc : Str) (xs ys : List Str),
      joinCont acc (xs ++ ys) = joinCont (joinCont acc xs) ys) ∧
    continuedLine (lit " a ") [lit " b ", lit "c"] = lit "a b c" := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro first
    rfl
  · intro first c cs
    rfl
  · intro acc xs
    induction xs generalizing acc with
    | nil =>
        intro ys
        rfl
    | cons x xs ih =>
        intro ys
        simp [joinCont, ih, List.append_assoc]
  · decide

/-- One remaining line of a multi-line response, after `parse_code_line`:
    either a parsed status line (with its raw text, code, continuation flag and
    message) or a line that failed to parse (appended raw). -/
inductive TpLineOutcome where
  | parsed (raw : Str) (code : Nat) (cont : Bool) (msg : Str)
  | rawOnly (raw : Str)

def tpEofMsg : Str := lit "unexpected EOF in response"
def tpLimitMsg : Str := lit "textproto: response line limit"

/-- Continuation fold of `textproto_read_response` (lines 800-861) after the
    first code line has been parsed and its code matched `expect_code`.
    `continued` starts true; matching lines append their message and follow
    their own continuation flag; mismatched or unparsed lines append their raw
    text and keep reading. -/
def tpResponseFold (firstCode : Nat) : Nat → Str → List TpLineOutcome → Except Str Str
  | _, _, [] => Except.error tpEofMsg
  | 0, _, _ :: _ => Except.error tpLimitMsg
  | fuel + 1, acc, line :: rest =>
      match line with
      | .parsed raw code cont msg =>
          if code = firstCode then
            let acc' := acc ++ [10] ++ msg
            if cont then tpResponseFold firstCode fuel acc' rest
            else Except.ok acc'
          else tpResponseFold firstCode fuel (acc ++ [10] ++ raw) rest
      | .rawOnly raw => tpResponseFold firstCode fuel (acc ++ [10] ++ raw) rest

def tpResponseMessage (firstCode : Nat) (firstMsg : Str) (firstCont : Bool)
    (rest : List TpLineOutcome) : Except Str Str :=
  if firstCont then tpResponseFold firstCode (rest.length + 1) firstMsg rest
  else Except.ok firstMsg

theorem tp_responseMessage_terminal :
    (∀ (firstCode : Nat) (firstMsg : Str) (rest : List TpLineOutcome),
      tpResponseMessage firstCode firstMsg false rest = Except.ok firstMsg) ∧
    (∀ (firstCode : Nat) (firstMsg raw msg : Str),
      tpResponseMessage firstCode firstMsg true
        [TpLineOutcome.parsed raw firstCode false msg] =
      Except.ok (firstMsg ++ [10] ++ msg)) := by
  constructor
  · intro firstCode firstMsg rest
    simp [tpResponseMessage]
  · intro firstCode firstMsg raw msg
    simp [tpResponseMessage, tpResponseFold]

theorem tp_responseMessage_mismatch (firstCode : Nat) (firstMsg raw raw2 msg1 msg2 : Str)
    (c : Nat) (hne : c ≠ firstCode) :
    tpResponseMessage firstCode firstMsg true
      [TpLineOutcome.parsed raw c false msg1,
        TpLineOutcome.parsed raw2 firstCode false msg2] =
      Except.ok ((firstMsg ++ [10] ++ raw) ++ [10] ++ msg2) := by
  simp [tpResponseMessage, tpResponseFold, hne]

theorem tp_responseMessage_eof (firstCode : Nat) (firstMsg raw msg : Str) :
    tpResponseMessage firstCode firstMsg true [] = Except.error tpEofMsg ∧
    tpResponseMessage firstCode firstMsg true
      [TpLineOutcome.parsed raw firstCode true msg] = Except.error tpEofMsg := by
  constructor
  · simp [tpResponseMessage, tpResponseFold, tpEofMsg]
  · simp [tpResponseMessage, tpResponseFold, tpEofMsg]

end TextprotoMore

-- ===========================================================================
-- 2. stdlib/ext/http/rpc.x
-- ===========================================================================

namespace RpcMore

structure RpcMethod where
  name : Str
  handler : Nat
  deriving DecidableEq, Repr

def rpcFind : List RpcMethod → Str → Option Nat
  | [], _ => none
  | m :: ms, name => if m.name = name then some m.handler else rpcFind ms name

/-- First-match replacement or append (`rpc_server_register_name`, lines 386-396). -/
def rpcRegister (name : Str) (handler : Nat) : List RpcMethod → List RpcMethod
  | [] => [{ name := name, handler := handler }]
  | m :: ms =>
      if m.name = name then { name := name, handler := handler } :: ms
      else m :: rpcRegister name handler ms

theorem rpc_find_register_same (methods : List RpcMethod) (name : Str) (handler : Nat) :
    rpcFind (rpcRegister name handler methods) name = some handler := by
  induction methods with
  | nil => simp [rpcRegister, rpcFind]
  | cons m ms ih =>
      by_cases h : m.name = name
      · simp [rpcRegister, rpcFind, h]
      · simp [rpcRegister, rpcFind, h, ih]

theorem rpc_register_length_and_other (methods : List RpcMethod) (name : Str)
    (handler : Nat) :
    (rpcRegister name handler methods).length ≤ methods.length + 1 ∧
    (∀ other : Str, other ≠ name →
      rpcFind (rpcRegister name handler methods) other = rpcFind methods other) := by
  induction methods with
  | nil =>
      constructor
      · simp [rpcRegister]
      · intro other hother
        have hne : name ≠ other := by
          intro hh
          exact hother hh.symm
        simp [rpcRegister, rpcFind, hne]
  | cons m ms ih =>
      obtain ⟨ihlen, ihfind⟩ := ih
      by_cases h : m.name = name
      · constructor
        · simp [rpcRegister, h]
        · intro other hother
          have hmo : m.name ≠ other := by
            intro hh
            exact hother (hh.symm.trans h)
          have hno : name ≠ other := by
            intro hh
            exact hother hh.symm
          simp [rpcRegister, rpcFind, h, hno]
      · constructor
        · have hlen := ihlen
          simp [rpcRegister, h]
          omega
        · intro other hother
          by_cases hmo : m.name = other
          · simp [rpcRegister, rpcFind, hmo, hother]
          · simp [rpcRegister, rpcFind, h, hmo, ihfind other hother]

def rpcDispatch (methods : List RpcMethod) (name : Str)
    (handler : Nat → Except Str Nat) : Except Str Nat :=
  match rpcFind methods name with
  | some h => handler h
  | none => Except.error (lit "rpc: can't find service " ++ name)

theorem rpc_dispatch_laws (methods : List RpcMethod) (name : Str)
    (handler : Nat → Except Str Nat) :
    (∀ h : Nat, rpcFind methods name = some h →
      rpcDispatch methods name handler = handler h) ∧
    (rpcFind methods name = none →
      rpcDispatch methods name handler =
        Except.error (lit "rpc: can't find service " ++ name)) := by
  constructor
  · intro h hfind
    unfold rpcDispatch
    rw [hfind]
  · intro hnone
    unfold rpcDispatch
    rw [hnone]

/-- Pure routing of `rpc_http_handler_serve_http` (lines 513-531). -/
def rpcRoute (handlerPath debugPath method path debugBody serveBody : Str) : Nat × Str :=
  if path = debugPath then (200, debugBody)
  else if path ≠ handlerPath then (404, lit "404 page not found\n")
  else if method ≠ lit "POST" then (405, lit "rpc: method not allowed\n")
  else (200, serveBody)

theorem rpc_route_laws (handlerPath debugPath method path debugBody serveBody : Str) :
    (path = debugPath →
      rpcRoute handlerPath debugPath method path debugBody serveBody = (200, debugBody)) ∧
    (path ≠ debugPath → path ≠ handlerPath →
      rpcRoute handlerPath debugPath method path debugBody serveBody =
        (404, lit "404 page not found\n")) ∧
    (path ≠ debugPath → path = handlerPath → method ≠ lit "POST" →
      rpcRoute handlerPath debugPath method path debugBody serveBody =
        (405, lit "rpc: method not allowed\n")) ∧
    (path ≠ debugPath → path = handlerPath → method = lit "POST" →
      rpcRoute handlerPath debugPath method path debugBody serveBody =
        (200, serveBody)) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hd
    simp [rpcRoute, hd]
  · intro hd hp
    simp [rpcRoute, hd, hp]
  · intro hd hp hm
    have hne : handlerPath ≠ debugPath := by
      intro hh
      exact hd (hp.trans hh)
    simp [rpcRoute, hp, hne, hm]
  · intro hd hp hm
    have hne : handlerPath ≠ debugPath := by
      intro hh
      exact hd (hp.trans hh)
    simp [rpcRoute, hp, hne, hm]

/-- `rpc_call_result` (lines 710-723): done check, last error slot, last reply
    slot, falling back to JSON null. -/
def rpcCallResultModel (done : List Nat) (errs : List Str) (reply : List Nat)
    (nullVal : Nat) : Except Str Nat :=
  if done.isEmpty then Except.error (lit "rpc: call is still in progress")
  else
    match lastMaybe errs with
    | some e =>
        if e = [] then
          match lastMaybe reply with
          | some r => Except.ok r
          | none => Except.ok nullVal
        else Except.error e
    | none =>
        match lastMaybe reply with
        | some r => Except.ok r
        | none => Except.ok nullVal

theorem rpc_callResult_laws (nullVal : Nat) :
    (rpcCallResultModel [] [] [] nullVal =
      Except.error (lit "rpc: call is still in progress")) ∧
    (∀ (d : Nat) (e : Str) (r : Nat), e ≠ [] →
      rpcCallResultModel [d] [e] [r] nullVal = Except.error e) ∧
    (∀ (d r : Nat), rpcCallResultModel [d] [[]] [r] nullVal = Except.ok r) ∧
    (∀ (d r : Nat), rpcCallResultModel [d] [] [r] nullVal = Except.ok r) ∧
    (∀ (d : Nat), rpcCallResultModel [d] [] [] nullVal = Except.ok nullVal) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · simp [rpcCallResultModel]
  · intro d e r he
    simp [rpcCallResultModel, lastMaybe, he]
  · intro d r
    simp [rpcCallResultModel, lastMaybe]
  · intro d r
    simp [rpcCallResultModel, lastMaybe]
  · intro d
    simp [rpcCallResultModel, lastMaybe]

end RpcMore

-- ===========================================================================
-- 3. stdlib/ext/http/mail.x
-- ===========================================================================

namespace MailMore

def chLBracket : Nat := 91
def chRBracket : Nat := 93
def chBackslash : Nat := 92

def mailBadCharMsg : Str := lit "mail: bad character in domain-literal"
def mailUnclosedMsg : Str := lit "mail: unclosed domain-literal"
def mailInvalidPrefix : Str := lit "mail: invalid IP address in domain-literal: "

/-- Lexical scan of a domain-literal body starting after `[`.  Characters
    `[`, `\`, and non-printable bytes fail; `]` closes; EOF without `]` is
    unclosed.  Mirrors the loop in `mail_scan_domain_literal` (lines 135-177)
    up to the outer IP-validity predicate. -/
inductive DLitScan where
  | closed (content : Str) (next : Nat)
  | badChar
  | unclosed
  deriving DecidableEq, Repr

def dLitScan : Str → Nat → Str → DLitScan
  | [], _, _ => .unclosed
  | c :: cs, i, acc =>
      if c = 93 then .closed acc (i + 1)
      else if c = 91 ∨ c = 92 then .badChar
      else if c < 33 ∨ 126 < c then .badChar
      else dLitScan cs (i + 1) (acc ++ [c])

theorem mail_dLitScan_closed (xs tail acc : Str) (i : Nat)
    (h : ∀ c ∈ xs, c ≠ 93 ∧ c ≠ 91 ∧ c ≠ 92 ∧ 33 ≤ c ∧ c ≤ 126) :
    dLitScan (xs ++ (93 :: tail)) i acc =
      DLitScan.closed (acc ++ xs) (i + xs.length + 1) := by
  induction xs generalizing i acc with
  | nil =>
      simp [dLitScan]
  | cons c cs ih =>
      have hc := h c (by simp)
      obtain ⟨h93, h91, h92, hlo, hhi⟩ := hc
      have hnc : ¬ (c = 91 ∨ c = 92) := by
        intro hh
        rcases hh with h1 | h2
        · exact h91 h1
        · exact h92 h2
      have hnr : ¬ (c < 33 ∨ 126 < c) := by
        intro hh
        rcases hh with h1 | h2
        · omega
        · omega
      have htail : ∀ x ∈ cs, x ≠ 93 ∧ x ≠ 91 ∧ x ≠ 92 ∧ 33 ≤ x ∧ x ≤ 126 := by
        intro x hx
        exact h x (by simp [hx])
      have hstep : dLitScan (c :: (cs ++ (93 :: tail))) i acc =
          dLitScan (cs ++ (93 :: tail)) (i + 1) (acc ++ [c]) := by
        simp [dLitScan, h93, hnc, hnr]
      rw [show (c :: cs) ++ (93 :: tail) = c :: (cs ++ (93 :: tail)) from rfl, hstep]
      rw [ih (acc ++ [c]) (i + 1) htail]
      have hcontent : (acc ++ [c]) ++ cs = acc ++ (c :: cs) := by
        simp [List.append_assoc]
      have hnext : i + 1 + cs.length + 1 = i + (c :: cs).length + 1 := by
        simp [List.length_cons]
        omega
      rw [hcontent, hnext]

theorem mail_dLitScan_unclosed (s : Str) (i : Nat) (acc : Str)
    (h : ∀ c ∈ s, c ≠ 93 ∧ c ≠ 91 ∧ c ≠ 92 ∧ 33 ≤ c ∧ c ≤ 126) :
    dLitScan s i acc = DLitScan.unclosed := by
  induction s generalizing i acc with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      obtain ⟨h93, h91, h92, hlo, hhi⟩ := hc
      have hnc : ¬ (c = 91 ∨ c = 92) := by
        intro hh
        rcases hh with h1 | h2
        · exact h91 h1
        · exact h92 h2
      have hnr : ¬ (c < 33 ∨ 126 < c) := by
        intro hh
        rcases hh with h1 | h2
        · omega
        · omega
      have htail : ∀ x ∈ cs, x ≠ 93 ∧ x ≠ 91 ∧ x ≠ 92 ∧ 33 ≤ x ∧ x ≤ 126 := by
        intro x hx
        exact h x (by simp [hx])
      simp [dLitScan, h93, hnc, hnr, ih (i + 1) (acc ++ [c]) htail]

theorem mail_dLitScan_bad :
    (∀ (rest : Str) (i : Nat) (acc : Str),
      dLitScan (91 :: rest) i acc = DLitScan.badChar) ∧
    (∀ (rest : Str) (i : Nat) (acc : Str),
      dLitScan (92 :: rest) i acc = DLitScan.badChar) ∧
    (∀ (c : Nat) (rest : Str) (i : Nat) (acc : Str), c < 33 →
      dLitScan (c :: rest) i acc = DLitScan.badChar) ∧
    (∀ (c : Nat) (rest : Str) (i : Nat) (acc : Str), 126 < c →
      dLitScan (c :: rest) i acc = DLitScan.badChar) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro rest i acc
    simp [dLitScan]
  · intro rest i acc
    simp [dLitScan]
  · intro c rest i acc hc
    have h93 : c ≠ 93 := by omega
    have hnc : ¬ (c = 91 ∨ c = 92) := by omega
    have hlow : c < 33 ∨ 126 < c := Or.inl hc
    simp [dLitScan, h93, hnc, hlow]
  · intro c rest i acc hc
    have h93 : c ≠ 93 := by omega
    have hnc : ¬ (c = 91 ∨ c = 92) := by omega
    have hhigh : c < 33 ∨ 126 < c := Or.inr hc
    simp [dLitScan, h93, hnc, hhigh]

def domainLiteralValid (isV4 isV6 : Str → Bool) (content : Str) : Bool :=
  if strPrefix (lit "IPv6:") content then isV6 (content.drop 5)
  else if content ≠ [] then isV4 content
  else false

def scanDomainLiteral (valid : Str → Bool) (text : Str) (start : Nat) :
    Except Str (Str × Nat) :=
  match dLitScan (text.drop (start + 1)) (start + 1) [] with
  | .badChar => Except.error mailBadCharMsg
  | .unclosed => Except.error mailUnclosedMsg
  | .closed content next =>
      if valid content then Except.ok (91 :: (content ++ [93]), next)
      else Except.error (mailInvalidPrefix ++ content)

theorem mail_scanDomainLiteral_laws :
    (∀ (valid : Str → Bool) (text : Str) (start : Nat) (xs tail : Str),
      (∀ c ∈ xs, c ≠ 93 ∧ c ≠ 91 ∧ c ≠ 92 ∧ 33 ≤ c ∧ c ≤ 126) →
      text.drop (start + 1) = xs ++ (93 :: tail) →
      valid xs = true →
      scanDomainLiteral valid text start =
        Except.ok (91 :: (xs ++ [93]), start + xs.length + 2)) ∧
    (∀ (valid : Str → Bool) (text : Str) (start : Nat) (xs tail : Str),
      (∀ c ∈ xs, c ≠ 93 ∧ c ≠ 91 ∧ c ≠ 92 ∧ 33 ≤ c ∧ c ≤ 126) →
      text.drop (start + 1) = xs ++ (93 :: tail) →
      valid xs = false →
      scanDomainLiteral valid text start =
        Except.error (mailInvalidPrefix ++ xs)) ∧
    (∀ (valid : Str → Bool) (text : Str) (start : Nat) (s : Str),
      (∀ c ∈ s, c ≠ 93 ∧ c ≠ 91 ∧ c ≠ 92 ∧ 33 ≤ c ∧ c ≤ 126) →
      text.drop (start + 1) = s →
      scanDomainLiteral valid text start = Except.error mailUnclosedMsg) ∧
    (∀ (valid : Str → Bool) (text : Str) (start : Nat) (c : Nat) (rest : Str),
      text.drop (start + 1) = c :: rest →
      (c = 91 ∨ c = 92) →
      scanDomainLiteral valid text start = Except.error mailBadCharMsg) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro valid text start xs tail hchars hdrop hvalid
    unfold scanDomainLiteral
    rw [hdrop, mail_dLitScan_closed xs tail [] (start + 1) hchars]
    have hnext : start + 1 + xs.length + 1 = start + xs.length + 2 := by omega
    simp [hvalid, hnext]
  · intro valid text start xs tail hchars hdrop hinvalid
    unfold scanDomainLiteral
    rw [hdrop, mail_dLitScan_closed xs tail [] (start + 1) hchars]
    simp [hinvalid]
  · intro valid text start s hchars hdrop
    unfold scanDomainLiteral
    rw [hdrop, mail_dLitScan_unclosed s (start + 1) [] hchars]
  · intro valid text start c rest hdrop hc
    unfold scanDomainLiteral
    rw [hdrop]
    rcases hc with hc | hc
    · subst hc
      simp [dLitScan]
    · subst hc
      simp [dLitScan]

end MailMore

-- ===========================================================================
-- 4. stdlib/ext/http/multipart.x
-- ===========================================================================

namespace MultipartMore

structure MpPartState where
  body : Str
  offset : Nat
  closed : Bool
  deriving DecidableEq, Repr

def mpEndOffset (p : MpPartState) (maxBytes : Int) : Nat :=
  let len := p.body.length
  if 0 ≤ maxBytes ∧ p.offset + maxBytes.toNat < len then
    p.offset + maxBytes.toNat
  else len

def mpChunk (p : MpPartState) (maxBytes : Int) : Str :=
  if p.offset ≥ p.body.length then []
  else (p.body.drop p.offset).take (mpEndOffset p maxBytes - p.offset)

def mpPartRead (p : MpPartState) (maxBytes : Int) : Except Str Str :=
  if p.closed then Except.error (lit "multipart: part is closed")
  else Except.ok (mpChunk p maxBytes)

def mpPartReadFrom (p : MpPartState) (maxBytes : Int) : Except Str (Str × MpPartState) :=
  if p.closed then Except.error (lit "multipart: part is closed")
  else if p.offset ≥ p.body.length then Except.ok ([], p)
  else
    let e := mpEndOffset p maxBytes
    Except.ok ((p.body.drop p.offset).take (e - p.offset), { p with offset := e })

theorem mpPart_read_guards (p : MpPartState) (maxBytes : Int) :
    (p.closed = true →
      mpPartRead p maxBytes = Except.error (lit "multipart: part is closed") ∧
      mpPartReadFrom p maxBytes = Except.error (lit "multipart: part is closed")) ∧
    (p.closed = false → p.body.length ≤ p.offset →
      mpPartRead p maxBytes = Except.ok [] ∧
      mpPartReadFrom p maxBytes = Except.ok ([], p)) := by
  constructor
  · intro hc
    simp [mpPartRead, mpPartReadFrom, hc]
  · intro hc hoff
    have hge : p.offset ≥ p.body.length := hoff
    simp [mpPartRead, mpPartReadFrom, mpChunk, hc, hge]

theorem mpPart_read_chunk (p : MpPartState) (maxBytes : Int)
    (hc : p.closed = false) (ho : p.offset < p.body.length) :
    mpPartRead p maxBytes =
      Except.ok ((p.body.drop p.offset).take (mpEndOffset p maxBytes - p.offset)) ∧
    (∃ chunk : Str,
      mpPartReadFrom p maxBytes =
        Except.ok (chunk, { p with offset := mpEndOffset p maxBytes }) ∧
      chunk = (p.body.drop p.offset).take (mpEndOffset p maxBytes - p.offset)) ∧
    p.offset ≤ mpEndOffset p maxBytes ∧
    mpEndOffset p maxBytes ≤ p.body.length := by
  have hge : ¬ (p.offset ≥ p.body.length) := by omega
  have hchunk : mpChunk p maxBytes =
      (p.body.drop p.offset).take (mpEndOffset p maxBytes - p.offset) := by
    simp [mpChunk, hge]
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [mpPartRead, hc, hchunk]
  · refine ⟨(p.body.drop p.offset).take (mpEndOffset p maxBytes - p.offset), ?_, rfl⟩
    simp [mpPartReadFrom, hc, hge]
  · unfold mpEndOffset
    by_cases hcap : 0 ≤ maxBytes ∧ p.offset + maxBytes.toNat < p.body.length
    · simp [hcap]
    · simp [hcap]
      omega
  · unfold mpEndOffset
    by_cases hcap : 0 ≤ maxBytes ∧ p.offset + maxBytes.toNat < p.body.length
    · simp [hcap]
      omega
    · simp [hcap]

def mpCtypeSpecial (c : Nat) : Bool :=
  c == 40 || c == 41 || c == 60 || c == 62 || c == 64 || c == 44 ||
  c == 59 || c == 58 || c == 92 || c == 34 || c == 47 || c == 91 ||
  c == 93 || c == 63 || c == 61 || c == 32

def mpAny (p : Nat → Bool) : Str → Bool
  | [] => false
  | c :: cs => p c || mpAny p cs

def mpNeedsQuote (b : Str) : Bool := mpAny mpCtypeSpecial b

def mpContentType (b : Str) : Str :=
  if mpNeedsQuote b then
    lit "multipart/form-data; boundary=\"" ++ b ++ lit "\""
  else lit "multipart/form-data; boundary=" ++ b

theorem mp_formDataContentType_laws :
    (∀ b : Str, mpNeedsQuote b = true →
      mpContentType b = lit "multipart/form-data; boundary=\"" ++ b ++ lit "\"") ∧
    (∀ b : Str, mpNeedsQuote b = false →
      mpContentType b = lit "multipart/form-data; boundary=" ++ b) ∧
    (∀ (c : Nat) (rest : Str), mpCtypeSpecial c = true →
      mpNeedsQuote (c :: rest) = true) ∧
    (∀ (c : Nat) (rest : Str), mpCtypeSpecial c = false →
      mpNeedsQuote rest = false → mpNeedsQuote (c :: rest) = false) ∧
    (mpNeedsQuote (lit "abc") = false ∧ mpNeedsQuote (lit "a b") = true ∧
      mpContentType (lit "a b") =
        lit "multipart/form-data; boundary=\"a b\"") := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro b h
    simp [mpContentType, h]
  · intro b h
    simp [mpContentType, h]
  · intro c rest h
    simp [mpNeedsQuote, mpAny, h]
  · intro c rest hc hr
    have hr' : mpAny mpCtypeSpecial rest = false := by
      simpa [mpNeedsQuote] using hr
    simp [mpNeedsQuote, mpAny, hc, hr']
  · decide

def mpFormDataDisposition (name : Str) : Str :=
  if name = [] then lit "form-data"
  else lit "form-data; name=\"" ++ name ++ lit "\""

def mpFileDisposition (name : Str) : Str :=
  lit "form-data; name=\"file\"; filename=\"" ++ name ++ lit "\""

theorem mp_disposition_builders (name : Str) :
    mpFormDataDisposition [] = lit "form-data" ∧
    (name ≠ [] → mpFormDataDisposition name =
      lit "form-data; name=\"" ++ name ++ lit "\"") ∧
    mpFileDisposition name =
      lit "form-data; name=\"file\"; filename=\"" ++ name ++ lit "\"" := by
  refine ⟨?_, ?_, ?_⟩
  · simp [mpFormDataDisposition]
  · intro h
    simp [mpFormDataDisposition, h]
  · rfl

end MultipartMore

-- ===========================================================================
-- 5. stdlib/ext/http/smtp.x
-- ===========================================================================

namespace SmtpMore

def smtpIsDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def smtpCode3 : Str → Option Nat
  | c0 :: c1 :: c2 :: _ =>
      if smtpIsDigit c0 && smtpIsDigit c1 && smtpIsDigit c2 then
        some ((c0 - 48) * 100 + (c1 - 48) * 10 + (c2 - 48))
      else none
  | _ => none

def smtpLineBody (line : Str) : Str :=
  if line.length > 4 then line.drop 4 else []

def smtpLineContinues (line : Str) : Bool :=
  3 < line.length && line.getD 3 0 == 45

/-- Pure multi-line reply reader `smtp_read_response` (lines 152-187), after
    each line is supplied by the stream.  Continuation lines must repeat the
    first three digits; a mismatch or unexpected EOF is a protocol error. -/
def smtpResponseFold (code : Nat) : Bool → Str → List Str → Except Str (Nat × Str)
  | _, _, [] => Except.error (lit "smtp: unexpected end of response")
  | isFirst, acc, line :: rest =>
      let acc1 := if isFirst then acc else acc ++ [10]
      let acc2 := acc1 ++ smtpLineBody line
      if smtpLineContinues line then
        match rest with
        | [] => Except.error (lit "smtp: unexpected end of response")
        | next :: rest' =>
            if smtpCode3 next = some code then
              smtpResponseFold code false acc2 (next :: rest')
            else Except.error (lit "smtp: mismatched multiline response code")
      else Except.ok (code, acc2)

def smtpReadResponseLines : List Str → Except Str (Nat × Str)
  | [] => Except.error (lit "smtp: read response failed")
  | line :: rest =>
      if line.length < 3 then
        Except.error (lit "smtp: short response line")
      else
        match smtpCode3 line with
        | none => Except.error (lit "smtp: invalid response code")
        | some code => smtpResponseFold code true [] (line :: rest)

theorem smtpReadResponse_single :
    smtpReadResponseLines [lit "250 OK"] = Except.ok (250, lit "OK") ∧
    smtpReadResponseLines [lit "250"] = Except.ok (250, []) ∧
    smtpReadResponseLines [lit "250 "] = Except.ok (250, []) ∧
    smtpReadResponseLines [lit "354 go"] = Except.ok (354, lit "go") := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> rfl

theorem smtpReadResponse_multiline :
    smtpReadResponseLines [lit "250-first", lit "250 second"] =
      Except.ok (250, lit "first\nsecond") ∧
    smtpReadResponseLines [lit "250-a", lit "250-b", lit "250 c"] =
      Except.ok (250, lit "a\nb\nc") ∧
    smtpReadResponseLines [lit "250-", lit "250 "] =
      Except.ok (250, lit "\n") := by
  refine ⟨?_, ?_, ?_⟩ <;> rfl

theorem smtpReadResponse_errors :
    smtpReadResponseLines [] =
      Except.error (lit "smtp: read response failed") ∧
    smtpReadResponseLines [lit "25"] =
      Except.error (lit "smtp: short response line") ∧
    smtpReadResponseLines [lit "25x OK"] =
      Except.error (lit "smtp: invalid response code") ∧
    smtpReadResponseLines [lit "250-first"] =
      Except.error (lit "smtp: unexpected end of response") ∧
    smtpReadResponseLines [lit "250-first", lit "251 second"] =
      Except.error (lit "smtp: mismatched multiline response code") ∧
    smtpReadResponseLines [lit "250-first", lit "25x second"] =
      Except.error (lit "smtp: mismatched multiline response code") := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> rfl

/-- Command text construction in `smtp_client_mail` / `smtp_client_rcpt`
    (lines 557-587). -/
def smtpWrapSender (sender : Str) : Str :=
  if sender = [] then [60, 62]
  else if strPrefix [60] sender then sender
  else [60] ++ sender ++ [62]

def smtpMailCommand (sender : Str) : Str :=
  lit "MAIL FROM:" ++ smtpWrapSender sender

def smtpRcptCommand (to : Str) : Str :=
  lit "RCPT TO:" ++ [60] ++ to ++ [62]

theorem smtpCommands_laws (sender to : Str) :
    smtpMailCommand [] = lit "MAIL FROM:" ++ [60, 62] ∧
    (strPrefix [60] sender = true →
      smtpMailCommand sender = lit "MAIL FROM:" ++ sender) ∧
    (sender ≠ [] → strPrefix [60] sender = false →
      smtpMailCommand sender = lit "MAIL FROM:" ++ [60] ++ sender ++ [62]) ∧
    smtpRcptCommand to = lit "RCPT TO:" ++ [60] ++ to ++ [62] := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [smtpMailCommand, smtpWrapSender]
  · intro hlt
    have hne : sender ≠ [] := by
      intro hnil
      subst hnil
      simp [strPrefix] at hlt
    simp [smtpMailCommand, smtpWrapSender, hne, hlt]
  · intro hne hlt
    simp [smtpMailCommand, smtpWrapSender, hne, hlt]
  · rfl

end SmtpMore

-- ===========================================================================
-- 6. stdlib/ext/http/websocket.x
-- ===========================================================================

namespace WebsocketMore

def wsCRLF : Str := [13, 10]

def wsUpgradeTail (host key : Str) : Str :=
  lit " HTTP/1.1" ++ wsCRLF ++ lit "Host: " ++ host ++ wsCRLF ++
  lit "Upgrade: websocket" ++ wsCRLF ++ lit "Connection: Upgrade" ++ wsCRLF ++
  lit "Sec-WebSocket-Key: " ++ key ++ wsCRLF ++
  lit "Sec-WebSocket-Version: 13" ++ wsCRLF ++ wsCRLF

/-- `websocket_build_upgrade_request` (lines 93-104): empty path defaults to
    `/`. -/
def wsUpgradeRequest (host path key : Str) : Str :=
  let target := if path = [] then [47] else path
  lit "GET " ++ target ++ wsUpgradeTail host key

theorem wsUpgradeRequest_laws (host key : Str) :
    wsUpgradeRequest host [] key =
      lit "GET " ++ [47] ++ wsUpgradeTail host key ∧
    (∀ path : Str, path ≠ [] →
      wsUpgradeRequest host path key =
        lit "GET " ++ path ++ wsUpgradeTail host key) := by
  constructor
  · simp [wsUpgradeRequest]
  · intro path hpath
    simp [wsUpgradeRequest, hpath]

/-- `websocket_build_handshake_response` (lines 106-110) with the accept-key
    digest supplied as an abstract function `acceptKey`. -/
def wsHandshakeResponse (acceptKey : Str → Str) (key : Str) : Str :=
  lit "HTTP/1.1 101 Switching Protocols" ++ wsCRLF ++
  lit "Upgrade: websocket" ++ wsCRLF ++
  lit "Connection: Upgrade" ++ wsCRLF ++
  lit "Sec-WebSocket-Accept: " ++ acceptKey key ++ wsCRLF ++ wsCRLF

theorem wsHandshakeResponse_laws (acceptKey : Str → Str) (key : Str) :
    wsHandshakeResponse acceptKey key =
      lit "HTTP/1.1 101 Switching Protocols" ++ wsCRLF ++
      lit "Upgrade: websocket" ++ wsCRLF ++
      lit "Connection: Upgrade" ++ wsCRLF ++
      lit "Sec-WebSocket-Accept: " ++ acceptKey key ++ wsCRLF ++ wsCRLF ∧
    strPrefix (lit "HTTP/1.1 101 ") (wsHandshakeResponse acceptKey key) = true := by
  constructor
  · rfl
  · rfl

def wsClosePayload (code : Nat) (reason : Str) : Str :=
  [(code / 256) % 256, code % 256] ++ reason

def wsCloseFrameResult (code : Nat) (reason : Str) : Except Str Str :=
  if 125 < (wsClosePayload code reason).length then
    Except.error (lit "websocket: control frame payload too large")
  else Except.ok (wsClosePayload code reason)

theorem wsClosePayload_laws :
    (∀ (code : Nat) (reason : Str), wsClosePayload code reason =
      [(code / 256) % 256, code % 256] ++ reason) ∧
    (∀ (code : Nat) (reason : Str),
      (wsClosePayload code reason).length = 2 + reason.length) ∧
    (∀ (code : Nat) (reason : Str), 125 < 2 + reason.length →
      wsCloseFrameResult code reason =
        Except.error (lit "websocket: control frame payload too large")) ∧
    (∀ (code : Nat) (reason : Str), 2 + reason.length ≤ 125 →
      wsCloseFrameResult code reason = Except.ok (wsClosePayload code reason)) ∧
    (∀ code : Nat, code < 65536 →
      ((code / 256) % 256) * 256 + code % 256 = code) ∧
    wsClosePayload 1000 [] = [3, 232] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro code reason
    rfl
  · intro code reason
    simp [wsClosePayload]
    omega
  · intro code reason h
    have hlen : (wsClosePayload code reason).length = 2 + reason.length := by
      simp [wsClosePayload]
      omega
    simp [wsCloseFrameResult, hlen, h]
  · intro code reason h
    have hlen : (wsClosePayload code reason).length = 2 + reason.length := by
      simp [wsClosePayload]
      omega
    have hn : ¬ (125 < 2 + reason.length) := by omega
    simp [wsCloseFrameResult, hlen, hn]
  · intro code hlt
    have hdm := Nat.div_add_mod code 256
    have hq : code / 256 < 256 := by
      by_cases hbig : 256 <= code / 256
      · have hmul : 256 * 256 <= 256 * (code / 256) := Nat.mul_le_mul_left 256 hbig
        omega
      · omega
    have hmod : (code / 256) % 256 = code / 256 := Nat.mod_eq_of_lt hq
    rw [hmod]
    rw [Nat.mul_comm (code / 256) 256]
    omega
  · decide

-- ---- server-side handshake validation branch order (lines 726-772) ----

def wsErrLine : Str := lit "websocket: invalid upgrade request line"
def wsErrTarget : Str := lit "websocket: invalid upgrade request target"
def wsErrHost : Str := lit "websocket: missing Host header"
def wsErrUpgrade : Str := lit "websocket: missing Upgrade header"
def wsErrConn : Str := lit "websocket: missing Connection upgrade token"
def wsErrVerMissing : Str := lit "websocket: missing Sec-WebSocket-Version"
def wsErrVerDup : Str := lit "websocket: duplicate Sec-WebSocket-Version"
def wsErrVersion : Str := lit "websocket: unsupported Sec-WebSocket-Version"
def wsErrKeyMissing : Str := lit "websocket: missing Sec-WebSocket-Key"
def wsErrKeyDup : Str := lit "websocket: duplicate Sec-WebSocket-Key"
def wsErrKeyEmpty : Str := lit "websocket: empty Sec-WebSocket-Key"
def wsErrKeyInvalid : Str := lit "websocket: invalid Sec-WebSocket-Key"

/-- Precomputed facts of an incoming upgrade request.  `lineOK`/`targetOK`
    stand for the source request-line field split and leading `/` test;
    `hostOK`/`upgradeOK`/`connectionOK` for nonempty Host and token checks. -/
structure WsHsCheck where
  lineOK : Bool
  targetOK : Bool
  hostOK : Bool
  upgradeOK : Bool
  connectionOK : Bool
  versions : List Str
  keys : List Str
  versionTrim : Str
  keyTrim : Str
  keyValid : Bool
  deriving DecidableEq, Repr

def wsHsBase : WsHsCheck :=
  { lineOK := true, targetOK := true, hostOK := true, upgradeOK := true,
    connectionOK := true, versions := [], keys := [], versionTrim := [],
    keyTrim := [], keyValid := false }

def wsHandshakeCheck (r : WsHsCheck) : Except Str Str :=
  if !r.lineOK then Except.error wsErrLine
  else if !r.targetOK then Except.error wsErrTarget
  else if !r.hostOK then Except.error wsErrHost
  else if !r.upgradeOK then Except.error wsErrUpgrade
  else if !r.connectionOK then Except.error wsErrConn
  else match r.versions with
    | [] => Except.error wsErrVerMissing
    | [_] =>
        if r.versionTrim ≠ lit "13" then Except.error wsErrVersion
        else match r.keys with
          | [] => Except.error wsErrKeyMissing
          | [_] =>
              if r.keyTrim = [] then Except.error wsErrKeyEmpty
              else if !r.keyValid then Except.error wsErrKeyInvalid
              else Except.ok r.keyTrim
          | _ => Except.error wsErrKeyDup
    | _ => Except.error wsErrVerDup

theorem wsHandshakeCheck_early :
    (∀ r : WsHsCheck, r.lineOK = false →
      wsHandshakeCheck r = Except.error wsErrLine) ∧
    (∀ r : WsHsCheck, r.lineOK = true → r.targetOK = false →
      wsHandshakeCheck r = Except.error wsErrTarget) ∧
    (∀ r : WsHsCheck, r.lineOK = true → r.targetOK = true → r.hostOK = false →
      wsHandshakeCheck r = Except.error wsErrHost) ∧
    (∀ r : WsHsCheck, r.lineOK = true → r.targetOK = true → r.hostOK = true →
      r.upgradeOK = false → wsHandshakeCheck r = Except.error wsErrUpgrade) ∧
    (∀ r : WsHsCheck, r.lineOK = true → r.targetOK = true → r.hostOK = true →
      r.upgradeOK = true → r.connectionOK = false →
      wsHandshakeCheck r = Except.error wsErrConn) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro r h
    simp [wsHandshakeCheck, h]
  · intro r h1 h2
    simp [wsHandshakeCheck, h1, h2]
  · intro r h1 h2 h3
    simp [wsHandshakeCheck, h1, h2, h3]
  · intro r h1 h2 h3 h4
    simp [wsHandshakeCheck, h1, h2, h3, h4]
  · intro r h1 h2 h3 h4 h5
    simp [wsHandshakeCheck, h1, h2, h3, h4, h5]

def wsHsWith (versions keys : List Str) (versionTrim keyTrim : Str)
    (keyValid : Bool) : WsHsCheck :=
  { wsHsBase with versions := versions, keys := keys, versionTrim := versionTrim, keyTrim := keyTrim, keyValid := keyValid }

theorem wsHandshakeCheck_cases (k : Str) (hk : k ≠ []) :
    wsHandshakeCheck (wsHsWith [] [] [] [] false) = Except.error wsErrVerMissing ∧
    wsHandshakeCheck (wsHsWith [lit "13", lit "13"] [] (lit "13") [] false) =
      Except.error wsErrVerDup ∧
    wsHandshakeCheck (wsHsWith [lit "12"] [] (lit "12") [] false) =
      Except.error wsErrVersion ∧
    wsHandshakeCheck (wsHsWith [lit "13"] [] (lit "13") [] false) =
      Except.error wsErrKeyMissing ∧
    wsHandshakeCheck (wsHsWith [lit "13"] [lit "a", lit "b"] (lit "13") [] false) =
      Except.error wsErrKeyDup ∧
    wsHandshakeCheck (wsHsWith [lit "13"] [[]] (lit "13") [] false) =
      Except.error wsErrKeyEmpty ∧
    wsHandshakeCheck (wsHsWith [lit "13"] [lit "a"] (lit "13") (lit "a") false) =
      Except.error wsErrKeyInvalid ∧
    wsHandshakeCheck (wsHsWith [lit "13"] [k] (lit "13") k true) = Except.ok k := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · rfl
  · rfl
  · rfl
  · rfl
  · rfl
  · rfl
  · rfl
  · simp [wsHandshakeCheck, wsHsWith, wsHsBase, hk]

end WebsocketMore

-- ===========================================================================
-- 7. stdlib/ext/http/fcgi.x
-- ===========================================================================

namespace FcgiMore

structure FcgiHead where
  version : Nat
  recordType : Nat
  requestId : Nat
  contentLength : Nat
  paddingLength : Nat
  reserved : Nat
  deriving DecidableEq, Repr

/-- `fcgi_encode_header` (lines 89-100). -/
def fcgiEncodeHead (h : FcgiHead) : Str :=
  [ h.version % 256, h.recordType % 256,
    (h.requestId / 256) % 256, h.requestId % 256,
    (h.contentLength / 256) % 256, h.contentLength % 256,
    h.paddingLength % 256, h.reserved % 256 ]

/-- `fcgi_decode_header` (lines 102-120) on an 8-byte header slice. -/
def fcgiDecodeHead (data : Str) : Except Str FcgiHead :=
  match data with
  | v :: t :: r1 :: r0 :: l1 :: l0 :: p :: r :: _ =>
      Except.ok
        { version := v, recordType := t,
          requestId := r1 * 256 + r0,
          contentLength := l1 * 256 + l0,
          paddingLength := p, reserved := r }
  | _ => Except.error (lit "fcgi: short header")

theorem fcgi_head_roundtrip (h : FcgiHead)
    (hv : h.version < 256) (ht : h.recordType < 256)
    (hid : h.requestId < 65536) (hcl : h.contentLength < 65536)
    (hp : h.paddingLength < 256) (hr : h.reserved < 256) :
    fcgiDecodeHead (fcgiEncodeHead h) = Except.ok h := by
  have hmodv : h.version % 256 = h.version := Nat.mod_eq_of_lt hv
  have hmodt : h.recordType % 256 = h.recordType := Nat.mod_eq_of_lt ht
  have hmodp : h.paddingLength % 256 = h.paddingLength := Nat.mod_eq_of_lt hp
  have hmodr : h.reserved % 256 = h.reserved := Nat.mod_eq_of_lt hr
  have hrecompose : ∀ x : Nat, x < 65536 → (x / 256) % 256 * 256 + x % 256 = x := by
    intro x hx
    have hdm := Nat.div_add_mod x 256
    have hq : x / 256 < 256 := by
      by_cases hbig : 256 <= x / 256
      · have hmul : 256 * 256 <= 256 * (x / 256) := Nat.mul_le_mul_left 256 hbig
        omega
      · omega
    have hqm : (x / 256) % 256 = x / 256 := Nat.mod_eq_of_lt hq
    rw [hqm, Nat.mul_comm (x / 256) 256]
    omega
  have h1 := hrecompose h.requestId hid
  have h2 := hrecompose h.contentLength hcl
  simp only [fcgiEncodeHead, fcgiDecodeHead, hmodv, hmodt, hmodp, hmodr, h1, h2]

theorem fcgi_head_short :
    fcgiDecodeHead [] = Except.error (lit "fcgi: short header") ∧
    (∀ a : Nat, fcgiDecodeHead [a] = Except.error (lit "fcgi: short header")) ∧
    (∀ a b c d e f g : Nat,
      fcgiDecodeHead [a, b, c, d, e, f, g] = Except.error (lit "fcgi: short header")) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro a; rfl
  · intro a b c d e f g; rfl

/-- `fcgi_encode_size` (lines 177-189), four-byte branch factored as documented
    for values below `2^31` (the source sets bit 31). -/
def fcgiEncodeSize (v : Nat) : Str :=
  if v ≤ 127 then [v]
  else
    [ 128 + (v / 2 ^ 24) % 128, (v / 2 ^ 16) % 256,
      (v / 2 ^ 8) % 256, v % 256 ]

theorem fcgi_size_laws :
    (∀ v : Nat, v ≤ 127 → fcgiEncodeSize v = [v]) ∧
    (∀ v : Nat, ¬ v ≤ 127 → (fcgiEncodeSize v).length = 4) ∧
    (∀ v : Nat, v ≤ 127 → (fcgiEncodeSize v).length = 1) ∧
    fcgiEncodeSize 0 = [0] := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro v h
    simp [fcgiEncodeSize, h]
  · intro v h
    simp [fcgiEncodeSize, h]
  · intro v h
    simp [fcgiEncodeSize, h]
  · decide

/-- `FCGI_MAX_CONTENT = 65535`: chunk size chosen by
    `fcgi_write_stream_records` (lines 335-349). -/
def fcgiNextChunk (remaining : Nat) : Nat :=
  if 65535 < remaining then 65535 else remaining

theorem fcgi_nextChunk_laws :
    (fcgiNextChunk 0 = 0) ∧
    (∀ r : Nat, 1 ≤ r → r ≤ 65535 → fcgiNextChunk r = r) ∧
    (∀ r : Nat, 65535 < r → fcgiNextChunk r = 65535) ∧
    (∀ r : Nat, fcgiNextChunk r ≤ r) ∧
    (∀ r : Nat, fcgiNextChunk r ≤ 65535) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · decide
  · intro r h1 h2
    have hlt : ¬ (65535 < r) := by omega
    simp [fcgiNextChunk, hlt]
  · intro r h
    simp [fcgiNextChunk, h]
  · intro r
    unfold fcgiNextChunk
    by_cases h : 65535 < r <;> simp [h] <;> omega
  · intro r
    unfold fcgiNextChunk
    by_cases h : 65535 < r <;> simp [h] <;> omega

/-- `FCGI_FLAG_KEEP_CONN = 1`: model as low-bit test. -/
def fcgiKeepConn (flags : Nat) : Bool := flags % 2 == 1

theorem fcgi_keepConn_laws :
    fcgiKeepConn 0 = false ∧ fcgiKeepConn 1 = true ∧
    fcgiKeepConn 2 = false ∧ fcgiKeepConn 3 = true ∧
    (∀ flags : Nat, fcgiKeepConn (flags + 2) = fcgiKeepConn flags) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · decide
  · decide
  · decide
  · decide
  · intro flags
    unfold fcgiKeepConn
    rw [Nat.add_mod]
    simp

/-- Environment keys excluded by `fcgi_filter_env` (lines 303-321). -/
def fcgiEnvExcluded (key : Str) : Bool :=
  key == lit "CONTENT_LENGTH" || key == lit "CONTENT_TYPE" || key == lit "HTTPS" ||
  key == lit "PATH_INFO" || key == lit "QUERY_STRING" || key == lit "REMOTE_ADDR" ||
  key == lit "REMOTE_HOST" || key == lit "REMOTE_PORT" || key == lit "REQUEST_METHOD" ||
  key == lit "REQUEST_URI" || key == lit "SCRIPT_NAME" || key == lit "SERVER_PROTOCOL" ||
  strPrefix (lit "HTTP_") key

theorem fcgi_envExcluded_laws :
    fcgiEnvExcluded (lit "CONTENT_LENGTH") = true ∧
    fcgiEnvExcluded (lit "CONTENT_TYPE") = true ∧
    fcgiEnvExcluded (lit "HTTPS") = true ∧
    fcgiEnvExcluded (lit "PATH_INFO") = true ∧
    fcgiEnvExcluded (lit "QUERY_STRING") = true ∧
    fcgiEnvExcluded (lit "REMOTE_ADDR") = true ∧
    fcgiEnvExcluded (lit "REMOTE_HOST") = true ∧
    fcgiEnvExcluded (lit "REMOTE_PORT") = true ∧
    fcgiEnvExcluded (lit "REQUEST_METHOD") = true ∧
    fcgiEnvExcluded (lit "REQUEST_URI") = true ∧
    fcgiEnvExcluded (lit "SCRIPT_NAME") = true ∧
    fcgiEnvExcluded (lit "SERVER_PROTOCOL") = true ∧
    fcgiEnvExcluded (lit "HTTP_X_CUSTOM") = true ∧
    fcgiEnvExcluded (lit "GATEWAY_INTERFACE") = false ∧
    fcgiEnvExcluded (lit "SERVER_NAME") = false ∧
    fcgiEnvExcluded (lit "") = false := by
  decide

theorem fcgi_envExcluded_http_prefix (name : Str) :
    fcgiEnvExcluded (lit "HTTP_" ++ name) = true := by
  unfold fcgiEnvExcluded
  have hpre : strPrefix (lit "HTTP_") (lit "HTTP_" ++ name) = true := rfl
  simp [hpre]

end FcgiMore

-- ===========================================================================
-- 8. stdlib/platform/net/netunix.x
-- ===========================================================================

namespace NetunixMore

def netunixClosedMsg : Str := lit "use of closed network connection"
def netunixNegReadMsg : Str := lit "net: negative read size"
def netunixWriteUnconnMsg : Str := lit "net: use of Write on unconnected Unix connection"
def netunixWriteToConnMsg : Str := lit "use of WriteTo with pre-connected connection"
def netunixMissingAddrMsg : Str := lit "net: missing address"
def netunixOobMsg : Str := lit "net: Unix ancillary data is not supported"

def unixReadGuard (closed : Bool) (maxBytes : Int) : Except Str Nat :=
  if closed then Except.error netunixClosedMsg
  else if maxBytes < 0 then Except.error netunixNegReadMsg
  else Except.ok 0

def unixWriteGuard (closed connected : Bool) : Except Str Nat :=
  if closed then Except.error netunixClosedMsg
  else if !connected then Except.error netunixWriteUnconnMsg
  else Except.ok 0

def unixWriteToGuard (closed connected : Bool) (addrName : Str) : Except Str Nat :=
  if closed then Except.error netunixClosedMsg
  else if connected then Except.error netunixWriteToConnMsg
  else if addrName = [] then Except.error netunixMissingAddrMsg
  else Except.ok 0

def unixWriteMsgGuard (closed connected : Bool) (addrName : Str)
    (oobLen : Nat) : Except Str Nat :=
  if 0 < oobLen then Except.error netunixOobMsg
  else unixWriteToGuard closed connected addrName

theorem netunixReadWriteGuard_laws :
    (∀ (closed : Bool) (m : Int), closed = true →
      unixReadGuard closed m = Except.error netunixClosedMsg) ∧
    (∀ (m : Int), m < 0 →
      unixReadGuard false m = Except.error netunixNegReadMsg) ∧
    (∀ (m : Int), 0 ≤ m → unixReadGuard false m = Except.ok 0) ∧
    (∀ (connected : Bool), unixWriteGuard true connected =
      Except.error netunixClosedMsg) ∧
    (∀ (connected : Bool), connected = false →
      unixWriteGuard false connected = Except.error netunixWriteUnconnMsg) ∧
    (unixWriteGuard false true = Except.ok 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro closed m h
    simp [unixReadGuard, h]
  · intro m hm
    simp [unixReadGuard, hm]
  · intro m hm
    have hnot : ¬ (m < 0) := by omega
    simp [unixReadGuard, hnot]
  · intro connected
    simp [unixWriteGuard]
  · intro connected h
    simp [unixWriteGuard, h]
  · simp [unixWriteGuard]

theorem netunixWriteToGuard_laws (addrName : Str) :
    (∀ (connected : Bool), unixWriteToGuard true connected addrName =
      Except.error netunixClosedMsg) ∧
    (unixWriteToGuard false true addrName =
      Except.error netunixWriteToConnMsg) ∧
    (unixWriteToGuard false false [] =
      Except.error netunixMissingAddrMsg) ∧
    (addrName ≠ [] →
      unixWriteToGuard false false addrName = Except.ok 0) ∧
    (∀ (oobLen : Nat), 0 < oobLen →
      unixWriteMsgGuard true true [] oobLen = Except.error netunixOobMsg) ∧
    (unixWriteMsgGuard false false addrName 0 =
      unixWriteToGuard false false addrName) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro connected
    simp [unixWriteToGuard]
  · simp [unixWriteToGuard]
  · simp [unixWriteToGuard]
  · intro hne
    simp [unixWriteToGuard, hne]
  · intro oobLen hoob
    simp [unixWriteMsgGuard, hoob]
  · simp [unixWriteMsgGuard]

def unixAddrFromFd (result : Except Str (Nat × Str)) (networkName fallback : Str) :
    Str × Str :=
  match result with
  | Except.ok (fam, path) =>
      if fam = 1 then (path, networkName) else (fallback, networkName)
  | Except.error _ => (fallback, networkName)

theorem netunixAddrFromFd_laws (networkName fallback : Str) :
    (∀ path : Str, unixAddrFromFd (Except.ok (1, path)) networkName fallback =
      (path, networkName)) ∧
    (∀ (fam : Nat) (path : Str), fam ≠ 1 →
      unixAddrFromFd (Except.ok (fam, path)) networkName fallback =
        (fallback, networkName)) ∧
    (∀ msg : Str, unixAddrFromFd (Except.error msg) networkName fallback =
      (fallback, networkName)) ∧
    (∀ (r : Except Str (Nat × Str)),
      (unixAddrFromFd r networkName fallback).2 = networkName) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro path
    rfl
  · intro fam path hfam
    simp [unixAddrFromFd, hfam]
  · intro msg
    rfl
  · intro r
    cases r with
    | error msg => rfl
    | ok p =>
        rcases p with ⟨fam, path⟩
        unfold unixAddrFromFd
        by_cases h : fam = 1 <;> simp [h]

end NetunixMore

-- ===========================================================================
-- 9. stdlib/platform/net/netext.x
-- ===========================================================================

namespace NetextMore

def netextSplitPipeAux : Str → Str → List Str
  | cur, [] => [cur.reverse]
  | cur, c :: cs =>
      if c = 124 then cur.reverse :: netextSplitPipeAux [] cs
      else netextSplitPipeAux (c :: cur) cs

def netextSplitPipe (s : Str) : List Str := netextSplitPipeAux [] s

structure NetExtIfaceM where
  name : Str
  index : Nat
  flags : Nat
  family : Str
  address : Str
  netmask : Str
  broadcast : Str
  mac : Str
  mtu : Nat
  deriving DecidableEq, Repr

/-- `netext_interfaces` line parsing (lines 265-292): at least 8 `|` fields,
    optional 9th MTU parsed with `netext_parse_int` (zero when absent). -/
def netextIfaceOfParts (parseInt : Str → Nat) : List Str → Option NetExtIfaceM
  | a0 :: a1 :: a2 :: a3 :: a4 :: a5 :: a6 :: a7 :: rest =>
      some { name := a0, index := parseInt a1, flags := parseInt a2,
             family := a3, address := a4, netmask := a5, broadcast := a6,
             mac := a7,
             mtu := (match rest with | a8 :: _ => parseInt a8 | [] => 0) }
  | _ => none

def netextInterfacesModel (parseInt : Str → Nat) : List Str → List NetExtIfaceM
  | [] => []
  | line :: rest =>
      match netextIfaceOfParts parseInt (netextSplitPipe line) with
      | some r => r :: netextInterfacesModel parseInt rest
      | none => netextInterfacesModel parseInt rest

theorem netextIfaceOfParts_laws (parseInt : Str → Nat) :
    (∀ a0 a1 a2 a3 a4 a5 a6 a7 : Str,
      netextIfaceOfParts parseInt [a0, a1, a2, a3, a4, a5, a6, a7] =
        some { name := a0, index := parseInt a1, flags := parseInt a2,
               family := a3, address := a4, netmask := a5, broadcast := a6,
               mac := a7, mtu := 0 }) ∧
    (∀ a0 a1 a2 a3 a4 a5 a6 a7 a8 : Str, ∀ rest : List Str,
      netextIfaceOfParts parseInt
          (a0 :: a1 :: a2 :: a3 :: a4 :: a5 :: a6 :: a7 :: a8 :: rest) =
        some { name := a0, index := parseInt a1, flags := parseInt a2,
               family := a3, address := a4, netmask := a5, broadcast := a6,
               mac := a7, mtu := parseInt a8 }) ∧
    (∀ a0 a1 a2 a3 a4 a5 a6 : Str,
      netextIfaceOfParts parseInt [a0, a1, a2, a3, a4, a5, a6] = none) ∧
    netextIfaceOfParts parseInt [] = none := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro a0 a1 a2 a3 a4 a5 a6 a7
    rfl
  · intro a0 a1 a2 a3 a4 a5 a6 a7 a8 rest
    rfl
  · intro a0 a1 a2 a3 a4 a5 a6
    rfl
  · rfl

theorem netextInterfacesModel_laws (parseInt : Str → Nat) :
    (∀ lines : List Str,
      (netextInterfacesModel parseInt lines).length ≤ lines.length) ∧
    (∀ (lines : List Str) (r : NetExtIfaceM),
      r ∈ netextInterfacesModel parseInt lines ↔
        ∃ line, line ∈ lines ∧
          netextIfaceOfParts parseInt (netextSplitPipe line) = some r) := by
  constructor
  · intro lines
    induction lines with
    | nil => simp [netextInterfacesModel]
    | cons line rest ih =>
        unfold netextInterfacesModel
        cases h : netextIfaceOfParts parseInt (netextSplitPipe line) with
        | none =>
            simp
            omega
        | some r0 =>
            simp
            omega
  · intro lines r
    induction lines with
    | nil =>
        simp [netextInterfacesModel]
    | cons line rest ih =>
        unfold netextInterfacesModel
        cases h : netextIfaceOfParts parseInt (netextSplitPipe line) with
        | none =>
            simp [h, ih]
        | some r0 =>
            by_cases hr : r = r0
            · subst hr
              simp [h]
            · have hr' : r0 ≠ r := fun hh => hr hh.symm
              simp [h, ih, hr, hr']

def netextMxOfLine (parseInt : Str → Nat) (line : Str) : Option (Nat × Str) :=
  match netextSplitPipe line with
  | p0 :: p1 :: _ => some (parseInt p0, p1)
  | _ => none

def netextMapSome {α β : Type} (f : α → Option β) : List α → List β
  | [] => []
  | x :: xs =>
      match f x with
      | some y => y :: netextMapSome f xs
      | none => netextMapSome f xs

/-- Error-preserving map wrapper mirroring `netext_lookup_mx` (same shape as `netext_lookup_srv`), lines 77-119. -/
def netextMappedLookup (parseInt : Str → Nat)
    (res : Except Str (List Str)) : Except Str (List (Nat × Str)) :=
  match res with
  | Except.ok lines => Except.ok (netextMapSome (netextMxOfLine parseInt) lines)
  | Except.error e => Except.error e

theorem netextMappedLookup_laws (parseInt : Str → Nat) :
    (∀ lines : List Str,
      netextMappedLookup parseInt (Except.ok lines) =
        Except.ok (netextMapSome (netextMxOfLine parseInt) lines)) ∧
    (∀ e : Str,
      netextMappedLookup parseInt (Except.error e) = Except.error e) ∧
    (∀ lines : List Str,
      (netextMapSome (netextMxOfLine parseInt) lines).length ≤ lines.length) := by
  refine ⟨?_, ?_, ?_⟩
  · intro lines
    rfl
  · intro e
    rfl
  · intro lines
    induction lines with
    | nil => simp [netextMapSome]
    | cons line rest ih =>
        unfold netextMapSome
        cases h : netextMxOfLine parseInt line <;> simp <;> omega

end NetextMore

-- ===========================================================================
-- 10. stdlib/platform/net/network.x
-- ===========================================================================

namespace NetworkMore

def netWriteAllAux (total : Nat) (step : Nat → Except Str Nat) :
    Nat → Nat → Except Str Nat
  | 0, written =>
      if written ≥ total then Except.ok written
      else Except.error (lit "network: write loop exhausted")
  | fuel + 1, written =>
      if written ≥ total then Except.ok written
      else
        match step written with
        | Except.error e => Except.error e
        | Except.ok count =>
            if count = 0 then
              Except.error (lit "network.stream_write_all: write made no progress")
            else netWriteAllAux total step fuel (written + count)

def netWriteAll (total : Nat) (step : Nat → Except Str Nat) : Except Str Nat :=
  netWriteAllAux total step (total + 1) 0

theorem networkWriteAll_guard_laws (step : Nat → Except Str Nat) :
    (∀ (total fuel written : Nat), total ≤ written →
      netWriteAllAux total step fuel written = Except.ok written) ∧
    (∀ (total : Nat) (e : Str), 0 < total → step 0 = Except.error e →
      netWriteAll total step = Except.error e) ∧
    (∀ (total : Nat), 0 < total → step 0 = Except.ok 0 →
      netWriteAll total step =
        Except.error (lit "network.stream_write_all: write made no progress")) := by
  refine ⟨?_, ?_, ?_⟩
  · intro total fuel written h
    cases fuel with
    | zero =>
        simp [netWriteAllAux, h]
    | succ fuel =>
        simp [netWriteAllAux, h]
  · intro total e hpos hstep
    unfold netWriteAll
    have hge : ¬ (0 ≥ total) := by omega
    simp [netWriteAllAux, hge, hstep]
  · intro total hpos hstep
    unfold netWriteAll
    have hge : ¬ (0 ≥ total) := by omega
    simp [netWriteAllAux, hge, hstep]

theorem networkWriteAll_const_progress (total k : Nat) (hk : 0 < k) :
    ∃ w : Nat,
      netWriteAll total (fun _ => Except.ok k) = Except.ok w ∧
      total ≤ w ∧ w ≤ (total + 1) * k := by
  have aux : ∀ (fuel start : Nat), start + fuel * k ≥ total →
      ∃ w : Nat,
        netWriteAllAux total (fun _ => Except.ok k) fuel start = Except.ok w ∧
        total ≤ w ∧ w ≤ start + fuel * k := by
    intro fuel
    induction fuel with
    | zero =>
        intro start hbound
        have hge : start ≥ total := by omega
        refine ⟨start, ?_, by omega, by omega⟩
        simp [netWriteAllAux, hge]
    | succ fuel ih =>
        intro start hbound
        by_cases hge : start ≥ total
        · have hpos : 0 < (fuel + 1) * k := Nat.mul_pos (Nat.succ_pos fuel) hk
          refine ⟨start, ?_, by omega, by omega⟩
          simp [netWriteAllAux, hge]
        · have hk0 : k ≠ 0 := by omega
          have hstep : netWriteAllAux total (fun _ => Except.ok k) (fuel + 1) start =
              netWriteAllAux total (fun _ => Except.ok k) fuel (start + k) := by
            simp [netWriteAllAux, hge, hk0]
          rw [hstep]
          have hb' : start + k + fuel * k ≥ total := by
            rw [Nat.succ_mul] at hbound
            omega
          obtain ⟨w, hres, hge2, hle2⟩ := ih (start + k) hb'
          refine ⟨w, hres, hge2, ?_⟩
          rw [Nat.succ_mul]
          omega
  have hbound : 0 + (total + 1) * k ≥ total := by
    have h1 : total + 1 ≤ (total + 1) * k := by
      calc total + 1 = (total + 1) * 1 := by rw [Nat.mul_one]
        _ ≤ (total + 1) * k := Nat.mul_le_mul_left (total + 1) hk
    omega
  obtain ⟨w, hres, hge, hle⟩ := aux (total + 1) 0 hbound
  exact ⟨w, by simpa [netWriteAll] using hres, hge, by simpa using hle⟩

def netShutdownDir (how : Int) : Except Str Nat :=
  if how < 0 ∨ how > 2 then
    Except.error (lit "network.stream_shutdown: direction must be 0 (read), 1 (write) or 2 (both)")
  else Except.ok how.toNat

theorem networkShutdownDir_laws :
    (∀ how : Int, (how < 0 ∨ how > 2) →
      netShutdownDir how =
        Except.error (lit "network.stream_shutdown: direction must be 0 (read), 1 (write) or 2 (both)")) ∧
    (∀ how : Int, 0 ≤ how → how ≤ 2 →
      netShutdownDir how = Except.ok how.toNat) := by
  constructor
  · intro how h
    simp [netShutdownDir, h]
  · intro how h0 h2
    have hnot : ¬ (how < 0 ∨ how > 2) := by omega
    simp [netShutdownDir, hnot]

structure ResolveRow where
  code : Nat
  text : Str
  port : Nat
  deriving DecidableEq, Repr

def famFromCode (c : Nat) : Fam := if c = 6 then .v6 else .v4

def resolveRows (rows : List ResolveRow) : List (Str × Fam × Nat) :=
  rows.map (fun r => (r.text, famFromCode r.code, r.port))

theorem networkResolveRows_laws (rows : List ResolveRow) :
    (resolveRows rows).length = rows.length ∧
    (∀ (x : Str × Fam × Nat), x ∈ resolveRows rows ↔
      ∃ r : ResolveRow, r ∈ rows ∧ x = (r.text, famFromCode r.code, r.port)) ∧
    (∀ c : Nat, famFromCode c = Fam.v6 ↔ c = 6) := by
  refine ⟨?_, ?_, ?_⟩
  · simp [resolveRows]
  · intro x
    constructor
    · intro hx
      simp only [resolveRows, List.mem_map] at hx
      obtain ⟨r, hr, rfl⟩ := hx
      exact ⟨r, hr, rfl⟩
    · rintro ⟨r, hr, rfl⟩
      simp only [resolveRows, List.mem_map]
      exact ⟨r, hr, rfl⟩
  · intro c
    unfold famFromCode
    by_cases h : c = 6 <;> simp [h]

end NetworkMore

-- ===========================================================================
-- 11. stdlib/platform/net/netsock.x
-- ===========================================================================

namespace NetsockMore

structure SockAddrM where
  familyCode : Nat
  host : Str
  port : Nat
  path : Str
  deriving DecidableEq, Repr

def sockByteAt (data : Str) (off : Nat) : Nat := data.getD off 0 % 256

def sockU16 (data : Str) (off : Nat) : Nat :=
  sockByteAt data off + sockByteAt data (off + 1) * 256

def sockBe16 (data : Str) (off : Nat) : Nat :=
  sockByteAt data off * 256 + sockByteAt data (off + 1)

def sockFamily (winLinux : Bool) (data : Str) : Nat :=
  if winLinux then sockU16 data 0 else sockByteAt data 1

/-- Source clamp from `netsock_sockaddr_from_bytes` (lines 243-249):
    `limit = length; if limit > len then limit = len; if limit < 2 then limit = 2`. -/
def sockLimit (dataLen : Nat) (length : Int) : Nat :=
  let lim1 : Int := if length > (dataLen : Int) then (dataLen : Int) else length
  let lim2 : Int := if lim1 < 2 then 2 else lim1
  lim2.toNat

def sockFindEnd (data : Str) (limit : Nat) : Nat → Nat → Nat
  | 0, i => i
  | fuel + 1, i =>
      if i < limit ∧ sockByteAt data i ≠ 0 then
        sockFindEnd data limit fuel (i + 1)
      else i

def sockUnixPrefixAndStart (data : Str) (limit : Nat) : Str × Nat :=
  if 2 < limit ∧ sockByteAt data 2 = 0 ∧ limit > 3 then ([64], 3)
  else ([], 2)

def sockUnixPath (data : Str) (limit : Nat) : Str :=
  let ps := sockUnixPrefixAndStart data limit
  let endPos := sockFindEnd data limit (limit + 1) ps.2
  ps.1 ++ (data.drop ps.2).take (endPos - ps.2)

def sockAddrFromParsed (fam port : Nat) (fmt4 fmt6 : Str → Nat → Str)
    (data : Str) (length : Int) : SockAddrM :=
  if fam = 1 then
    { familyCode := fam, host := [], port := 0,
      path := sockUnixPath data (sockLimit data.length length) }
  else if fam = 2 then
    { familyCode := fam, host := fmt4 data 4, port := port, path := [] }
  else if fam = 10 ∨ fam = 23 ∨ fam = 30 ∨ fam = 28 then
    { familyCode := fam, host := fmt6 data 8, port := port, path := [] }
  else
    { familyCode := fam, host := [], port := port, path := [] }

def sockAddrFromBytes (winLinux : Bool) (fmt4 fmt6 : Str → Nat → Str)
    (data : Str) (length : Int) : SockAddrM :=
  sockAddrFromParsed (sockFamily winLinux data) (sockBe16 data 2) fmt4 fmt6 data length

theorem netsockSockAddrParsed_laws (fmt4 fmt6 : Str → Nat → Str) (data : Str)
    (length : Int) :
    (∀ (fam port : Nat), fam = 1 →
      sockAddrFromParsed fam port fmt4 fmt6 data length =
        { familyCode := fam, host := [], port := 0,
          path := sockUnixPath data (sockLimit data.length length) }) ∧
    (∀ (fam port : Nat), fam = 2 →
      sockAddrFromParsed fam port fmt4 fmt6 data length =
        { familyCode := fam, host := fmt4 data 4, port := port, path := [] }) ∧
    (∀ (fam port : Nat), (fam = 10 ∨ fam = 23 ∨ fam = 30 ∨ fam = 28) →
      sockAddrFromParsed fam port fmt4 fmt6 data length =
        { familyCode := fam, host := fmt6 data 8, port := port, path := [] }) ∧
    (∀ (fam port : Nat), fam ≠ 1 → fam ≠ 2 →
      ¬ (fam = 10 ∨ fam = 23 ∨ fam = 30 ∨ fam = 28) →
      sockAddrFromParsed fam port fmt4 fmt6 data length =
        { familyCode := fam, host := [], port := port, path := [] }) ∧
    (∀ (fam port : Nat), fam ≠ 1 →
      (sockAddrFromParsed fam port fmt4 fmt6 data length).port = port) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro fam port h1
    unfold sockAddrFromParsed
    rw [ite_eq_left h1]
  · intro fam port h2
    have h1 : ¬ (fam = 1) := by omega
    unfold sockAddrFromParsed
    rw [ite_eq_right h1, ite_eq_left h2]
  · intro fam port hv6
    have h1 : ¬ (fam = 1) := by omega
    have h2 : ¬ (fam = 2) := by omega
    unfold sockAddrFromParsed
    rw [ite_eq_right h1, ite_eq_right h2, ite_eq_left hv6]
  · intro fam port h1 h2 hv
    unfold sockAddrFromParsed
    rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right hv]
  · intro fam port h1
    unfold sockAddrFromParsed
    rw [ite_eq_right h1]
    by_cases h2 : fam = 2
    · rw [ite_eq_left h2]
    · rw [ite_eq_right h2]
      by_cases hv6 : fam = 10 ∨ fam = 23 ∨ fam = 30 ∨ fam = 28
      · rw [ite_eq_left hv6]
      · rw [ite_eq_right hv6]

theorem netsockSockAddrFromBytes_examples :
    sockAddrFromBytes true (fun d o => (d.drop o).take 4) (fun _ _ => [])
      [1, 0, 0, 97, 98, 99, 0] 7 =
      { familyCode := 1, host := [], port := 0, path := [64, 97, 98, 99] } ∧
    sockAddrFromBytes true (fun _ _ => []) (fun _ _ => [])
      [1, 0, 47, 116, 109, 112, 0] 7 =
      { familyCode := 1, host := [], port := 0, path := [47, 116, 109, 112] } ∧
    sockAddrFromBytes true (fun _ _ => []) (fun _ _ => [])
      [1, 0, 47, 116, 109, 112, 0] 5 =
      { familyCode := 1, host := [], port := 0, path := [47, 116, 109] } ∧
    sockAddrFromBytes true (fun _ _ => []) (fun _ _ => [])
      [1, 0, 47, 116, 109, 112, 0] (-1) =
      { familyCode := 1, host := [], port := 0, path := [] } ∧
    sockAddrFromBytes true (fun d o => (d.drop o).take 4) (fun _ _ => [])
      [2, 0, 0, 80, 1, 2, 3, 4] 8 =
      { familyCode := 2, host := [1, 2, 3, 4], port := 80, path := [] } := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> decide

theorem netsockSockLimit_laws :
    (∀ (dataLen : Nat) (length : Int), length < 2 →
      sockLimit dataLen length = 2) ∧
    (∀ (dataLen : Nat) (length : Int), 2 ≤ length → length ≤ (dataLen : Int) →
      sockLimit dataLen length = length.toNat) ∧
    (∀ (dataLen : Nat) (length : Int), 2 ≤ (dataLen : Int) →
      (dataLen : Int) < length → sockLimit dataLen length = dataLen) ∧
    (∀ (dataLen : Nat) (length : Int), dataLen < 2 →
      sockLimit dataLen length = 2) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro dataLen length hlt
    unfold sockLimit
    by_cases hgt : length > (dataLen : Int)
    · have hobs : (dataLen : Int) < 2 := by omega
      simp [hgt, hobs]
    · simp [hgt, hlt]
  · intro dataLen length h2 hle
    unfold sockLimit
    have hgt : ¬ (length > (dataLen : Int)) := by omega
    have hn : ¬ (length < 2) := by omega
    simp [hgt, hn]
  · intro dataLen length h2 hlt
    unfold sockLimit
    have hgt : length > (dataLen : Int) := hlt
    have hn : ¬ ((dataLen : Int) < 2) := by omega
    simp [hgt, hn]
  · intro dataLen length hlt
    unfold sockLimit
    by_cases hgt : length > (dataLen : Int)
    · have hobs : (dataLen : Int) < 2 := by omega
      simp [hgt, hobs]
    · have hobs : length < 2 := by omega
      simp [hgt, hobs]

theorem netsockSockUnixPath_length_le (data : Str) (limit : Nat) (h2 : 2 ≤ limit) :
    (sockUnixPath data limit).length ≤ limit - 2 := by
  have hfe : ∀ (fuel i : Nat), i ≤ limit → sockFindEnd data limit fuel i ≤ limit := by
    intro fuel
    induction fuel with
    | zero =>
        intro i hi
        simp [sockFindEnd]
        exact hi
    | succ fuel ih =>
        intro i hi
        unfold sockFindEnd
        by_cases cond : i < limit ∧ sockByteAt data i ≠ 0
        · simp [cond]
          apply ih
          omega
        · simp [cond]
          exact hi
  have hpath3 : (2 < limit ∧ sockByteAt data 2 = 0 ∧ limit > 3) →
      sockUnixPath data limit =
        [64] ++ (data.drop 3).take
          (sockFindEnd data limit (limit + 1) 3 - 3) := by
    intro hc
    unfold sockUnixPath sockUnixPrefixAndStart
    simp [hc]
  have hpath2 : ¬ (2 < limit ∧ sockByteAt data 2 = 0 ∧ limit > 3) →
      sockUnixPath data limit =
        (data.drop 2).take (sockFindEnd data limit (limit + 1) 2 - 2) := by
    intro hc
    unfold sockUnixPath sockUnixPrefixAndStart
    simp [hc]
  by_cases hc : 2 < limit ∧ sockByteAt data 2 = 0 ∧ limit > 3
  · rw [hpath3 hc]
    have hend : sockFindEnd data limit (limit + 1) 3 ≤ limit :=
      hfe (limit + 1) 3 (by omega)
    simp only [List.length_append, List.length_cons, List.length_nil]
    have htake : ((data.drop 3).take (sockFindEnd data limit (limit + 1) 3 - 3)).length
        ≤ sockFindEnd data limit (limit + 1) 3 - 3 := by
      rw [List.length_take]
      exact Nat.min_le_left _ _
    omega
  · rw [hpath2 hc]
    have hend : sockFindEnd data limit (limit + 1) 2 ≤ limit :=
      hfe (limit + 1) 2 (by omega)
    have htake : ((data.drop 2).take (sockFindEnd data limit (limit + 1) 2 - 2)).length
        ≤ sockFindEnd data limit (limit + 1) 2 - 2 := by
      rw [List.length_take]
      exact Nat.min_le_left _ _
    omega

end NetsockMore

-- ===========================================================================
-- 12. stdlib/platform/net/netraw.x
-- ===========================================================================

namespace NetrawMore

def netrawOpenSocketModel (v6 : Bool) (proto : Nat) : Str × Str × Nat :=
  (if v6 then lit "inet6" else lit "inet", lit "raw", proto)

theorem netrawOpenSocket_laws (proto : Nat) :
    netrawOpenSocketModel true proto = (lit "inet6", lit "raw", proto) ∧
    netrawOpenSocketModel false proto = (lit "inet", lit "raw", proto) ∧
    (netrawOpenSocketModel true proto).1 = lit "inet6" ∧
    (netrawOpenSocketModel true proto).2.2 = proto := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> rfl

structure RawListenAddr where
  text : Str
  fam : Fam
  deriving DecidableEq, Repr

structure RawListenPlan where
  v6 : Bool
  bindText : Str
  remoteText : Str
  socketFamily : Str
  deriving DecidableEq, Repr

def netrawZeroText (f : Fam) : Str :=
  if f = Fam.v6 then lit "::" else lit "0.0.0.0"

/-- Pure plan of `netraw_listen_ip` (lines 222-279). -/
def sameStr (a b : Str) : Bool := decide (a = b)

def netrawListenPlan (networkLower : Str) (laddr : Option RawListenAddr) :
    Except Str RawListenPlan :=
  if !(sameStr networkLower (lit "ip")) && !(sameStr networkLower (lit "ip4")) &&
      !(sameStr networkLower (lit "ip6")) then
    Except.error (lit "net: unknown network " ++ networkLower)
  else
    let baseV6 := sameStr networkLower (lit "ip6")
    let zeroFam := if baseV6 then Fam.v6 else Fam.v4
    let info : Bool × RawListenAddr × Bool :=
      match laddr with
      | some a => (decide (a.fam = Fam.v6), a, true)
      | none => (baseV6, { text := netrawZeroText zeroFam, fam := zeroFam }, false)
    let v6a := info.1
    let bindIpa := info.2.1
    let haveLaddr := info.2.2
    if sameStr networkLower (lit "ip4") && v6a then
      Except.error (lit "net: IPv6 address with ip4 network")
    else
      let v6b := baseV6 || v6a
      let bindIpa2 :=
        if baseV6 && !haveLaddr then
          { text := lit "::", fam := Fam.v6 }
        else bindIpa
      let bindText :=
        if bindIpa2.text = [] then
          (if v6b then lit "::" else lit "0.0.0.0")
        else bindIpa2.text
      Except.ok
        { v6 := v6b, bindText := bindText,
          remoteText := netrawZeroText (if v6b then Fam.v6 else Fam.v4),
          socketFamily := if v6b then lit "inet6" else lit "inet" }

theorem netrawListenPlan_laws :
    netrawListenPlan (lit "ip4") none =
      Except.ok { v6 := false, bindText := lit "0.0.0.0",
                  remoteText := lit "0.0.0.0", socketFamily := lit "inet" } ∧
    netrawListenPlan (lit "ip6") none =
      Except.ok { v6 := true, bindText := lit "::",
                  remoteText := lit "::", socketFamily := lit "inet6" } ∧
    netrawListenPlan (lit "ip4") (some { text := lit "::1", fam := Fam.v6 }) =
      Except.error (lit "net: IPv6 address with ip4 network") ∧
    netrawListenPlan (lit "ip") (some { text := lit "1.2.3.4", fam := Fam.v4 }) =
      Except.ok { v6 := false, bindText := lit "1.2.3.4",
                  remoteText := lit "0.0.0.0", socketFamily := lit "inet" } ∧
    netrawListenPlan (lit "ip") (some { text := lit "::1", fam := Fam.v6 }) =
      Except.ok { v6 := true, bindText := lit "::1",
                  remoteText := lit "::", socketFamily := lit "inet6" } ∧
    netrawListenPlan (lit "ip") (some { text := [], fam := Fam.v6 }) =
      Except.ok { v6 := true, bindText := lit "::",
                  remoteText := lit "::", socketFamily := lit "inet6" } ∧
    netrawListenPlan (lit "tcp") none =
      Except.error (lit "net: unknown network " ++ lit "tcp") := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> rfl

theorem netrawListenPlan_ip6_invariant (laddr : Option RawListenAddr) :
    ∃ p : RawListenPlan,
      netrawListenPlan (lit "ip6") laddr = Except.ok p ∧
      p.v6 = true ∧ p.socketFamily = lit "inet6" ∧
      p.remoteText = lit "::" ∧ p.bindText ≠ [] := by
  cases laddr with
  | none =>
      refine ⟨{ v6 := true, bindText := lit "::", remoteText := lit "::",
                socketFamily := lit "inet6" }, ?_, rfl, rfl, rfl, by decide⟩
      rfl
  | some a =>
      rcases a with ⟨text, fam⟩
      cases fam with
      | v4 =>
          refine ⟨{ v6 := true, bindText := if text = [] then lit "::" else text,
                    remoteText := lit "::", socketFamily := lit "inet6" },
                  ?_, rfl, rfl, rfl, ?_⟩
          · simp [netrawListenPlan, netrawZeroText, sameStr]
          · by_cases ht : text = []
            · simp [ht, lit]
            · simp [ht]
      | v6 =>
          refine ⟨{ v6 := true, bindText := if text = [] then lit "::" else text,
                    remoteText := lit "::", socketFamily := lit "inet6" },
                  ?_, rfl, rfl, rfl, ?_⟩
          · simp [netrawListenPlan, netrawZeroText, sameStr]
            decide
          · by_cases ht : text = []
            · simp [ht, lit]
            · simp [ht]

end NetrawMore

end XDesign.Stdlib.NetHTTPMoreB
