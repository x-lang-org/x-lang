/-
  XDesign.Stdlib.NetHTTPMoreF
  ---------------------------
  Lean 4 contract model (Init/core only, no Mathlib) for additional pure
  function families in `stdlib/ext/http/nethttp.x`, complementary to
  `StdlibNetHTTPMoreB/C/D/E`, `StdlibHTTP2`, `StdlibHTTPMoreC`,
  `StdlibHTTPSmallMore`, `StdlibHTTPPlatformMore`, `StdlibNet2`,
  `StdlibNet2b`, `StdlibExtMop` and `StdlibTimeNetTextMore`:

  * Request serialization header preparation and output
    (`nethttp_serialize_request`): Host fallback, Content-Length insertion,
    Connection negotiation, validation errors and serialized framing.
  * HTTP/1.0 status-line rewriting in `nethttp_serialize_response`.
  * Response writer header decisions in `nethttp_writer_header_bytes`:
    Date default, bodyless/chunked/HTTP1.0 framing selection, Content-Length,
    and Connection close/keep-alive handling, plus header block rendering.
  * HTTP date parsing in `nethttp_parse_time`: RFC 1123, RFC 850 (two-digit
    year windowing) and ANSIC branches in source order over abstract
    integer/month/clock/date boundaries.
  * Form parsing and cookie request helpers: `nethttp_parse_form_body`,
    `nethttp_request_parse_form`, `nethttp_query_first`,
    `nethttp_request_cookies`, `nethttp_request_cookie`,
    `nethttp_request_cookies_named` and `nethttp_request_add_cookie`.

  Conventions
  * Text and bytes are `List Nat` code lists; `lit` converts fixed string
    literals.  Header lists are `(name, value)` pairs with ASCII-lowercase
    name matching; mutable `http.headers_*` calls are modeled as pure list
    set/remove operations (order is abstracted).  `Except Str α` models
    `Result<T, Error>`; `Option` is used where presence is all that matters.
  * Runtime, URL, base64, integer/clock/date, header validation, cookie line
    parsing and token-presence boundaries are abstract parameters; only the
    pure branching, record shaping, arithmetic and concatenation around them
    is modeled.  See `formal/ProofLedgerNetHTTPMoreF.md`.
-/
import Init

set_option maxRecDepth 8000

namespace XDesign.Stdlib.NetHTTPMoreF

abbrev Str := List Nat
abbrev Bytes := List Nat

def lit (s : String) : Str := s.toList.map Char.toNat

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

def natStrAux : Nat → Nat → Str
  | 0, n => [48 + n % 10]
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else natStrAux fuel (n / 10) ++ [48 + n % 10]

def natStr (n : Nat) : Str := natStrAux (n + 1) n

def strPrefix : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => (a == b) && strPrefix as bs

def findChar (target : Nat) : Str → Option Nat
  | [] => none
  | c :: cs =>
      if c = target then some 0
      else match findChar target cs with
        | none => none
        | some i => some (i + 1)

def crlf : Str := [13, 10]

def invalidMethodError : Str := lit "net/http: invalid method"
def invalidFormError : Str := lit "http: invalid form body"
def invalidTimeError : Str := lit "http: invalid Time header"
def missingCookieError : Str := lit "http: named cookie not present"

-- ===========================================================================
-- Header-list boundary algebra (models mutable http.headers_* calls)
-- ===========================================================================

abbrev Hdrs := List (Str × Str)

def hNameEq (a b : Str) : Bool := lowerStr a == lowerStr b

def hGetAll : Hdrs → Str → List Str
  | [], _ => []
  | (k, v) :: rest, name =>
      if hNameEq k name = true then v :: hGetAll rest name
      else hGetAll rest name

def hGetStr (hs : Hdrs) (name : Str) : Str :=
  match hGetAll hs name with
  | [] => []
  | v :: _ => v

def hRemove : Hdrs → Str → Hdrs
  | [], _ => []
  | (k, v) :: rest, name =>
      if hNameEq k name = true then hRemove rest name
      else (k, v) :: hRemove rest name

def hSet : Hdrs → Str → Str → Hdrs
  | [], name, value => [(name, value)]
  | (k, v) :: rest, name, value =>
      if hNameEq k name = true then (name, value) :: hRemove rest name
      else (k, v) :: hSet rest name value

def renderHeaders : Hdrs → Str
  | [] => []
  | (k, v) :: rest => k ++ [58, 32] ++ v ++ [13, 10] ++ renderHeaders rest

theorem moreF_hNameEq_true (a b : Str) :
    hNameEq a b = true ↔ lowerStr a = lowerStr b := by
  unfold hNameEq
  exact beq_iff_eq

theorem moreF_hNameEq_true_of_eq (a b : Str) (h : lowerStr a = lowerStr b) :
    hNameEq a b = true :=
  (moreF_hNameEq_true a b).mpr h

