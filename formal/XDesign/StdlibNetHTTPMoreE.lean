/-
  XDesign.Stdlib.NetHTTPMoreE
  ---------------------------
  Lean 4 contract model (Init/core only, no Mathlib) for additional pure
  function families in `stdlib/ext/http/nethttp.x`, complementary to
  `StdlibNetHTTPMoreC`, `StdlibNetHTTPMoreD`, `StdlibHTTP2`,
  `StdlibHTTPMoreC`, `StdlibHTTPSmallMore`, `StdlibHTTPPlatformMore`,
  `StdlibNet2`, `StdlibNet2b`, `StdlibExtMop` and `StdlibTimeNetTextMore`:

  * SSE event formatting (`nethttp_sse_format_event`): header lines,
    payload line splitting, CR stripping and blank-line termination.
  * Byte scanning for the end of a header section and CRLF search from an
    offset (`nethttp_find_header_end`, `nethttp_find_crlf_from`), plus the
    bodyless-response predicate (`nethttp_response_is_bodyless`) and its
    relation to `nethttp_status_allows_body`.
  * Insertion sorting of directory entries (`nethttp_sort_entries`) over an
    abstract total order on names: permutation, sortedness and idempotence.
  * Cross-Origin Protection (`nethttp_normalize_origin`,
    `nethttp_cors_path_bypassed`, `nethttp_cors_origin_trusted`,
    `nethttp_cors_check`): origin normalization, bypass glob dispatch,
    trusted-origin lookup and fetch-site/same-host decisions.
  * Request-target formatting and Basic authorization helpers
    (`nethttp_request_target`, `nethttp_request_basic_auth`,
    `nethttp_request_set_basic_auth`, `nethttp_proxy_authorization`).
  * Filesystem name cleaning (`nethttp_clean_fs_name`).
  * Protocol configuration, rendering and TLS dialer detection
    (`nethttp_new_protocols`, `nethttp_protocols_*`,
    `nethttp_protocols_string`, `nethttp_transport_has_tls_dialer`).

  Conventions
  * Text and bytes are `List Nat` code lists; `lit` converts fixed string
    literals.  `Except Str α` models `Result<T, Error>`; `Option` is used
    where presence is all that matters.
  * Runtime, URL, base64/UTF-8, filesystem and clock boundaries are abstract
    parameters; only the pure record shaping, branching, scanning and
    arithmetic around them is modeled.  See `formal/ProofLedgerNetHTTPMoreE.md`.
-/
import Init

set_option maxRecDepth 8000

namespace XDesign.Stdlib.NetHTTPMoreE

abbrev Str := List Nat
abbrev Bytes := List Nat

def lit (s : String) : Str := s.toList.map Char.toNat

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

theorem moreE_strPrefix_iff (p s : Str) :
    strPrefix p s = true ↔ ∃ rest, s = p ++ rest := by
  induction p generalizing s with
  | nil => simp [strPrefix]
  | cons a as ih =>
      cases s with
      | nil => simp [strPrefix]
      | cons b bs =>
          unfold strPrefix
          rw [Bool.and_eq_true, beq_iff_eq]
          constructor
          · intro h
            rcases h with ⟨h1, h2⟩
            subst h1
            rcases (ih bs).mp h2 with ⟨rest, hr⟩
            exact ⟨rest, by simp [hr]⟩
          · intro h
            rcases h with ⟨rest, hr⟩
            injection hr with h1 h2
            subst h1
            exact ⟨rfl, (ih bs).mpr ⟨rest, h2⟩⟩

theorem moreE_findChar_some_bounds (t : Nat) (s : Str) (i : Nat)
    (h : findChar t s = some i) : i < s.length := by
  induction s generalizing i with
  | nil => simp [findChar] at h
  | cons c cs ih =>
      unfold findChar at h
      by_cases hc : c = t
      · rw [ite_eq_left hc] at h
        injection h with hi
        subst hi
        simp
      · rw [ite_eq_right hc] at h
        cases hr : findChar t cs with
        | none => rw [hr] at h; simp at h
        | some j =>
            rw [hr] at h
            injection h with hi
            have hj := ih j hr
            rw [List.length_cons]
            omega

theorem moreE_findChar_some_recompose (t : Nat) (s : Str) (i : Nat)
    (h : findChar t s = some i) :
    s.take i ++ [t] ++ s.drop (i + 1) = s := by
  induction s generalizing i with
  | nil => simp [findChar] at h
  | cons c cs ih =>
      unfold findChar at h
      by_cases hc : c = t
      · rw [ite_eq_left hc] at h
        injection h with hi
        subst hi
        subst hc
        simp
      · rw [ite_eq_right hc] at h
        cases hr : findChar t cs with
        | none => rw [hr] at h; simp at h
        | some j =>
            rw [hr] at h
            injection h with hi
            subst hi
            have hrec := ih j hr
            have h2 : j + 2 = (j + 1) + 1 := by omega
            rw [List.take_succ_cons, h2, List.drop_succ_cons]
            simp only [List.cons_append]
            rw [hrec]

-- ===========================================================================
-- SSE event formatting
-- ===========================================================================

def stripTrailingCR (s : Str) : Str :=
  match s.reverse with
  | [] => []
  | c :: cs => if c = 13 then cs.reverse else s

def sseLinesAux (cur : Str) : Str → List Str
  | [] => if cur = [] then [] else [stripTrailingCR cur.reverse]
  | c :: cs =>
      if c = 10 then stripTrailingCR cur.reverse :: sseLinesAux [] cs
      else sseLinesAux (c :: cur) cs

def sseLines (s : Str) : List Str := sseLinesAux [] s

def sseDataLines (payload : Str) : List Str :=
  if payload = [] then [[]] else sseLines payload

structure SseEvent where
  eventType : Str
  id : Str
  hasRetry : Bool
  retry : Nat
  data : Str

def renderSseLines : List Str → Str
  | [] => []
  | l :: ls => lit "data: " ++ l ++ [10] ++ renderSseLines ls

def formatSseEvent (e : SseEvent) : Str :=
  (if e.eventType ≠ [] then lit "event: " ++ e.eventType ++ [10] else []) ++
  (if e.id ≠ [] then lit "id: " ++ e.id ++ [10] else []) ++
  (if e.hasRetry = true then lit "retry: " ++ natStr e.retry ++ [10] else []) ++
  renderSseLines (sseDataLines e.data) ++ [10]

theorem moreE_reverse_eq_nil (s : Str) : s.reverse = [] ↔ s = [] := by
  constructor
  · intro h
    have := congrArg List.reverse h
    simpa using this
  · intro h
    subst h
    rfl

theorem moreE_sseLines_single (s : Str) (hne : s ≠ [])
    (h : findChar 10 s = none) :
    sseLines s = [stripTrailingCR s] := by
  have aux : ∀ (cur t : Str), findChar 10 t = none →
      sseLinesAux cur t =
        (if cur.reverse ++ t = [] then [] else [stripTrailingCR (cur.reverse ++ t)]) := by
    intro cur t
    induction t generalizing cur with
    | nil =>
        intro ht
        unfold sseLinesAux
        rw [List.append_nil]
        by_cases hc : cur = []
        · subst hc
          simp
        · have hrev : cur.reverse ≠ [] := by
            intro hr
            exact hc ((moreE_reverse_eq_nil cur).mp hr)
          rw [ite_eq_right hc, ite_eq_right hrev]
    | cons c cs ih =>
        intro ht
        unfold findChar at ht
        by_cases hc : c = 10
        · rw [ite_eq_left hc] at ht
          simp at ht
        · rw [ite_eq_right hc] at ht
          cases hr : findChar 10 cs with
          | some j => rw [hr] at ht; simp at ht
          | none =>
              unfold sseLinesAux
              rw [ite_eq_right hc]
              rw [ih (c :: cur) hr]
              have happ : (c :: cur).reverse ++ cs = cur.reverse ++ (c :: cs) := by
                simp [List.reverse_cons, List.append_assoc]
              rw [happ]
  unfold sseLines
  rw [aux [] s h]
  simp [hne]

theorem moreE_sseDataLines_ne_nil (payload : Str) : sseDataLines payload ≠ [] := by
  have aux : ∀ (cur t : Str), (cur ≠ [] ∨ t ≠ []) → sseLinesAux cur t ≠ [] := by
    intro cur t
    induction t generalizing cur with
    | nil =>
        intro h
        unfold sseLinesAux
        by_cases hc : cur = []
        · subst hc
          simp at h
        · rw [ite_eq_right hc]
          simp
    | cons c cs ih =>
        intro h
        unfold sseLinesAux
        by_cases hc : c = 10
        · rw [ite_eq_left hc]
          simp
        · rw [ite_eq_right hc]
          exact ih (c :: cur) (Or.inl (by simp))
  unfold sseDataLines
  by_cases h : payload = []
  · rw [ite_eq_left h]
    simp
  · rw [ite_eq_right h]
    cases payload with
    | nil => contradiction
    | cons c cs =>
        unfold sseLines
        exact aux [] (c :: cs) (Or.inr (by simp))

