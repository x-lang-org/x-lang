/-
  XDesign.Stdlib.HTTPSmallMore
  ----------------------------
  Lean 4 contract models (core/Init only, no Mathlib) for five small
  `stdlib/ext/http` modules not covered as a unit by the earlier
  `StdlibHTTP2` / `StdlibNet2` / `StdlibExtMop` models:

  * `stdlib/ext/http/httptest.x`   — ResponseRecorder state
    (`httptest_new_recorder`, `httptest_recorder_*`) and `httptest_new_request`.
  * `stdlib/ext/http/httppprof.x`  — pprof query helpers, percent decoding,
    HTML escaping, profile descriptions, sleep cap and symbol line formatting.
  * `stdlib/ext/http/cgi.x`        — CGI header/key normalization, env header
    grouping and leading-duplicate removal, response-header parsing, and
    pure request-environment/URI/HTTPS/header-name reconstruction.
  * `stdlib/ext/http/httptrace.x`  — ClientTrace hook composition/order laws
    and the trace registry put/lookup contract.
  * `stdlib/ext/http/nethttptest.x`— socket text formatting, recorder/server
    startup/close state, connection-handle cleanup, and server accessors.

  Conventions
  * `Str := List Nat` of byte/character codes.
  * `Option` abstracts `Result` where only success/failure matters; explicit
    `Except` is used for the CGI header parser and request-map errors.
  * Network, filesystem, runtime clock, URL parsing, OS environment and
    callback execution are abstract boundaries (function parameters or
    recorded event lists); assumptions are stated per result.
  * No `sorry`, `admit`, custom axioms or `native_decide`; no `List.set` or
    `split_ifs`. See `formal/ProofLedgerHTTPSmallMore.md`.
-/

import Init

namespace XDesign.Stdlib.HTTPSmallMore

abbrev Str := List Nat

/-- Transcript of a fixed string literal (used for description/diagnostic
    constants; byte comparisons are stated over explicit numeric lists). -/
def strLit (s : String) : Str := s.toList.map Char.toNat

/-- Prefix test `text` starts with `pre` (`strings_starts_with`). -/
def startsWith : Str -> Str -> Bool
  | _, [] => true
  | [], _ :: _ => false
  | b :: bs, p :: ps => (b == p) && startsWith bs ps

/-- First index of byte `target`, or `none` (`strings_find` for one char). -/
def findByte (target : Nat) : Str -> Option Nat
  | [] => none
  | b :: bs =>
      if b = target then some 0
      else (findByte target bs).map (fun i => i + 1)

-- ===========================================================================
-- 1. httptest.x — ResponseRecorder state and NewRequest
-- ===========================================================================

structure HttptestRecorder where
  code : Nat
  headers : List (Str × Str)
  body : Str
  wroteHeader : Bool
  flushed : Bool
  headerCalls : Nat

def httptestNewRecorder : HttptestRecorder :=
  { code := 200, headers := [], body := [], wroteHeader := false,
    flushed := false, headerCalls := 0 }

/-- `httptest_recorder_header`: increments `header_calls` and returns the
    headers list (model pairs the updated recorder with that return value). -/
def httptestHeader (r : HttptestRecorder) :
    HttptestRecorder × List (Str × Str) :=
  ({ r with headerCalls := r.headerCalls + 1 }, r.headers)

def httptestWriteHeader (r : HttptestRecorder) (code : Nat) : HttptestRecorder :=
  if r.wroteHeader then r else { r with code := code, wroteHeader := true }

def httptestWrite (r : HttptestRecorder) (data : Str) :
    HttptestRecorder × Nat :=
  let r1 := if r.wroteHeader then r else httptestWriteHeader r 200
  ({ r1 with body := r1.body ++ data }, data.length)

def httptestWriteString (r : HttptestRecorder) (text : Str) :
    HttptestRecorder × Nat :=
  let r1 := if r.wroteHeader then r else httptestWriteHeader r 200
  ({ r1 with body := r1.body ++ text }, text.length)

def httptestFlush (r : HttptestRecorder) : HttptestRecorder :=
  let r1 := if r.wroteHeader then r else httptestWriteHeader r 200
  { r1 with flushed := true }

/-- `http_reason_phrase` (`http.x:904`) used by `httptest_recorder_result`. -/
def reasonPhrase (code : Nat) : Str :=
  match code with
  | 200 => strLit "OK"
  | 201 => strLit "Created"
  | 202 => strLit "Accepted"
  | 204 => strLit "No Content"
  | 301 => strLit "Moved Permanently"
  | 302 => strLit "Found"
  | 304 => strLit "Not Modified"
  | 400 => strLit "Bad Request"
  | 401 => strLit "Unauthorized"
  | 403 => strLit "Forbidden"
  | 404 => strLit "Not Found"
  | 405 => strLit "Method Not Allowed"
  | 409 => strLit "Conflict"
  | 413 => strLit "Payload Too Large"
  | 500 => strLit "Internal Server Error"
  | 501 => strLit "Not Implemented"
  | 502 => strLit "Bad Gateway"
  | 503 => strLit "Service Unavailable"
  | _ => strLit "Status"

structure HttptestResponse where
  statusCode : Nat
  reason : Str
  headers : List (Str × Str)
  body : Str

def httptestResult (r : HttptestRecorder) : HttptestResponse :=
  { statusCode := r.code, reason := reasonPhrase r.code,
    headers := r.headers, body := r.body }

structure HttptestRequest where
  method : Str
  url : Str
  headers : List (Str × Str)
  body : Str

/-- `httptest_new_request`: URL parsing is abstracted to `parseUrl`; `none`
    models any `Result.error` propagation. -/
def httptestNewRequest (parseUrl : Str -> Option Str)
    (method target body : Str) : Option HttptestRequest :=
  match parseUrl target with
  | none => none
  | some url =>
      some { method := method, url := url, headers := [], body := body }

theorem httptestResult_fields (r : HttptestRecorder) :
    (httptestResult r).statusCode = r.code ∧
    (httptestResult r).reason = reasonPhrase r.code ∧
    (httptestResult r).headers = r.headers ∧
    (httptestResult r).body = r.body :=
  ⟨rfl, rfl, rfl, rfl⟩

theorem httptestResult_afterWriteHeader :
    (httptestResult (httptestWriteHeader httptestNewRecorder 404)).statusCode = 404 ∧
    (httptestResult (httptestWriteHeader httptestNewRecorder 404)).reason =
      strLit "Not Found" := by
  simp [httptestResult, httptestWriteHeader, httptestNewRecorder, reasonPhrase]

theorem httptestWrite_autoStatus (r : HttptestRecorder) (data : Str)
    (h : r.wroteHeader = false) :
    (httptestWrite r data).1.code = 200 ∧
    (httptestWrite r data).1.wroteHeader = true ∧
    (httptestWrite r data).1.body = r.body ++ data ∧
    (httptestWrite r data).2 = data.length := by
  simp [httptestWrite, httptestWriteHeader, h]

theorem httptestWrite_preservesCustomStatus (r : HttptestRecorder) (data : Str)
    (h : r.wroteHeader = true) :
    (httptestWrite r data).1.code = r.code ∧
    (httptestWrite r data).1.wroteHeader = true ∧
    (httptestWrite r data).1.body = r.body ++ data ∧
    (httptestWrite r data).2 = data.length := by
  simp [httptestWrite, h]

