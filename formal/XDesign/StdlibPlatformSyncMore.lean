/-
  XDesign.Stdlib.PlatformSyncMore
  ------------------------------
  Additional machine-checked models for low-coverage platform modules:

  * stdlib/platform/net/netdns.x
  * stdlib/platform/os/logging.x
  * stdlib/platform/sync/context.x
  * stdlib/platform/sync/atomic_ext.x
  * stdlib/platform/sync/sync_ext.x
  * stdlib/platform/sync/sync3x.x
  * stdlib/platform/sync/threadx.x
  * stdlib/platform/sync/sync.x
  * stdlib/platform/os/flagmore.x
  * stdlib/platform/os/command_line.x
  * stdlib/platform/os/syscall.x
  * stdlib/platform/os/winffi.x

  Conventions
  * Text/bytes are `List Nat` of character/byte codes.
  * `Res α` models `Result<T, Error>` with the numeric `errors.kind_code`
    (0 not_found, 3 invalid_input, 4 invalid_data, 5 out_of_range,
    7 interrupted, 11 other) and a modelled message text.
  * Runtime, OS, DNS transport, FFI, mutex and callback effects are abstract
    boundaries: only the deterministic pure branching, record shaping and
    documented state transitions around them are proved.
  * All proofs use Lean core (`import Init` only), with no incomplete proofs,
    user-declared assumptions or host-side evaluation; finite tables/examples
    use kernel `decide`.
-/
import Init

namespace XDesign.Stdlib.PlatformSyncMore

abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

inductive Res (α : Type) where
  | ok (value : α) : Res α
  | err (kind : Nat) (msg : Str) : Res α
deriving DecidableEq, Repr

def ekNotFound : Nat := 0
def ekInvalidInput : Nat := 3
def ekInvalidData : Nat := 4
def ekOutOfRange : Nat := 5
def ekInterrupted : Nat := 7
def ekOther : Nat := 11

def natDigitChar (d : Nat) : Nat := 48 + d

def natDigitsAux : Nat → Nat → Str
  | 0, n => [natDigitChar (n % 10)]
  | fuel + 1, n =>
      if n < 10 then [natDigitChar n]
      else natDigitsAux fuel (n / 10) ++ [natDigitChar (n % 10)]

def natToStr (n : Nat) : Str := natDigitsAux (n + 1) n

def intToStrM (n : Int) : Str :=
  if n < 0 then 45 :: natToStr (-n).toNat else natToStr n.toNat

-- ===========================================================================
-- 1. stdlib/platform/net/netdns.x
-- ===========================================================================

structure NetfinalResolverM where
  preferGo : Bool
  strictErrors : Bool
  dial : Option Nat
deriving DecidableEq, Repr

def netdnsResolverNew : NetfinalResolverM :=
  { preferGo := false, strictErrors := false, dial := none }

def netdnsDefaultResolver : NetfinalResolverM := netdnsResolverNew

def netdnsResolverPreferGo (r : NetfinalResolverM) : Bool := r.preferGo
def netdnsResolverStrictErrors (r : NetfinalResolverM) : Bool := r.strictErrors
def netdnsResolverDial (r : NetfinalResolverM) : Option Nat := r.dial

def netdnsResolverSetPreferGo (r : NetfinalResolverM) (v : Bool) : NetfinalResolverM :=
  { r with preferGo := v }

def netdnsResolverSetStrictErrors (r : NetfinalResolverM) (v : Bool) : NetfinalResolverM :=
  { r with strictErrors := v }

def netdnsResolverSetDial (r : NetfinalResolverM) (d : Option Nat) : NetfinalResolverM :=
  { r with dial := d }

theorem netdns_resolver_defaults :
    netdnsResolverNew.preferGo = false ∧
    netdnsResolverNew.strictErrors = false ∧
    netdnsResolverNew.dial = none ∧
    netdnsDefaultResolver = netdnsResolverNew ∧
    netdnsResolverPreferGo netdnsResolverNew = false ∧
    netdnsResolverStrictErrors netdnsResolverNew = false ∧
    netdnsResolverDial netdnsResolverNew = none := by
  simp [netdnsResolverNew, netdnsDefaultResolver, netdnsResolverPreferGo,
    netdnsResolverStrictErrors, netdnsResolverDial]

theorem netdns_resolver_set_prefer_go_fields (r : NetfinalResolverM) (v : Bool) :
    netdnsResolverPreferGo (netdnsResolverSetPreferGo r v) = v ∧
    (netdnsResolverSetPreferGo r v).strictErrors = r.strictErrors ∧
    (netdnsResolverSetPreferGo r v).dial = r.dial := by
  simp [netdnsResolverPreferGo, netdnsResolverSetPreferGo]

theorem netdns_resolver_set_strict_errors_fields (r : NetfinalResolverM) (v : Bool) :
    netdnsResolverStrictErrors (netdnsResolverSetStrictErrors r v) = v ∧
    (netdnsResolverSetStrictErrors r v).preferGo = r.preferGo ∧
    (netdnsResolverSetStrictErrors r v).dial = r.dial := by
  simp [netdnsResolverStrictErrors, netdnsResolverSetStrictErrors]

theorem netdns_resolver_set_dial_fields (r : NetfinalResolverM) (d : Option Nat) :
    netdnsResolverDial (netdnsResolverSetDial r d) = d ∧
    (netdnsResolverSetDial r d).preferGo = r.preferGo ∧
    (netdnsResolverSetDial r d).strictErrors = r.strictErrors := by
  simp [netdnsResolverDial, netdnsResolverSetDial]

