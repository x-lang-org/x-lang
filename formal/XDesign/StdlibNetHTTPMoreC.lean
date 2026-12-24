/-
  XDesign.Stdlib.NetHTTPMoreC
  ---------------------------
  Lean 4 contract model (Init/core only, no Mathlib) for pure helper
  families in `stdlib/ext/http/nethttp.x` that are complementary to the
  existing `StdlibHTTP2`, `StdlibHTTPSmallMore`, `StdlibHTTPPlatformMore`,
  `StdlibNet2`, `StdlibNet2b`, `StdlibNetHTTPMoreB` and
  `StdlibExtMop` ledgers:

  * HTTP method token validation, version parsing, status text/code/line,
    body-allowed predicates and writer status line (`nethttp_valid_method`,
    `nethttp_parse_http_version`, `nethttp_status_text`,
    `nethttp_status_code_text`, `nethttp_status_line_parse`,
    `nethttp_status_allows_body`, `nethttp_writer_status_line`).
  * ServeMux route pattern splitting, path segment splitting/joining,
    `{name}` / `{name...}` matching, specificity scoring and request-host /
    route-host matching (`nethttp_split_route_pattern`,
    `nethttp_path_segments`, `nethttp_join_segments`,
    `nethttp_match_route_path`, `nethttp_route_specificity`,
    `nethttp_request_host_only`, `nethttp_route_host_matches`).
  * Byte prefix matching (exact and ASCII case-insensitive), comma-separated
    header token lookup, cookie value quoting/unquoting and `Set-Cookie`
    serialization (`nethttp_bytes_match`, `nethttp_bytes_match_ci`,
    `nethttp_header_token_present`, `nethttp_cookie_quote_value`,
    `nethttp_unquote_cookie_value`, `nethttp_cookie_string`).
  * Query-pair append, request path-value set/get, request target path
    formatting, HTML attribute escaping, lowercase hex chunk sizes,
    redirect method rewriting and NO_PROXY host matching
    (`nethttp_query_values_append`, `nethttp_request_path_value`,
    `nethttp_request_set_path_value`, `nethttp_request_target_path_only`,
    `nethttp_html_escape_attr`, `nethttp_hex_lower`,
    `nethttp_chunk_header`, `nethttp_redirect_method`,
    `nethttp_no_proxy_matches`).

  Conventions
  * Text and bytes are `List Nat` of character/byte codes; `lit` converts
    fixed string literals.  `Except Str α` models `Result<T, Error>` with
    diagnostic text; `Option` is used where only presence matters.
  * Runtime/parse/socket/clock boundaries are abstract or passed as
    parameters; only the pure record shaping, branching, scanning and
    arithmetic around them is proved.
  * No `sorry`, `admit`, custom axioms, `native_decide`, `List.set` or
    `split_ifs`.  See `formal/ProofLedgerNetHTTPMoreC.md`.
-/
import Init

namespace XDesign.Stdlib.NetHTTPMoreC

abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map Char.toNat

-- ===========================================================================
-- Shared list/string helpers
-- ===========================================================================

def strPrefix : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => (a == b) && strPrefix as bs

def strSuffix (s suf : Str) : Bool := strPrefix suf.reverse s.reverse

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

def natStrAux : Nat → Nat → Str
  | 0, n => [48 + n % 10]
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else natStrAux fuel (n / 10) ++ [48 + n % 10]

def natStr (n : Nat) : Str := natStrAux (n + 1) n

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

-- ===========================================================================
-- 1. Method validation, version parsing, status helpers
-- ===========================================================================

/-- RFC 7230 tchar set, mirroring `nethttp_valid_method` (`nethttp.x:507-524`). -/
def isTchar (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57) || decide (65 ≤ c ∧ c ≤ 90) ||
    decide (97 ≤ c ∧ c ≤ 122) ||
    decide (c = 33 ∨ c = 35 ∨ c = 36 ∨ c = 37 ∨ c = 38) ||
    decide (c = 39 ∨ c = 42 ∨ c = 43 ∨ c = 45 ∨ c = 46) ||
    decide (c = 94 ∨ c = 95 ∨ c = 96 ∨ c = 124 ∨ c = 126)

def validMethod (m : Str) : Bool :=
  !m.isEmpty && m.all isTchar

theorem nethttp_validMethod_iff (m : Str) :
    validMethod m = true ↔ m ≠ [] ∧ ∀ c ∈ m, isTchar c = true := by
  cases m with
  | nil => simp [validMethod]
  | cons c cs =>
      simp [validMethod, List.all_eq_true]

theorem nethttp_validMethod_examples :
    validMethod [] = false ∧
    validMethod (lit "GET") = true ∧
    validMethod (lit "POST") = true ∧
    validMethod (lit "M-SEARCH") = true ∧
    validMethod (lit "GET POST") = false := by decide

def isDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

/-- `nethttp_parse_http_version` (`nethttp.x:621-635`). -/
def parseHttpVersion (v : Str) : Nat × Nat × Bool :=
  if v = lit "HTTP/1.1" then (1, 1, true)
  else if v = lit "HTTP/1.0" then (1, 0, true)
  else if !strPrefix (lit "HTTP/") v then (0, 0, false)
  else if v.length ≠ 8 then (0, 0, false)
  else if v.getD 6 0 ≠ 46 then (0, 0, false)
  else
    let major := v.getD 5 0
    let minor := v.getD 7 0
    if !isDigit major || !isDigit minor then (0, 0, false)
    else (major - 48, minor - 48, true)