theorem httptestWriteString_preservesCustomStatus (r : HttptestRecorder)
    (text : Str) (h : r.wroteHeader = true) :
    (httptestWriteString r text).1.code = r.code ∧
    (httptestWriteString r text).1.wroteHeader = true ∧
    (httptestWriteString r text).1.body = r.body ++ text ∧
    (httptestWriteString r text).2 = text.length := by
  simp [httptestWriteString, h]

theorem httptestFlush_idempotent (r : HttptestRecorder) :
    httptestFlush (httptestFlush r) = httptestFlush r := by
  simp only [httptestFlush]
  by_cases h : r.wroteHeader = true
  · simp [h]
  · simp [h, httptestWriteHeader]

theorem httptestWrites_bodySequence (r : HttptestRecorder) (d1 d2 : Str) :
    (httptestWrite (httptestWrite r d1).1 d2).1.body =
        r.body ++ (d1 ++ d2) ∧
    (httptestWrite (httptestWrite r d1).1 d2).1.wroteHeader = true ∧
    (httptestWrite (httptestWrite r d1).1 d2).2 = d2.length := by
  by_cases h : r.wroteHeader = true
  · simp [httptestWrite, h, List.append_assoc]
  · simp [httptestWrite, httptestWriteHeader, h, List.append_assoc]

theorem httptestNewRequest_failure (parseUrl : Str -> Option Str)
    (method target body : Str) (h : parseUrl target = none) :
    httptestNewRequest parseUrl method target body = none := by
  simp [httptestNewRequest, h]

theorem httptestNewRequest_success (parseUrl : Str -> Option Str)
    (method target body url : Str) (h : parseUrl target = some url) :
    httptestNewRequest parseUrl method target body =
      some { method := method, url := url, headers := [], body := body } := by
  simp [httptestNewRequest, h]

-- ===========================================================================
-- 2. httppprof.x — query, escape, description, sleep and symbol helpers
-- ===========================================================================

/-- `httppprof_hex` as an explicit optional nibble (`none` = source `-1`). -/
def hexVal (b : Nat) : Option Nat :=
  if 48 ≤ b ∧ b ≤ 57 then some (b - 48)
  else if 65 ≤ b ∧ b ≤ 70 then some (b - 55)
  else if 97 ≤ b ∧ b ≤ 102 then some (b - 87)
  else none

/-- `strings_percent_decode_helper` / `neturl_unescape_helper`: `+` is a space;
    `%HH` with two hex bytes becomes one byte; malformed `%` stays literal. -/
def percentDecode : Str -> Str
  | [] => []
  | 43 :: bs => 32 :: percentDecode bs
  | 37 :: hi :: lo :: rest =>
      match hexVal hi, hexVal lo with
      | some h, some l => (h * 16 + l) :: percentDecode rest
      | _, _ => 37 :: percentDecode (hi :: lo :: rest)
  | 37 :: bs => 37 :: percentDecode bs
  | b :: bs => b :: percentDecode bs
termination_by s => s.length
decreasing_by
  all_goals simp_wf
  all_goals omega

/-- `httppprof_html_escape`: `&`, `<`, `>`, `"` become HTML entities. -/
def htmlEscape : Str -> Str
  | [] => []
  | b :: bs =>
      if b = 38 then [38, 97, 109, 112, 59] ++ htmlEscape bs
      else if b = 60 then [38, 108, 116, 59] ++ htmlEscape bs
      else if b = 62 then [38, 103, 116, 59] ++ htmlEscape bs
      else if b = 34 then [38, 113, 117, 111, 116, 59] ++ htmlEscape bs
      else b :: htmlEscape bs

/-- `strings_split(query, "&")` in the small structural form used by
    `httppprof_query_value`. -/
def splitAmp : Str -> List Str
  | [] => [[]]
  | b :: bs =>
      if b = 38 then [] :: splitAmp bs
      else
        match splitAmp bs with
        | [] => [[b]]
        | p :: ps => (b :: p) :: ps

/-- One query-part scan matching `httppprof_query_value`: first `=` splits
    key/value; a matching key returns the percent-decoded value (or `""` for
    a bare flag); a `%` decode error would return the raw value in the source,
    but `percentDecode` is total, so no error branch remains. -/
def queryValueAux (name : Str) : List Str -> Str
  | [] => []
  | part :: rest =>
      match findByte 61 part with
      | some pos =>
          if part.take pos = name then percentDecode (part.drop (pos + 1))
          else queryValueAux name rest
      | none =>
          if part = name then [] else queryValueAux name rest

def queryValue (query name : Str) : Str :=
  queryValueAux name (splitAmp query)

/-- `httppprof_parse_seconds` with `parse.integer` abstracted to `parseInt`
    (`none` = parse error; non-positive result falls back to default). -/
def parseSeconds (parseInt : Str -> Option Int) (text : Str)
    (defaultValue : Int) : Int :=
  if text.length = 0 then defaultValue
  else
    match parseInt text with
    | some n => if n > 0 then n else defaultValue
    | none => defaultValue

/-- Capped profile/trace sleep nanoseconds: `min seconds*1e9 1e9`. -/
def pprofSleepNs (seconds : Nat) : Nat :=
  min (seconds * 1000000000) 1000000000

/-- Descriptions from `httppprof_profile_description`. -/
def descAllocs : Str := strLit "A sampling of all past memory allocations"
def descBlock : Str :=
  strLit "Stack traces that led to blocking on synchronization primitives"
def descCmdline : Str :=
  strLit "The command line invocation of the current program"
def descGoroutine : Str := strLit "Stack traces of all current goroutines."
def descHeap : Str := strLit "A sampling of memory allocations of live objects."
def descMutex : Str := strLit "Stack traces of holders of contended mutexes"
def descProfile : Str :=
  strLit "CPU profile. You can specify the duration in the seconds GET parameter."
def descSymbol : Str := strLit "Maps given program counters to function names."
def descThreadcreate : Str :=
  strLit "Stack traces that led to the creation of new OS threads"
def descTrace : Str := strLit "A trace of execution of the current program."

def profileDescription : Str -> Str
  | [97, 108, 108, 111, 99, 115] => descAllocs
  | [98, 108, 111, 99, 107] => descBlock
  | [99, 109, 100, 108, 105, 110, 101] => descCmdline
  | [103, 111, 114, 111, 117, 116, 105, 110, 101] => descGoroutine
  | [104, 101, 97, 112] => descHeap
  | [109, 117, 116, 101, 120] => descMutex
  | [112, 114, 111, 102, 105, 108, 101] => descProfile
  | [115, 121, 109, 98, 111, 108] => descSymbol
  | [116, 104, 114, 101, 97, 100, 99, 114, 101, 97, 116, 101] =>
      descThreadcreate
  | [116, 114, 97, 99, 101] => descTrace
  | _ => []

/-- `strings_trim` byte predicate (`strings_is_space` codes). -/
def isSpaceByte (b : Nat) : Bool :=
  b = 32 || (9 ≤ b && b ≤ 13) || b = 133 || b = 160 || b = 5760 ||
  (8192 ≤ b && b ≤ 8202) || b = 8232 || b = 8233 || b = 8239 ||
  b = 8287 || b = 12288

def trimLeftWs : Str -> Str
  | [] => []
  | b :: bs => if isSpaceByte b then trimLeftWs bs else b :: bs

def trimRightWs : Str -> Str
  | [] => []
  | b :: bs =>
      let rest := trimRightWs bs
      if rest = [] && isSpaceByte b then [] else b :: rest

