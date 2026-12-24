/-
  XDesign.Stdlib.HTTPPlatformMore
  -------------------------------
  Additional Lean 4 contract models (core/Init only, no Mathlib) for pure
  helpers in six `stdlib` modules that were not covered (or only covered by
  isolated examples) in `StdlibHTTP2`, `StdlibHTTPSmallMore`, `StdlibNet2`,
  `StdlibNet2b`, `StdlibNetPath`, `StdlibPlatformFS`,
  `StdlibPlatformNetSync`, `StdlibTimeNetTextMore` and `StdlibExtMop`:

  * `stdlib/ext/http/http.x`             — canonical header keys, query value
    operations, join_path, URL Host-header formatting.
  * `stdlib/ext/http/httputil.x`          — host-only extraction, hop-by-hop
    header filter, reverse-proxy path combination, chunked writer state,
    client/server connection guards.
  * `stdlib/platform/net/neturl.x`        — host:port formatting, request-URI
    and escaped-path selection, URL conversion/defaults and immutable setters.
  * `stdlib/platform/net/netfinal.x`      — KeepAliveConfig/Dialer/ListenConfig
    defaults and setters, net.Pipe construction and pipe write guards.
  * `stdlib/platform/process/exec_ext.x`  — try_wait/wait state updates,
    process status mapping, pipe constructors, command setters, start_new_group
    defaults.
  * `stdlib/platform/time/timex.x`        — checked neg/abs/from-nanos/sub,
    checked duration division, subsecond micros/millis bounds, saturating
    multiplication and checked-constructor agreement.

  Conventions
  * Text/bytes are `List Nat` (character/byte codes).
  * Runtime, clock, socket, OS and thread primitives are abstract boundaries:
    their outcomes are parameters or option/result branches; only the pure
    record shaping, branching and arithmetic around them is proved.
  * No `sorry`, `admit`, custom axioms or `native_decide`; no `List.set` or
    `split_ifs`.  See `formal/ProofLedgerHTTPPlatformMore.md`.
-/

import Init

namespace XDesign.Stdlib.HTTPPlatformMore

abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map Char.toNat

-- ===========================================================================
-- Shared pure helpers
-- ===========================================================================

def containsChar (target : Nat) : Str → Bool
  | [] => false
  | c :: cs => c == target || containsChar target cs

theorem containsChar_true_iff (target : Nat) (s : Str) :
    containsChar target s = true ↔ target ∈ s := by
  induction s with
  | nil => simp [containsChar]
  | cons c cs ih =>
      unfold containsChar
      simp only [Bool.or_eq_true, beq_iff_eq, List.mem_cons]
      constructor
      · intro h
        rcases h with h | h
        · exact Or.inl h.symm
        · exact Or.inr (ih.mp h)
      · intro h
        rcases h with h | h
        · exact Or.inl h.symm
        · exact Or.inr (ih.mpr h)

theorem containsChar_false_iff (target : Nat) (s : Str) :
    containsChar target s = false ↔ target ∉ s := by
  have h := containsChar_true_iff target s
  constructor
  · intro hf hm
    have ht : containsChar target s = true := h.mpr hm
    rw [hf] at ht
    exact absurd ht (by decide)
  · intro hn
    cases hb : containsChar target s with
    | false => rfl
    | true => exact absurd (h.mp hb) hn

def startsWithStr : Str → Str → Bool
  | _, [] => true
  | [], _ :: _ => false
  | p :: ps, c :: cs => (p == c) && startsWithStr ps cs

def natStrAux : Nat → Nat → Str
  | 0, n => [48 + n % 10]
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else natStrAux fuel (n / 10) ++ [48 + n % 10]

def natStr (n : Nat) : Str := natStrAux (n + 1) n

def lowerChar (c : Nat) : Nat := if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def lowerStr : Str → Str
  | [] => []
  | c :: cs => lowerChar c :: lowerStr cs

-- ===========================================================================
-- 1. http.x (`stdlib/ext/http/http.x`)
-- ===========================================================================

/-- `http_is_token_char` (`http.x:159-168`): RFC 7230 tchar set. -/
def httpIsTokenChar (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57) || decide (65 ≤ c ∧ c ≤ 90) ||
    decide (97 ≤ c ∧ c ≤ 122) ||
    decide (c = 33 ∨ c = 35 ∨ c = 36 ∨ c = 37 ∨ c = 38) ||
    decide (c = 39 ∨ c = 42 ∨ c = 43 ∨ c = 45 ∨ c = 46) ||
    decide (c = 94 ∨ c = 95 ∨ c = 96 ∨ c = 124 ∨ c = 126)

/-- Capitalization state machine of `http_canonical_header_key`
    (`http.x:2357-2396`). -/
def canonKeyAux (upper : Bool) : Str → Str
  | [] => []
  | c :: cs =>
      if upper then
        let c' := if 97 ≤ c ∧ c ≤ 122 then c - 32 else c
        c' :: canonKeyAux false cs
      else if c = 45 then
        c :: canonKeyAux true cs
      else
        let c' := if 65 ≤ c ∧ c ≤ 90 then c + 32 else c
        c' :: canonKeyAux false cs

/-- `http_canonical_header_key`: leave empty or invalid keys untouched,
    otherwise canonicalize token letters (first and after `-` upper, rest
    lower). -/
def httpCanonicalHeaderKey (key : Str) : Str :=
  if key.all httpIsTokenChar then canonKeyAux true key else key

/-- A non-token key is returned unchanged (`http.x:2363-2368`). -/
theorem http_canonical_header_key_invalid (key : Str)
    (h : key.all httpIsTokenChar = false) :
    httpCanonicalHeaderKey key = key := by
  unfold httpCanonicalHeaderKey
  have hb : key.all httpIsTokenChar = false := h
  simp [hb]

theorem http_canonical_header_key_examples :
    httpCanonicalHeaderKey [] = [] ∧
    httpCanonicalHeaderKey (lit "content-type") = lit "Content-Type" ∧
    httpCanonicalHeaderKey (lit "x-forwarded-for") = lit "X-Forwarded-For" ∧
    httpCanonicalHeaderKey (lit "ETag") = lit "Etag" ∧
    httpCanonicalHeaderKey (lit "bad name") = lit "bad name" := by decide

/-- Pair list model of `QueryValues` (`http.x:2206-2313`). -/
def queryGetAll (key : Str) (q : List (Str × Str)) : List Str :=
  (q.filter (fun p => p.1 == key)).map Prod.snd

def queryAdd (q : List (Str × Str)) (key value : Str) : List (Str × Str) :=
  q ++ [(key, value)]

def queryRemove (q : List (Str × Str)) (key : Str) : List (Str × Str) :=
  q.filter (fun p => p.1 != key)

def querySet (q : List (Str × Str)) (key value : Str) : List (Str × Str) :=
  queryRemove q key ++ [(key, value)]

/-- `http_headers_get_all`-style key lookup after `http_query_set`: the set key
    yields exactly the new value, regardless of prior duplicates. -/
theorem http_query_set_getAll (q : List (Str × Str)) (key value : Str) :
    queryGetAll key (querySet q key value) = [value] := by
  unfold queryGetAll querySet queryRemove
  rw [List.filter_append]
  have hdrop : (q.filter (fun p => p.1 != key)).filter (fun p => p.1 == key) = [] := by
    induction q with
    | nil => rfl
    | cons p ps ih =>
        by_cases h : p.1 = key
        · have hne : (p.1 != key) = false := by simp [h]
          have hfilter : (p :: ps).filter (fun p => p.1 != key) =
              ps.filter (fun p => p.1 != key) := by
            simp [List.filter, hne]
          rw [hfilter]
          exact ih
        · have hne : (p.1 != key) = true := by simp [h]
          have hbeq : (p.1 == key) = false := by simp [h]
          have hfilter : (p :: ps).filter (fun p => p.1 != key) =
              p :: ps.filter (fun p => p.1 != key) := by
            simp [List.filter, hne]
          rw [hfilter]
          have houter : (p :: ps.filter (fun p => p.1 != key)).filter (fun p => p.1 == key) =
              (ps.filter (fun p => p.1 != key)).filter (fun p => p.1 == key) := by
            simp [List.filter, hbeq]
          rw [houter]
          exact ih
  rw [hdrop]
  simp