theorem nethttp_parseHttpVersion_laws :
    parseHttpVersion (lit "HTTP/1.1") = (1, 1, true) ∧
    parseHttpVersion (lit "HTTP/1.0") = (1, 0, true) ∧
    parseHttpVersion (lit "HTTP/9.9") = (9, 9, true) ∧
    parseHttpVersion (lit "HTTP/10.1") = (0, 0, false) ∧
    parseHttpVersion (lit "http/1.1") = (0, 0, false) ∧
    parseHttpVersion (lit "HTTP/1x1") = (0, 0, false) ∧
    parseHttpVersion (lit "HTTP/1.a") = (0, 0, false) := by decide

/-- `nethttp_status_text` (`nethttp.x:555-620`). -/
def statusText (code : Nat) : Str :=
  match code with
  | 100 => lit "Continue"
  | 101 => lit "Switching Protocols"
  | 102 => lit "Processing"
  | 103 => lit "Early Hints"
  | 200 => lit "OK"
  | 201 => lit "Created"
  | 202 => lit "Accepted"
  | 203 => lit "Non-Authoritative Information"
  | 204 => lit "No Content"
  | 205 => lit "Reset Content"
  | 206 => lit "Partial Content"
  | 207 => lit "Multi-Status"
  | 208 => lit "Already Reported"
  | 226 => lit "IM Used"
  | 300 => lit "Multiple Choices"
  | 301 => lit "Moved Permanently"
  | 302 => lit "Found"
  | 303 => lit "See Other"
  | 304 => lit "Not Modified"
  | 305 => lit "Use Proxy"
  | 307 => lit "Temporary Redirect"
  | 308 => lit "Permanent Redirect"
  | 400 => lit "Bad Request"
  | 401 => lit "Unauthorized"
  | 402 => lit "Payment Required"
  | 403 => lit "Forbidden"
  | 404 => lit "Not Found"
  | 405 => lit "Method Not Allowed"
  | 406 => lit "Not Acceptable"
  | 407 => lit "Proxy Authentication Required"
  | 408 => lit "Request Timeout"
  | 409 => lit "Conflict"
  | 410 => lit "Gone"
  | 411 => lit "Length Required"
  | 412 => lit "Precondition Failed"
  | 413 => lit "Request Entity Too Large"
  | 414 => lit "Request URI Too Long"
  | 415 => lit "Unsupported Media Type"
  | 416 => lit "Requested Range Not Satisfiable"
  | 417 => lit "Expectation Failed"
  | 418 => lit "I'm a teapot"
  | 421 => lit "Misdirected Request"
  | 422 => lit "Unprocessable Entity"
  | 423 => lit "Locked"
  | 424 => lit "Failed Dependency"
  | 425 => lit "Too Early"
  | 426 => lit "Upgrade Required"
  | 428 => lit "Precondition Required"
  | 429 => lit "Too Many Requests"
  | 431 => lit "Request Header Fields Too Large"
  | 451 => lit "Unavailable For Legal Reasons"
  | 500 => lit "Internal Server Error"
  | 501 => lit "Not Implemented"
  | 502 => lit "Bad Gateway"
  | 503 => lit "Service Unavailable"
  | 504 => lit "Gateway Timeout"
  | 505 => lit "HTTP Version Not Supported"
  | 506 => lit "Variant Also Negotiates"
  | 507 => lit "Insufficient Storage"
  | 508 => lit "Loop Detected"
  | 510 => lit "Not Extended"
  | 511 => lit "Network Authentication Required"
  | _ => []

theorem nethttp_statusText_examples :
    statusText 200 = lit "OK" ∧
    statusText 404 = lit "Not Found" ∧
    statusText 418 = lit "I'm a teapot" ∧
    statusText 451 = lit "Unavailable For Legal Reasons" ∧
    statusText 299 = [] ∧
    statusText 999 = [] := by decide

/-- `nethttp_status_code_text` (`nethttp.x:4043-4062`). -/
def statusCodeText (t : Str) : Except Str Nat :=
  if t.length = 3 then
    let a := t.getD 0 0
    let b := t.getD 1 0
    let c := t.getD 2 0
    if isDigit a && isDigit b && isDigit c then
      let code := (a - 48) * 100 + (b - 48) * 10 + (c - 48)
      if code < 100 || code > 599 then
        .error (lit "http: status code is out of range")
      else .ok code
    else .error (lit "http: invalid status code")
  else .error (lit "http: malformed status code")

theorem nethttp_statusCodeText_examples :
    statusCodeText (lit "200") = .ok 200 ∧
    statusCodeText (lit "599") = .ok 599 ∧
    statusCodeText (lit "20") = .error (lit "http: malformed status code") ∧
    statusCodeText (lit "20x") = .error (lit "http: invalid status code") ∧
    statusCodeText (lit "099") = .error (lit "http: status code is out of range") ∧
    statusCodeText (lit "600") = .error (lit "http: status code is out of range") := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem nethttp_statusCodeText_not_three (t : Str) (h : t.length ≠ 3) :
    statusCodeText t = .error (lit "http: malformed status code") := by
  unfold statusCodeText
  simp [h]

def splitAtSpace (s : Str) : Option (Str × Str) :=
  match findChar 32 s with
  | none => none
  | some pos => some (s.take pos, s.drop (pos + 1))