def trimWs (s : Str) : Str := trimRightWs (trimLeftWs s)

/-- Strip a leading `0x` or `0X` (`httppprof_symbol` address text). -/
def stripHexPrefix (s : Str) : Str :=
  if startsWith s [48, 120] then s.drop 2
  else if startsWith s [48, 88] then s.drop 2
  else s

/-- One symbol address line: trim, strip `0x`/`0X`, parse hex (abstract
    `parseHex`), skip zero/error, otherwise `0x<hexLower> x.runtime\n`. -/
def symbolLine (parseHex : Str -> Option Nat) (hexLower : Nat -> Str)
    (word : Str) : Str :=
  let w := trimWs word
  if w.length = 0 then []
  else
    let hex := stripHexPrefix w
    match parseHex hex with
    | some addr =>
        if addr = 0 then []
        else [48, 120] ++ hexLower addr ++
          [32, 120, 46, 114, 117, 110, 116, 105, 109, 101, 10]
    | none => []

theorem percentDecode_plus (bs : Str) :
    percentDecode (43 :: bs) = 32 :: percentDecode bs := by
  simp [percentDecode]

theorem percentDecode_hex (hi lo : Nat) (rest : Str) (a b : Nat)
    (hhi : hexVal hi = some a) (hlo : hexVal lo = some b) :
    percentDecode (37 :: hi :: lo :: rest) =
      (a * 16 + b) :: percentDecode rest := by
  simp [percentDecode, hhi, hlo]

theorem percentDecode_malformed (hi lo : Nat) (rest : Str)
    (hhi : hexVal hi = none) :
    percentDecode (37 :: hi :: lo :: rest) =
        37 :: percentDecode (hi :: lo :: rest) ∧
    percentDecode [37] = [37] ∧
    percentDecode [37, 65] = [37, 65] := by
  refine ⟨?_, ?_, ?_⟩
  · simp [percentDecode, hhi]
  · simp [percentDecode]
  · simp [percentDecode]

theorem hexVal_lt_sixteen (b d : Nat) (h : hexVal b = some d) : d < 16 := by
  unfold hexVal at h
  by_cases h1 : 48 ≤ b ∧ b ≤ 57
  · simp [h1] at h
    omega
  · by_cases h2 : 65 ≤ b ∧ b ≤ 70
    · simp [h1, h2] at h
      omega
    · by_cases h3 : 97 ≤ b ∧ b ≤ 102
      · simp [h1, h2, h3] at h
        omega
      · simp [h1, h2, h3] at h

theorem htmlEscape_append (a b : Str) :
    htmlEscape (a ++ b) = htmlEscape a ++ htmlEscape b := by
  induction a with
  | nil => simp [htmlEscape]
  | cons c cs ih =>
      by_cases h38 : c = 38
      · simp [htmlEscape, h38, ih]
      · by_cases h60 : c = 60
        · simp [htmlEscape, h60, ih]
        · by_cases h62 : c = 62
          · simp [htmlEscape, h62, ih]
          · by_cases h34 : c = 34
            · simp [htmlEscape, h34, ih]
            · simp [htmlEscape, h38, h60, h62, h34, ih]

theorem htmlEscape_length_bounds : ∀ (s : Str),
    s.length ≤ (htmlEscape s).length ∧
      (htmlEscape s).length ≤ 6 * s.length
  | [] => by simp [htmlEscape]
  | b :: bs => by
      have ih := htmlEscape_length_bounds bs
      by_cases h38 : b = 38
      · simp [htmlEscape, h38]
        omega
      · by_cases h60 : b = 60
        · simp [htmlEscape, h60]
          omega
        · by_cases h62 : b = 62
          · simp [htmlEscape, h62]
            omega
          · by_cases h34 : b = 34
            · simp [htmlEscape, h34]
              omega
            · simp [htmlEscape, h38, h60, h62, h34]
              omega

theorem queryValueAux_rules (name part : Str) (rest : List Str) (pos : Nat) :
    (findByte 61 part = some pos → part.take pos = name →
       queryValueAux name (part :: rest) =
         percentDecode (part.drop (pos + 1))) ∧
    (findByte 61 name = none → queryValueAux name (name :: rest) = []) := by
  constructor
  · intro hfind hkey
    simp [queryValueAux, hfind, hkey]
  · intro hfind
    simp [queryValueAux, hfind]

theorem queryValue_examples :
    queryValue (strLit "seconds=30") (strLit "seconds") = strLit "30" ∧
    queryValue (strLit "x=1&x=2") (strLit "x") = strLit "1" ∧
    queryValue (strLit "q=a+b") (strLit "q") = strLit "a b" ∧
    queryValue (strLit "q=a%2Bb") (strLit "q") = strLit "a+b" ∧
    queryValue (strLit "seconds=30") (strLit "sec") = [] ∧
    queryValue (strLit "debug") (strLit "debug") = [] := by
  simp [queryValue, splitAmp, queryValueAux, findByte, percentDecode, hexVal,
    strLit]

theorem parseSeconds_contracts (parseInt : Str -> Option Int) (text : Str)
    (defaultValue : Int) (n : Int) :
    parseSeconds parseInt [] defaultValue = defaultValue ∧
    (text.length ≠ 0 → 0 < n → parseInt text = some n →
      parseSeconds parseInt text defaultValue = n) ∧
    (parseInt text = none →
      parseSeconds parseInt text defaultValue = defaultValue) ∧
    (n ≤ 0 → parseInt text = some n →
      parseSeconds parseInt text defaultValue = defaultValue) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [parseSeconds]
  · intro hlen hpos hparse
    simp [parseSeconds, hlen, hparse, hpos]
  · intro hnone
    by_cases hlen : text.length = 0
    · simp [parseSeconds, hlen]
    · simp [parseSeconds, hlen, hnone]
  · intro hnonpos hparse
    by_cases hlen : text.length = 0
    · simp [parseSeconds, hlen]
    · have hnotpos : ¬ n > 0 := by omega
      simp [parseSeconds, hlen, hparse, hnotpos]

theorem pprofSleepNs_laws (seconds : Nat) :
    pprofSleepNs seconds ≤ 1000000000 ∧
    (seconds * 1000000000 ≤ 1000000000 →
      pprofSleepNs seconds = seconds * 1000000000) ∧
    (1000000000 ≤ seconds * 1000000000 →
      pprofSleepNs seconds = 1000000000) := by
  unfold pprofSleepNs
  exact ⟨Nat.min_le_right _ _, fun h => Nat.min_eq_left h,
    fun h => Nat.min_eq_right h⟩

theorem profileDescription_contracts :
    profileDescription [97, 108, 108, 111, 99, 115] = descAllocs ∧
    profileDescription [98, 108, 111, 99, 107] = descBlock ∧
    profileDescription [99, 109, 100, 108, 105, 110, 101] = descCmdline ∧
    profileDescription [103, 111, 114, 111, 117, 116, 105, 110, 101] =
      descGoroutine ∧
    profileDescription [104, 101, 97, 112] = descHeap ∧
    profileDescription [109, 117, 116, 101, 120] = descMutex ∧
    profileDescription [112, 114, 111, 102, 105, 108, 101] = descProfile ∧
    profileDescription [115, 121, 109, 98, 111, 108] = descSymbol ∧
    profileDescription [116, 104, 114, 101, 97, 100, 99, 114, 101, 97,
      116, 101] = descThreadcreate ∧
    profileDescription [116, 114, 97, 99, 101] = descTrace ∧
    profileDescription [117, 110, 107, 110, 111, 119, 110] = [] := by
  simp [profileDescription]