theorem moreE_renderSseLines_ends_nl (ls : List Str) (h : ls ≠ []) :
    ∃ pre, renderSseLines ls = pre ++ [10] := by
  revert h
  induction ls with
  | nil => intro h; contradiction
  | cons l ls ih =>
      intro h
      cases ls with
      | nil =>
          refine ⟨lit "data: " ++ l, ?_⟩
          simp [renderSseLines]
      | cons l2 ls2 =>
          rcases ih (by simp) with ⟨pre, hp⟩
          refine ⟨lit "data: " ++ l ++ [10] ++ pre, ?_⟩
          have hun : renderSseLines (l :: l2 :: ls2) =
              lit "data: " ++ l ++ [10] ++ renderSseLines (l2 :: ls2) := by
            simp [renderSseLines]
          rw [hun, hp]
          simp [List.append_assoc]

theorem nethttp_sseFormatEvent_empty :
    formatSseEvent {eventType := [], id := [], hasRetry := false, retry := 0, data := []} =
      lit "data: \n\n" := by
  decide

theorem nethttp_sseFormatEvent_headerPrefixes (e : SseEvent) :
    (e.eventType ≠ [] →
      ∃ rest, formatSseEvent e = lit "event: " ++ e.eventType ++ [10] ++ rest) ∧
    (e.eventType = [] → e.id ≠ [] →
      ∃ rest, formatSseEvent e = lit "id: " ++ e.id ++ [10] ++ rest) ∧
    (e.eventType = [] → e.id = [] → e.hasRetry = true →
      ∃ rest, formatSseEvent e = lit "retry: " ++ natStr e.retry ++ [10] ++ rest) := by
  constructor
  · intro h
    refine ⟨(if e.id ≠ [] then lit "id: " ++ e.id ++ [10] else []) ++
            (if e.hasRetry = true then lit "retry: " ++ natStr e.retry ++ [10] else []) ++
            renderSseLines (sseDataLines e.data) ++ [10], ?_⟩
    unfold formatSseEvent
    rw [ite_eq_left h]
    simp [List.append_assoc]
  · constructor
    · intro h1 h2
      have hn1 : ¬ e.eventType ≠ [] := fun hh => hh h1
      refine ⟨(if e.hasRetry = true then lit "retry: " ++ natStr e.retry ++ [10] else []) ++
              renderSseLines (sseDataLines e.data) ++ [10], ?_⟩
      unfold formatSseEvent
      rw [ite_eq_right hn1, ite_eq_left h2]
      simp [List.append_assoc]
    · intro h1 h2 h3
      have hn1 : ¬ e.eventType ≠ [] := fun hh => hh h1
      have hn2 : ¬ e.id ≠ [] := fun hh => hh h2
      refine ⟨renderSseLines (sseDataLines e.data) ++ [10], ?_⟩
      unfold formatSseEvent
      rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_left h3]
      simp

theorem nethttp_sseFormatEvent_endsBlank (e : SseEvent) :
    ∃ pre, formatSseEvent e = pre ++ [10, 10] := by
  have hne := moreE_sseDataLines_ne_nil e.data
  rcases moreE_renderSseLines_ends_nl (sseDataLines e.data) hne with ⟨p, hp⟩
  refine ⟨(if e.eventType ≠ [] then lit "event: " ++ e.eventType ++ [10] else []) ++
          (if e.id ≠ [] then lit "id: " ++ e.id ++ [10] else []) ++
          (if e.hasRetry = true then lit "retry: " ++ natStr e.retry ++ [10] else []) ++ p, ?_⟩
  unfold formatSseEvent
  rw [hp]
  simp [List.append_assoc]

theorem nethttp_sseFormatEvent_examples :
    formatSseEvent {eventType := lit "message", id := lit "id1", hasRetry := true, retry := 7, data := lit "hello\nworld\n"} =
      lit "event: message\nid: id1\nretry: 7\ndata: hello\ndata: world\n\n" ∧
    formatSseEvent {eventType := [], id := [], hasRetry := false, retry := 0, data := lit "a\r\nb"} =
      lit "data: a\ndata: b\n\n" ∧
    formatSseEvent {eventType := [], id := [], hasRetry := false, retry := 0, data := []} =
      lit "data: \n\n" := by
  decide


-- ===========================================================================
-- Byte-level header/CRLF scanning and bodyless responses
-- ===========================================================================

def isHeaderSepAt : Bytes → Bool
  | 13 :: 10 :: 13 :: 10 :: _ => true
  | _ => false

def isCrlfAt : Bytes → Bool
  | 13 :: 10 :: _ => true
  | _ => false

def findHeaderEnd : Bytes → Option Nat
  | [] => none
  | b :: rest =>
      if isHeaderSepAt (b :: rest) = true then some 0
      else match findHeaderEnd rest with
        | none => none
        | some k => some (k + 1)

def findHeaderEndInt (data : Bytes) : Int :=
  match findHeaderEnd data with
  | none => -1
  | some i => Int.ofNat i