/-- `nethttp_status_line_parse` (`nethttp.x:4063-4092`). -/
def statusLineParse (line : Str) : Except Str (Str × Nat × Str) :=
  match splitAtSpace line with
  | none => .error (lit "http: malformed status line")
  | some (version, rest) =>
      if version = lit "HTTP/1.1" || version = lit "HTTP/1.0" then
        match splitAtSpace rest with
        | some (codeText, reason) =>
            match statusCodeText codeText with
            | .ok code => .ok (version, code, reason)
            | .error e => .error e
        | none =>
            match statusCodeText rest with
            | .ok code => .ok (version, code, [])
            | .error e => .error e
      else .error (lit "http: unsupported HTTP version")

theorem nethttp_statusLineParse_laws :
    statusLineParse (lit "HTTP/1.1 200 OK") =
        .ok (lit "HTTP/1.1", 200, lit "OK") ∧
    statusLineParse (lit "HTTP/1.0 404") =
        .ok (lit "HTTP/1.0", 404, []) ∧
    statusLineParse (lit "HTTP/2.0 200 OK") =
        .error (lit "http: unsupported HTTP version") ∧
    statusLineParse (lit "HTTP/1.1") =
        .error (lit "http: malformed status line") ∧
    statusLineParse (lit "HTTP/1.1 20x OK") =
        .error (lit "http: invalid status code") ∧
    statusLineParse (lit "HTTP/1.1 099 OK") =
        .error (lit "http: status code is out of range") := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

/-- `nethttp_status_allows_body` (`nethttp.x:1087-1092`). -/
def statusAllowsBody (code : Nat) : Bool :=
  !(decide (100 ≤ code ∧ code < 200)) && (code != 204) && (code != 304)

theorem nethttp_statusAllowsBody_iff (code : Nat) :
    statusAllowsBody code = true ↔
      ((code < 100 ∨ 200 ≤ code) ∧ code ≠ 204) ∧ code ≠ 304 := by
  unfold statusAllowsBody
  simp

/-- `nethttp_writer_status_line` (`nethttp.x:1081-1086`). -/
def writerStatusLine (code : Nat) : Str :=
  let reason :=
    if statusText code = [] then lit "status code " ++ natStr code
    else statusText code
  lit "HTTP/1.1 " ++ natStr code ++ [32] ++ reason ++ [13, 10]

theorem nethttp_statusOutput_examples :
    statusAllowsBody 100 = false ∧
    statusAllowsBody 199 = false ∧
    statusAllowsBody 204 = false ∧
    statusAllowsBody 304 = false ∧
    statusAllowsBody 200 = true ∧
    statusAllowsBody 600 = true ∧
    writerStatusLine 200 = lit "HTTP/1.1 200 OK\r\n" ∧
    writerStatusLine 599 = lit "HTTP/1.1 599 status code 599\r\n" := by decide

-- ===========================================================================
-- 2. ServeMux route pattern splitting, segments, matching, specificity, host
-- ===========================================================================

/-- `nethttp_split_route_pattern` (`nethttp.x:2312-2345`).  Runtime route
    strings use single braces; the source literal `"{{"` decodes to `"{"`. -/
def splitRoutePattern (p : Str) : Str × Str × Str :=
  let methodRest :=
    match findChar 32 p with
    | some pos =>
        let cand := p.take pos
        let after := p.drop (pos + 1)
        if !cand.isEmpty && firstIs 47 after then (cand, after) else ([], p)
    | none => ([], p)
  let rest := methodRest.2
  let hostPath :=
    if !rest.isEmpty && !firstIs 47 rest then
      match findChar 47 rest with
      | some pos => (rest.take pos, rest.drop pos)
      | none => (rest, [47])
    else ([], rest)
  let path := if hostPath.2.length = 0 then [47] else hostPath.2
  (methodRest.1, hostPath.1, path)

theorem nethttp_splitRoutePattern_empty_root :
    splitRoutePattern [] = ([], [], [47]) ∧
    splitRoutePattern [47] = ([], [], [47]) := by decide

theorem nethttp_splitRoutePattern_method_path :
    splitRoutePattern (lit "GET /hello/{name}") =
        (lit "GET", [], lit "/hello/{name}") ∧
    splitRoutePattern (lit "POST /a/b") = (lit "POST", [], lit "/a/b") := by decide

theorem nethttp_splitRoutePattern_host_only_path :
    splitRoutePattern (lit "example.com") =
        ([], lit "example.com", [47]) ∧
    splitRoutePattern (lit "example.com/") =
        ([], lit "example.com", [47]) ∧
    splitRoutePattern (lit "example.com/a/b") =
        ([], lit "example.com", lit "/a/b") := by decide

theorem nethttp_splitRoutePattern_method_host_quirk :
    splitRoutePattern (lit "GET example.com/x") =
        ([], lit "GET example.com", lit "/x") := by decide

def pathSegments (s : Str) : List Str :=
  (splitOn 47 s).filter (fun seg => !seg.isEmpty)

theorem nethttp_pathSegments_examples :
    pathSegments (lit "/a/b") = [lit "a", lit "b"] ∧
    pathSegments (lit "//a//b/") = [lit "a", lit "b"] ∧
    pathSegments (lit "/") = [] ∧
    pathSegments [] = [] := by decide

theorem nethttp_pathSegments_no_empty (s : Str) :
    ∀ seg ∈ pathSegments s, seg ≠ [] := by
  intro seg h
  unfold pathSegments at h
  rw [List.mem_filter] at h
  simp at h
  exact h.2

def joinWithSlash : List Str → Str
  | [] => []
  | s :: [] => s
  | s :: ss => s ++ (47 :: joinWithSlash ss)