-- Decimal u16 parser (`netdns_parse_u16`, lines 70-88).
def netdnsParseU16Digits (value : Nat) : Str → Res Nat
  | [] => Res.ok value
  | c :: rest =>
      if c < 48 ∨ c > 57 then Res.err ekInvalidData []
      else if value * 10 + (c - 48) > 65535 then Res.err ekInvalidData []
      else netdnsParseU16Digits (value * 10 + (c - 48)) rest

def netdnsParseU16 (text : Str) : Res Nat :=
  if text = [] then Res.err ekInvalidData []
  else netdnsParseU16Digits 0 text

theorem netdns_parse_u16_bounds (text : Str) (n : Nat)
    (h : netdnsParseU16 text = Res.ok n) : n ≤ 65535 := by
  have hdigits : ∀ (rest : Str) (value : Nat) (m : Nat), value ≤ 65535 →
      netdnsParseU16Digits value rest = Res.ok m → m ≤ 65535 := by
    intro rest
    induction rest with
    | nil =>
        intro value m hv hm
        change Res.ok value = Res.ok m at hm
        injection hm with hval
        omega
    | cons c rest ih =>
        intro value m hv hm
        unfold netdnsParseU16Digits at hm
        by_cases hbad : c < 48 ∨ c > 57
        · rw [ite_eq_left hbad] at hm
          cases hm
        · rw [ite_eq_right hbad] at hm
          by_cases hov : value * 10 + (c - 48) > 65535
          · rw [ite_eq_left hov] at hm
            cases hm
          · rw [ite_eq_right hov] at hm
            exact ih (value * 10 + (c - 48)) m (by omega) hm
  unfold netdnsParseU16 at h
  by_cases he : text = []
  · rw [ite_eq_left he] at h
    cases h
  · rw [ite_eq_right he] at h
    exact hdigits text 0 n (by omega) h

theorem netdns_parse_u16_rejects_non_digit (c : Nat) (rest : Str)
    (h : c < 48 ∨ c > 57) :
    netdnsParseU16 (c :: rest) = Res.err ekInvalidData [] := by
  unfold netdnsParseU16
  have hne : c :: rest ≠ [] := by simp
  rw [ite_eq_right hne]
  unfold netdnsParseU16Digits
  rw [ite_eq_left h]

theorem netdns_parse_u16_examples :
    netdnsParseU16 [] = Res.err ekInvalidData [] ∧
    netdnsParseU16 (lit "0") = Res.ok 0 ∧
    netdnsParseU16 (lit "65535") = Res.ok 65535 ∧
    netdnsParseU16 (lit "0080") = Res.ok 80 ∧
    netdnsParseU16 (lit "65536") = Res.err ekInvalidData [] ∧
    netdnsParseU16 (lit "12a") = Res.err ekInvalidData [] := by
  decide

-- Reverse DNS names (`netdns_reverse_name`, lines 225-264).
def netdnsHexDigit (d : Nat) : Nat := if d < 10 then 48 + d else 87 + d

def netdnsReverseV4 (o0 o1 o2 o3 : Nat) : Str :=
  natToStr o3 ++ [46] ++ natToStr o2 ++ [46] ++
    natToStr o1 ++ [46] ++ natToStr o0 ++ lit ".in-addr.arpa"

def netdnsReverseV6Bytes : List Nat → Str
  | [] => []
  | b :: bs =>
      [netdnsHexDigit (b % 16), 46, netdnsHexDigit ((b / 16) % 16), 46] ++
        netdnsReverseV6Bytes bs

def netdnsReverseV6 (bytes : List Nat) : Str :=
  netdnsReverseV6Bytes bytes.reverse ++ lit "ip6.arpa"

theorem netdns_reverse_v4_example :
    netdnsReverseV4 192 168 0 1 = lit "1.0.168.192.in-addr.arpa" := by
  decide

theorem netdns_reverse_v6_laws (bs : List Nat) :
    (netdnsReverseV6 bs).length = 4 * bs.length + 8 ∧
    (netdnsReverseV6 [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]).take 4 =
      [49, 46, 48, 46] := by
  have hlen : ∀ (xs : List Nat), (netdnsReverseV6Bytes xs).length = 4 * xs.length := by
    intro xs
    induction xs with
    | nil => rfl
    | cons b xs ih =>
        simp [netdnsReverseV6Bytes, ih]
        omega
  constructor
  · unfold netdnsReverseV6
    rw [List.length_append, hlen, List.length_reverse]
    have hlit : (lit "ip6.arpa").length = 8 := by decide
    rw [hlit]
  · decide

-- Sorted MX insertion (`netdns_lookup_mx`, lines 146-182).
def netdnsInsertMx (xs : List (Nat × Str)) (pref : Nat) (host : Str) :
    List (Nat × Str) :=
  match xs with
  | [] => [(pref, host)]
  | (pref', host') :: rest =>
      if pref < pref' then (pref, host) :: (pref', host') :: rest
      else (pref', host') :: netdnsInsertMx rest pref host

theorem netdns_insert_mx_empty (pref : Nat) (host : Str) :
    netdnsInsertMx [] pref host = [(pref, host)] := rfl