theorem stripHexPrefix_laws :
    (∀ rest : Str, stripHexPrefix (48 :: 120 :: rest) = rest) ∧
    (∀ rest : Str, stripHexPrefix (48 :: 88 :: rest) = rest) ∧
    (∀ s : Str, (stripHexPrefix s).length ≤ s.length) := by
  refine ⟨?_, ?_, ?_⟩
  · intro rest
    simp [stripHexPrefix, startsWith]
  · intro rest
    simp [stripHexPrefix, startsWith]
  · intro s
    unfold stripHexPrefix
    by_cases h1 : startsWith s [48, 120] = true
    · simp [h1]
    · by_cases h2 : startsWith s [48, 88] = true
      · simp [h1, h2]
      · simp [h1, h2]

theorem symbolLine_active (parseHex : Str -> Option Nat)
    (hexLower : Nat -> Str) (word trimmed hex : Str) (addr : Nat)
    (htrim : trimWs word = trimmed) (hne : trimmed.length ≠ 0)
    (hstrip : stripHexPrefix trimmed = hex)
    (hparse : parseHex hex = some addr) (hnz : addr ≠ 0) :
    symbolLine parseHex hexLower word =
      [48, 120] ++ hexLower addr ++
        [32, 120, 46, 114, 117, 110, 116, 105, 109, 101, 10] := by
  simp [symbolLine, htrim, hne, hstrip, hparse, hnz]

theorem symbolLine_silent (parseHex : Str -> Option Nat)
    (hexLower : Nat -> Str) :
    symbolLine parseHex hexLower [] = [] ∧
    (∀ (word trimmed hex : Str),
      trimWs word = trimmed → stripHexPrefix trimmed = hex →
      parseHex hex = some 0 → symbolLine parseHex hexLower word = []) ∧
    (∀ (word trimmed hex : Str),
      trimWs word = trimmed → stripHexPrefix trimmed = hex →
      parseHex hex = none → symbolLine parseHex hexLower word = []) := by
  refine ⟨?_, ?_, ?_⟩
  · simp [symbolLine, trimWs, trimLeftWs, trimRightWs]
  · intro word trimmed hex htrim hstrip hparse
    by_cases hne : trimmed.length = 0
    · simp [symbolLine, htrim, hne]
    · simp [symbolLine, htrim, hne, hstrip, hparse]
  · intro word trimmed hex htrim hstrip hparse
    by_cases hne : trimmed.length = 0
    · simp [symbolLine, htrim, hne]
    · simp [symbolLine, htrim, hne, hstrip, hparse]

-- ===========================================================================
-- 3. cgi.x — key normalization, env header grouping, response headers,
--    and child request construction helpers
-- ===========================================================================

/-- `cgi_upper_underscore` per byte: lowercase → uppercase; `-`/`=` → `_`. -/
def upperByte (b : Nat) : Nat :=
  if 97 ≤ b ∧ b ≤ 122 then b - 32
  else if b = 45 ∨ b = 61 then 95
  else b

def cgiUpperUnderscore (s : Str) : Str := s.map upperByte

/-- `cgi_env_add`: append `KEY=VALUE`. -/
def cgiEnvAdd (key value : Str) : Str := key ++ [61] ++ value

def cgiProxyKey : Str := strLit "PROXY"
def cgiCookieKey : Str := strLit "COOKIE"
def cgiHttpPrefix : Str := strLit "HTTP_"
def cgiCommaSpace : Str := [44, 32]
def cgiSemiSpace : Str := [59, 32]

def envSepFor (key : Str) : Str :=
  if key = cgiCookieKey then cgiSemiSpace else cgiCommaSpace

/-- Add/merge an env entry preserving first-occurrence order; duplicate keys
    append `sep ++ value` to the existing entry. -/
def groupAdd (sep key value : Str) :
    List (Str × Str) -> List (Str × Str)
  | [] => [(key, value)]
  | (k, v) :: rest =>
      if k = key then (k, v ++ sep ++ value) :: rest
      else (k, v) :: groupAdd sep key value rest

def envHeadersStep (acc : List (Str × Str)) (header : Str × Str) :
    List (Str × Str) :=
  let key := cgiUpperUnderscore header.1
  if key = cgiProxyKey then acc
  else groupAdd (envSepFor key) (cgiHttpPrefix ++ key) header.2 acc

/-- Model of the `cgi_build_env` HTTP_* header-grouping loop (without the
    fixed CGI variables, TLS/port/remote splitting or OS environment). -/
def envHeaders (headers : List (Str × Str)) : List (Str × Str) :=
  headers.foldl envHeadersStep []

/-- First `=`-terminated prefix of a CGI env item (including `=`). -/
def envKeyPrefix (item : Str) : Option Str :=
  match findByte 61 item with
  | some pos => some (item.take (pos + 1))
  | none => none

/-- `cgi_remove_leading_duplicates`: drop an item when a later item starts
    with the same `KEY=` prefix; items without `=` are always kept. -/
def stripDups : List Str -> List Str
  | [] => []
  | item :: rest =>
      match envKeyPrefix item with
      | some pre =>
          if rest.any (fun later => startsWith later pre) then stripDups rest
          else item :: stripDups rest
      | none => item :: stripDups rest

theorem cgiUpperUnderscore_idempotent (s : Str) :
    cgiUpperUnderscore (cgiUpperUnderscore s) = cgiUpperUnderscore s := by
  unfold cgiUpperUnderscore
  induction s with
  | nil => rfl
  | cons b bs ih =>
      simp only [List.map_cons]
      rw [ih]
      congr 1
      unfold upperByte
      by_cases h1 : 97 ≤ b ∧ b ≤ 122
      · have h45 : ¬ (b - 32 = 45 ∨ b - 32 = 61) := by omega
        simp [h1, h45]
        intro ha hb
        omega
      · by_cases h2 : b = 45 ∨ b = 61
        · simp [h1, h2]
        · simp [h1, h2]

theorem cgiUpperUnderscore_invariants (s : Str) :
    (cgiUpperUnderscore s).length = s.length ∧
    (∀ b ∈ cgiUpperUnderscore s, ¬ (97 ≤ b ∧ b ≤ 122)) := by
  unfold cgiUpperUnderscore
  induction s with
  | nil => simp
  | cons b bs ih =>
      refine ⟨?_, ?_⟩
      · simp [ih.1]
      · intro x hx
        simp only [List.map_cons, List.mem_cons] at hx
        rcases hx with rfl | hx
        · unfold upperByte
          by_cases h1 : 97 ≤ b ∧ b ≤ 122
          · simp [h1]
            omega
          · by_cases h2 : b = 45 ∨ b = 61
            · simp [h1, h2]
            · simp [h1, h2]
        · exact ih.2 x hx

theorem envHeaders_single (name value : Str)
    (hproxy : cgiUpperUnderscore name ≠ cgiProxyKey) :
    envHeaders [(name, value)] =
      [(cgiHttpPrefix ++ cgiUpperUnderscore name, value)] := by
  simp [envHeaders, List.foldl, envHeadersStep, hproxy, groupAdd]

theorem envHeaders_proxySkipped (name value : Str)
    (hproxy : cgiUpperUnderscore name = cgiProxyKey) :
    envHeaders [(name, value)] = [] := by
  simp [envHeaders, List.foldl, envHeadersStep, hproxy]