theorem moreE_findHeaderEnd_some_bounds (data : Bytes) (i : Nat)
    (h : findHeaderEnd data = some i) : i + 3 < data.length := by
  induction data generalizing i with
  | nil => simp [findHeaderEnd] at h
  | cons b rest ih =>
      unfold findHeaderEnd at h
      by_cases hs : isHeaderSepAt (b :: rest) = true
      · rw [ite_eq_left hs] at h
        injection h with hi
        have hi' : i = 0 := by omega
        rw [hi']
        cases rest with
        | nil => simp [isHeaderSepAt] at hs
        | cons x2 rest2 =>
            cases rest2 with
            | nil => simp [isHeaderSepAt] at hs
            | cons x3 rest3 =>
                cases rest3 with
                | nil => simp [isHeaderSepAt] at hs
                | cons x4 rest4 =>
                    simp only [List.length_cons]
                    omega
      · rw [ite_eq_right hs] at h
        cases hf : findHeaderEnd rest with
        | none => rw [hf] at h; simp at h
        | some k =>
            rw [hf] at h
            injection h with hi
            have hk := ih k hf
            have hi' : i = k + 1 := by omega
            rw [hi']
            simp only [List.length_cons]
            omega

theorem moreE_findHeaderEnd_some_match (data : Bytes) (i : Nat)
    (h : findHeaderEnd data = some i) : isHeaderSepAt (data.drop i) = true := by
  induction data generalizing i with
  | nil => simp [findHeaderEnd] at h
  | cons b rest ih =>
      unfold findHeaderEnd at h
      by_cases hs : isHeaderSepAt (b :: rest) = true
      · rw [ite_eq_left hs] at h
        injection h with hi
        have hi' : i = 0 := by omega
        rw [hi']
        simpa using hs
      · rw [ite_eq_right hs] at h
        cases hf : findHeaderEnd rest with
        | none => rw [hf] at h; simp at h
        | some k =>
            rw [hf] at h
            injection h with hi
            have hk := ih k hf
            have hi' : i = k + 1 := by omega
            rw [hi', List.drop_succ_cons]
            exact hk

theorem moreE_findHeaderEnd_some_min (data : Bytes) (i : Nat)
    (h : findHeaderEnd data = some i) :
    ∀ j, j < i → isHeaderSepAt (data.drop j) = false := by
  induction data generalizing i with
  | nil => simp [findHeaderEnd] at h
  | cons b rest ih =>
      unfold findHeaderEnd at h
      by_cases hs : isHeaderSepAt (b :: rest) = true
      · rw [ite_eq_left hs] at h
        injection h with hi
        intro j hj
        omega
      · rw [ite_eq_right hs] at h
        have hsf : isHeaderSepAt (b :: rest) = false := by
          cases hv : isHeaderSepAt (b :: rest) <;> simp_all
        cases hf : findHeaderEnd rest with
        | none => rw [hf] at h; simp at h
        | some k =>
            rw [hf] at h
            injection h with hi
            intro j hj
            by_cases hj0 : j = 0
            · subst hj0
              simpa using hsf
            · have hjpos : j = (j - 1) + 1 := by omega
              rw [hjpos, List.drop_succ_cons]
              apply ih k hf
              omega

theorem moreE_findHeaderEnd_none_iff (data : Bytes) :
    findHeaderEnd data = none ↔ ∀ j, isHeaderSepAt (data.drop j) = false := by
  induction data with
  | nil => simp [findHeaderEnd, isHeaderSepAt]
  | cons b rest ih =>
      unfold findHeaderEnd
      by_cases hs : isHeaderSepAt (b :: rest) = true
      · rw [ite_eq_left hs]
        constructor
        · intro h; simp at h
        · intro hall
          have h0 := hall 0
          simp only [List.drop_zero] at h0
          rw [hs] at h0
          simp at h0
      · rw [ite_eq_right hs]
        have hsf : isHeaderSepAt (b :: rest) = false := by
          cases hv : isHeaderSepAt (b :: rest) <;> simp_all
        by_cases hfn : findHeaderEnd rest = none
        · rw [hfn]
          constructor
          · intro h j
            by_cases hj : j = 0
            · subst hj; simpa using hsf
            · have hjpos : j = (j - 1) + 1 := by omega
              rw [hjpos, List.drop_succ_cons]
              exact (ih.mp hfn) (j - 1)
          · intro hall
            rfl
        · have hk_ex : ∃ k, findHeaderEnd rest = some k := by
            cases hv : findHeaderEnd rest with
            | none => exact absurd hv hfn
            | some k => exact ⟨k, rfl⟩
          rcases hk_ex with ⟨k, hfk⟩
          rw [hfk]
          constructor
          · intro h
            simp at h
          · intro hall
            have hrest : ∀ j, isHeaderSepAt (rest.drop j) = false := by
              intro j
              have hj := hall (j + 1)
              rw [List.drop_succ_cons] at hj
              exact hj
            have hnone := ih.mpr hrest
            rw [hnone] at hfn
            exact absurd rfl hfn

theorem moreE_findHeaderEnd_sound (data : Bytes) (i : Nat)
    (hmatch : isHeaderSepAt (data.drop i) = true)
    (hmin : ∀ j, j < i → isHeaderSepAt (data.drop j) = false) :
    findHeaderEnd data = some i := by
  induction data generalizing i with
  | nil => simp [isHeaderSepAt] at hmatch
  | cons b rest ih =>
      cases i with
      | zero =>
          have h0 : isHeaderSepAt (b :: rest) = true := by simpa using hmatch
          unfold findHeaderEnd
          rw [ite_eq_left h0]
      | succ i' =>
          have h0f := hmin 0 (by omega)
          simp only [List.drop_zero] at h0f
          have h0 : ¬ isHeaderSepAt (b :: rest) = true := by
            intro ht
            rw [h0f] at ht
            simp at ht
          unfold findHeaderEnd
          rw [ite_eq_right h0]
          have hmatch' : isHeaderSepAt (rest.drop i') = true := by
            rw [List.drop_succ_cons] at hmatch
            exact hmatch
          have hmin' : ∀ j, j < i' → isHeaderSepAt (rest.drop j) = false := by
            intro j hj
            have h := hmin (j + 1) (by omega)
            rw [List.drop_succ_cons] at h
            exact h
          have hrec := ih i' hmatch' hmin'
          rw [hrec]

theorem nethttp_findHeaderEnd_examples :
    findHeaderEnd [97, 13, 10, 13, 10, 98] = some 1 ∧
    findHeaderEnd [13, 10, 13, 10] = some 0 ∧
    findHeaderEnd [97, 98, 99] = none ∧
    findHeaderEndInt [97, 13, 10, 13, 10, 98] = 1 ∧
    findHeaderEndInt [97, 98, 99] = -1 := by
  decide

def findCrlfAt : Bytes → Option Nat
  | [] => none
  | b :: rest =>
      if isCrlfAt (b :: rest) = true then some 0
      else match findCrlfAt rest with
        | none => none
        | some k => some (k + 1)

def findCrlfFrom (data : Bytes) (pos : Nat) : Option Nat :=
  match findCrlfAt (data.drop pos) with
  | none => none
  | some k => some (pos + k)

theorem moreE_findCrlfAt_some_laws (data : Bytes) (i : Nat)
    (h : findCrlfAt data = some i) :
    i + 1 < data.length ∧ isCrlfAt (data.drop i) = true := by
  induction data generalizing i with
  | nil => simp [findCrlfAt] at h
  | cons b rest ih =>
      unfold findCrlfAt at h
      by_cases hs : isCrlfAt (b :: rest) = true
      · rw [ite_eq_left hs] at h
        injection h with hi
        have hi' : i = 0 := by omega
        subst hi'
        constructor
        · cases rest with
          | nil => simp [isCrlfAt] at hs
          | cons x2 rest2 =>
              simp only [List.length_cons]
              omega
        · simpa using hs
      · rw [ite_eq_right hs] at h
        cases hf : findCrlfAt rest with
        | none => rw [hf] at h; simp at h
        | some k =>
            rw [hf] at h
            injection h with hi
            have hk := ih k hf
            have hi' : i = k + 1 := by omega
            constructor
            · rw [hi']
              simp only [List.length_cons]
              omega
            · rw [hi', List.drop_succ_cons]
              exact hk.2

theorem moreE_findCrlfAt_none_iff (data : Bytes) :
    findCrlfAt data = none ↔ ∀ j, isCrlfAt (data.drop j) = false := by
  induction data with
  | nil => simp [findCrlfAt, isCrlfAt]
  | cons b rest ih =>
      unfold findCrlfAt
      by_cases hs : isCrlfAt (b :: rest) = true
      · rw [ite_eq_left hs]
        constructor
        · intro h; simp at h
        · intro hall
          have h0 := hall 0
          simp only [List.drop_zero] at h0
          rw [hs] at h0
          simp at h0
      · rw [ite_eq_right hs]
        have hsf : isCrlfAt (b :: rest) = false := by
          cases hv : isCrlfAt (b :: rest) <;> simp_all
        by_cases hfn : findCrlfAt rest = none
        · rw [hfn]
          constructor
          · intro h j
            by_cases hj : j = 0
            · subst hj; simpa using hsf
            · have hjpos : j = (j - 1) + 1 := by omega
              rw [hjpos, List.drop_succ_cons]
              exact (ih.mp hfn) (j - 1)
          · intro hall
            rfl
        · have hk_ex : ∃ k, findCrlfAt rest = some k := by
            cases hv : findCrlfAt rest with
            | none => exact absurd hv hfn
            | some k => exact ⟨k, rfl⟩
          rcases hk_ex with ⟨k, hfk⟩
          rw [hfk]
          constructor
          · intro h; simp at h
          · intro hall
            have hrest : ∀ j, isCrlfAt (rest.drop j) = false := by
              intro j
              have hj := hall (j + 1)
              rw [List.drop_succ_cons] at hj
              exact hj
            have hnone := ih.mpr hrest
            rw [hnone] at hfn
            exact absurd rfl hfn

theorem nethttp_findCrlfFrom_laws (data : Bytes) (pos : Nat) :
    (∀ i, findCrlfFrom data pos = some i →
      pos ≤ i ∧ i + 1 < data.length ∧ isCrlfAt (data.drop i) = true) ∧
    (findCrlfFrom data pos = none ↔
      ∀ j, isCrlfAt (data.drop (pos + j)) = false) := by
  constructor
  · intro i h
    unfold findCrlfFrom at h
    cases hf : findCrlfAt (data.drop pos) with
    | none => rw [hf] at h; simp at h
    | some k =>
        rw [hf] at h
        injection h with hi
        have hk := moreE_findCrlfAt_some_laws (data.drop pos) k hf
        have hpos : pos + (k + 1) < data.length := by
          have hlen : k + 1 < (data.drop pos).length := hk.1
          rw [List.length_drop] at hlen
          by_cases hp : pos ≤ data.length
          · omega
          · have hsub : data.length - pos = 0 := Nat.sub_eq_zero_of_le (by omega)
            rw [hsub] at hlen
            omega
        have hi' : i = pos + k := by omega
        constructor
        · omega
        · constructor
          · omega
          · rw [hi']
            have hdd : data.drop (pos + k) = (data.drop pos).drop k := by
              rw [← List.drop_drop (i := k) (j := pos) (l := data)]
            rw [hdd]
            exact hk.2
  · constructor
    · intro h j
      unfold findCrlfFrom at h
      cases hf : findCrlfAt (data.drop pos) with
      | none =>
          have hnone := (moreE_findCrlfAt_none_iff (data.drop pos)).mp hf
          have hj := hnone j
          have hdd : (data.drop pos).drop j = data.drop (pos + j) :=
            List.drop_drop (i := j) (j := pos) (l := data)
          rwa [hdd] at hj
      | some k => rw [hf] at h; simp at h
    · intro hall
      unfold findCrlfFrom
      cases hf : findCrlfAt (data.drop pos) with
      | none => rfl
      | some k =>
          exfalso
          have hall' : ∀ j, isCrlfAt ((data.drop pos).drop j) = false := by
            intro j
            have hm := hall j
            have hdd : (data.drop pos).drop j = data.drop (pos + j) :=
              List.drop_drop (i := j) (j := pos) (l := data)
            rwa [hdd]
          have hnone := (moreE_findCrlfAt_none_iff (data.drop pos)).mpr hall'
          rw [hf] at hnone
          simp at hnone

def statusAllowsBody (code : Nat) : Bool :=
  !((decide (100 ≤ code ∧ code < 200)) || (code == 204) || (code == 304))

def responseIsBodyless (method : Str) (code : Nat) : Bool :=
  (upperStr method == lit "HEAD") || (decide (100 ≤ code ∧ code ≤ 199)) ||
    (code == 204) || (code == 304)

theorem nethttp_responseIsBodyless_iff (method : Str) (code : Nat) :
    responseIsBodyless method code = true ↔
      upperStr method = lit "HEAD" ∨ (100 ≤ code ∧ code ≤ 199) ∨
        code = 204 ∨ code = 304 := by
  unfold responseIsBodyless
  rw [Bool.or_eq_true, Bool.or_eq_true, Bool.or_eq_true]
  simp [beq_iff_eq, decide_eq_true_eq, or_assoc]

theorem nethttp_responseIsBodyless_eq_head_or_not_allows (method : Str) (code : Nat) :
    responseIsBodyless method code = true ↔
      upperStr method = lit "HEAD" ∨ statusAllowsBody code = false := by
  rw [nethttp_responseIsBodyless_iff]
  constructor
  · intro h
    rcases h with h | h | h | h
    · exact Or.inl h
    · right
      unfold statusAllowsBody
      rcases h with ⟨h1, h2⟩
      have hlt : code < 200 := by omega
      have hd1 : decide (100 ≤ code ∧ code < 200) = true := by simp [h1, hlt]
      have hne204 : (code == 204) = false := by simp; omega
      have hne304 : (code == 304) = false := by simp; omega
      simp [hd1, hne204, hne304]
    · right
      unfold statusAllowsBody
      subst h
      decide
    · right
      unfold statusAllowsBody
      subst h
      decide
  · intro h
    rcases h with h | h
    · exact Or.inl h
    · unfold statusAllowsBody at h
      have hb : ((decide (100 ≤ code ∧ code < 200)) || (code == 204) || (code == 304)) = true := by
        cases hv : ((decide (100 ≤ code ∧ code < 200)) || (code == 204) || (code == 304)) <;> simp_all
      rw [Bool.or_eq_true, Bool.or_eq_true] at hb
      rcases hb with (hd | h204) | h304
      · have hcond := of_decide_eq_true hd
        exact Or.inr (Or.inl ⟨hcond.1, by omega⟩)
      · have hc : code = 204 := beq_iff_eq.mp h204
        exact Or.inr (Or.inr (Or.inl hc))
      · have hc : code = 304 := beq_iff_eq.mp h304
        exact Or.inr (Or.inr (Or.inr hc))

theorem nethttp_responseIsBodyless_examples :
    responseIsBodyless (lit "GET") 200 = false ∧
    responseIsBodyless (lit "HEAD") 200 = true ∧
    responseIsBodyless (lit "head") 200 = true ∧
    responseIsBodyless (lit "GET") 100 = true ∧
    responseIsBodyless (lit "GET") 199 = true ∧
    responseIsBodyless (lit "GET") 204 = true ∧
    responseIsBodyless (lit "POST") 304 = true ∧
    statusAllowsBody 200 = true ∧
    statusAllowsBody 204 = false := by
  decide


-- ===========================================================================
-- Directory-entry insertion sort (nethttp_sort_entries)
-- ===========================================================================

structure TotalOrder (α : Type) where
  le : α → α → Bool
  lt : α → α → Bool
  le_refl : ∀ x, le x x = true
  le_trans : ∀ x y z, le x y = true → le y z = true → le x z = true
  le_total : ∀ x y, le x y = true ∨ le y x = true
  lt_iff : ∀ x y, lt x y = true ↔ le x y = true ∧ le y x = false

def pullbackOrder {α β : Type} (ord : TotalOrder β) (f : α → β) : TotalOrder α where
  le x y := ord.le (f x) (f y)
  lt x y := ord.lt (f x) (f y)
  le_refl x := ord.le_refl (f x)
  le_trans x y z h1 h2 := ord.le_trans (f x) (f y) (f z) h1 h2
  le_total x y := ord.le_total (f x) (f y)
  lt_iff x y := ord.lt_iff (f x) (f y)

def SortedBy {α : Type} (ord : TotalOrder α) : List α → Prop
  | [] => True
  | x :: xs => (∀ y ∈ xs, ord.le x y = true) ∧ SortedBy ord xs

theorem moreE_not_lt_le {α : Type} (ord : TotalOrder α) (x y : α)
    (h : ord.lt x y = false) : ord.le y x = true := by
  by_cases hy : ord.le y x = true
  · exact hy
  · exfalso
    have hyf : ord.le y x = false := by
      cases hv : ord.le y x <;> simp_all
    rcases ord.le_total x y with hxy | hyx
    · have hlt : ord.lt x y = true := (ord.lt_iff x y).mpr ⟨hxy, hyf⟩
      rw [h] at hlt
      simp at hlt
    · exact hy hyx

def insertBy {α : Type} (ord : TotalOrder α) (x : α) : List α → List α
  | [] => [x]
  | y :: ys =>
      if ord.lt x y = true then x :: y :: ys
      else y :: insertBy ord x ys

theorem moreE_insertBy_perm {α : Type} (ord : TotalOrder α) (x : α) (ys : List α) :
    List.Perm (insertBy ord x ys) (x :: ys) := by
  induction ys with
  | nil => exact List.Perm.refl [x]
  | cons y ys ih =>
      unfold insertBy
      by_cases h : ord.lt x y = true
      · rw [ite_eq_left h]
      · rw [ite_eq_right h]
        have h1 : List.Perm (y :: insertBy ord x ys) (y :: x :: ys) :=
          List.Perm.cons y ih
        have h2 : List.Perm (y :: x :: ys) (x :: y :: ys) :=
          List.Perm.swap x y ys
        exact List.Perm.trans h1 h2

theorem moreE_insertBy_sorted {α : Type} (ord : TotalOrder α) (x : α) (ys : List α)
    (h : SortedBy ord ys) : SortedBy ord (insertBy ord x ys) := by
  induction ys with
  | nil => simp [insertBy, SortedBy]
  | cons y ys ih =>
      have hhead : ∀ z ∈ ys, ord.le y z = true := h.1
      have htail : SortedBy ord ys := h.2
      have ih' := ih htail
      unfold insertBy
      by_cases hlt : ord.lt x y = true
      · rw [ite_eq_left hlt]
        have hxy : ord.le x y = true := ((ord.lt_iff x y).mp hlt).1
        constructor
        · intro z hz
          rcases List.mem_cons.mp hz with hz | hz
          · subst hz
            exact hxy
          · exact ord.le_trans x y z hxy (hhead z hz)
        · constructor
          · exact hhead
          · exact htail
      · rw [ite_eq_right hlt]
        have hltf : ord.lt x y = false := by
          cases hv : ord.lt x y <;> simp_all
        have hyx : ord.le y x = true := moreE_not_lt_le ord x y hltf
        constructor
        · intro z hz
          have hp : z ∈ insertBy ord x ys ↔ z ∈ x :: ys :=
            List.Perm.mem_iff (moreE_insertBy_perm ord x ys)
          rcases List.mem_cons.mp (hp.mp hz) with hx | hys
          · subst hx
            exact hyx
          · exact hhead z hys
        · exact ih'

theorem moreE_insertBy_append_of_no_lt {α : Type} (ord : TotalOrder α) (x : α)
    (xs : List α) (h : ∀ y ∈ xs, ord.lt x y = false) :
    insertBy ord x xs = xs ++ [x] := by
  induction xs with
  | nil => rfl
  | cons y ys ih =>
      have hfy : ord.lt x y = false := h y (by simp)
      have hnot : ¬ ord.lt x y = true := by
        intro ht
        rw [hfy] at ht
        simp at ht
      unfold insertBy
      rw [ite_eq_right hnot]
      have ih' := ih (fun z hz => h z (List.mem_cons.mpr (Or.inr hz)))
      rw [ih']
      simp

def sortGo {α : Type} (ord : TotalOrder α) : List α → List α → List α
  | [], acc => acc
  | x :: xs, acc => sortGo ord xs (insertBy ord x acc)

def sortBy {α : Type} (ord : TotalOrder α) (xs : List α) : List α :=
  sortGo ord xs []

theorem moreE_sortGo_perm {α : Type} (ord : TotalOrder α) (xs acc : List α) :
    List.Perm (sortGo ord xs acc) (xs ++ acc) := by
  induction xs generalizing acc with
  | nil => simp [sortGo]
  | cons x xs ih =>
      have h1 := ih (insertBy ord x acc)
      have h2 : List.Perm (xs ++ insertBy ord x acc) (xs ++ (x :: acc)) :=
        List.Perm.append_left xs (moreE_insertBy_perm ord x acc)
      have h3 : List.Perm (xs ++ (x :: acc)) ((x :: xs) ++ acc) :=
        List.perm_middle (a := x) (l₁ := xs) (l₂ := acc)
      exact List.Perm.trans h1 (List.Perm.trans h2 h3)

theorem moreE_sortGo_sorted {α : Type} (ord : TotalOrder α) (xs acc : List α)
    (h : SortedBy ord acc) : SortedBy ord (sortGo ord xs acc) := by
  induction xs generalizing acc with
  | nil => exact h
  | cons x xs ih =>
      exact ih (insertBy ord x acc) (moreE_insertBy_sorted ord x acc h)

theorem moreE_sortedBy_append {α : Type} (ord : TotalOrder α) (a b : List α)
    (h : SortedBy ord (a ++ b)) :
    SortedBy ord a ∧ SortedBy ord b ∧ ∀ x ∈ a, ∀ y ∈ b, ord.le x y = true := by
  induction a with
  | nil =>
      refine ⟨trivial, ?_, ?_⟩
      · simpa using h
      · intro x hx
        simp at hx
  | cons x xs ih =>
      simp only [List.cons_append] at h
      have hxall : ∀ y ∈ xs ++ b, ord.le x y = true := h.1
      have hrest : SortedBy ord (xs ++ b) := h.2
      rcases ih hrest with ⟨hsa, hsb, hcross⟩
      constructor
      · constructor
        · intro y hy
          exact hxall y (List.mem_append.mpr (Or.inl hy))
        · exact hsa
      · constructor
        · exact hsb
        · intro a' ha' b' hb'
          rcases List.mem_cons.mp ha' with rfl | ha''
          · exact hxall b' (List.mem_append.mpr (Or.inr hb'))
          · exact hcross a' ha'' b' hb'

theorem moreE_sortBy_of_sorted {α : Type} (ord : TotalOrder α) (xs : List α)
    (h : SortedBy ord xs) : sortBy ord xs = xs := by
  have go : ∀ (acc input : List α), SortedBy ord (acc ++ input) →
      sortGo ord input acc = acc ++ input := by
    intro acc input
    induction input generalizing acc with
    | nil =>
        intro h
        simp [sortGo]
    | cons x xs ih =>
        intro h
        have helim := moreE_sortedBy_append ord acc (x :: xs) h
        have hno : ∀ y ∈ acc, ord.lt x y = false := by
          intro y hy
          have hyx : ord.le y x = true :=
            helim.2.2 y hy x (by simp [List.mem_cons])
          by_cases hlt : ord.lt x y = true
          · have hnot : ord.le y x = false := ((ord.lt_iff x y).mp hlt).2
            rw [hyx] at hnot
            simp at hnot
          · cases hv : ord.lt x y <;> simp_all
        have hins := moreE_insertBy_append_of_no_lt ord x acc hno
        unfold sortGo
        rw [hins]
        have heq : (acc ++ [x]) ++ xs = acc ++ (x :: xs) := by
          simp [List.append_assoc]
        have hsorted' : SortedBy ord ((acc ++ [x]) ++ xs) := by
          rw [heq]
          exact h
        have hgo := ih (acc ++ [x]) hsorted'
        rw [hgo]
        rw [heq]
  have hgo := go [] xs (by simpa using h)
  simpa [sortBy] using hgo

structure DirEntry where
  name : Str
  isDir : Bool

def dirEntryOrder (ord : TotalOrder Str) : TotalOrder DirEntry :=
  pullbackOrder ord DirEntry.name

def sortEntries (ord : TotalOrder Str) (entries : List DirEntry) : List DirEntry :=
  sortBy (dirEntryOrder ord) entries

theorem nethttp_sortEntries_perm (ord : TotalOrder Str) (entries : List DirEntry) :
    List.Perm (sortEntries ord entries) entries ∧
    (sortEntries ord entries).length = entries.length ∧
    ∀ e, e ∈ sortEntries ord entries ↔ e ∈ entries := by
  have hp : List.Perm (sortEntries ord entries) entries := by
    have h := moreE_sortGo_perm (dirEntryOrder ord) entries []
    simpa [sortEntries, sortBy] using h
  exact ⟨hp, hp.length_eq, fun e => hp.mem_iff⟩

theorem nethttp_sortEntries_sorted (ord : TotalOrder Str) (entries : List DirEntry) :
    SortedBy (dirEntryOrder ord) (sortEntries ord entries) := by
  have h := moreE_sortGo_sorted (dirEntryOrder ord) entries []
    (trivial : SortedBy (dirEntryOrder ord) [])
  simpa [sortEntries, sortBy] using h

theorem nethttp_sortEntries_idempotent (ord : TotalOrder Str) (entries : List DirEntry) :
    sortEntries ord (sortEntries ord entries) = sortEntries ord entries := by
  have hs := nethttp_sortEntries_sorted ord entries
  have h := moreE_sortBy_of_sorted (dirEntryOrder ord) (sortEntries ord entries) hs
  simpa [sortEntries] using h


-- ===========================================================================
-- Cross-Origin Protection logic (CORS)
-- ===========================================================================

structure OriginParts where
  scheme : Str
  host : Str
  port : Nat
  path : Str
  query : Str
  fragment : Str

def renderNormalizedOrigin (u : OriginParts) : Str :=
  u.scheme ++ lit "://" ++ lowerStr u.host ++
    (if u.port > 0 then lit ":" ++ natStr u.port else [])

def normalizeOriginParts (u : OriginParts) : Except Str Str :=
  if ¬ (u.scheme = lit "http" ∨ u.scheme = lit "https") then
    .error (lit "http: invalid origin scheme")
  else if u.host = [] then
    .error (lit "http: invalid origin host")
  else if u.path ≠ [] ∧ u.path ≠ lit "/" then
    .error (lit "http: invalid origin path")
  else if u.query ≠ [] ∨ u.fragment ≠ [] then
    .error (lit "http: invalid origin")
  else .ok (renderNormalizedOrigin u)

def normalizeOriginWith (parse : Str → Except Str OriginParts) (origin : Str) : Except Str Str :=
  match parse origin with
  | .error e => .error e
  | .ok u => normalizeOriginParts u

def originHttps8443 : OriginParts :=
  { scheme := lit "https", host := lit "ExAmPle.COM", port := 8443,
    path := [], query := [], fragment := [] }

def originHttp80 : OriginParts :=
  { scheme := lit "http", host := lit "Example.COM", port := 0,
    path := lit "/", query := [], fragment := [] }

def originBadPath : OriginParts :=
  { scheme := lit "https", host := lit "example.com", port := 0,
    path := lit "/x", query := [], fragment := [] }

theorem nethttp_normalizeOrigin_examples :
    normalizeOriginWith (fun _ => .ok originHttps8443) (lit "https://ExAmPle.COM:8443") =
      .ok (lit "https://example.com:8443") ∧
    normalizeOriginWith (fun _ => .ok originHttp80) (lit "HTTP://Example.COM/") =
      .ok (lit "http://example.com") ∧
    normalizeOriginWith (fun _ => .ok originBadPath) (lit "https://example.com/x") =
      .error (lit "http: invalid origin path") := by
  refine ⟨?_, ?_, ?_⟩ <;> rfl

theorem nethttp_normalizeOrigin_ok_iff (parse : Str → Except Str OriginParts)
    (origin out : Str) :
    normalizeOriginWith parse origin = .ok out ↔
      ∃ u, parse origin = .ok u ∧
        (u.scheme = lit "http" ∨ u.scheme = lit "https") ∧
        u.host ≠ [] ∧
        (u.path = [] ∨ u.path = lit "/") ∧
        u.query = [] ∧ u.fragment = [] ∧
        out = renderNormalizedOrigin u := by
  have hparts : ∀ u, normalizeOriginParts u = .ok out ↔
      (u.scheme = lit "http" ∨ u.scheme = lit "https") ∧
        u.host ≠ [] ∧
        (u.path = [] ∨ u.path = lit "/") ∧
        u.query = [] ∧ u.fragment = [] ∧
        out = renderNormalizedOrigin u := by
    intro u
    unfold normalizeOriginParts
    by_cases h1 : ¬ (u.scheme = lit "http" ∨ u.scheme = lit "https")
    · rw [ite_eq_left h1]
      constructor
      · intro h; simp at h
      · intro h; exact absurd h.1 h1
    · rw [ite_eq_right h1]
      have hs : u.scheme = lit "http" ∨ u.scheme = lit "https" := by
        by_cases hv : u.scheme = lit "http" ∨ u.scheme = lit "https"
        · exact hv
        · exact absurd hv h1
      by_cases h2 : u.host = []
      · rw [ite_eq_left h2]
        constructor
        · intro h; simp at h
        · intro h; exact absurd h2 h.2.1
      · rw [ite_eq_right h2]
        by_cases h3 : u.path ≠ [] ∧ u.path ≠ lit "/"
        · rw [ite_eq_left h3]
          constructor
          · intro h; simp at h
          · intro h
            rcases h.2.2.1 with hp | hp
            · exact absurd hp h3.1
            · exact absurd hp h3.2
        · rw [ite_eq_right h3]
          by_cases h4 : u.query ≠ [] ∨ u.fragment ≠ []
          · rw [ite_eq_left h4]
            constructor
            · intro h; simp at h
            · intro h
              rcases h4 with hq | hf
              · exact absurd h.2.2.2.1 hq
              · exact absurd h.2.2.2.2.1 hf
          · rw [ite_eq_right h4]
            have hpath : u.path = [] ∨ u.path = lit "/" := by
              by_cases hpe : u.path = lit "/"
              · exact Or.inr hpe
              · by_cases hp0 : u.path = []
                · exact Or.inl hp0
                · exfalso
                  exact h3 ⟨hp0, hpe⟩
            have hq : u.query = [] := by
              by_cases hqe : u.query = []
              · exact hqe
              · exfalso
                exact h4 (Or.inl hqe)
            have hfr : u.fragment = [] := by
              by_cases hfe : u.fragment = []
              · exact hfe
              · exfalso
                exact h4 (Or.inr hfe)
            constructor
            · intro h
              injection h with hout
              exact ⟨hs, h2, hpath, hq, hfr, hout.symm⟩
            · intro h
              rw [h.2.2.2.2.2]
  unfold normalizeOriginWith
  cases hparse : parse origin with
  | error e =>
      dsimp only
      constructor
      · intro h; simp at h
      · intro h
        rcases h with ⟨u, hu, _⟩
        simp at hu
  | ok u =>
      dsimp only
      rw [hparts u]
      constructor
      · intro h
        exact ⟨u, rfl, h⟩
      · intro h
        rcases h with ⟨u', hu', hvalid⟩
        injection hu' with heq
        subst heq
        exact hvalid

def corsPathBypassed (matchPat : Str → Str → Bool) (patterns : List Str) (path : Str) : Bool :=
  patterns.any (fun p => matchPat p path)

def corsOriginTrusted (parse : Str → Except Str OriginParts)
    (trusted : List Str) (origin : Str) : Bool :=
  match normalizeOriginWith parse origin with
  | .error _ => false
  | .ok text => decide (text ∈ trusted)

theorem nethttp_corsPathBypassed_laws (matchPat : Str → Str → Bool)
    (patterns : List Str) (path : Str) :
    (corsPathBypassed matchPat patterns path = true ↔
      ∃ p, p ∈ patterns ∧ matchPat p path = true) ∧
    corsPathBypassed matchPat [] path = false := by
  constructor
  · unfold corsPathBypassed
    exact List.any_eq_true
  · rfl

theorem nethttp_corsOriginTrusted_laws (parse : Str → Except Str OriginParts)
    (trusted : List Str) (origin : Str) :
    (corsOriginTrusted parse trusted origin = true ↔
      ∃ text, normalizeOriginWith parse origin = .ok text ∧ text ∈ trusted) ∧
    (∀ e, normalizeOriginWith parse origin = .error e →
      corsOriginTrusted parse trusted origin = false) := by
  constructor
  · unfold corsOriginTrusted
    cases h : normalizeOriginWith parse origin with
    | error e => simp
    | ok text =>
        simp [decide_eq_true_eq]
  · intro e he
    unfold corsOriginTrusted
    rw [he]

structure CorsRequest where
  method : Str
  path : Str
  origin : Str
  fetchSite : Str
  requestHostname : Str

def corsPermissionDenied : Str := lit "http: cross-origin request forbidden"

def corsCheckWith (parse : Str → Except Str OriginParts)
    (matchPat : Str → Str → Bool) (trusted bypass : List Str)
    (r : CorsRequest) : Except Str Unit :=
  if upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
      upperStr r.method = lit "OPTIONS" then
    .ok ()
  else if corsPathBypassed matchPat bypass r.path = true then
    .ok ()
  else if lowerStr r.fetchSite ≠ [] then
    if lowerStr r.fetchSite = lit "same-origin" ∨
        lowerStr r.fetchSite = lit "none" then
      .ok ()
    else if r.origin ≠ [] ∧ corsOriginTrusted parse trusted r.origin = true then
      .ok ()
    else .error corsPermissionDenied
  else if r.origin ≠ [] then
    if corsOriginTrusted parse trusted r.origin = true then
      .ok ()
    else
      match parse r.origin with
      | .error _ => .error corsPermissionDenied
      | .ok u =>
          if lowerStr u.host = r.requestHostname then .ok ()
          else .error corsPermissionDenied
  else .ok ()

theorem nethttp_corsCheck_safe_and_bypass (parse : Str → Except Str OriginParts)
    (matchPat : Str → Str → Bool) (trusted bypass : List Str) (r : CorsRequest) :
    ((upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
        upperStr r.method = lit "OPTIONS") →
      corsCheckWith parse matchPat trusted bypass r = .ok ()) ∧
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
        upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = true →
      corsCheckWith parse matchPat trusted bypass r = .ok ()) := by
  constructor
  · intro hs
    unfold corsCheckWith
    rw [ite_eq_left hs]
  · intro hns hby
    unfold corsCheckWith
    rw [ite_eq_right hns, ite_eq_left hby]

theorem nethttp_corsCheck_fetchSite_laws (parse : Str → Except Str OriginParts)
    (matchPat : Str → Str → Bool) (trusted bypass : List Str) (r : CorsRequest) :
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
          upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = false →
      lowerStr r.fetchSite ≠ [] →
      (lowerStr r.fetchSite = lit "same-origin" ∨
          lowerStr r.fetchSite = lit "none") →
      corsCheckWith parse matchPat trusted bypass r = .ok ()) ∧
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
          upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = false →
      lowerStr r.fetchSite ≠ [] →
      ¬ (lowerStr r.fetchSite = lit "same-origin" ∨
          lowerStr r.fetchSite = lit "none") →
      r.origin ≠ [] →
      corsOriginTrusted parse trusted r.origin = true →
      corsCheckWith parse matchPat trusted bypass r = .ok ()) ∧
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
          upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = false →
      lowerStr r.fetchSite ≠ [] →
      ¬ (lowerStr r.fetchSite = lit "same-origin" ∨
          lowerStr r.fetchSite = lit "none") →
      ¬ (r.origin ≠ [] ∧ corsOriginTrusted parse trusted r.origin = true) →
      corsCheckWith parse matchPat trusted bypass r = .error corsPermissionDenied) := by
  have hbypf : ∀ (h : corsPathBypassed matchPat bypass r.path = false),
      ¬ corsPathBypassed matchPat bypass r.path = true := by
    intro h ht
    rw [h] at ht
    simp at ht
  constructor
  · intro hns hby hfs hsite
    unfold corsCheckWith
    rw [ite_eq_right hns, ite_eq_right (hbypf hby), ite_eq_left hfs,
      ite_eq_left hsite]
  · constructor
    · intro hns hby hfs hnotsite horigin htrust
      unfold corsCheckWith
      rw [ite_eq_right hns, ite_eq_right (hbypf hby), ite_eq_left hfs,
        ite_eq_right hnotsite]
      have hcross : r.origin ≠ [] ∧ corsOriginTrusted parse trusted r.origin = true :=
        ⟨horigin, htrust⟩
      rw [ite_eq_left hcross]
    · intro hns hby hfs hnotsite hnotcross
      unfold corsCheckWith
      rw [ite_eq_right hns, ite_eq_right (hbypf hby), ite_eq_left hfs,
        ite_eq_right hnotsite, ite_eq_right hnotcross]

theorem nethttp_corsCheck_origin_laws (parse : Str → Except Str OriginParts)
    (matchPat : Str → Str → Bool) (trusted bypass : List Str) (r : CorsRequest)
    (u : OriginParts) :
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
          upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = false →
      lowerStr r.fetchSite = [] →
      r.origin = [] →
      corsCheckWith parse matchPat trusted bypass r = .ok ()) ∧
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
          upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = false →
      lowerStr r.fetchSite = [] →
      r.origin ≠ [] →
      corsOriginTrusted parse trusted r.origin = true →
      corsCheckWith parse matchPat trusted bypass r = .ok ()) ∧
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
          upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = false →
      lowerStr r.fetchSite = [] →
      r.origin ≠ [] →
      corsOriginTrusted parse trusted r.origin = false →
      parse r.origin = .ok u →
      lowerStr u.host = r.requestHostname →
      corsCheckWith parse matchPat trusted bypass r = .ok ()) ∧
    (¬ (upperStr r.method = lit "GET" ∨ upperStr r.method = lit "HEAD" ∨
          upperStr r.method = lit "OPTIONS") →
      corsPathBypassed matchPat bypass r.path = false →
      lowerStr r.fetchSite = [] →
      r.origin ≠ [] →
      corsOriginTrusted parse trusted r.origin = false →
      (∀ u', parse r.origin = .ok u' → lowerStr u'.host ≠ r.requestHostname) →
      corsCheckWith parse matchPat trusted bypass r = .error corsPermissionDenied) := by
  constructor
  · intro hns hby hfs horigin
    unfold corsCheckWith
    rw [ite_eq_right hns, ite_eq_right (by rw [hby]; simp)]
    have hnfs : ¬ lowerStr r.fetchSite ≠ [] := by simp [hfs]
    rw [ite_eq_right hnfs]
    have hnorg : ¬ r.origin ≠ [] := by simp [horigin]
    rw [ite_eq_right hnorg]
  · constructor
    · intro hns hby hfs horigin htrust
      unfold corsCheckWith
      rw [ite_eq_right hns, ite_eq_right (by rw [hby]; simp)]
      have hnfs : ¬ lowerStr r.fetchSite ≠ [] := by simp [hfs]
      rw [ite_eq_right hnfs, ite_eq_left horigin, ite_eq_left htrust]
    · constructor
      · intro hns hby hfs horigin htrust hparse hhost
        unfold corsCheckWith
        rw [ite_eq_right hns, ite_eq_right (by rw [hby]; simp)]
        have hnfs : ¬ lowerStr r.fetchSite ≠ [] := by simp [hfs]
        rw [ite_eq_right hnfs, ite_eq_left horigin]
        have hnfalse : ¬ corsOriginTrusted parse trusted r.origin = true := by
          rw [htrust]; simp
        rw [ite_eq_right hnfalse, hparse]
        dsimp only
        rw [ite_eq_left hhost]
      · intro hns hby hfs horigin htrust hhost
        unfold corsCheckWith
        rw [ite_eq_right hns, ite_eq_right (by rw [hby]; simp)]
        have hnfs : ¬ lowerStr r.fetchSite ≠ [] := by simp [hfs]
        rw [ite_eq_right hnfs, ite_eq_left horigin]
        have hnfalse : ¬ corsOriginTrusted parse trusted r.origin = true := by
          rw [htrust]; simp
        rw [ite_eq_right hnfalse]
        cases hparse : parse r.origin with
        | error e => dsimp only
        | ok u' =>
            have hne : ¬ lowerStr u'.host = r.requestHostname := hhost u' hparse
            dsimp only
            rw [ite_eq_right hne]



-- ===========================================================================
-- Request-target formatting and Basic authorization helpers
-- ===========================================================================

structure UrlTarget where
  urlString : Str
  requestUri : Str

def stripFragment (s : Str) : Str :=
  match findChar 35 s with
  | none => s
  | some i => s.take i

def requestTargetWith (u : UrlTarget) (absoluteForm : Bool) : Str :=
  if absoluteForm then stripFragment u.urlString
  else if u.requestUri = [] then lit "/" else u.requestUri

theorem nethttp_requestTarget_laws (u : UrlTarget) :
    requestTargetWith u true = stripFragment u.urlString ∧
    requestTargetWith u false =
      (if u.requestUri = [] then lit "/" else u.requestUri) ∧
    (findChar 35 u.urlString = none → stripFragment u.urlString = u.urlString) ∧
    (∀ i, findChar 35 u.urlString = some i →
      stripFragment u.urlString = u.urlString.take i) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · intro h
    unfold stripFragment
    rw [h]
  · intro i hi
    unfold stripFragment
    rw [hi]

def basicAuthWith (decode : Str → Except Str Str) (header : Str) : Str × Str × Bool :=
  if strPrefix (lit "Basic ") header = true then
    match decode (header.drop 6) with
    | .error _ => ([], [], false)
    | .ok text =>
        match findChar 58 text with
        | none => ([], [], false)
        | some i => (text.take i, text.drop (i + 1), true)
  else ([], [], false)

theorem nethttp_requestBasicAuth_laws (decode : Str → Except Str Str) (header : Str) :
    (strPrefix (lit "Basic ") header = false →
      basicAuthWith decode header = ([], [], false)) ∧
    (∀ e, strPrefix (lit "Basic ") header = true →
      decode (header.drop 6) = .error e →
      basicAuthWith decode header = ([], [], false)) ∧
    (∀ text, strPrefix (lit "Basic ") header = true →
      decode (header.drop 6) = .ok text →
      findChar 58 text = none →
      basicAuthWith decode header = ([], [], false)) ∧
    (∀ text i, strPrefix (lit "Basic ") header = true →
      decode (header.drop 6) = .ok text →
      findChar 58 text = some i →
      basicAuthWith decode header = (text.take i, text.drop (i + 1), true) ∧
      text.take i ++ [58] ++ text.drop (i + 1) = text) := by
  constructor
  · intro hpre
    have hnp : ¬ strPrefix (lit "Basic ") header = true := by
      rw [hpre]; simp
    unfold basicAuthWith
    rw [ite_eq_right hnp]
  · constructor
    · intro e hpre hdec
      unfold basicAuthWith
      rw [ite_eq_left hpre, hdec]
    · constructor
      · intro text hpre hdec hnone
        unfold basicAuthWith
        rw [ite_eq_left hpre, hdec]
        dsimp only
        rw [hnone]
      · intro text i hpre hdec hsome
        unfold basicAuthWith
        rw [ite_eq_left hpre, hdec]
        dsimp only
        rw [hsome]
        constructor
        · rfl
        · exact moreE_findChar_some_recompose 58 text i hsome

def setBasicAuthWith (encode : Str → Str) (username password : Str) : Str :=
  lit "Basic " ++ encode (username ++ [58] ++ password)

theorem nethttp_requestSetBasicAuth_laws (encode : Str → Str) (username password : Str) :
    strPrefix (lit "Basic ") (setBasicAuthWith encode username password) = true ∧
    setBasicAuthWith encode username password =
      lit "Basic " ++ encode (username ++ [58] ++ password) := by
  constructor
  · unfold setBasicAuthWith
    rw [moreE_strPrefix_iff]
    exact ⟨encode (username ++ [58] ++ password), rfl⟩
  · rfl

structure ProxyUser where
  username : Str
  password : Option Str

def proxyAuthorizationWith (encode : Str → Str) : Option ProxyUser → Str
  | none => []
  | some u =>
      lit "Basic " ++ encode (u.username ++ [58] ++
        (match u.password with
         | some p => p
         | none => []))

theorem nethttp_proxyAuthorization_laws (encode : Str → Str) :
    proxyAuthorizationWith encode none = [] ∧
    (∀ u p, proxyAuthorizationWith encode
        (some {username := u, password := some p}) =
      lit "Basic " ++ encode (u ++ [58] ++ p)) ∧
    (∀ u, proxyAuthorizationWith encode
        (some {username := u, password := none}) =
      lit "Basic " ++ encode (u ++ [58])) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro u p
    rfl
  · intro u
    simp [proxyAuthorizationWith]

-- ===========================================================================
-- Filesystem name cleaning
-- ===========================================================================

def hasNul : Str → Bool
  | [] => false
  | c :: cs => (c == 0) || hasNul cs

def stripLeadingSlash : Str → Str
  | [] => []
  | c :: cs => if c = 47 then stripLeadingSlash cs else c :: cs

def invalidFileName : Str := lit "http: invalid file name"

def cleanFsRel (cleanStyle : Str → Str) (name : Str) : Str :=
  if stripLeadingSlash (cleanStyle (lit "/" ++ name)) = [] then lit "."
  else stripLeadingSlash (cleanStyle (lit "/" ++ name))

def cleanFsNameWith (cleanStyle : Str → Str) (name : Str) : Except Str Str :=
  if hasNul name = true then .error invalidFileName
  else .ok (cleanFsRel cleanStyle name)

theorem nethttp_cleanFsName_laws (cleanStyle : Str → Str) (name : Str) :
    (cleanFsNameWith cleanStyle name = .error invalidFileName ↔ 0 ∈ name) ∧
    (cleanFsNameWith cleanStyle name = .ok (cleanFsRel cleanStyle name) ↔ 0 ∉ name) ∧
    (∀ r, cleanFsNameWith cleanStyle name = .ok r →
      r ≠ [] ∧ strPrefix (lit "/") r = false) := by
  have hslash : lit "/" = [47] := rfl
  have hdot : lit "." = [46] := rfl
  have hnul : ∀ s, hasNul s = true ↔ 0 ∈ s := by
    intro s
    induction s with
    | nil => simp [hasNul]
    | cons c cs ih =>
        rw [hasNul, Bool.or_eq_true, beq_iff_eq, List.mem_cons, ih]
        constructor
        · intro h
          rcases h with hc | hcs
          · exact Or.inl hc.symm
          · exact Or.inr hcs
        · intro h
          rcases h with hc | hcs
          · exact Or.inl hc.symm
          · exact Or.inr hcs
  have hstrip : ∀ (s : Str), strPrefix (lit "/") (stripLeadingSlash s) = false := by
    intro s
    induction s with
    | nil =>
        rw [stripLeadingSlash, hslash]
        rfl
    | cons c cs ih =>
        by_cases hc : c = 47
        · rw [stripLeadingSlash, ite_eq_left hc]
          exact ih
        · have hneq : (47 == c) = false := by
            cases hv : (47 == c) with
            | false => rfl
            | true =>
                exfalso
                exact hc (beq_iff_eq.mp hv).symm
          rw [stripLeadingSlash, ite_eq_right hc, hslash]
          rw [strPrefix, hneq]
          rfl
  have hrel : ∀ s, cleanFsRel cleanStyle s ≠ [] := by
    intro s
    unfold cleanFsRel
    by_cases h : stripLeadingSlash (cleanStyle (lit "/" ++ s)) = []
    · rw [ite_eq_left h, hdot]
      simp
    · rw [ite_eq_right h]
      exact h
  have hrelprefix : ∀ s, strPrefix (lit "/") (cleanFsRel cleanStyle s) = false := by
    intro s
    unfold cleanFsRel
    by_cases h : stripLeadingSlash (cleanStyle (lit "/" ++ s)) = []
    · rw [ite_eq_left h, hdot, hslash]
      rfl
    · rw [ite_eq_right h]
      exact hstrip _
  constructor
  · constructor
    · intro he
      unfold cleanFsNameWith at he
      by_cases h : hasNul name = true
      · exact (hnul name).mp h
      · rw [ite_eq_right h] at he
        simp at he
    · intro hm
      unfold cleanFsNameWith
      have h : hasNul name = true := (hnul name).mpr hm
      rw [ite_eq_left h]
  · constructor
    · constructor
      · intro ho
        unfold cleanFsNameWith at ho
        by_cases h : hasNul name = true
        · rw [ite_eq_left h] at ho
          simp at ho
        · exact fun hm => h ((hnul name).mpr hm)
      · intro hnm
        unfold cleanFsNameWith
        have h : ¬ hasNul name = true := by
          intro ht
          exact hnm ((hnul name).mp ht)
        rw [ite_eq_right h]
    · intro r hok
      unfold cleanFsNameWith at hok
      by_cases h : hasNul name = true
      · rw [ite_eq_left h] at hok
        simp at hok
      · rw [ite_eq_right h] at hok
        injection hok with hr
        cases hr
        exact ⟨hrel name, hrelprefix name⟩

-- ===========================================================================
-- Protocol configuration and TLS dialer detection
-- ===========================================================================

structure Protocols where
  http1 : Bool
  http2 : Bool
  unencryptedHttp2 : Bool

def newProtocols : Protocols :=
  { http1 := false, http2 := false, unencryptedHttp2 := false }

def setProtocolHttp1 (p : Protocols) (b : Bool) : Protocols :=
  { p with http1 := b }

def setProtocolHttp2 (p : Protocols) (b : Bool) : Protocols :=
  { p with http2 := b }

def setProtocolH2c (p : Protocols) (b : Bool) : Protocols :=
  { p with unencryptedHttp2 := b }

def protocolsString (p : Protocols) : Str :=
  let s1 := if p.http1 = true then lit "HTTP/1.1" else []
  let s2 := if p.http2 = true then
      (if s1 = [] then [] else lit ", ") ++ lit "HTTP/2" else []
  let s3 := if p.unencryptedHttp2 = true then
      (if s1 ++ s2 = [] then [] else lit ", ") ++ lit "unencrypted HTTP/2" else []
  s1 ++ s2 ++ s3

theorem nethttp_protocolsString_laws :
    protocolsString newProtocols = [] ∧
    protocolsString { http1 := true, http2 := false, unencryptedHttp2 := false } =
      lit "HTTP/1.1" ∧
    protocolsString { http1 := false, http2 := true, unencryptedHttp2 := false } =
      lit "HTTP/2" ∧
    protocolsString { http1 := false, http2 := false, unencryptedHttp2 := true } =
      lit "unencrypted HTTP/2" ∧
    protocolsString { http1 := true, http2 := true, unencryptedHttp2 := false } =
      lit "HTTP/1.1, HTTP/2" ∧
    protocolsString { http1 := true, http2 := false, unencryptedHttp2 := true } =
      lit "HTTP/1.1, unencrypted HTTP/2" ∧
    protocolsString { http1 := false, http2 := true, unencryptedHttp2 := true } =
      lit "HTTP/2, unencrypted HTTP/2" ∧
    protocolsString { http1 := true, http2 := true, unencryptedHttp2 := true } =
      lit "HTTP/1.1, HTTP/2, unencrypted HTTP/2" ∧
    (∀ p, protocolsString p = [] ↔
      p.http1 = false ∧ p.http2 = false ∧ p.unencryptedHttp2 = false) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_⟩
  intro p
  cases p with
  | mk h1 h2 h3 =>
      cases h1 <;> cases h2 <;> cases h3 <;> decide

theorem nethttp_protocolsSetters_laws :
    newProtocols.http1 = false ∧ newProtocols.http2 = false ∧
    newProtocols.unencryptedHttp2 = false ∧
    (∀ p b,
      (setProtocolHttp1 p b).http1 = b ∧
      (setProtocolHttp1 p b).http2 = p.http2 ∧
      (setProtocolHttp1 p b).unencryptedHttp2 = p.unencryptedHttp2) ∧
    (∀ p b,
      (setProtocolHttp2 p b).http1 = p.http1 ∧
      (setProtocolHttp2 p b).http2 = b ∧
      (setProtocolHttp2 p b).unencryptedHttp2 = p.unencryptedHttp2) ∧
    (∀ p b,
      (setProtocolH2c p b).http1 = p.http1 ∧
      (setProtocolH2c p b).http2 = p.http2 ∧
      (setProtocolH2c p b).unencryptedHttp2 = b) := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, ?_⟩ <;> intro p b <;> exact ⟨rfl, rfl, rfl⟩

structure TransportDialer where
  dialTlsContext : Option Nat
  dialTls : Option Nat

def transportHasTlsDialer (t : TransportDialer) : Bool :=
  (match t.dialTlsContext with
   | some _ => true
   | none => false) ||
  (match t.dialTls with
   | some _ => true
   | none => false)

theorem nethttp_transportHasTlsDialer_laws (t : TransportDialer) :
    (transportHasTlsDialer t = true ↔
      (∃ x, t.dialTlsContext = some x) ∨ (∃ y, t.dialTls = some y)) ∧
    (t.dialTlsContext = none → t.dialTls = none →
      transportHasTlsDialer t = false) := by
  constructor
  · unfold transportHasTlsDialer
    rw [Bool.or_eq_true]
    constructor
    · intro h
      rcases h with h | h
      · left
        cases hc : t.dialTlsContext with
        | none => simp [hc] at h
        | some x => exact ⟨x, rfl⟩
      · right
        cases hd : t.dialTls with
        | none => simp [hd] at h
        | some y => exact ⟨y, rfl⟩
    · intro h
      rcases h with ⟨x, hx⟩ | ⟨y, hy⟩
      · left
        rw [hx]
      · right
        rw [hy]
  · intro h1 h2
    unfold transportHasTlsDialer
    rw [h1, h2]
    dsimp only
    rfl

end XDesign.Stdlib.NetHTTPMoreE