theorem netdns_insert_mx_length_mem (xs : List (Nat × Str)) (pref : Nat)
    (host : Str) :
    (netdnsInsertMx xs pref host).length = xs.length + 1 ∧
    (pref, host) ∈ netdnsInsertMx xs pref host ∧
    (∀ e ∈ xs, e ∈ netdnsInsertMx xs pref host) := by
  induction xs with
  | nil =>
      simp [netdnsInsertMx]
  | cons pair rest ih =>
      obtain ⟨pref', host'⟩ := pair
      unfold netdnsInsertMx
      by_cases hlt : pref < pref'
      · rw [ite_eq_left hlt]
        refine ⟨?_, ?_, ?_⟩
        · simp
        · simp
        · intro e he
          simp only [List.mem_cons] at he ⊢
          rcases he with heq | hrest
          · exact Or.inr (Or.inl heq)
          · exact Or.inr (Or.inr hrest)
      · rw [ite_eq_right hlt]
        obtain ⟨ihlen, ihnew, ihall⟩ := ih
        refine ⟨?_, ?_, ?_⟩
        · simp [ihlen]
        · simp [ihnew]
        · intro e he
          simp only [List.mem_cons] at he ⊢
          rcases he with heq | hrest
          · exact Or.inl heq
          · exact Or.inr (ihall e hrest)

-- SRV query construction (`netdns_lookup_srv`, lines 184-189).
def netdnsSrvQuery (service proto name : Str) : Str :=
  if service.length > 0 ∨ proto.length > 0 then
    [95] ++ service ++ [46, 95] ++ proto ++ [46] ++ name
  else name

theorem netdns_srv_query_examples :
    netdnsSrvQuery [] [] (lit "example.com") = lit "example.com" ∧
    netdnsSrvQuery (lit "http") (lit "tcp") (lit "example.com") =
      lit "_http._tcp.example.com" ∧
    netdnsSrvQuery (lit "s") [] (lit "d") = lit "_s._.d" ∧
    netdnsSrvQuery [] (lit "p") (lit "d") = lit "_._p.d" := by
  decide

-- CNAME resolution fallback order (`netdns_lookup_cname`, lines 94-129).
def netdnsCnameNotFound (name : Str) : Res Str :=
  Res.err ekNotFound (lit "lookup " ++ name ++ lit ": no such host")

def netdnsCnameOutcome (name : Str) (primary a aaaa : Res (List Str)) : Res Str :=
  match primary with
  | Res.ok records =>
      match records with
      | x :: _ => Res.ok x
      | [] =>
          match a with
          | Res.ok (_ :: _) => Res.ok name
          | _ =>
              match aaaa with
              | Res.ok (_ :: _) => Res.ok name
              | _ => netdnsCnameNotFound name
  | Res.err k m =>
      match a with
      | Res.ok (_ :: _) => Res.ok name
      | _ =>
          match aaaa with
          | Res.ok (_ :: _) => Res.ok name
          | _ => Res.err k m

theorem netdns_cname_primary_hit (name x : Str) (xs : List Str)
    (a aaaa : Res (List Str)) :
    netdnsCnameOutcome name (Res.ok (x :: xs)) a aaaa = Res.ok x := rfl

theorem netdns_cname_a_fallback (name y : Str) (ys : List Str)
    (aaaa : Res (List Str)) :
    netdnsCnameOutcome name (Res.ok []) (Res.ok (y :: ys)) aaaa = Res.ok name := rfl

theorem netdns_cname_aaaa_fallback (name z : Str) (zs : List Str) :
    netdnsCnameOutcome name (Res.ok []) (Res.err ekOther [])
        (Res.ok (z :: zs)) = Res.ok name := rfl

theorem netdns_cname_primary_error_precedence (name : Str) (k : Nat) (m : Str) :
    netdnsCnameOutcome name (Res.err k m) (Res.err ekOther [])
        (Res.err ekInvalidData []) = Res.err k m := rfl

theorem netdns_cname_not_found (name : Str) :
    netdnsCnameOutcome name (Res.ok []) (Res.ok []) (Res.ok []) =
      netdnsCnameNotFound name := rfl

-- Host lookup combination and error-selection quirks
-- (`netdns_resolver_lookup_host`, lines 299-343).
def netdnsAppendRecords : Res (List Str) → List Str
  | Res.ok xs => xs
  | Res.err _ _ => []

def netdnsHostDefaultError (host : Str) : Res (List Str) :=
  Res.err ekNotFound (lit "lookup " ++ host ++ lit ": no such host")

def netdnsHostLastError (host : Str) (a aaaa : Res (List Str)) : Res (List Str) :=
  match a with
  | Res.err ka ma =>
      match aaaa with
      | Res.err kb mb => Res.err kb mb
      | Res.ok _ => Res.err ka ma
  | Res.ok _ => netdnsHostDefaultError host

def netdnsCombineHost (host : Str) (a aaaa : Res (List Str)) : Res (List Str) :=
  let records := netdnsAppendRecords a ++ netdnsAppendRecords aaaa
  if records = [] then netdnsHostLastError host a aaaa else Res.ok records

theorem netdns_host_combines_a (host x : Str) (xs : List Str) (k : Nat) (m : Str) :
    netdnsCombineHost host (Res.ok (x :: xs)) (Res.err k m) =
      Res.ok (x :: xs) := by
  unfold netdnsCombineHost
  dsimp only
  have hne : netdnsAppendRecords (Res.ok (x :: xs)) ++
      netdnsAppendRecords (Res.err k m) ≠ [] := by
    simp [netdnsAppendRecords]
  rw [ite_eq_right hne]
  simp [netdnsAppendRecords]

theorem netdns_host_combines_aaaa (host y : Str) (ys : List Str) (k : Nat)
    (m : Str) :
    netdnsCombineHost host (Res.err k m) (Res.ok (y :: ys)) =
      Res.ok (y :: ys) := by
  unfold netdnsCombineHost
  dsimp only
  have hne : netdnsAppendRecords (Res.err k m) ++
      netdnsAppendRecords (Res.ok (y :: ys)) ≠ [] := by
    simp [netdnsAppendRecords]
  rw [ite_eq_right hne]
  simp [netdnsAppendRecords]