def joinSegments (parts : List Str) (start : Nat) : Str :=
  joinWithSlash (parts.drop start)

theorem nethttp_joinSegments_examples :
    joinSegments [lit "a", lit "b", lit "c"] 0 = lit "a/b/c" ∧
    joinSegments [lit "a", lit "b", lit "c"] 1 = lit "b/c" ∧
    joinSegments [lit "a", lit "b"] 5 = [] ∧
    joinSegments [] 0 = [] := by decide

theorem nethttp_joinSegments_start_ge (parts : List Str) (start : Nat)
    (h : parts.length ≤ start) :
    joinSegments parts start = [] := by
  unfold joinSegments
  rw [List.drop_eq_nil_of_le h]
  rfl

/-- One `{...}` pattern segment predicate (source checks begins `{`, ends `}`). -/
def segWildcard (p : Str) : Bool :=
  strPrefix [123] p && strSuffix p [125]

def segInner (p : Str) : Str :=
  (p.drop 1).take (p.length - 2)

def matchRouteAux (trailing : Bool) :
    List Str → List Str → List (Str × Str) → Option (List (Str × Str))
  | [], r_segs, captures =>
      if trailing then some captures
      else if r_segs.isEmpty then some captures else none
  | p_seg :: p_rest, r_segs, captures =>
      if segWildcard p_seg then
        let inner := segInner p_seg
        if strSuffix inner [46, 46, 46] then
          let name := inner.take (inner.length - 3)
          let captures' :=
            if name.isEmpty then captures
            else captures ++ [(name, joinWithSlash r_segs)]
          some captures'
        else
          match r_segs with
          | [] => none
          | r_seg :: r_rest =>
              if inner.isEmpty then none
              else
                matchRouteAux trailing p_rest r_rest
                  (captures ++ [(inner, r_seg)])
      else
        match r_segs with
        | [] => none
        | r_seg :: r_rest =>
            if r_seg = p_seg then
              matchRouteAux trailing p_rest r_rest captures
            else none

/-- `nethttp_match_route_path` (`nethttp.x:2392-2428`). -/
def matchRoutePath (patternPath requestPath : Str) :
    Option (List (Str × Str)) :=
  if patternPath = [47] then some []
  else matchRouteAux (lastIs 47 patternPath)
    (pathSegments patternPath) (pathSegments requestPath) []

theorem nethttp_matchRoutePath_root (requestPath : Str) :
    matchRoutePath [47] requestPath = some [] := by
  unfold matchRoutePath
  simp

theorem nethttp_matchRoutePath_literal_laws :
    matchRoutePath (lit "/a/b") (lit "/a/b") = some [] ∧
    matchRoutePath (lit "/a/b") (lit "/a/c") = none ∧
    matchRoutePath (lit "/a") (lit "/a/b") = none ∧
    matchRoutePath (lit "/hello/{name}") (lit "/hello") = none := by decide

theorem nethttp_matchRoutePath_trailing_slash :
    matchRoutePath (lit "/a/") (lit "/a") = some [] ∧
    matchRoutePath (lit "/a/") (lit "/a/x") = some [] := by decide

theorem nethttp_matchRoutePath_single_wildcard :
    matchRoutePath (lit "/hello/{name}") (lit "/hello/world") =
        some [(lit "name", lit "world")] ∧
    matchRoutePath (lit "/a/{x}/b") (lit "/a/42/b") =
        some [(lit "x", lit "42")] ∧
    matchRoutePath (lit "/a/{}") (lit "/a/x") = none := by decide

theorem nethttp_matchRoutePath_rest_wildcard :
    matchRoutePath (lit "/files/{path...}") (lit "/files/a/b.txt") =
        some [(lit "path", lit "a/b.txt")] ∧
    matchRoutePath (lit "/files/{path...}") (lit "/files/x") =
        some [(lit "path", lit "x")] := by decide

theorem nethttp_matchRoutePath_rest_empty :
    matchRoutePath (lit "/files/{path...}") (lit "/files") =
        some [(lit "path", [])] := by decide

def skipWildcardName : Str → Str
  | [] => []
  | 125 :: rest => rest
  | _ :: rest => skipWildcardName rest

def specificityPathAux : Nat → Str → Nat
  | 0, _ => 0
  | _fuel + 1, [] => 0
  | fuel + 1, 123 :: rest => specificityPathAux fuel (skipWildcardName rest)
  | fuel + 1, 47 :: rest => specificityPathAux fuel rest
  | fuel + 1, _ :: rest => 10 + specificityPathAux fuel rest

def specificityPath (s : Str) : Nat := specificityPathAux (s.length + 1) s

/-- `nethttp_route_specificity` (`nethttp.x:2429-2449`). -/
def routeSpecificity (path method host : Str) : Nat :=
  specificityPath path +
    (if strSuffix path [47] then 0 else 1000) +
    (if method.isEmpty then 0 else 1) +
    (if host.isEmpty then 0 else 2)

theorem nethttp_routeSpecificity_examples :
    routeSpecificity (lit "/a/b") [] [] = 1020 ∧
    routeSpecificity (lit "/a/b/") [] [] = 20 ∧
    routeSpecificity (lit "/users/{id}") [] [] = 1050 ∧
    routeSpecificity (lit "/users/{id}/") [] [] = 50 ∧
    routeSpecificity [47] (lit "GET") (lit "example.com") = 3 ∧
    routeSpecificity (lit "/x") (lit "GET") (lit "example.com") = 1013 := by decide