theorem envHeaders_duplicate (name a b : Str)
    (hproxy : cgiUpperUnderscore name ≠ cgiProxyKey) :
    (cgiUpperUnderscore name ≠ cgiCookieKey →
      envHeaders [(name, a), (name, b)] =
        [(cgiHttpPrefix ++ cgiUpperUnderscore name,
          a ++ cgiCommaSpace ++ b)]) ∧
    (cgiUpperUnderscore name = cgiCookieKey →
      envHeaders [(name, a), (name, b)] =
        [(cgiHttpPrefix ++ cgiUpperUnderscore name,
          a ++ cgiSemiSpace ++ b)]) := by
  constructor
  · intro hcookie
    simp [envHeaders, List.foldl, envHeadersStep, hproxy, envSepFor, hcookie,
      groupAdd]
  · intro hcookie
    have hcp : cgiCookieKey ≠ cgiProxyKey := by
      intro h
      exact hproxy (by rw [hcookie, h])
    simp [envHeaders, List.foldl, envHeadersStep, envSepFor, hcookie,
      hcp, groupAdd]

theorem stripDups_pairDuplicate (a b pre : Str)
    (hpre : envKeyPrefix a = some pre)
    (hstart : startsWith b pre = true) :
    stripDups [a, b] = [b] := by
  simp [stripDups, hpre, hstart]
  cases envKeyPrefix b <;> rfl

theorem stripDups_length_le (items : List Str) :
    (stripDups items).length ≤ items.length := by
  induction items with
  | nil => simp [stripDups]
  | cons item rest ih =>
      cases h : envKeyPrefix item with
      | none =>
          simp [stripDups, h]
          omega
      | some pre =>
          by_cases hany : rest.any (fun later => startsWith later pre) = true
          · simp [stripDups, h, hany]
            omega
          · simp [stripDups, h, hany]
            omega

-- ---------------------------------------------------------------------------
-- CGI response-header parsing (`cgi_parse_response_headers`)
-- ---------------------------------------------------------------------------

inductive CgiParseError where
  | bogusStatusShort (value : Str)
  | bogusStatus (value : Str)
  | invalidHeader
deriving DecidableEq, Repr

structure CgiHeaderState where
  headers : List (Str × Str)
  statusCode : Nat
  headerCount : Nat
  sawBlank : Bool
  bodyOffset : Nat
deriving DecidableEq, Repr

/-- Equality decision for the parser result type (core `Except` has no
    `DecidableEq` instance in this toolchain). -/
instance instDecidableEqCgiParseResult :
    DecidableEq (Except CgiParseError CgiHeaderState) := by
  intro a b
  cases a with
  | error ea =>
      cases b with
      | error eb =>
          exact if h : ea = eb then isTrue (by rw [h]) else
            isFalse (fun h' => h (Except.error.inj h'))
      | ok vb => exact isFalse (fun h' => by cases h')
  | ok va =>
      cases b with
      | error eb => exact isFalse (fun h' => by cases h')
      | ok vb =>
          exact if h : va = vb then isTrue (by rw [h]) else
            isFalse (fun h' => h (Except.ok.inj h'))

structure LineSplit where
  line : Str
  found : Bool
  rest : Str
deriving DecidableEq, Repr

/-- Split at the first LF; `found` records whether an LF terminated the line. -/
def splitLf : Str -> LineSplit
  | [] => { line := [], found := false, rest := [] }
  | b :: bs =>
      if b = 10 then { line := [], found := true, rest := bs }
      else
        let r := splitLf bs
        { line := b :: r.line, found := r.found, rest := r.rest }

/-- Drop one trailing CR (used only for LF-terminated lines). -/
def stripCr (line : Str) : Str :=
  match line.reverse with
  | 13 :: rest => rest.reverse
  | _ => line

def isTokenByte (b : Nat) : Bool :=
  (48 ≤ b && b ≤ 57) || (65 ≤ b && b ≤ 90) || (97 ≤ b && b ≤ 122) ||
  b = 33 || b = 35 || b = 36 || b = 37 || b = 38 ||
  b = 39 || b = 42 || b = 43 || b = 45 || b = 46 ||
  b = 94 || b = 95 || b = 96 || b = 124 || b = 126

def validToken (s : Str) : Bool := !s.isEmpty && s.all isTokenByte

def validHeaderValue (s : Str) : Bool :=
  s.all (fun b => b = 9 || (32 ≤ b && b ≠ 127))

def lowerByte (b : Nat) : Nat :=
  if 65 ≤ b ∧ b ≤ 90 then b + 32 else b

def asciiLower (s : Str) : Str := s.map lowerByte

def cgiStatusKey : Str := strLit "status"

def isStatusName (s : Str) : Bool := asciiLower s = cgiStatusKey

/-- Exactly three ASCII digits as a natural status code (`parse.integer` on
    the first three bytes of a `Status:` value in the canonical model). -/
def parseThreeDigits : Str -> Option Nat
  | [a, b, c] =>
      if 48 ≤ a ∧ a ≤ 57 ∧ 48 ≤ b ∧ b ≤ 57 ∧
          48 ≤ c ∧ c ≤ 57 then
        some ((a - 48) * 100 + (b - 48) * 10 + (c - 48))
      else none
  | _ => none

def parseStatus (value : Str) : Except CgiParseError Nat :=
  if value.length < 3 then Except.error (.bogusStatusShort value)
  else
    match parseThreeDigits (value.take 3) with
    | some code => Except.ok code
    | none => Except.error (.bogusStatus value)

def headerNameValue (line : Str) : Option (Str × Str) :=
  match findByte 58 line with
  | some idx => some (line.take idx, trimWs (line.drop (idx + 1)))
  | none => none

def processHeaderLine (st : CgiHeaderState) (line : Str) :
    Except CgiParseError CgiHeaderState :=
  let st1 := { st with headerCount := st.headerCount + 1 }
  match headerNameValue line with
  | none => Except.ok st1
  | some (name, value) =>
      if validToken name then
        if isStatusName name then
          match parseStatus value with
          | Except.ok code => Except.ok { st1 with statusCode := code }
          | Except.error e => Except.error e
        else if validHeaderValue value then
          Except.ok { st1 with headers := st1.headers ++ [(name, value)] }
        else Except.error .invalidHeader
      else Except.ok st1

/-- Fuel-indexed header/body scanner corresponding to the byte loop in
    `cgi_parse_response_headers`.  The `body_offset` field is only updated at
    the terminating blank line; the initial value is the input length. -/
def parseCgiHeadersFuel (fuel offset : Nat) (data : Str)
    (st : CgiHeaderState) : Except CgiParseError CgiHeaderState :=
  match fuel with
  | 0 => Except.ok st
  | fuel + 1 =>
      let sp := splitLf data
      if !sp.found && data.length = 0 then Except.ok st
      else
        let rawLine := sp.line
        let line := if sp.found then stripCr rawLine else rawLine
        if line.length = 0 then
          let newOffset :=
            offset + (if sp.found then rawLine.length + 1 else rawLine.length)
          Except.ok { st with sawBlank := true, bodyOffset := newOffset }
        else
          match processHeaderLine st line with
          | Except.error e => Except.error e
          | Except.ok st' =>
              if sp.found then
                parseCgiHeadersFuel fuel (offset + rawLine.length + 1)
                  sp.rest st'
              else Except.ok st'

def parseCgiHeaders (data : Str) : Except CgiParseError CgiHeaderState :=
  parseCgiHeadersFuel (data.length + 1) 0 data
    { headers := [], statusCode := 0, headerCount := 0, sawBlank := false,
      bodyOffset := data.length }