theorem netdns_host_both_errors_uses_aaaa (host : Str) (ka kb : Nat)
    (ma mb : Str) :
    netdnsCombineHost host (Res.err ka ma) (Res.err kb mb) = Res.err kb mb := by
  unfold netdnsCombineHost
  dsimp only
  have he : netdnsAppendRecords (Res.err ka ma) ++
      netdnsAppendRecords (Res.err kb mb) = [] := by
    simp [netdnsAppendRecords]
  rw [ite_eq_left he]
  simp [netdnsHostLastError]

theorem netdns_host_error_selection (host : Str) (k : Nat) (m : Str) :
    netdnsCombineHost host (Res.err k m) (Res.ok []) = Res.err k m ∧
    netdnsCombineHost host (Res.ok []) (Res.err k m) =
      netdnsHostDefaultError host ∧
    netdnsCombineHost host (Res.ok []) (Res.ok []) =
      netdnsHostDefaultError host := by
  refine ⟨?_, ?_, ?_⟩
  · unfold netdnsCombineHost
    dsimp only
    have he : netdnsAppendRecords (Res.err k m) ++
        netdnsAppendRecords (Res.ok []) = [] := by
      simp [netdnsAppendRecords]
    rw [ite_eq_left he]
    simp [netdnsHostLastError]
  · unfold netdnsCombineHost
    dsimp only
    have he : netdnsAppendRecords (Res.ok []) ++
        netdnsAppendRecords (Res.err k m) = [] := by
      simp [netdnsAppendRecords]
    rw [ite_eq_left he]
    simp [netdnsHostLastError]
  · unfold netdnsCombineHost
    dsimp only
    have he : netdnsAppendRecords (Res.ok []) ++
        netdnsAppendRecords (Res.ok []) = [] := by
      simp [netdnsAppendRecords]
    rw [ite_eq_left he]
    simp [netdnsHostLastError]

-- Resolver literal IP lookup path (`netdns_resolver_lookup_ip`, lines 345-374).
def netdnsLookupIp (host : Str) (parseLiteral : Option Nat)
    (hosts : Res (List Nat)) : Res (List Nat) :=
  if host = [] then Res.err ekNotFound (lit "lookup : no such host")
  else
    match parseLiteral with
    | some clean => Res.ok [clean]
    | none =>
        match hosts with
        | Res.err k m => Res.err k m
        | Res.ok xs => Res.ok xs

theorem netdns_lookup_ip_cases (parseLiteral : Option Nat)
    (hosts : Res (List Nat)) :
    netdnsLookupIp [] parseLiteral hosts =
        Res.err ekNotFound (lit "lookup : no such host") ∧
    (∀ host clean, host ≠ [] →
      netdnsLookupIp host (some clean) hosts = Res.ok [clean]) := by
  constructor
  · simp [netdnsLookupIp]
  · intro host clean hne
    simp [netdnsLookupIp, hne]

-- ===========================================================================
-- 2. stdlib/platform/os/logging.x (lowercase + level name parsing)
-- ===========================================================================