theorem nethttp_routeSpecificity_no_trailing_ge (path method host : Str)
    (h : strSuffix path [47] = false) :
    1000 ≤ routeSpecificity path method host := by
  unfold routeSpecificity
  simp [h]
  omega

structure HostReq where
  host : Str
  urlHost : Str
  urlPort : Nat
  deriving DecidableEq, Repr

/-- `nethttp_request_host_only` (`nethttp.x:2450-2458`). -/
def requestHostOnly (r : HostReq) : Str :=
  if r.host.isEmpty then
    let h2 := lowerStr r.urlHost
    if r.urlPort > 0 then h2 ++ [58] ++ natStr r.urlPort else h2
  else lowerStr r.host

/-- `nethttp_route_host_matches` (`nethttp.x:2459-2476`). -/
def routeHostMatches (routeHost : Str) (r : HostReq) : Bool :=
  if routeHost.isEmpty then true
  else
    let pattern := lowerStr routeHost
    let full := requestHostOnly r
    if full == pattern then true
    else if containsChar 58 pattern then false
    else
      match lastIndexChar 58 full with
      | some pos => full.take pos == pattern
      | none => false

theorem nethttp_requestHostOnly_laws :
    requestHostOnly ⟨lit "Example.COM", lit "ignored", 80⟩ = lit "example.com" ∧
    requestHostOnly ⟨[], lit "Example.COM", 8080⟩ = lit "example.com:8080" ∧
    requestHostOnly ⟨[], lit "Example.COM", 0⟩ = lit "example.com" ∧
    requestHostOnly ⟨[], [], 0⟩ = [] := by decide

theorem nethttp_routeHostMatches_examples :
    routeHostMatches [] ⟨lit "anything", [], 0⟩ = true ∧
    routeHostMatches (lit "Example.COM") ⟨lit "example.com", [], 0⟩ = true ∧
    routeHostMatches (lit "example.com") ⟨lit "example.com:8080", [], 0⟩ = true ∧
    routeHostMatches (lit "example.com:80") ⟨lit "example.com:8080", [], 0⟩ = false ∧
    routeHostMatches (lit "example.com:80") ⟨lit "example.com:80", [], 0⟩ = true ∧
    routeHostMatches (lit "other.com") ⟨lit "example.com", [], 0⟩ = false := by decide

-- ===========================================================================
-- 3. Byte matching, header tokens, cookies
-- ===========================================================================

/-- `nethttp_bytes_match` (`nethttp.x:3320-3343`). -/
def bytesMatch (data : List Nat) (offset : Nat) (pattern : Str) : Bool :=
  if data.length < offset + pattern.length then false
  else (data.drop offset).take pattern.length == pattern

/-- `nethttp_bytes_match_ci` (`nethttp.x:3344-3371`). -/
def bytesMatchCI (data : List Nat) (offset : Nat) (pattern : Str) : Bool :=
  if data.length < offset + pattern.length then false
  else
    ((data.drop offset).take pattern.length).map lowerChar ==
      pattern.map lowerChar

theorem nethttp_bytesMatch_oob (data pattern : List Nat) (offset : Nat)
    (h : data.length < offset + pattern.length) :
    bytesMatch data offset pattern = false ∧
    bytesMatchCI data offset pattern = false := by
  constructor
  · unfold bytesMatch
    simp [h]
  · unfold bytesMatchCI
    simp [h]

theorem nethttp_bytesMatch_self_append (pattern rest : List Nat) :
    bytesMatch (pattern ++ rest) 0 pattern = true := by
  unfold bytesMatch
  simp

theorem nethttp_bytesMatchCI_laws :
    bytesMatchCI (lit "Content-Type") 0 (lit "content-type") = true ∧
    bytesMatchCI (lit "Content-Type") 0 (lit "Content-Length") = false ∧
    bytesMatchCI (lit "%PDF-1.7") 0 (lit "%pdf-") = true ∧
    bytesMatchCI [1, 2, 3] 2 [4, 5] = false := by decide

def headerValues (headers : List (Str × Str)) (name : Str) : List Str :=
  (headers.filter (fun kv => lowerStr kv.1 == lowerStr name)).map Prod.snd

/-- `nethttp_header_token_present` (`nethttp.x:5395-5411`). -/
def headerTokenPresent (headers : List (Str × Str)) (name token : Str) : Bool :=
  let wanted := lowerStr token
  (headerValues headers name).any (fun v =>
    (splitOn 44 v).any (fun part => lowerStr (trimAscii part) == wanted))

theorem nethttp_headerTokenPresent_examples :
    headerTokenPresent [(lit "Connection", lit "keep-alive, close")]
        (lit "connection") (lit "CLOSE") = true ∧
    headerTokenPresent [(lit "Connection", lit "keep-alive, close")]
        (lit "Connection") (lit "keep") = false ∧
    headerTokenPresent [(lit "X-Test", lit " a , b ")]
        (lit "X-Test") (lit "b") = true ∧
    headerTokenPresent [(lit "X-Test", lit "gzip")]
        (lit "X-Test") (lit "gzip") = true := by decide

theorem nethttp_headerTokenPresent_empty
    (headers : List (Str × Str)) (name token : Str)
    (h : ∀ kv ∈ headers, lowerStr kv.1 ≠ lowerStr name) :
    headerTokenPresent headers name token = false := by
  unfold headerTokenPresent headerValues
  have hnil : headers.filter (fun kv => lowerStr kv.1 == lowerStr name) = [] := by
    induction headers with
    | nil => rfl
    | cons kv rest ih =>
        have hkv : lowerStr kv.1 ≠ lowerStr name := h kv (by simp)
        have hrest : ∀ x ∈ rest, lowerStr x.1 ≠ lowerStr name := by
          intro x hx; exact h x (by simp [hx])
        have hbeq : (lowerStr kv.1 == lowerStr name) = false := by
          simp [hkv]
        simp [List.filter, hbeq, ih hrest]
  simp [hnil]