theorem moreF_hNameEq_false_of_false (a b c : Str)
    (h1 : hNameEq a b = true) (h2 : hNameEq b c = false) :
    hNameEq a c = false := by
  have h1' : lowerStr a = lowerStr b := (moreF_hNameEq_true a b).mp h1
  have h2n : lowerStr b ≠ lowerStr c := by
    intro h
    have : hNameEq b c = true := (moreF_hNameEq_true b c).mpr h
    rw [h2] at this
    simp at this
  have h3n : lowerStr a ≠ lowerStr c := by
    intro h
    exact h2n (h1'.symm.trans h)
  cases hv : hNameEq a c with
  | false => rfl
  | true => exact absurd ((moreF_hNameEq_true a c).mp hv) h3n

theorem moreF_hNameEq_self (a : Str) : hNameEq a a = true :=
  (moreF_hNameEq_true a a).mpr rfl

theorem moreF_hGetAll_remove_laws (hs : Hdrs) (name : Str) :
    hGetAll (hRemove hs name) name = [] ∧
    (∀ other : Str, hNameEq name other = false →
      hGetAll (hRemove hs name) other = hGetAll hs other) := by
  induction hs with
  | nil =>
      constructor
      · rfl
      · intro other hno
        unfold hRemove
        rfl
  | cons p rest ih =>
      rcases p with ⟨k, v⟩
      unfold hRemove
      by_cases hk : hNameEq k name = true
      · rw [ite_eq_left hk]
        constructor
        · exact ih.1
        · intro other hno
          have hko : hNameEq k other = false :=
            moreF_hNameEq_false_of_false k name other hk hno
          have hknt : ¬ hNameEq k other = true := by
            intro ht
            rw [hko] at ht
            simp at ht
          rw [show hGetAll ((k, v) :: rest) other =
                (if hNameEq k other = true then
                  v :: hGetAll rest other
                 else hGetAll rest other) from rfl]
          rw [ite_eq_right hknt]
          exact ih.2 other hno
      · rw [ite_eq_right hk]
        constructor
        · unfold hGetAll
          have hknt : ¬ hNameEq k name = true := hk
          rw [ite_eq_right hknt]
          exact ih.1
        · intro other hno
          rw [show hGetAll ((k, v) :: hRemove rest name) other =
                (if hNameEq k other = true then
                  v :: hGetAll (hRemove rest name) other
                 else hGetAll (hRemove rest name) other) from rfl]
          rw [show hGetAll ((k, v) :: rest) other =
                (if hNameEq k other = true then
                  v :: hGetAll rest other
                 else hGetAll rest other) from rfl]
          by_cases hko : hNameEq k other = true
          · rw [ite_eq_left hko]
            rw [ite_eq_left hko]
            rw [ih.2 other hno]
          · rw [ite_eq_right hko]
            rw [ite_eq_right hko]
            rw [ih.2 other hno]

theorem moreF_hGetAll_set_laws (hs : Hdrs) (name value : Str) :
    hGetAll (hSet hs name value) name = [value] ∧
    (∀ other : Str, hNameEq name other = false →
      hGetAll (hSet hs name value) other = hGetAll hs other) := by
  induction hs with
  | nil =>
      constructor
      · unfold hSet hGetAll
        rw [ite_eq_left (moreF_hNameEq_self name)]
        rfl
      · intro other hno
        unfold hSet hGetAll
        have hnt : ¬ hNameEq name other = true := by
          intro ht
          rw [hno] at ht
          simp at ht
        rw [ite_eq_right hnt]
        rfl
  | cons p rest ih =>
      rcases p with ⟨k, v⟩
      unfold hSet
      by_cases hk : hNameEq k name = true
      · rw [ite_eq_left hk]
        constructor
        · rw [show hGetAll ((name, value) :: hRemove rest name) name =
              (if hNameEq name name = true then
                value :: hGetAll (hRemove rest name) name
               else hGetAll (hRemove rest name) name) from rfl]
          rw [ite_eq_left (moreF_hNameEq_self name)]
          rw [(moreF_hGetAll_remove_laws rest name).1]
        · intro other hno
          have hko : hNameEq k other = false :=
            moreF_hNameEq_false_of_false k name other hk hno
          have hnt : ¬ hNameEq name other = true := by
            intro ht
            rw [hno] at ht
            simp at ht
          have hknt : ¬ hNameEq k other = true := by
            intro ht
            rw [hko] at ht
            simp at ht
          rw [show hGetAll ((name, value) :: hRemove rest name) other =
                (if hNameEq name other = true then
                  value :: hGetAll (hRemove rest name) other
                 else hGetAll (hRemove rest name) other) from rfl]
          rw [show hGetAll ((k, v) :: rest) other =
                (if hNameEq k other = true then
                  v :: hGetAll rest other
                 else hGetAll rest other) from rfl]
          rw [ite_eq_right hnt]
          rw [ite_eq_right hknt]
          rw [(moreF_hGetAll_remove_laws rest name).2 other hno]
      · rw [ite_eq_right hk]
        constructor
        · unfold hGetAll
          have hknt : ¬ hNameEq k name = true := hk
          rw [ite_eq_right hknt]
          exact ih.1
        · intro other hno
          rw [show hGetAll ((k, v) :: hSet rest name value) other =
                (if hNameEq k other = true then
                  v :: hGetAll (hSet rest name value) other
                 else hGetAll (hSet rest name value) other) from rfl]
          rw [show hGetAll ((k, v) :: rest) other =
                (if hNameEq k other = true then
                  v :: hGetAll rest other
                 else hGetAll rest other) from rfl]
          by_cases hko : hNameEq k other = true
          · rw [ite_eq_left hko]
            rw [ite_eq_left hko]
            rw [ih.2 other hno]
          · rw [ite_eq_right hko]
            rw [ite_eq_right hko]
            rw [ih.2 other hno]

theorem moreF_hGetStr_set_self (hs : Hdrs) (name value : Str) :
    hGetStr (hSet hs name value) name = value := by
  unfold hGetStr
  rw [(moreF_hGetAll_set_laws hs name value).1]

theorem moreF_hGetStr_remove_self (hs : Hdrs) (name : Str) :
    hGetStr (hRemove hs name) name = [] := by
  unfold hGetStr
  rw [(moreF_hGetAll_remove_laws hs name).1]


-- ===========================================================================
-- Request serialization: Host, Content-Length, Connection and framing
-- ===========================================================================

structure SerReq where
  method : Str
  proto : Str
  host : Str
  urlHost : Str
  urlPort : Nat
  body : Bytes
  headers : Hdrs

def bodylessMethod (method : Str) : Bool :=
  method == lit "GET" || method == lit "HEAD" || method == lit "DELETE" ||
  method == lit "CONNECT" || method == lit "OPTIONS" || method == lit "TRACE"

def requestHostValue (r : SerReq) : Str :=
  if r.host ≠ [] then r.host
  else if r.urlPort > 0 then
    r.urlHost ++ lit ":" ++ natStr r.urlPort
  else r.urlHost

def prepareHostHeaders (r : SerReq) : Hdrs :=
  let hostVal := requestHostValue r
  if hostVal = [] then r.headers else hSet r.headers (lit "Host") hostVal

def needContentLength (method : Str) (body : Bytes) : Bool :=
  (!bodylessMethod method) || (!body.isEmpty)

def prepareContentLengthHeaders (method : Str) (body : Bytes) (hs : Hdrs) : Hdrs :=
  if needContentLength method body = true then
    if hGetAll hs (lit "Content-Length") = [] then
      if hGetAll hs (lit "Transfer-Encoding") = [] then
        hSet hs (lit "Content-Length") (natStr body.length)
      else hs
    else hs
  else hs

def prepareConnectionHeaders (proto : Str) (keepAlive : Bool) (hs : Hdrs) : Hdrs :=
  if hGetAll hs (lit "Connection") = [] then
    if keepAlive && (proto == [] || proto == lit "HTTP/1.1") then hs
    else hSet hs (lit "Connection") (if keepAlive then lit "keep-alive" else lit "close")
  else hs

def prepareRequestHeaders (r : SerReq) (keepAlive : Bool) : Hdrs :=
  prepareConnectionHeaders r.proto keepAlive
    (prepareContentLengthHeaders r.method r.body (prepareHostHeaders r))

def serializeRequestWith
    (validMethod : Str → Bool)
    (target : Bool → Str)
    (validate : Hdrs → Except Str Unit)
    (r : SerReq) (absoluteForm keepAlive : Bool) : Except Str Bytes :=
  if validMethod r.method = true then
    let hs := prepareRequestHeaders r keepAlive
    match validate hs with
    | .error e => .error e
    | .ok _ =>
        let proto := if r.proto = [] then lit "HTTP/1.1" else r.proto
        .ok (r.method ++ [32] ++ target absoluteForm ++ [32] ++ proto ++ crlf ++
             renderHeaders hs ++ crlf ++ r.body)
  else .error invalidMethodError

theorem nethttp_requestHostHeader_laws (r : SerReq) :
    (r.host ≠ [] → requestHostValue r = r.host) ∧
    (r.host = [] → r.urlPort = 0 → requestHostValue r = r.urlHost) ∧
    (r.host = [] → r.urlPort > 0 →
      requestHostValue r = r.urlHost ++ lit ":" ++ natStr r.urlPort) ∧
    (r.host = [] → r.urlHost = [] → r.urlPort = 0 → requestHostValue r = []) ∧
    (requestHostValue r ≠ [] →
      hGetAll (prepareHostHeaders r) (lit "Host") = [requestHostValue r]) ∧
    (requestHostValue r = [] →
      hGetAll (prepareHostHeaders r) (lit "Host") =
        hGetAll r.headers (lit "Host")) := by
  constructor
  · intro hh
    unfold requestHostValue
    rw [ite_eq_left hh]
  constructor
  · intro hh hp
    unfold requestHostValue
    have hn : ¬ r.host ≠ [] := by rw [hh]; simp
    have hnp : ¬ r.urlPort > 0 := by omega
    rw [ite_eq_right hn]
    rw [ite_eq_right hnp]
  constructor
  · intro hh hp
    unfold requestHostValue
    have hn : ¬ r.host ≠ [] := by rw [hh]; simp
    rw [ite_eq_right hn]
    rw [ite_eq_left hp]
  constructor
  · intro hh hu hp
    have hp0 : r.urlPort = 0 := hp
    have h1 := (show r.host = [] → r.urlPort = 0 → requestHostValue r = r.urlHost from fun hh' hp' => by
      unfold requestHostValue
      have hn : ¬ r.host ≠ [] := by rw [hh']; simp
      have hnp : ¬ r.urlPort > 0 := by omega
      rw [ite_eq_right hn]
      rw [ite_eq_right hnp]) hh hp0
    rw [h1, hu]
  constructor
  · intro hv
    unfold prepareHostHeaders
    have hne : ¬ requestHostValue r = [] := hv
    rw [ite_eq_right hne]
    rw [(moreF_hGetAll_set_laws r.headers (lit "Host") (requestHostValue r)).1]
  · intro hv
    unfold prepareHostHeaders
    rw [ite_eq_left hv]

theorem nethttp_prepareRequestHeaders_contentLength_laws
    (method : Str) (body : Bytes) (hs : Hdrs) :
    (bodylessMethod method = true → body = [] →
      needContentLength method body = false) ∧
    (needContentLength method body = false →
      prepareContentLengthHeaders method body hs = hs) ∧
    (needContentLength method body = true →
      hGetAll hs (lit "Content-Length") = [] →
      hGetAll hs (lit "Transfer-Encoding") = [] →
      hGetAll (prepareContentLengthHeaders method body hs) (lit "Content-Length") =
        [natStr body.length]) ∧
    (needContentLength method body = true →
      hGetAll hs (lit "Content-Length") ≠ [] →
      prepareContentLengthHeaders method body hs = hs) ∧
    (needContentLength method body = true →
      hGetAll hs (lit "Content-Length") = [] →
      hGetAll hs (lit "Transfer-Encoding") ≠ [] →
      prepareContentLengthHeaders method body hs = hs) := by
  constructor
  · intro hb hbody
    unfold needContentLength
    rw [hb]
    rw [hbody]
    rfl
  constructor
  · intro hneed
    unfold prepareContentLengthHeaders
    rw [ite_eq_right]
    intro h; rw [hneed] at h; simp at h
  constructor
  · intro hneed hcl hte
    unfold prepareContentLengthHeaders
    rw [ite_eq_left hneed]
    rw [ite_eq_left hcl]
    rw [ite_eq_left hte]
    exact (moreF_hGetAll_set_laws hs (lit "Content-Length") (natStr body.length)).1
  constructor
  · intro hneed hcl
    unfold prepareContentLengthHeaders
    rw [ite_eq_left hneed]
    have hncl : ¬ hGetAll hs (lit "Content-Length") = [] := hcl
    rw [ite_eq_right hncl]
  · intro hneed hcl hte
    unfold prepareContentLengthHeaders
    rw [ite_eq_left hneed]
    rw [ite_eq_left hcl]
    have hnte : ¬ hGetAll hs (lit "Transfer-Encoding") = [] := hte
    rw [ite_eq_right hnte]

theorem nethttp_prepareRequestHeaders_connection_laws
    (proto : Str) (keepAlive : Bool) (hs : Hdrs) :
    (hGetAll hs (lit "Connection") ≠ [] →
      prepareConnectionHeaders proto keepAlive hs = hs) ∧
    (hGetAll hs (lit "Connection") = [] →
      keepAlive = false →
      hGetAll (prepareConnectionHeaders proto keepAlive hs) (lit "Connection") =
        [lit "close"]) ∧
    (hGetAll hs (lit "Connection") = [] →
      keepAlive = true →
      (proto = [] ∨ proto = lit "HTTP/1.1") →
      prepareConnectionHeaders proto keepAlive hs = hs) ∧
    (hGetAll hs (lit "Connection") = [] →
      keepAlive = true →
      proto ≠ [] →
      proto ≠ lit "HTTP/1.1" →
      hGetAll (prepareConnectionHeaders proto keepAlive hs) (lit "Connection") =
        [lit "keep-alive"]) := by
  constructor
  · intro hex
    unfold prepareConnectionHeaders
    have hn : ¬ hGetAll hs (lit "Connection") = [] := hex
    rw [ite_eq_right hn]
  constructor
  · intro hem hka
    unfold prepareConnectionHeaders
    rw [ite_eq_left hem]
    have hcond : ¬ (keepAlive && (proto == [] || proto == lit "HTTP/1.1")) = true := by
      rw [hka]
      simp
    rw [ite_eq_right hcond]
    rw [hka]
    exact (moreF_hGetAll_set_laws hs (lit "Connection") (lit "close")).1
  constructor
  · intro hem hka hproto
    unfold prepareConnectionHeaders
    rw [ite_eq_left hem]
    have hcond : (keepAlive && (proto == [] || proto == lit "HTTP/1.1")) = true := by
      rw [hka]
      rcases hproto with hp | hp
      · rw [hp]
        decide
      · rw [hp]
        decide
    rw [ite_eq_left hcond]
  · intro hem hka hne0 hne1
    unfold prepareConnectionHeaders
    rw [ite_eq_left hem]
    have hcond : ¬ (keepAlive && (proto == [] || proto == lit "HTTP/1.1")) = true := by
      rw [hka]
      have h0 : ¬ (proto == []) = true := by
        intro ht
        exact hne0 (beq_iff_eq.mp ht)
      have h1 : ¬ (proto == lit "HTTP/1.1") = true := by
        intro ht
        exact hne1 (beq_iff_eq.mp ht)
      simp [h0, h1]
    rw [ite_eq_right hcond]
    rw [hka]
    exact (moreF_hGetAll_set_laws hs (lit "Connection") (lit "keep-alive")).1

theorem nethttp_serializeRequest_invalidMethod
    (validMethod : Str → Bool) (target : Bool → Str)
    (validate : Hdrs → Except Str Unit) (r : SerReq)
    (absoluteForm keepAlive : Bool) (h : validMethod r.method = false) :
    serializeRequestWith validMethod target validate r absoluteForm keepAlive =
      .error invalidMethodError := by
  unfold serializeRequestWith
  have hnt : ¬ validMethod r.method = true := by
    rw [h]
    simp
  rw [ite_eq_right hnt]

theorem nethttp_serializeRequest_output_laws
    (validMethod : Str → Bool) (target : Bool → Str)
    (validate : Hdrs → Except Str Unit) (r : SerReq)
    (absoluteForm keepAlive : Bool) :
    (validMethod r.method = true →
      validate (prepareRequestHeaders r keepAlive) = .ok () →
      serializeRequestWith validMethod target validate r absoluteForm keepAlive =
        .ok (r.method ++ [32] ++ target absoluteForm ++ [32] ++
          (if r.proto = [] then lit "HTTP/1.1" else r.proto) ++ crlf ++
          renderHeaders (prepareRequestHeaders r keepAlive) ++ crlf ++ r.body)) ∧
    (validMethod r.method = true →
      ∀ e, validate (prepareRequestHeaders r keepAlive) = .error e →
      serializeRequestWith validMethod target validate r absoluteForm keepAlive =
        .error e) := by
  constructor
  · intro hv hval
    unfold serializeRequestWith
    rw [ite_eq_left hv]
    dsimp only
    rw [hval]
  · intro hv e herr
    unfold serializeRequestWith
    rw [ite_eq_left hv]
    dsimp only
    rw [herr]


-- ===========================================================================
-- Response serialization: HTTP/1.0 status-line rewrite
-- ===========================================================================

def serializeResponseWith
    (toText : Bytes → Except Str Str)
    (fromText : Str → Bytes)
    (serialized : Except Str Bytes)
    (protoMajor protoMinor : Nat) : Except Str Bytes :=
  match serialized with
  | .error e => .error e
  | .ok data =>
      if protoMajor = 1 ∧ protoMinor = 0 then
        match toText data with
        | .error _ => .ok data
        | .ok text =>
            if strPrefix (lit "HTTP/1.1 ") text = true then
              .ok (fromText (lit "HTTP/1.0 " ++ text.drop 9))
            else .ok data
      else .ok data

theorem nethttp_serializeResponse_http10_rewrite
    (toText : Bytes → Except Str Str) (fromText : Str → Bytes)
    (data : Bytes) (text : Str) (protoMajor protoMinor : Nat)
    (hmaj : protoMajor = 1) (hmin : protoMinor = 0)
    (htext : toText data = .ok text)
    (hpre : strPrefix (lit "HTTP/1.1 ") text = true) :
    serializeResponseWith toText fromText (.ok data) protoMajor protoMinor =
      .ok (fromText (lit "HTTP/1.0 " ++ text.drop 9)) := by
  unfold serializeResponseWith
  dsimp only
  have hcond : protoMajor = 1 ∧ protoMinor = 0 := ⟨hmaj, hmin⟩
  rw [ite_eq_left hcond]
  rw [htext]
  dsimp only
  rw [ite_eq_left hpre]

theorem nethttp_serializeResponse_unchanged_laws
    (toText : Bytes → Except Str Str) (fromText : Str → Bytes)
    (protoMajor protoMinor : Nat) :
    (∀ e : Str,
      serializeResponseWith toText fromText (.error e) protoMajor protoMinor =
        .error e) ∧
    ((protoMajor ≠ 1 ∨ protoMinor ≠ 0) → ∀ data : Bytes,
      serializeResponseWith toText fromText (.ok data) protoMajor protoMinor =
        .ok data) ∧
    (protoMajor = 1 → protoMinor = 0 → ∀ data : Bytes, ∀ text : Str,
      toText data = .ok text →
      strPrefix (lit "HTTP/1.1 ") text = false →
      serializeResponseWith toText fromText (.ok data) protoMajor protoMinor =
        .ok data) ∧
    (protoMajor = 1 → protoMinor = 0 → ∀ data : Bytes, ∀ e : Str,
      toText data = .error e →
      serializeResponseWith toText fromText (.ok data) protoMajor protoMinor =
        .ok data) := by
  constructor
  · intro e
    unfold serializeResponseWith
    rfl
  constructor
  · intro hne data
    unfold serializeResponseWith
    dsimp only
    have hcond : ¬ (protoMajor = 1 ∧ protoMinor = 0) := by
      intro h
      rcases h with ⟨h1, h2⟩
      rcases hne with h1' | h2'
      · exact h1' h1
      · exact h2' h2
    rw [ite_eq_right hcond]
  constructor
  · intro hmaj hmin data text htext hpre
    unfold serializeResponseWith
    dsimp only
    have hcond : protoMajor = 1 ∧ protoMinor = 0 := ⟨hmaj, hmin⟩
    rw [ite_eq_left hcond]
    rw [htext]
    dsimp only
    have hnt : ¬ strPrefix (lit "HTTP/1.1 ") text = true := by
      rw [hpre]
      simp
    rw [ite_eq_right hnt]
  · intro hmaj hmin data e hdec
    unfold serializeResponseWith
    dsimp only
    have hcond : protoMajor = 1 ∧ protoMinor = 0 := ⟨hmaj, hmin⟩
    rw [ite_eq_left hcond]
    rw [hdec]


-- ===========================================================================
-- Response writer header decisions (nethttp_writer_header_bytes)
-- ===========================================================================

def writerBodyAllowed (code : Nat) : Bool :=
  !((decide (100 ≤ code ∧ code < 200)) || (code == 204) || (code == 304))

structure WriterState where
  statusCode : Nat
  headOnly : Bool
  http10 : Bool
  flushed : Bool
  closeAfter : Bool
  body : Bytes
  header : Hdrs

def writerDateHeaders (dateValue : Str) (hs : Hdrs) : Hdrs :=
  if hGetAll hs (lit "Date") = [] then
    hSet hs (lit "Date") dateValue
  else hs

def writerFramingHeaders (chunked : Bool) (w : WriterState) (hs : Hdrs) : Hdrs :=
  let bodyAllowed := writerBodyAllowed w.statusCode
  let sendChunked := chunked && bodyAllowed && !w.headOnly
  if bodyAllowed = false then
    hRemove (hRemove hs (lit "Transfer-Encoding")) (lit "Content-Length")
  else if sendChunked = true then
    hSet (hRemove hs (lit "Content-Length")) (lit "Transfer-Encoding") (lit "chunked")
  else if (w.http10 = true ∧ w.flushed = true) then
    hRemove hs (lit "Content-Length")
  else if hGetAll hs (lit "Content-Length") = [] then
    hSet hs (lit "Content-Length") (natStr w.body.length)
  else hs

def writerConnectionHeaders
    (tokPresent : Hdrs → Str → Str → Bool) (w : WriterState) (hs : Hdrs) : Hdrs :=
  if w.closeAfter = true then
    if tokPresent hs (lit "Connection") (lit "close") = true then hs
    else hSet hs (lit "Connection") (lit "close")
  else if w.http10 = true then
    if tokPresent hs (lit "Connection") (lit "keep-alive") = true then hs
    else hSet hs (lit "Connection") (lit "keep-alive")
  else hs

def writerHeaderModel
    (tokPresent : Hdrs → Str → Str → Bool)
    (dateValue : Str)
    (statusLineFor : Nat → Str)
    (chunked : Bool) (w : WriterState) : Hdrs × Bytes :=
  let hs1 := writerDateHeaders dateValue w.header
  let hs2 := writerFramingHeaders chunked w hs1
  let hs3 := writerConnectionHeaders tokPresent w hs2
  (hs3, statusLineFor w.statusCode ++ renderHeaders hs3 ++ crlf)

theorem moreF_writerDateHeaders_preserves_other
    (dateValue : Str) (hs : Hdrs) (name : Str)
    (hne : hNameEq (lit "Date") name = false) :
    hGetAll (writerDateHeaders dateValue hs) name = hGetAll hs name := by
  unfold writerDateHeaders
  by_cases h : hGetAll hs (lit "Date") = []
  · rw [ite_eq_left h]
    exact (moreF_hGetAll_set_laws hs (lit "Date") dateValue).2 name hne
  · rw [ite_eq_right h]

theorem moreF_writerFramingHeaders_preserves_date
    (chunked : Bool) (w : WriterState) (hs : Hdrs) :
    hGetAll (writerFramingHeaders chunked w hs) (lit "Date") =
      hGetAll hs (lit "Date") := by
  unfold writerFramingHeaders
  have hneTE : hNameEq (lit "Transfer-Encoding") (lit "Date") = false := by decide
  have hneCL : hNameEq (lit "Content-Length") (lit "Date") = false := by decide
  by_cases hba : writerBodyAllowed w.statusCode = false
  · rw [ite_eq_left hba]
    rw [show hRemove (hRemove hs (lit "Transfer-Encoding")) (lit "Content-Length") =
          hRemove (hRemove hs (lit "Transfer-Encoding")) (lit "Content-Length") from rfl]
    rw [(moreF_hGetAll_remove_laws (hRemove hs (lit "Transfer-Encoding")) (lit "Content-Length")).2 (lit "Date") hneCL]
    rw [(moreF_hGetAll_remove_laws hs (lit "Transfer-Encoding")).2 (lit "Date") hneTE]
  · rw [ite_eq_right hba]
    have hbat : writerBodyAllowed w.statusCode = true := by
      cases hv : writerBodyAllowed w.statusCode <;> simp_all
    have hsend : (chunked && writerBodyAllowed w.statusCode && !w.headOnly) = true →
        (chunked && writerBodyAllowed w.statusCode && !w.headOnly) = true := fun h => h
    by_cases hch : (chunked && writerBodyAllowed w.statusCode && !w.headOnly) = true
    · rw [ite_eq_left hch]
      rw [(moreF_hGetAll_set_laws (hRemove hs (lit "Content-Length"))
            (lit "Transfer-Encoding") (lit "chunked")).2 (lit "Date") hneTE]
      rw [(moreF_hGetAll_remove_laws hs (lit "Content-Length")).2 (lit "Date") hneCL]
    · rw [ite_eq_right hch]
      by_cases hhf : (w.http10 = true ∧ w.flushed = true)
      · rw [ite_eq_left hhf]
        rw [(moreF_hGetAll_remove_laws hs (lit "Content-Length")).2 (lit "Date") hneCL]
      · rw [ite_eq_right hhf]
        by_cases hcl : hGetAll hs (lit "Content-Length") = []
        · rw [ite_eq_left hcl]
          rw [(moreF_hGetAll_set_laws hs (lit "Content-Length") (natStr w.body.length)).2
                (lit "Date") hneCL]
        · rw [ite_eq_right hcl]

theorem moreF_writerConnectionHeaders_preserves_other
    (tokPresent : Hdrs → Str → Str → Bool) (w : WriterState) (hs : Hdrs) (name : Str)
    (hne : hNameEq (lit "Connection") name = false) :
    hGetAll (writerConnectionHeaders tokPresent w hs) name = hGetAll hs name := by
  unfold writerConnectionHeaders
  by_cases hc : w.closeAfter = true
  · rw [ite_eq_left hc]
    by_cases ht : tokPresent hs (lit "Connection") (lit "close") = true
    · rw [ite_eq_left ht]
    · rw [ite_eq_right ht]
      exact (moreF_hGetAll_set_laws hs (lit "Connection") (lit "close")).2 name hne
  · rw [ite_eq_right hc]
    by_cases h10 : w.http10 = true
    · rw [ite_eq_left h10]
      by_cases ht : tokPresent hs (lit "Connection") (lit "keep-alive") = true
      · rw [ite_eq_left ht]
      · rw [ite_eq_right ht]
        exact (moreF_hGetAll_set_laws hs (lit "Connection") (lit "keep-alive")).2 name hne
    · rw [ite_eq_right h10]

theorem nethttp_writerHeaders_date_laws
    (tokPresent : Hdrs → Str → Str → Bool) (dateValue : Str)
    (statusLineFor : Nat → Str) (chunked : Bool) (w : WriterState) :
    (hGetAll w.header (lit "Date") = [] →
      hGetAll (writerHeaderModel tokPresent dateValue statusLineFor chunked w).1
        (lit "Date") = [dateValue]) ∧
    (hGetAll w.header (lit "Date") ≠ [] →
      hGetAll (writerHeaderModel tokPresent dateValue statusLineFor chunked w).1
        (lit "Date") = hGetAll w.header (lit "Date")) := by
  have hcpres := moreF_writerConnectionHeaders_preserves_other tokPresent w
  have hfpres := moreF_writerFramingHeaders_preserves_date chunked w
  have hneCD : hNameEq (lit "Connection") (lit "Date") = false := by decide
  constructor
  · intro hdate
    unfold writerHeaderModel
    dsimp only
    have hs1 : hGetAll (writerDateHeaders dateValue w.header) (lit "Date") = [dateValue] := by
      unfold writerDateHeaders
      rw [ite_eq_left hdate]
      exact (moreF_hGetAll_set_laws w.header (lit "Date") dateValue).1
    rw [hcpres (writerFramingHeaders chunked w (writerDateHeaders dateValue w.header))
          (lit "Date") hneCD]
    rw [hfpres (writerDateHeaders dateValue w.header)]
    exact hs1
  · intro hdate
    unfold writerHeaderModel
    dsimp only
    have hs1 : hGetAll (writerDateHeaders dateValue w.header) (lit "Date") =
        hGetAll w.header (lit "Date") := by
      unfold writerDateHeaders
      have hne : ¬ hGetAll w.header (lit "Date") = [] := hdate
      rw [ite_eq_right hne]
    rw [hcpres (writerFramingHeaders chunked w (writerDateHeaders dateValue w.header))
          (lit "Date") hneCD]
    rw [hfpres (writerDateHeaders dateValue w.header)]
    exact hs1

theorem nethttp_writerHeaders_bodyless_removesFraming
    (tokPresent : Hdrs → Str → Str → Bool) (dateValue : Str)
    (statusLineFor : Nat → Str) (chunked : Bool) (w : WriterState)
    (hbodyless : writerBodyAllowed w.statusCode = false) :
    hGetAll (writerHeaderModel tokPresent dateValue statusLineFor chunked w).1
        (lit "Transfer-Encoding") = [] ∧
    hGetAll (writerHeaderModel tokPresent dateValue statusLineFor chunked w).1
        (lit "Content-Length") = [] := by
  have hneDTE : hNameEq (lit "Date") (lit "Transfer-Encoding") = false := by decide
  have hneDCL : hNameEq (lit "Date") (lit "Content-Length") = false := by decide
  have hneCTE : hNameEq (lit "Connection") (lit "Transfer-Encoding") = false := by decide
  have hneCCL : hNameEq (lit "Connection") (lit "Content-Length") = false := by decide
  have hneCLTE : hNameEq (lit "Content-Length") (lit "Transfer-Encoding") = false := by decide
  have hneTECL : hNameEq (lit "Transfer-Encoding") (lit "Content-Length") = false := by decide
  have hcpres := moreF_writerConnectionHeaders_preserves_other tokPresent w
  let hs1 := writerDateHeaders dateValue w.header
  have hcl1 : hGetAll hs1 (lit "Content-Length") = hGetAll w.header (lit "Content-Length") :=
    moreF_writerDateHeaders_preserves_other dateValue w.header (lit "Content-Length") hneDCL
  have hte1 : hGetAll hs1 (lit "Transfer-Encoding") =
      hGetAll w.header (lit "Transfer-Encoding") :=
    moreF_writerDateHeaders_preserves_other dateValue w.header (lit "Transfer-Encoding") hneDTE
  have hframe : writerFramingHeaders chunked w hs1 =
      hRemove (hRemove hs1 (lit "Transfer-Encoding")) (lit "Content-Length") := by
    unfold writerFramingHeaders
    rw [ite_eq_left hbodyless]
  unfold writerHeaderModel
  dsimp only
  rw [hframe]
  constructor
  · rw [hcpres (hRemove (hRemove hs1 (lit "Transfer-Encoding")) (lit "Content-Length"))
          (lit "Transfer-Encoding") hneCTE]
    rw [(moreF_hGetAll_remove_laws (hRemove hs1 (lit "Transfer-Encoding")) (lit "Content-Length")).2
          (lit "Transfer-Encoding") hneCLTE]
    rw [(moreF_hGetAll_remove_laws hs1 (lit "Transfer-Encoding")).1]
  · rw [hcpres (hRemove (hRemove hs1 (lit "Transfer-Encoding")) (lit "Content-Length"))
          (lit "Content-Length") hneCCL]
    rw [(moreF_hGetAll_remove_laws (hRemove hs1 (lit "Transfer-Encoding")) (lit "Content-Length")).1]

theorem nethttp_writerHeaders_chunked_setsTeRemovesCl
    (tokPresent : Hdrs → Str → Str → Bool) (dateValue : Str)
    (statusLineFor : Nat → Str) (w : WriterState)
    (hbody : writerBodyAllowed w.statusCode = true)
    (hhead : w.headOnly = false) :
    hGetAll (writerHeaderModel tokPresent dateValue statusLineFor true w).1
        (lit "Transfer-Encoding") = [lit "chunked"] ∧
    hGetAll (writerHeaderModel tokPresent dateValue statusLineFor true w).1
        (lit "Content-Length") = [] := by
  have hneCTE : hNameEq (lit "Connection") (lit "Transfer-Encoding") = false := by decide
  have hneCCL : hNameEq (lit "Connection") (lit "Content-Length") = false := by decide
  have hneTECL : hNameEq (lit "Transfer-Encoding") (lit "Content-Length") = false := by decide
  have hcpres := moreF_writerConnectionHeaders_preserves_other tokPresent w
  let hs1 := writerDateHeaders dateValue w.header
  have hsend : (true && writerBodyAllowed w.statusCode && !w.headOnly) = true := by
    rw [hbody, hhead]
    decide
  have hframe : writerFramingHeaders true w hs1 =
      hSet (hRemove hs1 (lit "Content-Length")) (lit "Transfer-Encoding") (lit "chunked") := by
    unfold writerFramingHeaders
    have hnt : ¬ writerBodyAllowed w.statusCode = false := by
      rw [hbody]; simp
    rw [ite_eq_right hnt]
    rw [ite_eq_left hsend]
  unfold writerHeaderModel
  dsimp only
  rw [hframe]
  constructor
  · rw [hcpres (hSet (hRemove hs1 (lit "Content-Length"))
        (lit "Transfer-Encoding") (lit "chunked")) (lit "Transfer-Encoding") hneCTE]
    exact (moreF_hGetAll_set_laws (hRemove hs1 (lit "Content-Length"))
      (lit "Transfer-Encoding") (lit "chunked")).1
  · rw [hcpres (hSet (hRemove hs1 (lit "Content-Length"))
        (lit "Transfer-Encoding") (lit "chunked")) (lit "Content-Length") hneCCL]
    rw [(moreF_hGetAll_set_laws (hRemove hs1 (lit "Content-Length"))
          (lit "Transfer-Encoding") (lit "chunked")).2 (lit "Content-Length") hneTECL]
    rw [(moreF_hGetAll_remove_laws hs1 (lit "Content-Length")).1]

theorem nethttp_writerHeaders_headDisablesChunked
    (tokPresent : Hdrs → Str → Str → Bool) (dateValue : Str)
    (statusLineFor : Nat → Str) (w : WriterState)
    (hbody : writerBodyAllowed w.statusCode = true)
    (hhead : w.headOnly = true)
    (hnotflush : ¬ (w.http10 = true ∧ w.flushed = true))
    (hcl : hGetAll w.header (lit "Content-Length") = []) :
    hGetAll (writerHeaderModel tokPresent dateValue statusLineFor true w).1
        (lit "Content-Length") = [natStr w.body.length] := by
  have hneDCL : hNameEq (lit "Date") (lit "Content-Length") = false := by decide
  have hneCCL : hNameEq (lit "Connection") (lit "Content-Length") = false := by decide
  have hcpres := moreF_writerConnectionHeaders_preserves_other tokPresent w
  let hs1 := writerDateHeaders dateValue w.header
  have hcl1 : hGetAll hs1 (lit "Content-Length") = [] := by
    rw [moreF_writerDateHeaders_preserves_other dateValue w.header (lit "Content-Length") hneDCL]
    exact hcl
  have hsend : ¬ (true && writerBodyAllowed w.statusCode && !w.headOnly) = true := by
    rw [hbody, hhead]
    decide
  have hframe : writerFramingHeaders true w hs1 =
      hSet hs1 (lit "Content-Length") (natStr w.body.length) := by
    unfold writerFramingHeaders
    have hnt : ¬ writerBodyAllowed w.statusCode = false := by
      rw [hbody]; simp
    rw [ite_eq_right hnt]
    rw [ite_eq_right hsend]
    by_cases hhf : (w.http10 = true ∧ w.flushed = true)
    · exact absurd hhf hnotflush
    · rw [ite_eq_right hhf]
      rw [ite_eq_left hcl1]
  unfold writerHeaderModel
  dsimp only
  rw [hframe]
  rw [hcpres (hSet hs1 (lit "Content-Length") (natStr w.body.length))
        (lit "Content-Length") hneCCL]
  exact (moreF_hGetAll_set_laws hs1 (lit "Content-Length") (natStr w.body.length)).1

theorem nethttp_writerHeaders_http10FlushedRemovesCl
    (tokPresent : Hdrs → Str → Str → Bool) (dateValue : Str)
    (statusLineFor : Nat → Str) (chunked : Bool) (w : WriterState)
    (hbody : writerBodyAllowed w.statusCode = true)
    (hnochunk : ¬ (chunked = true ∧ w.headOnly = false))
    (h10 : w.http10 = true) (hfl : w.flushed = true) :
    hGetAll (writerHeaderModel tokPresent dateValue statusLineFor chunked w).1
        (lit "Content-Length") = [] := by
  have hneCCL : hNameEq (lit "Connection") (lit "Content-Length") = false := by decide
  have hcpres := moreF_writerConnectionHeaders_preserves_other tokPresent w
  let hs1 := writerDateHeaders dateValue w.header
  have hsend : ¬ (chunked && writerBodyAllowed w.statusCode && !w.headOnly) = true := by
    intro hsend_t
    apply hnochunk
    constructor
    · by_cases hc : chunked = true
      · exact hc
      · have hcf : chunked = false := by cases hv : chunked <;> simp_all
        rw [hcf] at hsend_t
        simp at hsend_t
    · by_cases hh : w.headOnly = false
      · exact hh
      · have hht : w.headOnly = true := by cases hv : w.headOnly <;> simp_all
        rw [hht] at hsend_t
        simp at hsend_t
  have hframe : writerFramingHeaders chunked w hs1 =
      hRemove hs1 (lit "Content-Length") := by
    unfold writerFramingHeaders
    have hnt : ¬ writerBodyAllowed w.statusCode = false := by
      rw [hbody]; simp
    rw [ite_eq_right hnt]
    rw [ite_eq_right hsend]
    have hhf : (w.http10 = true ∧ w.flushed = true) := ⟨h10, hfl⟩
    rw [ite_eq_left hhf]
  unfold writerHeaderModel
  dsimp only
  rw [hframe]
  rw [hcpres (hRemove hs1 (lit "Content-Length")) (lit "Content-Length") hneCCL]
  exact (moreF_hGetAll_remove_laws hs1 (lit "Content-Length")).1

theorem nethttp_writerHeaders_contentLength_laws
    (tokPresent : Hdrs → Str → Str → Bool) (dateValue : Str)
    (statusLineFor : Nat → Str) (chunked : Bool) (w : WriterState)
    (hbody : writerBodyAllowed w.statusCode = true)
    (hnochunk : ¬ (chunked = true ∧ w.headOnly = false))
    (hnoflush : ¬ (w.http10 = true ∧ w.flushed = true)) :
    (hGetAll w.header (lit "Content-Length") = [] →
      hGetAll (writerHeaderModel tokPresent dateValue statusLineFor chunked w).1
        (lit "Content-Length") = [natStr w.body.length]) ∧
    (hGetAll w.header (lit "Content-Length") ≠ [] →
      hGetAll (writerHeaderModel tokPresent dateValue statusLineFor chunked w).1
        (lit "Content-Length") = hGetAll w.header (lit "Content-Length")) := by
  have hneDCL : hNameEq (lit "Date") (lit "Content-Length") = false := by decide
  have hneCCL : hNameEq (lit "Connection") (lit "Content-Length") = false := by decide
  have hcpres := moreF_writerConnectionHeaders_preserves_other tokPresent w
  let hs1 := writerDateHeaders dateValue w.header
  have hcl1 : hGetAll hs1 (lit "Content-Length") =
      hGetAll w.header (lit "Content-Length") :=
    moreF_writerDateHeaders_preserves_other dateValue w.header (lit "Content-Length") hneDCL
  have hsend : ¬ (chunked && writerBodyAllowed w.statusCode && !w.headOnly) = true := by
    intro hsend_t
    apply hnochunk
    constructor
    · by_cases hc : chunked = true
      · exact hc
      · have hcf : chunked = false := by cases hv : chunked <;> simp_all
        rw [hcf] at hsend_t
        simp at hsend_t
    · by_cases hh : w.headOnly = false
      · exact hh
      · have hht : w.headOnly = true := by cases hv : w.headOnly <;> simp_all
        rw [hht] at hsend_t
        simp at hsend_t
  have hhf : ¬ (w.http10 = true ∧ w.flushed = true) := hnoflush
  constructor
  · intro hcl0
    have hframe : writerFramingHeaders chunked w hs1 =
        hSet hs1 (lit "Content-Length") (natStr w.body.length) := by
      unfold writerFramingHeaders
      have hnt : ¬ writerBodyAllowed w.statusCode = false := by
        rw [hbody]; simp
      rw [ite_eq_right hnt]
      rw [ite_eq_right hsend]
      rw [ite_eq_right hhf]
      have hcl10 : hGetAll hs1 (lit "Content-Length") = [] := by
        rw [hcl1]; exact hcl0
      rw [ite_eq_left hcl10]
    unfold writerHeaderModel
    dsimp only
    rw [hframe]
    rw [hcpres (hSet hs1 (lit "Content-Length") (natStr w.body.length))
          (lit "Content-Length") hneCCL]
    exact (moreF_hGetAll_set_laws hs1 (lit "Content-Length") (natStr w.body.length)).1
  · intro hclne
    have hframe : writerFramingHeaders chunked w hs1 = hs1 := by
      unfold writerFramingHeaders
      have hnt : ¬ writerBodyAllowed w.statusCode = false := by
        rw [hbody]; simp
      rw [ite_eq_right hnt]
      rw [ite_eq_right hsend]
      rw [ite_eq_right hhf]
      have hcl10 : hGetAll hs1 (lit "Content-Length") ≠ [] := by
        rw [hcl1]; exact hclne
      have hncl : ¬ hGetAll hs1 (lit "Content-Length") = [] := hcl10
      rw [ite_eq_right hncl]
    unfold writerHeaderModel
    dsimp only
    rw [hframe]
    rw [hcpres hs1 (lit "Content-Length") hneCCL]
    exact hcl1

theorem nethttp_writerHeaders_closeAfter_laws
    (tokPresent : Hdrs → Str → Str → Bool) (w : WriterState) (hs : Hdrs)
    (hclose : w.closeAfter = true) :
    (tokPresent hs (lit "Connection") (lit "close") = false →
      hGetAll (writerConnectionHeaders tokPresent w hs) (lit "Connection") =
        [lit "close"]) ∧
    (tokPresent hs (lit "Connection") (lit "close") = true →
      writerConnectionHeaders tokPresent w hs = hs) := by
  constructor
  · intro htok
    unfold writerConnectionHeaders
    rw [ite_eq_left hclose]
    have hnt : ¬ tokPresent hs (lit "Connection") (lit "close") = true := by
      rw [htok]; simp
    rw [ite_eq_right hnt]
    exact (moreF_hGetAll_set_laws hs (lit "Connection") (lit "close")).1
  · intro htok
    unfold writerConnectionHeaders
    rw [ite_eq_left hclose]
    rw [ite_eq_left htok]

theorem nethttp_writerHeaders_http10KeepAlive_laws
    (tokPresent : Hdrs → Str → Str → Bool) (w : WriterState) (hs : Hdrs)
    (hclose : w.closeAfter = false) (h10 : w.http10 = true) :
    (tokPresent hs (lit "Connection") (lit "keep-alive") = false →
      hGetAll (writerConnectionHeaders tokPresent w hs) (lit "Connection") =
        [lit "keep-alive"]) ∧
    (tokPresent hs (lit "Connection") (lit "keep-alive") = true →
      writerConnectionHeaders tokPresent w hs = hs) := by
  constructor
  · intro htok
    unfold writerConnectionHeaders
    have hnc : ¬ w.closeAfter = true := by rw [hclose]; simp
    rw [ite_eq_right hnc]
    rw [ite_eq_left h10]
    have hnt : ¬ tokPresent hs (lit "Connection") (lit "keep-alive") = true := by
      rw [htok]; simp
    rw [ite_eq_right hnt]
    exact (moreF_hGetAll_set_laws hs (lit "Connection") (lit "keep-alive")).1
  · intro htok
    unfold writerConnectionHeaders
    have hnc : ¬ w.closeAfter = true := by rw [hclose]; simp
    rw [ite_eq_right hnc]
    rw [ite_eq_left h10]
    rw [ite_eq_left htok]

theorem nethttp_writerHeaders_http11PreservesConnection
    (tokPresent : Hdrs → Str → Str → Bool) (w : WriterState) (hs : Hdrs)
    (hclose : w.closeAfter = false) (hnot10 : w.http10 = false) :
    writerConnectionHeaders tokPresent w hs = hs := by
  unfold writerConnectionHeaders
  have hnc : ¬ w.closeAfter = true := by rw [hclose]; simp
  have hn10 : ¬ w.http10 = true := by rw [hnot10]; simp
  rw [ite_eq_right hnc]
  rw [ite_eq_right hn10]

theorem nethttp_writerHeaders_output_laws
    (tokPresent : Hdrs → Str → Str → Bool) (dateValue : Str)
    (statusLineFor : Nat → Str) (chunked : Bool) (w : WriterState) :
    writerHeaderModel tokPresent dateValue statusLineFor chunked w =
      let hs3 := writerConnectionHeaders tokPresent w
        (writerFramingHeaders chunked w (writerDateHeaders dateValue w.header))
      (hs3, statusLineFor w.statusCode ++ renderHeaders hs3 ++ crlf) := by
  rfl


-- ===========================================================================
-- HTTP date parsing (nethttp_parse_time)
-- ===========================================================================

abbrev DateTime := Nat

def adjustYear (y : Int) : Int :=
  if y < 100 then
    if y ≥ 69 then y + 1900 else y + 2000
  else y

def tryRfc1123
    (trim : Str → Str) (fields : Str → List Str) (parseInt : Str → Option Int)
    (monthNumber : Str → Nat) (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) : Option (Except Str DateTime) :=
  match findChar 44 text with
  | none => none
  | some cpos =>
      let tokens := fields (trim (text.drop (cpos + 1)))
      match tokens with
      | t0 :: t1 :: t2 :: t3 :: _ =>
          match parseInt t0 with
          | none => none
          | some day =>
              let month := monthNumber t1
              match parseInt t2 with
              | none => none
              | some year =>
                  match parseClock t3 with
                  | none => none
                  | some hms =>
                      match hms with
                      | (hour, minute, second) =>
                          if month > 0 then
                            match mkDate year month day hour minute second with
                            | .ok dt => some (.ok dt)
                            | .error e => some (.error e)
                          else none
      | _ => none

def tryRfc850
    (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) : Option (Except Str DateTime) :=
  let tokens := fields text
  match tokens with
  | _ :: t1 :: t2 :: _ =>
      match splitDash t1 with
      | [p0, p1, p2] =>
          match parseInt p0 with
          | none => none
          | some day =>
              let month := monthNumber p1
              match parseInt p2 with
              | none => none
              | some shortYear =>
                  let year := adjustYear shortYear
                  match parseClock t2 with
                  | none => none
                  | some hms =>
                      match hms with
                      | (hour, minute, second) =>
                          if month > 0 then
                            match mkDate year month day hour minute second with
                            | .ok dt => some (.ok dt)
                            | .error e => some (.error e)
                          else none
      | _ => none
  | _ => none

def tryAnsic
    (fields : Str → List Str) (parseInt : Str → Option Int)
    (monthNumber : Str → Nat) (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) : Option (Except Str DateTime) :=
  let tokens := fields text
  match tokens with
  | _ :: t1 :: t2 :: t3 :: t4 :: _ =>
      let month := monthNumber t1
      match parseInt t2 with
      | none => none
      | some day =>
          match parseClock t3 with
          | none => none
          | some hms =>
              match parseInt t4 with
              | none => none
              | some year =>
                  match hms with
                  | (hour, minute, second) =>
                      if month > 0 then
                        match mkDate year month day hour minute second with
                        | .ok dt => some (.ok dt)
                        | .error e => some (.error e)
                      else none
  | _ => none

def parseTimeWith
    (trim : Str → Str) (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) : Except Str DateTime :=
  let trimmed := trim text
  match tryRfc1123 trim fields parseInt monthNumber parseClock mkDate trimmed with
  | some r => r
  | none =>
      match tryRfc850 fields splitDash parseInt monthNumber parseClock mkDate trimmed with
      | some r => r
      | none =>
          match tryAnsic fields parseInt monthNumber parseClock mkDate trimmed with
          | some r => r
          | none => .error invalidTimeError

theorem nethttp_adjustYear_laws :
    (∀ y : Int, y < 69 → adjustYear y = y + 2000) ∧
    (∀ y : Int, 69 ≤ y → y < 100 → adjustYear y = y + 1900) ∧
    (∀ y : Int, 100 ≤ y → adjustYear y = y) := by
  constructor
  · intro y hy
    unfold adjustYear
    have h1 : y < 100 := by omega
    rw [ite_eq_left h1]
    have h2 : ¬ y ≥ 69 := by omega
    rw [ite_eq_right h2]
  constructor
  · intro y h1 h2
    unfold adjustYear
    rw [ite_eq_left h2]
    rw [ite_eq_left h1]
  · intro y h1
    unfold adjustYear
    have h : ¬ y < 100 := by omega
    rw [ite_eq_right h]

theorem nethttp_tryRfc1123_success
    (trim : Str → Str) (fields : Str → List Str) (parseInt : Str → Option Int)
    (monthNumber : Str → Nat) (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (cpos : Nat) (t0 t1 t2 t3 : Str) (rest : List Str)
    (day year : Int) (month hour minute second : Nat) (dt : DateTime)
    (hcomma : findChar 44 text = some cpos)
    (htokens : fields (trim (text.drop (cpos + 1))) = t0 :: t1 :: t2 :: t3 :: rest)
    (hday : parseInt t0 = some day)
    (hmonth : monthNumber t1 = month)
    (hyear : parseInt t2 = some year)
    (hclock : parseClock t3 = some (hour, minute, second))
    (hpos : month > 0)
    (hdate : mkDate year month day hour minute second = .ok dt) :
    tryRfc1123 trim fields parseInt monthNumber parseClock mkDate text =
      some (.ok dt) := by
  unfold tryRfc1123
  rw [hcomma]
  dsimp only
  rw [htokens]
  dsimp only
  rw [hday]
  dsimp only
  rw [hmonth]
  rw [hyear]
  dsimp only
  rw [hclock]
  dsimp only
  rw [ite_eq_left hpos]
  rw [hdate]

theorem nethttp_tryRfc1123_dateError
    (trim : Str → Str) (fields : Str → List Str) (parseInt : Str → Option Int)
    (monthNumber : Str → Nat) (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (cpos : Nat) (t0 t1 t2 t3 : Str) (rest : List Str)
    (day year : Int) (month hour minute second : Nat) (err : Str)
    (hcomma : findChar 44 text = some cpos)
    (htokens : fields (trim (text.drop (cpos + 1))) = t0 :: t1 :: t2 :: t3 :: rest)
    (hday : parseInt t0 = some day)
    (hmonth : monthNumber t1 = month)
    (hyear : parseInt t2 = some year)
    (hclock : parseClock t3 = some (hour, minute, second))
    (hpos : month > 0)
    (hdate : mkDate year month day hour minute second = .error err) :
    tryRfc1123 trim fields parseInt monthNumber parseClock mkDate text =
      some (.error err) := by
  unfold tryRfc1123
  rw [hcomma]
  dsimp only
  rw [htokens]
  dsimp only
  rw [hday]
  dsimp only
  rw [hmonth]
  rw [hyear]
  dsimp only
  rw [hclock]
  dsimp only
  rw [ite_eq_left hpos]
  rw [hdate]

theorem nethttp_tryRfc850_success
    (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (t0 t1 t2 : Str) (rest : List Str) (p0 p1 p2 : Str)
    (day shortYear : Int) (month hour minute second : Nat) (dt : DateTime)
    (htokens : fields text = t0 :: t1 :: t2 :: rest)
    (hsplit : splitDash t1 = [p0, p1, p2])
    (hday : parseInt p0 = some day)
    (hmonth : monthNumber p1 = month)
    (hshort : parseInt p2 = some shortYear)
    (hclock : parseClock t2 = some (hour, minute, second))
    (hpos : month > 0)
    (hdate : mkDate (adjustYear shortYear) month day hour minute second = .ok dt) :
    tryRfc850 fields splitDash parseInt monthNumber parseClock mkDate text =
      some (.ok dt) := by
  unfold tryRfc850
  dsimp only
  rw [htokens]
  dsimp only
  rw [hsplit]
  dsimp only
  rw [hday]
  dsimp only
  rw [hmonth]
  rw [hshort]
  dsimp only
  rw [hclock]
  dsimp only
  rw [ite_eq_left hpos]
  rw [hdate]

theorem nethttp_tryRfc850_dateError
    (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (t0 t1 t2 : Str) (rest : List Str) (p0 p1 p2 : Str)
    (day shortYear : Int) (month hour minute second : Nat) (err : Str)
    (htokens : fields text = t0 :: t1 :: t2 :: rest)
    (hsplit : splitDash t1 = [p0, p1, p2])
    (hday : parseInt p0 = some day)
    (hmonth : monthNumber p1 = month)
    (hshort : parseInt p2 = some shortYear)
    (hclock : parseClock t2 = some (hour, minute, second))
    (hpos : month > 0)
    (hdate : mkDate (adjustYear shortYear) month day hour minute second = .error err) :
    tryRfc850 fields splitDash parseInt monthNumber parseClock mkDate text =
      some (.error err) := by
  unfold tryRfc850
  dsimp only
  rw [htokens]
  dsimp only
  rw [hsplit]
  dsimp only
  rw [hday]
  dsimp only
  rw [hmonth]
  rw [hshort]
  dsimp only
  rw [hclock]
  dsimp only
  rw [ite_eq_left hpos]
  rw [hdate]

theorem nethttp_tryAnsic_success
    (fields : Str → List Str) (parseInt : Str → Option Int)
    (monthNumber : Str → Nat) (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (t0 t1 t2 t3 t4 : Str) (rest : List Str)
    (day year : Int) (month hour minute second : Nat) (dt : DateTime)
    (htokens : fields text = t0 :: t1 :: t2 :: t3 :: t4 :: rest)
    (hmonth : monthNumber t1 = month)
    (hday : parseInt t2 = some day)
    (hclock : parseClock t3 = some (hour, minute, second))
    (hyear : parseInt t4 = some year)
    (hpos : month > 0)
    (hdate : mkDate year month day hour minute second = .ok dt) :
    tryAnsic fields parseInt monthNumber parseClock mkDate text =
      some (.ok dt) := by
  unfold tryAnsic
  dsimp only
  rw [htokens]
  dsimp only
  rw [hmonth]
  rw [hday]
  dsimp only
  rw [hclock]
  dsimp only
  rw [hyear]
  dsimp only
  rw [ite_eq_left hpos]
  rw [hdate]

theorem nethttp_tryAnsic_dateError
    (fields : Str → List Str) (parseInt : Str → Option Int)
    (monthNumber : Str → Nat) (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (t0 t1 t2 t3 t4 : Str) (rest : List Str)
    (day year : Int) (month hour minute second : Nat) (err : Str)
    (htokens : fields text = t0 :: t1 :: t2 :: t3 :: t4 :: rest)
    (hmonth : monthNumber t1 = month)
    (hday : parseInt t2 = some day)
    (hclock : parseClock t3 = some (hour, minute, second))
    (hyear : parseInt t4 = some year)
    (hpos : month > 0)
    (hdate : mkDate year month day hour minute second = .error err) :
    tryAnsic fields parseInt monthNumber parseClock mkDate text =
      some (.error err) := by
  unfold tryAnsic
  dsimp only
  rw [htokens]
  dsimp only
  rw [hmonth]
  rw [hday]
  dsimp only
  rw [hclock]
  dsimp only
  rw [hyear]
  dsimp only
  rw [ite_eq_left hpos]
  rw [hdate]

theorem nethttp_parseTimeWith_first
    (trim : Str → Str) (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (r : Except Str DateTime)
    (h : tryRfc1123 trim fields parseInt monthNumber parseClock mkDate (trim text) = some r) :
    parseTimeWith trim fields splitDash parseInt monthNumber parseClock mkDate text = r := by
  unfold parseTimeWith
  dsimp only
  rw [h]

theorem nethttp_parseTimeWith_second
    (trim : Str → Str) (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (r : Except Str DateTime)
    (h1 : tryRfc1123 trim fields parseInt monthNumber parseClock mkDate (trim text) = none)
    (h2 : tryRfc850 fields splitDash parseInt monthNumber parseClock mkDate (trim text) =
      some r) :
    parseTimeWith trim fields splitDash parseInt monthNumber parseClock mkDate text = r := by
  unfold parseTimeWith
  dsimp only
  rw [h1]
  dsimp only
  rw [h2]

theorem nethttp_parseTimeWith_third
    (trim : Str → Str) (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str) (r : Except Str DateTime)
    (h1 : tryRfc1123 trim fields parseInt monthNumber parseClock mkDate (trim text) = none)
    (h2 : tryRfc850 fields splitDash parseInt monthNumber parseClock mkDate (trim text) = none)
    (h3 : tryAnsic fields parseInt monthNumber parseClock mkDate (trim text) = some r) :
    parseTimeWith trim fields splitDash parseInt monthNumber parseClock mkDate text = r := by
  unfold parseTimeWith
  dsimp only
  rw [h1]
  dsimp only
  rw [h2]
  dsimp only
  rw [h3]

theorem nethttp_parseTimeWith_fallback
    (trim : Str → Str) (fields : Str → List Str) (splitDash : Str → List Str)
    (parseInt : Str → Option Int) (monthNumber : Str → Nat)
    (parseClock : Str → Option (Nat × Nat × Nat))
    (mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime)
    (text : Str)
    (h1 : tryRfc1123 trim fields parseInt monthNumber parseClock mkDate (trim text) = none)
    (h2 : tryRfc850 fields splitDash parseInt monthNumber parseClock mkDate (trim text) = none)
    (h3 : tryAnsic fields parseInt monthNumber parseClock mkDate (trim text) = none) :
    parseTimeWith trim fields splitDash parseInt monthNumber parseClock mkDate text =
      .error invalidTimeError := by
  unfold parseTimeWith
  dsimp only
  rw [h1]
  dsimp only
  rw [h2]
  dsimp only
  rw [h3]


-- ===========================================================================
-- Form parsing and query-first helpers
-- ===========================================================================

abbrev QueryValues := List (Str × Str)

def qvAppend (base extra : QueryValues) : QueryValues := base ++ extra

def parseFormBodyWith
    (decode : Bytes → Except Str Str)
    (parseQuery : Str → Except Str QueryValues)
    (body : Bytes) : Except Str QueryValues :=
  if body = [] then .ok []
  else
    match decode body with
    | .error _ => .error invalidFormError
    | .ok text => parseQuery text

structure ReqFormState where
  method : Str
  headers : Hdrs
  urlQuery : Str
  body : Bytes
  form : QueryValues
  postForm : QueryValues
  formParsed : Bool
  postFormParsed : Bool

def formContentType (r : ReqFormState) : Str :=
  lowerStr (hGetStr r.headers (lit "Content-Type"))

def parsePostFormWith
    (decode : Bytes → Except Str Str)
    (parseQuery : Str → Except Str QueryValues)
    (r : ReqFormState) : Except Str QueryValues :=
  let m := upperStr r.method
  if m = lit "POST" ∨ m = lit "PUT" ∨ m = lit "PATCH" then
    if strPrefix (lit "application/x-www-form-urlencoded") (formContentType r) = true ∨
        formContentType r = [] then
      parseFormBodyWith decode parseQuery r.body
    else .ok []
  else .ok []

def parseRequestFormWith
    (decode : Bytes → Except Str Str)
    (parseQuery : Str → Except Str QueryValues)
    (r : ReqFormState) : Except Str ReqFormState :=
  if r.formParsed = true then .ok r
  else
    match parseQuery r.urlQuery with
    | .error e => .error e
    | .ok qvals =>
        match parsePostFormWith decode parseQuery r with
        | .error e => .error e
        | .ok post =>
            .ok { r with
                  form := qvAppend qvals post,
                  postForm := post,
                  formParsed := true,
                  postFormParsed := true }

def queryFirstWith
    (getAll : QueryValues → Str → List Str)
    (values : QueryValues) (key : Str) : Str :=
  match getAll values key with
  | [] => []
  | v :: _ => v

theorem nethttp_parseFormBody_laws :
    (∀ (decode : Bytes → Except Str Str)
       (parseQuery : Str → Except Str QueryValues),
      parseFormBodyWith decode parseQuery [] = .ok []) ∧
    (∀ (decode : Bytes → Except Str Str)
       (parseQuery : Str → Except Str QueryValues)
       (body : Bytes), body ≠ [] → ∀ e : Str,
      decode body = .error e →
      parseFormBodyWith decode parseQuery body = .error invalidFormError) ∧
    (∀ (decode : Bytes → Except Str Str)
       (parseQuery : Str → Except Str QueryValues)
       (body : Bytes) (text : Str) (e : Str), body ≠ [] →
      decode body = .ok text → parseQuery text = .error e →
      parseFormBodyWith decode parseQuery body = .error e) ∧
    (∀ (decode : Bytes → Except Str Str)
       (parseQuery : Str → Except Str QueryValues)
       (body : Bytes) (text : Str) (vs : QueryValues), body ≠ [] →
      decode body = .ok text → parseQuery text = .ok vs →
      parseFormBodyWith decode parseQuery body = .ok vs) := by
  constructor
  · intro decode parseQuery
    unfold parseFormBodyWith
    rw [ite_eq_left rfl]
  constructor
  · intro decode parseQuery body hne e hdec
    unfold parseFormBodyWith
    have hn : ¬ body = [] := hne
    rw [ite_eq_right hn]
    rw [hdec]
  constructor
  · intro decode parseQuery body text e hne hdec hparse
    unfold parseFormBodyWith
    have hn : ¬ body = [] := hne
    rw [ite_eq_right hn]
    rw [hdec]
    dsimp only
    rw [hparse]
  · intro decode parseQuery body text vs hne hdec hparse
    unfold parseFormBodyWith
    have hn : ¬ body = [] := hne
    rw [ite_eq_right hn]
    rw [hdec]
    dsimp only
    rw [hparse]

theorem nethttp_queryFirstWith_laws
    (getAll : QueryValues → Str → List Str) (values : QueryValues) (key : Str) :
    (getAll values key = [] → queryFirstWith getAll values key = []) ∧
    (∀ v rest, getAll values key = v :: rest →
      queryFirstWith getAll values key = v) := by
  constructor
  · intro h
    unfold queryFirstWith
    rw [h]
  · intro v rest h
    unfold queryFirstWith
    rw [h]

theorem nethttp_requestParseForm_already
    (decode : Bytes → Except Str Str)
    (parseQuery : Str → Except Str QueryValues)
    (r : ReqFormState) (h : r.formParsed = true) :
    parseRequestFormWith decode parseQuery r = .ok r := by
  unfold parseRequestFormWith
  rw [ite_eq_left h]

theorem nethttp_requestParseForm_queryError
    (decode : Bytes → Except Str Str)
    (parseQuery : Str → Except Str QueryValues)
    (r : ReqFormState) (e : Str)
    (hfp : r.formParsed = false)
    (hq : parseQuery r.urlQuery = .error e) :
    parseRequestFormWith decode parseQuery r = .error e := by
  unfold parseRequestFormWith
  have hnt : ¬ r.formParsed = true := by
    rw [hfp]
    simp
  rw [ite_eq_right hnt]
  rw [hq]

theorem nethttp_requestParseForm_postSkipped_laws
    (decode : Bytes → Except Str Str)
    (parseQuery : Str → Except Str QueryValues)
    (r : ReqFormState) (qvals : QueryValues) :
    (r.formParsed = false →
     parseQuery r.urlQuery = .ok qvals →
     upperStr r.method ≠ lit "POST" →
     upperStr r.method ≠ lit "PUT" →
     upperStr r.method ≠ lit "PATCH" →
     parseRequestFormWith decode parseQuery r =
       .ok { r with form := qvAppend qvals [],
                       postForm := [],
                       formParsed := true,
                       postFormParsed := true }) ∧
    (r.formParsed = false →
     parseQuery r.urlQuery = .ok qvals →
     upperStr r.method = lit "POST" →
     formContentType r ≠ [] →
     strPrefix (lit "application/x-www-form-urlencoded") (formContentType r) = false →
     parseRequestFormWith decode parseQuery r =
       .ok { r with form := qvAppend qvals [],
                       postForm := [],
                       formParsed := true,
                       postFormParsed := true }) := by
  constructor
  · intro hfp hq hne1 hne2 hne3
    have hpost : parsePostFormWith decode parseQuery r = .ok [] := by
      unfold parsePostFormWith
      dsimp only
      have hm : ¬ (upperStr r.method = lit "POST" ∨
          upperStr r.method = lit "PUT" ∨ upperStr r.method = lit "PATCH") := by
        intro h
        rcases h with h | h | h
        · exact hne1 h
        · exact hne2 h
        · exact hne3 h
      rw [ite_eq_right hm]
    unfold parseRequestFormWith
    have hnt : ¬ r.formParsed = true := by
      rw [hfp]
      simp
    rw [ite_eq_right hnt]
    rw [hq]
    dsimp only
    rw [hpost]
  · intro hfp hq hmeth hctne hpref
    have hpost : parsePostFormWith decode parseQuery r = .ok [] := by
      unfold parsePostFormWith
      dsimp only
      have hm : (upperStr r.method = lit "POST" ∨
          upperStr r.method = lit "PUT" ∨ upperStr r.method = lit "PATCH") :=
        Or.inl hmeth
      rw [ite_eq_left hm]
      have hpnt : ¬ strPrefix (lit "application/x-www-form-urlencoded")
          (formContentType r) = true := by
        rw [hpref]
        simp
      have hcond : ¬ (strPrefix (lit "application/x-www-form-urlencoded")
          (formContentType r) = true ∨ formContentType r = []) := by
        intro h
        rcases h with h | h
        · exact hpnt h
        · exact hctne h
      rw [ite_eq_right hcond]
    unfold parseRequestFormWith
    have hnt : ¬ r.formParsed = true := by
      rw [hfp]
      simp
    rw [ite_eq_right hnt]
    rw [hq]
    dsimp only
    rw [hpost]

theorem nethttp_requestParseForm_postBody_laws
    (decode : Bytes → Except Str Str)
    (parseQuery : Str → Except Str QueryValues)
    (r : ReqFormState) (qvals : QueryValues) :
    (r.formParsed = false →
     parseQuery r.urlQuery = .ok qvals →
     upperStr r.method = lit "POST" →
     (strPrefix (lit "application/x-www-form-urlencoded") (formContentType r) = true ∨
       formContentType r = []) →
     ∀ e : Str, parseFormBodyWith decode parseQuery r.body = .error e →
     parseRequestFormWith decode parseQuery r = .error e) ∧
    (r.formParsed = false →
     parseQuery r.urlQuery = .ok qvals →
     upperStr r.method = lit "POST" →
     (strPrefix (lit "application/x-www-form-urlencoded") (formContentType r) = true ∨
       formContentType r = []) →
     ∀ post : QueryValues, parseFormBodyWith decode parseQuery r.body = .ok post →
     parseRequestFormWith decode parseQuery r =
       .ok { r with form := qvAppend qvals post,
                       postForm := post,
                       formParsed := true,
                       postFormParsed := true }) := by
  have hpostEq : ∀ (r : ReqFormState),
      r.formParsed = false →
      upperStr r.method = lit "POST" →
      (strPrefix (lit "application/x-www-form-urlencoded") (formContentType r) = true ∨
        formContentType r = []) →
      parsePostFormWith decode parseQuery r =
        parseFormBodyWith decode parseQuery r.body := by
    intro r hfp hmeth hctype
    unfold parsePostFormWith
    dsimp only
    have hm : (upperStr r.method = lit "POST" ∨
        upperStr r.method = lit "PUT" ∨ upperStr r.method = lit "PATCH") :=
      Or.inl hmeth
    rw [ite_eq_left hm]
    rw [ite_eq_left hctype]
  constructor
  · intro hfp hq hmeth hctype e hbody
    have hp := hpostEq r hfp hmeth hctype
    unfold parseRequestFormWith
    have hnt : ¬ r.formParsed = true := by
      rw [hfp]
      simp
    rw [ite_eq_right hnt]
    rw [hq]
    dsimp only
    rw [hp]
    rw [hbody]
  · intro hfp hq hmeth hctype post hbody
    have hp := hpostEq r hfp hmeth hctype
    unfold parseRequestFormWith
    have hnt : ¬ r.formParsed = true := by
      rw [hfp]
      simp
    rw [ite_eq_right hnt]
    rw [hq]
    dsimp only
    rw [hp]
    rw [hbody]

-- ===========================================================================
-- Cookie request helpers (nethttp_request_cookies / cookie / named / add)
-- ===========================================================================

structure Cookie where
  name : Str
  value : Str

def requestCookiesWith (parseLine : Str → List Cookie) : Hdrs → List Cookie
  | [] => []
  | (k, v) :: rest =>
      if lowerStr k = lit "cookie" then
        parseLine v ++ requestCookiesWith parseLine rest
      else requestCookiesWith parseLine rest

def findCookie (name : Str) : List Cookie → Option Cookie
  | [] => none
  | c :: cs =>
      if c.name = name then some c else findCookie name cs

def requestCookieWith
    (parseLine : Str → List Cookie) (hs : Hdrs) (name : Str) : Except Str Cookie :=
  match findCookie name (requestCookiesWith parseLine hs) with
  | some c => .ok c
  | none => .error missingCookieError

def namedCookies (name : Str) : List Cookie → List Cookie
  | [] => []
  | c :: cs =>
      if c.name = name then c :: namedCookies name cs else namedCookies name cs

def requestCookiesNamedWith
    (parseLine : Str → List Cookie) (hs : Hdrs) (name : Str) : List Cookie :=
  namedCookies name (requestCookiesWith parseLine hs)

def requestAddCookieWith (quote : Str → Str) (hs : Hdrs) (cookie : Cookie) : Hdrs :=
  let part := cookie.name ++ [58] ++ quote cookie.value
  let existing := hGetStr hs (lit "Cookie")
  let value := if existing = [] then part else existing ++ lit "; " ++ part
  hSet hs (lit "Cookie") value

theorem nethttp_requestCookiesWith_laws
    (parseLine : Str → List Cookie) :
    (requestCookiesWith parseLine [] = []) ∧
    (∀ k v rest, lowerStr k ≠ lit "cookie" →
      requestCookiesWith parseLine ((k, v) :: rest) =
        requestCookiesWith parseLine rest) ∧
    (∀ k v rest, lowerStr k = lit "cookie" →
      requestCookiesWith parseLine ((k, v) :: rest) =
        parseLine v ++ requestCookiesWith parseLine rest) ∧
    (∀ hs1 hs2 : Hdrs,
      requestCookiesWith parseLine (hs1 ++ hs2) =
        requestCookiesWith parseLine hs1 ++ requestCookiesWith parseLine hs2) := by
  constructor
  · rfl
  constructor
  · intro k v rest hne
    have hstep : requestCookiesWith parseLine ((k, v) :: rest) =
        (if lowerStr k = lit "cookie" then
          parseLine v ++ requestCookiesWith parseLine rest
         else requestCookiesWith parseLine rest) := rfl
    rw [hstep, ite_eq_right hne]
  constructor
  · intro k v rest h
    have hstep : requestCookiesWith parseLine ((k, v) :: rest) =
        (if lowerStr k = lit "cookie" then
          parseLine v ++ requestCookiesWith parseLine rest
         else requestCookiesWith parseLine rest) := rfl
    rw [hstep, ite_eq_left h]
  · intro hs1 hs2
    induction hs1 with
    | nil => rfl
    | cons p rest ih =>
        rcases p with ⟨k, v⟩
        change requestCookiesWith parseLine ((k, v) :: (rest ++ hs2)) =
          requestCookiesWith parseLine ((k, v) :: rest) ++
            requestCookiesWith parseLine hs2
        have hlhs : requestCookiesWith parseLine ((k, v) :: (rest ++ hs2)) =
            (if lowerStr k = lit "cookie" then
              parseLine v ++ requestCookiesWith parseLine (rest ++ hs2)
             else requestCookiesWith parseLine (rest ++ hs2)) := rfl
        have hrhs : requestCookiesWith parseLine ((k, v) :: rest) =
            (if lowerStr k = lit "cookie" then
              parseLine v ++ requestCookiesWith parseLine rest
             else requestCookiesWith parseLine rest) := rfl
        rw [hlhs, hrhs]
        by_cases h : lowerStr k = lit "cookie"
        · rw [ite_eq_left h]
          rw [ite_eq_left h]
          rw [ih]
          rw [List.append_assoc]
        · rw [ite_eq_right h]
          rw [ite_eq_right h]
          rw [ih]

theorem nethttp_requestCookieWith_laws
    (parseLine : Str → List Cookie) (hs : Hdrs) (name : Str) :
    (∀ c : Cookie, findCookie name (requestCookiesWith parseLine hs) = some c →
      requestCookieWith parseLine hs name = .ok c) ∧
    (findCookie name (requestCookiesWith parseLine hs) = none →
      requestCookieWith parseLine hs name = .error missingCookieError) ∧
    (∀ cs c, findCookie name cs = some c → c ∈ cs ∧ c.name = name) ∧
    (∀ cs, findCookie name cs = none → ∀ c, c ∈ cs → c.name ≠ name) := by
  constructor
  · intro c h
    unfold requestCookieWith
    rw [h]
  constructor
  · intro h
    unfold requestCookieWith
    rw [h]
  constructor
  · intro cs c
    induction cs with
    | nil =>
        intro h
        unfold findCookie at h
        simp at h
    | cons d ds ih =>
        intro h
        unfold findCookie at h
        by_cases hd : d.name = name
        · rw [ite_eq_left hd] at h
          injection h with hdc
          subst hdc
          exact ⟨List.mem_cons.mpr (Or.inl rfl), hd⟩
        · rw [ite_eq_right hd] at h
          rcases ih h with ⟨hmem, hname⟩
          exact ⟨List.mem_cons.mpr (Or.inr hmem), hname⟩
  · intro cs
    induction cs with
    | nil =>
        intro h c hc
        simp at hc
    | cons d ds ih =>
        intro h c hc
        unfold findCookie at h
        by_cases hd : d.name = name
        · rw [ite_eq_left hd] at h
          simp at h
        · rw [ite_eq_right hd] at h
          rcases List.mem_cons.mp hc with hc' | hc'
          · subst hc'
            exact hd
          · exact ih h c hc'

theorem nethttp_requestCookiesNamedWith_laws :
    (∀ (parseLine : Str → List Cookie) (hs : Hdrs) (name : Str) (c : Cookie),
      c ∈ requestCookiesNamedWith parseLine hs name ↔
        c ∈ requestCookiesWith parseLine hs ∧ c.name = name) ∧
    (∀ (name : Str) (cs1 cs2 : List Cookie),
      namedCookies name (cs1 ++ cs2) =
        namedCookies name cs1 ++ namedCookies name cs2) := by
  have hmem : ∀ (name : Str) (cs : List Cookie) (c : Cookie),
      c ∈ namedCookies name cs ↔ c ∈ cs ∧ c.name = name := by
    intro name cs c
    induction cs with
    | nil => simp [namedCookies]
    | cons d ds ih =>
        unfold namedCookies
        by_cases hd : d.name = name
        · rw [ite_eq_left hd]
          constructor
          · intro hc
            rcases List.mem_cons.mp hc with hc' | hc'
            · subst hc'
              exact ⟨List.mem_cons.mpr (Or.inl rfl), hd⟩
            · rcases ih.mp hc' with ⟨hmem', hname'⟩
              exact ⟨List.mem_cons.mpr (Or.inr hmem'), hname'⟩
          · intro h
            rcases h with ⟨hmem', hname'⟩
            rcases List.mem_cons.mp hmem' with hc' | hc'
            · subst hc'
              exact List.mem_cons.mpr (Or.inl rfl)
            · exact List.mem_cons.mpr (Or.inr (ih.mpr ⟨hc', hname'⟩))
        · rw [ite_eq_right hd]
          constructor
          · intro hc
            rcases ih.mp hc with ⟨hmem', hname'⟩
            exact ⟨List.mem_cons.mpr (Or.inr hmem'), hname'⟩
          · intro h
            rcases h with ⟨hmem', hname'⟩
            rcases List.mem_cons.mp hmem' with hc' | hc'
            · subst hc'
              exact absurd hname' hd
            · exact ih.mpr ⟨hc', hname'⟩
  constructor
  · intro parseLine hs name c
    unfold requestCookiesNamedWith
    exact hmem name (requestCookiesWith parseLine hs) c
  · intro name cs1 cs2
    induction cs1 with
    | nil => rfl
    | cons d ds ih =>
        change namedCookies name (d :: (ds ++ cs2)) =
          namedCookies name (d :: ds) ++ namedCookies name cs2
        have hlhs : namedCookies name (d :: (ds ++ cs2)) =
            (if d.name = name then
              d :: namedCookies name (ds ++ cs2)
             else namedCookies name (ds ++ cs2)) := rfl
        have hrhs : namedCookies name (d :: ds) =
            (if d.name = name then d :: namedCookies name ds else namedCookies name ds) := rfl
        rw [hlhs, hrhs]
        by_cases hd : d.name = name
        · rw [ite_eq_left hd]
          rw [ite_eq_left hd]
          simp only [List.cons_append]
          rw [ih]
        · rw [ite_eq_right hd]
          rw [ite_eq_right hd]
          rw [ih]

theorem nethttp_requestAddCookieWith_laws
    (quote : Str → Str) (hs : Hdrs) (cookie : Cookie) :
    (hGetStr hs (lit "Cookie") = [] →
      hGetStr (requestAddCookieWith quote hs cookie) (lit "Cookie") =
        cookie.name ++ [58] ++ quote cookie.value) ∧
    (∀ existing : Str, hGetStr hs (lit "Cookie") = existing → existing ≠ [] →
      hGetStr (requestAddCookieWith quote hs cookie) (lit "Cookie") =
        existing ++ lit "; " ++ (cookie.name ++ [58] ++ quote cookie.value)) := by
  constructor
  · intro hempty
    unfold requestAddCookieWith
    dsimp only
    rw [hempty]
    rw [ite_eq_left rfl]
    exact moreF_hGetStr_set_self hs (lit "Cookie")
      (cookie.name ++ [58] ++ quote cookie.value)
  · intro existing hex hne
    unfold requestAddCookieWith
    dsimp only
    rw [hex]
    rw [ite_eq_right hne]
    exact moreF_hGetStr_set_self hs (lit "Cookie")
      (existing ++ lit "; " ++ (cookie.name ++ [58] ++ quote cookie.value))

end XDesign.Stdlib.NetHTTPMoreF