theorem parseCgiHeaders_blankFirst (rest : Str) :
    parseCgiHeaders (10 :: rest) =
      Except.ok ({
        headers := [], statusCode := 0, headerCount := 0,
        sawBlank := true, bodyOffset := 1 } : CgiHeaderState) := by
  simp [parseCgiHeaders, parseCgiHeadersFuel, splitLf, stripCr]

theorem parseCgiHeaders_normal :
    parseCgiHeaders (strLit "A:  b  \r\nC: d\r\n\r\nbody") =
      Except.ok ({
        headers := [(strLit "A", strLit "b"), (strLit "C", strLit "d")],
        statusCode := 0, headerCount := 2, sawBlank := true,
        bodyOffset := (strLit "A:  b  \r\nC: d\r\n\r\n").length } :
          CgiHeaderState) := by
  decide

theorem parseCgiHeaders_statusAndErrors :
    parseCgiHeaders (strLit "Status: 201 Created\r\nX: y\r\n\r\n") =
      Except.ok ({
        headers := [(strLit "X", strLit "y")],
        statusCode := 201, headerCount := 2, sawBlank := true,
        bodyOffset := (strLit "Status: 201 Created\r\nX: y\r\n\r\n").length } :
          CgiHeaderState) ∧
    parseCgiHeaders (strLit "Status: 20\r\n\r\n") =
      Except.error (.bogusStatusShort (strLit "20")) ∧
    parseCgiHeaders (strLit "X: a" ++ [127] ++ strLit "b\r\n\r\n") =
      Except.error .invalidHeader := by
  decide

-- ---------------------------------------------------------------------------
-- CGI child request helpers (`cgi_request_from_map`)
-- ---------------------------------------------------------------------------

def cgiIncludedProtocol : Str := strLit "INCLUDED"
def cgiRequestMethodKey : Str := strLit "REQUEST_METHOD"
def cgiServerProtocolKey : Str := strLit "SERVER_PROTOCOL"
def cgiContentLengthKey : Str := strLit "CONTENT_LENGTH"
def cgiContentTypeKey : Str := strLit "CONTENT_TYPE"
def cgiRequestUriKey : Str := strLit "REQUEST_URI"
def cgiScriptNameKey : Str := strLit "SCRIPT_NAME"
def cgiPathInfoKey : Str := strLit "PATH_INFO"
def cgiQueryStringKey : Str := strLit "QUERY_STRING"
def cgiHttpsKey : Str := strLit "HTTPS"
def cgiRemoteAddrKey : Str := strLit "REMOTE_ADDR"
def cgiRemotePortKey : Str := strLit "REMOTE_PORT"
def cgiHttpHostKey : Str := strLit "HTTP_HOST"
def cgiHttpEnvPrefix : Str := strLit "HTTP_"
def cgiHttpsOn : Str := strLit "on"
def cgiHttpsON : Str := strLit "ON"
def cgiHttpsOne : Str := strLit "1"

/-- Server environment as a lookup function plus the iteration key order
    (`maps.get_or` and `maps.keys`); repeats are outside this abstraction. -/
structure CgiEnv where
  lookup : Str -> Str
  keys : List Str

structure CgiReqDeps where
  parseVersion : Str -> Option (Nat × Nat)
  parseInt : Str -> Option Nat
  parseUrl : Str -> Option Str
  joinHostPort : Str -> Nat -> Str

inductive CgiReqError where
  | noMethod
  | invalidProtocol
  | badContentLength (text : Str)
  | parseUrl (raw : Str)
deriving DecidableEq, Repr

structure CgiRequest where
  method : Str
  proto : Str
  protoMajor : Nat
  protoMinor : Nat
  close : Bool
  host : Str
  contentLength : Nat
  headers : List (Str × Str)
  uriText : Str
  tls : Bool
  remoteAddr : Str
  url : Str
deriving DecidableEq, Repr

/-- `cgi_request_from_map`: `HTTP_*` keys become hyphenated header names;
    `HTTP_HOST` is excluded (it becomes `host`). -/
def cgiEnvHeaderName (key : Str) : Option Str :=
  if key = cgiHttpHostKey then none
  else if startsWith key cgiHttpEnvPrefix = true then
    some ((key.drop 5).map (fun b => if b = 95 then 45 else b))
  else none

/-- `REQUEST_URI`, or the `SCRIPT_NAME + PATH_INFO` (+ `?QUERY_STRING`)
    fallback used by `cgi_request_from_map`. -/
def uriFromEnv (requestUri scriptName pathInfo query : Str) : Str :=
  if requestUri.length > 0 then requestUri
  else
    let base := scriptName ++ pathInfo
    if query.length > 0 then base ++ [63] ++ query else base

def isHttpsOn (v : Str) : Bool :=
  v = cgiHttpsOn || v = cgiHttpsON || v = cgiHttpsOne

def cgiHeaderMap (env : CgiEnv) : List Str -> List (Str × Str)
  | [] => []
  | key :: rest =>
      match cgiEnvHeaderName key with
      | some name =>
          let value := env.lookup key
          if validToken name && validHeaderValue value then
            (name, value) :: cgiHeaderMap env rest
          else cgiHeaderMap env rest
      | none => cgiHeaderMap env rest

def cgiReqHeaders (env : CgiEnv) : List (Str × Str) :=
  let ct := env.lookup cgiContentTypeKey
  let base :=
    if ct.length = 0 then []
    else if validHeaderValue ct then [(strLit "Content-Type", ct)] else []
  base ++ cgiHeaderMap env env.keys

def cgiRequestFromMap (deps : CgiReqDeps) (env : CgiEnv) :
    Except CgiReqError CgiRequest :=
  let method := env.lookup cgiRequestMethodKey
  if method.length = 0 then Except.error .noMethod
  else
    let proto := env.lookup cgiServerProtocolKey
    let version :=
      if proto = cgiIncludedProtocol then some (1, 0)
      else deps.parseVersion proto
    match version with
    | none => Except.error .invalidProtocol
    | some (maj, min) =>
        let lengthText := env.lookup cgiContentLengthKey
        let cl :=
          if lengthText.length = 0 then some 0
          else deps.parseInt lengthText
        match cl with
        | none => Except.error (.badContentLength lengthText)
        | some contentLength =>
            let uriText := uriFromEnv (env.lookup cgiRequestUriKey)
              (env.lookup cgiScriptNameKey) (env.lookup cgiPathInfoKey)
              (env.lookup cgiQueryStringKey)
            let isTls := isHttpsOn (env.lookup cgiHttpsKey)
            let host := env.lookup cgiHttpHostKey
            let urlRes :=
              if host.length > 0 then
                let raw :=
                  (if isTls then strLit "https://" else strLit "http://") ++
                    host ++ uriText
                match deps.parseUrl raw with
                | some u => Except.ok u
                | none => Except.error (.parseUrl raw)
              else
                match deps.parseUrl uriText with
                | some u => Except.ok u
                | none => Except.error (.parseUrl uriText)
            match urlRes with
            | Except.error e => Except.error e
            | Except.ok url =>
                let port :=
                  match deps.parseInt (env.lookup cgiRemotePortKey) with
                  | some p => p
                  | none => 0
                Except.ok {
                  method := method, proto := proto, protoMajor := maj,
                  protoMinor := min, close := true, host := host,
                  contentLength := contentLength,
                  headers := cgiReqHeaders env, uriText := uriText,
                  tls := isTls,
                  remoteAddr := deps.joinHostPort
                    (env.lookup cgiRemoteAddrKey) port,
                  url := url }