def needsQuoteChar (c : Nat) : Bool :=
  c < 33 || c = 34 || c = 44 || c = 59 || c = 92 || c = 127

def quoteBody : Str → Str
  | [] => []
  | c :: cs =>
      if c = 34 ∨ c = 92 then 92 :: c :: quoteBody cs
      else if 32 ≤ c ∧ c < 127 then c :: quoteBody cs
      else quoteBody cs

/-- `nethttp_cookie_quote_value` (`nethttp.x:692-720`). -/
def cookieQuoteValue (v : Str) : Str :=
  if v.any needsQuoteChar then 34 :: quoteBody v ++ [34] else v

def unquoteBody : Str → Str
  | [] => []
  | c :: cs =>
      if c = 92 then
        match cs with
        | [] => [92]
        | d :: ds => d :: unquoteBody ds
      else c :: unquoteBody cs

/-- `nethttp_unquote_cookie_value` (`nethttp.x:760-778`). -/
def cookieUnquoteValue (t : Str) : Str × Bool :=
  if 2 ≤ t.length && firstIs 34 t && lastIs 34 t then
    ((t.drop 1).take (t.length - 2) |> unquoteBody, true)
  else (t, false)

theorem nethttp_cookieQuoteValue_safe (v : Str)
    (h : ∀ c ∈ v, needsQuoteChar c = false) :
    cookieQuoteValue v = v := by
  unfold cookieQuoteValue
  have hany : v.any needsQuoteChar = false := by
    rw [List.any_eq_false]
    intro x hx
    have hx' := h x hx
    simp [hx']
  simp [hany]

theorem nethttp_cookieValue_examples :
    cookieQuoteValue (lit "abc%20") = lit "abc%20" ∧
    cookieQuoteValue (lit "a b") = [34] ++ lit "a b" ++ [34] ∧
    cookieQuoteValue [97, 1, 98] = [34, 97, 98, 34] ∧
    cookieQuoteValue [97, 34, 98, 92, 99] =
        [34, 97, 92, 34, 98, 92, 92, 99, 34] ∧
    cookieUnquoteValue (lit "abc") = (lit "abc", false) ∧
    cookieUnquoteValue ([34] ++ lit "two" ++ [34]) = (lit "two", true) ∧
    cookieUnquoteValue [34, 97, 92, 34, 98, 34] = ([97, 34, 98], true) ∧
    cookieUnquoteValue [34, 34] = ([], true) := by decide

theorem nethttp_unquoteBody_quoteBody (v : Str)
    (h : ∀ c ∈ v, 32 ≤ c ∧ c ≤ 126) :
    unquoteBody (quoteBody v) = v := by
  induction v with
  | nil => rfl
  | cons c cs ih =>
      have hc : 32 ≤ c ∧ c ≤ 126 := h c (by simp)
      have hcs : ∀ x ∈ cs, 32 ≤ x ∧ x ≤ 126 := by
        intro x hx
        exact h x (by simp [hx])
      have hih := ih hcs
      by_cases hq : c = 34 ∨ c = 92
      · rw [quoteBody.eq_def]
        dsimp only
        rw [ite_eq_left hq]
        rw [unquoteBody.eq_def]
        dsimp only
        rw [ite_eq_left (rfl : (92 : Nat) = 92)]
        exact congrArg (fun t => c :: t) hih
      · have hcrange : 32 ≤ c ∧ c < 127 := ⟨hc.1, Nat.lt_succ_of_le hc.2⟩
        have hc92 : c ≠ 92 := by
          intro h92; exact hq (Or.inr h92)
        rw [quoteBody.eq_def]
        dsimp only
        rw [ite_eq_right hq]
        rw [ite_eq_left hcrange]
        rw [unquoteBody.eq_def]
        dsimp only
        rw [ite_eq_right hc92]
        exact congrArg (fun t => c :: t) hih

inductive SameSite where
  | default
  | lax
  | strict
  | none
  deriving DecidableEq, Repr

def sameSiteText : SameSite → Str
  | .default => []
  | .lax => lit "Lax"
  | .strict => lit "Strict"
  | .none => lit "None"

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

def blankCookie (name value : Str) : Cookie :=
  { name := name, value := value, quoted := false, path := [],
    domain := [], expires := [], rawExpires := [], maxAge := 0,
    secure := false, httpOnly := false, sameSite := .default,
    partitioned := false }

def maxAgeText (n : Int) : Str :=
  if n > 0 then lit "; Max-Age=" ++ natStr n.toNat
  else if n < 0 then lit "; Max-Age=0"
  else []

/-- `nethttp_cookie_string` (`nethttp.x:721-759`). -/
def cookieString (c : Cookie) : Str :=
  if c.name.isEmpty then []
  else
    c.name ++ [61] ++ cookieQuoteValue c.value ++
    (if c.path.isEmpty then [] else lit "; Path=" ++ c.path) ++
    (if c.domain.isEmpty then [] else lit "; Domain=" ++ c.domain) ++
    (let expires := if c.expires.isEmpty then c.rawExpires else c.expires
     if expires.isEmpty then [] else lit "; Expires=" ++ expires) ++
    maxAgeText c.maxAge ++
    (if c.httpOnly then lit "; HttpOnly" else []) ++
    (if c.secure then lit "; Secure" else []) ++
    (if c.partitioned then lit "; Partitioned" else []) ++
    (let site := sameSiteText c.sameSite
     if site.isEmpty then [] else lit "; SameSite=" ++ site)

theorem nethttp_cookieString_examples :
    cookieString (blankCookie [] (lit "x")) = [] ∧
    cookieString (blankCookie (lit "sid") (lit "xyz")) = lit "sid=xyz" ∧
    cookieString (blankCookie (lit "a") (lit "x y")) = lit "a=\"x y\"" ∧
    cookieString { blankCookie (lit "x") (lit "y") with maxAge := -1 } =
        lit "x=y; Max-Age=0" ∧
    cookieString
        { blankCookie (lit "session") (lit "abc%20def") with
          path := lit "/app", domain := lit "example.com",
          maxAge := 3600, secure := true, httpOnly := true,
          partitioned := true, sameSite := .strict } =
      lit ("session=abc%20def; Path=/app; Domain=example.com; " ++
        "Max-Age=3600; HttpOnly; Secure; Partitioned; SameSite=Strict") := by
  decide

-- ===========================================================================
-- 4. Query pairs, path values, request target, HTML escape, hex, redirect,
--    NO_PROXY
-- ===========================================================================

def queryValuesAppend (base extra : List (Str × Str)) : List (Str × Str) :=
  base ++ extra

theorem nethttp_queryValuesAppend_laws (base extra : List (Str × Str)) :
    (queryValuesAppend base extra).length = base.length + extra.length ∧
    ∀ p, p ∈ queryValuesAppend base extra ↔ p ∈ base ∨ p ∈ extra := by
  constructor
  · simp [queryValuesAppend]
  · intro p
    simp [queryValuesAppend, List.mem_append]

def pathValueGet : List (Str × Str) → Str → Str
  | [], _ => []
  | (k, v) :: rest, name => if k = name then v else pathValueGet rest name

def pathValueSet : List (Str × Str) → Str → Str → List (Str × Str)
  | [], name, value => [(name, value)]
  | (k, v) :: rest, name, value =>
      if k = name then (name, value) :: rest
      else (k, v) :: pathValueSet rest name value

theorem nethttp_pathValueSet_get_self (pairs : List (Str × Str))
    (name value : Str) :
    pathValueGet (pathValueSet pairs name value) name = value := by
  induction pairs with
  | nil => simp [pathValueSet, pathValueGet]
  | cons p ps ih =>
      obtain ⟨k, v⟩ := p
      by_cases hk : k = name
      · simp [pathValueSet, pathValueGet, hk]
      · simp [pathValueSet, pathValueGet, hk, ih]

theorem nethttp_pathValueSet_preserves_other (pairs : List (Str × Str))
    (name other value : Str) (hne : name ≠ other) :
    pathValueGet (pathValueSet pairs name value) other =
      pathValueGet pairs other := by
  induction pairs with
  | nil => simp [pathValueSet, pathValueGet, hne]
  | cons p ps ih =>
      obtain ⟨k, v⟩ := p
      by_cases hk : k = name
      · have hko : k ≠ other := by
          intro h; exact hne (hk ▸ h)
        have hkv : k = name := hk
        subst hkv
        simp [pathValueSet, pathValueGet, hne]
      · have hkv : k ≠ name := hk
        by_cases hko : k = other
        · subst hko
          simp [pathValueSet, pathValueGet, hkv]
        · have hkvo : k ≠ other := hko
          simp [pathValueSet, pathValueGet, hkv, hkvo, ih]

theorem nethttp_pathValueSet_idempotent (pairs : List (Str × Str))
    (name v1 v2 : Str) :
    pathValueSet (pathValueSet pairs name v1) name v2 =
      pathValueSet pairs name v2 := by
  induction pairs with
  | nil => simp [pathValueSet]
  | cons p ps ih =>
      obtain ⟨k, v⟩ := p
      by_cases hk : k = name
      · subst hk
        simp [pathValueSet]
      · simp [pathValueSet, hk, ih]

structure UrlParts where
  scheme : Str
  host : Str
  port : Nat
  escapedPath : Str
  forceQuery : Bool
  query : Str
  fragment : Str
  deriving DecidableEq, Repr

/-- `nethttp_request_target_path_only` (`nethttp.x:2663-2683`). -/
def requestTargetPathOnly (u : UrlParts) : Str :=
  (if u.scheme.isEmpty then []
   else u.scheme ++ lit "://" ++ u.host ++
     (if u.port > 0 then [58] ++ natStr u.port else [])) ++
  u.escapedPath ++
  (if u.forceQuery || !u.query.isEmpty then [63] ++ u.query else []) ++
  [35] ++ u.fragment

theorem nethttp_requestTargetPathOnly_examples :
    requestTargetPathOnly
        ⟨lit "https", lit "example.com", 443, lit "/a", false,
         lit "q=1", lit "f"⟩ = lit "https://example.com:443/a?q=1#f" ∧
    requestTargetPathOnly
        ⟨lit "http", lit "example.com", 0, lit "/a", false,
         [], []⟩ = lit "http://example.com/a#" ∧
    requestTargetPathOnly
        ⟨[], [], 0, lit "/a", true, [], []⟩ = lit "/a?#" := by decide

theorem nethttp_requestTargetPathOnly_no_scheme (u : UrlParts)
    (h : u.scheme = []) :
    requestTargetPathOnly u =
      u.escapedPath ++
        (if u.forceQuery || !u.query.isEmpty then [63] ++ u.query else []) ++
        [35] ++ u.fragment := by
  unfold requestTargetPathOnly
  simp [h]

def htmlEscapeChar (c : Nat) : Str :=
  if c = 38 then lit "&amp;"
  else if c = 60 then lit "&lt;"
  else if c = 62 then lit "&gt;"
  else if c = 34 then lit "&quot;"
  else if c = 39 then lit "&#39;"
  else [c]

/-- `nethttp_html_escape_attr` (`nethttp.x:2684-2706`). -/
def htmlEscapeAttr : Str → Str
  | [] => []
  | c :: cs => htmlEscapeChar c ++ htmlEscapeAttr cs

theorem nethttp_htmlEscapeAttr_examples :
    htmlEscapeAttr (lit "<a href=\"x\" & 'y'>") =
      lit "&lt;a href=&quot;x&quot; &amp; &#39;y&#39;&gt;" ∧
    htmlEscapeAttr (lit "plain-text_1") = lit "plain-text_1" := by decide

theorem nethttp_htmlEscapeAttr_length_ge (s : Str) :
    s.length ≤ (htmlEscapeAttr s).length := by
  induction s with
  | nil => simp [htmlEscapeAttr]
  | cons c cs ih =>
      have hc : 1 ≤ (htmlEscapeChar c).length := by
        unfold htmlEscapeChar
        split
        · decide
        · split
          · decide
          · split
            · decide
            · split
              · decide
              · split
                · decide
                · simp
      change (c :: cs).length ≤
        (htmlEscapeChar c ++ htmlEscapeAttr cs).length
      simp only [List.length_cons, List.length_append]
      omega

def hexDigit (d : Nat) : Nat :=
  if d < 10 then 48 + d else 87 + d

def hexLowerGo : Nat → Nat → Str
  | 0, _ => []
  | fuel + 1, n =>
      if n = 0 then []
      else hexLowerGo fuel (n / 16) ++ [hexDigit (n % 16)]

/-- `nethttp_hex_lower` (`nethttp.x:1062-1080`). -/
def hexLower (n : Nat) : Str :=
  if n = 0 then [48] else hexLowerGo (n + 1) n

/-- `nethttp_chunk_header` (`nethttp.x:1057-1061`). -/
def chunkHeader (n : Nat) : Str := hexLower n ++ [13, 10]

theorem nethttp_hexLower_chunkHeader_examples :
    hexLower 0 = lit "0" ∧
    hexLower 15 = lit "f" ∧
    hexLower 16 = lit "10" ∧
    hexLower 255 = lit "ff" ∧
    hexLower 4096 = lit "1000" ∧
    chunkHeader 10 = lit "a\r\n" ∧
    chunkHeader 0 = lit "0\r\n" := by decide

theorem nethttp_chunkHeader_length (n : Nat) :
    (chunkHeader n).length = (hexLower n).length + 2 := by
  unfold chunkHeader
  simp

def redirectMethod (method : Str) (status : Nat) : Str :=
  let upper := upperStr method
  if status = 301 ∨ status = 302 ∨ status = 303 then
    if upper = lit "GET" ∨ upper = lit "HEAD" then upper
    else lit "GET"
  else method

theorem nethttp_redirectMethod_examples :
    redirectMethod (lit "POST") 303 = lit "GET" ∧
    redirectMethod (lit "get") 302 = lit "GET" ∧
    redirectMethod (lit "head") 301 = lit "HEAD" ∧
    redirectMethod (lit "POST") 307 = lit "POST" ∧
    redirectMethod (lit "PUT") 308 = lit "PUT" := by decide

theorem nethttp_redirectMethod_preserved (method : Str) (status : Nat)
    (h301 : status ≠ 301) (h302 : status ≠ 302) (h303 : status ≠ 303) :
    redirectMethod method status = method := by
  unfold redirectMethod
  simp [h301, h302, h303]

/-- `nethttp_no_proxy_matches` (`nethttp.x:9257-9287`). -/
def noProxyMatches (noProxy host : Str) : Bool :=
  if noProxy.isEmpty then false
  else
    let lh := lowerStr host
    (splitOn 44 noProxy).any (fun entry0 =>
      let entry := lowerStr (trimAscii entry0)
      if entry.isEmpty then false
      else if entry = lit "*" then true
      else if entry = lh then true
      else
        let suffix := if strPrefix [46] entry then entry.drop 1 else entry
        if strSuffix lh ([46] ++ suffix) || lh == suffix then true
        else
          match findChar 58 entry with
          | some pos => entry.take pos == lh
          | none => false)

theorem nethttp_noProxyMatches_examples :
    noProxyMatches [] (lit "example.com") = false ∧
    noProxyMatches (lit "*") (lit "anything") = true ∧
    noProxyMatches (lit "Example.COM") (lit "example.com") = true ∧
    noProxyMatches (lit ".example.com") (lit "api.example.com") = true ∧
    noProxyMatches (lit ".example.com") (lit "example.com") = true ∧
    noProxyMatches (lit ".example.com") (lit "notexample.com") = false ∧
    noProxyMatches (lit "example.com:8080") (lit "example.com") = true ∧
    noProxyMatches (lit "foo, bar.com") (lit "x.bar.com") = true ∧
    noProxyMatches (lit "foo") (lit "xfoo") = false := by decide

end XDesign.Stdlib.NetHTTPMoreC