/-- `http_query_remove` drops every occurrence of the key. -/
theorem http_query_remove_getAll_nil (q : List (Str × Str)) (key : Str) :
    queryGetAll key (queryRemove q key) = [] := by
  unfold queryGetAll queryRemove
  have hdrop : (q.filter (fun p => p.1 != key)).filter (fun p => p.1 == key) = [] := by
    induction q with
    | nil => rfl
    | cons p ps ih =>
        by_cases h : p.1 = key
        · have hne : (p.1 != key) = false := by simp [h]
          have hfilter : (p :: ps).filter (fun p => p.1 != key) =
              ps.filter (fun p => p.1 != key) := by
            simp [List.filter, hne]
          rw [hfilter]
          exact ih
        · have hne : (p.1 != key) = true := by simp [h]
          have hbeq : (p.1 == key) = false := by simp [h]
          have hfilter : (p :: ps).filter (fun p => p.1 != key) =
              p :: ps.filter (fun p => p.1 != key) := by
            simp [List.filter, hne]
          rw [hfilter]
          have houter : (p :: ps.filter (fun p => p.1 != key)).filter (fun p => p.1 == key) =
              (ps.filter (fun p => p.1 != key)).filter (fun p => p.1 == key) := by
            simp [List.filter, hbeq]
          rw [houter]
          exact ih
  rw [hdrop]
  simp

/-- `http_join_path` (`http.x:2182-2200`): append path elements with a single
    `/` separator unless the accumulated output ends with `/` or the piece
    starts with `/`; empty pieces are skipped. -/
def httpJoinPathAux : Str → List Str → Str
  | out, [] => out
  | out, piece :: rest =>
      if piece = [] then httpJoinPathAux out rest
      else
        let needsSep :=
          !out.isEmpty && out.getLast? != some 47 && piece.head? != some 47
        let sep := if needsSep then [47] else []
        httpJoinPathAux (out ++ sep ++ piece) rest

def httpJoinPath (base : Str) (elements : List Str) : Str :=
  httpJoinPathAux base elements

theorem http_join_path_prefix (base : Str) (elements : List Str) :
    ∃ tail, httpJoinPath base elements = base ++ tail := by
  change ∃ tail, httpJoinPathAux base elements = base ++ tail
  induction elements generalizing base with
  | nil => exact ⟨[], by rw [httpJoinPathAux.eq_1]; simp⟩
  | cons piece rest ih =>
      unfold httpJoinPathAux
      by_cases hp : piece = []
      · simp only [hp, ↓reduceIte]
        exact ih base
      · simp only [hp, ↓reduceIte]
        obtain ⟨tail, htail⟩ := ih
          (base ++ (if !base.isEmpty && base.getLast? != some 47 && piece.head? != some 47
                    then [47] else []) ++ piece)
        refine ⟨(if !base.isEmpty && base.getLast? != some 47 && piece.head? != some 47
                  then [47] else []) ++ piece ++ tail, ?_⟩
        rw [htail]
        simp [List.append_assoc]

theorem http_join_path_empty_piece (base : Str) (rest : List Str) :
    httpJoinPath base ([] :: rest) = httpJoinPath base rest := by
  unfold httpJoinPath
  rw [httpJoinPathAux.eq_2]
  simp

theorem http_join_path_examples :
    httpJoinPath (lit "") [lit "a", lit "b"] = lit "a/b" ∧
    httpJoinPath (lit "/a/") [lit "b"] = lit "/a/b" ∧
    httpJoinPath (lit "/a") [lit "/b"] = lit "/a/b" ∧
    httpJoinPath (lit "/a") [lit "", lit "b"] = lit "/a/b" := by decide

/-- `http_format_host` (`http.x:461-466`): bracket hosts containing `:`. -/
def httpFormatHost (host : Str) : Str :=
  if containsChar 58 host then [91] ++ host ++ [93] else host

/-- `http_default_port` (`http.x:444-452`). -/
def httpDefaultPort (scheme : Str) : Nat :=
  if scheme = lit "http" then 80
  else if scheme = lit "https" then 443
  else 0

/-- `http_url_host_header` (`http.x:493-500`): formatted host plus a port
    suffix only when the port is non-zero and differs from the scheme
    default. -/
def httpHostHeader (scheme host : Str) (port : Nat) : Str :=
  let value := httpFormatHost host
  if port > 0 && port != httpDefaultPort scheme then
    value ++ [58] ++ natStr port
  else value

theorem http_host_header_laws (host : Str) (port : Nat) :
    httpDefaultPort (lit "http") = 80 ∧
    httpDefaultPort (lit "https") = 443 ∧
    httpDefaultPort (lit "ftp") = 0 ∧
    (¬ 58 ∈ host → httpFormatHost host = host) ∧
    (58 ∈ host → httpFormatHost host = [91] ++ host ++ [93]) ∧
    httpHostHeader (lit "http") host 0 = httpFormatHost host ∧
    httpHostHeader (lit "http") host 80 = httpFormatHost host ∧
    httpHostHeader (lit "https") host 443 = httpFormatHost host ∧
    (port > 0 → port ≠ 80 → port ≠ 443 →
      httpHostHeader (lit "ftp") host port =
        httpFormatHost host ++ [58] ++ natStr port) := by
  refine ⟨by decide, by decide, by decide, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold httpFormatHost
    have hb := (containsChar_false_iff 58 host).mpr h
    simp [hb]
  · intro h
    unfold httpFormatHost
    have hb := (containsChar_true_iff 58 host).mpr h
    simp [hb]
  · unfold httpHostHeader httpDefaultPort
    simp
  · unfold httpHostHeader httpDefaultPort
    simp
  · unfold httpHostHeader httpDefaultPort
    have hne : (lit "https" = lit "http") = False := by decide
    simp [hne]
  · intro hp _h80 _h443
    unfold httpHostHeader httpDefaultPort
    have h0 : port ≠ 0 := by omega
    have hf : (lit "ftp" = lit "http") = False := by decide
    have hs : (lit "ftp" = lit "https") = False := by decide
    have hne : (port != 0) = true := by simp [h0]
    simp [hf, hs, hp, hne]

-- ===========================================================================
-- 2. httputil.x (`stdlib/ext/http/httputil.x`)
-- ===========================================================================

/-- Non-empty all-digit predicate used by `httputil_host_only`
    (`httputil.x:154-179`): the suffix after the last colon must be at least
    one ASCII digit. -/