theorem cgiEnvHeaderName_laws :
    cgiEnvHeaderName cgiHttpHostKey = none ∧
    cgiEnvHeaderName (strLit "HTTP_X_FORWARDED_FOR") =
      some (strLit "X-FORWARDED-FOR") ∧
    (∀ key : Str, cgiEnvHeaderName key = none ↔
      key = cgiHttpHostKey ∨
        startsWith key cgiHttpEnvPrefix = false) := by
  refine ⟨?_, ?_, ?_⟩
  · simp [cgiEnvHeaderName]
  · decide
  · intro key
    unfold cgiEnvHeaderName
    by_cases hhost : key = cgiHttpHostKey
    · simp [hhost]
    · by_cases hst : startsWith key cgiHttpEnvPrefix = false
      · simp [hhost, hst]
      · have hstt : startsWith key cgiHttpEnvPrefix = true := by
          cases hv : startsWith key cgiHttpEnvPrefix <;> simp_all
        simp [hhost, hstt]

theorem uriFromEnv_laws (requestUri scriptName pathInfo query : Str) :
    (requestUri.length > 0 →
      uriFromEnv requestUri scriptName pathInfo query = requestUri) ∧
    (requestUri.length = 0 → query.length > 0 →
      uriFromEnv requestUri scriptName pathInfo query =
        scriptName ++ pathInfo ++ [63] ++ query) ∧
    (requestUri.length = 0 → query.length = 0 →
      uriFromEnv requestUri scriptName pathInfo query =
        scriptName ++ pathInfo) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; simp [uriFromEnv, h]
  · intro hu hq; simp [uriFromEnv, hu, hq]
  · intro hu hq; simp [uriFromEnv, hu, hq]

theorem cgiRequestFromMap_errorCases (deps : CgiReqDeps) :
    (∀ env : CgiEnv, env.lookup cgiRequestMethodKey = [] →
      cgiRequestFromMap deps env = Except.error .noMethod) ∧
    (∀ (env : CgiEnv) (lc : Str),
      env.lookup cgiRequestMethodKey ≠ [] →
      env.lookup cgiServerProtocolKey = cgiIncludedProtocol →
      env.lookup cgiContentLengthKey = lc →
      lc.length ≠ 0 →
      deps.parseInt lc = none →
      cgiRequestFromMap deps env =
        Except.error (.badContentLength lc)) := by
  constructor
  · intro env h
    simp [cgiRequestFromMap, h]
  · intro env lc hmeth hproto hcl hlc hparse
    have hmlen : (env.lookup cgiRequestMethodKey).length ≠ 0 := by
      cases h : env.lookup cgiRequestMethodKey with
      | nil => exact absurd h hmeth
      | cons a as => simp
    simp [cgiRequestFromMap, hmlen, hproto, hcl, hlc, hparse]

theorem cgiRequestFromMap_includedProto (deps : CgiReqDeps) (env : CgiEnv)
    (uri u : Str)
    (hmeth : env.lookup cgiRequestMethodKey = strLit "GET")
    (hmethNotNil : strLit "GET" ≠ [])
    (hproto : env.lookup cgiServerProtocolKey = cgiIncludedProtocol)
    (hcl : env.lookup cgiContentLengthKey = [])
    (huri : env.lookup cgiRequestUriKey = uri)
    (huriLen : uri.length ≠ 0)
    (hhttps : env.lookup cgiHttpsKey = [])
    (hhost : env.lookup cgiHttpHostKey = [])
    (hctype : env.lookup cgiContentTypeKey = [])
    (hkeys : env.keys = [])
    (hremote : env.lookup cgiRemoteAddrKey = [])
    (hport : env.lookup cgiRemotePortKey = [])
    (hpi : deps.parseInt [] = none)
    (hparse : deps.parseUrl uri = some u) :
    cgiRequestFromMap deps env =
      Except.ok ({
        method := strLit "GET", proto := cgiIncludedProtocol,
        protoMajor := 1, protoMinor := 0, close := true, host := [],
        contentLength := 0, headers := [], uriText := uri, tls := false,
        remoteAddr := deps.joinHostPort [] 0, url := u } : CgiRequest) := by
  have huriPos : 0 < uri.length := by omega
  have hhttpsFalse : isHttpsOn [] = false := by decide
  simp [cgiRequestFromMap, cgiReqHeaders, cgiHeaderMap, uriFromEnv,
    hmeth, hmethNotNil, hproto, hcl, huri, hhttps,
    hhost, hctype, hkeys, hremote, hport, hpi, hparse, huriPos,
    hhttpsFalse]

-- ===========================================================================
-- 4. httptrace.x — ClientTrace hook composition and registry
-- ===========================================================================

/-- A hook is unset or a recorded sequence of events, in invocation order
    (new-trace events precede old-trace events when both are set). -/
abbrev Hook := Option (List Nat)

def composeHook (newHook oldHook : Hook) : Hook :=
  match newHook, oldHook with
  | none, none => none
  | some n, none => some n
  | none, some o => some o
  | some n, some o => some (n ++ o)

structure Trace where
  connectStart : Hook
  connectDone : Hook
  dnsStart : Hook
  dnsDone : Hook
  getConn : Hook
  got100Continue : Hook
  got1xxResponse : Hook
  gotConn : Hook
  gotFirstResponseByte : Hook
  putIdleConn : Hook
  tlsHandshakeStart : Hook
  tlsHandshakeDone : Hook
  wait100Continue : Hook
  wroteHeaderField : Hook
  wroteHeaders : Hook
  wroteRequest : Hook
deriving DecidableEq, Repr

def emptyTrace : Trace :=
  { connectStart := none, connectDone := none, dnsStart := none,
    dnsDone := none, getConn := none, got100Continue := none,
    got1xxResponse := none, gotConn := none, gotFirstResponseByte := none,
    putIdleConn := none, tlsHandshakeStart := none,
    tlsHandshakeDone := none, wait100Continue := none,
    wroteHeaderField := none, wroteHeaders := none, wroteRequest := none }

def composeTrace (newTrace oldTrace : Trace) : Trace :=
  { connectStart := composeHook newTrace.connectStart oldTrace.connectStart,
    connectDone := composeHook newTrace.connectDone oldTrace.connectDone,
    dnsStart := composeHook newTrace.dnsStart oldTrace.dnsStart,
    dnsDone := composeHook newTrace.dnsDone oldTrace.dnsDone,
    getConn := composeHook newTrace.getConn oldTrace.getConn,
    got100Continue := composeHook newTrace.got100Continue oldTrace.got100Continue,
    got1xxResponse := composeHook newTrace.got1xxResponse oldTrace.got1xxResponse,
    gotConn := composeHook newTrace.gotConn oldTrace.gotConn,
    gotFirstResponseByte :=
      composeHook newTrace.gotFirstResponseByte oldTrace.gotFirstResponseByte,
    putIdleConn := composeHook newTrace.putIdleConn oldTrace.putIdleConn,
    tlsHandshakeStart :=
      composeHook newTrace.tlsHandshakeStart oldTrace.tlsHandshakeStart,
    tlsHandshakeDone :=
      composeHook newTrace.tlsHandshakeDone oldTrace.tlsHandshakeDone,
    wait100Continue :=
      composeHook newTrace.wait100Continue oldTrace.wait100Continue,
    wroteHeaderField :=
      composeHook newTrace.wroteHeaderField oldTrace.wroteHeaderField,
    wroteHeaders := composeHook newTrace.wroteHeaders oldTrace.wroteHeaders,
    wroteRequest := composeHook newTrace.wroteRequest oldTrace.wroteRequest }