def loggingLowerChar (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def loggingLowercase : Str → Str
  | [] => []
  | c :: cs => loggingLowerChar c :: loggingLowercase cs

theorem logging_lowercase_laws (text : Str) :
    (loggingLowercase text).length = text.length ∧
    loggingLowercase (loggingLowercase text) = loggingLowercase text := by
  constructor
  · induction text with
    | nil => rfl
    | cons c cs ih =>
        simp [loggingLowercase, ih]
  · induction text with
    | nil => rfl
    | cons c cs ih =>
        have hc : loggingLowerChar (loggingLowerChar c) = loggingLowerChar c := by
          by_cases h : 65 ≤ c ∧ c ≤ 90
          · have hInner : loggingLowerChar c = c + 32 := by
              unfold loggingLowerChar
              rw [ite_eq_left h]
            have hOut : loggingLowerChar (c + 32) = c + 32 := by
              unfold loggingLowerChar
              have hn : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
              rw [ite_eq_right hn]
            rw [hInner]
            exact hOut
          · have hInner : loggingLowerChar c = c := by
              unfold loggingLowerChar
              rw [ite_eq_right h]
            rw [hInner]
            exact hInner
        simp only [loggingLowercase]
        rw [hc, ih]

theorem logging_lowercase_examples :
    loggingLowercase (lit "AbC-9") = lit "abc-9" ∧
    loggingLowercase (lit "WARNING") = lit "warning" ∧
    loggingLowercase (lit "xyz[]") = lit "xyz[]" := by
  decide

inductive LogLevelM where
  | debug
  | info
  | warning
  | error
deriving DecidableEq, Repr

def loggingParseLevel (text : Str) : Res LogLevelM :=
  let lowered := loggingLowercase text
  if lowered = lit "debug" then Res.ok LogLevelM.debug
  else if lowered = lit "info" then Res.ok LogLevelM.info
  else if lowered = lit "warn" then Res.ok LogLevelM.warning
  else if lowered = lit "warning" then Res.ok LogLevelM.warning
  else if lowered = lit "error" then Res.ok LogLevelM.error
  else Res.err ekInvalidInput []

theorem logging_parse_level_examples :
    loggingParseLevel (lit "DEBUG") = Res.ok LogLevelM.debug ∧
    loggingParseLevel (lit "Info") = Res.ok LogLevelM.info ∧
    loggingParseLevel (lit "WARN") = Res.ok LogLevelM.warning ∧
    loggingParseLevel (lit "Warning") = Res.ok LogLevelM.warning ∧
    loggingParseLevel (lit "error") = Res.ok LogLevelM.error ∧
    loggingParseLevel (lit "trace") = Res.err ekInvalidInput [] := by
  decide

-- ===========================================================================
-- 3. stdlib/platform/sync/context.x (value constructors)
-- ===========================================================================

structure CtxValueM where
  kind : Str
  text : Str
  intValue : Int
  flag : Bool
deriving DecidableEq, Repr

def contextTextValueM (value : Str) : CtxValueM :=
  { kind := lit "text", text := value, intValue := 0, flag := false }

def contextIntegerValueM (value : Int) : CtxValueM :=
  { kind := lit "integer", text := intToStrM value, intValue := value,
    flag := false }

def contextFlagValueM (value : Bool) : CtxValueM :=
  { kind := lit "flag", text := if value then lit "true" else lit "false",
    intValue := 0, flag := value }

theorem context_text_value_fields (value : Str) :
    (contextTextValueM value).kind = lit "text" ∧
    (contextTextValueM value).text = value ∧
    (contextTextValueM value).intValue = 0 ∧
    (contextTextValueM value).flag = false := by
  simp [contextTextValueM]

theorem context_integer_value_fields (value : Int) :
    (contextIntegerValueM value).kind = lit "integer" ∧
    (contextIntegerValueM value).text = intToStrM value ∧
    (contextIntegerValueM value).intValue = value ∧
    (contextIntegerValueM value).flag = false := by
  simp [contextIntegerValueM]

theorem context_flag_value_fields (value : Bool) :
    (contextFlagValueM value).kind = lit "flag" ∧
    (contextFlagValueM value).intValue = 0 ∧
    (contextFlagValueM value).flag = value ∧
    (contextFlagValueM value).text =
      (if value then lit "true" else lit "false") := by
  cases value <;> simp [contextFlagValueM]

-- ===========================================================================
-- 4. stdlib/platform/sync/atomic_ext.x (constructors)
-- ===========================================================================

structure AtomicRefM where
  mutex : Nat
  value : Option Nat
deriving DecidableEq, Repr

structure AtomicValueM where
  mutex : Nat
  value : Option Nat
deriving DecidableEq, Repr

def atomicPointerM (mutexId : Nat) : AtomicRefM :=
  { mutex := mutexId, value := none }

def atomicPointerWithM (mutexId : Nat) (initial : Nat) : AtomicRefM :=
  { mutex := mutexId, value := some initial }

def atomicValueM (mutexId : Nat) : AtomicValueM :=
  { mutex := mutexId, value := none }

def atomicValueWithM (mutexId : Nat) (initial : Nat) : AtomicValueM :=
  { mutex := mutexId, value := some initial }

theorem atomic_ext_constructors (m x : Nat) :
    (atomicPointerM m).value = none ∧
    (atomicPointerWithM m x).value = some x ∧
    (atomicValueM m).value = none ∧
    (atomicValueWithM m x).value = some x ∧
    (atomicPointerM m).mutex = m ∧
    (atomicValueWithM m x).mutex = m := by
  simp [atomicPointerM, atomicPointerWithM, atomicValueM,
    atomicValueWithM]

-- ===========================================================================
-- 5. stdlib/platform/sync/sync_ext.x (map range visitor)
-- ===========================================================================

def syncExtRangeVisit (visit : Nat → Nat → Bool) :
    List (Nat × Nat) → List (Nat × Nat)
  | [] => []
  | e :: es =>
      if visit e.1 e.2 then e :: syncExtRangeVisit visit es else [e]

theorem sync_ext_map_range_visits_all (visit : Nat → Nat → Bool)
    (entries : List (Nat × Nat))
    (h : ∀ e ∈ entries, visit e.1 e.2 = true) :
    syncExtRangeVisit visit entries = entries := by
  induction entries with
  | nil => rfl
  | cons e es ih =>
      obtain ⟨k, v⟩ := e
      have hhead : visit k v = true := h (k, v) (by simp)
      have htail : ∀ e ∈ es, visit e.1 e.2 = true := by
        intro e he
        exact h e (by simp [he])
      unfold syncExtRangeVisit
      rw [ite_eq_left hhead]
      rw [ih htail]

theorem sync_ext_map_range_stops_after_false (visit : Nat → Nat → Bool)
    (k v : Nat) (rest : List (Nat × Nat))
    (h : visit k v = false) :
    syncExtRangeVisit visit ((k, v) :: rest) = [(k, v)] := by
  have hb : ¬ (visit k v = true) := by
    rw [h]
    intro hc
    cases hc
  unfold syncExtRangeVisit
  rw [ite_eq_right hb]

-- ===========================================================================
-- 6. stdlib/platform/sync/sync3x.x (PoisonError and mpsc sender accessors)
-- ===========================================================================

structure Sync3xPoisonErrorM where
  value : Nat
  message : Str
deriving DecidableEq, Repr

def sync3xPoisonErrorNewM (value : Nat) : Sync3xPoisonErrorM :=
  { value := value, message := lit "poisoned" }

def sync3xPoisonErrorGetRefM (e : Sync3xPoisonErrorM) : Nat := e.value
def sync3xPoisonErrorGetMutM (e : Sync3xPoisonErrorM) : Nat := e.value
def sync3xPoisonErrorIntoInnerM (e : Sync3xPoisonErrorM) : Nat := e.value

theorem sync3x_poisonerror_laws (v : Nat) :
    (sync3xPoisonErrorNewM v).value = v ∧
    (sync3xPoisonErrorNewM v).message = lit "poisoned" ∧
    sync3xPoisonErrorGetRefM (sync3xPoisonErrorNewM v) = v ∧
    sync3xPoisonErrorGetMutM (sync3xPoisonErrorNewM v) = v ∧
    sync3xPoisonErrorIntoInnerM (sync3xPoisonErrorNewM v) = v := by
  simp [sync3xPoisonErrorNewM, sync3xPoisonErrorGetRefM,
    sync3xPoisonErrorGetMutM, sync3xPoisonErrorIntoInnerM]

structure MpscSenderM where
  queue : List Nat
  capacity : Nat
  openFlag : Bool
deriving DecidableEq, Repr

def sync3xSenderLenM (s : MpscSenderM) : Nat := s.queue.length
def sync3xSenderIsEmptyM (s : MpscSenderM) : Bool := s.queue.length == 0
def sync3xSenderIsDisconnectedM (s : MpscSenderM) : Bool := !s.openFlag

theorem sync3x_mpsc_sender_accessors (s : MpscSenderM) :
    (sync3xSenderIsEmptyM s = true ↔ s.queue = []) ∧
    (sync3xSenderIsDisconnectedM s = true ↔ s.openFlag = false) := by
  constructor
  · unfold sync3xSenderIsEmptyM
    constructor
    · intro hb
      have hl : s.queue.length = 0 := by simpa using hb
      exact List.length_eq_zero_iff.mp hl
    · intro hq
      rw [hq]
      rfl
  · unfold sync3xSenderIsDisconnectedM
    cases s.openFlag <;> simp

-- ===========================================================================
-- 7. stdlib/platform/sync/threadx.x (scope spawn + handle/barrier accessors)
-- ===========================================================================

def threadxScopeSpawnM (spawn : Unit → Res Nat) (handles : List Nat) :
    Res Nat × List Nat :=
  match spawn () with
  | Res.ok h => (Res.ok h, handles ++ [h])
  | Res.err k m => (Res.err k m, handles)

theorem threadx_scope_spawn_laws (h k : Nat) (m : Str) (handles : List Nat) :
    (threadxScopeSpawnM (fun _ => Res.ok h) handles).1 = Res.ok h ∧
    (threadxScopeSpawnM (fun _ => Res.ok h) handles).2 = handles ++ [h] ∧
    (threadxScopeSpawnM (fun _ => Res.err k m) handles).1 = Res.err k m ∧
    (threadxScopeSpawnM (fun _ => Res.err k m) handles).2 = handles := by
  simp [threadxScopeSpawnM]

structure ThreadHandleM where
  handle : Nat
deriving DecidableEq, Repr

structure ThreadM where
  id : Nat
  name : Str
deriving DecidableEq, Repr

structure BarrierWaitResultM where
  leader : Bool
deriving DecidableEq, Repr

def threadxHandleThreadM (h : ThreadHandleM) : ThreadM :=
  { id := h.handle, name := [] }

def threadxThreadIdM (t : ThreadM) : Nat := t.id

def threadxBarrierIsLeaderM (r : BarrierWaitResultM) : Bool := r.leader

theorem threadx_handle_thread_fields (h : ThreadHandleM) (leader : Bool) :
    (threadxHandleThreadM h).id = h.handle ∧
    (threadxHandleThreadM h).name = [] ∧
    threadxThreadIdM (threadxHandleThreadM h) = h.handle ∧
    threadxBarrierIsLeaderM { leader := leader } = leader := by
  simp [threadxHandleThreadM, threadxThreadIdM, threadxBarrierIsLeaderM]

-- ===========================================================================
-- 8. stdlib/platform/sync/sync.x (atomic add / compare-exchange values)
-- ===========================================================================

def syncAtomicAddStep (v delta : Int) : Int × Int := (v, v + delta)

def syncAtomicAddI32Step (v delta : Int) : Int × Int :=
  syncAtomicAddStep v delta

structure SyncCASResultM where
  swapped : Bool
  actual : Int
  next : Int
deriving DecidableEq, Repr

def syncAtomicCASStep (v expected desired : Int) : SyncCASResultM :=
  if v = expected then { swapped := true, actual := v, next := desired }
  else { swapped := false, actual := v, next := v }

theorem sync_atomic_add_rmw_returns_previous (v delta : Int) :
    (syncAtomicAddStep v delta).1 = v ∧
    (syncAtomicAddStep v delta).2 = v + delta :=
  ⟨rfl, rfl⟩

theorem sync_atomic_add_i32_alias (v delta : Int) :
    syncAtomicAddI32Step v delta = syncAtomicAddStep v delta := rfl

theorem sync_atomic_cas_cases (v expected desired : Int) :
    (v = expected → syncAtomicCASStep v expected desired =
      { swapped := true, actual := v, next := desired }) ∧
    (v ≠ expected → syncAtomicCASStep v expected desired =
      { swapped := false, actual := v, next := v }) := by
  constructor
  · intro h
    unfold syncAtomicCASStep
    rw [ite_eq_left h]
  · intro h
    unfold syncAtomicCASStep
    rw [ite_eq_right h]

-- ===========================================================================
-- 9. stdlib/platform/os/flagmore.x (default-printing placeholders/suffix)
-- ===========================================================================

def flagmorePlaceholderM (placeholder : Str) : Str :=
  if placeholder ≠ [] ∧ placeholder ≠ lit "value" then placeholder
  else lit "value"

def flagmoreDefaultSuffixM (defaultValue : Str) : Str :=
  if defaultValue ≠ [] then
    lit " (default \"" ++ defaultValue ++ lit "\")"
  else []

theorem flagmore_placeholder_laws (p : Str) :
    (p = [] → flagmorePlaceholderM p = lit "value") ∧
    (p = lit "value" → flagmorePlaceholderM p = lit "value") ∧
    (p ≠ [] → p ≠ lit "value" → flagmorePlaceholderM p = p) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    subst h
    simp [flagmorePlaceholderM]
  · intro h
    subst h
    simp [flagmorePlaceholderM]
  · intro hne hval
    unfold flagmorePlaceholderM
    have hc : p ≠ [] ∧ p ≠ lit "value" := ⟨hne, hval⟩
    rw [ite_eq_left hc]

theorem flagmore_default_suffix_laws (d : Str) :
    (d = [] → flagmoreDefaultSuffixM d = []) ∧
    (d ≠ [] → flagmoreDefaultSuffixM d =
      lit " (default \"" ++ d ++ lit "\")") := by
  constructor
  · intro h
    subst h
    unfold flagmoreDefaultSuffixM
    have hn : ¬ (([] : Str) ≠ []) := by simp
    rw [ite_eq_right hn]
  · intro h
    unfold flagmoreDefaultSuffixM
    rw [ite_eq_left h]

-- ===========================================================================
-- 10. stdlib/platform/os/command_line.x (parsed accessors)
-- ===========================================================================

structure CLOptionM where
  name : Str
  value : Str
  provided : Bool
deriving DecidableEq, Repr

structure CLParsedM where
  options : List CLOptionM
  positionals : List Str
deriving DecidableEq, Repr

def clValueAux (name : Str) (opts : List CLOptionM) (acc : Option Str) :
    Option Str :=
  match opts with
  | [] => acc
  | o :: rest =>
      if o.name = name then clValueAux name rest (some o.value)
      else clValueAux name rest acc

def clValue (parsed : CLParsedM) (name : Str) : Option Str :=
  clValueAux name parsed.options none

def clValueOr (parsed : CLParsedM) (name : Str) (fallback : Str) : Str :=
  match clValue parsed name with
  | some v => v
  | none => fallback

def clOptionAux (name : Str) (opts : List CLOptionM) (acc : Option CLOptionM) :
    Option CLOptionM :=
  match opts with
  | [] => acc
  | o :: rest =>
      if o.name = name then clOptionAux name rest (some o)
      else clOptionAux name rest acc

def clOption (parsed : CLParsedM) (name : Str) : Option CLOptionM :=
  clOptionAux name parsed.options none

def clRequireValue (parsed : CLParsedM) (name : Str) : Res Str :=
  match clOption parsed name with
  | some o => if o.provided then Res.ok o.value else Res.err ekInvalidInput []
  | none => Res.err ekInvalidInput []

def clIntegerResult (parse : Str → Res Int) (parsed : CLParsedM)
    (name : Str) : Res (Option Int) :=
  match clOption parsed name with
  | some o =>
      match parse o.value with
      | Res.ok n => Res.ok (some n)
      | Res.err k m => Res.err k m
  | none => Res.ok none

def listAtIndex? : List Str → Nat → Option Str
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: xs, i + 1 => listAtIndex? xs i

def clPositional (parsed : CLParsedM) (index : Nat) : Option Str :=
  if index < parsed.positionals.length then
    listAtIndex? parsed.positionals index
  else none

def clPositionalOr (parsed : CLParsedM) (index : Nat) (fallback : Str) : Str :=
  match clPositional parsed index with
  | some v => v
  | none => fallback

def clOpt (name value : Str) (provided : Bool) : CLOptionM :=
  { name := name, value := value, provided := provided }

def clParsed (opts : List CLOptionM) : CLParsedM :=
  { options := opts, positionals := [] }

def singleCL (name value : Str) (provided : Bool) : CLParsedM :=
  clParsed [clOpt name value provided]

theorem command_line_value_last_wins (name v1 v2 other fallback : Str)
    (p1 p2 : Bool) (hne : other ≠ name) :
    clValue (clParsed [clOpt name v1 p1, clOpt name v2 p2]) name = some v2 ∧
    clValue (clParsed [clOpt name v1 p1, clOpt other v2 p2]) name = some v1 ∧
    clValueOr (clParsed [clOpt name v1 p1]) name fallback = v1 ∧
    clValueOr (clParsed []) name fallback = fallback := by
  simp [clValue, clValueOr, clValueAux, clParsed, clOpt, hne]

theorem command_line_require_value_cases (name value : Str) (provided : Bool) :
    (provided = true →
      clRequireValue (singleCL name value true) name = Res.ok value) ∧
    (provided = false →
      clRequireValue (singleCL name value false) name =
        Res.err ekInvalidInput []) ∧
    clRequireValue { options := [], positionals := [] } name =
      Res.err ekInvalidInput [] := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    subst h
    simp [clRequireValue, clOption, clOptionAux, clParsed, clOpt, singleCL]
  · intro h
    subst h
    simp [clRequireValue, clOption, clOptionAux, clParsed, clOpt, singleCL]
  · simp [clRequireValue, clOption, clOptionAux]

theorem command_line_integer_result_cases (parse : Str → Res Int)
    (name value : Str) (n : Int) (k : Nat) (m : Str) :
    (parse value = Res.ok n →
      clIntegerResult parse (singleCL name value true) name =
        Res.ok (some n)) ∧
    (parse value = Res.err k m →
      clIntegerResult parse (singleCL name value true) name = Res.err k m) ∧
    clIntegerResult parse { options := [], positionals := [] } name =
      Res.ok none := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [clIntegerResult, clOption, clOptionAux, clParsed, clOpt, singleCL, h]
  · intro h
    simp [clIntegerResult, clOption, clOptionAux, clParsed, clOpt, singleCL, h]
  · simp [clIntegerResult, clOption, clOptionAux]

theorem command_line_positional_or_laws (parsed : CLParsedM) (index : Nat)
    (fallback : Str) :
    (parsed.positionals.length ≤ index →
      clPositional parsed index = none ∧
      clPositionalOr parsed index fallback = fallback) ∧
    (index < parsed.positionals.length →
      ∃ v, clPositional parsed index = some v ∧
        clPositionalOr parsed index fallback = v) := by
  constructor
  · intro hle
    have hnot : ¬ index < parsed.positionals.length := by omega
    have hpos : clPositional parsed index = none := by
      unfold clPositional
      rw [ite_eq_right hnot]
    refine ⟨hpos, ?_⟩
    unfold clPositionalOr
    rw [hpos]
  · intro hlt
    have hauxAll : ∀ (xs : List Str) (i : Nat), i < xs.length →
        ∃ v, listAtIndex? xs i = some v := by
      intro xs
      induction xs with
      | nil =>
          intro i hi
          exact absurd hi (Nat.not_lt_zero i)
      | cons x xs ih =>
          intro i hi
          cases i with
          | zero => exact ⟨x, rfl⟩
          | succ j =>
              have hj : j < xs.length := by
                simp at hi
                omega
              exact ih j hj
    obtain ⟨v, hv⟩ := hauxAll parsed.positionals index hlt
    have hpos : clPositional parsed index = some v := by
      unfold clPositional
      rw [ite_eq_left hlt]
      exact hv
    refine ⟨v, hpos, ?_⟩
    unfold clPositionalOr
    rw [hpos]

-- ===========================================================================
-- 11. stdlib/platform/os/syscall.x (lazy DLL loading state machine)
-- ===========================================================================

structure LazyDllM where
  name : Str
  handle : Nat
  loaded : Bool
deriving DecidableEq, Repr

def syscallNewLazyDllM (name : Str) : LazyDllM :=
  { name := name, handle := 0, loaded := false }

def syscallLazyDllLoadM (load : Str → Res Nat) (dll : LazyDllM) :
    Res Unit × LazyDllM :=
  if dll.loaded = true ∧ dll.handle ≠ 0 then (Res.ok (), dll)
  else
    match load dll.name with
    | Res.ok h => (Res.ok (), { dll with handle := h, loaded := true })
    | Res.err k m => (Res.err k m, dll)

theorem syscall_lazy_dll_new_defaults (name : Str) :
    (syscallNewLazyDllM name).name = name ∧
    (syscallNewLazyDllM name).handle = 0 ∧
    (syscallNewLazyDllM name).loaded = false := by
  simp [syscallNewLazyDllM]

theorem syscall_lazy_dll_load_cached (load : Str → Res Nat) (dll : LazyDllM)
    (hloaded : dll.loaded = true) (hhandle : dll.handle ≠ 0) :
    syscallLazyDllLoadM load dll = (Res.ok (), dll) := by
  unfold syscallLazyDllLoadM
  have hc : dll.loaded = true ∧ dll.handle ≠ 0 := ⟨hloaded, hhandle⟩
  rw [ite_eq_left hc]

theorem syscall_lazy_dll_load_success_updates (dll : LazyDllM) (h : Nat)
    (hnot : ¬ (dll.loaded = true ∧ dll.handle ≠ 0)) :
    syscallLazyDllLoadM (fun _ => Res.ok h) dll =
      (Res.ok (), { dll with handle := h, loaded := true }) := by
  unfold syscallLazyDllLoadM
  rw [ite_eq_right hnot]

theorem syscall_lazy_dll_load_error_unchanged (dll : LazyDllM) (k : Nat)
    (m : Str) (hnot : ¬ (dll.loaded = true ∧ dll.handle ≠ 0)) :
    syscallLazyDllLoadM (fun _ => Res.err k m) dll = (Res.err k m, dll) := by
  unfold syscallLazyDllLoadM
  rw [ite_eq_right hnot]

-- ===========================================================================
-- 12. stdlib/platform/os/winffi.x (u64 low/high split)
-- ===========================================================================

def winffiLow32M (v : Nat) : Nat := v % 4294967296

def winffiHigh32M (v : Nat) : Nat := (v / 4294967296) % 4294967296

def winffiJoinU64M (low high : Nat) : Nat := high * 4294967296 + low

theorem winffi_u64_split_recombine (v : Nat)
    (h : v < 4294967296 * 4294967296) :
    winffiJoinU64M (winffiLow32M v) (winffiHigh32M v) = v := by
  unfold winffiJoinU64M winffiLow32M winffiHigh32M
  have hlt : v / 4294967296 < 4294967296 := Nat.div_lt_of_lt_mul h
  rw [Nat.mod_eq_of_lt hlt]
  rw [Nat.mul_comm]
  exact Nat.div_add_mod v 4294967296

theorem winffi_u64_split_bounds (v : Nat) :
    winffiLow32M v < 4294967296 ∧ winffiHigh32M v < 4294967296 := by
  constructor
  · unfold winffiLow32M
    exact Nat.mod_lt v (by omega)
  · unfold winffiHigh32M
    exact Nat.mod_lt _ (by omega)

end XDesign.Stdlib.PlatformSyncMore