def isDigitH (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def allDigitsH : Str → Bool
  | [] => false
  | c :: cs => isDigitH c && cs.all isDigitH

/-- Contents of a bracketed host before the first `]` (source uses
    `strings.find(address, "]")`). -/
def bracketHost : Str → Option Str
  | [] => none
  | c :: cs =>
      if c = 93 then some []
      else
        match bracketHost cs with
        | some inside => some (c :: inside)
        | none => none

/-- Scan `s.reverse` to split at the last `:` of `s`. -/
def lastColonScan : Str → Str → Option (Str × Str)
  | [], _ => none
  | c :: cs, suffixRev =>
      if c = 58 then some (cs.reverse, suffixRev.reverse)
      else lastColonScan cs (c :: suffixRev)

def splitLastColon (s : Str) : Option (Str × Str) :=
  lastColonScan s.reverse []

/-- `httputil_host_only`: strip a bracketed IPv6 literal or a `:digits`
    port suffix from a remote address; otherwise return the address. -/
def hostOnly (s : Str) : Str :=
  match s with
  | [] => []
  | c :: rest =>
      if c = 91 then
        match bracketHost rest with
        | some inside => inside
        | none => c :: rest
      else
        match splitLastColon (c :: rest) with
        | some (pre, after) => if allDigitsH after then pre else c :: rest
        | none => c :: rest

theorem httputil_host_only_basic (s : Str) (hcol : 58 ∉ s)
    (hb : s.head? ≠ some 91) : hostOnly s = s := by
  have hnone : splitLastColon s = none := by
    unfold splitLastColon
    have hrev : ∀ (r : Str) (acc : Str),
        (∀ x ∈ r, x ≠ 58) → lastColonScan r acc = none := by
      intro r
      induction r with
      | nil => intro acc _; rfl
      | cons c cs ih =>
          intro acc h
          have hc : c ≠ 58 := h c (by simp)
          have hcs : ∀ x ∈ cs, x ≠ 58 := fun x hx => h x (by simp [hx])
          have hrec := ih (c :: acc) hcs
          simp [lastColonScan, hc, hrec]
    exact hrev s.reverse [] (by
      intro x hx
      have hxs : x ∈ s := List.mem_reverse.mp hx
      intro hx58
      apply hcol
      rw [← hx58]
      exact hxs)
  cases s with
  | nil => rfl
  | cons c cs =>
      have hc : c ≠ 91 := by
        intro h
        apply hb
        simp [h]
      unfold hostOnly
      simp [hc, hnone]

theorem httputil_host_only_bracketed (pre rest : Str)
    (h : ∀ x ∈ pre, x ≠ 93) :
    hostOnly (91 :: (pre ++ 93 :: rest)) = pre := by
  have hbr : bracketHost (pre ++ 93 :: rest) = some pre := by
    induction pre with
    | nil => rfl
    | cons c cs ih =>
        have hc : c ≠ 93 := h c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ 93 := fun x hx => h x (by simp [hx])
        simp [bracketHost, hc, ih hcs]
  unfold hostOnly
  simp [hbr]

theorem httputil_host_only_port_split (s pre after : Str)
    (hb : s.head? ≠ some 91)
    (hsplit : splitLastColon s = some (pre, after))
    (hdig : allDigitsH after = true) :
    hostOnly s = pre := by
  cases s with
  | nil => simp [splitLastColon, lastColonScan] at hsplit
  | cons c cs =>
      have hc : c ≠ 91 := by
        intro h
        apply hb
        simp [h]
      unfold hostOnly
      simp [hc, hsplit, hdig]

theorem httputil_host_only_examples :
    hostOnly (lit "127.0.0.1") = lit "127.0.0.1" ∧
    hostOnly (lit "example.com:8080") = lit "example.com" ∧
    hostOnly (lit "[::1]:80") = lit "::1" ∧
    hostOnly (lit "host:") = lit "host:" ∧
    hostOnly (lit "host:abc") = lit "host:abc" ∧
    hostOnly (lit "") = lit "" := by decide

/-- Canonical hop-by-hop headers from `httputil_hop_header`
    (`httputil.x:390-399`). -/
def httputilHopNames : List Str :=
  [lit "connection", lit "keep-alive", lit "proxy-authenticate",
   lit "proxy-authorization", lit "te", lit "trailer", lit "trailers",
   lit "transfer-encoding", lit "upgrade"]

def httputilHopHeader (name : Str) : Bool :=
  decide (lowerStr name ∈ httputilHopNames)

theorem httputil_hop_header_iff (name : Str) :
    httputilHopHeader name = true ↔ lowerStr name ∈ httputilHopNames := by
  unfold httputilHopHeader
  simp

/-- Reverse-proxy target/request path combination (`httputil.x:102-119` and
    `364-374`): empty components become `/`; a `/` at the end of the target
    and a `/` at the start of the request path are merged into one. -/
def httputilCombinePath (targetPath outPath : Str) : Str :=
  let tp := if targetPath = [] then [47] else targetPath
  let op := if outPath = [] then [47] else outPath
  if tp.getLast? = some 47 && op.head? = some 47 then
    tp ++ op.drop 1
  else
    tp ++ op

theorem httputil_combine_path_laws (targetPath outPath : Str) :
    (targetPath = [] →
      httputilCombinePath [] outPath =
        (if outPath = [] then [47]
         else if outPath.head? = some 47 then outPath else 47 :: outPath)) ∧
    httputilCombinePath targetPath outPath ≠ [] ∧
    ((if targetPath = [] then [47] else targetPath).getLast? = some 47 →
      (if outPath = [] then [47] else outPath).head? = some 47 →
      httputilCombinePath targetPath outPath =
        (if targetPath = [] then [47] else targetPath) ++
          (if outPath = [] then [47] else outPath).drop 1) := by
  refine ⟨?_, ?_, ?_⟩
  · intro _ht
    cases outPath with
    | nil =>
        unfold httputilCombinePath
        simp
    | cons c cs =>
        unfold httputilCombinePath
        by_cases hc : c = 47 <;> simp [hc]
  · unfold httputilCombinePath
    dsimp only
    have hne_append : ∀ (a b : Str), a ≠ [] → a ++ b ≠ [] := by
      intro a b ha h
      cases a with
      | nil => exact ha rfl
      | cons x xs => simp at h
    have htpne : (if targetPath = [] then [47] else targetPath) ≠ [] := by
      by_cases h : targetPath = [] <;> simp [h]
    by_cases hc : ((if targetPath = [] then [47] else targetPath).getLast? = some 47 &&
        (if outPath = [] then [47] else outPath).head? = some 47) = true
    · simp only [hc, ite_true]
      exact hne_append _ _ htpne
    · have hcf : ((if targetPath = [] then [47] else targetPath).getLast? = some 47 &&
          (if outPath = [] then [47] else outPath).head? = some 47) = false := by
        cases hb : ((if targetPath = [] then [47] else targetPath).getLast? = some 47 &&
            (if outPath = [] then [47] else outPath).head? = some 47) with
        | false => rfl
        | true => exact absurd hb hc
      simp only [hcf]
      exact hne_append _ _ htpne
  · intro ht ho
    unfold httputilCombinePath
    simp [ht, ho]

theorem httputil_combine_path_examples :
    httputilCombinePath [] [] = lit "/" ∧
    httputilCombinePath [] (lit "/x") = lit "/x" ∧
    httputilCombinePath [] (lit "x") = lit "/x" ∧
    httputilCombinePath (lit "/api/") (lit "/v1") = lit "/api/v1" ∧
    httputilCombinePath (lit "/api") (lit "/v1") = lit "/api/v1" ∧
    httputilCombinePath (lit "/api") (lit "v1") = lit "/apiv1" := by decide

/-- State of `httputil_new_chunked_writer` / write / close
    (`httputil.x:623-654`).  `hex` abstracts `nethttp.hex_lower`. -/
structure HttputilChunkWriter where
  output : Str
  closed : Bool
deriving DecidableEq, Repr

def httputilChunkWrite (hex : Nat → Str) (w : HttputilChunkWriter)
    (chunk : Str) : Option (Nat × HttputilChunkWriter) :=
  if w.closed then none
  else if chunk = [] then some (0, w)
  else
    some (chunk.length,
      { output := w.output ++ hex chunk.length ++ [13, 10] ++ chunk ++ [13, 10],
        closed := w.closed })

def httputilChunkClose (w : HttputilChunkWriter) : HttputilChunkWriter :=
  if w.closed then w
  else { output := w.output ++ [48, 13, 10, 13, 10], closed := true }

theorem httputil_chunk_write_laws (hex : Nat → Str) (w : HttputilChunkWriter) :
    (w.closed = true → httputilChunkWrite hex w [] = none) ∧
    (w.closed = false → httputilChunkWrite hex w [] = some (0, w)) ∧
    (w.closed = false → ∀ chunk, chunk ≠ [] →
      httputilChunkWrite hex w chunk =
        some (chunk.length,
          { output := w.output ++ hex chunk.length ++ [13, 10] ++ chunk ++ [13, 10],
            closed := false })) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [httputilChunkWrite, h]
  · intro h
    simp [httputilChunkWrite, h]
  · intro h chunk hc
    simp [httputilChunkWrite, h, hc]

theorem httputil_chunk_close_laws (w : HttputilChunkWriter) :
    httputilChunkClose (httputilChunkClose w) = httputilChunkClose w ∧
    (httputilChunkClose w).closed = true ∧
    (w.closed = true → httputilChunkClose w = w) ∧
    (w.closed = false →
      (httputilChunkClose w).output = w.output ++ [48, 13, 10, 13, 10]) := by
  unfold httputilChunkClose
  by_cases h : w.closed = true
  · simp [h]
  · have hf : w.closed = false := by
      cases hb : w.closed with
      | false => rfl
      | true => exact absurd hb h
    simp [hf]

/-- Common closed/hijacked guard state shared by
    `HttputilClientConn` / `HttputilServerConn` (`httputil.x:677-793`). -/
structure HttputilConnState where
  closed : Bool
  hijacked : Bool
  pending : Nat
  buffered : Str
deriving DecidableEq, Repr

def httputilConnGuard (c : HttputilConnState) : Bool :=
  !c.closed && !c.hijacked

def httputilConnClose (c : HttputilConnState) : HttputilConnState :=
  if c.closed then c else { c with closed := true }

def httputilConnHijack (c : HttputilConnState) : Option HttputilConnState :=
  if httputilConnGuard c then some { c with hijacked := true } else none

theorem httputil_conn_state_laws (c : HttputilConnState) :
    (c.closed = true → httputilConnClose c = c) ∧
    (c.closed = false →
      (httputilConnClose c).closed = true ∧
      (httputilConnClose c).hijacked = c.hijacked ∧
      (httputilConnClose c).pending = c.pending ∧
      (httputilConnClose c).buffered = c.buffered) ∧
    httputilConnClose (httputilConnClose c) = httputilConnClose c ∧
    (httputilConnGuard c = true ↔ c.closed = false ∧ c.hijacked = false) ∧
    (c.closed = true ∨ c.hijacked = true → httputilConnHijack c = none) ∧
    (c.closed = false → c.hijacked = false →
      ∃ c', httputilConnHijack c = some c' ∧ c'.hijacked = true ∧
        c'.closed = false ∧ c'.pending = c.pending ∧
        c'.buffered = c.buffered) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold httputilConnClose
    simp [h]
  · intro h
    unfold httputilConnClose
    simp [h]
  · unfold httputilConnClose
    by_cases h : c.closed = true
    · simp [h]
    · have hf : c.closed = false := by
        cases hb : c.closed with
        | false => rfl
        | true => exact absurd hb h
      simp [hf]
  · unfold httputilConnGuard
    by_cases h1 : c.closed = false <;> by_cases h2 : c.hijacked = false <;>
        simp [h1, h2]
  · intro h
    unfold httputilConnHijack httputilConnGuard
    rcases h with hc | hh
    · simp [hc]
    · simp [hh]
  · intro hc hh
    refine ⟨{ c with hijacked := true }, ?_, rfl, ?_, ?_, ?_⟩
    · unfold httputilConnHijack httputilConnGuard
      simp [hc, hh]
    · simp [hc]
    · rfl
    · rfl

-- ===========================================================================
-- 3. neturl.x (`stdlib/platform/net/neturl.x`)
-- ===========================================================================

/-- Host-part formatting from `neturl_format_host_port`
    (`neturl.x:437-452`): bracket a host containing `:` unless it is already
    wrapped in `[...]`.  `esc` abstracts `neturl_escape_host`. -/
def neturlFormatHostPart (esc : Str → Str) (host : Str) : Str :=
  let eh := esc host
  if containsChar 58 host &&
      !(host.head? == some 91 && host.getLast? == some 93) then
    [91] ++ eh ++ [93]
  else eh

/-- `:port` suffix of `neturl_format_host_port`: omitted for port 0. -/
def neturlPortSuffix (port : Nat) : Str :=
  if port > 0 then [58] ++ natStr port else []

def neturlFormatHostPort (esc : Str → Str) (host : Str) (port : Nat) : Str :=
  neturlFormatHostPart esc host ++ neturlPortSuffix port

theorem neturl_format_host_port_no_colon (esc : Str → Str) (host : Str) (port : Nat)
    (h : 58 ∉ host) :
    neturlFormatHostPort esc host port = esc host ++ neturlPortSuffix port := by
  unfold neturlFormatHostPort neturlFormatHostPart
  have hb : containsChar 58 host = false := (containsChar_false_iff 58 host).mpr h
  simp [hb]

theorem neturl_format_host_port_bracket (esc : Str → Str) (host : Str) :
    (containsChar 58 host = false → neturlFormatHostPart esc host = esc host) ∧
    ((host.head? == some 91 && host.getLast? == some 93) = true →
      neturlFormatHostPart esc host = esc host) ∧
    (containsChar 58 host = true →
      (host.head? == some 91 && host.getLast? == some 93) = false →
      neturlFormatHostPart esc host = [91] ++ esc host ++ [93]) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hc
    unfold neturlFormatHostPart
    simp [hc]
  · intro hb
    unfold neturlFormatHostPart
    simp [hb]
  · intro hc hb
    unfold neturlFormatHostPart
    simp [hc, hb]

theorem neturl_format_host_port_port_rules (esc : Str → Str) (host : Str) (port : Nat) :
    neturlFormatHostPort esc host 0 = neturlFormatHostPart esc host ∧
    (port > 0 →
      neturlFormatHostPort esc host port =
        neturlFormatHostPart esc host ++ [58] ++ natStr port) := by
  constructor
  · unfold neturlFormatHostPort neturlPortSuffix
    simp
  · intro hp
    unfold neturlFormatHostPort neturlPortSuffix
    simp [hp]

theorem neturl_format_host_port_examples :
    neturlFormatHostPort (fun s => s) (lit "example.com") 80 =
      lit "example.com:80" ∧
    neturlFormatHostPort (fun s => s) (lit "::1") 0 = lit "[::1]" ∧
    neturlFormatHostPort (fun s => s) (lit "[::1]") 443 = lit "[::1]:443" ∧
    neturlFormatHostPort (fun s => s) (lit "fe80::1") 8080 =
      lit "[fe80::1]:8080" ∧
    neturlFormatHostPort (fun s => s) (lit "localhost") 0 = lit "localhost" := by decide

/-- Opaque part starting with `//` is prefixed by the scheme in request-URI
    form (`neturl.x:514-526`). -/
def neturlHasDoubleSlash : Str → Bool
  | 47 :: 47 :: _ => true
  | _ => false

def neturlBaseUri (scheme opq pathEsc : Str) : Str :=
  if opq = [] then
    if pathEsc = [] then [47] else pathEsc
  else if neturlHasDoubleSlash opq then
    scheme ++ [58] ++ opq
  else opq

def neturlRequestUri (scheme opq pathEsc query : Str) (forceQuery : Bool) : Str :=
  let base := neturlBaseUri scheme opq pathEsc
  if forceQuery = true ∨ query ≠ [] then
    base ++ [63] ++ query
  else base

theorem neturl_request_uri_laws (scheme opq pathEsc query : Str) (fq : Bool) :
    neturlRequestUri scheme [] [] [] false = [47] ∧
    neturlRequestUri scheme [] pathEsc [] false =
      (if pathEsc = [] then [47] else pathEsc) ∧
    ((fq = true ∨ query ≠ []) →
      neturlRequestUri scheme opq pathEsc query fq =
        neturlBaseUri scheme opq pathEsc ++ [63] ++ query) ∧
    (fq = false → query = [] →
      neturlRequestUri scheme opq pathEsc query fq =
        neturlBaseUri scheme opq pathEsc) ∧
    (∀ rest, neturlBaseUri scheme (47 :: 47 :: rest) pathEsc =
      scheme ++ [58] ++ 47 :: 47 :: rest) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · unfold neturlRequestUri neturlBaseUri
    simp
  · unfold neturlRequestUri neturlBaseUri
    simp
  · intro h
    unfold neturlRequestUri
    simp [h]
  · intro h1 h2
    unfold neturlRequestUri
    simp [h1, h2]
  · intro rest
    unfold neturlBaseUri neturlHasDoubleSlash
    simp

/-- Raw-path selection from `neturl_escaped_path` (`neturl.x:412-423`):
    `useRaw` represents `raw_path ≠ "" ∧ valid_encoded ∧ unescape = path`. -/
def neturlEscapedPath (useRaw : Bool) (raw path : Str) (esc : Str → Str) : Str :=
  if useRaw then raw
  else if path = [42] then [42]
  else esc path

theorem neturl_escaped_path_rules (raw path : Str) (esc : Str → Str) :
    neturlEscapedPath true raw path esc = raw ∧
    neturlEscapedPath false raw [42] esc = [42] ∧
    (path ≠ [42] → neturlEscapedPath false raw path esc = esc path) := by
  unfold neturlEscapedPath
  refine ⟨by simp, by simp, ?_⟩
  intro h
  simp [h]

/-- Slim base URL record corresponding to `http.Url`. -/
structure NeturlBaseM where
  scheme : Str
  host : Str
  port : Nat
  path : Str
  query : Str
  fragment : Str
deriving DecidableEq, Repr

/-- `NeturlUrl` record (`neturl.x:21-34`). -/
structure NeturlUrlM where
  scheme : Str
  opq : Str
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
deriving DecidableEq, Repr

/-- `neturl_from_url` (`neturl.x:330-344`): defaults all extended fields. -/
def neturlFromUrl (u : NeturlBaseM) : NeturlUrlM :=
  { scheme := u.scheme, opq := [], user := none, host := u.host, port := u.port,
    path := u.path, rawPath := [], omitHost := false, forceQuery := false,
    query := u.query, fragment := u.fragment, rawFragment := [] }

/-- `neturl_to_url` (`neturl.x:346-356`): empty path becomes `/`. -/
def neturlToUrl (u : NeturlUrlM) : NeturlBaseM :=
  { scheme := u.scheme, host := u.host, port := u.port,
    path := (if u.path = [] then [47] else u.path),
    query := u.query, fragment := u.fragment }

theorem neturl_to_from_url_laws (u : NeturlBaseM) :
    (neturlFromUrl u).opq = [] ∧
    (neturlFromUrl u).user = none ∧
    (neturlFromUrl u).rawPath = [] ∧
    (neturlFromUrl u).omitHost = false ∧
    (neturlFromUrl u).forceQuery = false ∧
    (neturlFromUrl u).rawFragment = [] ∧
    (neturlFromUrl u).scheme = u.scheme ∧
    (neturlFromUrl u).host = u.host ∧
    (neturlFromUrl u).port = u.port ∧
    (neturlFromUrl u).path = u.path ∧
    (neturlFromUrl u).query = u.query ∧
    (neturlFromUrl u).fragment = u.fragment ∧
    (neturlToUrl (neturlFromUrl u)).path =
      (if u.path = [] then [47] else u.path) ∧
    (neturlToUrl (neturlFromUrl u)).scheme = u.scheme ∧
    (neturlToUrl (neturlFromUrl u)).host = u.host ∧
    (neturlToUrl (neturlFromUrl u)).port = u.port ∧
    (neturlToUrl (neturlFromUrl u)).query = u.query ∧
    (neturlToUrl (neturlFromUrl u)).fragment = u.fragment ∧
    (∀ p : NeturlUrlM, (neturlToUrl p).path =
      (if p.path = [] then [47] else p.path)) := by
  simp [neturlFromUrl, neturlToUrl]
  rfl

def neturlWithUser (u : NeturlUrlM) (user : Option Str) : NeturlUrlM :=
  { u with user := user }

def neturlWithOpaque (u : NeturlUrlM) (opq : Str) : NeturlUrlM :=
  { u with opq := opq }

def neturlWithForceQuery (u : NeturlUrlM) (fq : Bool) : NeturlUrlM :=
  { u with forceQuery := fq }

def neturlWithOmitHost (u : NeturlUrlM) (oh : Bool) : NeturlUrlM :=
  { u with omitHost := oh }

theorem neturl_with_setters_preserve (u : NeturlUrlM) (user : Option Str)
    (opq : Str) (fq oh : Bool) :
    (neturlWithUser u user).user = user ∧
    (neturlWithUser u user).host = u.host ∧
    (neturlWithUser u user).path = u.path ∧
    (neturlWithOpaque u opq).opq = opq ∧
    (neturlWithOpaque u opq).scheme = u.scheme ∧
    (neturlWithOpaque u opq).host = u.host ∧
    (neturlWithForceQuery u fq).forceQuery = fq ∧
    (neturlWithForceQuery u fq).query = u.query ∧
    (neturlWithOmitHost u oh).omitHost = oh ∧
    (neturlWithOmitHost u oh).host = u.host ∧
    (neturlWithOmitHost u oh).port = u.port := by
  simp [neturlWithUser, neturlWithOpaque, neturlWithForceQuery, neturlWithOmitHost]

-- ===========================================================================
-- 4. netfinal.x (`stdlib/platform/net/netfinal.x`)
-- ===========================================================================

section Netfinal

structure NetfinalKeepAliveConfig where
  enable : Bool
  idle : Nat
  interval : Nat
  count : Nat
deriving DecidableEq, Repr

def netfinalKeepAliveNew : NetfinalKeepAliveConfig :=
  { enable := false, idle := 0, interval := 0, count := 0 }

def netfinalKeepAliveEnable (c : NetfinalKeepAliveConfig) : Bool := c.enable
def netfinalKeepAliveIdle (c : NetfinalKeepAliveConfig) : Nat := c.idle
def netfinalKeepAliveInterval (c : NetfinalKeepAliveConfig) : Nat := c.interval
def netfinalKeepAliveCount (c : NetfinalKeepAliveConfig) : Nat := c.count

/-- `NetfinalDialer` record (`netfinal.x:144-157`) with function hooks
    abstracted to option-presence placeholders. -/
structure NetfinalDialerM where
  timeout : Nat
  deadline : Option Int
  cancel : Option Bool
  control : Option Bool
  controlContext : Option Bool
  dualStack : Bool
  fallbackDelay : Nat
  keepAlive : Nat
  keepAliveConfig : NetfinalKeepAliveConfig
  localAddr : Option Nat
  resolver : Option Nat
  multipathTcp : Bool
deriving DecidableEq, Repr

def netfinalDialerNew : NetfinalDialerM :=
  { timeout := 0, deadline := none, cancel := none, control := none,
    controlContext := none, dualStack := false,
    fallbackDelay := 300 * 1000000, keepAlive := 0,
    keepAliveConfig := netfinalKeepAliveNew, localAddr := none,
    resolver := none, multipathTcp := false }

def netfinalDialerMultipathTcp (d : NetfinalDialerM) : Bool := d.multipathTcp

def netfinalDialerSetMultipathTcp (d : NetfinalDialerM) (b : Bool) : NetfinalDialerM :=
  { d with multipathTcp := b }

/-- `NetfinalListenConfig` record (`netfinal.x:435-440`). -/
structure NetfinalListenConfigM where
  control : Option Bool
  keepAlive : Nat
  keepAliveConfig : NetfinalKeepAliveConfig
  multipathTcp : Bool
deriving DecidableEq, Repr

def netfinalListenConfigNew : NetfinalListenConfigM :=
  { control := none, keepAlive := 0,
    keepAliveConfig := netfinalKeepAliveNew, multipathTcp := false }

def netfinalListenConfigMultipathTcp (c : NetfinalListenConfigM) : Bool := c.multipathTcp

def netfinalListenConfigSetMultipathTcp (c : NetfinalListenConfigM) (b : Bool) :
    NetfinalListenConfigM :=
  { c with multipathTcp := b }

theorem netfinal_keepalive_config_new_fields :
    netfinalKeepAliveNew.enable = false ∧
    netfinalKeepAliveNew.idle = 0 ∧
    netfinalKeepAliveNew.interval = 0 ∧
    netfinalKeepAliveNew.count = 0 ∧
    (∀ c : NetfinalKeepAliveConfig,
      netfinalKeepAliveEnable c = c.enable ∧
      netfinalKeepAliveIdle c = c.idle ∧
      netfinalKeepAliveInterval c = c.interval ∧
      netfinalKeepAliveCount c = c.count) := by
  simp [netfinalKeepAliveNew, netfinalKeepAliveEnable, netfinalKeepAliveIdle,
    netfinalKeepAliveInterval, netfinalKeepAliveCount]

theorem netfinal_dialer_new_fields :
    netfinalDialerNew.timeout = 0 ∧
    netfinalDialerNew.deadline = none ∧
    netfinalDialerNew.cancel = none ∧
    netfinalDialerNew.control = none ∧
    netfinalDialerNew.controlContext = none ∧
    netfinalDialerNew.dualStack = false ∧
    netfinalDialerNew.fallbackDelay = 300000000 ∧
    netfinalDialerNew.keepAlive = 0 ∧
    netfinalDialerNew.keepAliveConfig = netfinalKeepAliveNew ∧
    netfinalDialerNew.localAddr = none ∧
    netfinalDialerNew.resolver = none ∧
    netfinalDialerNew.multipathTcp = false ∧
    netfinalDialerMultipathTcp netfinalDialerNew = false := by
  simp [netfinalDialerNew, netfinalKeepAliveNew, netfinalDialerMultipathTcp]

theorem netfinal_listen_config_new_fields :
    netfinalListenConfigNew.control = none ∧
    netfinalListenConfigNew.keepAlive = 0 ∧
    netfinalListenConfigNew.keepAliveConfig = netfinalKeepAliveNew ∧
    netfinalListenConfigNew.multipathTcp = false ∧
    netfinalListenConfigMultipathTcp netfinalListenConfigNew = false := by
  simp [netfinalListenConfigNew, netfinalKeepAliveNew,
    netfinalListenConfigMultipathTcp]

theorem netfinal_multipath_setter_laws (d : NetfinalDialerM)
    (c : NetfinalListenConfigM) (b : Bool) :
    netfinalDialerMultipathTcp (netfinalDialerSetMultipathTcp d b) = b ∧
    (netfinalDialerSetMultipathTcp d b).timeout = d.timeout ∧
    (netfinalDialerSetMultipathTcp d b).fallbackDelay = d.fallbackDelay ∧
    (netfinalDialerSetMultipathTcp d b).keepAliveConfig = d.keepAliveConfig ∧
    netfinalListenConfigMultipathTcp (netfinalListenConfigSetMultipathTcp c b) = b ∧
    (netfinalListenConfigSetMultipathTcp c b).keepAlive = c.keepAlive ∧
    (netfinalListenConfigSetMultipathTcp c b).control = c.control ∧
    (netfinalListenConfigSetMultipathTcp c b).keepAliveConfig =
      c.keepAliveConfig := by
  simp [netfinalDialerMultipathTcp, netfinalDialerSetMultipathTcp,
    netfinalListenConfigMultipathTcp, netfinalListenConfigSetMultipathTcp]

/-- Pipe direction state (`netfinal.x:774-784`); `id` abstracts the distinct
    mutex/condvar identity of the two directions. -/
structure NetfinalPipeDirectionM where
  id : Nat
  pending : Option Str
  offset : Nat
  remaining : Nat
  writeActive : Bool
  writerClosed : Bool
  readerClosed : Bool
deriving DecidableEq, Repr

def netfinalPipeDirectionNew (id : Nat) : NetfinalPipeDirectionM :=
  { id := id, pending := none, offset := 0, remaining := 0,
    writeActive := false, writerClosed := false, readerClosed := false }

structure NetfinalPipeAddrM where
  networkName : Str
  text : Str
deriving DecidableEq, Repr

structure NetfinalPipeConnM where
  outDir : NetfinalPipeDirectionM
  inDir : NetfinalPipeDirectionM
  localAddr : NetfinalPipeAddrM
  remote : NetfinalPipeAddrM
  readDeadline : Int
  writeDeadline : Int
  closed : Bool
deriving DecidableEq, Repr

def netfinalPipePair : NetfinalPipeConnM × NetfinalPipeConnM :=
  let ab := netfinalPipeDirectionNew 0
  let ba := netfinalPipeDirectionNew 1
  let addr : NetfinalPipeAddrM := { networkName := lit "pipe", text := lit "pipe" }
  let first : NetfinalPipeConnM :=
    { outDir := ab, inDir := ba, localAddr := addr, remote := addr,
      readDeadline := 0, writeDeadline := 0, closed := false }
  let second : NetfinalPipeConnM :=
    { outDir := ba, inDir := ab, localAddr := addr, remote := addr,
      readDeadline := 0, writeDeadline := 0, closed := false }
  (first, second)

theorem netfinal_pipe_construction :
    netfinalPipePair.1.outDir.id = 0 ∧
    netfinalPipePair.2.inDir.id = 0 ∧
    netfinalPipePair.1.inDir.id = 1 ∧
    netfinalPipePair.2.outDir.id = 1 ∧
    netfinalPipePair.1.outDir.id ≠ netfinalPipePair.1.inDir.id ∧
    netfinalPipePair.1.localAddr.networkName = lit "pipe" ∧
    netfinalPipePair.1.localAddr.text = lit "pipe" ∧
    netfinalPipePair.1.remote = netfinalPipePair.1.localAddr ∧
    netfinalPipePair.2.remote = netfinalPipePair.2.localAddr ∧
    netfinalPipePair.1.readDeadline = 0 ∧
    netfinalPipePair.1.writeDeadline = 0 ∧
    netfinalPipePair.2.readDeadline = 0 ∧
    netfinalPipePair.2.writeDeadline = 0 ∧
    netfinalPipePair.1.closed = false ∧
    netfinalPipePair.2.closed = false := by
  simp [netfinalPipePair, netfinalPipeDirectionNew]

theorem netfinal_pipe_direction_initial (id : Nat) :
    (netfinalPipeDirectionNew id).id = id ∧
    (netfinalPipeDirectionNew id).pending = none ∧
    (netfinalPipeDirectionNew id).offset = 0 ∧
    (netfinalPipeDirectionNew id).remaining = 0 ∧
    (netfinalPipeDirectionNew id).writeActive = false ∧
    (netfinalPipeDirectionNew id).writerClosed = false ∧
    (netfinalPipeDirectionNew id).readerClosed = false := by
  simp [netfinalPipeDirectionNew]

inductive NetfinalPipeWriteStep where
  | errClosed
  | wait
  | okZero
  | writeBytes
deriving DecidableEq, Repr

/-- Pure startup decision of `netfinal_pipe_conn_write`
    (`netfinal.x:936-999`): closed ends fail, an active writer blocks, and an
    acquired writer either writes zero bytes or takes ownership of `length`
    bytes. -/
def netfinalPipeWriteStep (length : Nat) (writerClosed readerClosed active : Bool) :
    NetfinalPipeWriteStep :=
  if writerClosed || readerClosed then .errClosed
  else if active then .wait
  else if length = 0 then .okZero
  else .writeBytes

theorem netfinal_pipe_write_guards (length : Nat)
    (writerClosed readerClosed active : Bool) :
    (writerClosed = true ∨ readerClosed = true →
      netfinalPipeWriteStep length writerClosed readerClosed active = .errClosed) ∧
    (writerClosed = false → readerClosed = false → active = true →
      netfinalPipeWriteStep length writerClosed readerClosed active = .wait) ∧
    (writerClosed = false → readerClosed = false → active = false → length = 0 →
      netfinalPipeWriteStep length writerClosed readerClosed active = .okZero) ∧
    (writerClosed = false → readerClosed = false → active = false → length ≠ 0 →
      netfinalPipeWriteStep length writerClosed readerClosed active = .writeBytes) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold netfinalPipeWriteStep
    rcases h with hw | hr
    · simp [hw]
    · simp [hr]
  · intro hw hr ha
    unfold netfinalPipeWriteStep
    simp [hw, hr, ha]
  · intro hw hr ha hl
    unfold netfinalPipeWriteStep
    simp [hw, hr, ha, hl]
  · intro hw hr ha hl
    unfold netfinalPipeWriteStep
    simp [hw, hr, ha, hl]

end Netfinal

-- ===========================================================================
-- 5. exec_ext.x (`stdlib/platform/process/exec_ext.x`)
-- ===========================================================================

section ExecExt

/-- `ExecCmd` record (`exec_ext.x:17-34`). -/
structure ExecCmdM where
  program : Str
  arguments : List Str
  directory : Str
  handle : Int
  started : Bool
  finished : Bool
  exitKind : Int
  exitCode : Int
  env : List Str
  envSet : Bool
  extraFiles : List Int
  stdout : Int
  stderr : Int
  err : Option Str
  sysProcAttr : Int
  waitDelayNs : Int
deriving DecidableEq, Repr

/-- Record built by `exec_ext_start_command` / `start_new_group` /
    `start_interactive`; `sysProcAttr` is 0 normally and 1 for
    `start_new_group`. -/
def execCmdNew (program : Str) (arguments : List Str) (directory : Str)
    (handle : Int) (sysProcAttr : Int) : ExecCmdM :=
  { program := program, arguments := arguments, directory := directory,
    handle := handle, started := true, finished := false,
    exitKind := 0, exitCode := 0, env := [], envSet := false,
    extraFiles := [], stdout := 0, stderr := 0, err := none,
    sysProcAttr := sysProcAttr, waitDelayNs := 0 }

/-- `exec_ext_try_wait` only updates finish/exit fields when the child has
    finished (`exec_ext.x:187-199`). -/
def execTryWaitState (c : ExecCmdM) (finished : Bool) (kind code : Int) : ExecCmdM :=
  if finished then
    { c with finished := true, exitKind := kind, exitCode := code }
  else c

theorem exec_try_wait_state_laws (c : ExecCmdM) (kind code : Int) :
    (execTryWaitState c true kind code).finished = true ∧
    (execTryWaitState c true kind code).exitKind = kind ∧
    (execTryWaitState c true kind code).exitCode = code ∧
    (execTryWaitState c true kind code).program = c.program ∧
    (execTryWaitState c true kind code).handle = c.handle ∧
    (execTryWaitState c true kind code).started = c.started ∧
    execTryWaitState c false kind code = c := by
  simp [execTryWaitState]

inductive ProcessStatusM where
  | exited (code : Int)
  | signaled (signal : Int)
deriving DecidableEq, Repr

/-- Status construction in `exec_ext_wait` / `exec_ext_try_wait`:
    `exit_kind = 0` is an exit code, anything else is a signal number. -/
def execWaitStatus (kind code : Int) : ProcessStatusM :=
  if kind = 0 then .exited code else .signaled code

theorem exec_wait_status_rule (kind code : Int) :
    (kind = 0 → execWaitStatus kind code = .exited code ∧
      execWaitStatus kind code ≠ .signaled code) ∧
    (kind ≠ 0 → execWaitStatus kind code = .signaled code ∧
      execWaitStatus kind code ≠ .exited code) := by
  constructor <;> intro h <;> simp [execWaitStatus, h]

/-- Finish-state update performed by `exec_ext_wait` (`exec_ext.x:176-184`). -/
def execWaitFinish (c : ExecCmdM) (kind code : Int) : ExecCmdM :=
  { c with finished := true, exitKind := kind, exitCode := code }

theorem exec_wait_finish_fields (c : ExecCmdM) (kind code : Int) :
    (execWaitFinish c kind code).finished = true ∧
    (execWaitFinish c kind code).exitKind = kind ∧
    (execWaitFinish c kind code).exitCode = code ∧
    (execWaitFinish c kind code).program = c.program ∧
    (execWaitFinish c kind code).arguments = c.arguments ∧
    (execWaitFinish c kind code).directory = c.directory ∧
    (execWaitFinish c kind code).handle = c.handle ∧
    (execWaitFinish c kind code).started = c.started ∧
    (execWaitFinish c kind code).env = c.env := by
  simp [execWaitFinish]

/-- `CmdReaderPipe` (`exec_ext.x:382-428`): `stdout_pipe` uses kind 1,
    `stderr_pipe` kind 2, and read dispatches kind 2 to stderr. -/
structure ExecReaderPipeM where
  cmd : ExecCmdM
  kind : Nat
deriving DecidableEq, Repr

def execStdoutPipe (c : ExecCmdM) : ExecReaderPipeM := { cmd := c, kind := 1 }
def execStderrPipe (c : ExecCmdM) : ExecReaderPipeM := { cmd := c, kind := 2 }

def execReaderPipeRead (p : ExecReaderPipeM) (outChoice errChoice : Str) : Str :=
  if p.kind = 2 then errChoice else outChoice

theorem exec_pipe_kinds_and_routes (c : ExecCmdM) (outChoice errChoice : Str) :
    (execStdoutPipe c).kind = 1 ∧
    (execStderrPipe c).kind = 2 ∧
    (execStdoutPipe c).cmd = c ∧
    execReaderPipeRead (execStdoutPipe c) outChoice errChoice = outChoice ∧
    execReaderPipeRead (execStderrPipe c) outChoice errChoice = errChoice ∧
    execReaderPipeRead { cmd := c, kind := 7 } outChoice errChoice = outChoice := by
  simp [execStdoutPipe, execStderrPipe, execReaderPipeRead]

def execSetExtraFiles (c : ExecCmdM) (files : List Int) : ExecCmdM :=
  { c with extraFiles := files }

def execSetStdout (c : ExecCmdM) (writer : Int) : ExecCmdM :=
  { c with stdout := writer }

def execSetStderr (c : ExecCmdM) (writer : Int) : ExecCmdM :=
  { c with stderr := writer }

def execSetSysProcAttr (c : ExecCmdM) (attr : Int) : ExecCmdM :=
  { c with sysProcAttr := attr }

theorem exec_cmd_field_setters (c : ExecCmdM) (files : List Int)
    (w1 w2 attr : Int) :
    (execSetExtraFiles c files).extraFiles = files ∧
    (execSetExtraFiles c files).program = c.program ∧
    (execSetExtraFiles c files).handle = c.handle ∧
    (execSetStdout c w1).stdout = w1 ∧
    (execSetStdout c w1).stderr = c.stderr ∧
    (execSetStdout c w1).handle = c.handle ∧
    (execSetStderr c w2).stderr = w2 ∧
    (execSetStderr c w2).stdout = c.stdout ∧
    (execSetStdout c w1).arguments = c.arguments ∧
    (execSetSysProcAttr c attr).sysProcAttr = attr ∧
    (execSetSysProcAttr c attr).handle = c.handle ∧
    (execSetSysProcAttr c attr).arguments = c.arguments := by
  simp [execSetExtraFiles, execSetStdout, execSetStderr, execSetSysProcAttr]

theorem exec_start_group_fields (program : Str) (arguments : List Str)
    (directory : Str) (handle : Int) :
    let c := execCmdNew program arguments directory handle 1
    c.sysProcAttr = 1 ∧
    c.started = true ∧
    c.finished = false ∧
    c.exitKind = 0 ∧
    c.exitCode = 0 ∧
    c.env = [] ∧
    c.envSet = false ∧
    c.extraFiles = [] ∧
    c.stdout = 0 ∧
    c.stderr = 0 ∧
    c.err = none ∧
    c.waitDelayNs = 0 ∧
    c.program = program ∧
    c.arguments = arguments ∧
    c.directory = directory ∧
    c.handle = handle := by
  simp [execCmdNew]

end ExecExt

-- ===========================================================================
-- 6. timex.x (`stdlib/platform/time/timex.x`)
-- ===========================================================================

section TimexMore

structure DurationM where
  nanos : Int
deriving DecidableEq, Repr

abbrev tMin : Int := -9223372036854775808
abbrev tMax : Int := 9223372036854775807

def checkedAddI (a b : Int) : Option Int :=
  if tMin ≤ a + b ∧ a + b ≤ tMax then some (a + b) else none

def checkedSubI (a b : Int) : Option Int :=
  if tMin ≤ a - b ∧ a - b ≤ tMax then some (a - b) else none

def checkedMulI (a b : Int) : Option Int :=
  if tMin ≤ a * b ∧ a * b ≤ tMax then some (a * b) else none

def satMulI (a b : Int) : Int :=
  if a * b < tMin then tMin
  else if a * b > tMax then tMax
  else a * b

def checkedNegD (d : DurationM) : Option DurationM :=
  if d.nanos = tMin then none else some { nanos := -d.nanos }

def checkedAbsD (d : DurationM) : Option DurationM :=
  if d.nanos < 0 then checkedNegD d else some d

def tdiv (a b : Int) : Int := a.tdiv b
def tmod (a b : Int) : Int := a.tmod b

def checkedDurationFromNanos (secs nanos : Int) : Option DurationM :=
  match checkedMulI secs 1000000000 with
  | none => none
  | some base =>
      match checkedAddI base nanos with
      | none => none
      | some total => some { nanos := total }

def floorDivT (a b : Int) : Int :=
  if tmod a b ≠ 0 ∧ ((tmod a b > 0) ≠ (b > 0)) then tdiv a b - 1 else tdiv a b

def ceilDivT (a b : Int) : Int :=
  if tmod a b ≠ 0 ∧ ((tmod a b > 0) = (b > 0)) then tdiv a b + 1 else tdiv a b

def checkedDivDurFloor (a b : DurationM) : Option Int :=
  if b.nanos = 0 then none else some (floorDivT a.nanos b.nanos)

def checkedDivDurCeil (a b : DurationM) : Option Int :=
  if b.nanos = 0 then none else some (ceilDivT a.nanos b.nanos)

def checkedSubD (a b : DurationM) : Option DurationM :=
  match checkedSubI a.nanos b.nanos with
  | none => none
  | some n => some { nanos := n }

def absNanos (n : Int) : Int := if n < 0 then -n else n

def subsecNanosM (d : DurationM) : Int := tmod (absNanos d.nanos) 1000000000

def subsecMicrosM (d : DurationM) : Int := tdiv (subsecNanosM d) 1000

def subsecMillisM (d : DurationM) : Int := tdiv (subsecNanosM d) 1000000

theorem timex_checked_neg_laws (n : Int) (hlo : tMin ≤ n) (hhi : n ≤ tMax) :
    (n = tMin → checkedNegD { nanos := n } = none) ∧
    (n ≠ tMin →
      checkedNegD { nanos := n } = some { nanos := -n } ∧
      checkedNegD { nanos := -n } = some { nanos := n }) := by
  constructor
  · intro h
    unfold checkedNegD
    simp [h]
  · intro hne
    have hneg : -n ≠ tMin := by
      intro he
      have he' : -n = (-9223372036854775808 : Int) := by simpa [tMin] using he
      have hlo' : (-9223372036854775808 : Int) ≤ n := by simpa [tMin] using hlo
      have hhi' : n ≤ (9223372036854775807 : Int) := by simpa [tMax] using hhi
      omega
    constructor
    · unfold checkedNegD
      simp [hne]
    · unfold checkedNegD
      simp [hneg]

theorem timex_checked_abs_laws (n : Int) :
    (n = tMin → checkedAbsD { nanos := n } = none) ∧
    (0 ≤ n → checkedAbsD { nanos := n } = some { nanos := n }) ∧
    (n < 0 → n ≠ tMin → checkedAbsD { nanos := n } = some { nanos := -n }) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold checkedAbsD checkedNegD
    simp [h]
  · intro h0
    unfold checkedAbsD
    have hn : ¬ n < 0 := by omega
    simp [hn]
  · intro hn hne
    unfold checkedAbsD checkedNegD
    simp [hn, hne]

theorem timex_checked_from_nanos_laws (secs nanos : Int) :
    (∀ base total : Int,
      checkedMulI secs 1000000000 = some base →
      checkedAddI base nanos = some total →
      checkedDurationFromNanos secs nanos = some { nanos := total }) ∧
    (checkedMulI secs 1000000000 = none →
      checkedDurationFromNanos secs nanos = none) ∧
    (∀ base : Int,
      checkedMulI secs 1000000000 = some base →
      checkedAddI base nanos = none →
      checkedDurationFromNanos secs nanos = none) := by
  refine ⟨?_, ?_, ?_⟩
  · intro base total hm ha
    simp [checkedDurationFromNanos, hm, ha]
  · intro hm
    simp [checkedDurationFromNanos, hm]
  · intro base hm ha
    simp [checkedDurationFromNanos, hm, ha]

theorem timex_checked_div_duration_laws (a b : DurationM) :
    (b.nanos = 0 →
      checkedDivDurFloor a b = none ∧ checkedDivDurCeil a b = none) ∧
    (b.nanos ≠ 0 →
      checkedDivDurFloor a b = some (floorDivT a.nanos b.nanos) ∧
      checkedDivDurCeil a b = some (ceilDivT a.nanos b.nanos)) ∧
    (b.nanos ≠ 0 → tmod a.nanos b.nanos = 0 →
      floorDivT a.nanos b.nanos = tdiv a.nanos b.nanos ∧
      ceilDivT a.nanos b.nanos = tdiv a.nanos b.nanos) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold checkedDivDurFloor checkedDivDurCeil
    simp [h]
  · intro h
    unfold checkedDivDurFloor checkedDivDurCeil
    simp [h]
  · intro _h hmod
    unfold floorDivT ceilDivT
    simp [hmod]

theorem timex_subsec_micros_millis_bounds (d : DurationM) :
    0 ≤ subsecNanosM d ∧ subsecNanosM d < 1000000000 ∧
    0 ≤ subsecMicrosM d ∧ subsecMicrosM d < 1000000 ∧
    0 ≤ subsecMillisM d ∧ subsecMillisM d < 1000 := by
  have habs : 0 ≤ absNanos d.nanos := by
    unfold absNanos
    by_cases h : d.nanos < 0 <;> simp [h] <;> omega
  have hsn : 0 ≤ subsecNanosM d ∧ subsecNanosM d < 1000000000 := by
    unfold subsecNanosM
    exact ⟨Int.tmod_nonneg (b := 1000000000) habs,
      Int.tmod_lt_of_pos (a := absNanos d.nanos) (by decide : (0 : Int) < 1000000000)⟩
  have hq1 : 0 ≤ tdiv (subsecNanosM d) 1000 ∧
      tdiv (subsecNanosM d) 1000 < 1000000 := by
    have hmul := Int.tdiv_mul_add_tmod (subsecNanosM d) 1000
    have hm0 := Int.tmod_nonneg (b := 1000) hsn.1
    have hmlt := Int.tmod_lt_of_pos (a := subsecNanosM d) (by decide : (0 : Int) < 1000)
    unfold tdiv
    omega
  have hq2 : 0 ≤ tdiv (subsecNanosM d) 1000000 ∧
      tdiv (subsecNanosM d) 1000000 < 1000 := by
    have hmul := Int.tdiv_mul_add_tmod (subsecNanosM d) 1000000
    have hm0 := Int.tmod_nonneg (b := 1000000) hsn.1
    have hmlt := Int.tmod_lt_of_pos (a := subsecNanosM d) (by decide : (0 : Int) < 1000000)
    unfold tdiv
    omega
  unfold subsecMicrosM subsecMillisM
  exact ⟨hsn.1, hsn.2, hq1.1, hq1.2, hq2.1, hq2.2⟩

theorem timex_checked_sub_laws (a b : Int) :
    (tMin ≤ a - b ∧ a - b ≤ tMax →
      checkedSubD { nanos := a } { nanos := b } = some { nanos := a - b }) ∧
    (¬ (tMin ≤ a - b ∧ a - b ≤ tMax) →
      checkedSubD { nanos := a } { nanos := b } = none) := by
  constructor <;> intro h
  · unfold checkedSubD checkedSubI
    simp [h]
  · unfold checkedSubD checkedSubI
    simp [h]

theorem timex_saturating_mul_bounds (a b : Int) :
    tMin ≤ satMulI a b ∧ satMulI a b ≤ tMax := by
  unfold satMulI
  by_cases h1 : a * b < tMin
  · simp [h1]
  · by_cases h2 : a * b > tMax
    · simp [h1, h2]
    · have h1' : ¬ a * b < (-9223372036854775808 : Int) := by simpa [tMin] using h1
      have h2' : ¬ a * b > (9223372036854775807 : Int) := by simpa [tMax] using h2
      rw [ite_eq_right h1, ite_eq_right h2]
      constructor
      · change (-9223372036854775808 : Int) ≤ a * b
        omega
      · change a * b ≤ (9223372036854775807 : Int)
        omega

theorem timex_duration_new_checked_agrees (secs nanos : Int) :
    (∀ d, checkedDurationFromNanos secs nanos = some d →
      d.nanos = secs * 1000000000 + nanos ∧
      tMin ≤ d.nanos ∧ d.nanos ≤ tMax) ∧
    (tMin ≤ secs * 1000000000 ∧ secs * 1000000000 ≤ tMax ∧
     tMin ≤ secs * 1000000000 + nanos ∧
     secs * 1000000000 + nanos ≤ tMax →
      checkedDurationFromNanos secs nanos =
        some { nanos := secs * 1000000000 + nanos }) := by
  constructor
  · intro d h
    have haddVal : ∀ (x y v : Int), checkedAddI x y = some v →
        v = x + y ∧ tMin ≤ v ∧ v ≤ tMax := by
      intro x y v hv
      unfold checkedAddI at hv
      by_cases hc : tMin ≤ x + y ∧ x + y ≤ tMax
      · simp [hc] at hv
        subst hv
        exact ⟨rfl, hc.1, hc.2⟩
      · simp [hc] at hv
    have hmulVal : ∀ (x y v : Int), checkedMulI x y = some v →
        v = x * y ∧ tMin ≤ v ∧ v ≤ tMax := by
      intro x y v hv
      unfold checkedMulI at hv
      by_cases hc : tMin ≤ x * y ∧ x * y ≤ tMax
      · simp [hc] at hv
        subst hv
        exact ⟨rfl, hc.1, hc.2⟩
      · simp [hc] at hv
    unfold checkedDurationFromNanos at h
    cases hm : checkedMulI secs 1000000000 with
    | none => simp [hm] at h
    | some base =>
        cases ha : checkedAddI base nanos with
        | none => simp [hm, ha] at h
        | some total =>
            simp [hm, ha] at h
            subst h
            obtain ⟨hbaseEq, _, _⟩ := hmulVal secs 1000000000 base hm
            obtain ⟨htotalEq, hlo, hhi⟩ := haddVal base nanos total ha
            constructor
            · rw [htotalEq, hbaseEq]
            · exact ⟨hlo, hhi⟩
  · intro h
    rcases h with ⟨hmlo, hmhi, haddlo, haddhi⟩
    unfold checkedDurationFromNanos
    have hm : checkedMulI secs 1000000000 = some (secs * 1000000000) := by
      unfold checkedMulI
      simp [hmlo, hmhi]
    have ha : checkedAddI (secs * 1000000000) nanos =
        some (secs * 1000000000 + nanos) := by
      unfold checkedAddI
      simp [haddlo, haddhi]
    simp [hm, ha]

end TimexMore

end XDesign.Stdlib.HTTPPlatformMore