theorem composeHook_laws (n o : List Nat) :
    (∀ h : Hook, composeHook none h = h) ∧
    (∀ h : Hook, composeHook h none = h) ∧
    composeHook (some n) (some o) = some (n ++ o) := by
  refine ⟨?_, ?_, rfl⟩
  · intro h
    cases h <;> rfl
  · intro h
    cases h <;> rfl

theorem composeHook_assoc (a b c : Hook) :
    composeHook (composeHook a b) c = composeHook a (composeHook b c) := by
  cases a <;> cases b <;> cases c <;>
    simp [composeHook, List.append_assoc]

theorem composeTrace_identity (t : Trace) :
    composeTrace emptyTrace t = t ∧ composeTrace t emptyTrace = t := by
  have hl : ∀ h : Hook, composeHook none h = h := (composeHook_laws [] []).1
  have hr : ∀ h : Hook, composeHook h none = h := (composeHook_laws [] []).2.1
  cases t
  simp [composeTrace, emptyTrace, hl, hr]

theorem composeTrace_assoc (a b c : Trace) :
    composeTrace (composeTrace a b) c = composeTrace a (composeTrace b c) := by
  cases a
  cases b
  cases c
  simp [composeTrace, composeHook_assoc]

structure TraceRegistry where
  traces : List (Nat × Trace)
  nextId : Nat
deriving DecidableEq, Repr

def traceRegistryLookup (id : Nat) : List (Nat × Trace) -> Option Trace
  | [] => none
  | (k, t) :: rest =>
      if k = id then some t else traceRegistryLookup id rest

def traceRegistryPut (reg : TraceRegistry) (trace : Trace) :
    TraceRegistry × Nat :=
  let id := reg.nextId
  ({ reg with traces := (id, trace) :: reg.traces, nextId := id + 1 }, id)

theorem traceRegistryPut_laws (reg : TraceRegistry) (trace : Trace) :
    (traceRegistryPut reg trace).2 = reg.nextId ∧
    (traceRegistryPut reg trace).1.nextId = reg.nextId + 1 ∧
    traceRegistryLookup reg.nextId (traceRegistryPut reg trace).1.traces =
      some trace ∧
    (∀ id : Nat, id ≠ reg.nextId →
      traceRegistryLookup id (traceRegistryPut reg trace).1.traces =
        traceRegistryLookup id reg.traces) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · simp [traceRegistryPut, traceRegistryLookup]
  · intro id h
    have hne : reg.nextId ≠ id := fun h' => h h'.symm
    simp [traceRegistryPut, traceRegistryLookup, hne]

-- ===========================================================================
-- 5. nethttptest.x — socket text, server lifecycle, handle cleanup
-- ===========================================================================

/-- `nethttptest_socket_text`: bracket IPv6 hosts, then `:port`.  Port
    formatting is abstracted to `portText`. -/
def socketText (host : Str) (isV6 : Bool) (portText : Str) : Str :=
  (if isV6 then [91] ++ host ++ [93] else host) ++ [58] ++ portText

structure NethttptestState where
  listener : Option Nat
  port : Nat
  started : Bool
  closed : Bool
  url : Str
  concurrent : Bool
  connections : Nat
  handles : List Nat
deriving DecidableEq, Repr

/-- `nethttptest_server_start_common`: no-op when already started/closed;
    otherwise marks started, sets `http://`/`https://` URL and spawns the
    accept loop when `spawnOk` (listener/transport wiring abstract). -/
def serverStartCommon (state : NethttptestState) (useTls : Bool)
    (addressText : Str) (spawnOk : Bool) : NethttptestState :=
  if state.started = true ∨ state.closed = true then state
  else
    let scheme := if useTls then strLit "https://" else strLit "http://"
    let concurrent := if state.concurrent then true else spawnOk
    { state with started := true, url := scheme ++ addressText, concurrent := concurrent }

def serverClose (state : NethttptestState) : NethttptestState :=
  if state.closed then state else { state with closed := true }

/-- Non-concurrent connection-handle cleanup loop from
    `nethttptest_server_accept_loop`. -/
def removeHandle (h : Nat) : List Nat -> List Nat
  | [] => []
  | x :: xs =>
      if x = h then removeHandle h xs
      else x :: removeHandle h xs

theorem nethttptestSocketText_laws (host portText : Str) :
    socketText host false portText = host ++ [58] ++ portText ∧
    socketText host true portText = [91] ++ host ++ [93, 58] ++ portText ∧
    (socketText host true portText).length = host.length + portText.length + 3 := by
  refine ⟨?_, ?_, ?_⟩
  · simp [socketText]
  · simp [socketText, List.append_assoc]
  · simp [socketText, List.length_append]
    omega

theorem nethttptestServer_lifecycle (state : NethttptestState)
    (addressText : Str) (spawnOk : Bool) :
    (state.started = true ∨ state.closed = true →
      serverStartCommon state false addressText spawnOk = state) ∧
    (state.started = false → state.closed = false →
      (serverStartCommon state false addressText spawnOk).started = true ∧
      (serverStartCommon state false addressText spawnOk).url =
        strLit "http://" ++ addressText ∧
      (serverStartCommon state true addressText spawnOk).url =
        strLit "https://" ++ addressText) ∧
    serverClose (serverClose state) = serverClose state ∧
    (serverClose state).closed = true := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    by_cases hs : state.started = true ∨ state.closed = true
    · simp [serverStartCommon, hs]
    · exact absurd h hs
  · intro hs hc
    simp [serverStartCommon, hs, hc]
  · unfold serverClose
    by_cases hc : state.closed = true
    · simp [hc]
    · simp [hc]
  · unfold serverClose
    by_cases hc : state.closed = true
    · simp [hc]
    · simp [hc]

theorem nethttptestRemoveHandle_laws (h : Nat) (handles : List Nat) :
    (removeHandle h handles).length ≤ handles.length ∧
    h ∉ removeHandle h handles ∧
    (∀ x, x ∈ removeHandle h handles → x ∈ handles) := by
  induction handles with
  | nil => simp [removeHandle]
  | cons y ys ih =>
      by_cases hy : y = h
      · have hred : removeHandle h (y :: ys) = removeHandle h ys := by
          simp [removeHandle, hy]
        rw [hred]
        refine ⟨?_, ?_, ?_⟩
        · simp only [List.length_cons]
          omega
        · exact ih.2.1
        · intro x hx
          exact List.mem_cons_of_mem y (ih.2.2 x hx)
      · have hred : removeHandle h (y :: ys) = y :: removeHandle h ys := by
          simp [removeHandle, hy]
        rw [hred]
        refine ⟨?_, ?_, ?_⟩
        · simp only [List.length_cons]
          omega
        · intro hmem
          simp only [List.mem_cons] at hmem
          rcases hmem with hhy | hx
          · exact hy hhy.symm
          · exact ih.2.1 hx
        · intro x hx
          simp only [List.mem_cons] at hx
          rcases hx with hxy | hx
          · rw [hxy]
            simp
          · exact List.mem_cons_of_mem y (ih.2.2 x hx)

end XDesign.Stdlib.HTTPSmallMore
