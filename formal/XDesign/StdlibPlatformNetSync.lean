/-
  XDesign.Stdlib.PlatformNetSync
  ------------------------------
  Machine-checked models and laws for pure algorithmic helpers in X's
  platform networking, synchronization, database and system modules:

  * stdlib/platform/net/{network,net,netconn,netext,netfile,netfinal,
    netif,netraw,netsock,netunix,netip}.x
  * stdlib/platform/sync/{sync,sync3x,atomic_ext,context,sync_ext,thread,
    threadx}.x
  * stdlib/ext/database/{sql,sqldriver}.x
  * stdlib/ext/system/{binmax,buildinfo,goplugin,goruntime,gosyswin,
    gosyswin2,gowinffi,gowinnet,rcover,runtime_ext,synctest}.x

  Conventions
  * Text/bytes are `List Nat` of character codes; bytes are in 0..255 when
    the source requires it.  Only the deterministic pure parts are modelled;
    runtime/syscall effects are represented by documented abstract state
    transitions/specs and recorded in ProofLedgerPlatformNetSync.md.
  * `Option` models `Result` when only success/failure matters.
  * Everything is proved in Lean core (no external libraries, no incomplete
    proofs, no user-declared assumptions, no host-side evaluation).
-/
import Init

namespace XDesign.Stdlib.PlatformNetSync

abbrev Str := List Nat

-- ===========================================================================
-- 0. Shared character / list helpers
-- ===========================================================================

abbrev cTab : Nat := 9
abbrev cLF : Nat := 10
abbrev cCR : Nat := 13
abbrev cSpace : Nat := 32
abbrev cPercent : Nat := 37
abbrev cLParen : Nat := 40
abbrev cRParen : Nat := 41
abbrev cStar : Nat := 42
abbrev cPlus : Nat := 43
abbrev cComma : Nat := 44
abbrev cMinus : Nat := 45
abbrev cDot : Nat := 46
abbrev cSlash : Nat := 47
abbrev cColon : Nat := 58
abbrev cSemi : Nat := 59
abbrev cEq : Nat := 61
abbrev cQmark : Nat := 63
abbrev cAt : Nat := 64
abbrev cLBrack : Nat := 91
abbrev cBackslash : Nat := 92
abbrev cRBrack : Nat := 93
abbrev cUnderscore : Nat := 95
abbrev cQuote : Nat := 39
abbrev cPipe : Nat := 124
abbrev cLBrace : Nat := 123
abbrev cRBrace : Nat := 125
abbrev cGt : Nat := 62
abbrev cLt : Nat := 60
abbrev cHash : Nat := 35
abbrev cBang : Nat := 33

def isWS (c : Nat) : Bool := c == cSpace || c == cTab || c == cCR || c == cLF
def isDigit (c : Nat) : Bool := 48 ≤ c && c ≤ 57
def isUpper (c : Nat) : Bool := 65 ≤ c && c ≤ 90
def isLower (c : Nat) : Bool := 97 ≤ c && c ≤ 122
def isHexDigit (c : Nat) : Bool := isDigit c || (65 ≤ c && c ≤ 70) || (97 ≤ c && c ≤ 102)

def hexDigitVal (c : Nat) : Int :=
  if 48 ≤ c && c ≤ 57 then (c - 48 : Int)
  else if 65 ≤ c && c ≤ 70 then (c - 55 : Int)
  else if 97 ≤ c && c ≤ 102 then (c - 87 : Int)
  else -1

def upperChar (c : Nat) : Nat := if 97 ≤ c && c ≤ 122 then c - 32 else c
def lowerChar (c : Nat) : Nat := if 65 ≤ c && c ≤ 90 then c + 32 else c

def lowerStr : Str → Str
  | [] => []
  | c :: cs => lowerChar c :: lowerStr cs

def upperStr : Str → Str
  | [] => []
  | c :: cs => upperChar c :: upperStr cs

def containsChar (c : Nat) : Str → Bool
  | [] => false
  | x :: xs => x == c || containsChar c xs

def startsWith (pre s : Str) : Bool :=
  match pre, s with
  | [], _ => true
  | _, [] => false
  | p :: ps, x :: xs => p == x && startsWith ps xs

def countChar (c : Nat) : Str → Nat
  | [] => 0
  | x :: xs => (if x == c then 1 else 0) + countChar c xs

def findCharAux (c : Nat) : Str → Nat → Option Nat
  | [], _ => none
  | x :: xs, i => if x == c then some i else findCharAux c xs (i + 1)

def findChar (c : Nat) (s : Str) : Option Nat := findCharAux c s 0

def lastIndexChar (c : Nat) (s : Str) : Option Nat :=
  match findCharAux c s.reverse 0 with
  | none => none
  | some r => some (s.length - 1 - r)

def splitOnAux (sep : Nat) : Str → Str → List Str
  | [], cur => [cur.reverse]
  | x :: xs, cur =>
      if x == sep then cur.reverse :: splitOnAux sep xs []
      else splitOnAux sep xs (x :: cur)

def splitOn (sep : Nat) (s : Str) : List Str := splitOnAux sep s []

def allOf (p : Nat → Bool) : Str → Bool
  | [] => true
  | x :: xs => p x && allOf p xs

def sumNat : List Nat → Nat
  | [] => 0
  | x :: xs => x + sumNat xs

def digitsAux : Nat → Nat → Str
  | 0, _ => [48]
  | f + 1, n =>
      if n < 10 then [48 + n]
      else digitsAux f (n / 10) ++ [48 + n % 10]

def portText (n : Nat) : Str := digitsAux 20 n

theorem mem_digitsAux (f n : Nat) : ∀ c, c ∈ digitsAux f n → 48 ≤ c ∧ c ≤ 57 := by
  induction f generalizing n with
  | zero =>
      intro c h
      simp [digitsAux] at h
      subst h
      omega
  | succ f ih =>
      intro c h
      unfold digitsAux at h
      split at h
      · simp at h
        subst h
        omega
      · simp only [List.mem_append, List.mem_singleton] at h
        rcases h with h | h
        · exact ih (n / 10) c h
        · subst h
          have := Nat.mod_lt n (by decide : 0 < 10)
          omega

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

def trimL : Str → Str
  | [] => []
  | c :: cs => if isWS c then trimL cs else c :: cs

def trimR (s : Str) : Str := (trimL s.reverse).reverse
def trimStr (s : Str) : Str := trimR (trimL s)

def parseDigitsAux (acc : Nat) : Str → Option Nat
  | [] => some acc
  | c :: cs =>
      if isDigit c then parseDigitsAux (acc * 10 + (c - 48)) cs else none

def parseDigits : Str → Option Nat
  | [] => none
  | c :: cs =>
      if isDigit c then parseDigitsAux (c - 48) cs else none

def parseIntStr : Str → Option Int
  | [] => none
  | c :: cs =>
      if c = cMinus then
        match parseDigits cs with
        | some n => some (-(n : Int))
        | none => none
      else if c = cPlus then
        match parseDigits cs with
        | some n => some (n : Int)
        | none => none
      else
        match parseDigits (c :: cs) with
        | some n => some (n : Int)
        | none => none

def sumLen : List Str → Nat
  | [] => 0
  | c :: cs => c.length + sumLen cs

theorem mem_portText (n c : Nat) (h : c ∈ portText n) : 48 ≤ c ∧ c ≤ 57 :=
  mem_digitsAux 20 n c h

theorem containsChar_eq_true_iff (c : Nat) (s : Str) :
    containsChar c s = true ↔ c ∈ s := by
  induction s with
  | nil => simp [containsChar]
  | cons x xs ih =>
      unfold containsChar
      by_cases hx : x = c
      · subst hx
        simp
      · have hne : c ≠ x := fun h => hx h.symm
        have hbeq : (x == c) = false := by simp [hx]
        simp [hbeq, ih, hne]

theorem containsChar_eq_false_iff (c : Nat) (s : Str) :
    containsChar c s = false ↔ c ∉ s := by
  constructor
  · intro h hm
    have := (containsChar_eq_true_iff c s).mpr hm
    rw [h] at this
    cases this
  · intro h
    cases hb : containsChar c s with
    | false => rfl
    | true => exact absurd ((containsChar_eq_true_iff c s).mp hb) h

theorem portText_no_colon (n : Nat) : containsChar cColon (portText n) = false := by
  rw [containsChar_eq_false_iff]
  intro hm
  have hc := mem_portText n cColon hm
  have hcolon : cColon = 58 := rfl
  omega

-- ===========================================================================
-- 1. stdlib/platform/net/network.x
-- ===========================================================================

inductive Fam where
  | v4
  | v6
  deriving DecidableEq, Repr

def famCode : Fam → Nat
  | .v4 => 4
  | .v6 => 6

def famFromCode (c : Nat) : Fam := if c = 6 then .v6 else .v4

theorem network_family_code_roundtrip (f : Fam) : famFromCode (famCode f) = f := by
  cases f <;> rfl

theorem network_family_from_code_norm (c : Nat) :
    famCode (famFromCode c) = if c = 6 then 6 else 4 := by
  unfold famFromCode famCode
  by_cases h : c = 6 <;> simp [h]

theorem network_family_from_code_v6_iff (c : Nat) :
    famFromCode c = Fam.v6 ↔ c = 6 := by
  unfold famFromCode
  by_cases h : c = 6 <;> simp [h]

theorem network_family_from_code_v4_iff (c : Nat) :
    famFromCode c = Fam.v4 ↔ c ≠ 6 := by
  unfold famFromCode
  by_cases h : c = 6 <;> simp [h]

def validPort (p : Int) : Bool :=
  if p < 0 then false else if p > 65535 then false else true

theorem network_valid_port_iff (p : Int) :
    validPort p = true ↔ 0 ≤ p ∧ p ≤ 65535 := by
  unfold validPort
  by_cases h1 : p < 0 <;> by_cases h2 : p > 65535 <;> simp [h1, h2] <;> omega

theorem network_valid_port_reject_negative (p : Int) (h : p < 0) :
    validPort p = false := by
  unfold validPort
  simp [h]

theorem network_valid_port_reject_large (p : Int) (h : p > 65535) :
    validPort p = false := by
  unfold validPort
  simp [h]

abbrev sLoop4 : Str := [49, 50, 55, 46, 48, 46, 48, 46, 49]
abbrev sLoop6 : Str := [58, 58, 49]
abbrev sUnspec4 : Str := [48, 46, 48, 46, 48, 46, 48]
abbrev sUnspec6 : Str := [58, 58]
abbrev sV4LoopPrefix : Str := [49, 50, 55, 46]

def networkAddressText (f : Fam) (ip : Str) (port : Nat) : Str :=
  match f with
  | .v4 => ip ++ [cColon] ++ portText port
  | .v6 => [cLBrack] ++ ip ++ [cRBrack, cColon] ++ portText port

theorem network_address_text_v4 (ip : Str) (port : Nat) :
    networkAddressText .v4 ip port = ip ++ [cColon] ++ portText port := rfl

theorem network_address_text_v6 (ip : Str) (port : Nat) :
    networkAddressText .v6 ip port =
      [cLBrack] ++ ip ++ [cRBrack, cColon] ++ portText port := rfl

theorem network_address_text_v6_lbrack (ip : Str) (port : Nat) :
    ∃ rest, networkAddressText .v6 ip port = cLBrack :: rest :=
  ⟨ip ++ [cRBrack, cColon] ++ portText port, rfl⟩

def joinHostPort (host : Str) (port : Nat) : Str :=
  if containsChar cColon host then
    [cLBrack] ++ host ++ [cRBrack, cColon] ++ portText port
  else
    host ++ [cColon] ++ portText port

theorem network_join_host_port_colon (host : Str) (port : Nat)
    (h : containsChar cColon host = true) :
    joinHostPort host port =
      [cLBrack] ++ host ++ [cRBrack, cColon] ++ portText port := by
  unfold joinHostPort
  simp [h]

theorem network_join_host_port_no_colon (host : Str) (port : Nat)
    (h : containsChar cColon host = false) :
    joinHostPort host port = host ++ [cColon] ++ portText port := by
  unfold joinHostPort
  simp [h]

theorem network_join_host_port_empty_host (port : Nat) :
    joinHostPort [] port = [cColon] ++ portText port := by
  unfold joinHostPort
  simp [containsChar]

def ipIsLoopback (text : Str) (f : Fam) : Bool :=
  match f with
  | .v4 => (text == sLoop4) || startsWith sV4LoopPrefix text
  | .v6 => text == sLoop6

theorem network_ip_is_loopback_v4_iff (text : Str) :
    ipIsLoopback text .v4 = true ↔
      text = sLoop4 ∨ startsWith sV4LoopPrefix text = true := by
  unfold ipIsLoopback
  simp [Bool.or_eq_true]

theorem network_ip_is_loopback_v6_iff (text : Str) :
    ipIsLoopback text .v6 = true ↔ text = sLoop6 := by
  unfold ipIsLoopback
  simp

def ipIsUnspecified (text : Str) (f : Fam) : Bool :=
  match f with
  | .v4 => text == sUnspec4
  | .v6 => text == sUnspec6

theorem network_ip_is_unspecified_v4_iff (text : Str) :
    ipIsUnspecified text .v4 = true ↔ text = sUnspec4 := by
  unfold ipIsUnspecified
  simp

theorem network_ip_is_unspecified_v6_iff (text : Str) :
    ipIsUnspecified text .v6 = true ↔ text = sUnspec6 := by
  unfold ipIsUnspecified
  simp

def ipBitLength : Fam → Nat
  | .v4 => 32
  | .v6 => 128

theorem network_ip_bit_length_v4 : ipBitLength .v4 = 32 := rfl
theorem network_ip_bit_length_v6 : ipBitLength .v6 = 128 := rfl

theorem network_ip_bit_length_from_code (c : Nat) :
    ipBitLength (famFromCode c) = if c = 6 then 128 else 32 := by
  unfold famFromCode ipBitLength
  by_cases h : c = 6 <;> simp [h]

-- Families represented as (text, family) pairs.

def ipEqual (a b : Str × Fam) : Bool :=
  (a.1 == b.1) && (famCode a.2 == famCode b.2)

theorem beq_str_comm (a b : Str) : (a == b) = (b == a) := by
  by_cases h : a = b
  · subst h; rfl
  · have hba : ¬ b = a := fun hh => h hh.symm
    have h1 : (a == b) = false := by
      cases hb : (a == b) with
      | false => rfl
      | true => exact absurd (beq_iff_eq.mp hb) h
    have h2 : (b == a) = false := by
      cases hb : (b == a) with
      | false => rfl
      | true => exact absurd (beq_iff_eq.mp hb) hba
    rw [h1, h2]

theorem beq_nat_comm (a b : Nat) : (a == b) = (b == a) := by
  by_cases h : a = b
  · subst h; rfl
  · have hba : ¬ b = a := fun hh => h hh.symm
    have h1 : (a == b) = false := by
      cases hb : (a == b) with
      | false => rfl
      | true => exact absurd (beq_iff_eq.mp hb) h
    have h2 : (b == a) = false := by
      cases hb : (b == a) with
      | false => rfl
      | true => exact absurd (beq_iff_eq.mp hb) hba
    rw [h1, h2]

theorem network_ip_equal_refl (a : Str × Fam) : ipEqual a a = true := by
  cases a with
  | mk t f => simp [ipEqual]

theorem network_ip_equal_symm (a b : Str × Fam) : ipEqual a b = ipEqual b a := by
  cases a with
  | mk ta fa =>
    cases b with
    | mk tb fb =>
      unfold ipEqual
      rw [beq_str_comm ta tb, beq_nat_comm (famCode fa) (famCode fb)]

theorem network_ip_equal_iff (a b : Str × Fam) :
    ipEqual a b = true ↔ a.1 = b.1 ∧ famCode a.2 = famCode b.2 := by
  cases a with
  | mk ta fa =>
    cases b with
    | mk tb fb =>
      unfold ipEqual
      rw [Bool.and_eq_true, beq_iff_eq, beq_iff_eq]

def socketEqual (portA : Nat) (a : Str × Fam) (portB : Nat) (b : Str × Fam) : Bool :=
  (portA == portB) && ipEqual a b

theorem network_socket_equal_iff (portA : Nat) (a : Str × Fam)
    (portB : Nat) (b : Str × Fam) :
    socketEqual portA a portB b = true ↔
      portA = portB ∧ a.1 = b.1 ∧ famCode a.2 = famCode b.2 := by
  unfold socketEqual
  rw [Bool.and_eq_true, beq_iff_eq, network_ip_equal_iff]

def socketAddress? (ip : Str) (f : Fam) (port : Int) : Option (Str × Fam × Int) :=
  if validPort port then some (ip, f, port) else none

theorem network_socket_address_accept_iff (ip : Str) (f : Fam) (port : Int) :
    socketAddress? ip f port = some (ip, f, port) ↔ 0 ≤ port ∧ port ≤ 65535 := by
  unfold socketAddress?
  by_cases hv : validPort port = true
  · have hiff := (network_valid_port_iff port).mp hv
    simp [hv, hiff]
  · have hf : validPort port = false := by cases hb : validPort port <;> simp_all
    have hnot : ¬ (0 ≤ port ∧ port ≤ 65535) := fun h => hv ((network_valid_port_iff port).mpr h)
    simp [hf]
    omega

-- ===========================================================================
-- 2. stdlib/platform/net/net.x
-- ===========================================================================

abbrev sHttp : Str := lit "http"
abbrev sHttps : Str := lit "https"
abbrev sSmtp : Str := lit "smtp"
abbrev sDomain : Str := lit "domain"
abbrev sDns : Str := lit "dns"
abbrev sSsh : Str := lit "ssh"
abbrev sFtp : Str := lit "ftp"
abbrev sTelnet : Str := lit "telnet"
abbrev sPop3 : Str := lit "pop3"
abbrev sImap : Str := lit "imap"
abbrev sNtp : Str := lit "ntp"

def netServicePort (service : Str) : Int :=
  let l := lowerStr service
  if l == sHttp then 80
  else if l == sHttps then 443
  else if l == sSmtp then 25
  else if l == sDomain then 53
  else if l == sDns then 53
  else if l == sSsh then 22
  else if l == sFtp then 21
  else if l == sTelnet then 23
  else if l == sPop3 then 110
  else if l == sImap then 143
  else if l == sNtp then 123
  else -1

theorem net_service_port_web :
    netServicePort (lit "http") = 80 ∧
    netServicePort (lit "HTTPS") = 443 ∧
    netServicePort (lit "smtp") = 25 := by decide

theorem net_service_port_names :
    netServicePort (lit "domain") = 53 ∧
    netServicePort (lit "DNS") = 53 ∧
    netServicePort (lit "ssh") = 22 ∧
    netServicePort (lit "ftp") = 21 ∧
    netServicePort (lit "telnet") = 23 ∧
    netServicePort (lit "pop3") = 110 ∧
    netServicePort (lit "imap") = 143 ∧
    netServicePort (lit "ntp") = 123 := by decide

theorem net_service_port_unknown :
    netServicePort (lit "unknown-service") = -1 ∧
    netServicePort [] = -1 := by decide

def netLookupPort (service : Str) : Option Int :=
  match parseIntStr service with
  | some n => if 0 ≤ n ∧ n ≤ 65535 then some n else none
  | none =>
      let p := netServicePort service
      if p ≥ 0 then some p else none

theorem net_lookup_port_numeric (service : Str) (n : Int)
    (h : parseIntStr service = some n) :
    netLookupPort service = if 0 ≤ n ∧ n ≤ 65535 then some n else none := by
  unfold netLookupPort
  rw [h]

theorem net_lookup_port_numeric_valid (service : Str) (n : Int)
    (h : parseIntStr service = some n) (hlo : 0 ≤ n) (hhi : n ≤ 65535) :
    netLookupPort service = some n := by
  rw [net_lookup_port_numeric service n h]
  simp [hlo, hhi]

theorem net_lookup_port_numeric_out_of_range (service : Str) (n : Int)
    (h : parseIntStr service = some n) (hbad : n < 0 ∨ n > 65535) :
    netLookupPort service = none := by
  rw [net_lookup_port_numeric service n h]
  have hnot : ¬ (0 ≤ n ∧ n ≤ 65535) := by omega
  simp [hnot]

theorem net_lookup_port_service (name : Str) (port : Int)
    (hparse : parseIntStr name = none)
    (hserv : netServicePort name = port) (hpos : port ≥ 0) :
    netLookupPort name = some port := by
  unfold netLookupPort
  rw [hparse]
  simp [hserv, hpos]

def netJoinBar : List Str → Str
  | [] => []
  | x :: [] => x
  | x :: xs => x ++ [cPipe] ++ netJoinBar xs

def netFlagsString (flags : Nat) : Str :=
  let parts :=
    (if (flags &&& 1) != 0 then [lit "up"] else []) ++
    (if (flags &&& 2) != 0 then [lit "broadcast"] else []) ++
    (if (flags &&& 4) != 0 then [lit "loopback"] else []) ++
    (if (flags &&& 8) != 0 then [lit "pointtopoint"] else []) ++
    (if (flags &&& 16) != 0 then [lit "multicast"] else []) ++
    (if (flags &&& 32) != 0 then [lit "running"] else [])
  netJoinBar parts

theorem net_flags_string_zero : netFlagsString 0 = [] := by decide

theorem net_flags_string_up : netFlagsString 1 = lit "up" := by decide

theorem net_flags_string_order :
    netFlagsString 31 = lit "up|broadcast|loopback|pointtopoint|multicast" := by
  decide

theorem net_flags_string_single_bits :
    netFlagsString 2 = lit "broadcast" ∧
    netFlagsString 4 = lit "loopback" ∧
    netFlagsString 8 = lit "pointtopoint" ∧
    netFlagsString 16 = lit "multicast" ∧
    netFlagsString 32 = lit "running" := by decide

-- NET_FLAG_RUNNING = 32 is included in flags_string after the other flags.
theorem net_flags_string_running : netFlagsString 32 = lit "running" ∧ netFlagsString 33 = lit "up|running" ∧ netFlagsString 63 = lit "up|broadcast|loopback|pointtopoint|multicast|running" := by decide

abbrev sIoTimeout : Str := lit "i/o timeout"
abbrev sTempFailure : Str := lit "temporary failure"
abbrev sNoSuchHost : Str := lit "no such host"

def netDnsErrorText (name server err : Str)
    (isTimeout isTemp isNotFound : Bool) : Str :=
  let detail :=
    if isTimeout then sIoTimeout
    else if isTemp then sTempFailure
    else if isNotFound then sNoSuchHost
    else err
  let out := lit "lookup " ++ name
  let out := if server.length > 0 then out ++ lit " on " ++ server else out
  out ++ lit ": " ++ detail

theorem net_dns_error_text_timeout_precedence (name server err : Str) :
    netDnsErrorText name server err true true true =
      netDnsErrorText name server sIoTimeout false false false := by
  unfold netDnsErrorText
  by_cases hs : server.length > 0 <;> simp [hs]

theorem net_dns_error_text_temp_precedence (name server err : Str) :
    netDnsErrorText name server err false true true =
      netDnsErrorText name server sTempFailure false false false := by
  unfold netDnsErrorText
  by_cases hs : server.length > 0 <;> simp [hs]

theorem net_dns_error_text_not_found_detail (name server err : Str) :
    netDnsErrorText name server err false false true =
      netDnsErrorText name server sNoSuchHost false false false := by
  unfold netDnsErrorText
  by_cases hs : server.length > 0 <;> simp [hs]

theorem net_dns_error_text_server_suffix (name err : Str) :
    netDnsErrorText name (lit "dns.local") err false false false =
      lit "lookup " ++ name ++ lit " on " ++ lit "dns.local" ++ lit ": " ++ err := by
  unfold netDnsErrorText
  have hs : (lit "dns.local").length > 0 := by decide
  simp [hs]

theorem net_dns_error_text_no_server (name err : Str) :
    netDnsErrorText name [] err false false false =
      lit "lookup " ++ name ++ lit ": " ++ err := by
  unfold netDnsErrorText
  simp

def netDnsErrorUnwrap (unwrapErr err : Str) : Str :=
  if unwrapErr.length > 0 then unwrapErr else err

theorem net_dns_error_unwrap_prefers_unwrap (unwrapErr err : Str)
    (h : unwrapErr.length > 0) :
    netDnsErrorUnwrap unwrapErr err = unwrapErr := by
  unfold netDnsErrorUnwrap
  simp [h]

theorem net_dns_error_unwrap_empty (err : Str) :
    netDnsErrorUnwrap [] err = err := by
  unfold netDnsErrorUnwrap
  simp

def netOpErrorText (op netName source addr err : Str) : Str :=
  let out := op ++ lit " " ++ netName
  let out := if source.length > 0 then out ++ lit " " ++ source else out
  let out := if addr.length > 0 then out ++ lit " " ++ addr else out
  out ++ lit ": " ++ err

theorem net_op_error_text_bare (op netName err : Str) :
    netOpErrorText op netName [] [] err =
      op ++ lit " " ++ netName ++ lit ": " ++ err := by
  unfold netOpErrorText
  simp

theorem net_op_error_text_source_addr (op netName source addr err : Str)
    (hs : source.length > 0) (ha : addr.length > 0) :
    netOpErrorText op netName source addr err =
      op ++ lit " " ++ netName ++ lit " " ++ source ++ lit " " ++ addr ++
        lit ": " ++ err := by
  unfold netOpErrorText
  simp [hs, ha]

theorem net_op_error_text_source_only (op netName source err : Str)
    (hs : source.length > 0) :
    netOpErrorText op netName source [] err =
      op ++ lit " " ++ netName ++ lit " " ++ source ++ lit ": " ++ err := by
  unfold netOpErrorText
  simp [hs]

def netAddrErrorText (addr err : Str) : Str :=
  lit "address " ++ addr ++ lit ": " ++ err

theorem net_addr_error_text (addr err : Str) :
    netAddrErrorText addr err = lit "address " ++ addr ++ lit ": " ++ err := rfl

def netSplitHostPort (s : Str) : Option (Str × Str) :=
  match s with
  | [] => none
  | c0 :: _ =>
      if c0 == cLBrack then
        match findChar cRBrack s with
        | none => none
        | some pos =>
            match s.drop (pos + 1) with
            | c1 :: _ =>
                if c1 == cColon then
                  some ((s.drop 1).take (pos - 1), s.drop (pos + 2))
                else none
            | [] => none
      else
        match findChar cColon s with
        | none => none
        | some _ =>
            match lastIndexChar cColon s with
            | none => none
            | some last =>
                if countChar cColon s > 1 then none
                else some (s.take last, s.drop (last + 1))

theorem net_split_host_port_empty : netSplitHostPort [] = none := rfl

theorem net_split_host_port_plain :
    netSplitHostPort (lit "host:80") = some (lit "host", lit "80") := by decide

theorem net_split_host_port_bracketed :
    netSplitHostPort (lit "[::1]:443") = some (lit "::1", lit "443") := by decide

theorem net_split_host_port_empty_host :
    netSplitHostPort (lit ":80") = some ([], lit "80") := by decide

theorem net_split_host_port_missing_port :
    netSplitHostPort (lit "host") = none ∧
    netSplitHostPort (lit "[::1]") = none ∧
    netSplitHostPort (lit "[::1]443") = none := by decide

theorem net_split_host_port_malformed :
    netSplitHostPort (lit "[::1:443") = none ∧
    netSplitHostPort (lit "a:b:c") = none := by decide

def hexChar (v : Nat) : Nat := if v < 10 then 48 + v else 87 + v

def parseHexDigit (c : Nat) : Option Nat :=
  if 48 ≤ c && c ≤ 57 then some (c - 48)
  else if 65 ≤ c && c ≤ 70 then some (c - 55)
  else if 97 ≤ c && c ≤ 102 then some (c - 87)
  else none

theorem net_parse_hex_digit_hex_char {n : Nat} (hn : n < 16) :
    parseHexDigit (hexChar n) = some n := by
  unfold hexChar parseHexDigit
  by_cases h10 : n < 10
  · have h1 : (48 ≤ 48 + n && 48 + n ≤ 57) = true := by
      simp; omega
    have h2 : (65 ≤ 48 + n && 48 + n ≤ 70) = false := by simp; omega
    have h3 : (97 ≤ 48 + n && 48 + n ≤ 102) = false := by simp; omega
    simp [h10, h1, h2, h3]
    omega
  · have h1 : (48 ≤ 87 + n && 87 + n ≤ 57) = false := by simp; omega
    have h2 : (65 ≤ 87 + n && 87 + n ≤ 70) = false := by simp; omega
    have h3 : (97 ≤ 87 + n && 87 + n ≤ 102) = true := by simp; omega
    simp [h10, h1, h2, h3]

def parseHexByte : Str → Option Nat
  | a :: b :: [] =>
      match parseHexDigit a, parseHexDigit b with
      | some hi, some lo => some (hi * 16 + lo)
      | _, _ => none
  | _ => none

def parseMacParts : List Str → Option (List Nat)
  | [] => some []
  | p :: ps =>
      match parseHexByte p with
      | none => none
      | some v =>
          match parseMacParts ps with
          | none => none
          | some vs => some (v :: vs)

def formatMacAux : List Nat → Str
  | [] => []
  | [v] => [hexChar (v / 16), hexChar (v % 16)]
  | v :: vs => [hexChar (v / 16), hexChar (v % 16)] ++ [cColon] ++ formatMacAux vs

def parseMac (s : Str) : Option Str :=
  let parts := splitOn cColon (trimStr s)
  if parts.length != 6 then none
  else
    match parseMacParts parts with
    | some bytes => some (formatMacAux bytes)
    | none => none

theorem net_parse_mac_lowercase :
    parseMac (lit "aa:bb:cc:dd:ee:ff") = some (lit "aa:bb:cc:dd:ee:ff") := by
  decide

theorem net_parse_mac_uppercase_normalizes :
    parseMac (lit "AA:BB:CC:DD:EE:FF") = some (lit "aa:bb:cc:dd:ee:ff") := by
  decide

theorem net_parse_mac_whitespace_trimmed :
    parseMac (lit " 0A:1b:2C:3d:4E:5f ") =
      some (lit "0a:1b:2c:3d:4e:5f") := by
  decide

theorem net_parse_mac_rejects_bad_shape :
    parseMac (lit "aa:bb:cc:dd:ee") = none ∧
    parseMac (lit "aa:bb:cc:dd:ee:ff:00") = none ∧
    parseMac (lit "aa:bb:cc:dd:ee:f") = none ∧
    parseMac (lit "aa:bb:cc:dd:ee:fg") = none ∧
    parseMac (lit "aa-bb-cc-dd-ee-ff") = none ∧
    parseMac [] = none := by decide

def bitPow : Nat → Nat
  | 0 => 128
  | 1 => 64
  | 2 => 32
  | 3 => 16
  | 4 => 8
  | 5 => 4
  | 6 => 2
  | _ => 1

def cidrByteFrom (base ones : Nat) : Nat → Nat → Nat
  | 0, _ => 0
  | f + 1, j =>
      if base + j < ones then
        bitPow j + cidrByteFrom base ones f (j + 1)
      else 0

def cidrByte (i ones : Nat) : Nat := cidrByteFrom (8 * i) ones 8 0

def cidrMaskBytes (total ones : Nat) : List Nat :=
  (List.range (total / 8)).map (fun i => cidrByte i ones)

def cidrMask (ones total : Int) : Option (List Nat) :=
  if total = 32 ∨ total = 128 then
    if 0 ≤ ones ∧ ones ≤ total then
      some (cidrMaskBytes total.toNat ones.toNat)
    else none
  else none

theorem net_cidr_mask_accept_iff (ones total : Int) :
    (∃ bs, cidrMask ones total = some bs) ↔
      (total = 32 ∨ total = 128) ∧ 0 ≤ ones ∧ ones ≤ total := by
  unfold cidrMask
  by_cases ht : total = 32 ∨ total = 128
  · by_cases ho : 0 ≤ ones ∧ ones ≤ total
    · simp [ht, ho]
    · simp [ht, ho]
  · simp [ht]

theorem net_cidr_mask_rejects_total (ones total : Int)
    (h : ¬ (total = 32 ∨ total = 128)) :
    cidrMask ones total = none := by
  unfold cidrMask
  simp [h]

theorem net_cidr_mask_rejects_negative (total : Int)
    (ht : total = 32 ∨ total = 128) :
    cidrMask (-1) total = none := by
  unfold cidrMask
  have hnot : ¬ (0 ≤ (-1 : Int) ∧ (-1 : Int) ≤ total) := by omega
  simp [ht, hnot]

theorem net_cidr_mask_rejects_large (ones total : Int)
    (ht : total = 32 ∨ total = 128) (h : ones > total) :
    cidrMask ones total = none := by
  unfold cidrMask
  have hnot : ¬ (0 ≤ ones ∧ ones ≤ total) := by omega
  simp [ht, hnot]

theorem net_cidr_mask_24_32 : cidrMask 24 32 = some [255, 255, 255, 0] := by decide
theorem net_cidr_mask_8_32 : cidrMask 8 32 = some [255, 0, 0, 0] := by decide
theorem net_cidr_mask_1_32 : cidrMask 1 32 = some [128, 0, 0, 0] := by decide
theorem net_cidr_mask_9_32 : cidrMask 9 32 = some [255, 128, 0, 0] := by decide
theorem net_cidr_mask_0_32 : cidrMask 0 32 = some [0, 0, 0, 0] := by decide
theorem net_cidr_mask_32_32 : cidrMask 32 32 = some [255, 255, 255, 255] := by decide

def byteBits (b : Nat) : List Nat :=
  let v := b % 256
  [(v / 128) % 2, (v / 64) % 2, (v / 32) % 2, (v / 16) % 2,
   (v / 8) % 2, (v / 4) % 2, (v / 2) % 2, v % 2]

def flatByteBits : List Nat → List Nat
  | [] => []
  | b :: bs => byteBits b ++ flatByteBits bs

def maskSizeAux (seenZero : Bool) (ones : Nat) : List Nat → Option Nat
  | [] => some ones
  | x :: xs =>
      if x = 1 then
        if seenZero then none else maskSizeAux false (ones + 1) xs
      else maskSizeAux true ones xs

def netIpMaskSize (bs : List Nat) : Nat × Nat :=
  match maskSizeAux false 0 (flatByteBits bs) with
  | some ones => (ones, bs.length * 8)
  | none => (0, 0)

theorem net_ip_mask_size_empty : netIpMaskSize [] = (0, 0) := by decide
theorem net_ip_mask_size_ff : netIpMaskSize [255] = (8, 8) := by decide
theorem net_ip_mask_size_prefix : netIpMaskSize [255, 128] = (9, 16) := by decide
theorem net_ip_mask_size_zero_byte : netIpMaskSize [0] = (0, 8) := by decide
theorem net_ip_mask_size_noncontiguous : netIpMaskSize [240, 15] = (0, 0) := by decide
theorem net_ip_mask_size_prefix_zero : netIpMaskSize [255, 0, 255] = (0, 0) := by decide

theorem maskSizeAux_some_le (bits : List Nat) (seen : Bool) (ones : Nat) (n : Nat)
    (h : maskSizeAux seen ones bits = some n) : n ≤ ones + bits.length := by
  induction bits generalizing seen ones with
  | nil =>
      simp [maskSizeAux] at h
      subst h
      omega
  | cons x xs ih =>
      by_cases hx : x = 1
      · subst hx
        by_cases hs : seen = true
        · simp [maskSizeAux, hs] at h
        · have hsf : seen = false := by cases seen <;> simp_all
          simp [maskSizeAux, hsf] at h
          have hle := ih false (ones + 1) h
          simp only [List.length_cons] at hle ⊢
          omega
      · simp [maskSizeAux, hx] at h
        have hle := ih true ones h
        simp only [List.length_cons] at hle ⊢
        omega

theorem flatByteBits_length (bs : List Nat) :
    (flatByteBits bs).length = 8 * bs.length := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      have hb : (byteBits b).length = 8 := by unfold byteBits; simp
      change (byteBits b ++ flatByteBits rest).length = 8 * (rest.length + 1)
      rw [List.length_append, hb, ih]
      omega

theorem net_ip_mask_size_bounds (bs : List Nat) :
    netIpMaskSize bs = (0, 0) ∨
      ((netIpMaskSize bs).1 ≤ (netIpMaskSize bs).2 ∧
        (netIpMaskSize bs).2 = bs.length * 8) := by
  unfold netIpMaskSize
  cases hm : maskSizeAux false 0 (flatByteBits bs) with
  | none => exact Or.inl rfl
  | some o =>
      right
      have hle := maskSizeAux_some_le (flatByteBits bs) false 0 o hm
      have hlen := flatByteBits_length bs
      simp only
      constructor
      · omega
      · trivial

def udpBindNetwork (lower : Str) : Str :=
  let b := if containsChar 52 lower then lit "udp4" else lit "udp"
  if containsChar 54 lower then lit "udp6" else b

theorem net_udp_bind_network_both :
    udpBindNetwork (lit "udp46") = lit "udp6" := by decide

theorem net_udp_bind_network_cases :
    udpBindNetwork (lit "udp") = lit "udp" ∧
    udpBindNetwork (lit "udp4") = lit "udp4" ∧
    udpBindNetwork (lit "udp6") = lit "udp6" ∧
    udpBindNetwork (lit "tcp6") = lit "udp6" ∧
    udpBindNetwork (lit "tcp") = lit "udp" := by decide

def udpAnyText (bindNetwork : Str) : Str :=
  if bindNetwork == lit "udp6" then lit "[::]:0" else lit "0.0.0.0:0"

theorem net_udp_any_text : udpAnyText (lit "udp6") = lit "[::]:0" ∧
    udpAnyText (lit "udp4") = lit "0.0.0.0:0" := by decide

def tcpAddrZero (network : Str) : Str × Fam :=
  if containsChar 54 (lowerStr network) then (sUnspec6, .v6) else (sUnspec4, .v4)

theorem net_tcp_addr_zero_v6 :
    tcpAddrZero (lit "TCP6") = (sUnspec6, .v6) := by decide

theorem net_tcp_addr_zero_v4 :
    tcpAddrZero (lit "tcp") = (sUnspec4, .v4) ∧
    tcpAddrZero (lit "tcp4") = (sUnspec4, .v4) := by decide

def isUnixNetLower (s : Str) : Bool :=
  s == lit "unix" || s == lit "unixgram" || s == lit "unixpacket"

def resolveUnixAddr (network addr : Str) : Option (Str × Str) :=
  let l := lowerStr network
  if isUnixNetLower l then some (addr, l) else none

theorem net_resolve_unix_addr_accepts :
    resolveUnixAddr (lit "UNIX") (lit "/tmp/s") = some (lit "/tmp/s", lit "unix") ∧
    resolveUnixAddr (lit "unixgram") (lit "/tmp/g") = some (lit "/tmp/g", lit "unixgram") ∧
    resolveUnixAddr (lit "unixpacket") (lit "/tmp/p") = some (lit "/tmp/p", lit "unixpacket") := by
  decide

theorem net_resolve_unix_addr_rejects :
    resolveUnixAddr (lit "tcp") (lit "x") = none ∧
    resolveUnixAddr (lit "udp") (lit "x") = none ∧
    resolveUnixAddr [] (lit "x") = none := by decide

structure NetBuffers where
  chunks : List Str
  chunk_index : Nat
  chunk_offset : Nat
  deriving Repr

def buffersRemainingAux (off : Nat) : List Str → Nat
  | [] => 0
  | c :: cs => (if c.length > off then c.length - off else 0) + sumLen cs

def buffersReadTotalAux (off : Nat) : List Str → Nat
  | [] => 0
  | c :: cs => (if off < c.length then c.length - off else 0) + buffersReadTotalAux 0 cs

def buffersRemaining (b : NetBuffers) : Nat :=
  buffersRemainingAux b.chunk_offset (b.chunks.drop b.chunk_index)

def buffersAfterRead (b : NetBuffers) : NetBuffers :=
  { b with chunk_index := b.chunks.length, chunk_offset := 0 }

theorem buffersRemainingAux_zero : ∀ cs : List Str,
    buffersRemainingAux 0 cs = sumLen cs
  | [] => rfl
  | c :: cs => by
      change (if c.length > 0 then c.length - 0 else 0) + sumLen cs =
        c.length + sumLen cs
      by_cases hc : c.length > 0
      · have hsub : c.length - 0 = c.length := Nat.sub_zero _
        simp [hc, hsub]
      · have h0 : c.length = 0 := by omega
        simp [hc, h0]

theorem buffersReadTotalAux_eq (off : Nat) (cs : List Str) :
    buffersReadTotalAux off cs = buffersRemainingAux off cs := by
  induction cs generalizing off with
  | nil => rfl
  | cons c cs ih =>
      unfold buffersReadTotalAux buffersRemainingAux
      have hzero : buffersReadTotalAux 0 cs = sumLen cs := by
        rw [ih 0, buffersRemainingAux_zero]
      by_cases h1 : off < c.length
      · have h2 : c.length > off := h1
        simp [h1, h2, hzero]
      · have h2 : ¬ c.length > off := by omega
        have h1' : ¬ off < c.length := h1
        simp [h1', h2, hzero]

theorem net_buffers_remaining_new (cs : List Str) :
    buffersRemaining ⟨cs, 0, 0⟩ = sumLen cs := by
  unfold buffersRemaining
  simp [buffersRemainingAux_zero]

theorem net_buffers_read_total_eq_remaining (b : NetBuffers) :
    buffersReadTotalAux b.chunk_offset (b.chunks.drop b.chunk_index) =
      buffersRemaining b := by
  unfold buffersRemaining
  exact buffersReadTotalAux_eq b.chunk_offset _

theorem net_buffers_read_post_remaining_zero (b : NetBuffers) :
    buffersRemaining (buffersAfterRead b) = 0 := by
  unfold buffersRemaining buffersAfterRead
  simp [buffersRemainingAux]

def buffersWriteCountOk (pieceLen : Nat) (count : Int) : Bool :=
  decide (0 ≤ count ∧ count ≤ (pieceLen : Int))

theorem net_buffers_write_count_negative_rejected (pieceLen : Nat) (count : Int)
    (h : count < 0) : buffersWriteCountOk pieceLen count = false := by
  unfold buffersWriteCountOk
  have hnot : ¬ (0 ≤ count ∧ count ≤ (pieceLen : Int)) := by omega
  simp [hnot]

theorem net_buffers_write_count_oversized_rejected (pieceLen : Nat) (count : Int)
    (h : count > (pieceLen : Int)) : buffersWriteCountOk pieceLen count = false := by
  unfold buffersWriteCountOk
  have hnot : ¬ (0 ≤ count ∧ count ≤ (pieceLen : Int)) := by omega
  simp [hnot]

theorem net_buffers_write_count_valid_examples :
    buffersWriteCountOk 3 0 = true ∧
    buffersWriteCountOk 3 3 = true ∧
    buffersWriteCountOk 3 4 = false ∧
    buffersWriteCountOk 3 (-1) = false := by decide

def buffersWriteStep (idx off pieceLen count : Nat) : Nat × Nat :=
  if count < pieceLen then (idx, off + count) else (idx + 1, 0)

def buffersWriteChecked (idx off pieceLen : Nat) (count : Int) :
    Option (Nat × Nat) :=
  if buffersWriteCountOk pieceLen count then
    some (buffersWriteStep idx off pieceLen count.toNat)
  else none

theorem net_buffers_write_partial (idx off pieceLen count : Nat)
    (h : count < pieceLen) :
    buffersWriteStep idx off pieceLen count = (idx, off + count) := by
  unfold buffersWriteStep
  simp [h]

theorem net_buffers_write_full (idx off pieceLen count : Nat)
    (h : ¬ count < pieceLen) :
    buffersWriteStep idx off pieceLen count = (idx + 1, 0) := by
  unfold buffersWriteStep
  simp [h]

theorem net_buffers_write_invalid_count (idx off pieceLen : Nat) (count : Int)
    (h : count < 0 ∨ count > (pieceLen : Int)) :
    buffersWriteChecked idx off pieceLen count = none := by
  unfold buffersWriteChecked buffersWriteCountOk
  have hnot : ¬ (0 ≤ count ∧ count ≤ (pieceLen : Int)) := by omega
  simp [hnot]

inductive StreamGuard where
  | ok
  | closedError
  deriving DecidableEq

def tcpReadGuard (closed : Bool) : StreamGuard :=
  if closed then .closedError else .ok

theorem net_tcp_read_closed (closed : Bool) (h : closed = true) :
    tcpReadGuard closed = .closedError := by
  unfold tcpReadGuard
  simp [h]

theorem net_tcp_read_open (closed : Bool) (h : closed = false) :
    tcpReadGuard closed = .ok := by
  unfold tcpReadGuard
  simp [h]

-- ===========================================================================
-- 3. stdlib/platform/net/netconn.x
-- ===========================================================================

def netconnMatchesFamily (network : Str) (v6 : Bool) : Bool :=
  let lower := lowerStr network
  let has4 := containsChar 52 lower
  let has6 := containsChar 54 lower
  if has4 && has6 then true
  else if has4 then !v6
  else if has6 then v6
  else true

theorem netconn_matches_family_both (network : Str) (v6 : Bool)
    (h4 : containsChar 52 (lowerStr network) = true)
    (h6 : containsChar 54 (lowerStr network) = true) :
    netconnMatchesFamily network v6 = true := by
  unfold netconnMatchesFamily
  simp [h4, h6]

theorem netconn_matches_family_four_only (network : Str) (v6 : Bool)
    (h4 : containsChar 52 (lowerStr network) = true)
    (h6 : containsChar 54 (lowerStr network) = false) :
    netconnMatchesFamily network v6 = !v6 := by
  unfold netconnMatchesFamily
  simp [h4, h6]

theorem netconn_matches_family_six (network : Str) (v6 : Bool)
    (h4 : containsChar 52 (lowerStr network) = false)
    (h6 : containsChar 54 (lowerStr network) = true) :
    netconnMatchesFamily network v6 = v6 := by
  unfold netconnMatchesFamily
  simp [h4, h6]

theorem netconn_matches_family_neither (network : Str) (v6 : Bool)
    (h4 : containsChar 52 (lowerStr network) = false)
    (h6 : containsChar 54 (lowerStr network) = false) :
    netconnMatchesFamily network v6 = true := by
  unfold netconnMatchesFamily
  simp [h4, h6]

theorem netconn_matches_family_examples :
    netconnMatchesFamily (lit "tcp4") false = true ∧
    netconnMatchesFamily (lit "tcp4") true = false ∧
    netconnMatchesFamily (lit "tcp6") true = true ∧
    netconnMatchesFamily (lit "tcp6") false = false ∧
    netconnMatchesFamily (lit "tcp") true = true ∧
    netconnMatchesFamily (lit "tcp") false = true ∧
    netconnMatchesFamily (lit "tcp46") true = true ∧
    netconnMatchesFamily (lit "tcp46") false = true := by decide

def netconnSecondsCeil (ns : Nat) : Nat :=
  if ns = 0 then 0
  else
    let sec := (ns + 999999999) / 1000000000
    if sec < 1 then 1 else sec

theorem netconn_seconds_ceil_zero : netconnSecondsCeil 0 = 0 := rfl

theorem netconn_seconds_ceil_positive (ns : Nat) (h : ns > 0) :
    1 ≤ netconnSecondsCeil ns := by
  unfold netconnSecondsCeil
  have hne : ns ≠ 0 := by omega
  simp [hne]
  split <;> omega

theorem netconn_seconds_ceil_mono {a b : Nat} (h : a ≤ b) :
    netconnSecondsCeil a ≤ netconnSecondsCeil b := by
  unfold netconnSecondsCeil
  by_cases ha : a = 0
  · subst ha
    simp
  · have hb : b ≠ 0 := by omega
    have hdiv : (a + 999999999) / 1000000000 ≤ (b + 999999999) / 1000000000 :=
      Nat.div_le_div_right (Nat.add_le_add_right h 999999999)
    simp only [ha, hb, if_false]
    split <;> split <;> omega

theorem netconn_seconds_ceil_examples :
    netconnSecondsCeil 1000000000 = 1 ∧
    netconnSecondsCeil 1000000001 = 2 ∧
    netconnSecondsCeil 999999999 = 1 ∧
    netconnSecondsCeil 2000000000 = 2 := by decide

def netconnResolveParsed (network host : Str) (parsed : Option Bool) : List (Str × Fam) :=
  if host = [] then
    if containsChar 54 (lowerStr network) then [(sUnspec6, .v6)]
    else [(sUnspec4, .v4)]
  else
    match parsed with
    | some ipV6 =>
        if netconnMatchesFamily network ipV6 then
          [(host, if ipV6 then .v6 else .v4)]
        else []
    | none => []

theorem netconn_resolve_empty_host (network : Str) :
    netconnResolveParsed network [] none =
      (if containsChar 54 (lowerStr network) then [(sUnspec6, .v6)]
       else [(sUnspec4, .v4)]) := by
  unfold netconnResolveParsed
  simp

theorem netconn_resolve_empty_host_examples :
    netconnResolveParsed (lit "tcp6") [] none = [(sUnspec6, .v6)] ∧
    netconnResolveParsed (lit "tcp") [] none = [(sUnspec4, .v4)] := by decide

theorem netconn_resolve_literal_family_filter :
    netconnResolveParsed (lit "tcp4") (lit "1.2.3.4") (some false) =
      [(lit "1.2.3.4", .v4)] ∧
    netconnResolveParsed (lit "tcp6") (lit "1.2.3.4") (some false) = [] ∧
    netconnResolveParsed (lit "tcp6") (lit "::1") (some true) =
      [(lit "::1", .v6)] := by decide

def netconnFamilyName (v6 : Bool) : Str :=
  if v6 then lit "inet6" else lit "inet"

theorem netconn_family_name_examples :
    netconnFamilyName true = lit "inet6" ∧ netconnFamilyName false = lit "inet" := by decide

structure IpAddr where
  text : Str
  family : Fam
  deriving DecidableEq, Repr

structure SockAddr where
  ip : IpAddr
  port : Nat
  deriving DecidableEq, Repr

structure UdpAddr where
  ip : IpAddr
  port : Nat
  zone : Str
  deriving DecidableEq, Repr

def sockToUdp (a : SockAddr) : UdpAddr :=
  { ip := a.ip, port := a.port, zone := [] }

def udpToSock (u : UdpAddr) : SockAddr :=
  { ip := u.ip, port := u.port }

theorem netconn_sock_udp_roundtrip (a : SockAddr) :
    udpToSock (sockToUdp a) = a := by
  cases a
  rfl

theorem netconn_udp_sock_roundtrip_zone_empty (u : UdpAddr) (h : u.zone = []) :
    sockToUdp (udpToSock u) = u := by
  cases u with
  | mk ip port zone =>
      simp only at h
      simp [sockToUdp, udpToSock, h]

theorem netconn_udp_sock_roundtrip_drops_zone (u : UdpAddr) :
    sockToUdp (udpToSock u) = { u with zone := [] } := by
  cases u
  rfl

def netconnKeepAliveConfigured (enable : Bool) (idle interval : Int) (count : Int) : Bool :=
  enable || idle != 0 || interval != 0 || count != 0

theorem netconn_keepalive_configured_iff (enable : Bool) (idle interval count : Int) :
    netconnKeepAliveConfigured enable idle interval count = true ↔
      enable = true ∨ idle ≠ 0 ∨ interval ≠ 0 ∨ count ≠ 0 := by
  unfold netconnKeepAliveConfigured
  simp [bne, or_assoc]

theorem netconn_keepalive_configured_zero (enable : Bool) :
    netconnKeepAliveConfigured enable 0 0 0 = enable := by
  unfold netconnKeepAliveConfigured
  cases enable <;> rfl

inductive KeepAliveAction where
  | disable
  | enable (seconds : Nat)
  deriving DecidableEq, Repr

def netconnLegacyKeepAlive (keepNs : Int) : KeepAliveAction :=
  if keepNs < 0 then .disable
  else if keepNs = 0 then .enable 15
  else .enable (max 1 ((keepNs.toNat + 999999999) / 1000000000))

theorem netconn_legacy_keepalive_negative (keepNs : Int) (h : keepNs < 0) :
    netconnLegacyKeepAlive keepNs = .disable := by
  unfold netconnLegacyKeepAlive
  simp [h]

theorem netconn_legacy_keepalive_zero :
    netconnLegacyKeepAlive 0 = .enable 15 := by decide

theorem netconn_legacy_keepalive_positive (keepNs : Int) (h : keepNs > 0) :
    ∃ s, netconnLegacyKeepAlive keepNs = .enable s ∧ 1 ≤ s := by
  unfold netconnLegacyKeepAlive
  have hlt : ¬ keepNs < 0 := by omega
  have hne : ¬ keepNs = 0 := by omega
  simp [hlt, hne]
  omega

theorem netconn_legacy_keepalive_examples :
    netconnLegacyKeepAlive 1000000000 = .enable 1 ∧
    netconnLegacyKeepAlive 1000000001 = .enable 2 := by decide

inductive ConnOutcome where
  | ok
  | errClosed
  | errInvalid
  | errWriteConnected
  deriving DecidableEq, Repr

def netconnTcpReadOutcome (closed : Bool) (maxBytes : Int) : ConnOutcome :=
  if closed then .errClosed else if maxBytes < 0 then .errInvalid else .ok

def netconnUdpWriteOutcome (closed connected : Bool) : ConnOutcome :=
  if closed then .errClosed else if !connected then .errInvalid else .ok

def netconnUdpWriteToOutcome (closed connected : Bool) : ConnOutcome :=
  if closed then .errClosed else if connected then .errWriteConnected else .ok

theorem netconn_tcp_read_closed_precedence (maxBytes : Int) :
    netconnTcpReadOutcome true maxBytes = .errClosed := by
  unfold netconnTcpReadOutcome
  simp

theorem netconn_tcp_read_negative_rejected (maxBytes : Int) (h : maxBytes < 0) :
    netconnTcpReadOutcome false maxBytes = .errInvalid := by
  unfold netconnTcpReadOutcome
  simp [h]

theorem netconn_tcp_read_open_nonneg_ok (maxBytes : Int) (h : ¬ maxBytes < 0) :
    netconnTcpReadOutcome false maxBytes = .ok := by
  unfold netconnTcpReadOutcome
  simp [h]

theorem netconn_udp_write_state_laws :
    netconnUdpWriteOutcome true true = .errClosed ∧
    netconnUdpWriteOutcome false false = .errInvalid ∧
    netconnUdpWriteOutcome false true = .ok := by decide

theorem netconn_udp_write_to_state_laws :
    netconnUdpWriteToOutcome true false = .errClosed ∧
    netconnUdpWriteToOutcome false true = .errWriteConnected ∧
    netconnUdpWriteToOutcome false false = .ok := by decide

-- ===========================================================================
-- 4. stdlib/platform/net/netext.x
-- ===========================================================================

def netextParseInt (text : Str) : Int :=
  match parseIntStr text with
  | some n => n
  | none => 0

theorem netext_parse_int_matches_parser (text : Str) (n : Int)
    (h : parseIntStr text = some n) : netextParseInt text = n := by
  unfold netextParseInt
  rw [h]

theorem netext_parse_int_fallback (text : Str) (h : parseIntStr text = none) :
    netextParseInt text = 0 := by
  unfold netextParseInt
  rw [h]

theorem netext_parse_int_examples :
    netextParseInt (lit "42") = 42 ∧
    netextParseInt (lit "-7") = -7 ∧
    netextParseInt (lit "+9") = 9 ∧
    netextParseInt (lit "0") = 0 ∧
    netextParseInt (lit " 12") = 0 ∧
    netextParseInt (lit "12x") = 0 ∧
    netextParseInt (lit "") = 0 := by decide

theorem splitOnAux_no_sep (sep : Nat) (s cur : Str)
    (h : ∀ c ∈ s, c ≠ sep) :
    splitOnAux sep s cur = [cur.reverse ++ s] := by
  induction s generalizing cur with
  | nil => simp [splitOnAux]
  | cons c cs ih =>
      have hc : c ≠ sep := h c (by simp)
      have hbeq : (c == sep) = false := by
        cases hb : (c == sep) with
        | false => rfl
        | true => exact absurd (beq_iff_eq.mp hb) hc
      have hcs : ∀ x ∈ cs, x ≠ sep := fun x hx => h x (by simp [hx])
      unfold splitOnAux
      simp only [hbeq, Bool.false_eq_true, if_false]
      rw [ih (c :: cur) hcs]
      simp [List.reverse_cons, List.append_assoc]

theorem splitOn_no_sep (sep : Nat) (s : Str)
    (h : ∀ c ∈ s, c ≠ sep) : splitOn sep s = [s] := by
  unfold splitOn
  rw [splitOnAux_no_sep sep s [] h]
  simp

structure NetExtMX where
  preference : Int
  host : Str
  deriving DecidableEq, Repr

structure NetExtSRV where
  priority : Int
  weight : Int
  port : Int
  target : Str
  deriving DecidableEq, Repr

def netextMxOfLine (line : Str) : Option NetExtMX :=
  match splitOn cPipe line with
  | p0 :: p1 :: _ => some { preference := netextParseInt p0, host := p1 }
  | _ => none

def netextSrvOfLine (line : Str) : Option NetExtSRV :=
  match splitOn cPipe line with
  | p0 :: p1 :: p2 :: p3 :: _ =>
      some { priority := netextParseInt p0, weight := netextParseInt p1,
             port := netextParseInt p2, target := p3 }
  | _ => none

def netextMapSome {α β : Type} (f : α → Option β) : List α → List β
  | [] => []
  | x :: xs =>
      match f x with
      | some y => y :: netextMapSome f xs
      | none => netextMapSome f xs

theorem netext_map_some_length_le {α β : Type} (f : α → Option β) (xs : List α) :
    (netextMapSome f xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [netextMapSome]
  | cons x xs ih =>
      unfold netextMapSome
      split <;> simp <;> omega

theorem netext_mx_line_without_pipe (line : Str)
    (h : ∀ c ∈ line, c ≠ cPipe) : netextMxOfLine line = none := by
  unfold netextMxOfLine
  rw [splitOn_no_sep cPipe line h]

theorem netext_mx_of_line_examples :
    netextMxOfLine (lit "10|mail.example.com") =
      some { preference := 10, host := lit "mail.example.com" } ∧
    netextMxOfLine (lit "bad|host") =
      some { preference := 0, host := lit "host" } ∧
    netextMxOfLine (lit "garbage") = none ∧
    netextMxOfLine (lit "10|") =
      some { preference := 10, host := [] } := by decide

theorem netext_srv_of_line_examples :
    netextSrvOfLine (lit "10|20|443|svc.example.com") =
      some { priority := 10, weight := 20, port := 443, target := lit "svc.example.com" } ∧
    netextSrvOfLine (lit "1|2|3|target|extra") =
      some { priority := 1, weight := 2, port := 3, target := lit "target" } ∧
    netextSrvOfLine (lit "1|2|3") = none ∧
    netextSrvOfLine (lit "x|y|z|t") =
      some { priority := 0, weight := 0, port := 0, target := lit "t" } := by decide

def netextIfaceMtu (parts : List Str) : Int :=
  match parts.drop 8 with
  | p8 :: _ => netextParseInt p8
  | [] => 0

theorem netext_iface_mtu_fallback :
    netextIfaceMtu [] = 0 ∧
    netextIfaceMtu (List.replicate 8 []) = 0 ∧
    netextIfaceMtu (List.replicate 8 [] ++ [lit "1500"]) = 1500 ∧
    netextIfaceMtu (List.replicate 8 [] ++ [lit "1500", lit "x"]) = 1500 := by decide

def netextIfaceLineParts (line : Str) : Option (List Str) :=
  let parts := splitOn cPipe line
  if parts.length >= 8 then some parts else none

theorem netext_iface_line_rejects_short :
    netextIfaceLineParts (lit "eth0|1|2|ipv4|a|b|c") = none ∧
    netextIfaceLineParts (lit "eth0|1|2|ipv4|a|b|c|d") =
      some [lit "eth0", lit "1", lit "2", lit "ipv4", lit "a", lit "b", lit "c", lit "d"] := by
  decide

-- ===========================================================================
-- 5. stdlib/platform/net/netfile.x
-- ===========================================================================

inductive ConnKind where
  | tcp
  | udp
  | unix
  | ip
  deriving DecidableEq, Repr

def netfileConnKind (socketType : Nat) (isUnix : Bool) : Option ConnKind :=
  if socketType = 1 then
    if isUnix then some .unix else some .tcp
  else if socketType = 5 then
    if isUnix then some .unix else none
  else if socketType = 2 then
    if isUnix then some .unix else some .udp
  else if socketType = 3 then
    if isUnix then none else some .ip
  else none

theorem netfile_conn_kind_accept_table :
    netfileConnKind 1 true = some .unix ∧
    netfileConnKind 1 false = some .tcp ∧
    netfileConnKind 5 true = some .unix ∧
    netfileConnKind 2 true = some .unix ∧
    netfileConnKind 2 false = some .udp ∧
    netfileConnKind 3 false = some .ip := by decide

theorem netfile_conn_kind_reject_table :
    netfileConnKind 5 false = none ∧
    netfileConnKind 3 true = none ∧
    netfileConnKind 0 false = none ∧
    netfileConnKind 4 true = none ∧
    netfileConnKind 99 false = none := by decide

def netfileListenerKind (socketType : Nat) (isUnix : Bool) : Option ConnKind :=
  if socketType = 1 ∨ socketType = 5 then
    if isUnix then some .unix
    else if socketType = 1 then some .tcp
    else none
  else none

theorem netfile_listener_kind_table :
    netfileListenerKind 1 true = some .unix ∧
    netfileListenerKind 5 true = some .unix ∧
    netfileListenerKind 1 false = some .tcp ∧
    netfileListenerKind 5 false = none ∧
    netfileListenerKind 2 true = none ∧
    netfileListenerKind 2 false = none := by decide

def netfilePacketKind (socketType : Nat) (isUnix : Bool) : Option ConnKind :=
  if socketType ≠ 2 then none
  else if isUnix then some .unix
  else some .udp

theorem netfile_packet_kind_table :
    netfilePacketKind 2 true = some .unix ∧
    netfilePacketKind 2 false = some .udp ∧
    netfilePacketKind 1 true = none ∧
    netfilePacketKind 3 false = none ∧
    netfilePacketKind 5 true = none := by decide

def netfileUnixRemoteName (connected : Bool) (peer : Option Str) : Str :=
  match connected, peer with
  | true, some p => p
  | _, _ => []

theorem netfile_unix_remote_connected (p : Str) :
    netfileUnixRemoteName true (some p) = p := rfl

theorem netfile_unix_remote_disconnected_or_error :
    netfileUnixRemoteName false (some (lit "/x")) = [] ∧
    netfileUnixRemoteName true none = [] ∧
    netfileUnixRemoteName false none = [] := by decide

-- ===========================================================================
-- 6. stdlib/platform/net/netfinal.x
-- ===========================================================================

def deadlineFromMs (now ms : Int) : Int :=
  if ms ≤ 0 then 0
  else if ms * 1000000 < 0 then 0
  else now + ms * 1000000

theorem netfinal_deadline_from_ms_nonpos (now ms : Int) (h : ms ≤ 0) :
    deadlineFromMs now ms = 0 := by
  unfold deadlineFromMs
  simp [h]

theorem netfinal_deadline_from_ms_pos (now ms : Int) (h : ms > 0) :
    deadlineFromMs now ms = now + ms * 1000000 := by
  unfold deadlineFromMs
  have h1 : ¬ ms ≤ 0 := by omega
  have h2 : ¬ ms * 1000000 < 0 := by omega
  simp [h1, h2]

theorem netfinal_deadline_from_ms_mono (now a b : Int) (hnow : 0 ≤ now)
    (h : a ≤ b) :
    deadlineFromMs now a ≤ deadlineFromMs now b := by
  unfold deadlineFromMs
  by_cases ha : a ≤ 0 <;> by_cases hb : b ≤ 0
  · simp [ha, hb]
  · simp [ha]
    by_cases hprod : b * 1000000 < 0
    · simp [hprod]
    · simp [hprod]; omega
  · omega
  · have hb' : ¬ b ≤ 0 := hb
    by_cases hpa : a * 1000000 < 0
    · have hnot : now + b * 1000000 ≥ 0 := by
        have : b * 1000000 ≥ 0 := by omega
        omega
      simp [ha, hpa]
      split <;> omega
    · have hpb : ¬ b * 1000000 < 0 := by omega
      simp [ha, hb', hpa, hpb]; omega

def deadlineRemainingMs (now deadline : Int) : Int :=
  if deadline ≤ 0 then 0
  else if now ≥ deadline then -1
  else (deadline - now + 999999) / 1000000

theorem netfinal_deadline_remaining_nonpos (now deadline : Int) (h : deadline ≤ 0) :
    deadlineRemainingMs now deadline = 0 := by
  unfold deadlineRemainingMs
  simp [h]

theorem netfinal_deadline_remaining_expired (now deadline : Int)
    (hpos : deadline > 0) (hnow : now ≥ deadline) :
    deadlineRemainingMs now deadline = -1 := by
  unfold deadlineRemainingMs
  have h1 : ¬ deadline ≤ 0 := by omega
  simp [h1, hnow]

theorem netfinal_deadline_remaining_future_pos (now deadline : Int)
    (hpos : deadline > 0) (hnow : now < deadline) :
    0 < deadlineRemainingMs now deadline := by
  unfold deadlineRemainingMs
  have h1 : ¬ deadline ≤ 0 := by omega
  have h2 : ¬ now ≥ deadline := by omega
  simp [h1, h2]
  omega

theorem netfinal_deadline_remaining_examples :
    deadlineRemainingMs 1000 1000 = -1 ∧
    deadlineRemainingMs 1000 2000 = 1 ∧
    deadlineRemainingMs 1000 1000000 = 1 ∧
    deadlineRemainingMs 0 1000001 = 2 ∧
    deadlineRemainingMs 0 0 = 0 ∧
    deadlineRemainingMs 500 0 = 0 := by decide

def imin (a b : Int) : Int := if a ≤ b then a else b

theorem imin_comm (a b : Int) : imin a b = imin b a := by
  unfold imin
  by_cases h1 : a ≤ b <;> by_cases h2 : b ≤ a
  · have : a = b := by omega
    subst this; rfl
  · simp [h1, h2]
  · simp [h1, h2]
  · simp [h1, h2]; omega

def minPos (a b : Int) : Int :=
  if a = 0 then b
  else if b = 0 then a
  else imin a b

theorem netfinal_min_pos_comm (a b : Int) : minPos a b = minPos b a := by
  unfold minPos
  by_cases ha : a = 0 <;> by_cases hb : b = 0
  · subst ha; subst hb; simp
  · subst ha; simp [hb]
  · subst hb; simp [ha]
  · simp [ha, hb, imin_comm]

theorem netfinal_min_pos_zero_iff (a b : Int) (ha : 0 ≤ a) (hb : 0 ≤ b) :
    minPos a b = 0 ↔ a = 0 ∧ b = 0 := by
  by_cases h1 : a = 0
  · subst a
    unfold minPos
    simp
  · by_cases h2 : b = 0
    · subst b
      unfold minPos
      simp [h1]
    · have hposA : 0 < a := by omega
      have hposB : 0 < b := by omega
      by_cases hab : a ≤ b
      · have hres : minPos a b = a := by unfold minPos; simp [h1, h2, hab, imin]
        rw [hres]
        constructor
        · intro h; omega
        · intro h; exact absurd h.1 h1
      · have hres : minPos a b = b := by
          unfold minPos
          have hba : ¬ a ≤ b := hab
          simp [h1, h2, hba, imin]
        rw [hres]
        constructor
        · intro h; omega
        · intro h; exact absurd h.2 h2

theorem netfinal_min_pos_pos_le_left (a b : Int) (ha : 0 < a) (hb : 0 ≤ b) :
    minPos a b ≤ a := by
  unfold minPos
  by_cases h1 : a = 0
  · omega
  · by_cases h2 : b = 0
    · subst b; simp [h1]
    · by_cases hab : a ≤ b
      · simp [h1, h2, hab, imin]
      · have hba : b ≤ a := by omega
        show (if a = 0 then b else if b = 0 then a else if a ≤ b then a else b) ≤ a
        simp [h1, h2, hab]
        omega

def normDeadline : Option Int → Int
  | none => 0
  | some d => if d > 0 then d else 0

def netfinalMinDeadline (d t c : Option Int) : Int :=
  minPos (minPos (normDeadline d) (normDeadline t)) (normDeadline c)

theorem netfinal_min_deadline_none : netfinalMinDeadline none none none = 0 := by decide

theorem netfinal_min_deadline_single (d : Int) (h : d > 0) :
    netfinalMinDeadline (some d) none none = d := by
  unfold netfinalMinDeadline normDeadline minPos
  have h1 : ¬ d ≤ 0 := by omega
  have h2 : d ≠ 0 := by omega
  simp [h1, h2]

def deadlineExpiredB (deadline now : Int) : Bool :=
  decide (deadline > 0 ∧ now ≥ deadline)

def dialerCanceled (hook : Option Bool) (deadline now : Int) : Bool :=
  match hook with
  | some true => true
  | _ => deadlineExpiredB deadline now

theorem netfinal_dialer_canceled_hook_true (deadline now : Int) :
    dialerCanceled (some true) deadline now = true := rfl

theorem netfinal_dialer_canceled_deadline (hook : Option Bool) (deadline now : Int)
    (h : hook ≠ some true) :
    dialerCanceled hook deadline now = true ↔ deadline > 0 ∧ now ≥ deadline := by
  unfold dialerCanceled deadlineExpiredB
  cases hook with
  | none => simp
  | some b =>
      cases b
      · simp
      · exact absurd rfl h

theorem netfinal_dialer_canceled_no_deadline (hook : Option Bool) (deadline now : Int)
    (h : hook ≠ some true) (hd : deadline ≤ 0) :
    dialerCanceled hook deadline now = false := by
  have hiff := netfinal_dialer_canceled_deadline hook deadline now h
  have hnot : ¬ (deadline > 0 ∧ now ≥ deadline) := by omega
  cases hb : dialerCanceled hook deadline now with
  | false => rfl
  | true => exact absurd (hiff.mp hb) hnot

inductive ControlOutcome where
  | ok
  | errFirst
  | errSecond
  deriving DecidableEq, Repr

def applyControlOutcome (first second : Option Bool) : ControlOutcome :=
  match first with
  | some false => .errFirst
  | _ =>
      match second with
      | some false => .errSecond
      | _ => .ok

theorem netfinal_apply_control_first_error_wins (second : Option Bool) :
    applyControlOutcome (some false) second = .errFirst := rfl

theorem netfinal_apply_control_second_error (first : Option Bool)
    (h : first ≠ some false) :
    applyControlOutcome first (some false) = .errSecond := by
  cases first with
  | none => rfl
  | some b =>
      cases b
      · exact absurd rfl h
      · rfl

theorem netfinal_apply_control_ok_cases :
    applyControlOutcome none none = .ok ∧
    applyControlOutcome (some true) none = .ok ∧
    applyControlOutcome none (some true) = .ok ∧
    applyControlOutcome (some true) (some true) = .ok := by decide

structure PipeReadState where
  remaining : Nat
  offset : Nat
  pending : Bool
  readerClosed : Bool
  writerClosed : Bool
  deriving DecidableEq, Repr

inductive PipeReadResult where
  | errClosed
  | eof
  | data (n : Nat)
  | wait
  deriving DecidableEq, Repr

def pipeReadStep (maxBytes : Nat) (st : PipeReadState) :
    PipeReadResult × PipeReadState :=
  if st.readerClosed then (.errClosed, st)
  else if st.remaining > 0 then
    let take := min maxBytes st.remaining
    let rem := st.remaining - take
    let st' := { st with offset := st.offset + take, remaining := rem,
                          pending := if rem = 0 then false else st.pending }
    (.data take, st')
  else if st.writerClosed then (.eof, st)
  else (.wait, st)

def pipeReadSizeGuard (maxBytes : Int) : Bool := maxBytes > 0

theorem netfinal_pipe_read_size_nonpositive (n : Int) (h : n ≤ 0) :
    pipeReadSizeGuard n = false := by
  unfold pipeReadSizeGuard
  have : ¬ n > 0 := by omega
  simp [this]

theorem netfinal_pipe_read_closed (maxBytes : Nat) (st : PipeReadState)
    (h : st.readerClosed = true) :
    pipeReadStep maxBytes st = (.errClosed, st) := by
  unfold pipeReadStep
  simp [h]

theorem netfinal_pipe_read_data (maxBytes : Nat) (st : PipeReadState)
    (hcl : st.readerClosed = false) (hrem : st.remaining > 0) :
    (pipeReadStep maxBytes st).1 = .data (min maxBytes st.remaining) ∧
      (pipeReadStep maxBytes st).2.remaining = st.remaining - min maxBytes st.remaining ∧
      (pipeReadStep maxBytes st).2.offset = st.offset + min maxBytes st.remaining ∧
      (pipeReadStep maxBytes st).2.readerClosed = st.readerClosed ∧
      (pipeReadStep maxBytes st).2.writerClosed = st.writerClosed ∧
      (st.remaining - min maxBytes st.remaining = 0 →
        (pipeReadStep maxBytes st).2.pending = false) := by
  unfold pipeReadStep
  have hcl' : ¬ st.readerClosed = true := by simp [hcl]
  simp only [hcl', if_false, hrem, if_true]
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_⟩
  intro hz
  simp [hz]

theorem netfinal_pipe_read_eof (maxBytes : Nat) (st : PipeReadState)
    (hcl : st.readerClosed = false) (hrem : st.remaining = 0)
    (hwr : st.writerClosed = true) :
    pipeReadStep maxBytes st = (.eof, st) := by
  unfold pipeReadStep
  simp [hcl, hrem, hwr]

theorem netfinal_pipe_read_wait (maxBytes : Nat) (st : PipeReadState)
    (hcl : st.readerClosed = false) (hrem : st.remaining = 0)
    (hwr : st.writerClosed = false) :
    pipeReadStep maxBytes st = (.wait, st) := by
  unfold pipeReadStep
  simp [hcl, hrem, hwr]

structure PipeDeadlines where
  readD : Int
  writeD : Int
  deriving DecidableEq, Repr

def setPipeDeadline (now ms : Int) (d : PipeDeadlines) : PipeDeadlines :=
  let v := deadlineFromMs now ms
  { readD := v, writeD := v }

def setPipeReadDeadline (now ms : Int) (d : PipeDeadlines) : PipeDeadlines :=
  { d with readD := deadlineFromMs now ms }

def setPipeWriteDeadline (now ms : Int) (d : PipeDeadlines) : PipeDeadlines :=
  { d with writeD := deadlineFromMs now ms }

theorem netfinal_pipe_set_deadline_both (now ms : Int) (d : PipeDeadlines) :
    (setPipeDeadline now ms d).readD = deadlineFromMs now ms ∧
    (setPipeDeadline now ms d).writeD = deadlineFromMs now ms := by
  simp [setPipeDeadline]

theorem netfinal_pipe_set_read_preserves_write (now ms : Int) (d : PipeDeadlines) :
    (setPipeReadDeadline now ms d).readD = deadlineFromMs now ms ∧
    (setPipeReadDeadline now ms d).writeD = d.writeD := by
  simp [setPipeReadDeadline]

theorem netfinal_pipe_set_write_preserves_read (now ms : Int) (d : PipeDeadlines) :
    (setPipeWriteDeadline now ms d).writeD = deadlineFromMs now ms ∧
    (setPipeWriteDeadline now ms d).readD = d.readD := by
  simp [setPipeWriteDeadline]

structure PipeCloseState where
  outWriterClosed : Bool
  outActive : Bool
  outRemaining : Nat
  inReaderClosed : Bool
  deriving DecidableEq, Repr

def pipeCloseState (st : PipeCloseState) : PipeCloseState :=
  { outWriterClosed := true
    outActive := if st.outRemaining > 0 then false else st.outActive
    outRemaining := st.outRemaining
    inReaderClosed := true }

theorem netfinal_pipe_close_flags (st : PipeCloseState) :
    (pipeCloseState st).outWriterClosed = true ∧
    (pipeCloseState st).inReaderClosed = true ∧
    (pipeCloseState st).outRemaining = st.outRemaining ∧
    (st.outRemaining > 0 → (pipeCloseState st).outActive = false) := by
  unfold pipeCloseState
  by_cases h : st.outRemaining > 0 <;> simp [h]

inductive McastErr where
  | ok
  | unsupportedNet
  | notMulticast
  | ipv6WithUdp4
  | ipv4WithUdp6
  deriving DecidableEq, Repr

def netfinalMcastCheck (network : Str) (isMulticast groupV6 : Bool) : McastErr :=
  let lower := lowerStr network
  if lower != lit "udp" && lower != lit "udp4" && lower != lit "udp6" then
    .unsupportedNet
  else if !isMulticast then
    .notMulticast
  else if lower == lit "udp4" && groupV6 then
    .ipv6WithUdp4
  else if lower == lit "udp6" && !groupV6 then
    .ipv4WithUdp6
  else .ok

def mcastBindNetwork (groupV6 : Bool) : Str :=
  if groupV6 then lit "udp6" else lit "udp4"

def mcastBindHost (groupV6 : Bool) : Str :=
  if groupV6 then lit "::" else lit "0.0.0.0"

theorem netfinal_mcast_network_precedence :
    netfinalMcastCheck (lit "tcp") false false = .unsupportedNet := by decide

theorem netfinal_mcast_rejects :
    netfinalMcastCheck (lit "udp") false false = .notMulticast ∧
    netfinalMcastCheck (lit "udp4") true true = .ipv6WithUdp4 ∧
    netfinalMcastCheck (lit "UDP6") true false = .ipv4WithUdp6 := by decide

theorem netfinal_mcast_accepts :
    netfinalMcastCheck (lit "udp") true true = .ok ∧
    netfinalMcastCheck (lit "udp") true false = .ok ∧
    netfinalMcastCheck (lit "udp4") true false = .ok ∧
    netfinalMcastCheck (lit "udp6") true true = .ok := by decide

theorem netfinal_mcast_bind_selection :
    mcastBindNetwork true = lit "udp6" ∧
    mcastBindNetwork false = lit "udp4" ∧
    mcastBindHost true = lit "::" ∧
    mcastBindHost false = lit "0.0.0.0" := by decide

inductive LocalKind where
  | tcp
  | udp
  | ip
  | unix
  deriving DecidableEq, Repr

inductive LocalCheck where
  | ok
  | errMismatch
  | errUnsupported
  deriving DecidableEq, Repr

def dialLocalCheck (kind : LocalKind) (remoteV6 localV6 : Bool) : LocalCheck :=
  match kind with
  | .tcp => if remoteV6 == localV6 then .ok else .errMismatch
  | _ => .errUnsupported

theorem netfinal_dial_local_family_ok_iff (remoteV6 localV6 : Bool) :
    dialLocalCheck .tcp remoteV6 localV6 = .ok ↔ remoteV6 = localV6 := by
  unfold dialLocalCheck
  by_cases h : (remoteV6 == localV6) = true
  · simp [h, beq_iff_eq.mp h]
  · have hf : (remoteV6 == localV6) = false := by cases hb : (remoteV6 == localV6) <;> simp_all
    have hne : remoteV6 ≠ localV6 := fun he => h (beq_iff_eq.mpr he)
    simp [hf, hne]

theorem netfinal_dial_local_family_mismatch :
    dialLocalCheck .tcp true false = .errMismatch ∧
    dialLocalCheck .tcp false true = .errMismatch := by decide

theorem netfinal_dial_local_non_tcp_unsupported (kind : LocalKind)
    (h : kind ≠ .tcp) (remoteV6 localV6 : Bool) :
    dialLocalCheck kind remoteV6 localV6 = .errUnsupported := by
  cases kind <;> simp_all [dialLocalCheck]

-- ===========================================================================
-- 7. stdlib/platform/net/netif.x
-- ===========================================================================

def replaceChar (src dst : Nat) : Str → Str
  | [] => []
  | c :: cs => (if c == src then dst else c) :: replaceChar src dst cs

def insertColonsAux (idx : Nat) : Str → Str
  | [] => []
  | c :: cs =>
      (if idx > 0 && idx % 2 == 0 then [cColon] else []) ++
        (c :: insertColonsAux (idx + 1) cs)

def netifNormalizeMac (s : Str) : Str :=
  let t := trimStr s
  if t = [] then []
  else
    let n := replaceChar cMinus cColon t
    let n := if (!containsChar cColon n) && n.length == 12 && allOf isHexDigit n then
               insertColonsAux 0 n
             else n
    match parseMac n with
    | some hw => hw
    | none => lowerStr t

theorem netif_normalize_mac_empty :
    netifNormalizeMac [] = [] ∧ netifNormalizeMac (lit "  \t ") = [] := by decide

theorem netif_normalize_mac_colon_and_dash :
    netifNormalizeMac (lit "AA:BB:CC:DD:EE:FF") = lit "aa:bb:cc:dd:ee:ff" ∧
    netifNormalizeMac (lit "AA-BB-CC-DD-EE-FF") = lit "aa:bb:cc:dd:ee:ff" := by decide

theorem netif_normalize_mac_bare_twelve :
    netifNormalizeMac (lit "AABBCCDDEEFF") = lit "aa:bb:cc:dd:ee:ff" := by decide

theorem netif_normalize_mac_trims :
    netifNormalizeMac (lit " 00:11:22:33:44:55 ") = lit "00:11:22:33:44:55" := by decide

theorem netif_normalize_mac_invalid_fallback :
    netifNormalizeMac (lit "AA:ZZ:CC:DD:EE:FF") = lit "aa:zz:cc:dd:ee:ff" ∧
    netifNormalizeMac (lit "XYZ") = lit "xyz" := by decide

theorem netif_normalize_mac_rejects_invalid_bare :
    netifNormalizeMac (lit "zzzzzzzzzzzz") = lit "zzzzzzzzzzzz" ∧
    netifNormalizeMac (lit "00:11:22:33:44:gg") = lit "00:11:22:33:44:gg" := by decide

def netifFindEntry {α : Type} (getIndex : α → Nat) (entries : List α)
    (target : Nat) : Option α :=
  match entries with
  | [] => none
  | e :: es => if getIndex e = target then some e else netifFindEntry getIndex es target

theorem netif_find_entry_none_iff {α : Type} (getIndex : α → Nat)
    (entries : List α) (target : Nat) :
    netifFindEntry getIndex entries target = none ↔
      ∀ e ∈ entries, getIndex e ≠ target := by
  induction entries with
  | nil => simp [netifFindEntry]
  | cons e es ih =>
      unfold netifFindEntry
      by_cases h : getIndex e = target
      · simp [h]
      · simp [h, ih]

theorem netif_find_entry_head (getIndex : α → Nat) (e : α) (es : List α)
    (target : Nat) (h : getIndex e = target) :
    netifFindEntry getIndex (e :: es) target = some e := by
  unfold netifFindEntry
  simp [h]

def netifEntryFamilyOk (family : Str) : Bool :=
  let l := lowerStr family
  l == lit "ipv4" || l == lit "ipv6"

theorem netif_entry_family_ok_iff (family : Str) :
    netifEntryFamilyOk family = true ↔
      lowerStr family = lit "ipv4" ∨ lowerStr family = lit "ipv6" := by
  unfold netifEntryFamilyOk
  simp [Bool.or_eq_true]

theorem netif_entry_family_examples :
    netifEntryFamilyOk (lit "IPv4") = true ∧
    netifEntryFamilyOk (lit "ipv6") = true ∧
    netifEntryFamilyOk (lit "multicast") = false ∧
    netifEntryFamilyOk (lit "") = false := by decide

def netifDedupeAux (seen : List Nat) : List (Nat × Bool) → List Nat
  | [] => []
  | (idx, isMcast) :: rest =>
      if isMcast || decide (idx ∈ seen) then netifDedupeAux seen rest
      else idx :: netifDedupeAux (idx :: seen) rest

def netifDedupe (entries : List (Nat × Bool)) : List Nat :=
  netifDedupeAux [] entries

theorem netif_dedupe_sound (entries : List (Nat × Bool)) (x : Nat)
    (h : x ∈ netifDedupe entries) :
    ∃ e ∈ entries, e.1 = x ∧ e.2 = false := by
  unfold netifDedupe at h
  have haux : ∀ (entries : List (Nat × Bool)),
      ∀ seen, x ∈ netifDedupeAux seen entries →
      (∃ e ∈ entries, e.1 = x ∧ e.2 = false) := by
    intro entries'
    induction entries' with
    | nil =>
        intro seen h
        simp [netifDedupeAux] at h
    | cons e es ih =>
        intro seen h
        rcases e with ⟨idx, isMcast⟩
        unfold netifDedupeAux at h
        by_cases hcond : (isMcast || decide (idx ∈ seen)) = true
        · simp only [hcond, if_true] at h
          have h' := ih seen h
          rcases h' with ⟨e, he, h1, h2⟩
          exact ⟨e, by simp [he], h1, h2⟩
        · have hf : (isMcast || decide (idx ∈ seen)) = false := by
            cases hb : (isMcast || decide (idx ∈ seen)) <;> simp_all
          have hm : isMcast = false := by
            cases isMcast with
            | false => rfl
            | true =>
                have ht : (true || decide (idx ∈ seen)) = true := rfl
                rw [ht] at hf
                cases hf
          simp only [hf, Bool.false_eq_true, if_false] at h
          simp only [List.mem_cons] at h
          rcases h with hx | hrest
          · exact ⟨(idx, isMcast), by simp, hx.symm, hm⟩
          · have h' := ih (idx :: seen) hrest
            rcases h' with ⟨e, he, h1, h2⟩
            exact ⟨e, by simp [he], h1, h2⟩
  exact haux entries [] h

theorem netif_dedupe_examples :
    netifDedupe [(1, false), (1, false), (2, false)] = [1, 2] ∧
    netifDedupe [(1, true), (1, false), (2, false)] = [1, 2] ∧
    netifDedupe [(3, false), (1, false), (3, false)] = [3, 1] := by decide

def leadingOnes8 (v : Nat) : Nat :=
  let w := v % 256
  if (w / 128) % 2 = 0 then 0
  else if (w / 64) % 2 = 0 then 1
  else if (w / 32) % 2 = 0 then 2
  else if (w / 16) % 2 = 0 then 3
  else if (w / 8) % 2 = 0 then 4
  else if (w / 4) % 2 = 0 then 5
  else if (w / 2) % 2 = 0 then 6
  else if w % 2 = 0 then 7
  else 8

theorem leadingOnes8_le (v : Nat) : leadingOnes8 v ≤ 8 := by
  unfold leadingOnes8
  dsimp only
  repeat (first | split | omega)

def netifMaskOnes : List Nat → Nat
  | [] => 0
  | b :: rest =>
      let k := leadingOnes8 b
      if k = 8 then 8 + netifMaskOnes rest else k

def allBytesZero : List Nat → Bool
  | [] => true
  | b :: rest => (b % 256 == 0) && allBytesZero rest

def netifMaskBitsValid : List Nat → Bool
  | [] => true
  | b :: rest =>
      let k := leadingOnes8 b
      let w := b % 256
      if k = 8 then netifMaskBitsValid rest
      else if w = 256 - 2 ^ (8 - k) then allBytesZero rest
      else false

def netifMaskOnesM (bs : List Nat) : Int :=
  if netifMaskBitsValid bs then (netifMaskOnes bs : Int) else -1

theorem netif_mask_ones_examples :
    netifMaskOnes [] = 0 ∧
    netifMaskOnes [255] = 8 ∧
    netifMaskOnes [255, 255] = 16 ∧
    netifMaskOnes [128] = 1 ∧
    netifMaskOnes [0] = 0 ∧
    netifMaskOnes [240, 15] = 4 ∧
    netifMaskOnes [255, 0, 255] = 8 := by decide

theorem netif_mask_ones_bounds (bs : List Nat) :
    netifMaskOnes bs ≤ 8 * bs.length := by
  induction bs with
  | nil => simp [netifMaskOnes]
  | cons b rest ih =>
      unfold netifMaskOnes
      by_cases hk : leadingOnes8 b = 8
      · simp only [hk, if_true, List.length_cons]
        omega
      · have hb := leadingOnes8_le b
        simp only [hk, if_false, List.length_cons]
        omega

theorem netif_mask_ones_fixed_examples :
    netifMaskOnesM [] = 0 ∧
    netifMaskOnesM [255, 255] = 16 ∧
    netifMaskOnesM [128] = 1 ∧
    netifMaskOnesM [240, 15] = -1 ∧
    netifMaskOnesM [255, 0, 255] = -1 ∧
    netifMaskOnesM [255, 0] = 8 := by decide

theorem netif_mask_ones_invalid (bs : List Nat)
    (h : netifMaskBitsValid bs = false) :
    netifMaskOnesM bs = -1 := by
  unfold netifMaskOnesM
  simp [h]

theorem netif_mask_ones_valid (bs : List Nat)
    (h : netifMaskBitsValid bs = true) :
    netifMaskOnesM bs = (netifMaskOnes bs : Int) := by
  unfold netifMaskOnesM
  simp [h]

theorem netif_mask_ones_bounds_fixed (bs : List Nat) :
    netifMaskOnesM bs ≥ -1 ∧ netifMaskOnesM bs ≤ (8 * bs.length : Int) := by
  unfold netifMaskOnesM
  by_cases h : netifMaskBitsValid bs = true
  · have hnat := netif_mask_ones_bounds bs
    have hcast : (netifMaskOnes bs : Int) ≤ (8 * bs.length : Int) := by
      exact Int.ofNat_le.mpr hnat
    simp [h, hcast]
  · have hf : netifMaskBitsValid bs = false := by
      cases hv : netifMaskBitsValid bs <;> simp_all
    simp [hf]
    omega

def netifInterfaceMtu (entryMtu : Int) (lookupMtu : Nat) : Nat :=
  if entryMtu ≤ 0 then lookupMtu else entryMtu.toNat

theorem netif_interface_mtu_selection (entryMtu : Int) (lookupMtu : Nat) :
    (entryMtu ≤ 0 → netifInterfaceMtu entryMtu lookupMtu = lookupMtu) ∧
    (entryMtu > 0 → netifInterfaceMtu entryMtu lookupMtu = entryMtu.toNat) := by
  unfold netifInterfaceMtu
  constructor <;> intro h
  · simp [h]
  · have : ¬ entryMtu ≤ 0 := by omega
    simp [this]

-- ===========================================================================
-- 8. stdlib/platform/net/netraw.x
-- ===========================================================================

def netrawProtocolNumber (text : Str) : Option Nat :=
  let lower := lowerStr (trimStr text)
  if lower = lit "icmp" then some 1
  else if lower = lit "igmp" then some 2
  else if lower = lit "tcp" then some 6
  else if lower = lit "udp" then some 17
  else if lower = lit "icmpv6" || lower = lit "ipv6-icmp" then some 58
  else
    match parseIntStr lower with
    | some n => if 0 ≤ n ∧ n ≤ 255 then some n.toNat else none
    | none => none

theorem netraw_protocol_names :
    netrawProtocolNumber (lit "icmp") = some 1 ∧
    netrawProtocolNumber (lit "IGMP") = some 2 ∧
    netrawProtocolNumber (lit " tcp ") = some 6 ∧
    netrawProtocolNumber (lit "udp") = some 17 ∧
    netrawProtocolNumber (lit "icmpv6") = some 58 ∧
    netrawProtocolNumber (lit "ipv6-icmp") = some 58 := by decide

theorem netraw_protocol_number_numeric (text : Str) (n : Int)
    (hparse : parseIntStr (lowerStr (trimStr text)) = some n) :
    netrawProtocolNumber text =
      (if 0 ≤ n ∧ n ≤ 255 then some n.toNat else none) := by
  unfold netrawProtocolNumber
  have h1 : lowerStr (trimStr text) ≠ lit "icmp" := by
    intro he
    rw [he] at hparse
    have hnone : parseIntStr (lit "icmp") = none := by decide
    rw [hnone] at hparse
    cases hparse
  have h2 : lowerStr (trimStr text) ≠ lit "igmp" := by
    intro he
    rw [he] at hparse
    have hnone : parseIntStr (lit "igmp") = none := by decide
    rw [hnone] at hparse
    cases hparse
  have h3 : lowerStr (trimStr text) ≠ lit "tcp" := by
    intro he
    rw [he] at hparse
    have hnone : parseIntStr (lit "tcp") = none := by decide
    rw [hnone] at hparse
    cases hparse
  have h4 : lowerStr (trimStr text) ≠ lit "udp" := by
    intro he
    rw [he] at hparse
    have hnone : parseIntStr (lit "udp") = none := by decide
    rw [hnone] at hparse
    cases hparse
  have h5 : lowerStr (trimStr text) ≠ lit "icmpv6" := by
    intro he
    rw [he] at hparse
    have hnone : parseIntStr (lit "icmpv6") = none := by decide
    rw [hnone] at hparse
    cases hparse
  have h6 : lowerStr (trimStr text) ≠ lit "ipv6-icmp" := by
    intro he
    rw [he] at hparse
    have hnone : parseIntStr (lit "ipv6-icmp") = none := by decide
    rw [hnone] at hparse
    cases hparse
  simp [h1, h2, h3, h4, h5, h6, hparse]

theorem netraw_protocol_numeric_examples :
    netrawProtocolNumber (lit "0") = some 0 ∧
    netrawProtocolNumber (lit "255") = some 255 ∧
    netrawProtocolNumber (lit "256") = none ∧
    netrawProtocolNumber (lit "-1") = none ∧
    netrawProtocolNumber (lit "bogus") = none := by decide

structure RawNet where
  lower : Str
  proto : Nat
  deriving DecidableEq, Repr

def splitFirstColon (s : Str) : Str × Str :=
  match findChar cColon s with
  | some pos => (s.take pos, s.drop (pos + 1))
  | none => (s, [])

def netrawParseNetwork (name : Str) : Option RawNet :=
  let lower := lowerStr name
  let (base, protoText) := splitFirstColon lower
  if base ≠ lit "ip" ∧ base ≠ lit "ip4" ∧ base ≠ lit "ip6" then none
  else if protoText = [] then some { lower := base, proto := 0 }
  else
    match netrawProtocolNumber protoText with
    | some n => some { lower := base, proto := n }
    | none => none

theorem netraw_parse_network_plain :
    netrawParseNetwork (lit "ip") = some { lower := lit "ip", proto := 0 } ∧
    netrawParseNetwork (lit "IP4") = some { lower := lit "ip4", proto := 0 } ∧
    netrawParseNetwork (lit "ip6:") = some { lower := lit "ip6", proto := 0 } := by decide

theorem netraw_parse_network_with_proto :
    netrawParseNetwork (lit "ip4:icmp") = some { lower := lit "ip4", proto := 1 } ∧
    netrawParseNetwork (lit "IP6:58") = some { lower := lit "ip6", proto := 58 } ∧
    netrawParseNetwork (lit "ip:udp") = some { lower := lit "ip", proto := 17 } := by decide

theorem netraw_parse_network_rejects :
    netrawParseNetwork (lit "tcp") = none ∧
    netrawParseNetwork (lit "tcp:icmp") = none ∧
    netrawParseNetwork (lit "ip4:bogus") = none ∧
    netrawParseNetwork (lit "ip4:300") = none ∧
    netrawParseNetwork (lit "") = none := by decide

inductive RawValErr where
  | ok
  | missingAddress
  | ip4WithV6
  | ip6WithV4
  | localFamilyMismatch
  deriving DecidableEq, Repr

def netrawValidateDial (lower : Str) (remoteText : Str) (remoteV6 : Bool)
    (localOpt : Option Bool) : RawValErr :=
  if remoteText = [] then .missingAddress
  else if lower = lit "ip4" ∧ remoteV6 then .ip4WithV6
  else if lower = lit "ip6" ∧ !remoteV6 then .ip6WithV4
  else
    match localOpt with
    | some lv6 => if lv6 != remoteV6 then .localFamilyMismatch else .ok
    | none => .ok

theorem netraw_validate_dial_missing_precedence :
    netrawValidateDial (lit "ip4") [] true (some false) = .missingAddress := by decide

theorem netraw_validate_dial_network_family :
    netrawValidateDial (lit "ip4") (lit "::1") true none = .ip4WithV6 ∧
    netrawValidateDial (lit "ip6") (lit "1.2.3.4") false none = .ip6WithV4 := by decide

theorem netraw_validate_dial_local_family :
    netrawValidateDial (lit "ip") (lit "1.2.3.4") false (some true) =
      .localFamilyMismatch ∧
    netrawValidateDial (lit "ip") (lit "::1") true (some true) = .ok ∧
    netrawValidateDial (lit "ip6") (lit "::1") true none = .ok := by decide

theorem netraw_validate_dial_network_before_local :
    netrawValidateDial (lit "ip4") (lit "::1") true (some false) = .ip4WithV6 := by
  decide

def netrawZeroAddr (v6 : Bool) : Str × Fam :=
  if v6 then (sUnspec6, .v6) else (sUnspec4, .v4)

theorem netraw_zero_addr :
    netrawZeroAddr true = (sUnspec6, .v6) ∧
    netrawZeroAddr false = (sUnspec4, .v4) := by decide

inductive RawMsgOutcome where
  | ok
  | unsupported
  | errClosed
  | errWriteConnected
  deriving DecidableEq, Repr

def netrawWriteMsgOutcome (oobLen : Nat) (closed connected : Bool) : RawMsgOutcome :=
  if oobLen > 0 then .unsupported
  else if closed then .errClosed
  else if connected then .errWriteConnected
  else .ok

theorem netraw_write_msg_precedence :
    netrawWriteMsgOutcome 1 true true = .unsupported ∧
    netrawWriteMsgOutcome 0 true true = .errClosed ∧
    netrawWriteMsgOutcome 0 false true = .errWriteConnected ∧
    netrawWriteMsgOutcome 0 false false = .ok := by decide

inductive RawCloseOutcome where
  | ok
  | errClosed
  deriving DecidableEq, Repr

def netrawClose (closed : Bool) : RawCloseOutcome × Bool :=
  if closed then (.errClosed, closed) else (.ok, true)

theorem netraw_close_once_then_reject :
    netrawClose false = (.ok, true) ∧
    netrawClose true = (.errClosed, true) := by decide

theorem netraw_close_second_call_rejected :
    (netrawClose (netrawClose false).2).1 = .errClosed := by decide

-- ===========================================================================
-- 9. stdlib/platform/net/netsock.x
-- ===========================================================================

theorem allOf_eq_true_iff (p : Nat → Bool) (s : Str) :
    allOf p s = true ↔ ∀ c ∈ s, p c = true := by
  induction s with
  | nil => simp [allOf]
  | cons x xs ih =>
      unfold allOf
      simp [Bool.and_eq_true, ih]

def byteAtN (data : Str) (i : Nat) : Nat :=
  match data[i]? with
  | some v => v
  | none => 0

def byteAt (data : Str) (off : Int) : Nat :=
  if off < 0 then 0 else byteAtN data off.toNat

theorem byteAt_negative (data : Str) (off : Int) (h : off < 0) :
    byteAt data off = 0 := by
  unfold byteAt
  simp [h]

theorem byteAt_examples :
    byteAt [5, 6, 7] 0 = 5 ∧ byteAt [5, 6, 7] 1 = 6 ∧
    byteAt [5, 6, 7] 2 = 7 ∧ byteAt [5, 6, 7] 3 = 0 ∧
    byteAt [5, 6, 7] (-1) = 0 := by decide

def wN : Nat → Nat → Str
  | 0, _ => []
  | k + 1, v => (v % 256) :: wN k (v / 256)

def w16 (v : Nat) : Str := wN 2 v
def w32 (v : Nat) : Str := wN 4 v
def w64 (v : Nat) : Str := wN 8 v

theorem wN_length (k v : Nat) : (wN k v).length = k := by
  induction k generalizing v with
  | zero => rfl
  | succ k ih =>
      unfold wN
      simp [ih]

theorem w16_length (v : Nat) : (w16 v).length = 2 := wN_length 2 v
theorem w32_length (v : Nat) : (w32 v).length = 4 := wN_length 4 v
theorem w64_length (v : Nat) : (w64 v).length = 8 := wN_length 8 v

theorem wN_bytes_lt (k v : Nat) : ∀ b ∈ wN k v, b < 256 := by
  induction k generalizing v with
  | zero => simp [wN]
  | succ k ih =>
      intro b hb
      unfold wN at hb
      simp only [List.mem_cons] at hb
      rcases hb with h | h
      · subst h
        exact Nat.mod_lt v (by decide : 0 < 256)
      · exact ih (v / 256) b h

def decLe : Nat → Str → Nat
  | 0, _ => 0
  | k + 1, data => byteAtN data 0 + 256 * decLe k (data.drop 1)

theorem decLe_examples :
    decLe 2 (w16 0) = 0 ∧
    decLe 2 (w16 4660) = 4660 ∧
    decLe 4 (w32 305419896) = 305419896 ∧
    decLe 8 (w64 1234567890123) = 1234567890123 := by decide

theorem w16_examples :
    w16 0 = [0, 0] ∧ w16 1 = [1, 0] ∧
    w16 4660 = [52, 18] ∧ w16 65535 = [255, 255] := by decide

theorem w32_examples :
    w32 305419896 = [120, 86, 52, 18] ∧
    w32 4294967295 = [255, 255, 255, 255] := by decide

-- netsock_byte: out-of-range reads return 0.
theorem netsock_byte_oob (data : Str) (off : Int)
    (h : off < 0 ∨ data.length ≤ off.toNat) : byteAt data off = 0 := by
  by_cases hneg : off < 0
  · simp [byteAt, hneg]
  · have hlen : data.length ≤ off.toNat := h.resolve_left hneg
    have hget : data[off.toNat]? = none := List.getElem?_eq_none hlen
    unfold byteAt
    simp only [hneg, if_false, byteAtN, hget]

-- netsock_hex16
def hex16Raw (v : Nat) : Str :=
  [(v / 4096) % 16, (v / 256) % 16, (v / 16) % 16, v % 16]

def hex16Char (n : Nat) : Nat := if n < 10 then 48 + n else 87 + n

def hex16Trim (started : Bool) : Str → Str
  | [] => []
  | n :: ns =>
      if started || !(n == 0) then hex16Char n :: hex16Trim true ns
      else hex16Trim false ns

def netsockHex16 (v : Nat) : Str :=
  let r := hex16Trim false (hex16Raw v)
  if r = [] then [48] else r

theorem netsock_hex16_examples :
    netsockHex16 0 = lit "0" ∧
    netsockHex16 1 = lit "1" ∧
    netsockHex16 15 = lit "f" ∧
    netsockHex16 16 = lit "10" ∧
    netsockHex16 65535 = lit "ffff" := by decide

theorem hex16Trim_length_le (started : Bool) (ns : Str) :
    (hex16Trim started ns).length ≤ ns.length := by
  induction ns generalizing started with
  | nil => simp [hex16Trim]
  | cons n rest ih =>
      unfold hex16Trim
      split
      · simp only [List.length_cons]
        have := ih true
        omega
      · simp only [List.length_cons]
        have := ih false
        omega

theorem netsock_hex16_length_bounds (v : Nat) :
    1 ≤ (netsockHex16 v).length ∧ (netsockHex16 v).length ≤ 4 := by
  unfold netsockHex16
  by_cases h : hex16Trim false (hex16Raw v) = []
  · simp [h]
  · simp only [h, if_false]
    have hle := hex16Trim_length_le false (hex16Raw v)
    have hraw : (hex16Raw v).length = 4 := rfl
    constructor
    · cases hs : hex16Trim false (hex16Raw v) with
      | nil => simp [hs] at h
      | cons x xs => simp
    · omega

-- netsock_format_ipv4
def netsockFormatV4 (data : Str) (off : Int) : Str :=
  portText (byteAt data off) ++ [cDot] ++
  portText (byteAt data (off + 1)) ++ [cDot] ++
  portText (byteAt data (off + 2)) ++ [cDot] ++
  portText (byteAt data (off + 3))

theorem netsock_format_ipv4_examples :
    netsockFormatV4 [127, 0, 0, 1] 0 = lit "127.0.0.1" ∧
    netsockFormatV4 [10, 20, 30] 0 = lit "10.20.30.0" ∧
    netsockFormatV4 [1, 2, 3, 4, 5] 1 = lit "2.3.4.5" ∧
    netsockFormatV4 [] 0 = lit "0.0.0.0" := by decide

-- netsock_format_ipv6 (RFC 5952 longest zero run, earliest tie, min length 2)
def ipv6GroupsAt (data : Str) (off : Int) : List Nat :=
  [byteAt data off * 256 + byteAt data (off + 1),
   byteAt data (off + 2) * 256 + byteAt data (off + 3),
   byteAt data (off + 4) * 256 + byteAt data (off + 5),
   byteAt data (off + 6) * 256 + byteAt data (off + 7),
   byteAt data (off + 8) * 256 + byteAt data (off + 9),
   byteAt data (off + 10) * 256 + byteAt data (off + 11),
   byteAt data (off + 12) * 256 + byteAt data (off + 13),
   byteAt data (off + 14) * 256 + byteAt data (off + 15)]

def ipv6BestRunAux (idx bs bl : Nat) (rs : Option Nat) (rl : Nat) :
    List Nat → Nat × Nat
  | [] => (bs, bl)
  | g :: gs =>
      if g = 0 then
        let rs' := match rs with | none => idx | some s => s
        let rl' := rl + 1
        let next := if rl' > bl then (rs', rl') else (bs, bl)
        ipv6BestRunAux (idx + 1) next.1 next.2 (some rs') rl' gs
      else
        ipv6BestRunAux (idx + 1) bs bl none 0 gs

def ipv6BestRun (gs : List Nat) : Nat × Nat :=
  let p := ipv6BestRunAux 0 0 0 none 0 gs
  if p.2 < 2 then (0, 0) else p

def lastCharOpt : Str → Option Nat
  | [] => none
  | [x] => some x
  | _ :: xs => lastCharOpt xs

def endsWithColon (s : Str) : Bool :=
  match lastCharOpt s with
  | some c => c == cColon
  | none => false

def ipv6FormatAux (bs bl idx : Nat) (acc : Str) : List Nat → Str
  | [] => acc
  | g :: gs =>
      if bl > 0 && idx = bs then
        ipv6FormatAux bs bl (idx + 1) (acc ++ [cColon, cColon]) gs
      else if bl > 0 && bs < idx && idx < bs + bl then
        ipv6FormatAux bs bl (idx + 1) acc gs
      else
        let acc1 := if acc ≠ [] && !(endsWithColon acc) then acc ++ [cColon] else acc
        ipv6FormatAux bs bl (idx + 1) (acc1 ++ netsockHex16 g) gs

def netsockFormatIpv6 (data : Str) (off : Int) : Str :=
  let gs := ipv6GroupsAt data off
  let p := ipv6BestRun gs
  ipv6FormatAux p.1 p.2 0 [] gs

def ipv6BytesFromGroups (gs : List Nat) : Str :=
  gs.flatMap (fun g => [g / 256, g % 256])

theorem netsock_format_ipv6_examples :
    netsockFormatIpv6 (List.replicate 16 0) 0 = lit "::" ∧
    netsockFormatIpv6 (ipv6BytesFromGroups [0,0,0,0,0,0,0,1]) 0 = lit "::1" ∧
    netsockFormatIpv6 (ipv6BytesFromGroups [0x2001,0x0db8,0,0,0,0,0,1]) 0 =
      lit "2001:db8::1" ∧
    netsockFormatIpv6 (ipv6BytesFromGroups [1,2,3,4,5,6,7,8]) 0 =
      lit "1:2:3:4:5:6:7:8" ∧
    netsockFormatIpv6 (ipv6BytesFromGroups [1,0,0,0,0,0,0,0]) 0 = lit "1::" ∧
    netsockFormatIpv6 (ipv6BytesFromGroups [0,0,1,0,0,1,0,1]) 0 =
      lit "::1:0:0:1:0:1" := by decide

-- Strict IPv4 dotted-quad checker: four octets 0..255 without leading zeros.
def parseIpv4Octet (seg : Str) : Option Nat :=
  match seg with
  | [] => none
  | c :: cs =>
      if c == 48 && cs ≠ [] then none
      else if seg.length > 3 || allOf isDigit seg = false then none
      else
        match parseIntStr seg with
        | some n => if 0 ≤ n ∧ n ≤ 255 then some n.toNat else none
        | none => none

def netsockIsIpv4Text (s : Str) : Bool :=
  match splitOn cDot s with
  | [a, b, c, d] =>
      (parseIpv4Octet a).isSome && (parseIpv4Octet b).isSome &&
        (parseIpv4Octet c).isSome && (parseIpv4Octet d).isSome
  | _ => false

theorem netsock_is_ipv4_text_iff (s : Str) :
    netsockIsIpv4Text s = true ↔
      match splitOn cDot s with
      | [a, b, c, d] =>
          (parseIpv4Octet a).isSome = true ∧ (parseIpv4Octet b).isSome = true ∧
            (parseIpv4Octet c).isSome = true ∧ (parseIpv4Octet d).isSome = true
      | _ => False := by
  unfold netsockIsIpv4Text
  split
  · rename_i a b c d h
    simp only [Bool.and_eq_true]
    constructor
    · rintro ⟨⟨⟨ha, hb⟩, hc⟩, hd⟩
      exact ⟨ha, hb, hc, hd⟩
    · rintro ⟨ha, hb, hc, hd⟩
      exact ⟨⟨⟨ha, hb⟩, hc⟩, hd⟩
  · simp

theorem netsock_parse_ipv4_octet_examples :
    parseIpv4Octet (lit "0") = some 0 ∧
    parseIpv4Octet (lit "255") = some 255 ∧
    parseIpv4Octet (lit "256") = none ∧
    parseIpv4Octet (lit "01") = none ∧
    parseIpv4Octet [] = none := by decide

theorem netsock_is_ipv4_text_accepts_valid :
    netsockIsIpv4Text (lit "192.168.1.1") = true ∧
    netsockIsIpv4Text (lit "0.0.0.0") = true ∧
    netsockIsIpv4Text (lit "255.255.255.255") = true ∧
    netsockIsIpv4Text (lit "10.0.0.1") = true := by decide

theorem netsock_is_ipv4_text_rejects_invalid :
    netsockIsIpv4Text (lit "") = false ∧
    netsockIsIpv4Text (lit "999.999.999.999") = false ∧
    netsockIsIpv4Text (lit "256.0.0.1") = false ∧
    netsockIsIpv4Text (lit ".1.2.3") = false ∧
    netsockIsIpv4Text (lit "1.2.3.") = false ∧
    netsockIsIpv4Text (lit "1.2..3") = false ∧
    netsockIsIpv4Text (lit "01.2.3.4") = false ∧
    netsockIsIpv4Text (lit "1.2.3.4.5") = false ∧
    netsockIsIpv4Text (lit "1.2.3.a") = false := by decide

-- netsock_get_addr classification
inductive AddrClass where
  | unix
  | ipv4
  | ipv6
  deriving DecidableEq, Repr

def charAtD (s : Str) (i : Nat) : Nat :=
  match s[i]? with
  | some c => c
  | none => 0

def drivePath (host : Str) : Bool :=
  host.length ≥ 3 && charAtD host 1 == cColon &&
    (charAtD host 2 == cBackslash || charAtD host 2 == cSlash)

def netAddrClass (host : Str) : AddrClass :=
  if host = [] then .unix
  else if startsWith [cSlash] host || startsWith [cAt] host ||
          containsChar cBackslash host || drivePath host then .unix
  else if containsChar cColon host then .ipv6
  else if netsockIsIpv4Text host then .ipv4
  else .unix

theorem netsock_addr_class_examples :
    netAddrClass [] = .unix ∧
    netAddrClass (lit "/tmp/s") = .unix ∧
    netAddrClass (lit "@abstract") = .unix ∧
    netAddrClass (lit "a\\b") = .unix ∧
    netAddrClass (lit "C:\\x") = .unix ∧
    netAddrClass (lit "::1") = .ipv6 ∧
    netAddrClass (lit "2001:db8::1") = .ipv6 ∧
    netAddrClass (lit "1.2.3.4") = .ipv4 ∧
    netAddrClass (lit "999.999.999.999") = .unix ∧
    netAddrClass (lit "localhost") = .unix := by decide

theorem netsock_addr_class_ipv6_of_colon (host : Str) (hne : host ≠ [])
    (hslash : startsWith [cSlash] host = false)
    (hat : startsWith [cAt] host = false)
    (hbs : containsChar cBackslash host = false)
    (hdrive : drivePath host = false)
    (hcolon : containsChar cColon host = true) :
    netAddrClass host = .ipv6 := by
  unfold netAddrClass
  simp [hne, hslash, hat, hbs, hdrive, hcolon]

theorem netsock_addr_class_ipv4_of_text (host : Str) (hne : host ≠ [])
    (hslash : startsWith [cSlash] host = false)
    (hat : startsWith [cAt] host = false)
    (hbs : containsChar cBackslash host = false)
    (hdrive : drivePath host = false)
    (hnocolon : containsChar cColon host = false)
    (hv4 : netsockIsIpv4Text host = true) :
    netAddrClass host = .ipv4 := by
  unfold netAddrClass
  simp [hne, hslash, hat, hbs, hdrive, hnocolon, hv4]

theorem netsock_addr_class_fallback_unix (host : Str) (hne : host ≠ [])
    (hslash : startsWith [cSlash] host = false)
    (hat : startsWith [cAt] host = false)
    (hbs : containsChar cBackslash host = false)
    (hdrive : drivePath host = false)
    (hnocolon : containsChar cColon host = false)
    (hv4 : netsockIsIpv4Text host = false) :
    netAddrClass host = .unix := by
  unfold netAddrClass
  simp [hne, hslash, hat, hbs, hdrive, hnocolon, hv4]

-- platform option tables and timeout/linger payloads
inductive NetOS where
  | windows
  | linux
  | macos
  | bsd
  deriving DecidableEq, Repr

def timeoutOption (os : NetOS) (readDir : Bool) : Nat :=
  match os, readDir with
  | .windows, false => 0x1005
  | .windows, true => 0x1006
  | .linux, false => 21
  | .linux, true => 20
  | .macos, false => 0x1005
  | .macos, true => 0x1006
  | .bsd, false => 0x1005
  | .bsd, true => 0x1006

def timeoutLevel (os : NetOS) : Nat :=
  match os with
  | .linux => 1
  | _ => 65535

theorem netsock_timeout_options :
    timeoutOption .windows false = 4101 ∧ timeoutOption .windows true = 4102 ∧
    timeoutOption .linux false = 21 ∧ timeoutOption .linux true = 20 ∧
    timeoutOption .macos false = 4101 ∧ timeoutOption .macos true = 4102 ∧
    timeoutOption .bsd false = 4101 ∧ timeoutOption .bsd true = 4102 := by decide

theorem netsock_timeout_read_write_distinct (os : NetOS) :
    timeoutOption os true ≠ timeoutOption os false := by
  cases os <;> decide

theorem netsock_timeout_levels :
    timeoutLevel .linux = 1 ∧ timeoutLevel .windows = 65535 ∧
    timeoutLevel .macos = 65535 ∧ timeoutLevel .bsd = 65535 := by decide

def clampTimeoutMs (ms : Int) : Nat :=
  if ms < 0 then 0 else ms.toNat

def timeoutPayload (os : NetOS) (ms : Int) : Str :=
  let m := clampTimeoutMs ms
  match os with
  | .windows => w32 m
  | .linux => w64 (m / 1000) ++ w64 ((m % 1000) * 1000)
  | .macos => w64 (m / 1000) ++ w32 ((m % 1000) * 1000) ++ w32 0
  | .bsd => w64 (m / 1000) ++ w32 ((m % 1000) * 1000) ++ w32 0

theorem netsock_clamp_timeout_ms :
    clampTimeoutMs (-5) = 0 ∧ clampTimeoutMs 0 = 0 ∧ clampTimeoutMs 1500 = 1500 := by decide

theorem netsock_timeout_payload_examples :
    timeoutPayload .windows (-1) = [0, 0, 0, 0] ∧
    timeoutPayload .windows 1500 = w32 1500 ∧
    timeoutPayload .linux 1500 = w64 1 ++ w64 500000 ∧
    timeoutPayload .macos 1500 = w64 1 ++ w32 500000 ++ w32 0 ∧
    timeoutPayload .bsd (-7) = List.replicate 16 0 := by decide

theorem netsock_timeout_payload_lengths (os : NetOS) (ms : Int) :
    (timeoutPayload .windows ms).length = 4 ∧
    (timeoutPayload .linux ms).length = 16 ∧
    (timeoutPayload .macos ms).length = 16 ∧
    (timeoutPayload .bsd ms).length = 16 := by
  cases os <;> simp [timeoutPayload, w32_length, w64_length]

def lingerPayload (os : NetOS) (seconds : Int) : Str :=
  match os with
  | .windows =>
      let onoff := if seconds ≥ 0 then 1 else 0
      let raw := if seconds ≥ 0 then seconds.toNat else 0
      let value := if raw > 65535 then 65535 else raw
      w16 onoff ++ w16 value
  | .linux =>
      let onoff := if seconds ≥ 0 then 1 else 0
      let value := if seconds ≥ 0 then seconds.toNat else 0
      w32 onoff ++ w32 value
  | .macos =>
      let onoff := if seconds ≥ 0 then 1 else 0
      let value := if seconds ≥ 0 then seconds.toNat else 0
      w32 onoff ++ w32 value
  | .bsd =>
      let onoff := if seconds ≥ 0 then 1 else 0
      let value := if seconds ≥ 0 then seconds.toNat else 0
      w32 onoff ++ w32 value

theorem netsock_linger_examples :
    lingerPayload .windows 5 = [1, 0, 5, 0] ∧
    lingerPayload .windows (-1) = [0, 0, 0, 0] ∧
    lingerPayload .windows 70000 = [1, 0, 255, 255] ∧
    lingerPayload .linux 5 = w32 1 ++ w32 5 ∧
    lingerPayload .linux (-1) = w32 0 ++ w32 0 ∧
    lingerPayload .linux 70000 = w32 1 ++ w32 70000 := by decide

theorem netsock_linger_lengths (os : NetOS) (seconds : Int) :
    (lingerPayload .windows seconds).length = 4 ∧
    (lingerPayload .linux seconds).length = 8 ∧
    (lingerPayload .macos seconds).length = 8 ∧
    (lingerPayload .bsd seconds).length = 8 := by
  cases os <;> simp [lingerPayload, w16_length, w32_length]

def netsockReadBuffer (size : Int) : Option (Str × Str) :=
  if size ≤ 0 then none else some (lit "socket", lit "rcvbuf")

def netsockWriteBuffer (size : Int) : Option (Str × Str) :=
  if size ≤ 0 then none else some (lit "socket", lit "sndbuf")

theorem netsock_buffer_size_accept_iff (size : Int) :
    (netsockReadBuffer size ≠ none ↔ size > 0) ∧
    (netsockWriteBuffer size ≠ none ↔ size > 0) := by
  unfold netsockReadBuffer netsockWriteBuffer
  constructor <;> (by_cases h : size ≤ 0 <;> simp [h] <;> omega)

theorem netsock_buffer_size_examples :
    netsockReadBuffer 4096 = some (lit "socket", lit "rcvbuf") ∧
    netsockReadBuffer 0 = none ∧
    netsockReadBuffer (-1) = none ∧
    netsockWriteBuffer 1024 = some (lit "socket", lit "sndbuf") := by decide

def tcpOptionValue (v : Int) : Option Str :=
  if v ≤ 0 then none else some (w32 v.toNat)

theorem netsock_tcp_option_nonpositive_noop (v : Int) (h : v ≤ 0) :
    tcpOptionValue v = none := by
  unfold tcpOptionValue
  simp [h]

theorem netsock_tcp_option_positive_payload (v : Int) (h : 0 < v) :
    tcpOptionValue v = some (w32 v.toNat) ∧ (w32 v.toNat).length = 4 := by
  unfold tcpOptionValue
  have hn : ¬ v ≤ 0 := by omega
  simp [hn, w32_length]

def keepAliveIdle : NetOS → Nat
  | .windows => 3
  | .macos => 0x10
  | _ => 4

def keepAliveInterval : NetOS → Nat
  | .windows => 17
  | .macos => 0x101
  | _ => 5

def keepAliveCount : NetOS → Nat
  | .windows => 16
  | .macos => 0x102
  | _ => 6

theorem netsock_keepalive_option_tables :
    keepAliveIdle .windows = 3 ∧ keepAliveIdle .macos = 16 ∧
    keepAliveIdle .linux = 4 ∧ keepAliveIdle .bsd = 4 ∧
    keepAliveInterval .windows = 17 ∧ keepAliveInterval .macos = 257 ∧
    keepAliveInterval .linux = 5 ∧ keepAliveInterval .bsd = 5 ∧
    keepAliveCount .windows = 16 ∧ keepAliveCount .macos = 258 ∧
    keepAliveCount .linux = 6 ∧ keepAliveCount .bsd = 6 := by decide

-- ===========================================================================
-- 10. stdlib/platform/net/netunix.x
-- ===========================================================================

def netunixKindForNetwork (network : Str) : Str :=
  let lower := lowerStr network
  if lower = lit "unixgram" then lit "dgram"
  else if lower = lit "unixpacket" then lit "seqpacket"
  else lit "stream"

theorem netunix_kind_for_network_examples :
    netunixKindForNetwork (lit "unix") = lit "stream" ∧
    netunixKindForNetwork (lit "UNIX") = lit "stream" ∧
    netunixKindForNetwork (lit "unixgram") = lit "dgram" ∧
    netunixKindForNetwork (lit "UnixGram") = lit "dgram" ∧
    netunixKindForNetwork (lit "unixpacket") = lit "seqpacket" ∧
    netunixKindForNetwork (lit "tcp") = lit "stream" := by decide

theorem netunix_kind_for_network_partition (network : Str) :
    (lowerStr network = lit "unixgram" ∧ netunixKindForNetwork network = lit "dgram") ∨
    (lowerStr network ≠ lit "unixgram" ∧ lowerStr network = lit "unixpacket" ∧
      netunixKindForNetwork network = lit "seqpacket") ∨
    (lowerStr network ≠ lit "unixgram" ∧ lowerStr network ≠ lit "unixpacket" ∧
      netunixKindForNetwork network = lit "stream") := by
  unfold netunixKindForNetwork
  by_cases h1 : lowerStr network = lit "unixgram"
  · exact Or.inl ⟨h1, by simp only [h1, if_true]⟩
  · by_cases h2 : lowerStr network = lit "unixpacket"
    · refine Or.inr (Or.inl ⟨h1, h2, ?_⟩)
      dsimp only
      rw [if_neg h1, if_pos h2]
    · refine Or.inr (Or.inr ⟨h1, h2, ?_⟩)
      simp only [h1, h2, Bool.false_eq_true, if_false]

def netunixUnlinkWanted (path : Str) : Bool :=
  path ≠ [] && !(startsWith [cAt] path)

theorem netunix_unlink_wanted_iff (path : Str) :
    netunixUnlinkWanted path = true ↔ path ≠ [] ∧ startsWith [cAt] path = false := by
  unfold netunixUnlinkWanted
  by_cases h : path = []
  · simp [h]
  · by_cases ha : startsWith [cAt] path = true
    · simp [h, ha]
    · have hf : startsWith [cAt] path = false := by cases hb : startsWith [cAt] path <;> simp_all
      simp [h, hf]

theorem netunix_unlink_wanted_examples :
    netunixUnlinkWanted [] = false ∧
    netunixUnlinkWanted (lit "@abstract") = false ∧
    netunixUnlinkWanted (lit "/tmp/sock") = true ∧
    netunixUnlinkWanted (lit "relative") = true := by decide

inductive NetunixValErr where
  | ok
  | unknownNetwork
  | missingAddress
  deriving DecidableEq, Repr

def netunixNetworkAllowed (lower : Str) : Bool :=
  lower == lit "unix" || lower == lit "unixgram" || lower == lit "unixpacket"

def netunixDialValidate (network : Str) (addr : Option Str) : NetunixValErr :=
  let lower := lowerStr network
  if !(netunixNetworkAllowed lower) then .unknownNetwork
  else
    match addr with
    | none => .missingAddress
    | some a => if a = [] then .missingAddress else .ok

def netunixListenValidate (network : Str) (addr : Option Str) : NetunixValErr :=
  let lower := lowerStr network
  if lower != lit "unix" && lower != lit "unixpacket" then .unknownNetwork
  else
    match addr with
    | none => .missingAddress
    | some a => if a = [] then .missingAddress else .ok

def netunixListenUnixgramValidate (network : Str) : NetunixValErr :=
  if lowerStr network = lit "unixgram" then .ok else .unknownNetwork

theorem netunix_dial_validate_network_before_address :
    netunixDialValidate (lit "tcp") none = .unknownNetwork ∧
    netunixDialValidate (lit "tcp") (some []) = .unknownNetwork := by decide

theorem netunix_dial_validate_cases :
    netunixDialValidate (lit "unix") none = .missingAddress ∧
    netunixDialValidate (lit "unix") (some []) = .missingAddress ∧
    netunixDialValidate (lit "unix") (some (lit "/tmp/s")) = .ok ∧
    netunixDialValidate (lit "UNIXGRAM") (some (lit "/tmp/s")) = .ok ∧
    netunixDialValidate (lit "unixpacket") (some (lit "/tmp/s")) = .ok := by decide

theorem netunix_dial_validate_ok_iff (network : Str) (addr : Option Str) :
    netunixDialValidate network addr = .ok ↔
      (lowerStr network = lit "unix" ∨ lowerStr network = lit "unixgram" ∨
        lowerStr network = lit "unixpacket") ∧
      (∃ a, addr = some a ∧ a ≠ []) := by
  unfold netunixDialValidate netunixNetworkAllowed
  by_cases hnet : (lowerStr network == lit "unix" || lowerStr network == lit "unixgram" ||
      lowerStr network == lit "unixpacket") = true
  · have hnet' : lowerStr network = lit "unix" ∨ lowerStr network = lit "unixgram" ∨
        lowerStr network = lit "unixpacket" := by
      simp only [Bool.or_eq_true, beq_iff_eq] at hnet
      rcases hnet with (h | h) | h
      · exact Or.inl h
      · exact Or.inr (Or.inl h)
      · exact Or.inr (Or.inr h)
    simp only [hnet, Bool.not_true, if_false]
    cases addr with
    | none => simp
    | some a =>
        by_cases ha : a = []
        · simp [ha]
        · simp [ha, hnet']
  · have hnet' : ¬ (lowerStr network = lit "unix" ∨ lowerStr network = lit "unixgram" ∨
        lowerStr network = lit "unixpacket") := by
      intro hh
      apply hnet
      simp only [Bool.or_eq_true, beq_iff_eq]
      rcases hh with h | h | h
      · exact Or.inl (Or.inl h)
      · exact Or.inl (Or.inr h)
      · exact Or.inr h
    simp [hnet, hnet']

theorem netunix_listen_validate_cases :
    netunixListenValidate (lit "unixgram") (some (lit "/tmp/s")) = .unknownNetwork ∧
    netunixListenValidate (lit "unix") none = .missingAddress ∧
    netunixListenValidate (lit "unix") (some []) = .missingAddress ∧
    netunixListenValidate (lit "UNIX") (some (lit "/tmp/s")) = .ok ∧
    netunixListenValidate (lit "unixpacket") (some (lit "/tmp/s")) = .ok := by decide

theorem netunix_listen_unixgram_accepts_only_unixgram (network : Str) :
    netunixListenUnixgramValidate network = .ok ↔ lowerStr network = lit "unixgram" := by
  unfold netunixListenUnixgramValidate
  by_cases h : lowerStr network = lit "unixgram"
  · simp [h]
  · simp [h]

theorem netunix_listen_unixgram_examples :
    netunixListenUnixgramValidate (lit "unixgram") = .ok ∧
    netunixListenUnixgramValidate (lit "UNIXGRAM") = .ok ∧
    netunixListenUnixgramValidate (lit "unix") = .unknownNetwork ∧
    netunixListenUnixgramValidate (lit "unixpacket") = .unknownNetwork := by decide

-- Listener and unixgram unlink flags: true iff path is non-empty and not abstract.
def netunixListenUnlink (path : Str) : Bool := netunixUnlinkWanted path
def netunixUnixgramUnlink (path : Str) : Bool := netunixUnlinkWanted path

theorem netunix_listen_unlink_examples :
    netunixListenUnlink (lit "/tmp/a") = true ∧
    netunixListenUnlink (lit "@x") = false ∧
    netunixListenUnlink [] = false ∧
    netunixUnixgramUnlink (lit "/tmp/a") = true ∧
    netunixUnixgramUnlink (lit "@x") = false ∧
    netunixUnixgramUnlink [] = false := by decide

-- Closed-state guard shared by conn/listener operations.
inductive NetunixStateResult where
  | ok
  | closedErr
  deriving DecidableEq, Repr

def netunixGuardClosed (closed : Bool) : NetunixStateResult :=
  if closed then .closedErr else .ok

theorem netunix_guard_closed_iff (closed : Bool) :
    netunixGuardClosed closed = .closedErr ↔ closed = true := by
  unfold netunixGuardClosed
  cases closed <;> decide

def netunixCloseStep (closed : Bool) : NetunixStateResult × Bool :=
  if closed then (.closedErr, true) else (.ok, true)

theorem netunix_close_once_then_reject :
    netunixCloseStep false = (.ok, true) ∧
    (netunixCloseStep (netunixCloseStep false).2).1 = .closedErr ∧
    netunixCloseStep true = (.closedErr, true) := by decide

def netunixEffectiveUnlink (flag : Bool) (path : Str) : Bool :=
  flag && netunixUnlinkWanted path

theorem netunix_effective_unlink_iff (flag : Bool) (path : Str) :
    netunixEffectiveUnlink flag path = true ↔
      flag = true ∧ path ≠ [] ∧ startsWith [cAt] path = false := by
  unfold netunixEffectiveUnlink
  simp [Bool.and_eq_true, netunix_unlink_wanted_iff]

-- ===========================================================================
-- 11. stdlib/platform/net/netip.x (uncovered helpers)
-- ===========================================================================

-- netip_parse_port_text: 1..5 ASCII digits, value <= 65535, leading zeros allowed.
def netipParsePortText (text : Str) : Int :=
  if text.length = 0 ∨ text.length > 5 then -1
  else
    match parseDigits text with
    | none => -1
    | some n => if n > 65535 then -1 else (n : Int)

theorem netip_parse_port_text_examples :
    netipParsePortText (lit "0") = 0 ∧
    netipParsePortText (lit "80") = 80 ∧
    netipParsePortText (lit "00080") = 80 ∧
    netipParsePortText (lit "65535") = 65535 ∧
    netipParsePortText (lit "65536") = -1 ∧
    netipParsePortText (lit "123456") = -1 ∧
    netipParsePortText (lit "") = -1 ∧
    netipParsePortText (lit "8x") = -1 ∧
    netipParsePortText (lit "-1") = -1 := by decide

theorem netip_parse_port_text_bounds (text : Str) :
    0 ≤ netipParsePortText text → netipParsePortText text ≤ 65535 := by
  unfold netipParsePortText
  by_cases hbad : text.length = 0 ∨ text.length > 5
  · rw [if_pos hbad]
    intro h
    omega
  · rw [if_neg hbad]
    cases hp : parseDigits text with
    | none =>
        intro h
        simp at h
    | some n =>
        dsimp only
        by_cases hn : n > 65535
        · intro h
          simp [hn] at h
        · intro _
          have hnle : n ≤ 65535 := by omega
          simp [hn]
          exact Int.ofNat_le.mpr hnle

theorem netip_parse_port_text_nonnegative_iff (text : Str) :
    0 ≤ netipParsePortText text ↔
      text.length ≥ 1 ∧ text.length ≤ 5 ∧
      (∃ n, parseDigits text = some n ∧ n ≤ 65535) := by
  unfold netipParsePortText
  by_cases hbad : text.length = 0 ∨ text.length > 5
  · rw [if_pos hbad]
    have hnot : ¬ (text.length ≥ 1 ∧ text.length ≤ 5 ∧
        (∃ n, parseDigits text = some n ∧ n ≤ 65535)) := by omega
    simp [hnot]
  · rw [if_neg hbad]
    have hlen : text.length ≥ 1 ∧ text.length ≤ 5 := by omega
    cases hp : parseDigits text with
    | none =>
        have hnone : ¬ (∃ n, parseDigits text = some n ∧ n ≤ 65535) := by
          intro h; rcases h with ⟨n, hn, _⟩; rw [hp] at hn; cases hn
        simp [hlen, hnone]
    | some n =>
        by_cases hn : n > 65535
        · have hnle : ¬ n ≤ 65535 := by omega
          simp [hn, hnle, hlen]
        · have hnle : n ≤ 65535 := by omega
          have hex : ∃ m, parseDigits text = some m ∧ m ≤ 65535 :=
            ⟨n, hp, hnle⟩
          simp [hn, hnle, hlen]

-- netip_parse_bits_text: 1..3 digits, no leading zeros (except "0"), result 0..999.
def netipBitsLeadingZero (text : Str) : Bool :=
  text.length > 1 && (match text with
    | [] => false
    | c :: _ => c == 48)

def netipParseBitsText (text : Str) : Int :=
  if text.length = 0 ∨ text.length > 3 then -1
  else if netipBitsLeadingZero text then -1
  else
    match parseDigits text with
    | none => -1
    | some n => (n : Int)

theorem netip_parse_bits_text_examples :
    netipParseBitsText (lit "0") = 0 ∧
    netipParseBitsText (lit "00") = -1 ∧
    netipParseBitsText (lit "01") = -1 ∧
    netipParseBitsText (lit "128") = 128 ∧
    netipParseBitsText (lit "999") = 999 ∧
    netipParseBitsText (lit "1000") = -1 ∧
    netipParseBitsText (lit "") = -1 ∧
    netipParseBitsText (lit "12a") = -1 := by decide

def pow10 : Nat → Nat
  | 0 => 1
  | k + 1 => 10 * pow10 k

theorem parseDigitsAux_bound_gen (acc : Nat) (s : Str) (n : Nat)
    (h : parseDigitsAux acc s = some n) :
    n < (acc + 1) * pow10 s.length := by
  induction s generalizing acc with
  | nil =>
      simp [parseDigitsAux] at h
      subst h
      simp [pow10]
  | cons c cs ih =>
      unfold parseDigitsAux at h
      by_cases hdig : isDigit c = true
      · simp only [hdig, if_true] at h
        have hc : 48 ≤ c ∧ c ≤ 57 := by
          unfold isDigit at hdig
          simp only [Bool.and_eq_true, decide_eq_true_eq] at hdig
          omega
        have hle9 : c - 48 ≤ 9 := by omega
        have hih := ih (acc * 10 + (c - 48)) h
        have hle : (acc * 10 + (c - 48) + 1) ≤ (acc + 1) * 10 := by omega
        have hlen : (c :: cs).length = cs.length + 1 := rfl
        rw [hlen, pow10]
        have hmul : (acc * 10 + (c - 48) + 1) * pow10 cs.length ≤
            ((acc + 1) * 10) * pow10 cs.length :=
          Nat.mul_le_mul hle (Nat.le_refl (pow10 cs.length))
        have hlt : n < ((acc + 1) * 10) * pow10 cs.length :=
          Nat.lt_of_lt_of_le hih hmul
        simpa [Nat.mul_assoc] using hlt
      · have hf : isDigit c = false := by cases hb : isDigit c <;> simp_all
        simp [hf] at h

theorem parse_digits_le_999 (text : Str) (n : Nat)
    (hlen : text.length ≤ 3) (h : parseDigits text = some n) : n ≤ 999 := by
  cases text with
  | nil => simp [parseDigits] at h
  | cons c cs =>
      unfold parseDigits at h
      by_cases hdig : isDigit c = true
      · simp only [hdig, if_true] at h
        have hc : 48 ≤ c ∧ c ≤ 57 := by
          unfold isDigit at hdig
          simp only [Bool.and_eq_true, decide_eq_true_eq] at hdig
          omega
        have hclen : cs.length ≤ 2 := by simp at hlen; omega
        have hbound := parseDigitsAux_bound_gen (c - 48) cs n h
        have hcsle : pow10 cs.length ≤ pow10 2 := by
          have : cs.length = 0 ∨ cs.length = 1 ∨ cs.length = 2 := by omega
          rcases this with h0 | h1 | h2
          · simp [h0, pow10]
          · simp [h1, pow10]
          · simp [h2, pow10]
        have hacc : c - 48 + 1 ≤ 10 := by omega
        have hmul : (c - 48 + 1) * pow10 cs.length ≤ 10 * pow10 2 := by
          have := Nat.mul_le_mul hacc hcsle
          simpa [pow10] using this
        have : n < 1000 := by
          have := Nat.lt_of_lt_of_le hbound hmul
          simpa [pow10] using this
        omega
      · have hf : isDigit c = false := by cases hb : isDigit c <;> simp_all
        simp [hf] at h

theorem netip_parse_bits_text_bounds (text : Str) :
    0 ≤ netipParseBitsText text → netipParseBitsText text ≤ 999 := by
  unfold netipParseBitsText
  by_cases hbad : text.length = 0 ∨ text.length > 3
  · rw [if_pos hbad]
    intro h
    omega
  · rw [if_neg hbad]
    by_cases hlead : netipBitsLeadingZero text = true
    · rw [if_pos hlead]
      intro h
      simp at h
    · rw [if_neg hlead]
      cases hp : parseDigits text with
      | none =>
          intro h
          simp at h
      | some n =>
          have hlen : text.length ≤ 3 := by omega
          have hbound := parse_digits_le_999 text n hlen hp
          intro _
          exact Int.ofNat_le.mpr hbound

-- netip_hex_group (same nibble-trimming rule as netsock_hex16)
def netipHexGroup (v : Nat) : Str := netsockHex16 v

theorem netip_hex_group_examples :
    netipHexGroup 0 = lit "0" ∧
    netipHexGroup 16 = lit "10" ∧
    netipHexGroup 0xdb8 = lit "db8" ∧
    netipHexGroup 0xffff = lit "ffff" := by decide

theorem netip_hex_group_length_bounds (v : Nat) :
    1 ≤ (netipHexGroup v).length ∧ (netipHexGroup v).length ≤ 4 :=
  netsock_hex16_length_bounds v

-- netip_prefix_from / bits / single-IP
structure NetipPrefixM where
  addrValid : Bool
  addrIs6 : Bool
  addrZone : Str
  bits : Int
  valid : Bool
  deriving DecidableEq, Repr

def netipPrefixBitsAllowed (a6 : Bool) (bits : Int) : Bool :=
  decide (0 ≤ bits) && decide (bits ≤ (if a6 then (128 : Int) else 32))

def netipPrefixFrom (av a6 : Bool) (zone : Str) (bits : Int) : NetipPrefixM :=
  if av && netipPrefixBitsAllowed a6 bits then
    { addrValid := av, addrIs6 := a6, addrZone := [], bits := bits, valid := true }
  else
    { addrValid := av, addrIs6 := a6, addrZone := zone, bits := -1, valid := false }

theorem netip_prefix_from_valid_iff (av a6 : Bool) (zone : Str) (bits : Int) :
    (netipPrefixFrom av a6 zone bits).valid = true ↔
      av = true ∧ 0 ≤ bits ∧ bits ≤ (if a6 then (128 : Int) else 32) := by
  unfold netipPrefixFrom
  by_cases hv : (av && netipPrefixBitsAllowed a6 bits) = true
  · have hparts : av = true ∧ 0 ≤ bits ∧ bits ≤ (if a6 then (128 : Int) else 32) := by
      unfold netipPrefixBitsAllowed at hv
      simp [Bool.and_eq_true, decide_eq_true_eq] at hv
      exact hv
    rw [if_pos hv]
    simp [hparts]
  · have hnot : ¬ (av = true ∧ 0 ≤ bits ∧ bits ≤ (if a6 then (128 : Int) else 32)) := by
      intro hp
      apply hv
      unfold netipPrefixBitsAllowed
      simp [Bool.and_eq_true, decide_eq_true_eq, hp]
    rw [if_neg hv]
    simp [hnot]

theorem netip_prefix_from_success_fields (av a6 : Bool) (zone : Str) (bits : Int)
    (h : (netipPrefixFrom av a6 zone bits).valid = true) :
    (netipPrefixFrom av a6 zone bits).addrZone = [] ∧
    (netipPrefixFrom av a6 zone bits).bits = bits ∧ av = true := by
  have hp := (netip_prefix_from_valid_iff av a6 zone bits).mp h
  unfold netipPrefixFrom
  have hv : (av && netipPrefixBitsAllowed a6 bits) = true := by
    unfold netipPrefixBitsAllowed
    simp [Bool.and_eq_true, decide_eq_true_eq, hp.1, hp.2.1, hp.2.2]
  rw [if_pos hv]
  exact ⟨rfl, rfl, hp.1⟩

theorem netip_prefix_from_invalid_addr (a6 : Bool) (zone : Str) (bits : Int) :
    (netipPrefixFrom false a6 zone bits).valid = false ∧
    (netipPrefixFrom false a6 zone bits).bits = -1 ∧
    (netipPrefixFrom false a6 zone bits).addrZone = zone := by
  unfold netipPrefixFrom
  simp

theorem netip_prefix_from_rejects_bad_bits :
    (netipPrefixFrom true false [] (-1)).valid = false ∧
    (netipPrefixFrom true false [] 33).valid = false ∧
    (netipPrefixFrom true true [] 129).valid = false ∧
    (netipPrefixFrom true false [] 32).valid = true ∧
    (netipPrefixFrom true true [] 128).valid = true := by decide

def netipPrefixBitsM (p : NetipPrefixM) : Int :=
  if p.valid then p.bits else -1

theorem netip_prefix_bits_invalid (p : NetipPrefixM) (h : p.valid = false) :
    netipPrefixBitsM p = -1 := by
  simp [netipPrefixBitsM, h]

theorem netip_prefix_bits_valid (p : NetipPrefixM) (h : p.valid = true) :
    netipPrefixBitsM p = p.bits := by
  simp [netipPrefixBitsM, h]

theorem netip_prefix_bits_roundtrip (av a6 : Bool) (zone : Str) (bits : Int)
    (h : (netipPrefixFrom av a6 zone bits).valid = true) :
    netipPrefixBitsM (netipPrefixFrom av a6 zone bits) = bits := by
  have hp := (netip_prefix_from_valid_iff av a6 zone bits).mp h
  have hv : (netipPrefixFrom av a6 zone bits).valid = true := h
  simp [netipPrefixBitsM, hv]
  have := (netip_prefix_from_success_fields av a6 zone bits h).2.1
  exact this

theorem netip_prefix_bits_invalid_const (zone : Str) (bits : Int) :
    netipPrefixBitsM (netipPrefixFrom false false zone bits) = -1 := by
  have hinv := (netip_prefix_from_invalid_addr false zone bits).1
  exact netip_prefix_bits_invalid _ hinv

def netipPrefixIsSingleIP (p : NetipPrefixM) : Bool :=
  p.valid && p.addrValid && (p.bits == (if p.addrIs6 then (128 : Int) else 32))

theorem netip_prefix_is_single_ip_iff (p : NetipPrefixM) :
    netipPrefixIsSingleIP p = true ↔
      p.valid = true ∧ p.addrValid = true ∧
      p.bits = (if p.addrIs6 then (128 : Int) else 32) := by
  unfold netipPrefixIsSingleIP
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

theorem netip_prefix_is_single_ip_examples :
    netipPrefixIsSingleIP (netipPrefixFrom true false [] 32) = true ∧
    netipPrefixIsSingleIP (netipPrefixFrom true false [] 24) = false ∧
    netipPrefixIsSingleIP (netipPrefixFrom true true [] 128) = true ∧
    netipPrefixIsSingleIP (netipPrefixFrom true true [] 127) = false ∧
    netipPrefixIsSingleIP (netipPrefixFrom false false [] 32) = false := by decide

-- netip_addr_port_compare: compare addresses, then ports
def netipAddrPortCompare (addrCmp p1 p2 : Int) : Int :=
  if addrCmp ≠ 0 then addrCmp
  else if p1 < p2 then -1
  else if p1 > p2 then 1
  else 0

theorem netip_addr_port_compare_addr_precedence (c p1 p2 : Int) (h : c ≠ 0) :
    netipAddrPortCompare c p1 p2 = c := by
  unfold netipAddrPortCompare
  simp [h]

theorem netip_addr_port_compare_same_addr (p1 p2 : Int) :
    netipAddrPortCompare 0 p1 p2 =
      (if p1 < p2 then -1 else if p1 > p2 then 1 else 0) := by
  unfold netipAddrPortCompare
  simp

theorem netip_addr_port_compare_lt_iff (p1 p2 : Int) :
    netipAddrPortCompare 0 p1 p2 = -1 ↔ p1 < p2 := by
  rw [netip_addr_port_compare_same_addr]
  by_cases h : p1 < p2
  · simp [h]
  · by_cases h2 : p1 > p2 <;> simp [h, h2] <;> omega

theorem netip_addr_port_compare_zero_iff (p1 p2 : Int) :
    netipAddrPortCompare 0 p1 p2 = 0 ↔ p1 = p2 := by
  rw [netip_addr_port_compare_same_addr]
  by_cases h1 : p1 < p2
  · simp [h1]
    omega
  · by_cases h2 : p1 > p2
    · simp [h1, h2]
      omega
    · have heq : p1 = p2 := by omega
      simp [h1, h2, heq]

-- netip_is_v4_in6_raw: valid IPv6 with 10 zero bytes then ff ff
def netipIsV4In6 (valid is6 : Bool) (octets : Str) : Bool :=
  if !valid || !is6 then false
  else allOf (fun c => c == 0) (octets.take 10) &&
       (byteAtN octets 10 == 255) && (byteAtN octets 11 == 255)

theorem netip_is_v4_in6_iff (valid is6 : Bool) (octets : Str) :
    netipIsV4In6 valid is6 octets = true ↔
      valid = true ∧ is6 = true ∧
      allOf (fun c => c == 0) (octets.take 10) = true ∧
      byteAtN octets 10 = 255 ∧ byteAtN octets 11 = 255 := by
  cases valid with
  | false => simp [netipIsV4In6]
  | true =>
      cases is6 with
      | false => simp [netipIsV4In6]
      | true =>
          simp [netipIsV4In6, Bool.and_eq_true, beq_iff_eq, and_assoc]

def v4in6Octets (tail : Str) : Str :=
  [0,0,0,0,0,0,0,0,0,0,255,255] ++ tail

theorem netip_is_v4_in6_examples :
    netipIsV4In6 true true (v4in6Octets [1,2,3,4]) = true ∧
    netipIsV4In6 false true (v4in6Octets [1,2,3,4]) = false ∧
    netipIsV4In6 true false (v4in6Octets [1,2,3,4]) = false ∧
    netipIsV4In6 true true (v4in6Octets []) = true := by decide

-- netip_format_raw
def netipFormatRawM (valid is6 : Bool) (octets zone : Str) : Str :=
  if !valid then lit "invalid IP"
  else if is6 then
    let text :=
      if netipIsV4In6 valid is6 octets then
        lit "::ffff:" ++ netsockFormatV4 octets 12
      else netsockFormatIpv6 octets 0
    if zone ≠ [] then text ++ [cPercent] ++ zone else text
  else netsockFormatV4 octets 0

theorem netip_format_raw_invalid (is6 : Bool) (octets zone : Str) :
    netipFormatRawM false is6 octets zone = lit "invalid IP" := by
  unfold netipFormatRawM
  simp

theorem netip_format_raw_examples :
    netipFormatRawM true false [1,2,3,4] [] = lit "1.2.3.4" ∧
    netipFormatRawM true false [1,2,3,4] (lit "ignored") = lit "1.2.3.4" ∧
    netipFormatRawM true true (v4in6Octets [1,2,3,4]) [] = lit "::ffff:1.2.3.4" ∧
    netipFormatRawM true true (ipv6BytesFromGroups [0,0,0,0,0,0,0,1]) [] = lit "::1" ∧
    netipFormatRawM true true (ipv6BytesFromGroups [0,0,0,0,0,0,0,1]) (lit "eth0") =
      lit "::1%eth0" := by decide

theorem netip_format_raw_v6_zone_append (octets zone : Str) (hz : zone ≠ []) :
    netipFormatRawM true true octets zone =
      netipFormatRawM true true octets [] ++ [cPercent] ++ zone := by
  unfold netipFormatRawM
  simp [hz]

-- netip_parse_text zone split (first '%' splits base and non-empty zone)
def netipZoneSplit (text : Str) : Option (Str × Str) :=
  match findChar cPercent text with
  | none => some (text, [])
  | some pos =>
      let zone := text.drop (pos + 1)
      if zone = [] then none else some (text.take pos, zone)

theorem netip_zone_split_no_percent (text : Str)
    (h : findChar cPercent text = none) :
    netipZoneSplit text = some (text, []) := by
  unfold netipZoneSplit
  simp [h]

theorem netip_zone_split_examples :
    netipZoneSplit (lit "1.2.3.4") = some (lit "1.2.3.4", []) ∧
    netipZoneSplit (lit "fe80::1%eth0") = some (lit "fe80::1", lit "eth0") ∧
    netipZoneSplit (lit "fe80::1%") = none ∧
    netipZoneSplit (lit "a%b%c") = some (lit "a", lit "b%c") := by decide

theorem netip_zone_split_zone_nonempty (text base zone : Str)
    (h : netipZoneSplit text = some (base, zone))
    (hfind : ∃ pos, findChar cPercent text = some pos) :
    zone ≠ [] := by
  unfold netipZoneSplit at h
  rcases hfind with ⟨pos, hpos⟩
  simp only [hpos] at h
  by_cases hz : text.drop (pos + 1) = []
  · simp [hz] at h
  · simp only [hz, if_false, Option.some.injEq, Prod.mk.injEq] at h
    have hzeq : text.drop (pos + 1) = zone := h.2
    intro hz0
    rw [hz0] at hzeq
    exact hz hzeq

-- netip_zeros: non-positive count yields empty bytes
def zerosN : Nat → Str
  | 0 => []
  | k + 1 => 0 :: zerosN k

def netipZeros (count : Int) : Str :=
  if count ≤ 0 then [] else zerosN count.toNat

theorem zerosN_length (k : Nat) : (zerosN k).length = k := by
  induction k with
  | zero => rfl
  | succ k ih => simp [zerosN, ih]

theorem zerosN_all_zero (k : Nat) : ∀ c ∈ zerosN k, c = 0 := by
  induction k with
  | zero => simp [zerosN]
  | succ k ih =>
      intro c hc
      simp only [zerosN, List.mem_cons] at hc
      rcases hc with h | h
      · exact h
      · exact ih c h

theorem netip_zeros_nonpositive (count : Int) (h : count ≤ 0) :
    netipZeros count = [] := by
  unfold netipZeros
  simp [h]

theorem netip_zeros_length (count : Int) :
    (netipZeros count).length =
      (if count ≤ 0 then 0 else count.toNat) := by
  unfold netipZeros
  by_cases h : count ≤ 0
  · simp [h]
  · simp [h, zerosN_length]

theorem netip_zeros_examples :
    netipZeros (-3) = [] ∧
    netipZeros 0 = [] ∧
    netipZeros 4 = [0,0,0,0] ∧
    (netipZeros 16).length = 16 := by decide

-- ===========================================================================
-- 12. stdlib/platform/sync/sync.x
-- ===========================================================================

inductive MemOrder where
  | relaxed
  | consume
  | acquire
  | release
  | acquireRelease
  | sequential
  deriving DecidableEq, Repr

def syncOrderCode : MemOrder → Nat
  | .relaxed => 0
  | .consume => 1
  | .acquire => 1
  | .release => 2
  | .acquireRelease => 3
  | .sequential => 4

theorem sync_order_code_values :
    syncOrderCode .relaxed = 0 ∧
    syncOrderCode .consume = 1 ∧
    syncOrderCode .acquire = 1 ∧
    syncOrderCode .release = 2 ∧
    syncOrderCode .acquireRelease = 3 ∧
    syncOrderCode .sequential = 4 := by decide

theorem sync_order_code_consume_acquire :
    syncOrderCode .consume = syncOrderCode .acquire := rfl

theorem sync_order_code_agree_iff (a b : MemOrder) :
    syncOrderCode a = syncOrderCode b ↔
      a = b ∨ (a = .consume ∧ b = .acquire) ∨
        (a = .acquire ∧ b = .consume) := by
  cases a <;> cases b <;> simp [syncOrderCode]

theorem sync_order_code_bounded (a : MemOrder) : syncOrderCode a ≤ 4 := by
  cases a <;> decide

-- sync_atomic_integer_or/and/xor call the runtime atomic RMW intrinsics
-- (_runtime_sync_atomic_int_or/and/xor): they atomically update memory and
-- return the previous value.  The runtime implements the bitwise intrinsics
-- with sequentially consistent semantics regardless of the requested order.
def syncAtomicOrStep (v mask : Nat) : Nat × Nat := (v, v ||| mask)
def syncAtomicAndStep (v mask : Nat) : Nat × Nat := (v, v &&& mask)
def syncAtomicXorStep (v mask : Nat) : Nat × Nat := (v, v ^^^ mask)

theorem sync_atomic_or_rmw_returns_previous (v mask : Nat) :
    (syncAtomicOrStep v mask).1 = v ∧ (syncAtomicOrStep v mask).2 = v ||| mask :=
  ⟨rfl, rfl⟩

theorem sync_atomic_and_rmw_returns_previous (v mask : Nat) :
    (syncAtomicAndStep v mask).1 = v ∧ (syncAtomicAndStep v mask).2 = v &&& mask :=
  ⟨rfl, rfl⟩

theorem sync_atomic_xor_rmw_returns_previous (v mask : Nat) :
    (syncAtomicXorStep v mask).1 = v ∧ (syncAtomicXorStep v mask).2 = v ^^^ mask :=
  ⟨rfl, rfl⟩

theorem sync_atomic_or_step_reads_old (v mask : Nat) :
    (syncAtomicOrStep v mask).1 = v := rfl

theorem sync_atomic_or_step_result (v mask : Nat) :
    (syncAtomicOrStep v mask).2 = v ||| mask := rfl

theorem sync_atomic_or_idempotent (v mask : Nat) :
    (syncAtomicOrStep (syncAtomicOrStep v mask).2 mask).2 = v ||| mask := by
  unfold syncAtomicOrStep
  dsimp only
  rw [Nat.or_assoc, Nat.or_self]

theorem sync_atomic_and_idempotent (v mask : Nat) :
    (syncAtomicAndStep (syncAtomicAndStep v mask).2 mask).2 = v &&& mask := by
  unfold syncAtomicAndStep
  dsimp only
  rw [Nat.and_assoc, Nat.and_self]

theorem sync_atomic_xor_involution (v mask : Nat) :
    (syncAtomicXorStep (syncAtomicXorStep v mask).2 mask).2 = v := by
  unfold syncAtomicXorStep
  dsimp only
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem sync_atomic_masks_with_zero (v : Nat) :
    (syncAtomicOrStep v 0).2 = v ∧
    (syncAtomicAndStep v 0).2 = 0 ∧
    (syncAtomicXorStep v 0).2 = v := by
  unfold syncAtomicOrStep syncAtomicAndStep syncAtomicXorStep
  simp

theorem sync_atomic_masks_examples :
    (syncAtomicOrStep 12 3).2 = 15 ∧
    (syncAtomicAndStep 12 10).2 = 8 ∧
    (syncAtomicXorStep 12 10).2 = 6 := by decide

-- ===========================================================================
-- 13. stdlib/platform/sync/atomic_ext.x
-- ===========================================================================

def atomicOptionEq : Option Nat → Option Nat → Bool
  | none, none => true
  | some a, some b => a == b
  | none, some _ => false
  | some _, none => false

theorem atomic_option_equal_iff (a b : Option Nat) :
    atomicOptionEq a b = true ↔ a = b := by
  cases a <;> cases b <;> simp [atomicOptionEq, beq_iff_eq]

def atomicRefLoad (v : Option Nat) : Option Nat := v
def atomicRefStore (_v : Option Nat) (x : Option Nat) : Option Nat := x
def atomicRefSwap (v x : Option Nat) : Option Nat × Option Nat := (v, x)
def atomicRefCAS (v expected desired : Option Nat) : Bool × Option Nat :=
  if atomicOptionEq v expected then (true, desired) else (false, v)

theorem atomic_ref_load_current (v : Option Nat) : atomicRefLoad v = v := rfl

theorem atomic_ref_store_then_load (v x : Option Nat) :
    atomicRefLoad (atomicRefStore v x) = x := rfl

theorem atomic_ref_swap_returns_previous (v x : Option Nat) :
    (atomicRefSwap v x).1 = v ∧ (atomicRefSwap v x).2 = x :=
  ⟨rfl, rfl⟩

theorem atomic_ref_swap_then_load (v x : Option Nat) :
    atomicRefLoad (atomicRefSwap v x).2 = x := rfl

theorem atomic_ref_cas_success_iff (v expected desired : Option Nat) :
    (atomicRefCAS v expected desired).1 = true ↔
      atomicOptionEq v expected = true := by
  unfold atomicRefCAS
  by_cases h : atomicOptionEq v expected = true
  · simp [h]
  · have hf : atomicOptionEq v expected = false := by
      cases hb : atomicOptionEq v expected <;> simp_all
    simp [hf]

theorem atomic_ref_cas_success_updates (v expected desired : Option Nat)
    (h : atomicOptionEq v expected = true) :
    atomicRefCAS v expected desired = (true, desired) := by
  unfold atomicRefCAS
  simp [h]

theorem atomic_ref_cas_failure_preserves (v expected desired : Option Nat)
    (h : atomicOptionEq v expected = false) :
    atomicRefCAS v expected desired = (false, v) := by
  unfold atomicRefCAS
  simp [h]

theorem atomic_ref_cas_current_succeeds (v desired : Option Nat) :
    atomicRefCAS v v desired = (true, desired) := by
  have h : atomicOptionEq v v = true := (atomic_option_equal_iff v v).mpr rfl
  exact atomic_ref_cas_success_updates v v desired h

theorem atomic_ref_cas_wrong_expected_fails (v expected desired : Option Nat)
    (h : expected ≠ v) :
    atomicRefCAS v expected desired = (false, v) := by
  have hne : atomicOptionEq v expected ≠ true := by
    intro htrue
    exact h ((atomic_option_equal_iff v expected).mp htrue).symm
  have hf : atomicOptionEq v expected = false := by
    cases hb : atomicOptionEq v expected <;> simp_all
  exact atomic_ref_cas_failure_preserves v expected desired hf

-- AtomicValue has the identical Option-cell lock-protected semantics.
def atomicValueLoad (v : Option Nat) : Option Nat := atomicRefLoad v
def atomicValueStore (v x : Option Nat) : Option Nat := atomicRefStore v x
def atomicValueSwap (v x : Option Nat) : Option Nat × Option Nat := atomicRefSwap v x
def atomicValueCAS (v expected desired : Option Nat) : Bool × Option Nat :=
  atomicRefCAS v expected desired

theorem atomic_value_cas_same_as_ref (v expected desired : Option Nat) :
    atomicValueCAS v expected desired = atomicRefCAS v expected desired := rfl

theorem atomic_value_store_load (v x : Option Nat) :
    atomicValueLoad (atomicValueStore v x) = x := rfl

theorem atomic_value_swap_previous (v x : Option Nat) :
    atomicValueSwap v x = (v, x) := rfl

-- ===========================================================================
-- 14. stdlib/platform/sync/context.x
-- ===========================================================================

structure CtxValueM where
  kind : Str
  text : Str
  integerValue : Int
  flag : Bool
  deriving DecidableEq, Repr

structure CtxFrame where
  values : List (Str × CtxValueM)
  deadline : Option Int
  cancelled : Bool
  cause : Option Nat
  detached : Bool
  callbacks : List Nat
  deriving DecidableEq, Repr

abbrev CtxChain := List CtxFrame

def ctxEmptyFrame : CtxFrame :=
  { values := [], deadline := none, cancelled := false, cause := none,
    detached := false, callbacks := [] }

def ctxRoot : CtxChain := [ctxEmptyFrame]
def ctxChild (parent : CtxChain) : CtxChain := ctxEmptyFrame :: parent
def ctxWithDeadline (parent : CtxChain) (d : Int) : CtxChain :=
  { ctxEmptyFrame with deadline := some d } :: parent
def ctxWithoutCancel (parent : CtxChain) : CtxChain :=
  { ctxEmptyFrame with detached := true } :: parent
def ctxWithValue (parent : CtxChain) (key : Str) (v : CtxValueM) : CtxChain :=
  { ctxEmptyFrame with values := [(key, v)] } :: parent

def lookupValues (key : Str) : List (Str × CtxValueM) → Option CtxValueM
  | [] => none
  | (k, v) :: rest => if k = key then some v else lookupValues key rest

def ctxValue (key : Str) : CtxChain → Option CtxValueM
  | [] => none
  | f :: fs =>
      match lookupValues key f.values with
      | some v => some v
      | none => ctxValue key fs

theorem ctx_value_root_none (key : Str) : ctxValue key ctxRoot = none := by
  simp [ctxValue, ctxRoot, ctxEmptyFrame, lookupValues]

theorem ctx_value_framed_hit (key : Str) (f : CtxFrame) (fs : CtxChain)
    (v : CtxValueM) (h : lookupValues key f.values = some v) :
    ctxValue key (f :: fs) = some v := by
  unfold ctxValue
  rw [h]

theorem ctx_value_framed_miss (key : Str) (f : CtxFrame) (fs : CtxChain)
    (h : lookupValues key f.values = none) :
    ctxValue key (f :: fs) = ctxValue key fs := by
  cases fs with
  | nil =>
      unfold ctxValue
      rw [h]
      rfl
  | cons g gs =>
      unfold ctxValue
      rw [h]
      rfl

theorem ctx_lookup_head_hit (key : Str) (v : CtxValueM)
    (rest : List (Str × CtxValueM)) :
    lookupValues key ((key, v) :: rest) = some v := by
  simp [lookupValues]

theorem ctx_value_first_duplicate_wins (key : Str) (v1 v2 : CtxValueM)
    (rest : List (Str × CtxValueM)) :
    lookupValues key ((key, v1) :: (key, v2) :: rest) = some v1 := by
  simp [lookupValues]

theorem ctx_lookup_skip_head (key k : Str) (v : CtxValueM)
    (rest : List (Str × CtxValueM)) (h : k ≠ key) :
    lookupValues key ((k, v) :: rest) = lookupValues key rest := by
  simp [lookupValues, h]

theorem ctx_value_with_value_hit (parent : CtxChain) (key : Str) (v : CtxValueM) :
    ctxValue key (ctxWithValue parent key v) = some v := by
  apply ctx_value_framed_hit
  simp [ctxWithValue, ctxEmptyFrame, lookupValues]

theorem ctx_value_with_value_miss (parent : CtxChain) (key key2 : Str)
    (v : CtxValueM) (h : key2 ≠ key) :
    ctxValue key2 (ctxWithValue parent key v) = ctxValue key2 parent := by
  apply ctx_value_framed_miss
  have hne : key ≠ key2 := fun he => h he.symm
  simp [ctxWithValue, ctxEmptyFrame, lookupValues, hne]

theorem ctx_value_child_falls_back_to_parent (parent : CtxChain) (key : Str) :
    ctxValue key (ctxChild parent) = ctxValue key parent := by
  apply ctx_value_framed_miss
  simp [ctxChild, ctxEmptyFrame, lookupValues]

theorem ctx_value_detached_exposes_parent (parent : CtxChain) (key : Str)
    (v : CtxValueM) (h : ctxValue key parent = some v) :
    ctxValue key (ctxWithoutCancel parent) = some v := by
  have hmiss : ctxValue key (ctxWithoutCancel parent) = ctxValue key parent := by
    unfold ctxWithoutCancel
    apply ctx_value_framed_miss
    rfl
  rw [hmiss, h]

def ctxDeadline : CtxChain → Option Int
  | [] => none
  | f :: fs =>
      match f.deadline with
      | some d => some d
      | none => if f.detached then none else ctxDeadline fs

theorem ctx_deadline_nil : ctxDeadline [] = none := rfl

theorem ctx_deadline_own_wins (f : CtxFrame) (fs : CtxChain) (d : Int)
    (h : f.deadline = some d) : ctxDeadline (f :: fs) = some d := by
  unfold ctxDeadline
  rw [h]

theorem ctx_deadline_detached_no_own (f : CtxFrame) (fs : CtxChain)
    (hd : f.deadline = none) (hdet : f.detached = true) :
    ctxDeadline (f :: fs) = none := by
  unfold ctxDeadline
  simp [hd, hdet]

theorem ctx_deadline_inherits (f : CtxFrame) (fs : CtxChain)
    (hd : f.deadline = none) (hdet : f.detached = false) :
    ctxDeadline (f :: fs) = ctxDeadline fs := by
  cases fs with
  | nil =>
      unfold ctxDeadline
      simp [hd, hdet]
      rfl
  | cons g gs =>
      unfold ctxDeadline
      simp [hd, hdet]
      rfl

theorem ctx_deadline_with_deadline (parent : CtxChain) (d : Int) :
    ctxDeadline (ctxWithDeadline parent d) = some d := by
  apply ctx_deadline_own_wins
  rfl

theorem ctx_deadline_without_cancel_none (parent : CtxChain) :
    ctxDeadline (ctxWithoutCancel parent) = none := by
  apply ctx_deadline_detached_no_own
  · rfl
  · rfl

theorem ctx_deadline_detached_ignores_parent_deadline (parent : CtxChain) (d : Int) :
    ctxDeadline (ctxWithoutCancel [{ ctxEmptyFrame with deadline := some d }]) = none :=
  ctx_deadline_without_cancel_none _

def ctxDeadlinePassed (now : Int) (chain : CtxChain) : Bool :=
  match ctxDeadline chain with
  | some d => decide (now ≥ d)
  | none => false

theorem ctx_deadline_passed_none (now : Int) (chain : CtxChain)
    (h : ctxDeadline chain = none) : ctxDeadlinePassed now chain = false := by
  unfold ctxDeadlinePassed
  rw [h]

theorem ctx_deadline_passed_iff (now : Int) (chain : CtxChain) (d : Int)
    (h : ctxDeadline chain = some d) :
    ctxDeadlinePassed now chain = true ↔ now ≥ d := by
  unfold ctxDeadlinePassed
  rw [h]
  simp

theorem ctx_deadline_passed_with_deadline (now d : Int) (parent : CtxChain) :
    ctxDeadlinePassed now (ctxWithDeadline parent d) = decide (now ≥ d) := by
  unfold ctxDeadlinePassed
  rw [ctx_deadline_with_deadline]

def ctxDone (now : Int) : CtxChain → Bool
  | [] => false
  | f :: fs =>
      if f.cancelled then true
      else if ctxDeadlinePassed now (f :: fs) then true
      else if f.detached then false
      else ctxDone now fs

theorem ctx_done_nil (now : Int) : ctxDone now [] = false := rfl

theorem ctx_done_cancelled (now : Int) (f : CtxFrame) (fs : CtxChain)
    (h : f.cancelled = true) : ctxDone now (f :: fs) = true := by
  unfold ctxDone
  simp [h]

theorem ctx_done_deadline_passed (now : Int) (f : CtxFrame) (fs : CtxChain)
    (hc : f.cancelled = false)
    (hp : ctxDeadlinePassed now (f :: fs) = true) :
    ctxDone now (f :: fs) = true := by
  unfold ctxDone
  simp [hc, hp]

theorem ctx_done_detached (now : Int) (f : CtxFrame) (fs : CtxChain)
    (hc : f.cancelled = false)
    (hp : ctxDeadlinePassed now (f :: fs) = false)
    (hd : f.detached = true) :
    ctxDone now (f :: fs) = false := by
  unfold ctxDone
  simp [hc, hp, hd]

theorem ctx_done_inherits_parent (now : Int) (f : CtxFrame) (fs : CtxChain)
    (hc : f.cancelled = false)
    (hp : ctxDeadlinePassed now (f :: fs) = false)
    (hd : f.detached = false) :
    ctxDone now (f :: fs) = ctxDone now fs := by
  cases fs with
  | nil =>
      unfold ctxDone
      simp [hc, hp, hd]
      rfl
  | cons g gs =>
      simp [ctxDone, hc, hp, hd]

theorem ctx_done_without_cancel_false (now : Int) (parent : CtxChain) :
    ctxDone now (ctxWithoutCancel parent) = false := by
  unfold ctxDone ctxDeadlinePassed
  simp [ctxWithoutCancel, ctxEmptyFrame, ctxDeadline]

theorem ctx_done_detached_ignores_parent_cancel (now : Int) (parent : CtxChain) :
    ctxDone now (ctxWithoutCancel (ctxChild parent)) = false :=
  ctx_done_without_cancel_false now (ctxChild parent)

theorem ctx_done_with_deadline_passed (now : Int) (parent : CtxChain) (d : Int)
    (h : now ≥ d) : ctxDone now (ctxWithDeadline parent d) = true := by
  unfold ctxDone ctxDeadlinePassed
  simp [ctxWithDeadline, ctxEmptyFrame, ctxDeadline, h]

def ctxCancelErr : Nat := 1
def ctxDeadlineErr : Nat := 2

def ctxCause (now : Int) : CtxChain → Option Nat
  | [] => none
  | f :: fs =>
      if f.cancelled then f.cause
      else if ctxDeadlinePassed now (f :: fs) then some ctxDeadlineErr
      else if f.detached then none
      else ctxCause now fs

theorem ctx_cause_cancelled (now : Int) (f : CtxFrame) (fs : CtxChain)
    (h : f.cancelled = true) : ctxCause now (f :: fs) = f.cause := by
  unfold ctxCause
  simp [h]

theorem ctx_cause_cancelled_precedence (now : Int) (f : CtxFrame) (fs : CtxChain)
    (hc : f.cancelled = true) (hc0 : f.cause = none) :
    ctxCause now (f :: fs) = none := by
  rw [ctx_cause_cancelled now f fs hc, hc0]

theorem ctx_cause_deadline_passed (now : Int) (f : CtxFrame) (fs : CtxChain)
    (hc : f.cancelled = false)
    (hp : ctxDeadlinePassed now (f :: fs) = true) :
    ctxCause now (f :: fs) = some ctxDeadlineErr := by
  unfold ctxCause
  simp [hc, hp]

theorem ctx_cause_detached_none (now : Int) (f : CtxFrame) (fs : CtxChain)
    (hc : f.cancelled = false)
    (hp : ctxDeadlinePassed now (f :: fs) = false)
    (hd : f.detached = true) :
    ctxCause now (f :: fs) = none := by
  unfold ctxCause
  simp [hc, hp, hd]

theorem ctx_cause_inherits_parent (now : Int) (f : CtxFrame) (fs : CtxChain)
    (hc : f.cancelled = false)
    (hp : ctxDeadlinePassed now (f :: fs) = false)
    (hd : f.detached = false) :
    ctxCause now (f :: fs) = ctxCause now fs := by
  cases fs with
  | nil =>
      unfold ctxCause
      simp [hc, hp, hd]
      rfl
  | cons g gs =>
      unfold ctxCause
      simp [hc, hp, hd]
      rfl

theorem ctx_cause_without_cancel_none (now : Int) (parent : CtxChain) :
    ctxCause now (ctxWithoutCancel parent) = none := by
  unfold ctxCause ctxDeadlinePassed
  simp [ctxWithoutCancel, ctxEmptyFrame, ctxDeadline]

theorem ctx_cause_detached_parent_cancel_ignored (now : Int) (c : Nat) :
    ctxCause now (ctxWithoutCancel [{ ctxEmptyFrame with cancelled := true, cause := some c }]) = none :=
  ctx_cause_without_cancel_none now _

theorem ctx_error_codes_distinct : ctxCancelErr ≠ ctxDeadlineErr := by decide

def ctxCancelWith (cause : Nat) : CtxChain → CtxChain × Nat
  | [] => ([], 0)
  | f :: fs =>
      if f.cancelled then (f :: fs, 0)
      else ({ f with cancelled := true, cause := some cause } :: fs, f.callbacks.length)

theorem ctx_cancel_first_sets_flag (f : CtxFrame) (fs : CtxChain) (c : Nat)
    (h : f.cancelled = false) :
    (ctxCancelWith c (f :: fs)).1 =
      ({ f with cancelled := true, cause := some c } :: fs) ∧
    (ctxCancelWith c (f :: fs)).2 = f.callbacks.length := by
  unfold ctxCancelWith
  simp [h]

theorem ctx_cancel_already_cancelled (f : CtxFrame) (fs : CtxChain) (c : Nat)
    (h : f.cancelled = true) :
    ctxCancelWith c (f :: fs) = (f :: fs, 0) := by
  unfold ctxCancelWith
  simp [h]

theorem ctx_cancel_idempotent (f : CtxFrame) (fs : CtxChain) (c1 c2 : Nat)
    (h : f.cancelled = false) :
    (ctxCancelWith c2 (ctxCancelWith c1 (f :: fs)).1).1 =
      (ctxCancelWith c1 (f :: fs)).1 ∧
    (ctxCancelWith c2 (ctxCancelWith c1 (f :: fs)).1).2 = 0 := by
  have h1 : (ctxCancelWith c1 (f :: fs)).1 =
      { f with cancelled := true, cause := some c1 } :: fs :=
    (ctx_cancel_first_sets_flag f fs c1 h).1
  rw [h1]
  unfold ctxCancelWith
  simp

def ctxAfterFuncStep (now : Int) (cb : Nat) : CtxChain → Bool × CtxChain
  | [] => (true, [])
  | f :: fs =>
      if ctxDone now (f :: fs) then (true, f :: fs)
      else (false, { f with callbacks := f.callbacks ++ [cb] } :: fs)

theorem ctx_after_func_immediate (now : Int) (cb : Nat)
    (f : CtxFrame) (fs : CtxChain) (h : ctxDone now (f :: fs) = true) :
    ctxAfterFuncStep now cb (f :: fs) = (true, f :: fs) := by
  unfold ctxAfterFuncStep
  simp [h]

theorem ctx_after_func_enqueue (now : Int) (cb : Nat)
    (f : CtxFrame) (fs : CtxChain) (h : ctxDone now (f :: fs) = false) :
    ctxAfterFuncStep now cb (f :: fs) =
      (false, { f with callbacks := f.callbacks ++ [cb] } :: fs) := by
  unfold ctxAfterFuncStep
  simp [h]

theorem ctx_after_func_enqueue_extends_callbacks (now : Int) (cb : Nat)
    (f : CtxFrame) (fs : CtxChain) (h : ctxDone now (f :: fs) = false) :
    ((ctxAfterFuncStep now cb (f :: fs)).2.head?.bind (fun f' => some f'.callbacks)) =
      some (f.callbacks ++ [cb]) := by
  rw [ctx_after_func_enqueue now cb f fs h]
  rfl

-- ===========================================================================
-- 15. stdlib/platform/sync/sync_ext.x
-- ===========================================================================

abbrev MapN := Nat → Option Nat

def mapEmpty : MapN := fun _ => none
def mapLoad (m : MapN) (k : Nat) : Option Nat := m k
def mapStore (m : MapN) (k v : Nat) : MapN :=
  fun x => if x = k then some v else m x
def mapDelete (m : MapN) (k : Nat) : MapN :=
  fun x => if x = k then none else m x
def mapClear (_m : MapN) : MapN := fun _ => none
def mapLoadOrStore (m : MapN) (k v : Nat) : MapN × Nat :=
  match m k with
  | some old => (m, old)
  | none => (mapStore m k v, v)
def mapLoadAndDelete (m : MapN) (k : Nat) : MapN × Option Nat :=
  (mapDelete m k, m k)
def mapSwap (m : MapN) (k v : Nat) : MapN × Option Nat :=
  (mapStore m k v, m k)
def mapCAS (m : MapN) (k old new : Nat) : Bool × MapN :=
  match m k with
  | some cur => if cur = old then (true, mapStore m k new) else (false, m)
  | none => (false, m)
def mapCAD (m : MapN) (k old : Nat) : Bool × MapN :=
  match m k with
  | some cur => if cur = old then (true, mapDelete m k) else (false, m)
  | none => (false, m)

theorem sync_ext_map_load_store_same (m : MapN) (k v : Nat) :
    mapLoad (mapStore m k v) k = some v := by
  simp [mapLoad, mapStore]

theorem sync_ext_map_store_other (m : MapN) (k j v : Nat) (h : j ≠ k) :
    mapLoad (mapStore m k v) j = mapLoad m j := by
  simp [mapLoad, mapStore, h]

theorem sync_ext_map_store_overwrites (m : MapN) (k v1 v2 : Nat) :
    mapLoad (mapStore (mapStore m k v1) k v2) k = some v2 := by
  simp [mapLoad, mapStore]

theorem sync_ext_map_delete_removes (m : MapN) (k : Nat) :
    mapLoad (mapDelete m k) k = none := by
  simp [mapLoad, mapDelete]

theorem sync_ext_map_clear_empty (m : MapN) (x : Nat) :
    mapLoad (mapClear m) x = none := rfl

theorem sync_ext_map_load_or_store_existing (m : MapN) (k old v : Nat)
    (h : mapLoad m k = some old) :
    mapLoadOrStore m k v = (m, old) := by
  unfold mapLoadOrStore
  unfold mapLoad at h
  rw [h]

theorem sync_ext_map_load_or_store_missing (m : MapN) (k v : Nat)
    (h : mapLoad m k = none) :
    mapLoadOrStore m k v = (mapStore m k v, v) := by
  unfold mapLoadOrStore
  unfold mapLoad at h
  rw [h]

theorem sync_ext_map_load_or_store_missing_loads (m : MapN) (k v : Nat)
    (h : mapLoad m k = none) :
    mapLoad (mapLoadOrStore m k v).1 k = some v := by
  rw [sync_ext_map_load_or_store_missing m k v h]
  exact sync_ext_map_load_store_same m k v

theorem sync_ext_map_load_and_delete (m : MapN) (k : Nat) :
    (mapLoadAndDelete m k).2 = mapLoad m k ∧
    mapLoad (mapLoadAndDelete m k).1 k = none := by
  constructor
  · rfl
  · exact sync_ext_map_delete_removes m k

theorem sync_ext_map_swap_semantics (m : MapN) (k v : Nat) :
    (mapSwap m k v).2 = mapLoad m k ∧
    mapLoad (mapSwap m k v).1 k = some v := by
  constructor
  · rfl
  · simp [mapSwap, mapLoad, mapStore]

theorem sync_ext_map_cas_success (m : MapN) (k old new : Nat)
    (h : mapLoad m k = some old) :
    mapCAS m k old new = (true, mapStore m k new) := by
  unfold mapCAS
  unfold mapLoad at h
  rw [h]
  simp

theorem sync_ext_map_cas_missing (m : MapN) (k old new : Nat)
    (h : mapLoad m k = none) :
    mapCAS m k old new = (false, m) := by
  unfold mapCAS
  unfold mapLoad at h
  rw [h]

theorem sync_ext_map_cas_mismatch (m : MapN) (k cur old new : Nat)
    (h : mapLoad m k = some cur) (hne : cur ≠ old) :
    mapCAS m k old new = (false, m) := by
  unfold mapCAS
  unfold mapLoad at h
  rw [h]
  simp [hne]

theorem sync_ext_map_cad_success (m : MapN) (k old : Nat)
    (h : mapLoad m k = some old) :
    mapCAD m k old = (true, mapDelete m k) := by
  unfold mapCAD
  unfold mapLoad at h
  rw [h]
  simp

theorem sync_ext_map_cad_missing (m : MapN) (k old : Nat)
    (h : mapLoad m k = none) :
    mapCAD m k old = (false, m) := by
  unfold mapCAD
  unfold mapLoad at h
  rw [h]

-- sync.Pool LIFO behavior (list stored top-first).
def poolPut (stack : List Nat) (v : Nat) : List Nat := v :: stack
def poolGet (stack : List Nat) (factoryVal : Nat) : List Nat × Nat :=
  match stack with
  | [] => ([], factoryVal)
  | x :: xs => (xs, x)

theorem sync_ext_pool_put_get (stack : List Nat) (v factoryVal : Nat) :
    poolGet (poolPut stack v) factoryVal = (stack, v) := rfl

theorem sync_ext_pool_get_empty (factoryVal : Nat) :
    poolGet [] factoryVal = ([], factoryVal) := rfl

theorem sync_ext_pool_put_put_get_get (stack : List Nat) (a b f : Nat) :
    poolGet (poolGet (poolPut (poolPut stack a) b) f).1 f = (stack, a) := rfl

theorem sync_ext_pool_get_preserves_tail (x : Nat) (xs : List Nat) (f : Nat) :
    (poolGet (x :: xs) f).1 = xs ∧ (poolGet (x :: xs) f).2 = x :=
  ⟨rfl, rfl⟩

-- OnceFunc / OnceValue / OnceValues linearized cached-value contracts.
def onceValueRun (done : Bool) (cached : Option Nat) (compute : Unit → Nat) :
    Option Nat :=
  if done then cached else some (compute ())

def onceFuncRun (done : Bool) (action : Unit → Nat) : Option Nat :=
  if done then none else some (action ())

theorem sync_ext_once_value_done_cached (cached : Option Nat)
    (compute : Unit → Nat) :
    onceValueRun true cached compute = cached := rfl

theorem sync_ext_once_value_done_ignores_compute (cached : Option Nat)
    (f g : Unit → Nat) :
    onceValueRun true cached f = onceValueRun true cached g := rfl

theorem sync_ext_once_value_fresh_runs (compute : Unit → Nat) :
    onceValueRun false none compute = some (compute ()) := rfl

theorem sync_ext_once_func_done_noop (action : Unit → Nat) :
    onceFuncRun true action = none := rfl

theorem sync_ext_once_func_fresh_runs (action : Unit → Nat) :
    onceFuncRun false action = some (action ()) := rfl

inductive WgGoOutcome where
  | ok
  | threw
  deriving DecidableEq, Repr

def wgGoStep (pending : Nat) (outcome : WgGoOutcome) : Nat × Bool :=
  let afterAdd := pending + 1
  match outcome with
  | .ok => (afterAdd - 1, false)
  | .threw => (afterAdd - 1, true)

theorem sync_ext_wg_go_ok (pending : Nat) :
    wgGoStep pending .ok = (pending, false) := by
  unfold wgGoStep
  simp

theorem sync_ext_wg_go_threw_still_done (pending : Nat) :
    wgGoStep pending .threw = (pending, true) := by
  unfold wgGoStep
  simp

-- ===========================================================================
-- 16. stdlib/platform/sync/sync3x.x
-- ===========================================================================

def cellGet : List Nat → Nat
  | [] => 0
  | x :: _ => x

def cellSet : List Nat → Nat → List Nat
  | [], v => [v]
  | _ :: xs, v => v :: xs

def cellMap (c : List Nat) (f : Nat → Nat) : List Nat := [f (cellGet c)]

def cellFilterMap (c : List Nat) (f : Nat → Option Nat) : Option (List Nat) :=
  match f (cellGet c) with
  | some u => some [u]
  | none => none

theorem sync3x_cell_set_get (c : List Nat) (v : Nat) :
    cellGet (cellSet c v) = v := by
  cases c <;> rfl

theorem sync3x_cell_map_get (c : List Nat) (f : Nat → Nat) :
    cellGet (cellMap c f) = f (cellGet c) := rfl

theorem sync3x_cell_filter_map_some (c : List Nat) (f : Nat → Option Nat) (u : Nat)
    (h : f (cellGet c) = some u) :
    cellFilterMap c f = some [u] := by
  unfold cellFilterMap
  rw [h]

theorem sync3x_cell_filter_map_none (c : List Nat) (f : Nat → Option Nat)
    (h : f (cellGet c) = none) :
    cellFilterMap c f = none := by
  unfold cellFilterMap
  rw [h]

def cellReplace (c : List Nat) (v : Nat) : Nat × List Nat :=
  (cellGet c, cellSet c v)

theorem sync3x_cell_replace_returns_old (c : List Nat) (v : Nat) :
    (cellReplace c v).1 = cellGet c ∧ cellGet (cellReplace c v).2 = v := by
  constructor
  · rfl
  · exact sync3x_cell_set_get c v

structure GuardPairM where
  handle : Nat
  cells : List Nat
  deriving DecidableEq, Repr

inductive LockModeM where
  | read
  | write
  deriving DecidableEq, Repr

inductive LockOpM where
  | gateLock
  | gateUnlock
  | writeUnlock
  | readLock
  deriving DecidableEq, Repr

structure OwnedGuardM where
  handle : Nat
  cells : List Nat
  mode : LockModeM
  deriving DecidableEq, Repr

-- Downgrade releases the write lock and then acquires the read lock on the
-- same handle. The source holds the sync3x gate mutex across both operations,
-- serializing the transition with respect to other sync3x acquisitions.
def sync3xDowngradeOpsM : List LockOpM := [.writeUnlock, .readLock]

def sync3xDowngradeGatedOpsM : List LockOpM :=
  [.gateLock, .writeUnlock, .readLock, .gateUnlock]

def sync3xGateHeldForOpsM (gate : Bool) : List LockOpM → List Bool
  | [] => []
  | .gateLock :: rest => true :: sync3xGateHeldForOpsM true rest
  | .gateUnlock :: rest => false :: sync3xGateHeldForOpsM false rest
  | _ :: rest => gate :: sync3xGateHeldForOpsM gate rest

def sync3xWriteguardDowngradeM (g : GuardPairM) : GuardPairM := g

def sync3xDowngradeOwnedM (g : OwnedGuardM) : OwnedGuardM :=
  { g with mode := .read }

theorem sync3x_writeguard_downgrade_preserves (g : GuardPairM) :
    (sync3xWriteguardDowngradeM g).handle = g.handle ∧
    (sync3xWriteguardDowngradeM g).cells = g.cells :=
  ⟨rfl, rfl⟩

theorem sync3x_writeguard_downgrade_releases_then_acquires :
    sync3xDowngradeOpsM = [.writeUnlock, .readLock] := rfl

theorem sync3x_writeguard_downgrade_gated_sequence :
    sync3xDowngradeGatedOpsM =
      [.gateLock, .writeUnlock, .readLock, .gateUnlock] := rfl

theorem sync3x_writeguard_downgrade_gate_held_across_transition :
    sync3xGateHeldForOpsM false sync3xDowngradeGatedOpsM =
      [true, true, true, false] := rfl

theorem sync3x_writeguard_downgrade_mode (g : OwnedGuardM) :
    (sync3xDowngradeOwnedM g).mode = .read ∧
    (sync3xDowngradeOwnedM g).handle = g.handle := by
  simp [sync3xDowngradeOwnedM]

/-- Gate state machine for `sync3x` read/write acquisitions and downgrade:
    `gateLock` fails while the gate is already held, `gateUnlock` requires it,
    and the protected downgrade operations (`writeUnlock`/`readLock`) may only
    run while the gate is held. -/
def sync3xApplyGateOp (gate : Bool) : LockOpM → Option Bool
  | .gateLock => if gate then none else some true
  | .gateUnlock => if gate then some false else none
  | .writeUnlock => if gate then some true else none
  | .readLock => if gate then some true else none

def sync3xRunGateOps : Bool → List LockOpM → Option Bool
  | gate, [] => some gate
  | gate, op :: rest =>
      match sync3xApplyGateOp gate op with
      | none => none
      | some gate' => sync3xRunGateOps gate' rest

theorem sync3x_downgrade_runs_under_gate :
    sync3xRunGateOps false sync3xDowngradeGatedOpsM = some false := rfl

theorem sync3x_competing_gate_lock_blocked :
    sync3xApplyGateOp true .gateLock = none := rfl

theorem sync3x_downgrade_ops_require_gate :
    sync3xRunGateOps false [.writeUnlock] = none ∧
    sync3xRunGateOps false [.readLock] = none := by
  constructor <;> rfl

inductive Sync3xAcquireOutcomeM where
  | acquired
  | retry
  | failed
  deriving DecidableEq, Repr

/-- One `sync3x_rwlock_acquire_read/write` iteration: the gate is taken before
    the non-blocking runtime try-lock and always released before returning
    (including the try-lock error path). A busy gate blocks the attempt. -/
def sync3xAcquireAttemptM (gateBusy : Bool) (tryResult : Option Bool) :
    Option (Sync3xAcquireOutcomeM × Bool) :=
  if gateBusy then none
  else
    match tryResult with
    | none => some (.failed, false)
    | some true => some (.acquired, false)
    | some false => some (.retry, false)

theorem sync3x_acquire_attempt_busy_gate :
    sync3xAcquireAttemptM true (some true) = none := rfl

theorem sync3x_acquire_attempt_releases_gate (busy : Bool) (result : Option Bool)
    (outcome : Sync3xAcquireOutcomeM × Bool)
    (h : sync3xAcquireAttemptM busy result = some outcome) :
    outcome.2 = false := by
  unfold sync3xAcquireAttemptM at h
  cases busy with
  | true =>
      simp at h
  | false =>
      cases result with
      | none =>
          simp only [Bool.false_eq_true, if_false, Option.some.injEq] at h
          subst h
          rfl
      | some got =>
          cases got
          · simp only [Bool.false_eq_true, if_false, Option.some.injEq] at h
            subst h
            rfl
          · simp only [Bool.false_eq_true, if_false, Option.some.injEq] at h
            subst h
            rfl

theorem sync3x_acquire_attempt_outcomes :
    sync3xAcquireAttemptM false none = some (.failed, false) ∧
    sync3xAcquireAttemptM false (some true) = some (.acquired, false) ∧
    sync3xAcquireAttemptM false (some false) = some (.retry, false) := by
  decide

-- Wave-4 gate-coordinated non-blocking acquisitions and public gate/handle
-- accessors (`sync3x_rwlock_try_read`, `sync3x_rwlock_try_write`,
-- `sync3x_rwlock_gate`, `sync3x_rwlock_sync_handle`,
-- `sync3x_rwlock_readguard_gate`, `sync3x_rwlock_writeguard_gate`).

inductive Sync3xTryOutcomeM where
  | acquired
  | wouldBlock
  | failed
  deriving DecidableEq, Repr

/-- Outcome of the runtime non-blocking try-lock under the gate:
    `none` models a runtime error, `some true` success, `some false` contention.
    The gate is unlocked on every return path. -/
def sync3xTryRwlockAttemptM (tryResult : Option Bool) :
    Sync3xTryOutcomeM × Bool :=
  match tryResult with
  | none => (.failed, false)
  | some true => (.acquired, false)
  | some false => (.wouldBlock, false)

theorem sync3x_try_rwlock_attempt_outcomes :
    sync3xTryRwlockAttemptM none = (.failed, false) ∧
    sync3xTryRwlockAttemptM (some true) = (.acquired, false) ∧
    sync3xTryRwlockAttemptM (some false) = (.wouldBlock, false) := by
  decide

theorem sync3x_try_rwlock_releases_gate (result : Option Bool) :
    (sync3xTryRwlockAttemptM result).2 = false := by
  cases result with
  | none => rfl
  | some got => cases got <;> rfl

/-- One `sync3x_rwlock_try_read/try_write` call: a busy gate blocks entry
    (same abstraction as `sync3xAcquireAttemptM`); otherwise the try-lock
    outcome is returned and the gate is released before returning. -/
def sync3xTryAcquireM (gateBusy : Bool) (tryResult : Option Bool) :
    Option (Sync3xTryOutcomeM × Bool) :=
  if gateBusy then none
  else some (sync3xTryRwlockAttemptM tryResult)

theorem sync3x_try_acquire_busy_gate :
    sync3xTryAcquireM true (some true) = none := rfl

theorem sync3x_try_acquire_outcomes :
    sync3xTryAcquireM false none = some (.failed, false) ∧
    sync3xTryAcquireM false (some true) = some (.acquired, false) ∧
    sync3xTryAcquireM false (some false) = some (.wouldBlock, false) := by
  decide

theorem sync3x_try_acquire_releases_gate (busy : Bool) (result : Option Bool)
    (outcome : Sync3xTryOutcomeM × Bool)
    (h : sync3xTryAcquireM busy result = some outcome) :
    outcome.2 = false := by
  unfold sync3xTryAcquireM at h
  cases busy with
  | true =>
      simp at h
  | false =>
      simp only [Bool.false_eq_true, if_false, Option.some.injEq] at h
      subst h
      exact sync3x_try_rwlock_releases_gate result

def sync3xTryGatedOpsM : List LockOpM := [.gateLock, .gateUnlock]

theorem sync3x_try_acquire_balanced_gate_sequence :
    sync3xRunGateOps false sync3xTryGatedOpsM = some false := rfl

theorem sync3x_try_acquire_blocks_competing_gate_lock :
    sync3xApplyGateOp false .gateLock = some true ∧
    sync3xApplyGateOp true .gateLock = none := ⟨rfl, rfl⟩

structure Sync3xRwLockM where
  handle : Nat
  gate : Nat
  cells : List Nat
  deriving DecidableEq, Repr

structure Sync3xReadGuardM where
  handle : Nat
  gate : Nat
  cells : List Nat
  deriving DecidableEq, Repr

structure Sync3xWriteGuardM where
  handle : Nat
  gate : Nat
  cells : List Nat
  deriving DecidableEq, Repr

def sync3xRwlockGateM (lock : Sync3xRwLockM) : Nat := lock.gate
def sync3xRwlockSyncHandleM (lock : Sync3xRwLockM) : Nat := lock.handle
def sync3xReadguardGateM (guard : Sync3xReadGuardM) : Nat := guard.gate
def sync3xWriteguardGateM (guard : Sync3xWriteGuardM) : Nat := guard.gate

theorem sync3x_rwlock_gate_accessor (handle gate : Nat) (cells : List Nat) :
    sync3xRwlockGateM { handle := handle, gate := gate, cells := cells } = gate := rfl

theorem sync3x_rwlock_sync_handle_accessor (handle gate : Nat) (cells : List Nat) :
    sync3xRwlockSyncHandleM { handle := handle, gate := gate, cells := cells } = handle := rfl

theorem sync3x_readguard_gate_accessor (handle gate : Nat) (cells : List Nat) :
    sync3xReadguardGateM { handle := handle, gate := gate, cells := cells } = gate := rfl

theorem sync3x_writeguard_gate_accessor (handle gate : Nat) (cells : List Nat) :
    sync3xWriteguardGateM { handle := handle, gate := gate, cells := cells } = gate := rfl

theorem sync3x_readguard_gate_matches_lock (lock : Sync3xRwLockM) :
    sync3xReadguardGateM
        { handle := lock.handle, gate := lock.gate, cells := lock.cells } =
      sync3xRwlockGateM lock := rfl

theorem sync3x_writeguard_gate_matches_lock (lock : Sync3xRwLockM) :
    sync3xWriteguardGateM
        { handle := lock.handle, gate := lock.gate, cells := lock.cells } =
      sync3xRwlockGateM lock := rfl

/-- Raw callers may explicitly bracket raw `sync.rwlock_*` operations with the
    gate accessor and the gate lock/unlock helpers so they serialize with
    sync3x acquisitions and downgrade transitions. -/
def sync3xRawBracketOpsM (ops : List LockOpM) : List LockOpM :=
  .gateLock :: (ops ++ [.gateUnlock])

theorem sync3x_raw_bracket_accepts_protected_ops :
    sync3xRunGateOps false (sync3xRawBracketOpsM [.writeUnlock, .readLock]) =
        some false ∧
      sync3xRunGateOps false (sync3xRawBracketOpsM [.writeUnlock]) = some false ∧
      sync3xRunGateOps false (sync3xRawBracketOpsM [.readLock]) = some false := by
  decide

theorem sync3x_raw_bracket_gate_held_across_ops :
    sync3xGateHeldForOpsM false (sync3xRawBracketOpsM [.writeUnlock, .readLock]) =
      [true, true, true, false] := rfl

theorem sync3x_raw_bracket_unbracketed_protected_op_fails :
    sync3xRunGateOps false [.writeUnlock] = none ∧
    sync3xRunGateOps false [.readLock] = none := by
  constructor <;> rfl

-- Once caches the first action result and returns the cached value thereafter.
structure OnceCellM where
  completed : Bool
  value : Option Nat
  deriving DecidableEq, Repr

def onceCellEmptyM : OnceCellM := { completed := false, value := none }

def sync3xOnceWaitM (st : OnceCellM) (action : Unit → Nat) : OnceCellM × Nat :=
  match st.value with
  | some v => (st, v)
  | none =>
      let v := action ()
      ({ completed := true, value := some v }, v)

theorem sync3x_once_wait_first_runs (a : Unit → Nat) :
    let r := sync3xOnceWaitM onceCellEmptyM a
    r.2 = a () ∧ r.1.value = some (a ()) ∧ r.1.completed = true := by
  simp [sync3xOnceWaitM, onceCellEmptyM]

theorem sync3x_once_wait_caches (v : Nat) (a : Unit → Nat) :
    (sync3xOnceWaitM { completed := true, value := some v } a).2 = v ∧
    (sync3xOnceWaitM { completed := true, value := some v } a).1.value = some v := by
  simp [sync3xOnceWaitM]

theorem sync3x_once_wait_first_cached (a : Unit → Nat) :
    let r1 := sync3xOnceWaitM onceCellEmptyM a
    let r2 := sync3xOnceWaitM r1.1 a
    r2.2 = r1.2 ∧ r2.1 = r1.1 := by
  simp [sync3xOnceWaitM, onceCellEmptyM]

structure OnceStateM where
  completed : Bool
  poison : Bool
  deriving DecidableEq, Repr

def sync3xOnceStateIsPoisonedM (s : OnceStateM) : Bool := s.poison

theorem sync3x_once_state_poisoned_iff (s : OnceStateM) :
    sync3xOnceStateIsPoisonedM s = true ↔ s.poison = true := by
  unfold sync3xOnceStateIsPoisonedM
  simp

-- Timeout-wait wrapper: while the predicate holds, a wake rechecks the
-- predicate and a timeout returns whether the predicate still holds.
def sync3xCondWaitTimeoutLoop (pred : Bool)
    (outcomes : List (Bool × Bool)) : Bool :=
  if !pred then false
  else
    match outcomes with
    | [] => pred
    | (woken, nextPred) :: rest =>
        if woken then sync3xCondWaitTimeoutLoop nextPred rest
        else nextPred

def sync3xCondWaitTimeoutWhileM (predBefore : Bool)
    (outcomes : List (Bool × Bool)) : Bool :=
  if !predBefore then false
  else sync3xCondWaitTimeoutLoop predBefore outcomes

theorem sync3x_cond_wait_timeout_while_false_before (outcomes : List (Bool × Bool)) :
    sync3xCondWaitTimeoutWhileM false outcomes = false := rfl

theorem sync3x_cond_wait_timeout_while_timeout_true (woken : Bool)
    (rest : List (Bool × Bool)) (h : woken = false) :
    sync3xCondWaitTimeoutWhileM true ((woken, true) :: rest) = true := by
  unfold sync3xCondWaitTimeoutWhileM sync3xCondWaitTimeoutLoop
  simp [h]

theorem sync3x_cond_wait_timeout_while_timeout_false (rest : List (Bool × Bool)) :
    sync3xCondWaitTimeoutWhileM true ((false, false) :: rest) = false := by
  unfold sync3xCondWaitTimeoutWhileM sync3xCondWaitTimeoutLoop
  simp

theorem sync3x_cond_wait_timeout_while_wake_cleared (rest : List (Bool × Bool)) :
    sync3xCondWaitTimeoutWhileM true ((true, false) :: rest) = false := by
  unfold sync3xCondWaitTimeoutWhileM sync3xCondWaitTimeoutLoop
  cases rest <;> simp [sync3xCondWaitTimeoutLoop]

theorem sync3x_cond_wait_timeout_while_spurious_then_timeout :
    sync3xCondWaitTimeoutWhileM true [(true, true), (false, true)] = true := by
  decide

-- Reentrant lock: same-owner lock nests depth; unlock decrements, clears the
-- owner at depth zero, and rejects non-owner unlocks (model leaves state).
structure ReentrantStateM where
  owner : Int
  depth : Int
  deriving DecidableEq, Repr

def sync3xReentrantLockStep (tid : Int) (st : ReentrantStateM) : ReentrantStateM :=
  if st.owner = tid ∧ st.depth > 0 then
    { st with depth := st.depth + 1 }
  else
    { owner := tid, depth := 1 }

def sync3xReentrantUnlockStep (tid : Int) (st : ReentrantStateM) : ReentrantStateM :=
  if st.owner = tid ∧ st.depth > 0 then
    if st.depth = 1 then { owner := -1, depth := 0 }
    else { st with depth := st.depth - 1 }
  else st

theorem sync3x_reentrant_lock_increments (d : Int) (hd : d > 0) :
    (sync3xReentrantLockStep 1 { owner := 1, depth := d }).depth = d + 1 := by
  unfold sync3xReentrantLockStep
  have h : (1 : Int) = 1 ∧ d > 0 := ⟨rfl, hd⟩
  rw [if_pos h]

theorem sync3x_reentrant_lock_twice_depth (d : Int) (hd : d > 0) :
    let s1 := sync3xReentrantLockStep 1 { owner := 1, depth := d }
    (sync3xReentrantLockStep 1 s1).depth = d + 2 := by
  have h1 : (1 : Int) = 1 ∧ d > 0 := ⟨rfl, hd⟩
  have hs1 : sync3xReentrantLockStep 1 { owner := 1, depth := d } =
      { owner := 1, depth := d + 1 } := by
    unfold sync3xReentrantLockStep
    rw [if_pos h1]
  rw [hs1]
  dsimp only
  have h2 : (1 : Int) = 1 ∧ d + 1 > 0 := by omega
  unfold sync3xReentrantLockStep
  rw [if_pos h2]
  simp
  omega

theorem sync3x_reentrant_lock_owner_switch (tid : Int) (st : ReentrantStateM)
    (h : st.owner ≠ tid) :
    (sync3xReentrantLockStep tid st).owner = tid ∧
    (sync3xReentrantLockStep tid st).depth = 1 := by
  unfold sync3xReentrantLockStep
  have hnot : ¬ (st.owner = tid ∧ st.depth > 0) := by intro hc; exact h hc.1
  rw [if_neg hnot]
  simp

theorem sync3x_reentrant_unlock_non_owner_unchanged (tid : Int) (st : ReentrantStateM)
    (h : st.owner ≠ tid) :
    sync3xReentrantUnlockStep tid st = st := by
  unfold sync3xReentrantUnlockStep
  have hnot : ¬ (st.owner = tid ∧ st.depth > 0) := by intro hc; exact h hc.1
  rw [if_neg hnot]

theorem sync3x_reentrant_unlock_depth_gt_one (tid : Int) (st : ReentrantStateM)
    (ho : st.owner = tid) (hd : st.depth > 1) :
    sync3xReentrantUnlockStep tid st = { st with depth := st.depth - 1 } := by
  unfold sync3xReentrantUnlockStep
  have h1 : st.owner = tid ∧ st.depth > 0 := by omega
  have h2 : st.depth ≠ 1 := by omega
  rw [if_pos h1, if_neg h2]

theorem sync3x_reentrant_unlock_depth_one (tid : Int) (st : ReentrantStateM)
    (ho : st.owner = tid) (hd : st.depth = 1) :
    sync3xReentrantUnlockStep tid st = { owner := -1, depth := 0 } := by
  unfold sync3xReentrantUnlockStep
  have h1 : st.owner = tid ∧ st.depth > 0 := by omega
  rw [if_pos h1, if_pos hd]

def sync3xSyncViewNewM (v : Nat) : List Nat := [v]

theorem sync3x_syncview_get (v : Nat) : cellGet (sync3xSyncViewNewM v) = v := rfl

-- oneshot channel
inductive TryRecvOutM where
  | ok (v : Nat)
  | empty
  | disconnected
  deriving DecidableEq, Repr

def oneshotSendStep (slot : Option Nat) (isOpen : Bool) (v : Nat) :
    Bool × Option Nat × Bool :=
  if isOpen then (true, some v, false) else (false, slot, isOpen)

def oneshotRecvStep (slot : Option Nat) (isOpen : Bool) : TryRecvOutM × Option Nat :=
  match slot with
  | some v => (.ok v, none)
  | none => ((if isOpen then .empty else .disconnected), none)

theorem sync3x_oneshot_send_open (slot : Option Nat) (v : Nat) :
    oneshotSendStep slot true v = (true, some v, false) := by
  unfold oneshotSendStep
  simp

theorem sync3x_oneshot_send_closed (slot : Option Nat) (v : Nat) :
    oneshotSendStep slot false v = (false, slot, false) := by
  unfold oneshotSendStep
  simp

theorem sync3x_oneshot_send_twice_second_rejected (v1 v2 : Nat) :
    let r1 := oneshotSendStep none true v1
    let r2 := oneshotSendStep r1.2.1 r1.2.2 v2
    r1.1 = true ∧ r2.1 = false ∧ r2.2.1 = some v1 := by
  simp [oneshotSendStep]

theorem sync3x_oneshot_recv_after_send (v : Nat) :
    oneshotRecvStep (some v) false = (.ok v, none) := rfl

theorem sync3x_oneshot_recv_twice_second_disconnected (v : Nat) :
    (oneshotRecvStep (oneshotRecvStep (some v) false).2 false).1 = .disconnected := rfl

theorem sync3x_oneshot_recv_empty_open :
    oneshotRecvStep none true = (.empty, none) := rfl

theorem sync3x_oneshot_recv_empty_closed :
    oneshotRecvStep none false = (.disconnected, none) := rfl

inductive RecvTimeoutOutM where
  | ok (v : Nat)
  | timeout
  | disconnected
  deriving DecidableEq, Repr

def oneshotRecvTimeoutMap : TryRecvOutM → RecvTimeoutOutM
  | .ok v => .ok v
  | .empty => .timeout
  | .disconnected => .disconnected

theorem sync3x_oneshot_timeout_map_error_shapes (o : TryRecvOutM) :
    (oneshotRecvTimeoutMap o = .timeout ↔ o = .empty) ∧
    (oneshotRecvTimeoutMap o = .disconnected ↔ o = .disconnected) := by
  cases o <;> simp [oneshotRecvTimeoutMap]

theorem sync3x_oneshot_timeout_map_ok (v : Nat) :
    oneshotRecvTimeoutMap (.ok v) = .ok v := rfl

-- mpsc channel: capacity bounds successful sends.
def mpscSendStep (capacity : Nat) (queue : List Nat) (isOpen : Bool) (v : Nat) :
    Bool × List Nat :=
  if !isOpen then (false, queue)
  else if queue.length ≥ capacity then (false, queue)
  else (true, queue ++ [v])

def mpscTryRecvStep (queue : List Nat) (isOpen : Bool) :
    TryRecvOutM × List Nat :=
  match queue with
  | [] => ((if isOpen then .empty else .disconnected), [])
  | x :: xs => (.ok x, xs)

theorem sync3x_mpsc_send_open_appends (capacity : Nat) (q : List Nat) (v : Nat)
    (h : q.length < capacity) :
    mpscSendStep capacity q true v = (true, q ++ [v]) := by
  unfold mpscSendStep
  have hnot : ¬ q.length ≥ capacity := by omega
  simp [hnot]

theorem sync3x_mpsc_send_closed_preserves (capacity : Nat) (q : List Nat) (v : Nat) :
    mpscSendStep capacity q false v = (false, q) := by
  unfold mpscSendStep
  simp

theorem sync3x_mpsc_send_full_rejects (capacity : Nat) (q : List Nat) (v : Nat)
    (h : q.length ≥ capacity) :
    mpscSendStep capacity q true v = (false, q) := by
  unfold mpscSendStep
  simp [h]

theorem sync3x_mpsc_send_capacity_effect :
    mpscSendStep 1 [0] true 1 = (false, [0]) ∧
    mpscSendStep 2 [0] true 1 = (true, [0, 1]) := by decide

theorem sync3x_mpsc_try_recv_head (x : Nat) (xs : List Nat) (isOpen : Bool) :
    mpscTryRecvStep (x :: xs) isOpen = (.ok x, xs) := rfl

theorem sync3x_mpsc_try_recv_empty_open :
    mpscTryRecvStep [] true = (.empty, []) := rfl

theorem sync3x_mpsc_try_recv_empty_closed :
    mpscTryRecvStep [] false = (.disconnected, []) := rfl

theorem sync3x_mpsc_send_then_recv_nonempty (x : Nat) (xs : List Nat) (v : Nat) :
    (mpscTryRecvStep (mpscSendStep (xs.length + 2) (x :: xs) true v).2 true).1 = .ok x ∧
    (mpscTryRecvStep (mpscSendStep (xs.length + 2) (x :: xs) true v).2 true).2 = xs ++ [v] := by
  unfold mpscSendStep mpscTryRecvStep
  have hlen : ¬ (x :: xs).length ≥ xs.length + 2 := by simp
  simp [hlen]

theorem sync3x_mpsc_send_empty_then_recv (v : Nat) :
    (mpscTryRecvStep (mpscSendStep 1 [] true v).2 true).1 = .ok v := rfl

def mpscSenderLenM (q : List Nat) : Nat := q.length

theorem sync3x_mpsc_sender_len_after_send (capacity : Nat) (q : List Nat) (v : Nat)
    (h : q.length < capacity) :
    mpscSenderLenM (mpscSendStep capacity q true v).2 = q.length + 1 := by
  rw [sync3x_mpsc_send_open_appends capacity q v h]
  simp [mpscSenderLenM]

def mpscIsFullM (q : List Nat) (capacity : Nat) : Bool := q.length ≥ capacity

theorem sync3x_mpsc_is_full_iff (q : List Nat) (capacity : Nat) :
    mpscIsFullM q capacity = true ↔ q.length ≥ capacity := by
  unfold mpscIsFullM
  simp

-- ===========================================================================
-- 17. stdlib/platform/sync/threadx.x
-- ===========================================================================

def threadxThreadNameOpt (name : Str) : Option Str :=
  if name = [] then none else some name

theorem threadx_thread_name_none_iff (name : Str) :
    threadxThreadNameOpt name = none ↔ name = [] := by
  unfold threadxThreadNameOpt
  by_cases h : name = []
  · simp [h]
  · simp [h]

theorem threadx_thread_name_some (name : Str) (h : name ≠ []) :
    threadxThreadNameOpt name = some name := by
  unfold threadxThreadNameOpt
  simp [h]

structure BuilderM where
  name : Str
  stackSize : Int
  deriving DecidableEq, Repr

def threadxBuilderNewM : BuilderM := { name := [], stackSize := 0 }

def threadxBuilderNameM (b : BuilderM) (name : Str) : BuilderM :=
  { b with name := name }

def threadxBuilderStackSizeM (b : BuilderM) (size : Int) : BuilderM :=
  { b with stackSize := size }

theorem threadx_builder_name_preserves_stack (b : BuilderM) (name : Str) :
    (threadxBuilderNameM b name).stackSize = b.stackSize ∧
    (threadxBuilderNameM b name).name = name :=
  ⟨rfl, rfl⟩

theorem threadx_builder_stack_preserves_name (b : BuilderM) (size : Int) :
    (threadxBuilderStackSizeM b size).name = b.name ∧
    (threadxBuilderStackSizeM b size).stackSize = size :=
  ⟨rfl, rfl⟩

theorem threadx_builder_new_defaults :
    threadxBuilderNewM.name = [] ∧ threadxBuilderNewM.stackSize = 0 :=
  ⟨rfl, rfl⟩

inductive SpawnMode where
  | plain
  | withStack (n : Int)
  deriving DecidableEq, Repr

def builderSpawnMode (b : BuilderM) : SpawnMode :=
  if b.stackSize > 0 then .withStack b.stackSize else .plain

theorem threadx_builder_spawn_positive_stack (b : BuilderM) (h : b.stackSize > 0) :
    builderSpawnMode b = .withStack b.stackSize := by
  unfold builderSpawnMode
  simp [h]

theorem threadx_builder_spawn_nonpositive_stack (b : BuilderM) (h : ¬ b.stackSize > 0) :
    builderSpawnMode b = .plain := by
  unfold builderSpawnMode
  simp [h]

-- Scope join collects the first error and keeps it.
def firstFailureM : List (Option Nat) → Option Nat
  | [] => none
  | none :: rest => firstFailureM rest
  | some e :: _ => some e

theorem threadx_scope_no_failure :
    firstFailureM [none, none, none] = none := rfl

theorem threadx_scope_first_error_kept :
    firstFailureM (some 7 :: some 9 :: []) = some 7 := rfl

theorem threadx_scope_skips_successes :
    firstFailureM (none :: some 7 :: some 9 :: []) = some 7 := rfl

theorem threadx_scope_empty_no_failure :
    firstFailureM [] = none := rfl

-- Barrier: count/generation transitions.
def barrierNewValid (threads : Int) : Bool := decide (threads > 0)

theorem threadx_barrier_new_valid_iff (threads : Int) :
    barrierNewValid threads = true ↔ threads > 0 := by
  unfold barrierNewValid
  simp

def barrierStep (threshold count gen : Nat) : Bool × Nat × Nat :=
  let c := count + 1
  if c ≥ threshold then (true, 0, gen + 1) else (false, c, gen)

theorem threadx_barrier_step_leader_iff (threshold count gen : Nat) :
    (barrierStep threshold count gen).1 = true ↔ count + 1 ≥ threshold := by
  unfold barrierStep
  by_cases h : count + 1 ≥ threshold
  · simp [h]
  · simp [h]

theorem threadx_barrier_step_leader_fields (threshold count gen : Nat)
    (h : count + 1 ≥ threshold) :
    barrierStep threshold count gen = (true, 0, gen + 1) := by
  unfold barrierStep
  simp [h]

theorem threadx_barrier_step_nonleader_fields (threshold count gen : Nat)
    (h : ¬ count + 1 ≥ threshold) :
    barrierStep threshold count gen = (false, count + 1, gen) := by
  unfold barrierStep
  simp [h]

theorem threadx_barrier_threshold_one (count gen : Nat) :
    barrierStep 1 count gen = (true, 0, gen + 1) := by
  unfold barrierStep
  simp

theorem threadx_barrier_threshold_two_sequence :
    barrierStep 2 0 0 = (false, 1, 0) ∧
    barrierStep 2 1 0 = (true, 0, 1) := by decide

-- LazyLock and OnceLock cell transitions.
def lazyForceStep (cell : Option Nat) (initVal : Nat) : Option Nat × Nat :=
  match cell with
  | some v => (some v, v)
  | none => (some initVal, initVal)

theorem threadx_lazy_force_cached (v initVal : Nat) :
    lazyForceStep (some v) initVal = (some v, v) := rfl

theorem threadx_lazy_force_empty (initVal : Nat) :
    lazyForceStep none initVal = (some initVal, initVal) := rfl

theorem threadx_lazy_force_idempotent (cell : Option Nat) (initVal : Nat) :
    let r := lazyForceStep cell initVal
    lazyForceStep r.1 initVal = (r.1, r.2) := by
  cases cell with
  | none => rfl
  | some v => rfl

inductive SetOutM where
  | ok
  | err (old : Nat)
  deriving DecidableEq, Repr

def onceLockSetStep (cell : Option Nat) (v : Nat) : SetOutM × Option Nat :=
  match cell with
  | some old => (.err old, some old)
  | none => (.ok, some v)

theorem threadx_once_lock_set_empty (v : Nat) :
    onceLockSetStep none v = (.ok, some v) := rfl

theorem threadx_once_lock_set_existing (old v : Nat) :
    onceLockSetStep (some old) v = (.err old, some old) := rfl

theorem threadx_once_lock_set_twice_preserves_first (v1 v2 : Nat) :
    let r := onceLockSetStep (onceLockSetStep none v1).2 v2
    r.1 = .err v1 ∧ r.2 = some v1 := by
  have h : onceLockSetStep none v1 = (.ok, some v1) := rfl
  rw [h]
  dsimp only
  constructor <;> rfl

def onceLockGetOrInitStep (cell : Option Nat) (initVal : Nat) : Option Nat × Nat :=
  match cell with
  | some v => (some v, v)
  | none => (some initVal, initVal)

theorem threadx_once_lock_get_or_init_cached (v initVal : Nat) :
    onceLockGetOrInitStep (some v) initVal = (some v, v) := rfl

theorem threadx_once_lock_get_or_init_empty (initVal : Nat) :
    onceLockGetOrInitStep none initVal = (some initVal, initVal) := rfl

theorem threadx_once_lock_get_or_init_idempotent (cell : Option Nat) (initVal : Nat) :
    let r := onceLockGetOrInitStep cell initVal
    onceLockGetOrInitStep r.1 initVal = (r.1, r.2) := by
  cases cell with
  | none => rfl
  | some v => rfl

def onceLockTryInitStep (cell : Option Nat) (initResult : Option Nat) :
    Option Nat × Option Nat :=
  match cell with
  | some v => (some v, some v)
  | none =>
      match initResult with
      | some v => (some v, some v)
      | none => (none, none)

theorem threadx_once_lock_try_init_existing_ignores_failure (v : Nat) :
    onceLockTryInitStep (some v) none = (some v, some v) := rfl

theorem threadx_once_lock_try_init_failure_leaves_empty :
    onceLockTryInitStep none none = (none, none) := rfl

theorem threadx_once_lock_try_init_success (v : Nat) :
    onceLockTryInitStep none (some v) = (some v, some v) := rfl

def onceLockTakeStep (cell : Option Nat) : Option Nat × Option Nat := (cell, none)

theorem threadx_once_lock_take_returns_and_clears (cell : Option Nat) :
    (onceLockTakeStep cell).1 = cell ∧ (onceLockTakeStep cell).2 = none :=
  ⟨rfl, rfl⟩

theorem threadx_once_lock_take_twice_second_none (cell : Option Nat) :
    (onceLockTakeStep (onceLockTakeStep cell).2).1 = none := rfl

def onceLockIsInitializedM (cell : Option Nat) : Bool :=
  match cell with
  | some _ => true
  | none => false

theorem threadx_once_lock_is_initialized_iff (cell : Option Nat) :
    onceLockIsInitializedM cell = true ↔ ∃ v, cell = some v := by
  cases cell with
  | none => simp [onceLockIsInitializedM]
  | some v => simp [onceLockIsInitializedM]

-- ===========================================================================
-- 18. stdlib/platform/sync/thread.x (effect-only wrappers)
-- ===========================================================================

-- thread.x only forwards to runtime scheduling primitives.  The modeled
-- contracts are abstract effect bounds: see ProofLedgerPlatformNetSync.md.
inductive ThreadEffect where
  | currentId
  | yield
  | availableParallelism
  | sleep (duration : Nat)
  deriving DecidableEq, Repr

-- Identity of the runtime effect dispatch (pure tag model).
def threadEffectTag : ThreadEffect → Nat
  | .currentId => 0
  | .yield => 1
  | .availableParallelism => 2
  | .sleep _ => 3

theorem thread_effect_tags_distinct :
    threadEffectTag .currentId = 0 ∧
    threadEffectTag .yield = 1 ∧
    threadEffectTag .availableParallelism = 2 ∧
    threadEffectTag (.sleep 5) = 3 := by decide

-- ===========================================================================
-- 19. stdlib/ext/database/sql.x
-- ===========================================================================

inductive SqlVal where
  | null
  | int (n : Int)
  | float (f : Int)
  | text (s : Str)
  | bytes (b : Str)
  | bool (b : Bool)
  deriving DecidableEq, Repr

def sqlIntText (n : Int) : Str :=
  if n < 0 then [cMinus] ++ portText (Int.toNat (-n))
  else portText (Int.toNat n)

theorem sql_int_text_examples :
    sqlIntText 0 = lit "0" ∧
    sqlIntText 42 = lit "42" ∧
    sqlIntText (-7) = lit "-7" := by decide

def sqlBoolText (b : Bool) : Str :=
  if b then lit "true" else lit "false"

def sqlValueEqual : SqlVal → SqlVal → Bool
  | .null, _ => false
  | .int a, .int b => a == b
  | .int a, .float b => a == b
  | .float a, .float b => a == b
  | .float a, .int b => a == b
  | .text a, .text b => a == b
  | .bytes a, .bytes b => a == b
  | .bool a, .bool b => a == b
  | _, _ => false

theorem sql_value_equal_null_left (v : SqlVal) :
    sqlValueEqual .null v = false := by
  cases v <;> rfl

theorem sql_value_equal_null_right (v : SqlVal) :
    sqlValueEqual v .null = false := by
  cases v <;> rfl

theorem sql_value_equal_null_null :
    sqlValueEqual .null .null = false := rfl

theorem sql_value_equal_self_of_nonnull (v : SqlVal) (h : v ≠ .null) :
    sqlValueEqual v v = true := by
  cases v <;> simp_all [sqlValueEqual]

theorem beq_eq_comm {α : Type} [DecidableEq α] (x y : α) :
    (x == y) = (y == x) := by
  by_cases h : x = y
  · subst h
    rfl
  · have hxy : (x == y) = false := by
      cases hb : (x == y) with
      | false => rfl
      | true => exact absurd (beq_iff_eq.mp hb) h
    have hyx : (y == x) = false := by
      cases hb : (y == x) with
      | false => rfl
      | true => exact absurd (beq_iff_eq.mp hb).symm h
    simp [hxy, hyx]

theorem sql_value_equal_symmetric (a b : SqlVal) :
    sqlValueEqual a b = sqlValueEqual b a := by
  cases a <;> cases b <;> simp [sqlValueEqual, beq_eq_comm, beq_str_comm]

theorem sql_value_equal_cross_int_float (n : Int) :
    sqlValueEqual (.int n) (.float n) = true ∧
    sqlValueEqual (.float n) (.int n) = true := by
  simp [sqlValueEqual]

theorem sql_value_equal_mismatch :
    sqlValueEqual (.text (lit "1")) (.int 1) = false ∧
    sqlValueEqual (.bool true) (.int 1) = false ∧
    sqlValueEqual (.bytes [1]) (.text [1]) = false := by decide

structure SqlNullM where
  value : SqlVal
  valid : Bool
  deriving DecidableEq, Repr

def sqlNullScan (v : SqlVal) : SqlNullM :=
  match v with
  | .null => { value := v, valid := false }
  | _ => { value := v, valid := true }

def sqlNullValueOf (n : SqlNullM) : SqlVal :=
  if n.valid then n.value else .null

theorem sql_null_scan_null : sqlNullScan .null = { value := .null, valid := false } := rfl

theorem sql_null_scan_nonnull (v : SqlVal) (h : v ≠ .null) :
    (sqlNullScan v).valid = true ∧ (sqlNullScan v).value = v := by
  cases v <;> simp_all [sqlNullScan]

theorem sql_null_value_of_scan_roundtrip (v : SqlVal) :
    sqlNullValueOf (sqlNullScan v) = v := by
  cases v <;> rfl

theorem sql_null_value_of_invalid (n : SqlNullM) (h : n.valid = false) :
    sqlNullValueOf n = .null := by
  simp [sqlNullValueOf, h]

theorem sql_null_value_of_valid (n : SqlNullM) (h : n.valid = true) :
    sqlNullValueOf n = n.value := by
  simp [sqlNullValueOf, h]

structure SqlNullStringM where
  s : Str
  valid : Bool
  deriving DecidableEq, Repr

def sqlNullStringScan : SqlVal → Option SqlNullStringM
  | .null => some { s := [], valid := false }
  | .text s => some { s := s, valid := true }
  | .bytes b => some { s := b, valid := true }
  | .int n => some { s := sqlIntText n, valid := true }
  | .float f => some { s := sqlIntText f, valid := true }
  | .bool b => some { s := sqlBoolText b, valid := true }

theorem sql_null_string_scan_examples :
    sqlNullStringScan .null = some { s := [], valid := false } ∧
    sqlNullStringScan (.text (lit "abc")) = some { s := lit "abc", valid := true } ∧
    sqlNullStringScan (.bool true) = some { s := lit "true", valid := true } ∧
    sqlNullStringScan (.bool false) = some { s := lit "false", valid := true } := by decide

structure SqlNullInt64M where
  n : Int
  valid : Bool
  deriving DecidableEq, Repr

def sqlNullInt64Scan : SqlVal → Option SqlNullInt64M
  | .null => some { n := 0, valid := false }
  | .int n => some { n := n, valid := true }
  | .text s =>
      match parseIntStr s with
      | some n => some { n := n, valid := true }
      | none => none
  | _ => none

theorem sql_null_int64_scan_examples :
    sqlNullInt64Scan .null = some { n := 0, valid := false } ∧
    sqlNullInt64Scan (.int 42) = some { n := 42, valid := true } ∧
    sqlNullInt64Scan (.text (lit "-12")) = some { n := -12, valid := true } ∧
    sqlNullInt64Scan (.text (lit "x")) = none ∧
    sqlNullInt64Scan (.bool true) = none := by decide

structure SqlNullFloat64M where
  f : Int
  valid : Bool
  deriving DecidableEq, Repr

def sqlNullFloat64Scan : SqlVal → Option SqlNullFloat64M
  | .null => some { f := 0, valid := false }
  | .float f => some { f := f, valid := true }
  | .int n => some { f := n, valid := true }
  | .text s =>
      match parseIntStr s with
      | some n => some { f := n, valid := true }
      | none => none
  | _ => none

theorem sql_null_float64_scan_examples :
    sqlNullFloat64Scan .null = some { f := 0, valid := false } ∧
    sqlNullFloat64Scan (.float 5) = some { f := 5, valid := true } ∧
    sqlNullFloat64Scan (.int 3) = some { f := 3, valid := true } ∧
    sqlNullFloat64Scan (.bool true) = none := by decide

structure SqlNullBoolM where
  b : Bool
  valid : Bool
  deriving DecidableEq, Repr

def sqlNullBoolScan : SqlVal → Option SqlNullBoolM
  | .null => some { b := false, valid := false }
  | .bool b => some { b := b, valid := true }
  | .int n => some { b := n ≠ 0, valid := true }
  | _ => none

theorem sql_null_bool_scan_examples :
    sqlNullBoolScan .null = some { b := false, valid := false } ∧
    sqlNullBoolScan (.bool true) = some { b := true, valid := true } ∧
    sqlNullBoolScan (.int 0) = some { b := false, valid := true } ∧
    sqlNullBoolScan (.int (-2)) = some { b := true, valid := true } ∧
    sqlNullBoolScan (.text (lit "true")) = none := by decide

theorem sql_null_bool_scan_int_nonzero (n : Int) :
    sqlNullBoolScan (.int n) = some { b := n ≠ 0, valid := true } := rfl

-- All six SqlValue variants are valid driver values and scan values; the
-- source now matches on every variant explicitly instead of returning true.
def sqlIsValueM (_v : SqlVal) : Bool := true
def sqlIsScanValueM (_v : SqlVal) : Bool := true

theorem sql_is_value_always (v : SqlVal) : sqlIsValueM v = true := rfl

theorem sql_is_scan_value_always (v : SqlVal) : sqlIsScanValueM v = true := rfl

theorem sql_is_value_examples :
    sqlIsValueM .null = true ∧
    sqlIsValueM (.int 1) = true ∧
    sqlIsValueM (.float 1) = true ∧
    sqlIsValueM (.text []) = true ∧
    sqlIsValueM (.bytes []) = true ∧
    sqlIsValueM (.bool true) = true := by decide

-- bounded nullable integer scan (byte / int16 / int32 share this shape)
def sqlBoundedIntScan (lo hi : Int) : SqlVal → Option (Int × Bool)
  | .null => some (0, false)
  | .int n => if lo ≤ n ∧ n ≤ hi then some (n, true) else none
  | .text s =>
      match parseIntStr s with
      | some n => if lo ≤ n ∧ n ≤ hi then some (n, true) else none
      | none => none
  | _ => none

theorem sql_bounded_int_scan_null (lo hi : Int) :
    sqlBoundedIntScan lo hi .null = some (0, false) := rfl

theorem sql_bounded_int_scan_in_range (lo hi : Int) (n : Int)
    (h : lo ≤ n ∧ n ≤ hi) :
    sqlBoundedIntScan lo hi (.int n) = some (n, true) := by
  unfold sqlBoundedIntScan
  simp [h]

theorem sql_bounded_int_scan_out_of_range (lo hi : Int) (n : Int)
    (h : ¬ (lo ≤ n ∧ n ≤ hi)) :
    sqlBoundedIntScan lo hi (.int n) = none := by
  unfold sqlBoundedIntScan
  simp [h]

theorem sql_bounded_int_scan_rejects_other (lo hi : Int) (b : Bool) :
    sqlBoundedIntScan lo hi (.bool b) = none := rfl

theorem sql_bounded_int_scan_byte_bounds :
    sqlBoundedIntScan 0 255 (.int 255) = some (255, true) ∧
    sqlBoundedIntScan 0 255 (.int 256) = none ∧
    sqlBoundedIntScan 0 255 (.int (-1)) = none := by decide

theorem sql_bounded_int_scan_int16_bounds :
    sqlBoundedIntScan (-32768) 32767 (.int 32767) = some (32767, true) ∧
    sqlBoundedIntScan (-32768) 32767 (.int 32768) = none ∧
    sqlBoundedIntScan (-32768) 32767 (.int (-32769)) = none := by decide

theorem sql_bounded_int_scan_int32_bounds :
    sqlBoundedIntScan (-2147483648) 2147483647 (.int 2147483647) =
      some (2147483647, true) ∧
    sqlBoundedIntScan (-2147483648) 2147483647 (.int 2147483648) = none := by decide

structure SqlNullTimeM where
  t : Str
  valid : Bool
  deriving DecidableEq, Repr

def sqlNullTimeScan : SqlVal → Option SqlNullTimeM
  | .null => some { t := [], valid := false }
  | .text s => some { t := s, valid := true }
  | _ => none

theorem sql_null_time_scan_examples :
    sqlNullTimeScan .null = some { t := [], valid := false } ∧
    sqlNullTimeScan (.text (lit "2026-01-02")) =
      some { t := lit "2026-01-02", valid := true } ∧
    sqlNullTimeScan (.int 5) = none := by decide

-- assignment conversion
def sqlBoolFromIntAssign (n : Int) : Option Bool :=
  if n = 0 then some false else if n = 1 then some true else none

def sqlBoolFromTextAssign (s : Str) : Option Bool :=
  if s = lit "1" ∨ s = lit "true" ∨ s = lit "TRUE" ∨ s = lit "True" ∨
      s = lit "t" ∨ s = lit "T" then some true
  else if s = lit "0" ∨ s = lit "false" ∨ s = lit "FALSE" ∨
      s = lit "False" ∨ s = lit "f" ∨ s = lit "F" then some false
  else none

theorem sql_bool_int_assign_examples :
    sqlBoolFromIntAssign 0 = some false ∧
    sqlBoolFromIntAssign 1 = some true ∧
    sqlBoolFromIntAssign 2 = none ∧
    sqlBoolFromIntAssign (-1) = none := by decide

theorem sql_bool_text_assign_examples :
    sqlBoolFromTextAssign (lit "true") = some true ∧
    sqlBoolFromTextAssign (lit "TRUE") = some true ∧
    sqlBoolFromTextAssign (lit "True") = some true ∧
    sqlBoolFromTextAssign (lit "t") = some true ∧
    sqlBoolFromTextAssign (lit "False") = some false ∧
    sqlBoolFromTextAssign (lit "f") = some false ∧
    sqlBoolFromTextAssign (lit "yes") = none ∧
    sqlBoolFromTextAssign (lit "") = none := by decide

-- Checked float64 -> int64 conversion. The Lean SqlVal.float carries an Int,
-- so NaN/Inf have no separate representation here; finite range rejection
-- still models the explicit source boundary check.
def sqlInt64MinM : Int := -9223372036854775808
def sqlInt64MaxExclusiveM : Int := 9223372036854775808

def sqlFloatToInt64M (f : Int) : Option Int :=
  if f < sqlInt64MinM ∨ f ≥ sqlInt64MaxExclusiveM then none else some f

/-- Floating-point shape modelling the source's explicit NaN/Infinity checks in
    `sql_float_to_int64`; only finite values reach the int64 range check. -/
inductive SqlFloatShapeM where
  | nan
  | posInf
  | negInf
  | finite (value : Int)
  deriving DecidableEq

def sqlFloatToInt64Shape : SqlFloatShapeM → Option Int
  | .nan => none
  | .posInf => none
  | .negInf => none
  | .finite v => sqlFloatToInt64M v

theorem sql_float_to_int64_shape_nonfinite :
    sqlFloatToInt64Shape .nan = none ∧
    sqlFloatToInt64Shape .posInf = none ∧
    sqlFloatToInt64Shape .negInf = none := by
  simp [sqlFloatToInt64Shape]

theorem sql_float_to_int64_shape_finite (v : Int) :
    sqlFloatToInt64Shape (.finite v) = sqlFloatToInt64M v := rfl

theorem sql_float_to_int64_shape_examples :
    sqlFloatToInt64Shape (.finite 42) = some 42 ∧
    sqlFloatToInt64Shape (.finite (-9223372036854775808)) =
      some (-9223372036854775808) ∧
    sqlFloatToInt64Shape (.finite 9223372036854775807) =
      some 9223372036854775807 ∧
    sqlFloatToInt64Shape (.finite 9223372036854775808) = none ∧
    sqlFloatToInt64Shape (.finite (-9223372036854775809)) = none ∧
    sqlFloatToInt64Shape .nan = none ∧
    sqlFloatToInt64Shape .posInf = none := by decide

def sqlConvertAssign : SqlVal → SqlVal → Option SqlVal
  | .null, src => some src
  | .text _, .null => some .null
  | .text _, .text s => some (.text s)
  | .text _, .bytes b => some (.text b)
  | .text _, .int n => some (.text (sqlIntText n))
  | .text _, .float f => some (.text (sqlIntText f))
  | .text _, .bool b => some (.text (sqlBoolText b))
  | .int _, .null => some .null
  | .int _, .int n => some (.int n)
  | .int _, .float f =>
      match sqlFloatToInt64M f with
      | some n => some (.int n)
      | none => none
  | .int _, .bool b => some (.int (if b then 1 else 0))
  | .int _, .text s =>
      match parseIntStr s with
      | some n => some (.int n)
      | none => none
  | .int _, .bytes _ => none
  | .bytes _, .null => some .null
  | .bytes _, .bytes b => some (.bytes b)
  | .bytes _, .text s => some (.bytes s)
  | .bytes _, .int n => some (.bytes (sqlIntText n))
  | .bytes _, .float f => some (.bytes (sqlIntText f))
  | .bytes _, .bool b => some (.bytes (sqlBoolText b))
  | .float _, .null => some .null
  | .float _, .float f => some (.float f)
  | .float _, .int n => some (.float n)
  | .float _, .text s =>
      match parseIntStr s with
      | some n => some (.float n)
      | none => none
  | .float _, .bytes _ => none
  | .float _, .bool _ => none
  | .bool _, .null => some .null
  | .bool _, .bool b => some (.bool b)
  | .bool _, .int n =>
      match sqlBoolFromIntAssign n with
      | some b => some (.bool b)
      | none => none
  | .bool _, .text s =>
      match sqlBoolFromTextAssign s with
      | some b => some (.bool b)
      | none => none
  | .bool _, .bytes _ => none
  | .bool _, .float _ => none

theorem sql_convert_assign_null_dest (src : SqlVal) :
    sqlConvertAssign .null src = some src := by
  unfold sqlConvertAssign
  cases src <;> rfl

theorem sql_convert_assign_null_src (dest : SqlVal) :
    sqlConvertAssign dest .null = some .null := by
  cases dest <;> rfl

theorem sql_convert_assign_bool_int (b : Bool) :
    sqlConvertAssign (.bool false) (.int (if b then 1 else 0)) =
      some (.bool b) := by
  cases b <;> rfl

theorem sql_convert_assign_bool_int_one_ok :
    sqlConvertAssign (.bool false) (.int 1) = some (.bool true) := rfl

theorem sql_convert_assign_bool_int_reject :
    sqlConvertAssign (.bool false) (.int 2) = none ∧
    sqlConvertAssign (.bool false) (.int (-1)) = none := by decide

theorem sql_convert_assign_bool_text :
    sqlConvertAssign (.bool false) (.text (lit "TRUE")) = some (.bool true) ∧
    sqlConvertAssign (.bool false) (.text (lit "F")) = some (.bool false) ∧
    sqlConvertAssign (.bool false) (.text (lit "yes")) = none := by decide

theorem sql_convert_assign_int_bool (b : Bool) :
    sqlConvertAssign (.int 0) (.bool b) = some (.int (if b then 1 else 0)) := by
  cases b <;> rfl

theorem sql_convert_assign_text_bool (b : Bool) :
    sqlConvertAssign (.text []) (.bool b) = some (.text (sqlBoolText b)) := by
  cases b <;> rfl

theorem sql_convert_assign_int_text_parse :
    sqlConvertAssign (.int 0) (.text (lit "42")) = some (.int 42) ∧
    sqlConvertAssign (.int 0) (.text (lit "-3")) = some (.int (-3)) ∧
    sqlConvertAssign (.int 0) (.text (lit "x")) = none := by decide

theorem sql_convert_assign_rejects :
    sqlConvertAssign (.int 0) (.bytes [1]) = none ∧
    sqlConvertAssign (.float 0) (.bytes [1]) = none ∧
    sqlConvertAssign (.float 0) (.bool true) = none ∧
    sqlConvertAssign (.bool false) (.bytes [1]) = none ∧
    sqlConvertAssign (.bool false) (.float 1) = none := by decide

theorem sql_convert_assign_float_int_range :
    sqlConvertAssign (.int 0) (.float 42) = some (.int 42) ∧
    sqlConvertAssign (.int 0) (.float (-9223372036854775808)) =
      some (.int (-9223372036854775808)) ∧
    sqlConvertAssign (.int 0) (.float 9223372036854775807) =
      some (.int 9223372036854775807) ∧
    sqlConvertAssign (.int 0) (.float 9223372036854775808) = none ∧
    sqlConvertAssign (.int 0) (.float (-9223372036854775809)) = none := by decide

theorem sql_convert_assign_bytes_text :
    sqlConvertAssign (.bytes []) (.text (lit "ab")) = some (.bytes (lit "ab")) := rfl

-- scanner helpers
structure SqlScannerTargetM where
  kind : Str
  text : Str
  integerValue : Int
  floatValue : Int
  booleanValue : Bool
  valid : Bool
  deriving DecidableEq, Repr

def sqlScanNullReset (t : SqlScannerTargetM) : SqlScannerTargetM :=
  { kind := t.kind, text := [], integerValue := 0, floatValue := 0,
    booleanValue := false, valid := false }

theorem sql_scan_null_reset_fields (t : SqlScannerTargetM) :
    (sqlScanNullReset t).kind = t.kind ∧
    (sqlScanNullReset t).text = [] ∧
    (sqlScanNullReset t).integerValue = 0 ∧
    (sqlScanNullReset t).floatValue = 0 ∧
    (sqlScanNullReset t).booleanValue = false ∧
    (sqlScanNullReset t).valid = false := by
  simp [sqlScanNullReset]

theorem sql_scan_null_reset_idempotent (t : SqlScannerTargetM) :
    sqlScanNullReset (sqlScanNullReset t) = sqlScanNullReset t := by
  simp [sqlScanNullReset]

-- Scanner and assignment conversions share the same accepted bool spellings
-- (source helper sql_parse_bool_text).
def sqlScanBoolText (s : Str) : Option Bool :=
  sqlBoolFromTextAssign s

/-- Exact source helper name `sql_parse_bool_text`. -/
def sqlParseBoolText (s : Str) : Option Bool :=
  sqlBoolFromTextAssign s

theorem sql_parse_bool_text_eq_assign (s : Str) :
    sqlParseBoolText s = sqlBoolFromTextAssign s := rfl

theorem sql_parse_bool_text_eq_scan (s : Str) :
    sqlParseBoolText s = sqlScanBoolText s := rfl

theorem sql_scan_bool_text_matches_assign (s : Str) :
    sqlScanBoolText s = sqlBoolFromTextAssign s := rfl

theorem sql_scan_bool_text_accepts :
    sqlScanBoolText (lit "true") = some true ∧
    sqlScanBoolText (lit "1") = some true ∧
    sqlScanBoolText (lit "TRUE") = some true ∧
    sqlScanBoolText (lit "True") = some true ∧
    sqlScanBoolText (lit "t") = some true ∧
    sqlScanBoolText (lit "T") = some true ∧
    sqlScanBoolText (lit "false") = some false ∧
    sqlScanBoolText (lit "0") = some false ∧
    sqlScanBoolText (lit "FALSE") = some false ∧
    sqlScanBoolText (lit "False") = some false ∧
    sqlScanBoolText (lit "f") = some false ∧
    sqlScanBoolText (lit "F") = some false := by decide

theorem sql_scan_bool_text_rejects :
    sqlScanBoolText (lit "yes") = none ∧
    sqlScanBoolText (lit "tru") = none ∧
    sqlScanBoolText (lit "") = none := by decide

theorem sql_scan_bool_text_consistent_with_assign :
    sqlScanBoolText (lit "True") = some true ∧
    sqlBoolFromTextAssign (lit "True") = some true ∧
    sqlScanBoolText (lit "f") = some false ∧
    sqlBoolFromTextAssign (lit "f") = some false := by decide

-- rows and single-row scan models
structure RowsM where
  columns : List Str
  data : List (List SqlVal)
  cursor : Nat
  closed : Bool
  hasError : Bool
  errorMessage : Str
  deriving DecidableEq, Repr

def rowsNextStep (r : RowsM) : Bool × RowsM :=
  if r.closed || r.hasError then (false, r)
  else if r.cursor < r.data.length then (true, { r with cursor := r.cursor + 1 })
  else (false, r)

def rowsScanM (r : RowsM) : Option (List SqlVal) :=
  if r.hasError then none
  else if r.closed then none
  else if r.cursor = 0 ∨ r.cursor > r.data.length then none
  else r.data[r.cursor - 1]?

def rowsCloseM (r : RowsM) : RowsM := { r with closed := true }

theorem sql_rows_next_closed (r : RowsM) (h : r.closed = true) :
    rowsNextStep r = (false, r) := by
  unfold rowsNextStep
  simp [h]

theorem sql_rows_next_error (r : RowsM) (h : r.hasError = true) :
    rowsNextStep r = (false, r) := by
  unfold rowsNextStep
  simp [h]

theorem sql_rows_next_advances (r : RowsM)
    (hc : r.closed = false) (he : r.hasError = false)
    (hcur : r.cursor < r.data.length) :
    (rowsNextStep r).1 = true ∧
    (rowsNextStep r).2.cursor = r.cursor + 1 ∧
    (rowsNextStep r).2.closed = false ∧
    (rowsNextStep r).2.hasError = false := by
  unfold rowsNextStep
  simp [hc, he, hcur]

theorem sql_rows_next_at_end (r : RowsM)
    (hc : r.closed = false) (he : r.hasError = false)
    (hcur : ¬ r.cursor < r.data.length) :
    rowsNextStep r = (false, r) := by
  unfold rowsNextStep
  simp [hc, he, hcur]

theorem sql_rows_scan_error_none (r : RowsM) (h : r.hasError = true) :
    rowsScanM r = none := by
  unfold rowsScanM
  simp [h]

theorem sql_rows_scan_closed_none (r : RowsM) (h : r.closed = true) :
    rowsScanM r = none := by
  unfold rowsScanM
  simp [h]

theorem sql_rows_scan_zero_cursor_none (r : RowsM)
    (he : r.hasError = false) (hc : r.closed = false)
    (hcur : r.cursor = 0) : rowsScanM r = none := by
  unfold rowsScanM
  simp [he, hc, hcur]

theorem sql_rows_scan_after_next (r : RowsM)
    (hc : r.closed = false) (he : r.hasError = false)
    (hcur : r.cursor < r.data.length) :
    rowsScanM (rowsNextStep r).2 = r.data[r.cursor]? := by
  unfold rowsScanM rowsNextStep
  have hlt : r.cursor < r.data.length := hcur
  simp [hc, he, hlt]
  have hne : r.cursor + 1 ≠ 0 := by omega
  have hle : ¬ r.cursor + 1 > r.data.length := by omega
  simp [hne, hle]
  congr 1

theorem sql_rows_close_scan_none (r : RowsM) :
    rowsScanM (rowsCloseM r) = none := by
  unfold rowsScanM rowsCloseM
  simp

theorem sql_rows_close_next_false (r : RowsM) :
    (rowsNextStep (rowsCloseM r)).1 = false := by
  unfold rowsNextStep rowsCloseM
  simp

inductive RowScanResultM where
  | ok (row : List SqlVal)
  | err
  deriving DecidableEq, Repr

-- Row scan only marks the row scanned after cursor/data validation succeeds;
-- failed checks leave scanned unchanged (false when previously unscanned).
def rowScanStep (hasError scanned : Bool) (cursor : Nat)
    (data : List (List SqlVal)) : RowScanResultM × Bool :=
  if hasError then (.err, scanned)
  else if scanned then (.err, true)
  else if cursor ≠ 1 ∨ data.length = 0 then (.err, false)
  else
    match data with
    | [] => (.err, false)
    | x :: _ => (.ok x, true)

theorem sql_row_scan_error (scanned : Bool) (cursor : Nat)
    (data : List (List SqlVal)) :
    rowScanStep true scanned cursor data = (.err, scanned) := by
  unfold rowScanStep
  simp

theorem sql_row_scan_already_scanned (cursor : Nat)
    (data : List (List SqlVal)) :
    rowScanStep false true cursor data = (.err, true) := by
  unfold rowScanStep
  simp

theorem sql_row_scan_ok (x : List SqlVal) (xs : List (List SqlVal)) :
    rowScanStep false false 1 (x :: xs) = (.ok x, true) := by
  unfold rowScanStep
  simp

theorem sql_row_scan_cursor_mismatch (cursor : Nat)
    (h : cursor ≠ 1) (data : List (List SqlVal)) :
    rowScanStep false false cursor data = (.err, false) := by
  unfold rowScanStep
  simp [h]

theorem sql_row_scan_empty_data :
    rowScanStep false false 1 [] = (.err, false) := by
  unfold rowScanStep
  simp

theorem sql_row_scan_failure_preserves_scanned (cursor : Nat)
    (h : cursor ≠ 1) (data : List (List SqlVal)) :
    (rowScanStep false false cursor data).2 = false := by
  rw [sql_row_scan_cursor_mismatch cursor h data]

theorem sql_row_scan_single_use (x : List SqlVal) (xs : List (List SqlVal)) :
    let r1 := rowScanStep false false 1 (x :: xs)
    r1.1 = .ok x ∧ r1.2 = true ∧
    (rowScanStep false r1.2 1 (x :: xs)).1 = .err := by
  unfold rowScanStep
  simp

-- identifier predicates and parser helpers
def sqlIsIdentStartM (c : Nat) : Bool :=
  (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122) || c == 95

def sqlIsIdentCharM (c : Nat) : Bool :=
  sqlIsIdentStartM c || (48 ≤ c && c ≤ 57)

theorem sql_ident_start_iff (c : Nat) :
    sqlIsIdentStartM c = true ↔
      (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨ c = 95 := by
  unfold sqlIsIdentStartM
  simp [Bool.or_eq_true, beq_iff_eq, or_assoc]

theorem sql_ident_char_iff (c : Nat) :
    sqlIsIdentCharM c = true ↔
      sqlIsIdentStartM c = true ∨ (48 ≤ c ∧ c ≤ 57) := by
  unfold sqlIsIdentCharM
  simp [Bool.or_eq_true]

theorem sql_ident_examples :
    sqlIsIdentStartM 65 = true ∧
    sqlIsIdentStartM 95 = true ∧
    sqlIsIdentStartM 48 = false ∧
    sqlIsIdentCharM 48 = true ∧
    sqlIsIdentCharM 32 = false := by decide

structure SqlTokenM where
  kind : Str
  text : Str
  deriving DecidableEq, Repr

def sqlParserPeekM (tokens : List SqlTokenM) (index : Nat) : SqlTokenM :=
  match tokens[index]? with
  | some t => t
  | none => { kind := lit "eof", text := [] }

def sqlParserNextStep (tokens : List SqlTokenM) (index : Nat) :
    SqlTokenM × Nat :=
  let tok := sqlParserPeekM tokens index
  if index < tokens.length then (tok, index + 1) else (tok, index)

theorem sql_parser_peek_eof (tokens : List SqlTokenM) (index : Nat)
    (h : tokens.length ≤ index) :
    sqlParserPeekM tokens index = { kind := lit "eof", text := [] } := by
  unfold sqlParserPeekM
  have hnone : tokens[index]? = none := List.getElem?_eq_none h
  simp [hnone]

theorem sql_parser_next_end (tokens : List SqlTokenM) (index : Nat)
    (h : tokens.length ≤ index) :
    sqlParserNextStep tokens index =
      ({ kind := lit "eof", text := [] }, index) := by
  unfold sqlParserNextStep
  have hnone : tokens[index]? = none := List.getElem?_eq_none h
  have hnot : ¬ index < tokens.length := by omega
  simp [sqlParserPeekM, hnone, hnot]

theorem sql_parser_next_advances (tokens : List SqlTokenM) (index : Nat)
    (h : index < tokens.length) :
    (sqlParserNextStep tokens index).2 = index + 1 ∧
    (sqlParserNextStep tokens index).1 = sqlParserPeekM tokens index := by
  unfold sqlParserNextStep
  simp [h]

def sqlTokenAtKeywordM (tok : SqlTokenM) (keyword : Str) : Bool :=
  tok.kind == lit "id" && lowerStr tok.text == lowerStr keyword

def sqlTokenAtSymbolM (tok : SqlTokenM) (symbol : Str) : Bool :=
  tok.kind == lit "symbol" && tok.text == symbol

theorem sql_token_at_keyword_iff (tok : SqlTokenM) (keyword : Str) :
    sqlTokenAtKeywordM tok keyword = true ↔
      tok.kind = lit "id" ∧ lowerStr tok.text = lowerStr keyword := by
  unfold sqlTokenAtKeywordM
  simp [Bool.and_eq_true, beq_iff_eq]

theorem sql_token_at_symbol_iff (tok : SqlTokenM) (symbol : Str) :
    sqlTokenAtSymbolM tok symbol = true ↔
      tok.kind = lit "symbol" ∧ tok.text = symbol := by
  unfold sqlTokenAtSymbolM
  simp [Bool.and_eq_true, beq_iff_eq]

theorem sql_parser_token_examples :
    sqlTokenAtKeywordM { kind := lit "id", text := lit "SELECT" } (lit "select") = true ∧
    sqlTokenAtKeywordM { kind := lit "string", text := lit "select" } (lit "select") = false ∧
    sqlTokenAtSymbolM { kind := lit "symbol", text := lit "," } (lit ",") = true ∧
    sqlTokenAtSymbolM { kind := lit "id", text := lit "," } (lit ",") = false := by decide

inductive SqlParseValResM where
  | ok (v : SqlVal) (nextArg : Nat)
  | err
  deriving DecidableEq, Repr

def sqlParserValueStep (tok : SqlTokenM) (args : List SqlVal)
    (argIndex : Nat) : SqlParseValResM :=
  if tok.kind = lit "string" then .ok (.text tok.text) argIndex
  else if tok.kind = lit "param" then
    match args[argIndex]? with
    | some v => .ok v (argIndex + 1)
    | none => .err
  else if tok.kind = lit "id" then
    let lower := lowerStr tok.text
    if lower = lit "null" then .ok .null argIndex
    else if lower = lit "true" then .ok (.bool true) argIndex
    else if lower = lit "false" then .ok (.bool false) argIndex
    else .err
  else if tok.kind = lit "number" then
    if containsChar cDot tok.text then .err
    else
      match parseIntStr tok.text with
      | some n => .ok (.int n) argIndex
      | none => .err
  else .err

theorem sql_parser_value_string (s : Str) (args : List SqlVal) (i : Nat) :
    sqlParserValueStep { kind := lit "string", text := s } args i =
      .ok (.text s) i := by
  unfold sqlParserValueStep
  simp

theorem sql_parser_value_id_examples :
    sqlParserValueStep { kind := lit "id", text := lit "NULL" } [] 0 =
      .ok .null 0 ∧
    sqlParserValueStep { kind := lit "id", text := lit "True" } [] 0 =
      .ok (.bool true) 0 ∧
    sqlParserValueStep { kind := lit "id", text := lit "FALSE" } [] 0 =
      .ok (.bool false) 0 ∧
    sqlParserValueStep { kind := lit "id", text := lit "foo" } [] 0 = .err := by
  decide

theorem sql_parser_value_param_hit (args : List SqlVal) (i : Nat) (v : SqlVal)
    (h : args[i]? = some v) :
    sqlParserValueStep { kind := lit "param", text := lit "?" } args i =
      .ok v (i + 1) := by
  unfold sqlParserValueStep
  have h1 : lit "param" ≠ lit "string" := by decide
  have h2 : lit "param" ≠ lit "id" := by decide
  have h3 : lit "param" ≠ lit "number" := by decide
  simp [h1, h2, h3, h]

theorem sql_parser_value_param_missing (args : List SqlVal) (i : Nat)
    (h : args[i]? = none) :
    sqlParserValueStep { kind := lit "param", text := lit "?" } args i = .err := by
  unfold sqlParserValueStep
  have h1 : lit "param" ≠ lit "string" := by decide
  have h2 : lit "param" ≠ lit "id" := by decide
  have h3 : lit "param" ≠ lit "number" := by decide
  simp [h1, h2, h3, h]

theorem sql_parser_value_param_examples :
    sqlParserValueStep { kind := lit "param", text := lit "?" } [.int 7, .text (lit "a")] 0 =
      .ok (.int 7) 1 ∧
    sqlParserValueStep { kind := lit "param", text := lit "?" } [.int 7] 1 = .err := by
  decide

theorem sql_parser_value_number_examples :
    sqlParserValueStep { kind := lit "number", text := lit "12" } [] 0 =
      .ok (.int 12) 0 ∧
    sqlParserValueStep { kind := lit "number", text := lit "1.5" } [] 0 = .err ∧
    sqlParserValueStep { kind := lit "number", text := lit "abc" } [] 0 = .err := by
  decide

-- statement classification and write/read-only gate
inductive SqlStmtKindM where
  | select
  | create
  | drop
  | insert
  | update
  | delete
  | unsupported
  deriving DecidableEq, Repr

-- SELECT is now executable through db_exec/tx_exec as well as db_query;
-- a successful SELECT returns rows_affected = 0.
def sqlExecRowsAffectedM : SqlStmtKindM → Option Nat
  | .select => some 0
  | .create => some 0
  | .drop => some 0
  | .insert => some 1
  | .update => some 1
  | .delete => some 1
  | .unsupported => none

-- Column-list validation rejects a trailing comma (which splits to an empty
-- final segment in the parser model).
def sqlCreateColumnsAccepted (cols : List Str) : Bool :=
  match cols with
  | [] => false
  | c :: cs => c ≠ [] && cs.all (fun x => x ≠ [])

theorem sql_create_columns_trailing_comma_rejected :
    sqlCreateColumnsAccepted (splitOn cComma (lit "id INTEGER,name TEXT")) = true ∧
    sqlCreateColumnsAccepted (splitOn cComma (lit "id INTEGER,")) = false := by decide

def sqlClassifyKeywordM (text : Str) : SqlStmtKindM :=
  let l := lowerStr text
  if l = lit "select" then .select
  else if l = lit "create" then .create
  else if l = lit "drop" then .drop
  else if l = lit "insert" then .insert
  else if l = lit "update" then .update
  else if l = lit "delete" then .delete
  else .unsupported

def sqlClassifyFirstTokenM : List SqlTokenM → SqlStmtKindM
  | [] => .unsupported
  | tok :: _ =>
      if tok.kind = lit "id" then sqlClassifyKeywordM tok.text
      else .unsupported

def sqlStmtIsWriteM : SqlStmtKindM → Bool
  | .create => true
  | .drop => true
  | .insert => true
  | .update => true
  | .delete => true
  | _ => false

def sqlAllowStatementM (kind : SqlStmtKindM) (allowWrite : Bool) : Bool :=
  !(sqlStmtIsWriteM kind) || allowWrite

theorem sql_classify_first_token_examples :
    sqlClassifyFirstTokenM [{ kind := lit "id", text := lit "SELECT" }] = .select ∧
    sqlClassifyFirstTokenM [{ kind := lit "id", text := lit "Create" }] = .create ∧
    sqlClassifyFirstTokenM [{ kind := lit "id", text := lit "DROP" }] = .drop ∧
    sqlClassifyFirstTokenM [{ kind := lit "id", text := lit "insert" }] = .insert ∧
    sqlClassifyFirstTokenM [{ kind := lit "id", text := lit "Update" }] = .update ∧
    sqlClassifyFirstTokenM [{ kind := lit "id", text := lit "DELETE" }] = .delete := by decide

theorem sql_classify_rejects :
    sqlClassifyFirstTokenM [] = .unsupported ∧
    sqlClassifyFirstTokenM [{ kind := lit "number", text := lit "1" }] = .unsupported ∧
    sqlClassifyFirstTokenM [{ kind := lit "id", text := lit "pragma" }] = .unsupported := by decide

theorem sql_classify_uses_first_token :
    sqlClassifyFirstTokenM
      [{ kind := lit "id", text := lit "insert" },
       { kind := lit "id", text := lit "select" }] = .insert := by decide

theorem sql_stmt_is_write_iff (k : SqlStmtKindM) :
    sqlStmtIsWriteM k = true ↔
      k = .create ∨ k = .drop ∨ k = .insert ∨ k = .update ∨ k = .delete := by
  cases k <;> simp [sqlStmtIsWriteM]

theorem sql_select_not_write :
    sqlStmtIsWriteM .select = false := rfl

theorem sql_read_only_rejects_write (k : SqlStmtKindM) :
    sqlAllowStatementM k false = true ↔ sqlStmtIsWriteM k = false := by
  unfold sqlAllowStatementM
  cases h : sqlStmtIsWriteM k <;> simp

theorem sql_allow_write_always (k : SqlStmtKindM) :
    sqlAllowStatementM k true = true := by
  unfold sqlAllowStatementM
  cases sqlStmtIsWriteM k <;> rfl

theorem sql_read_only_gate_examples :
    sqlAllowStatementM .select false = true ∧
    sqlAllowStatementM .insert false = false ∧
    sqlAllowStatementM .update false = false ∧
    sqlAllowStatementM .create false = false ∧
    sqlAllowStatementM .delete false = false ∧
    sqlAllowStatementM .drop false = false := by decide

theorem sql_exec_select_supported :
    sqlExecRowsAffectedM .select = some 0 ∧
    sqlAllowStatementM .select false = true := by decide

-- name lookup (case-insensitive columns and tables)
def sqlFindNameAux (wanted : Str) (i : Nat) : List Str → Option Nat
  | [] => none
  | n :: ns =>
      if lowerStr n = wanted then some i
      else sqlFindNameAux wanted (i + 1) ns

def sqlNameIndexM (names : List Str) (name : Str) : Option Nat :=
  sqlFindNameAux (lowerStr name) 0 names

theorem sql_name_index_head_hit (n : Str) (ns : List Str) (name : Str)
    (h : lowerStr n = lowerStr name) :
    sqlNameIndexM (n :: ns) name = some 0 := by
  unfold sqlNameIndexM sqlFindNameAux
  simp [h]

theorem sql_name_index_examples :
    sqlNameIndexM [lit "Users", lit "ID"] (lit "id") = some 1 ∧
    sqlNameIndexM [lit "Users", lit "ID"] (lit "missing") = none ∧
    sqlNameIndexM [] (lit "x") = none := by decide

-- registry and registration checks
def sqlRegistryFindM (entries : List (Str × Nat)) (name : Str) :
    Option (Str × Nat) :=
  match entries with
  | [] => none
  | (n, tag) :: rest =>
      if n = name then some (n, tag) else sqlRegistryFindM rest name

-- The source now appends in place through the shared entries array; the list
-- model appends and keeps every existing entry.
def sqlRegistryStoreM (entries : List (Str × Nat)) (entry : Str × Nat) :
    List (Str × Nat) :=
  entries ++ [entry]

theorem sql_registry_store_preserves_old (entries : List (Str × Nat))
    (entry x : Str × Nat) (h : x ∈ entries) :
    x ∈ sqlRegistryStoreM entries entry := by
  unfold sqlRegistryStoreM
  exact List.mem_append_left [entry] h

theorem sql_registry_find_store_new (entries : List (Str × Nat)) (name : Str)
    (tag : Nat) (h : sqlRegistryFindM entries name = none) :
    sqlRegistryFindM (sqlRegistryStoreM entries (name, tag)) name = some (name, tag) := by
  induction entries with
  | nil =>
      simp [sqlRegistryStoreM, sqlRegistryFindM]
  | cons e es ih =>
      rcases e with ⟨en, et⟩
      have hne : en ≠ name := by
        intro heq
        unfold sqlRegistryFindM at h
        simp [heq] at h
      have htail : sqlRegistryFindM es name = none := by
        unfold sqlRegistryFindM at h
        simp [hne] at h
        exact h
      unfold sqlRegistryStoreM
      change sqlRegistryFindM ((en, et) :: (es ++ [(name, tag)])) name =
        some (name, tag)
      unfold sqlRegistryFindM
      simp only [hne, if_false]
      have hrec : sqlRegistryFindM (es ++ [(name, tag)]) name =
          some (name, tag) := by
        simpa [sqlRegistryStoreM] using ih htail
      exact hrec

theorem sql_registry_find_head (name : Str) (tag : Nat)
    (rest : List (Str × Nat)) :
    sqlRegistryFindM ((name, tag) :: rest) name = some (name, tag) := by
  unfold sqlRegistryFindM
  simp

inductive SqlRegisterCheckM where
  | ok
  | emptyName
  | duplicate
  deriving DecidableEq, Repr

def sqlRegisterCheckM (name : Str) (isDup : Bool) : SqlRegisterCheckM :=
  if name = [] then .emptyName
  else if isDup then .duplicate
  else .ok

theorem sql_register_check_empty (isDup : Bool) :
    sqlRegisterCheckM [] isDup = .emptyName := rfl

theorem sql_register_check_duplicate (name : Str) (hne : name ≠ []) :
    sqlRegisterCheckM name true = .duplicate := by
  unfold sqlRegisterCheckM
  simp [hne]

theorem sql_register_check_fresh (name : Str) (hne : name ≠ []) :
    sqlRegisterCheckM name false = .ok := by
  unfold sqlRegisterCheckM
  simp [hne]

theorem sql_register_check_iff (name : Str) (isDup : Bool) :
    sqlRegisterCheckM name isDup = .ok ↔ name ≠ [] ∧ isDup = false := by
  unfold sqlRegisterCheckM
  by_cases h : name = []
  · simp [h]
  · cases isDup <;> simp [h]

-- isolation level names
def sqlIsolationStringM (level : Int) : Str :=
  if level = 0 then lit "Default"
  else if level = 1 then lit "Read Uncommitted"
  else if level = 2 then lit "Read Committed"
  else if level = 3 then lit "Write Committed"
  else if level = 4 then lit "Repeatable Read"
  else if level = 5 then lit "Snapshot"
  else if level = 6 then lit "Serializable"
  else if level = 7 then lit "Linearizable"
  else lit "IsolationLevel(" ++ sqlIntText level ++ [cRParen]

theorem sql_isolation_string_examples :
    sqlIsolationStringM 0 = lit "Default" ∧
    sqlIsolationStringM 1 = lit "Read Uncommitted" ∧
    sqlIsolationStringM 2 = lit "Read Committed" ∧
    sqlIsolationStringM 3 = lit "Write Committed" ∧
    sqlIsolationStringM 4 = lit "Repeatable Read" ∧
    sqlIsolationStringM 5 = lit "Snapshot" ∧
    sqlIsolationStringM 6 = lit "Serializable" ∧
    sqlIsolationStringM 7 = lit "Linearizable" ∧
    sqlIsolationStringM 8 = lit "IsolationLevel(8)" ∧
    sqlIsolationStringM (-1) = lit "IsolationLevel(-1)" := by decide

theorem sql_isolation_string_named_distinct :
    sqlIsolationStringM 0 ≠ sqlIsolationStringM 1 ∧
    sqlIsolationStringM 1 ≠ sqlIsolationStringM 2 ∧
    sqlIsolationStringM 6 ≠ sqlIsolationStringM 7 := by decide

-- connection expiry: lifetime is measured from opened_at, while idle time is
-- measured from last_used_at (falling back to opened_at when last_used <= 0).
def sqlIdleBaseM (opened lastUsed : Int) : Int :=
  if lastUsed <= 0 then opened else lastUsed

def sqlConnectionExpiredM (lifetime idle opened lastUsed now : Int) : Bool :=
  if lifetime > 0 ∧ opened > 0 ∧ now - opened ≥ lifetime then true
  else
    let base := sqlIdleBaseM opened lastUsed
    if idle > 0 ∧ base > 0 ∧ now - base ≥ idle then true
    else false

theorem sql_connection_expired_opened_zero (lifetime idle now : Int) :
    sqlConnectionExpiredM lifetime idle 0 0 now = false := by
  unfold sqlConnectionExpiredM sqlIdleBaseM
  simp

theorem sql_connection_expired_lifetime (lifetime idle opened lastUsed now : Int)
    (h : lifetime > 0 ∧ opened > 0 ∧ now - opened ≥ lifetime) :
    sqlConnectionExpiredM lifetime idle opened lastUsed now = true := by
  unfold sqlConnectionExpiredM
  simp [h]

theorem sql_connection_expired_idle
    (lifetime idle opened lastUsed now : Int)
    (hl : ¬ (lifetime > 0 ∧ opened > 0 ∧ now - opened ≥ lifetime))
    (hbase : sqlIdleBaseM opened lastUsed > 0)
    (h : idle > 0 ∧ now - sqlIdleBaseM opened lastUsed ≥ idle) :
    sqlConnectionExpiredM lifetime idle opened lastUsed now = true := by
  unfold sqlConnectionExpiredM
  simp [hl, hbase, h]

theorem sql_connection_expired_idle_without_opened
    (lifetime idle lastUsed now : Int)
    (h : idle > 0 ∧ lastUsed > 0 ∧ now - lastUsed ≥ idle) :
    sqlConnectionExpiredM lifetime idle 0 lastUsed now = true := by
  unfold sqlConnectionExpiredM sqlIdleBaseM
  have hpos : ¬ lastUsed ≤ 0 := by omega
  simp [hpos, h]

theorem sql_connection_expired_not
    (lifetime idle opened lastUsed now : Int)
    (hl : ¬ (lifetime > 0 ∧ opened > 0 ∧ now - opened ≥ lifetime))
    (hi : ¬ (idle > 0 ∧ sqlIdleBaseM opened lastUsed > 0 ∧
      now - sqlIdleBaseM opened lastUsed ≥ idle)) :
    sqlConnectionExpiredM lifetime idle opened lastUsed now = false := by
  unfold sqlConnectionExpiredM
  simp [hl, hi]

theorem sql_connection_expired_examples :
    sqlConnectionExpiredM 100 50 10 10 110 = true ∧
    sqlConnectionExpiredM 100 50 10 60 105 = false ∧
    sqlConnectionExpiredM 100 50 10 60 110 = true ∧
    sqlConnectionExpiredM 1000 50 10 60 110 = true ∧
    sqlConnectionExpiredM 100 50 0 60 110 = true ∧
    sqlConnectionExpiredM 1000 50 10 0 60 = true ∧
    sqlConnectionExpiredM 0 0 10 60 1000000 = false := by decide

def sqlNormalizeDurationM (d : Int) : Int :=
  if d < 0 then 0 else d

theorem sql_normalize_duration_clamps (d : Int) :
    sqlNormalizeDurationM d = (if d < 0 then 0 else d) ∧
    sqlNormalizeDurationM d ≥ 0 := by
  unfold sqlNormalizeDurationM
  by_cases h : d < 0 <;> simp [h] <;> omega

structure SqlConnTimingM where
  lifetime : Int
  idle : Int
  opened : Int
  lastUsed : Int
  deriving DecidableEq, Repr

def sqlSetConnTimingM (c : SqlConnTimingM) (lifetime idle : Int) : SqlConnTimingM :=
  { lifetime := sqlNormalizeDurationM lifetime,
    idle := sqlNormalizeDurationM idle,
    opened := c.opened,
    lastUsed := c.lastUsed }

theorem sql_set_conn_timing_preserves_opened (c : SqlConnTimingM)
    (lifetime idle : Int) :
    (sqlSetConnTimingM c lifetime idle).opened = c.opened := rfl

theorem sql_set_conn_timing_preserves_last_used (c : SqlConnTimingM)
    (lifetime idle : Int) :
    (sqlSetConnTimingM c lifetime idle).lastUsed = c.lastUsed := rfl

def sqlExpireStep (lifetime idle opened lastUsed now : Int) : Int :=
  if sqlConnectionExpiredM lifetime idle opened lastUsed now then now else opened

def sqlExpireLastUsedStep (lifetime idle opened lastUsed now : Int) : Int :=
  if sqlConnectionExpiredM lifetime idle opened lastUsed now then now else lastUsed

theorem sql_expire_step_updates_iff (lifetime idle opened lastUsed now : Int) :
    sqlExpireStep lifetime idle opened lastUsed now =
      (if sqlConnectionExpiredM lifetime idle opened lastUsed now then now else opened) := rfl

theorem sql_expire_step_expired (lifetime idle opened lastUsed now : Int)
    (h : sqlConnectionExpiredM lifetime idle opened lastUsed now = true) :
    sqlExpireStep lifetime idle opened lastUsed now = now := by
  unfold sqlExpireStep
  simp [h]

theorem sql_expire_step_fresh (lifetime idle opened lastUsed now : Int)
    (h : sqlConnectionExpiredM lifetime idle opened lastUsed now = false) :
    sqlExpireStep lifetime idle opened lastUsed now = opened := by
  unfold sqlExpireStep
  simp [h]

theorem sql_expire_last_used_step_expired (lifetime idle opened lastUsed now : Int)
    (h : sqlConnectionExpiredM lifetime idle opened lastUsed now = true) :
    sqlExpireLastUsedStep lifetime idle opened lastUsed now = now := by
  unfold sqlExpireLastUsedStep
  simp [h]

theorem sql_expire_last_used_step_fresh (lifetime idle opened lastUsed now : Int)
    (h : sqlConnectionExpiredM lifetime idle opened lastUsed now = false) :
    sqlExpireLastUsedStep lifetime idle opened lastUsed now = lastUsed := by
  unfold sqlExpireLastUsedStep
  simp [h]

theorem sql_expire_resets_both_example :
    sqlExpireStep 100 50 10 60 120 = 120 ∧
    sqlExpireLastUsedStep 100 50 10 60 120 = 120 ∧
    sqlExpireStep 100 50 10 60 105 = 10 ∧
    sqlExpireLastUsedStep 100 50 10 60 105 = 60 := by decide

-- row column type inference (first non-null sample, nullability from any null)
def sqlFirstNonNull : List SqlVal → SqlVal
  | [] => .null
  | .null :: rest => sqlFirstNonNull rest
  | v :: _ => v

def sqlColumnHasNull : List SqlVal → Bool
  | [] => false
  | .null :: _ => true
  | _ :: rest => sqlColumnHasNull rest

theorem sql_first_non_null_skips_nulls (v : SqlVal) (rest : List SqlVal)
    (h : v ≠ .null) :
    sqlFirstNonNull (.null :: v :: rest) = v := by
  cases v <;> simp_all [sqlFirstNonNull]

theorem sql_first_non_null_beats_later (a b : SqlVal) (rest : List SqlVal)
    (ha : a ≠ .null) :
    sqlFirstNonNull (a :: b :: rest) = a := by
  cases a <;> simp_all [sqlFirstNonNull]

theorem sql_first_non_null_all_null (n : Nat) :
    sqlFirstNonNull (List.replicate n .null) = .null := by
  induction n with
  | zero => rfl
  | succ n ih =>
      simp [List.replicate_succ, sqlFirstNonNull, ih]

theorem sql_column_has_null_iff (col : List SqlVal) :
    sqlColumnHasNull col = true ↔ SqlVal.null ∈ col := by
  induction col with
  | nil => simp [sqlColumnHasNull]
  | cons v vs ih =>
      cases v <;> simp [sqlColumnHasNull, ih]

theorem sql_column_has_null_examples :
    sqlColumnHasNull [.int 1, .null, .text (lit "a")] = true ∧
    sqlColumnHasNull [.int 1, .bool true] = false ∧
    sqlColumnHasNull [] = false := by decide

def sqlDatabaseTypeNameM : SqlVal → Str
  | .null => []
  | .int _ => lit "INTEGER"
  | .float _ => lit "REAL"
  | .text _ => lit "TEXT"
  | .bytes _ => lit "BLOB"
  | .bool _ => lit "BOOLEAN"

def sqlScanTypeNameM : SqlVal → Str
  | .null => lit "any"
  | .int _ => lit "int64"
  | .float _ => lit "float64"
  | .text _ => lit "string"
  | .bytes _ => lit "[]uint8"
  | .bool _ => lit "bool"

theorem sql_type_names_examples :
    sqlDatabaseTypeNameM .null = [] ∧
    sqlDatabaseTypeNameM (.int 1) = lit "INTEGER" ∧
    sqlDatabaseTypeNameM (.float 1) = lit "REAL" ∧
    sqlDatabaseTypeNameM (.text []) = lit "TEXT" ∧
    sqlDatabaseTypeNameM (.bytes []) = lit "BLOB" ∧
    sqlDatabaseTypeNameM (.bool true) = lit "BOOLEAN" ∧
    sqlScanTypeNameM .null = lit "any" ∧
    sqlScanTypeNameM (.int 1) = lit "int64" ∧
    sqlScanTypeNameM (.float 1) = lit "float64" ∧
    sqlScanTypeNameM (.text []) = lit "string" ∧
    sqlScanTypeNameM (.bytes []) = lit "[]uint8" ∧
    sqlScanTypeNameM (.bool true) = lit "bool" := by decide

structure SqlColumnTypeM where
  name : Str
  databaseTypeName : Str
  length : Int
  hasLength : Bool
  decimalPrecision : Int
  decimalScale : Int
  hasDecimal : Bool
  nullable : Bool
  hasNullable : Bool
  scanType : Str
  deriving DecidableEq, Repr

def sqlColumnTypeFromSample (name : Str) (sample : SqlVal) (nullable : Bool) :
    SqlColumnTypeM :=
  { name := name,
    databaseTypeName := sqlDatabaseTypeNameM sample,
    length := -1,
    hasLength := false,
    decimalPrecision := 0,
    decimalScale := 0,
    hasDecimal := false,
    nullable := nullable,
    hasNullable := true,
    scanType := sqlScanTypeNameM sample }

theorem sql_column_type_from_sample_fields (name : Str) (sample : SqlVal)
    (nullable : Bool) :
    (sqlColumnTypeFromSample name sample nullable).name = name ∧
    (sqlColumnTypeFromSample name sample nullable).hasLength = false ∧
    (sqlColumnTypeFromSample name sample nullable).hasDecimal = false ∧
    (sqlColumnTypeFromSample name sample nullable).hasNullable = true ∧
    (sqlColumnTypeFromSample name sample nullable).nullable = nullable ∧
    (sqlColumnTypeFromSample name sample nullable).scanType = sqlScanTypeNameM sample := by
  simp [sqlColumnTypeFromSample]

def sqlColumnTypeLengthOpt (c : SqlColumnTypeM) : Option Int :=
  if c.hasLength then some c.length else none

def sqlColumnTypeDecimalOpt (c : SqlColumnTypeM) : Option (Int × Int) :=
  if c.hasDecimal then some (c.decimalPrecision, c.decimalScale) else none

def sqlColumnTypeNullableOpt (c : SqlColumnTypeM) : Option Bool :=
  if c.hasNullable then some c.nullable else none

theorem sql_column_type_accessors_from_sample (name : Str) (sample : SqlVal)
    (nullable : Bool) :
    sqlColumnTypeLengthOpt (sqlColumnTypeFromSample name sample nullable) = none ∧
    sqlColumnTypeDecimalOpt (sqlColumnTypeFromSample name sample nullable) = none ∧
    sqlColumnTypeNullableOpt (sqlColumnTypeFromSample name sample nullable) =
      some nullable := by
  simp [sqlColumnTypeLengthOpt, sqlColumnTypeDecimalOpt, sqlColumnTypeNullableOpt,
    sqlColumnTypeFromSample]

theorem sql_column_type_nullable_of_any_null (name : Str) (col : List SqlVal)
    (h : sqlColumnHasNull col = true) :
    sqlColumnTypeNullableOpt
      (sqlColumnTypeFromSample name (sqlFirstNonNull col) true) = some true := by
  simp [sqlColumnTypeNullableOpt, sqlColumnTypeFromSample]

-- transaction and connection guards
inductive TxCheckM where
  | ok
  | doneErr
  deriving DecidableEq, Repr

def sqlTxCheckM (done : Bool) : TxCheckM :=
  if done then .doneErr else .ok

theorem sql_tx_check_done_rejects :
    sqlTxCheckM true = .doneErr := rfl

theorem sql_tx_check_open_ok :
    sqlTxCheckM false = .ok := rfl

theorem sql_tx_check_iff (done : Bool) :
    sqlTxCheckM done = .ok ↔ done = false := by
  unfold sqlTxCheckM
  cases done <;> decide

def sqlTxFinishStep (done : Bool) : TxCheckM × Bool :=
  match sqlTxCheckM done with
  | .doneErr => (.doneErr, done)
  | .ok => (.ok, true)

theorem sql_tx_finish_once (done : Bool) :
    (sqlTxFinishStep done).1 = sqlTxCheckM done ∧
    (done = false → (sqlTxFinishStep done).2 = true) := by
  unfold sqlTxFinishStep
  cases done <;> simp [sqlTxCheckM]

theorem sql_tx_finish_second_rejected :
    (sqlTxFinishStep (sqlTxFinishStep false).2).1 = .doneErr := by
  decide

-- ===========================================================================
-- 20. stdlib/ext/database/sqldriver.x
-- ===========================================================================

inductive DriverConvKind where
  | default
  | bool
  | int32
  | string
  deriving DecidableEq, Repr

def driverConverterKind : DriverConvKind → Nat
  | .default => 0
  | .bool => 1
  | .int32 => 2
  | .string => 3

theorem sqldriver_converter_kinds :
    driverConverterKind .default = 0 ∧
    driverConverterKind .bool = 1 ∧
    driverConverterKind .int32 = 2 ∧
    driverConverterKind .string = 3 := by decide

def sqldriverBoolConvert (value : SqlVal) : Option SqlVal :=
  match value with
  | .bool b => some (.bool b)
  | .int n => match sqlBoolFromIntAssign n with
              | some b => some (.bool b)
              | none => none
  | .text s => match sqlBoolFromTextAssign s with
               | some b => some (.bool b)
               | none => none
  | .bytes b => match sqlBoolFromTextAssign b with
                | some flag => some (.bool flag)
                | none => none
  | .null => none
  | .float _ => none

def sqldriverInt32Convert (value : SqlVal) : Option SqlVal :=
  match value with
  | .int n =>
      if -2147483648 ≤ n ∧ n ≤ 2147483647 then some (.int n) else none
  | .text s =>
      match parseIntStr s with
      | some n =>
          if -2147483648 ≤ n ∧ n ≤ 2147483647 then some (.int n) else none
      | none => none
  | _ => none

def sqldriverStringConvert (value : SqlVal) : Option SqlVal :=
  match value with
  | .text s => some (.text s)
  | .bytes b => some (.text b)
  | .null => some (.text (lit "<nil>"))
  | .int n => some (.text (sqlIntText n))
  | .float f => some (.text (sqlIntText f))
  | .bool b => some (.text (sqlBoolText b))

def sqldriverConvertValue (kind : DriverConvKind) (value : SqlVal) : Option SqlVal :=
  match kind with
  | .bool => sqldriverBoolConvert value
  | .int32 => sqldriverInt32Convert value
  | .string => sqldriverStringConvert value
  | .default => some value

theorem sqldriver_bool_converter_bool (b : Bool) :
    sqldriverConvertValue .bool (.bool b) = some (.bool b) := by
  cases b <;> rfl

theorem sqldriver_bool_converter_int_examples :
    sqldriverConvertValue .bool (.int 0) = some (.bool false) ∧
    sqldriverConvertValue .bool (.int 1) = some (.bool true) ∧
    sqldriverConvertValue .bool (.int 2) = none ∧
    sqldriverConvertValue .bool (.int (-1)) = none := by decide

theorem sqldriver_bool_converter_rejects_null_float :
    sqldriverConvertValue .bool .null = none ∧
    sqldriverConvertValue .bool (.float 1) = none := by decide

theorem sqldriver_bool_converter_text :
    sqldriverConvertValue .bool (.text (lit "true")) = some (.bool true) ∧
    sqldriverConvertValue .bool (.text (lit "F")) = some (.bool false) ∧
    sqldriverConvertValue .bool (.text (lit "yes")) = none := by decide

theorem sqldriver_int32_bounds :
    sqldriverConvertValue .int32 (.int 2147483647) = some (.int 2147483647) ∧
    sqldriverConvertValue .int32 (.int 2147483648) = none ∧
    sqldriverConvertValue .int32 (.int (-2147483648)) = some (.int (-2147483648)) ∧
    sqldriverConvertValue .int32 (.int (-2147483649)) = none := by decide

theorem sqldriver_int32_text_parse :
    sqldriverConvertValue .int32 (.text (lit "123")) = some (.int 123) ∧
    sqldriverConvertValue .int32 (.text (lit "x")) = none := by decide

theorem sqldriver_int32_rejects_other :
    sqldriverConvertValue .int32 .null = none ∧
    sqldriverConvertValue .int32 (.float 1) = none ∧
    sqldriverConvertValue .int32 (.bool true) = none ∧
    sqldriverConvertValue .int32 (.bytes [1]) = none := by decide

theorem sqldriver_string_converter_null :
    sqldriverConvertValue .string .null = some (.text (lit "<nil>")) := rfl

theorem sqldriver_string_converter_bytes_to_text :
    sqldriverConvertValue .string (.bytes (lit "abc")) =
      some (.text (lit "abc")) := rfl

theorem sqldriver_string_converter_examples :
    sqldriverConvertValue .string (.text (lit "x")) = some (.text (lit "x")) ∧
    sqldriverConvertValue .string (.bytes (lit "abc")) = some (.text (lit "abc")) ∧
    sqldriverConvertValue .string (.int 42) = some (.text (lit "42")) ∧
    sqldriverConvertValue .string (.bool true) = some (.text (lit "true")) ∧
    sqldriverConvertValue .string (.bool false) = some (.text (lit "false")) := by decide

theorem sqldriver_default_converter_identity (v : SqlVal) :
    sqldriverConvertValue .default v = some v := rfl

def sqldriverNullConvert (kind : DriverConvKind) (value : SqlVal) : Option SqlVal :=
  match value with
  | .null => some .null
  | _ => sqldriverConvertValue kind value

def sqldriverNotNullConvert (kind : DriverConvKind) (value : SqlVal) : Option SqlVal :=
  match value with
  | .null => none
  | _ => sqldriverConvertValue kind value

theorem sqldriver_null_converter_null_passthrough (kind : DriverConvKind) :
    sqldriverNullConvert kind .null = some .null := rfl

theorem sqldriver_null_converter_delegates (kind : DriverConvKind) (v : SqlVal)
    (h : v ≠ .null) :
    sqldriverNullConvert kind v = sqldriverConvertValue kind v := by
  cases v <;> simp_all [sqldriverNullConvert]

theorem sqldriver_not_null_converter_rejects_null (kind : DriverConvKind) :
    sqldriverNotNullConvert kind .null = none := rfl

theorem sqldriver_not_null_converter_delegates (kind : DriverConvKind) (v : SqlVal)
    (h : v ≠ .null) :
    sqldriverNotNullConvert kind v = sqldriverConvertValue kind v := by
  cases v <;> simp_all [sqldriverNotNullConvert]

theorem sqldriver_not_null_string_rejects_null :
    sqldriverNotNullConvert .string .null = none := rfl

-- driver connection/statement/tx state guards
def sqldriverConnCheckM (closed : Bool) : Bool := !closed

theorem sqldriver_conn_check_iff (closed : Bool) :
    sqldriverConnCheckM closed = true ↔ closed = false := by
  unfold sqldriverConnCheckM
  cases closed <;> decide

def sqldriverStmtNumInputM : Int := -1

theorem sqldriver_stmt_num_input :
    sqldriverStmtNumInputM = -1 := rfl

def sqldriverRowsHasNextResultSetM : Bool := false

theorem sqldriver_rows_has_next_result_set_false :
    sqldriverRowsHasNextResultSetM = false := rfl

def sqldriverTxIsolationSupportedM (isolation : Int) : Bool :=
  isolation == 0

theorem sqldriver_tx_isolation_supported_iff (isolation : Int) :
    sqldriverTxIsolationSupportedM isolation = true ↔ isolation = 0 := by
  unfold sqldriverTxIsolationSupportedM
  simp [beq_iff_eq]

theorem sqldriver_tx_isolation_examples :
    sqldriverTxIsolationSupportedM 0 = true ∧
    sqldriverTxIsolationSupportedM 1 = false ∧
    sqldriverTxIsolationSupportedM 5 = false := by decide

-- ===========================================================================
-- 21. stdlib/ext/system/binmax.x
-- ===========================================================================

inductive BinOrder where
  | big
  | little
  deriving DecidableEq, Repr

def binmaxNativeIsBig : Bool := false

theorem binmax_native_is_little : binmaxNativeIsBig = false := rfl

def binmaxOrderStringM : BinOrder → Str
  | .big => lit "BigEndian"
  | .little => lit "LittleEndian"

theorem binmax_order_string_examples :
    binmaxOrderStringM .big = lit "BigEndian" ∧
    binmaxOrderStringM .little = lit "LittleEndian" := by decide

theorem binmax_order_string_injective (a b : BinOrder)
    (h : binmaxOrderStringM a = binmaxOrderStringM b) : a = b := by
  cases a <;> cases b <;> simp only [binmaxOrderStringM] at h ⊢
  all_goals first | rfl | exact absurd h (by decide)

def binmaxSizeM (width : Nat) : Nat := width

theorem binmax_size_identity (width : Nat) : binmaxSizeM width = width := rfl

theorem binmax_size_examples :
    binmaxSizeM 1 = 1 ∧ binmaxSizeM 2 = 2 ∧
    binmaxSizeM 4 = 4 ∧ binmaxSizeM 8 = 8 := by decide

theorem decLe_wN (k v : Nat) (hv : v < 256 ^ k) : decLe k (wN k v) = v := by
  induction k generalizing v with
  | zero =>
      have hv0 : v = 0 := by simp at hv; omega
      subst v
      simp [decLe, wN]
  | succ k ih =>
      have hpow : 256 ^ (k + 1) = 256 ^ k * 256 := Nat.pow_succ 256 k
      have hv' : v < 256 * 256 ^ k := by
        rw [Nat.mul_comm]
        rw [← hpow]
        exact hv
      have hdiv : v / 256 < 256 ^ k := Nat.div_lt_of_lt_mul hv'
      have hrec := ih (v / 256) hdiv
      unfold wN decLe
      change (v % 256) + 256 * decLe k (wN k (v / 256)) = v
      rw [hrec]
      exact Nat.mod_add_div v 256

def binmaxEncodeM (order : BinOrder) (value width : Nat) : Str :=
  match order with
  | .little => wN width value
  | .big => (wN width value).reverse

def binmaxDecodeNatM (order : BinOrder) (data : Str) (offset width : Nat) :
    Option Nat :=
  if data.length < offset + width then none
  else
    let slice := (data.drop offset).take width
    match order with
    | .little => some (decLe width slice)
    | .big => some (decLe width slice.reverse)

def binmaxDecodeM (order : BinOrder) (data : Str) (offset : Int) (width : Nat) :
    Option Nat :=
  if offset < 0 then none
  else binmaxDecodeNatM order data offset.toNat width

theorem binmax_decode_encode (order : BinOrder) (width v : Nat)
    (hv : v < 256 ^ width) :
    binmaxDecodeM order (binmaxEncodeM order v width) 0 width = some v := by
  have h0 : ¬ (0 : Int) < 0 := by omega
  cases order with
  | little =>
      unfold binmaxDecodeM binmaxDecodeNatM binmaxEncodeM
      dsimp only
      rw [if_neg h0]
      have hz0 : Int.toNat 0 = 0 := rfl
      rw [hz0, Nat.zero_add]
      have hlt : ¬ (wN width v).length < width := by
        rw [wN_length]
        omega
      rw [if_neg hlt]
      have hslice : ((wN width v).drop 0).take width = wN width v := by
        have hd : (wN width v).drop 0 = wN width v := rfl
        rw [hd]
        apply List.take_of_length_le
        rw [wN_length]
        exact Nat.le_refl width
      rw [hslice]
      exact congrArg some (decLe_wN width v hv)
  | big =>
      unfold binmaxDecodeM binmaxDecodeNatM binmaxEncodeM
      dsimp only
      rw [if_neg h0]
      have hz0 : Int.toNat 0 = 0 := rfl
      rw [hz0, Nat.zero_add]
      have hrevlen : ((wN width v).reverse).length = width := by simp [wN_length]
      have hlt : ¬ ((wN width v).reverse).length < width := by
        rw [hrevlen]
        omega
      rw [if_neg hlt]
      have htake : ((wN width v).reverse).take width = (wN width v).reverse := by
        apply List.take_of_length_le
        rw [hrevlen]
        exact Nat.le_refl width
      have hdrop : ((wN width v).reverse).drop 0 = (wN width v).reverse := rfl
      rw [hdrop, htake]
      have hrevrev : ((wN width v).reverse).reverse = wN width v := List.reverse_reverse _
      rw [hrevrev]
      exact congrArg some (decLe_wN width v hv)

def binmaxEncodeFieldsM (order : BinOrder) : List (Nat × Nat) → Str
  | [] => []
  | (width, value) :: rest =>
      binmaxEncodeM order value width ++ binmaxEncodeFieldsM order rest

def binmaxSumWidths : List (Nat × Nat) → Nat
  | [] => 0
  | (width, _) :: rest => width + binmaxSumWidths rest

theorem binmax_encode_fields_length (order : BinOrder) (fields : List (Nat × Nat)) :
    (binmaxEncodeFieldsM order fields).length = binmaxSumWidths fields := by
  induction fields with
  | nil => rfl
  | cons f rest ih =>
      rcases f with ⟨width, value⟩
      unfold binmaxEncodeFieldsM binmaxSumWidths
      rw [List.length_append, ih]
      cases order <;> simp [binmaxEncodeM, wN_length]

theorem binmax_encode_fields_example :
    binmaxEncodeFieldsM .little [(2, 1), (1, 2)] = [1, 0, 2] := by decide

structure BinReaderM where
  order : BinOrder
  data : Str
  pos : Int
  deriving DecidableEq, Repr

def binReaderReadStep (r : BinReaderM) (width : Nat) : Option Nat × Int :=
  match binmaxDecodeM r.order r.data r.pos width with
  | some v => (some v, r.pos + Int.ofNat width)
  | none => (none, r.pos)

theorem binmax_reader_error_keeps_pos (r : BinReaderM) (width : Nat)
    (h : binmaxDecodeM r.order r.data r.pos width = none) :
    binReaderReadStep r width = (none, r.pos) := by
  unfold binReaderReadStep
  rw [h]

theorem binmax_reader_success_advances (r : BinReaderM) (width : Nat) (v : Nat)
    (h : binmaxDecodeM r.order r.data r.pos width = some v) :
    (binReaderReadStep r width).1 = some v ∧
    (binReaderReadStep r width).2 = r.pos + Int.ofNat width := by
  unfold binReaderReadStep
  rw [h]
  constructor <;> rfl

theorem binmax_reader_roundtrip (order : BinOrder) (width v : Nat)
    (hv : v < 256 ^ width) :
    binReaderReadStep { order := order, data := binmaxEncodeM order v width, pos := 0 } width =
      (some v, Int.ofNat width) := by
  unfold binReaderReadStep
  rw [binmax_decode_encode order width v hv]
  simp

def binmaxWriterAppendM (out : Str) (order : BinOrder) (value width : Nat) : Str :=
  out ++ binmaxEncodeM order value width

theorem binmax_writer_append_preserves_prefix (out : Str) (order : BinOrder)
    (value width : Nat) :
    (binmaxWriterAppendM out order value width).take out.length = out := by
  unfold binmaxWriterAppendM
  exact List.take_left

theorem binmax_writer_append_length (out : Str) (order : BinOrder)
    (value width : Nat) :
    (binmaxWriterAppendM out order value width).length = out.length + width := by
  unfold binmaxWriterAppendM
  rw [List.length_append]
  cases order <;> simp [binmaxEncodeM, wN_length]

-- ===========================================================================
-- 22. stdlib/ext/system/buildinfo.x
-- ===========================================================================

def buildinfoMagic : Str := [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58]

theorem buildinfo_magic_length : buildinfoMagic.length = 14 := rfl

theorem buildinfo_magic_content :
    buildinfoMagic = [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58] := rfl

def buildinfoFindMagicAux (i : Int) : Str → Int
  | [] => -1
  | s@(_ :: xs) =>
      if s.length < 14 then -1
      else if s.take 14 = buildinfoMagic then i
      else buildinfoFindMagicAux (i + 1) xs

def buildinfoFindMagicM (data : Str) : Int := buildinfoFindMagicAux 0 data

theorem buildinfo_find_magic_empty : buildinfoFindMagicM [] = -1 := rfl

theorem buildinfo_find_magic_exact : buildinfoFindMagicM buildinfoMagic = 0 := by decide

theorem buildinfo_find_magic_prefix :
    buildinfoFindMagicM ([0, 1] ++ buildinfoMagic) = 2 := by decide

theorem buildinfo_find_magic_too_short (s : Str) (h : s.length < 14) :
    buildinfoFindMagicM s = -1 := by
  cases s with
  | nil => rfl
  | cons x xs =>
      unfold buildinfoFindMagicM buildinfoFindMagicAux
      rw [if_pos h]

def buildinfoUlebDecodeM : Str → Nat × Nat
  | [] => (0, 0)
  | b :: rest =>
      let low := b % 128
      if b < 128 then (low, 1)
      else
        let r := buildinfoUlebDecodeM rest
        (low + 128 * r.1, r.2 + 1)

def buildinfoUlebSizeM : Str → Nat
  | [] => 0
  | b :: rest => if b < 128 then 1 else 1 + buildinfoUlebSizeM rest

theorem buildinfo_uleb_examples :
    buildinfoUlebDecodeM [] = (0, 0) ∧
    buildinfoUlebDecodeM [0x7f] = (127, 1) ∧
    buildinfoUlebDecodeM [0x80, 0x01] = (128, 2) ∧
    buildinfoUlebDecodeM [0xac, 0x02] = (300, 2) := by decide

theorem buildinfo_uleb_size_matches (s : Str) :
    (buildinfoUlebDecodeM s).2 = buildinfoUlebSizeM s := by
  induction s with
  | nil => rfl
  | cons b rest ih =>
      unfold buildinfoUlebDecodeM buildinfoUlebSizeM
      by_cases hb : b < 128
      · simp [hb]
      · simp [hb, ih]
        omega

def buildinfoSplitTabsAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = cTab then cur.reverse :: buildinfoSplitTabsAux [] cs
      else if c = cLF ∨ c = cCR then buildinfoSplitTabsAux cur cs
      else buildinfoSplitTabsAux (c :: cur) cs

def buildinfoSplitTabsM (s : Str) : List Str := buildinfoSplitTabsAux [] s

theorem buildinfo_split_tabs_examples :
    buildinfoSplitTabsM [] = [[]] ∧
    buildinfoSplitTabsM (lit "a\tb") = [lit "a", lit "b"] ∧
    buildinfoSplitTabsM (lit "a\r\n\tb\nc") = [lit "a", lit "bc"] ∧
    buildinfoSplitTabsM (lit "a\t") = [lit "a", []] := by decide

structure BuildInfoModuleM where
  path : Str
  version : Str
  sumText : Str
  replacePath : Str
  replaceVersion : Str
  replaceSum : Str
  deriving DecidableEq, Repr

def buildInfoEmptyModule : BuildInfoModuleM :=
  { path := [], version := [], sumText := [], replacePath := [],
    replaceVersion := [], replaceSum := [] }

def buildInfoModuleMk (path version sumText : Str) : BuildInfoModuleM :=
  { path := path, version := version, sumText := sumText,
    replacePath := [], replaceVersion := [], replaceSum := [] }

structure ModInfoStateM where
  path : Str
  main : BuildInfoModuleM
  deps : List BuildInfoModuleM
  settings : List (Str × Str)
  depIndex : Option Nat
  pendingReplace : Bool
  deriving DecidableEq, Repr

def buildInfoEmptyState : ModInfoStateM :=
  { path := [], main := buildInfoEmptyModule, deps := [], settings := [],
    depIndex := none, pendingReplace := false }

-- path and build lines clear replacement state; mod/dep arm pending replace.
def modApplyPath (st : ModInfoStateM) (name : Str) : ModInfoStateM :=
  { st with path := name, depIndex := none, pendingReplace := false }

def modApplyMod (st : ModInfoStateM) (path version sumText : Str) : ModInfoStateM :=
  { st with main := buildInfoModuleMk path version sumText,
            depIndex := none, pendingReplace := true }

def modApplyDep (st : ModInfoStateM) (path version sumText : Str) : ModInfoStateM :=
  let m := buildInfoModuleMk path version sumText
  { st with deps := st.deps ++ [m], depIndex := some st.deps.length,
            pendingReplace := true }

def updateModuleAt (i : Nat) (f : BuildInfoModuleM → BuildInfoModuleM) :
    List BuildInfoModuleM → List BuildInfoModuleM
  | [] => []
  | x :: xs =>
      if i = 0 then f x :: xs else x :: updateModuleAt (i - 1) f xs

def modApplyReplace (st : ModInfoStateM) (rp rv rs : Str) : ModInfoStateM :=
  if !st.pendingReplace then st
  else
    match st.depIndex with
    | none =>
        { st with main := { st.main with
            replacePath := rp, replaceVersion := rv, replaceSum := rs },
                   depIndex := none, pendingReplace := false }
    | some i =>
        let f : BuildInfoModuleM → BuildInfoModuleM := fun old =>
          { path := old.path, version := old.version, sumText := old.sumText,
            replacePath := rp, replaceVersion := rv, replaceSum := rs }
        let newDeps := updateModuleAt i f st.deps
        { st with deps := newDeps, depIndex := none, pendingReplace := false }

def modApplyBuild (st : ModInfoStateM) (kv : Str) : ModInfoStateM :=
  let cleared := { st with depIndex := none, pendingReplace := false }
  match findChar cEq kv with
  | none => cleared
  | some pos =>
      { cleared with settings := st.settings ++ [(kv.take pos, kv.drop (pos + 1))] }

theorem buildinfo_apply_path (st : ModInfoStateM) (name : Str) :
    (modApplyPath st name).path = name ∧
    (modApplyPath st name).main = st.main ∧
    (modApplyPath st name).deps = st.deps ∧
    (modApplyPath st name).depIndex = none ∧
    (modApplyPath st name).pendingReplace = false := by
  simp [modApplyPath]

theorem buildinfo_apply_mod_fields (st : ModInfoStateM) (path version sumText : Str) :
    (modApplyMod st path version sumText).main.path = path ∧
    (modApplyMod st path version sumText).main.version = version ∧
    (modApplyMod st path version sumText).main.sumText = sumText ∧
    (modApplyMod st path version sumText).main.replacePath = [] ∧
    (modApplyMod st path version sumText).depIndex = none ∧
    (modApplyMod st path version sumText).pendingReplace = true := by
  simp [modApplyMod, buildInfoModuleMk]

theorem buildinfo_mod_resets_dep_index (st : ModInfoStateM)
    (path version sumText : Str) :
    (modApplyMod st path version sumText).depIndex = none ∧
    (modApplyMod st path version sumText).pendingReplace = true := by
  simp [modApplyMod]

theorem buildinfo_apply_dep_appends (st : ModInfoStateM) (path version sumText : Str) :
    (modApplyDep st path version sumText).deps.length = st.deps.length + 1 ∧
    (modApplyDep st path version sumText).depIndex = some st.deps.length ∧
    (modApplyDep st path version sumText).pendingReplace = true := by
  simp [modApplyDep]

theorem buildinfo_apply_replace_no_dep_updates_main (st : ModInfoStateM)
    (rp rv rs : Str) (h : st.depIndex = none) (hp : st.pendingReplace = true) :
    (modApplyReplace st rp rv rs).main.replacePath = rp ∧
    (modApplyReplace st rp rv rs).main.path = st.main.path ∧
    (modApplyReplace st rp rv rs).deps = st.deps ∧
    (modApplyReplace st rp rv rs).depIndex = none ∧
    (modApplyReplace st rp rv rs).pendingReplace = false := by
  unfold modApplyReplace
  simp [hp, h]

theorem buildinfo_apply_replace_without_pending_noop (st : ModInfoStateM)
    (rp rv rs : Str) (hp : st.pendingReplace = false) :
    modApplyReplace st rp rv rs = st := by
  unfold modApplyReplace
  simp [hp]

theorem update_module_at_length (i : Nat) (f : BuildInfoModuleM → BuildInfoModuleM)
    (l : List BuildInfoModuleM) :
    (updateModuleAt i f l).length = l.length := by
  induction l generalizing i with
  | nil => rfl
  | cons x xs ih =>
      unfold updateModuleAt
      split <;> simp [ih]

theorem buildinfo_apply_replace_dep_updates_only_dep (st : ModInfoStateM)
    (rp rv rs : Str) (i : Nat) (h : st.depIndex = some i)
    (hp : st.pendingReplace = true) :
    (modApplyReplace st rp rv rs).main = st.main ∧
    (modApplyReplace st rp rv rs).deps.length = st.deps.length ∧
    (modApplyReplace st rp rv rs).depIndex = none ∧
    (modApplyReplace st rp rv rs).pendingReplace = false := by
  unfold modApplyReplace
  simp [hp, h, update_module_at_length]

theorem buildinfo_apply_build_examples :
    (modApplyBuild buildInfoEmptyState (lit "vcs=git")).settings =
      [(lit "vcs", lit "git")] ∧
    (modApplyBuild buildInfoEmptyState (lit "a=b=c")).settings =
      [(lit "a", lit "b=c")] ∧
    (modApplyBuild buildInfoEmptyState (lit "novalue")).settings = [] := by decide

theorem buildinfo_apply_build_resets_pending (st : ModInfoStateM) (kv : Str) :
    (modApplyBuild st kv).depIndex = none ∧
    (modApplyBuild st kv).pendingReplace = false := by
  unfold modApplyBuild
  split <;> simp

def buildinfoFlagsOk (flags : Nat) : Bool :=
  !((flags &&& 2) == 0)

theorem buildinfo_flags_ok_iff (flags : Nat) :
    buildinfoFlagsOk flags = true ↔ (flags &&& 2) ≠ 0 := by
  unfold buildinfoFlagsOk
  by_cases h : (flags &&& 2) = 0
  · simp [h]
  · have hf : ((flags &&& 2) == 0) = false := by
      simp [h]
    simp [h, hf]

theorem buildinfo_flags_examples :
    buildinfoFlagsOk 2 = true ∧
    buildinfoFlagsOk 3 = true ∧
    buildinfoFlagsOk 1 = false ∧
    buildinfoFlagsOk 0 = false := by decide

-- Go linker framing sentinels (cmd/go/internal/modload infoStart/infoEnd).
def buildinfoStartSentinelM : Str :=
  [48, 119, 175, 12, 146, 116, 8, 2, 65, 225, 193, 7, 230, 214, 24, 230]

def buildinfoEndSentinelM : Str :=
  [249, 50, 67, 49, 134, 24, 32, 114, 0, 130, 66, 16, 65, 22, 216, 242]

def buildinfoStripModuleM (mod : Str) : Str :=
  if mod.length ≥ 33 ∧ charAtD mod (mod.length - 17) = cLF ∧
      mod.take 16 = buildinfoStartSentinelM ∧
      mod.drop (mod.length - 16) = buildinfoEndSentinelM then
    (mod.drop 16).take (mod.length - 32)
  else []

theorem buildinfo_strip_module_short (mod : Str) (h : mod.length < 33) :
    buildinfoStripModuleM mod = [] := by
  unfold buildinfoStripModuleM
  have hnot : ¬ mod.length ≥ 33 := by omega
  simp [hnot]

theorem buildinfo_strip_module_sentinel_example :
    buildinfoStripModuleM
      (buildinfoStartSentinelM ++ (lit "path\ta\n") ++ buildinfoEndSentinelM) =
        lit "path\ta\n" := by decide

theorem buildinfo_strip_module_bad_sentinel_example :
    buildinfoStripModuleM
      (List.replicate 16 1 ++ [cLF] ++ List.replicate 16 3) = [] := by decide

theorem buildinfo_strip_module_bad_end_example :
    buildinfoStripModuleM
      (buildinfoStartSentinelM ++ [cLF] ++ List.replicate 16 3) = [] := by decide

-- ===========================================================================
-- 23. stdlib/ext/system/goplugin.x
-- ===========================================================================

structure GoPluginM where
  handle : Int
  path : Str
  deriving DecidableEq, Repr

def gopluginOpenModel (handle : Int) (path : Str) : Option GoPluginM :=
  if handle = 0 then none else some { handle := handle, path := path }

def gopluginLookupModel (p : GoPluginM) (address : Int) : Option Int :=
  if p.handle = 0 then none
  else if address = 0 then none
  else some address

def gopluginCloseModel (handle : Int) (status : Int) : Bool :=
  if handle = 0 then true else status = 0

theorem goplugin_open_zero_fails (path : Str) :
    gopluginOpenModel 0 path = none := by
  unfold gopluginOpenModel
  simp

theorem goplugin_open_nonzero (handle : Int) (path : Str) (h : handle ≠ 0) :
    gopluginOpenModel handle path = some { handle := handle, path := path } := by
  unfold gopluginOpenModel
  simp [h]

theorem goplugin_lookup_closed_fails (address : Int) :
    gopluginLookupModel { handle := 0, path := lit "p" } address = none := by
  unfold gopluginLookupModel
  simp

theorem goplugin_lookup_zero_address_fails (handle : Int) (h : handle ≠ 0) :
    gopluginLookupModel { handle := handle, path := lit "p" } 0 = none := by
  unfold gopluginLookupModel
  simp [h]

theorem goplugin_lookup_symbol_address (handle address : Int) (path : Str)
    (h : handle ≠ 0) (ha : address ≠ 0) :
    gopluginLookupModel { handle := handle, path := path } address =
      some address := by
  unfold gopluginLookupModel
  simp [h, ha]

theorem goplugin_close_zero_idempotent (status : Int) :
    gopluginCloseModel 0 status = true := rfl

theorem goplugin_close_nonzero_iff (handle status : Int) (h : handle ≠ 0) :
    gopluginCloseModel handle status = true ↔ status = 0 := by
  unfold gopluginCloseModel
  simp [h]

-- ===========================================================================
-- 24. stdlib/ext/system/rcover.x
-- ===========================================================================

inductive RcoverResult where
  | errNoCoverage
  deriving DecidableEq, Repr

def rcoverErrorTextM : Str :=
  lit "runtime/coverage: program not built with -cover (no coverage data available)"

def rcoverClearCountersM : RcoverResult := .errNoCoverage
def rcoverWriteCountersM (_handle : Int) : RcoverResult := .errNoCoverage
def rcoverWriteCountersDirM (_dir : Str) : RcoverResult := .errNoCoverage
def rcoverWriteMetaM (_handle : Int) : RcoverResult := .errNoCoverage
def rcoverWriteMetaDirM (_dir : Str) : RcoverResult := .errNoCoverage

theorem rcover_all_operations_same_error :
    rcoverClearCountersM = .errNoCoverage ∧
    rcoverWriteCountersM 5 = .errNoCoverage ∧
    rcoverWriteCountersDirM (lit "/tmp") = .errNoCoverage ∧
    rcoverWriteMetaM 7 = .errNoCoverage ∧
    rcoverWriteMetaDirM (lit "/tmp") = .errNoCoverage := by decide

theorem rcover_error_text_exact :
    rcoverErrorTextM =
      lit "runtime/coverage: program not built with -cover (no coverage data available)" := rfl

theorem rcover_operations_ignore_arguments (h1 h2 : Int) (d1 d2 : Str) :
    rcoverWriteCountersM h1 = rcoverWriteCountersM h2 ∧
    rcoverWriteMetaM h1 = rcoverWriteMetaM h2 ∧
    rcoverWriteCountersDirM d1 = rcoverWriteCountersDirM d2 ∧
    rcoverWriteMetaDirM d1 = rcoverWriteMetaDirM d2 :=
  ⟨rfl, rfl, rfl, rfl⟩

-- ===========================================================================
-- 25. stdlib/ext/system/synctest.x
-- ===========================================================================

def synctestTestOutcomeM (failedAfterCleanups : Bool) : Bool :=
  !failedAfterCleanups

theorem synctest_test_result_iff (failed : Bool) :
    synctestTestOutcomeM failed = true ↔ failed = false := by
  unfold synctestTestOutcomeM
  cases failed <;> decide

theorem synctest_test_success_and_failure :
    synctestTestOutcomeM false = true ∧
    synctestTestOutcomeM true = false := by decide

-- ===========================================================================
-- 26. stdlib/ext/system/goruntime.x
-- ===========================================================================

def grHexListAux (acc : Int) : Str → Int
  | [] => acc
  | c :: cs =>
      if hexDigitVal c < 0 then -1
      else grHexListAux (acc * 16 + hexDigitVal c) cs

def grParseHexRange (text : Str) (start finish : Int) : Int :=
  if start < 0 ∨ finish > Int.ofNat text.length ∨ start ≥ finish then -1
  else
    let sub := (text.drop start.toNat).take (finish.toNat - start.toNat)
    grHexListAux 0 sub

def grDecListAux (acc : Int) : Str → Int
  | [] => acc
  | c :: cs =>
      if c < 48 ∨ c > 57 then -1
      else grDecListAux (acc * 10 + Int.ofNat (c - 48)) cs

def grParseDecRange (text : Str) (start finish : Int) : Int :=
  if start < 0 ∨ finish > Int.ofNat text.length ∨ start ≥ finish then -1
  else
    let sub := (text.drop start.toNat).take (finish.toNat - start.toNat)
    grDecListAux 0 sub

theorem hex_digit_val_of_digit (c : Nat) (h1 : 48 ≤ c) (h2 : c ≤ 57) :
    hexDigitVal c = (c - 48 : Nat) := by
  unfold hexDigitVal
  have hb : (48 ≤ c && c ≤ 57) = true := by simp [h1, h2]
  simp [hb]
  omega

theorem goruntime_parse_hex_examples :
    grParseHexRange (lit "0f") 0 2 = 15 ∧
    grParseHexRange (lit "0x1A") 2 4 = 26 ∧
    grParseHexRange (lit "0g") 0 2 = -1 ∧
    grParseHexRange (lit "ff") (-1) 2 = -1 ∧
    grParseHexRange (lit "ff") 0 3 = -1 ∧
    grParseHexRange (lit "ff") 2 2 = -1 := by decide

theorem goruntime_parse_hex_range_bounds (text : Str) (start finish : Int)
    (h : start < 0 ∨ finish > Int.ofNat text.length ∨ start ≥ finish) :
    grParseHexRange text start finish = -1 := by
  unfold grParseHexRange
  rw [if_pos h]

theorem goruntime_parse_decimal_examples :
    grParseDecRange (lit "123") 0 3 = 123 ∧
    grParseDecRange (lit "x120") 1 4 = 120 ∧
    grParseDecRange (lit "12a") 0 3 = -1 ∧
    grParseDecRange (lit "12") 0 1 = 1 ∧
    grParseDecRange (lit "") 0 0 = -1 := by decide

theorem goruntime_parse_dec_range_bounds (text : Str) (start finish : Int)
    (h : start < 0 ∨ finish > Int.ofNat text.length ∨ start ≥ finish) :
    grParseDecRange text start finish = -1 := by
  unfold grParseDecRange
  rw [if_pos h]

def grIsHexM (c : Nat) : Bool := decide (hexDigitVal c ≠ -1)

def grIsRawAddressM : Str → Bool
  | 48 :: 120 :: c :: cs =>
      grIsHexM c && allOf grIsHexM cs
  | 48 :: 88 :: c :: cs =>
      grIsHexM c && allOf grIsHexM cs
  | _ => false

theorem goruntime_raw_address_examples :
    grIsRawAddressM (lit "0x1f") = true ∧
    grIsRawAddressM (lit "0XAF") = true ∧
    grIsRawAddressM (lit "0x") = false ∧
    grIsRawAddressM (lit "0xg") = false ∧
    grIsRawAddressM (lit "1x12") = false ∧
    grIsRawAddressM (lit "0") = false := by decide

theorem goruntime_raw_address_pattern (a b : Nat) (rest : List Nat) :
    grIsRawAddressM (48 :: 120 :: a :: rest) =
      (grIsHexM a && allOf grIsHexM rest) := rfl

def grNormCharM (c : Nat) : Nat := if c = 92 then 47 else c

def grNormalizeFileM (s : Str) : Str :=
  s.map grNormCharM

theorem goruntime_normalize_file_length (s : Str) :
    (grNormalizeFileM s).length = s.length := by
  unfold grNormalizeFileM
  simp

theorem goruntime_normalize_file_examples :
    grNormalizeFileM (lit "C:\\src\\a.x") = lit "C:/src/a.x" ∧
    grNormalizeFileM (lit "plain/path") = lit "plain/path" ∧
    grNormalizeFileM [] = [] := by decide

theorem grNormCharM_idem (c : Nat) :
    grNormCharM (grNormCharM c) = grNormCharM c := by
  unfold grNormCharM
  by_cases h : c = 92
  · simp [h]
  · simp [h]

theorem goruntime_normalize_file_idempotent (s : Str) :
    grNormalizeFileM (grNormalizeFileM s) = grNormalizeFileM s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      unfold grNormalizeFileM at ih ⊢
      simp only [List.map_cons]
      rw [grNormCharM_idem c, ih]

def grParsePcTextM (text : Str) : Int :=
  let t := trimStr text
  match t with
  | 48 :: 120 :: _ => grParseHexRange t 2 (Int.ofNat t.length)
  | 48 :: 88 :: _ => grParseHexRange t 2 (Int.ofNat t.length)
  | _ => grParseHexRange t 0 (Int.ofNat t.length)

theorem goruntime_parse_pc_text_examples :
    grParsePcTextM (lit " 0x10 ") = 16 ∧
    grParsePcTextM (lit "ff") = 255 ∧
    grParsePcTextM (lit "0X2a") = 42 ∧
    grParsePcTextM (lit "0x") = -1 ∧
    grParsePcTextM (lit "") = -1 := by decide

def grFindPlus0xAux : Str → Nat → Option Nat
  | [], _ => none
  | 43 :: 48 :: 120 :: _, i => some i
  | _ :: xs, i => grFindPlus0xAux xs (i + 1)

def grStripBangM (head : Str) : Str :=
  match findChar 33 head with
  | none => head
  | some i => head.drop (i + 1)

def grSplitPlusM (head : Str) : Str × Int :=
  match grFindPlus0xAux head 0 with
  | none => (trimStr head, 0)
  | some i =>
      let sym := trimStr (head.take i)
      let off := grParseHexRange head (Int.ofNat i + 3) (Int.ofNat head.length)
      (sym, if off ≥ 0 then off else 0)

structure GrSymInfoM where
  name : Str
  entry : Int
  file : Str
  line : Int
  offset : Int
  resolved : Bool
  deriving DecidableEq, Repr

def grEmptySymInfoM : GrSymInfoM :=
  { name := [], entry := 0, file := [], line := 0, offset := 0, resolved := false }

def grSuffixHeadM (trimmed : Str) : Str × Str × Int :=
  match lastIndexChar 40 trimmed with
  | none => (trimmed, [], 0)
  | some openIdx =>
      if openIdx + 1 < trimmed.length ∧ lastCharOpt trimmed = some 41 then
        let inner := (trimmed.drop (openIdx + 1)).take (trimmed.length - openIdx - 2)
        match lastIndexChar 58 inner with
        | none => (trimmed, [], 0)
        | some colonIdx =>
            let lineVal := grParseDecRange inner
              (Int.ofNat colonIdx + 1) (Int.ofNat inner.length)
            if lineVal ≥ 0 then
              (trimStr (trimmed.take openIdx),
                grNormalizeFileM (inner.take colonIdx), lineVal)
            else (trimmed, [], 0)
      else (trimmed, [], 0)

def grParseSymbolizedM (pc : Int) (symbolized : Str) : GrSymInfoM :=
  let trimmed := trimStr symbolized
  if trimmed.length = 0 then grEmptySymInfoM
  else if grIsRawAddressM trimmed then grEmptySymInfoM
  else
    let suff := grSuffixHeadM trimmed
    let head := grStripBangM suff.1
    let sp := grSplitPlusM head
    let sym := sp.1
    let off := sp.2
    if sym.length = 0 then grEmptySymInfoM
    else
      let entry := if pc ≥ off then pc - off else 0
      { name := sym, entry := entry, file := suff.2.1, line := suff.2.2,
        offset := off, resolved := true }

theorem goruntime_parse_symbolized_empty :
    grParseSymbolizedM 100 [] = grEmptySymInfoM := by decide

theorem goruntime_parse_symbolized_raw_rejected :
    grParseSymbolizedM 100 (lit "0x10") = grEmptySymInfoM ∧
    grParseSymbolizedM 100 (lit "   ") = grEmptySymInfoM ∧
    grParseSymbolizedM 100 (lit "(a:1)") = grEmptySymInfoM := by decide

theorem goruntime_parse_symbolized_suffix_example :
    grParseSymbolizedM 1000 (lit "main.foo (C:\\src\\a.x:12)") =
      { name := lit "main.foo", entry := 1000, file := lit "C:/src/a.x",
        line := 12, offset := 0, resolved := true } := by decide

theorem goruntime_parse_symbolized_posix_offset :
    grParseSymbolizedM 32 (lit "lib!sym+0x10") =
      { name := lit "sym", entry := 16, file := [], line := 0,
        offset := 16, resolved := true } ∧
    grParseSymbolizedM 8 (lit "lib!sym+0x10") =
      { name := lit "sym", entry := 0, file := [], line := 0,
        offset := 16, resolved := true } := by decide

def grIndexOfM : List Str → Str → Nat → Option Nat
  | [], _, _ => none
  | x :: xs, text, i =>
      if x == text then some i else grIndexOfM xs text (i + 1)

def grInternM (table : List Str) (text : Str) : List Str × Nat :=
  match grIndexOfM table text 0 with
  | some i => (table, i)
  | none => (table ++ [text], table.length)

theorem goruntime_intern_existing (table : List Str) (text : Str) (i : Nat)
    (h : grIndexOfM table text 0 = some i) :
    (grInternM table text).1 = table ∧ (grInternM table text).2 = i := by
  unfold grInternM
  simp [h]

theorem goruntime_intern_new (table : List Str) (text : Str)
    (h : grIndexOfM table text 0 = none) :
    (grInternM table text).1 = table ++ [text] ∧
    (grInternM table text).2 = table.length := by
  unfold grInternM
  simp [h]

theorem goruntime_intern_examples :
    grInternM [lit "", lit "cpu", lit "cpu"] (lit "cpu") =
      ([lit "", lit "cpu", lit "cpu"], 1) ∧
    grInternM [lit "", lit "cpu"] (lit "nanoseconds") =
      ([lit "", lit "cpu", lit "nanoseconds"], 2) := by decide

structure GrFuncM where
  id : Nat
  nameIndex : Nat
  fileIndex : Nat
  deriving DecidableEq, Repr

def grFindFunctionM : List GrFuncM → Nat → Nat → Nat
  | [], _, _ => 0
  | f :: fs, n, fi =>
      if f.nameIndex = n ∧ f.fileIndex = fi then f.id
      else grFindFunctionM fs n fi

theorem goruntime_find_function_missing (fs : List GrFuncM) (n fi : Nat)
    (h : fs.all (fun f => !(decide (f.nameIndex = n ∧ f.fileIndex = fi))) = true) :
    grFindFunctionM fs n fi = 0 := by
  induction fs with
  | nil => rfl
  | cons f rest ih =>
      simp only [List.all_cons, Bool.and_eq_true] at h
      have hnot : ¬ (f.nameIndex = n ∧ f.fileIndex = fi) := by
        intro hc
        have := h.1
        simp [hc] at this
      unfold grFindFunctionM
      simp [hnot]
      apply ih
      exact h.2

theorem goruntime_find_function_examples :
    grFindFunctionM
      [{ id := 1, nameIndex := 0, fileIndex := 1 },
       { id := 2, nameIndex := 2, fileIndex := 3 },
       { id := 4, nameIndex := 2, fileIndex := 3 }] 2 3 = 2 ∧
    grFindFunctionM [{ id := 1, nameIndex := 0, fileIndex := 1 }] 9 9 = 0 := by
  decide

structure GrLocM where
  id : Nat
  address : Int
  deriving DecidableEq, Repr

def grFindLocationM : List GrLocM → Int → Nat
  | [], _ => 0
  | l :: ls, a => if l.address = a then l.id else grFindLocationM ls a

theorem goruntime_find_location_examples :
    grFindLocationM
      [{ id := 1, address := 10 }, { id := 2, address := 20 },
       { id := 3, address := 10 }] 10 = 1 ∧
    grFindLocationM [{ id := 1, address := 10 }] 11 = 0 := by decide

def grPbVarintAux : Nat → Nat → Str
  | 0, _ => []
  | fuel + 1, v =>
      if v < 128 then [v]
      else (v % 128 + 128) :: grPbVarintAux fuel (v / 128)

def grPbVarintM (v : Nat) : Str :=
  grPbVarintAux 16 v

def grPbUIntM (field value : Nat) : Str :=
  grPbVarintM (field * 8) ++ grPbVarintM value

def grPbValueTypeM (typeIndex unitIndex : Nat) : Str :=
  grPbUIntM 1 typeIndex ++ grPbUIntM 2 unitIndex

theorem goruntime_pb_varint_small (v : Nat) (h : v < 128) :
    grPbVarintM v = [v] := by
  unfold grPbVarintM
  simp [grPbVarintAux, h]

theorem goruntime_pb_varint_examples :
    grPbVarintM 0 = [0] ∧
    grPbVarintM 127 = [127] ∧
    grPbVarintM 128 = [128, 1] ∧
    grPbVarintM 300 = [172, 2] := by decide

theorem goruntime_pb_varint_ge128 (v : Nat) (h : ¬ v < 128) :
    grPbVarintM v = (v % 128 + 128) :: grPbVarintAux 15 (v / 128) := by
  unfold grPbVarintM
  simp [grPbVarintAux, h]

theorem goruntime_pb_value_type_small (t u : Nat) (ht : t < 128) (hu : u < 128) :
    grPbValueTypeM t u = [8, t, 16, u] := by
  unfold grPbValueTypeM grPbUIntM grPbVarintM
  simp [grPbVarintAux, ht, hu]

theorem goruntime_pb_value_type_example :
    grPbValueTypeM 1 2 = [8, 1, 16, 2] := by decide

def grAddLastM : List Nat → Nat → List Nat
  | [], _ => []
  | [x], r => [x + r]
  | x :: xs, r => x :: grAddLastM xs r

theorem goruntime_add_last_length (l : List Nat) (r : Nat) :
    (grAddLastM l r).length = l.length := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
      cases xs with
      | nil => rfl
      | cons y ys =>
          unfold grAddLastM
          simp [ih]

theorem goruntime_add_last_examples :
    grAddLastM [] 5 = [] ∧
    grAddLastM [7] 5 = [12] ∧
    grAddLastM [1, 2, 3] 5 = [1, 2, 8] := by decide

-- ===========================================================================
-- 27. stdlib/ext/system/runtime_ext.x
-- ===========================================================================

def reVersionM : Str := lit "x0.1.0"
def reCompilerM : Str := lit "x"
def reNumCgoCallM : Nat := 0

theorem runtime_ext_identity_constants :
    reVersionM = lit "x0.1.0" ∧ reCompilerM = lit "x" ∧
    reNumCgoCallM = 0 := by decide

def reGorootM : Option Str → Str
  | some root => root
  | none => []

theorem runtime_ext_goroot_none : reGorootM none = [] := rfl

theorem runtime_ext_goroot_some (root : Str) : reGorootM (some root) = root := rfl

def reDefaultProfileRateM : Nat := 524288

def reRateSetM (state rate : Nat) : Nat × Nat := (rate, state)

theorem runtime_ext_rate_set_returns_previous (state rate : Nat) :
    (reRateSetM state rate).1 = rate ∧ (reRateSetM state rate).2 = state := by
  simp [reRateSetM]

theorem runtime_ext_default_rate_value : reDefaultProfileRateM = 524288 := rfl

-- Default state is 0 ("automatic"); an explicit positive value (including 1)
-- is distinguished from the unset default, and every GOMAXPROCS query returns
-- the previous effective value (configured if positive, else available).
def reGomaxprocsM (state : Int) (n avail : Int) : Int × Int :=
  let previous := if state ≤ 0 then avail else state
  let state' := if n > 0 then n else state
  (state', previous)

theorem runtime_ext_gomaxprocs_set_positive (state n avail : Int)
    (h : n > 0) (hs : state > 0) :
    reGomaxprocsM state n avail = (n, state) := by
  unfold reGomaxprocsM
  have hnot : ¬ state ≤ 0 := by omega
  simp [h, hnot]

theorem runtime_ext_gomaxprocs_set_from_auto (n avail : Int) (h : n > 0) :
    reGomaxprocsM 0 n avail = (n, avail) := by
  unfold reGomaxprocsM
  simp [h]

theorem runtime_ext_gomaxprocs_query_previous_gt_one (state n avail : Int)
    (hn : n ≤ 0) (hp : state > 1) :
    reGomaxprocsM state n avail = (state, state) := by
  unfold reGomaxprocsM
  have h1 : ¬ n > 0 := by omega
  have h2 : ¬ state ≤ 0 := by omega
  simp [h1, h2]

theorem runtime_ext_gomaxprocs_query_explicit_one (n avail : Int) (hn : n ≤ 0) :
    reGomaxprocsM 1 n avail = (1, 1) := by
  unfold reGomaxprocsM
  have h1 : ¬ n > 0 := by omega
  have h2 : ¬ (1 : Int) ≤ 0 := by omega
  simp [h1, h2]

theorem runtime_ext_gomaxprocs_query_auto (state n avail : Int)
    (hn : n ≤ 0) (hp : state ≤ 0) :
    reGomaxprocsM state n avail = (state, avail) := by
  unfold reGomaxprocsM
  have h1 : ¬ n > 0 := by omega
  simp [h1, hp]

def reEffectiveGomaxprocsM (state avail : Int) : Int :=
  if state > 0 then state else avail

theorem runtime_ext_effective_gomaxprocs_examples :
    reEffectiveGomaxprocsM 3 8 = 3 ∧
    reEffectiveGomaxprocsM 1 8 = 1 ∧
    reEffectiveGomaxprocsM 0 8 = 8 ∧
    reEffectiveGomaxprocsM (-1) 8 = 8 := by decide

def reSetDefaultGomaxprocsM (state avail : Int) : Int × Int :=
  (avail, if state ≤ 0 then avail else state)

theorem runtime_ext_set_default_gomaxprocs (state avail : Int) :
    (reSetDefaultGomaxprocsM state avail).1 = avail ∧
    (reSetDefaultGomaxprocsM state avail).2 =
      (if state ≤ 0 then avail else state) := by
  simp [reSetDefaultGomaxprocsM]

theorem runtime_ext_set_default_gomaxprocs_explicit_one (avail : Int) :
    reSetDefaultGomaxprocsM 1 avail = (avail, 1) := by
  simp [reSetDefaultGomaxprocsM]

structure CleanupM where
  id : Nat
  argTag : Nat
  stopped : Bool
  ran : Bool
  deriving DecidableEq, Repr

structure CleanupStateM where
  nextId : Nat
  pending : List CleanupM
  deriving DecidableEq, Repr

def reMaxCleanupsM : Nat := 1024

def reDefaultCleanupStateM : CleanupStateM :=
  { nextId := 1, pending := [] }

-- The cleanup registry never resets/drops existing pending entries; it keeps
-- appending beyond the advisory 1024 constant.
def reAddCleanupM (st : CleanupStateM) (argTag : Nat) :
    CleanupStateM × CleanupM :=
  let item : CleanupM :=
    { id := st.nextId, argTag := argTag, stopped := false, ran := false }
  ({ nextId := st.nextId + 1, pending := st.pending ++ [item] }, item)

theorem runtime_ext_add_cleanup_below_cap (st : CleanupStateM) (arg : Nat)
    (h : st.pending.length < 1024) :
    (reAddCleanupM st arg).1.nextId = st.nextId + 1 ∧
    (reAddCleanupM st arg).1.pending =
      st.pending ++ [(reAddCleanupM st arg).2] ∧
    (reAddCleanupM st arg).2 =
      { id := st.nextId, argTag := arg, stopped := false, ran := false } := by
  simp [reAddCleanupM]

theorem runtime_ext_add_cleanup_at_cap_preserves (st : CleanupStateM) (arg : Nat)
    (h : st.pending.length ≥ 1024) :
    (reAddCleanupM st arg).1.pending =
      st.pending ++ [(reAddCleanupM st arg).2] ∧
    (reAddCleanupM st arg).1.nextId = st.nextId + 1 := by
  simp [reAddCleanupM]

theorem runtime_ext_add_cleanup_preserves_existing (st : CleanupStateM)
    (arg x : Nat) (hx : x < st.pending.length) :
    (reAddCleanupM st arg).1.pending.length = st.pending.length + 1 ∧
    (reAddCleanupM st arg).1.pending[x]? = st.pending[x]? := by
  simp [reAddCleanupM, List.getElem?_append_left hx]

def reCleanupStopM (it : CleanupM) : CleanupM × Bool :=
  let was := !it.stopped && !it.ran
  ({ it with stopped := true }, was)

theorem runtime_ext_cleanup_stop_pending (it : CleanupM)
    (h : it.stopped = false ∧ it.ran = false) :
    (reCleanupStopM it).2 = true ∧ (reCleanupStopM it).1.stopped = true := by
  unfold reCleanupStopM
  simp [h.1, h.2]

theorem runtime_ext_cleanup_stop_already_stopped (it : CleanupM)
    (h : it.stopped = true) :
    (reCleanupStopM it).2 = false ∧ (reCleanupStopM it).1.stopped = true := by
  unfold reCleanupStopM
  simp [h]

theorem runtime_ext_cleanup_stop_already_ran (it : CleanupM)
    (h : it.ran = true) :
    (reCleanupStopM it).2 = false ∧ (reCleanupStopM it).1.stopped = true := by
  unfold reCleanupStopM
  simp [h]

def reRunnableM (it : CleanupM) : Bool :=
  !it.stopped && !it.ran

def reCountRunnableM : List CleanupM → Nat
  | [] => 0
  | it :: rest => (if reRunnableM it then 1 else 0) + reCountRunnableM rest

def reRunCleanupsM (st : CleanupStateM) : CleanupStateM × Nat :=
  ({ nextId := st.nextId, pending := [] }, reCountRunnableM st.pending)

theorem runtime_ext_run_cleanups_clears_pending (st : CleanupStateM) :
    (reRunCleanupsM st).1.pending = [] ∧
    (reRunCleanupsM st).1.nextId = st.nextId := by
  simp [reRunCleanupsM]

theorem runtime_ext_count_runnable_example :
    reCountRunnableM
      [{ id := 1, argTag := 0, stopped := false, ran := false },
       { id := 2, argTag := 0, stopped := true, ran := false },
       { id := 3, argTag := 0, stopped := false, ran := true },
       { id := 4, argTag := 0, stopped := false, ran := false }] = 2 := by
  decide

theorem runtime_ext_count_runnable_le_length (l : List CleanupM) :
    reCountRunnableM l ≤ l.length := by
  induction l with
  | nil => simp [reCountRunnableM]
  | cons it rest ih =>
      unfold reCountRunnableM
      cases reRunnableM it <;> simp <;> omega

theorem runtime_ext_run_cleanups_twice_zero (st : CleanupStateM) :
    (reRunCleanupsM (reRunCleanupsM st).1).2 = 0 := by
  simp [reRunCleanupsM, reCountRunnableM]

structure ReThreadLockM where
  tid : Int
  depth : Nat
  deriving DecidableEq, Repr

def reThreadLockDefaultM : ReThreadLockM := { tid := -1, depth := 0 }

def reLockM (st : ReThreadLockM) (tid : Int) : ReThreadLockM :=
  if st.tid = tid then { tid := tid, depth := st.depth + 1 }
  else { tid := tid, depth := 1 }

def reUnlockM (st : ReThreadLockM) (tid : Int) : ReThreadLockM :=
  if st.tid = tid ∧ st.depth > 0 then
    if st.depth = 1 then { tid := -1, depth := 0 }
    else { tid := tid, depth := st.depth - 1 }
  else st

def reThreadLockedM (st : ReThreadLockM) (tid : Int) : Bool :=
  (st.tid == tid) && decide (0 < st.depth)

theorem runtime_ext_lock_new_tid (st : ReThreadLockM) (tid : Int) (h : st.tid ≠ tid) :
    (reLockM st tid).tid = tid ∧ (reLockM st tid).depth = 1 := by
  unfold reLockM
  simp [h]

theorem runtime_ext_relock_same_tid (st : ReThreadLockM) (tid : Int) (h : st.tid = tid) :
    (reLockM st tid).tid = tid ∧ (reLockM st tid).depth = st.depth + 1 := by
  unfold reLockM
  simp [h]

theorem runtime_ext_unlock_wrong_tid_unchanged (st : ReThreadLockM) (tid : Int)
    (h : st.tid ≠ tid) :
    reUnlockM st tid = st := by
  unfold reUnlockM
  have hnot : ¬ (st.tid = tid ∧ st.depth > 0) := by intro hc; exact h hc.1
  simp [hnot]

theorem runtime_ext_unlock_depth_one_resets (st : ReThreadLockM) (tid : Int)
    (h : st.tid = tid) (hd : st.depth = 1) :
    reUnlockM st tid = { tid := -1, depth := 0 } := by
  unfold reUnlockM
  simp [h, hd]

theorem runtime_ext_unlock_depth_gt_one_decrements (st : ReThreadLockM) (tid : Int)
    (h : st.tid = tid) (hd : st.depth > 1) :
    reUnlockM st tid = { tid := tid, depth := st.depth - 1 } := by
  unfold reUnlockM
  have hpos : st.depth > 0 := by omega
  have hne : st.depth ≠ 1 := by omega
  simp [h, hpos, hne]

theorem runtime_ext_lock_unlock_same_tid (st : ReThreadLockM) (tid : Int)
    (h : st.tid = tid ∧ st.depth > 0) :
    reUnlockM (reLockM st tid) tid = st := by
  rcases st with ⟨stTid, stDepth⟩
  simp only at h ⊢
  rcases h with ⟨h1, h2⟩
  have hlock : reLockM { tid := stTid, depth := stDepth } tid =
      { tid := tid, depth := stDepth + 1 } := by
    unfold reLockM
    rw [if_pos h1]
  rw [hlock]
  unfold reUnlockM
  rw [if_pos (show tid = tid ∧ stDepth + 1 > 0 from ⟨rfl, by omega⟩)]
  rw [if_neg (show ¬ stDepth + 1 = 1 by omega)]
  have hsub : stDepth + 1 - 1 = stDepth := by omega
  rw [hsub, h1]

theorem runtime_ext_thread_locked_iff (st : ReThreadLockM) (tid : Int) :
    reThreadLockedM st tid = true ↔ st.tid = tid ∧ st.depth > 0 := by
  unfold reThreadLockedM
  by_cases h1 : st.tid = tid <;> by_cases h2 : 0 < st.depth <;> simp [h1, h2]

theorem runtime_ext_default_thread_lock_unlocked :
    reThreadLockedM reThreadLockDefaultM 0 = false ∧
    reThreadLockedM reThreadLockDefaultM (-1) = false := by decide

structure ReProfileSettingsM where
  mutexFraction : Int
  blockRate : Int
  cpuRate : Int
  traceActive : Bool
  traceEvents : List Str
  memProfileRate : Nat
  deriving DecidableEq, Repr

def reDefaultSettingsM : ReProfileSettingsM :=
  { mutexFraction := 0, blockRate := 0, cpuRate := 100, traceActive := false,
    traceEvents := [], memProfileRate := 524288 }

def reStartTraceM (st : ReProfileSettingsM) : ReProfileSettingsM :=
  { mutexFraction := st.mutexFraction, blockRate := st.blockRate,
    cpuRate := st.cpuRate, traceActive := true, traceEvents := [],
    memProfileRate := st.memProfileRate }

def reStopTraceM (st : ReProfileSettingsM) : ReProfileSettingsM :=
  { mutexFraction := st.mutexFraction, blockRate := st.blockRate,
    cpuRate := st.cpuRate, traceActive := false, traceEvents := st.traceEvents,
    memProfileRate := st.memProfileRate }

def reReadTraceM (st : ReProfileSettingsM) : List Str × Nat :=
  (st.traceEvents, st.traceEvents.length)

def reSetFractionM (st : ReProfileSettingsM) (v : Int) :
    ReProfileSettingsM × Int :=
  ({ mutexFraction := v, blockRate := st.blockRate, cpuRate := st.cpuRate,
     traceActive := st.traceActive, traceEvents := st.traceEvents,
     memProfileRate := st.memProfileRate }, st.mutexFraction)

def reSetBlockM (st : ReProfileSettingsM) (v : Int) :
    ReProfileSettingsM × Int :=
  ({ mutexFraction := st.mutexFraction, blockRate := v, cpuRate := st.cpuRate,
     traceActive := st.traceActive, traceEvents := st.traceEvents,
     memProfileRate := st.memProfileRate }, st.blockRate)

def reSetCpuM (st : ReProfileSettingsM) (v : Int) : ReProfileSettingsM :=
  { mutexFraction := st.mutexFraction, blockRate := st.blockRate, cpuRate := v,
    traceActive := st.traceActive, traceEvents := st.traceEvents,
    memProfileRate := st.memProfileRate }

theorem runtime_ext_default_settings_fields :
    reDefaultSettingsM.mutexFraction = 0 ∧
    reDefaultSettingsM.blockRate = 0 ∧
    reDefaultSettingsM.cpuRate = 100 ∧
    reDefaultSettingsM.traceActive = false ∧
    reDefaultSettingsM.traceEvents = [] ∧
    reDefaultSettingsM.memProfileRate = 524288 := by decide

theorem runtime_ext_trace_start_stop (st : ReProfileSettingsM) :
    (reStartTraceM st).traceActive = true ∧
    (reStartTraceM st).traceEvents = [] ∧
    (reStartTraceM st).cpuRate = st.cpuRate ∧
    (reStopTraceM (reStartTraceM st)).traceActive = false ∧
    (reReadTraceM (reStartTraceM st)).2 = 0 := by
  simp [reStartTraceM, reStopTraceM, reReadTraceM]

theorem runtime_ext_trace_read_example :
    let st : ReProfileSettingsM :=
      { mutexFraction := 0, blockRate := 0, cpuRate := 100, traceActive := false,
        traceEvents := [lit "a", lit "bb"], memProfileRate := 524288 }
    reReadTraceM st = ([lit "a", lit "bb"], 2) := by decide

theorem runtime_ext_profile_setters_return_previous (st : ReProfileSettingsM)
    (f b : Int) :
    (reSetFractionM st f).2 = st.mutexFraction ∧
    (reSetFractionM st f).1.mutexFraction = f ∧
    (reSetBlockM st b).2 = st.blockRate ∧
    (reSetBlockM st b).1.blockRate = b := by
  simp [reSetFractionM, reSetBlockM]

theorem runtime_ext_set_cpu_updates (st : ReProfileSettingsM) (v : Int) :
    (reSetCpuM st v).cpuRate = v ∧
    (reSetCpuM st v).traceEvents = st.traceEvents := by
  simp [reSetCpuM]

structure ReMemRecM where
  allocBytes : Int
  allocObjects : Int
  freeBytes : Int
  freeObjects : Int
  deriving DecidableEq, Repr

def reInUseBytesM (r : ReMemRecM) : Int := r.allocBytes - r.freeBytes
def reInUseObjectsM (r : ReMemRecM) : Int := r.allocObjects - r.freeObjects

theorem runtime_ext_mem_record_in_use_example :
    let r : ReMemRecM :=
      { allocBytes := 100, allocObjects := 5, freeBytes := 40, freeObjects := 2 }
    reInUseBytesM r = 60 ∧ reInUseObjectsM r = 3 := by decide

theorem runtime_ext_mem_record_in_use_nonneg (r : ReMemRecM)
    (h1 : r.freeBytes ≤ r.allocBytes) (h2 : r.freeObjects ≤ r.allocObjects) :
    0 ≤ reInUseBytesM r ∧ 0 ≤ reInUseObjectsM r := by
  unfold reInUseBytesM reInUseObjectsM
  omega

def reErrorErrorM (s : Str) : Str := s
def reErrorRuntimeErrorM (s : Str) : Str := s
def reTypeAssertionErrorStringM (s : Str) : Str := s
def reTypeAssertionRuntimeErrorM (s : Str) : Str := s

def rePanicNilM : Str := lit "panic called with nil argument"
def rePanicNilRuntimeM : Str := lit "panic called with nil argument"

def reTypeAssertionMessageM (value target : Str) : Str :=
  lit "interface conversion: dynamic value " ++ value ++ lit " is not " ++ target

theorem runtime_ext_error_helpers_identity (s : Str) :
    reErrorErrorM s = s ∧ reErrorRuntimeErrorM s = s ∧
    reTypeAssertionErrorStringM s = s ∧ reTypeAssertionRuntimeErrorM s = s := by
  simp [reErrorErrorM, reErrorRuntimeErrorM, reTypeAssertionErrorStringM,
    reTypeAssertionRuntimeErrorM]

theorem runtime_ext_panic_nil_exact :
    rePanicNilM = lit "panic called with nil argument" ∧
    rePanicNilRuntimeM = lit "panic called with nil argument" := by decide

theorem runtime_ext_type_assertion_message_example :
    reTypeAssertionMessageM (lit "int") (lit "string") =
      lit "interface conversion: dynamic value int is not string" := by decide

-- ===========================================================================
-- 28. stdlib/ext/system/gosyswin.x
-- ===========================================================================

def gsReadConsoleValidM (maxChars : Int) : Bool :=
  0 < maxChars && maxChars ≤ 1048576

theorem gosyswin_read_console_valid_iff (maxChars : Int) :
    gsReadConsoleValidM maxChars = true ↔
      0 < maxChars ∧ maxChars ≤ 1048576 := by
  unfold gsReadConsoleValidM
  by_cases h1 : 0 < maxChars <;> by_cases h2 : maxChars ≤ 1048576 <;>
    simp [h1, h2]

theorem gosyswin_read_console_examples :
    gsReadConsoleValidM 0 = false ∧
    gsReadConsoleValidM (-1) = false ∧
    gsReadConsoleValidM 1 = true ∧
    gsReadConsoleValidM 1048576 = true ∧
    gsReadConsoleValidM 1048577 = false := by decide

def gsGetFileTypeM (kind errno : Nat) : Except Nat Nat :=
  if kind ≠ 0 then .ok kind
  else if errno = 0 then .ok 0
  else .error errno

theorem gosyswin_get_file_type_nonzero (kind errno : Nat) (h : kind ≠ 0) :
    gsGetFileTypeM kind errno = .ok kind := by
  unfold gsGetFileTypeM
  simp [h]

theorem gosyswin_get_file_type_zero_no_errno :
    gsGetFileTypeM 0 0 = .ok 0 := by
  unfold gsGetFileTypeM
  simp

theorem gosyswin_get_file_type_error (errno : Nat) (h : errno ≠ 0) :
    gsGetFileTypeM 0 errno = .error errno := by
  unfold gsGetFileTypeM
  simp [h]

def gsStartupCbM (cb : Nat) : Nat :=
  if cb = 0 then 104 else cb

theorem gosyswin_startup_cb_zero : gsStartupCbM 0 = 104 := rfl

theorem gosyswin_startup_cb_nonzero (cb : Nat) (h : cb ≠ 0) :
    gsStartupCbM cb = cb := by
  unfold gsStartupCbM
  simp [h]

theorem gosyswin_startup_cb_examples :
    gsStartupCbM 0 = 104 ∧ gsStartupCbM 80 = 80 := by decide

def gsEnvBlockUnitsM : List Nat → Nat
  | [] => 0
  | n :: ns => 1 + (n + 1) + sumNat (ns.map (fun m => m + 1))

def gsEnvBlockTotalM (lens : List Nat) : Nat :=
  2 * gsEnvBlockUnitsM lens

theorem gosyswin_env_block_empty :
    gsEnvBlockUnitsM [] = 0 ∧ gsEnvBlockTotalM [] = 0 := by decide

theorem gosyswin_env_block_examples :
    gsEnvBlockUnitsM [3] = 5 ∧ gsEnvBlockTotalM [3] = 10 ∧
    gsEnvBlockUnitsM [1, 2] = 6 ∧ gsEnvBlockTotalM [1, 2] = 12 := by
  decide

theorem gosyswin_env_block_nonempty_units (n : Nat) (ns : List Nat) :
    gsEnvBlockUnitsM (n :: ns) =
      1 + (n + 1) + sumNat (ns.map (fun m => m + 1)) := rfl

theorem gosyswin_env_block_total_units (lens : List Nat) :
    gsEnvBlockTotalM lens = 2 * gsEnvBlockUnitsM lens := rfl

def gsArgvErrCodeM (errno : Nat) : Nat :=
  if errno = 0 then 87 else errno

theorem gosyswin_argv_error_zero : gsArgvErrCodeM 0 = 87 := rfl

theorem gosyswin_argv_error_nonzero (errno : Nat) (h : errno ≠ 0) :
    gsArgvErrCodeM errno = errno := by
  unfold gsArgvErrCodeM
  simp [h]

theorem gosyswin_argv_error_examples :
    gsArgvErrCodeM 0 = 87 ∧ gsArgvErrCodeM 5 = 5 := by decide

inductive GsWinErrorKindM where
  | unsupported
  | invalid_input
  | not_found
  | other
  deriving DecidableEq, Repr

structure GsWinErrorSpecM where
  kind : GsWinErrorKindM
  message : Str
  deriving DecidableEq, Repr

def gsExecSpecM : GsWinErrorSpecM :=
  { kind := .unsupported,
    message := lit "exec is not supported on Windows" }

def gsSetNonblockResultM : Except Nat Unit := .ok ()

theorem gosyswin_exec_spec :
    gsExecSpecM.kind = .unsupported ∧
    gsExecSpecM.message = lit "exec is not supported on Windows" := by
  decide

theorem gosyswin_set_nonblock_always_ok :
    gsSetNonblockResultM = .ok () := rfl

-- ===========================================================================
-- 29. stdlib/ext/system/gosyswin2.x
-- ===========================================================================

def gs2SidFallbackLenM (byte1 : Nat) : Nat :=
  if 8 + byte1 * 4 > 1024 then 1024 else 8 + byte1 * 4

theorem gosyswin2_sid_fallback_len_examples :
    gs2SidFallbackLenM 0 = 8 ∧
    gs2SidFallbackLenM 1 = 12 ∧
    gs2SidFallbackLenM 253 = 1020 ∧
    gs2SidFallbackLenM 254 = 1024 ∧
    gs2SidFallbackLenM 255 = 1024 := by decide

theorem gosyswin2_sid_fallback_len_le_1024 (b : Nat) :
    gs2SidFallbackLenM b ≤ 1024 := by
  unfold gs2SidFallbackLenM
  split <;> omega

theorem gosyswin2_sid_fallback_monotone (a b : Nat) (h : a ≤ b) :
    gs2SidFallbackLenM a ≤ gs2SidFallbackLenM b := by
  unfold gs2SidFallbackLenM
  split <;> split <;> omega

theorem gosyswin2_sid_fallback_len_at_least_eight (b : Nat) :
    8 ≤ gs2SidFallbackLenM b := by
  unfold gs2SidFallbackLenM
  split <;> omega

def gs2SidNativeAllocM (rawLen : Nat) : Nat :=
  if rawLen = 0 then 1 else rawLen

theorem gosyswin2_sid_native_alloc_zero : gs2SidNativeAllocM 0 = 1 := rfl

theorem gosyswin2_sid_native_alloc_positive (n : Nat) (h : n ≠ 0) :
    gs2SidNativeAllocM n = n := by
  unfold gs2SidNativeAllocM
  simp [h]

theorem gosyswin2_sid_native_alloc_at_least_one (n : Nat) :
    1 ≤ gs2SidNativeAllocM n := by
  unfold gs2SidNativeAllocM
  split <;> omega

def gs2SidPickLenM (apiLen byte1 : Nat) : Nat :=
  if apiLen = 0 ∨ apiLen > 1024 then gs2SidFallbackLenM byte1 else apiLen

theorem gosyswin2_sid_pick_len_valid (n byte1 : Nat)
    (h1 : n ≠ 0) (h2 : n ≤ 1024) :
    gs2SidPickLenM n byte1 = n := by
  unfold gs2SidPickLenM
  have hnot : ¬ (n = 0 ∨ n > 1024) := by omega
  simp [hnot]

theorem gosyswin2_sid_pick_len_zero (byte1 : Nat) :
    gs2SidPickLenM 0 byte1 = gs2SidFallbackLenM byte1 := by
  unfold gs2SidPickLenM
  simp

theorem gosyswin2_sid_pick_len_over (n byte1 : Nat) (h : n > 1024) :
    gs2SidPickLenM n byte1 = gs2SidFallbackLenM byte1 := by
  unfold gs2SidPickLenM
  have hcond : n = 0 ∨ n > 1024 := Or.inr h
  simp [hcond]

theorem gosyswin2_sid_pick_len_boundary_1024 (byte1 : Nat) :
    gs2SidPickLenM 1024 byte1 = 1024 := by
  unfold gs2SidPickLenM
  have hnot : ¬ ((1024 : Nat) = 0 ∨ (1024 : Nat) > 1024) := by decide
  simp [hnot]

theorem gosyswin2_sid_pick_len_boundary_1025 (byte1 : Nat) :
    gs2SidPickLenM 1025 byte1 = gs2SidFallbackLenM byte1 := by
  unfold gs2SidPickLenM
  have hcond : (1025 : Nat) = 0 ∨ (1025 : Nat) > 1024 := by decide
  simp [hcond]

theorem gosyswin2_sid_pick_len_le_1024 (apiLen byte1 : Nat) :
    gs2SidPickLenM apiLen byte1 ≤ 1024 := by
  unfold gs2SidPickLenM
  by_cases h : apiLen = 0 ∨ apiLen > 1024
  · simp [h]
    exact gosyswin2_sid_fallback_len_le_1024 byte1
  · simp [h]
    omega

def gs2SidLenFallbackM (apiLen rawLen : Nat) : Nat :=
  if apiLen > 0 then apiLen else rawLen

theorem gosyswin2_sid_len_positive (apiLen rawLen : Nat) (h : apiLen > 0) :
    gs2SidLenFallbackM apiLen rawLen = apiLen := by
  unfold gs2SidLenFallbackM
  simp [h]

theorem gosyswin2_sid_len_zero (rawLen : Nat) :
    gs2SidLenFallbackM 0 rawLen = rawLen := by
  unfold gs2SidLenFallbackM
  simp

theorem gosyswin2_sid_len_examples :
    gs2SidLenFallbackM 4 10 = 4 ∧ gs2SidLenFallbackM 0 10 = 10 := by
  decide

def gs2CopySidRejectM (destLen : Int) : Bool :=
  destLen ≤ 0

theorem gosyswin2_copy_sid_reject_iff (destLen : Int) :
    gs2CopySidRejectM destLen = true ↔ destLen ≤ 0 := by
  unfold gs2CopySidRejectM
  by_cases h : destLen ≤ 0 <;> simp [h]

theorem gosyswin2_copy_sid_reject_examples :
    gs2CopySidRejectM 0 = true ∧
    gs2CopySidRejectM (-5) = true ∧
    gs2CopySidRejectM 1 = false := by decide

def gs2CopyLenM (actual destLen : Nat) : Nat :=
  if actual = 0 ∨ actual > destLen then destLen else actual

theorem gosyswin2_copy_len_le_dest (actual destLen : Nat) :
    gs2CopyLenM actual destLen ≤ destLen := by
  unfold gs2CopyLenM
  split <;> omega

theorem gosyswin2_copy_len_examples :
    gs2CopyLenM 0 10 = 10 ∧
    gs2CopyLenM 8 10 = 8 ∧
    gs2CopyLenM 12 10 = 10 := by decide

def gs2CopySidValueDestLenM (sourceLen rawLen : Nat) : Nat :=
  if sourceLen > 0 then sourceLen else rawLen

theorem gosyswin2_copy_sid_value_dest_len_positive (s r : Nat) (h : s > 0) :
    gs2CopySidValueDestLenM s r = s := by
  unfold gs2CopySidValueDestLenM
  simp [h]

theorem gosyswin2_copy_sid_value_dest_len_zero_source (r : Nat) :
    gs2CopySidValueDestLenM 0 r = r := by
  unfold gs2CopySidValueDestLenM
  simp

theorem gosyswin2_copy_sid_value_dest_len_examples :
    gs2CopySidValueDestLenM 5 9 = 5 ∧
    gs2CopySidValueDestLenM 0 9 = 9 ∧
    gs2CopySidValueDestLenM 0 0 = 0 := by decide

def gs2DnsCompareM (apiFound : Bool) (r1 : Nat) : Bool :=
  if apiFound then decide (r1 ≠ 0) else false

theorem gosyswin2_dns_compare_missing (r1 : Nat) :
    gs2DnsCompareM false r1 = false := rfl

theorem gosyswin2_dns_compare_found (r1 : Nat) :
    gs2DnsCompareM true r1 = true ↔ r1 ≠ 0 := by
  unfold gs2DnsCompareM
  simp

theorem gosyswin2_dns_compare_examples :
    gs2DnsCompareM true 1 = true ∧
    gs2DnsCompareM true 0 = false ∧
    gs2DnsCompareM false 5 = false := by decide

-- ===========================================================================
-- 30. stdlib/ext/system/gowinffi.x
-- ===========================================================================

def gwReadU16Bytes : List Nat → Nat
  | b0 :: b1 :: _ => b0 + 256 * b1
  | _ => 0

def gwReadU32Bytes : List Nat → Nat
  | b0 :: b1 :: b2 :: b3 :: _ =>
      b0 + 256 * b1 + 65536 * b2 + 16777216 * b3
  | _ => 0

def gwReadU64Loop : Nat → Nat → Nat → List Nat → Nat
  | 0, _, acc, _ => acc
  | _, _, acc, [] => acc
  | fuel + 1, weight, acc, b :: rest =>
      gwReadU64Loop fuel (weight * 256) (acc + b * weight) rest

def gwReadU64Bytes (bs : List Nat) : Nat :=
  if bs.length < 8 then 0 else gwReadU64Loop 8 1 0 bs

theorem gowinffi_read_u16_examples :
    gwReadU16Bytes [0x34, 0x12] = 0x1234 ∧
    gwReadU16Bytes [0x78, 0x56, 0x34, 0x12] = 0x5678 ∧
    gwReadU16Bytes [1] = 0 ∧
    gwReadU16Bytes [] = 0 := by decide

theorem gowinffi_read_u32_examples :
    gwReadU32Bytes [0x78, 0x56, 0x34, 0x12] = 0x12345678 ∧
    gwReadU32Bytes [1, 0, 0, 0] = 1 ∧
    gwReadU32Bytes [0xFF, 0, 0, 0] = 255 ∧
    gwReadU32Bytes [1, 2, 3] = 0 := by decide

theorem gowinffi_read_u64_short (bs : List Nat) (h : bs.length < 8) :
    gwReadU64Bytes bs = 0 := by
  unfold gwReadU64Bytes
  simp [h]

theorem gowinffi_read_u64_examples :
    gwReadU64Bytes [1, 0, 0, 0, 0, 0, 0, 0] = 1 ∧
    gwReadU64Bytes [0, 1, 0, 0, 0, 0, 0, 0] = 256 ∧
    gwReadU64Bytes [1, 2, 3, 4, 5, 6, 7] = 0 ∧
    gwReadU64Bytes [0, 0, 0, 0, 0, 0, 0, 1] = 256 ^ 7 := by decide

def gwReadI32M (u : Nat) : Int :=
  if u ≥ 2147483648 then Int.ofNat u - 4294967296 else Int.ofNat u

theorem gowinffi_read_i32_examples :
    gwReadI32M 0 = 0 ∧
    gwReadI32M 2147483647 = 2147483647 ∧
    gwReadI32M 2147483648 = -2147483648 ∧
    gwReadI32M 4294967295 = -1 := by decide

theorem gowinffi_read_i32_range (u : Nat) (h : u < 4294967296) :
    -2147483648 ≤ gwReadI32M u ∧ gwReadI32M u ≤ 2147483647 := by
  unfold gwReadI32M
  by_cases hu : u ≥ 2147483648 <;> simp [hu] <;> omega

inductive GowinErrorKindM where
  | not_found
  | permission_denied
  | already_exists
  | invalid_input
  | io_failure
  | interrupted
  | would_block
  | unsupported
  | invalid_state
  | other
  deriving DecidableEq, Repr

def gwErrorKindForCodeM (code : Nat) : GowinErrorKindM :=
  if code = 2 ∨ code = 3 ∨ code = 18 ∨ code = 53 ∨ code = 1168 then
    .not_found
  else if code = 5 ∨ code = 1314 ∨ code = 10013 then
    .permission_denied
  else if code = 80 ∨ code = 183 then
    .already_exists
  else if code = 6 ∨ code = 13 ∨ code = 87 ∨ code = 122 ∨ code = 123 then
    .invalid_input
  else if code = 38 ∨ code = 109 ∨ code = 232 ∨ code = 995 ∨ code = 997 then
    .io_failure
  else if code = 10004 then .interrupted
  else if code = 10035 then .would_block
  else if code = 1 ∨ code = 50 ∨ code = 120 ∨ code = 10038 then .unsupported
  else .other

theorem gowinffi_error_kind_examples :
    gwErrorKindForCodeM 2 = .not_found ∧
    gwErrorKindForCodeM 1168 = .not_found ∧
    gwErrorKindForCodeM 5 = .permission_denied ∧
    gwErrorKindForCodeM 80 = .already_exists ∧
    gwErrorKindForCodeM 87 = .invalid_input ∧
    gwErrorKindForCodeM 995 = .io_failure ∧
    gwErrorKindForCodeM 10004 = .interrupted ∧
    gwErrorKindForCodeM 10035 = .would_block ∧
    gwErrorKindForCodeM 1 = .unsupported ∧
    gwErrorKindForCodeM 0 = .other := by decide

def gwTrimErrorTextM (s : Str) : Str := trimR s

theorem gowinffi_trim_error_examples :
    gwTrimErrorTextM (lit "err \r\n\t ") = lit "err" ∧
    gwTrimErrorTextM (lit "  err  ") = lit "  err" ∧
    gwTrimErrorTextM (lit "\t\r\n") = [] ∧
    gwTrimErrorTextM (lit "plain") = lit "plain" := by decide

def gwCheckBoolErrCodeM (r1 errno : Nat) : Option Nat :=
  if r1 ≠ 0 then none
  else some (if errno = 0 then 1 else errno)

theorem gowinffi_check_bool_success (r1 errno : Nat) (h : r1 ≠ 0) :
    gwCheckBoolErrCodeM r1 errno = none := by
  unfold gwCheckBoolErrCodeM
  simp [h]

theorem gowinffi_check_bool_failure_zero_errno :
    gwCheckBoolErrCodeM 0 0 = some 1 := rfl

theorem gowinffi_check_bool_failure_with_errno (errno : Nat) (h : errno ≠ 0) :
    gwCheckBoolErrCodeM 0 errno = some errno := by
  unfold gwCheckBoolErrCodeM
  simp [h]

def gwCheckBoolValueM (r1 errno : Nat) : Except Nat Nat :=
  if r1 ≠ 0 then .ok r1
  else .error (if errno = 0 then 1 else errno)

theorem gowinffi_check_bool_value_success (r1 : Nat) (h : r1 ≠ 0) :
    gwCheckBoolValueM r1 0 = .ok r1 := by
  unfold gwCheckBoolValueM
  simp [h]

theorem gowinffi_check_bool_value_failure (errno : Nat) (h : errno ≠ 0) :
    gwCheckBoolValueM 0 errno = .error errno := by
  unfold gwCheckBoolValueM
  simp [h]

def gwCallRawGuardM (n : Nat) : Option Nat :=
  if n > 18 then some 87 else none

theorem gowinffi_call_raw_guard_iff (n : Nat) :
    gwCallRawGuardM n = some 87 ↔ n > 18 := by
  unfold gwCallRawGuardM
  by_cases h : n > 18 <;> simp [h]

theorem gowinffi_call_raw_guard_examples :
    gwCallRawGuardM 18 = none ∧ gwCallRawGuardM 19 = some 87 := by decide

def gwCallAddressM (address : Int) (call : Int → Int) : Int :=
  if address = 0 then 0 else call address

theorem gowinffi_call_address_zero (call : Int → Int) :
    gwCallAddressM 0 call = 0 := by
  unfold gwCallAddressM
  simp

theorem gowinffi_call_address_nonzero (address : Int) (call : Int → Int)
    (h : address ≠ 0) :
    gwCallAddressM address call = call address := by
  unfold gwCallAddressM
  simp [h]

def gwConnectExGuidBytesM : Str :=
  [185, 7, 162, 37, 243, 221, 96, 70, 142, 233, 118, 229, 140, 116, 6, 62]

theorem gowinffi_connect_ex_guid_exact :
    gwConnectExGuidBytesM =
      [185, 7, 162, 37, 243, 221, 96, 70, 142, 233, 118, 229, 140, 116, 6, 62] :=
  rfl

theorem gowinffi_connect_ex_guid_length :
    gwConnectExGuidBytesM.length = 16 := rfl

def gwIsKernel32AliasM (lib : Str) : Bool :=
  let n := lowerStr lib
  (n == lit "kernel32.dll") || (n == lit "kernel32")

theorem gowinffi_kernel32_alias_examples :
    gwIsKernel32AliasM (lit "KERNEL32.DLL") = true ∧
    gwIsKernel32AliasM (lit "kernel32") = true ∧
    gwIsKernel32AliasM (lit "user32.dll") = false ∧
    gwIsKernel32AliasM (lit "kernel32.dllx") = false := by decide

def gwReadUtf16EmptyGuardM (ptr : Int) (units : Int) : Bool :=
  ptr = 0 ∨ units ≤ 0

theorem gowinffi_read_utf16_guard_iff (ptr units : Int) :
    gwReadUtf16EmptyGuardM ptr units = true ↔ ptr = 0 ∨ units ≤ 0 := by
  unfold gwReadUtf16EmptyGuardM
  by_cases h : ptr = 0 ∨ units ≤ 0 <;> simp [h]

def gwWideZLengthWordsAux : Nat → List Nat → Nat
  | 0, _ => 0
  | _, [] => 0
  | fuel + 1, w :: ws =>
      if w = 0 then 0 else 1 + gwWideZLengthWordsAux fuel ws

def gwWideZLengthWordsM (words : List Nat) : Nat :=
  gwWideZLengthWordsAux 65536 words

theorem gowinffi_wide_z_length_examples :
    gwWideZLengthWordsM [65, 66, 0, 67] = 2 ∧
    gwWideZLengthWordsM [0, 65] = 0 ∧
    gwWideZLengthWordsM [] = 0 ∧
    gwWideZLengthWordsM [65, 66, 67] = 3 := by decide

-- ===========================================================================
-- 31. stdlib/ext/system/gowinnet.x
-- ===========================================================================

structure GwnStateM where
  disableIpv6 : Bool
  wsaRefs : Nat
  deriving DecidableEq, Repr

def gwnInitialStateM : GwnStateM :=
  { disableIpv6 := false, wsaRefs := 0 }

def gwnAddRefM (st : GwnStateM) : GwnStateM :=
  { disableIpv6 := st.disableIpv6, wsaRefs := st.wsaRefs + 1 }

def gwnSubRefM (st : GwnStateM) : GwnStateM :=
  if st.wsaRefs > 0 then
    { disableIpv6 := st.disableIpv6, wsaRefs := st.wsaRefs - 1 }
  else st

theorem gowinnet_add_ref_fields (st : GwnStateM) :
    (gwnAddRefM st).wsaRefs = st.wsaRefs + 1 ∧
    (gwnAddRefM st).disableIpv6 = st.disableIpv6 := by
  simp [gwnAddRefM]

theorem gowinnet_sub_ref_positive (st : GwnStateM) (h : st.wsaRefs > 0) :
    (gwnSubRefM st).wsaRefs = st.wsaRefs - 1 ∧
    (gwnSubRefM st).disableIpv6 = st.disableIpv6 := by
  unfold gwnSubRefM
  simp [h]

theorem gowinnet_sub_ref_zero (st : GwnStateM) (h : st.wsaRefs = 0) :
    gwnSubRefM st = st := by
  unfold gwnSubRefM
  simp [h]

theorem gowinnet_sub_ref_add_ref (st : GwnStateM) :
    gwnSubRefM (gwnAddRefM st) = st := by
  rcases st with ⟨dis, refs⟩
  unfold gwnAddRefM gwnSubRefM
  have hpos : refs + 1 > 0 := by omega
  simp [hpos]

theorem gowinnet_add_ref_sub_ref_positive (st : GwnStateM)
    (h : st.wsaRefs > 0) :
    gwnAddRefM (gwnSubRefM st) = st := by
  rcases st with ⟨dis, refs⟩
  simp only at h ⊢
  unfold gwnAddRefM gwnSubRefM
  have hpos : refs > 0 := h
  have hsub : refs - 1 + 1 = refs := by omega
  simp [hpos, hsub]

def gwnEnsureNeedsStartupM (st : GwnStateM) : Bool :=
  decide (st.wsaRefs = 0)

theorem gowinnet_ensure_needs_startup_iff (st : GwnStateM) :
    gwnEnsureNeedsStartupM st = true ↔ st.wsaRefs = 0 := by
  unfold gwnEnsureNeedsStartupM
  simp

theorem gowinnet_ensure_refs_positive (st : GwnStateM) (h : st.wsaRefs > 0) :
    gwnEnsureNeedsStartupM st = false := by
  unfold gwnEnsureNeedsStartupM
  have hne : st.wsaRefs ≠ 0 := by omega
  simp [hne]

def gwnCleanupStateM (st : GwnStateM) (success : Bool) : GwnStateM :=
  if success then gwnSubRefM st else st

theorem gowinnet_cleanup_success_subtracts (st : GwnStateM) :
    gwnCleanupStateM st true = gwnSubRefM st := rfl

theorem gowinnet_cleanup_failure_unchanged (st : GwnStateM) :
    gwnCleanupStateM st false = st := rfl

def gwnSocketIpv6RejectM (st : GwnStateM) (domain : Nat) : Bool :=
  (domain == 23) && st.disableIpv6

theorem gowinnet_socket_ipv6_reject_iff (st : GwnStateM) (domain : Nat) :
    gwnSocketIpv6RejectM st domain = true ↔
      domain = 23 ∧ st.disableIpv6 = true := by
  unfold gwnSocketIpv6RejectM
  by_cases hd : domain = 23 <;>
    by_cases hi : st.disableIpv6 = true <;> simp [hd, hi]

def gwnIsSocketErrorM (value : Nat) : Bool :=
  decide (value % 4294967296 = 4294967295)

theorem gowinnet_is_socket_error_iff (value : Nat) :
    gwnIsSocketErrorM value = true ↔
      value % 4294967296 = 4294967295 := by
  unfold gwnIsSocketErrorM
  simp

theorem gowinnet_is_socket_error_examples :
    gwnIsSocketErrorM 4294967295 = true ∧
    gwnIsSocketErrorM 8589934591 = true ∧
    gwnIsSocketErrorM 4294967294 = false ∧
    gwnIsSocketErrorM 0 = false := by decide

def gwnWsaKindM (code : Nat) : GowinErrorKindM :=
  if code = 10004 then .interrupted
  else if code = 10013 then .permission_denied
  else if code = 10022 then .invalid_input
  else if code = 10035 then .would_block
  else if code = 10038 then .invalid_input
  else if code = 10047 then .unsupported
  else if code = 10048 then .already_exists
  else if code = 10049 then .not_found
  else if code = 10053 then .io_failure
  else if code = 10054 then .io_failure
  else if code = 10055 then .io_failure
  else if code = 10056 then .invalid_state
  else if code = 10057 then .invalid_state
  else if code = 10060 then .io_failure
  else if code = 10061 then .io_failure
  else if code = 10064 then .not_found
  else if code = 10065 then .not_found
  else if code = 10093 then .invalid_state
  else if code = 11001 then .not_found
  else if code = 11004 then .not_found
  else gwErrorKindForCodeM code

theorem gowinnet_wsa_kind_examples :
    gwnWsaKindM 10004 = .interrupted ∧
    gwnWsaKindM 10013 = .permission_denied ∧
    gwnWsaKindM 10022 = .invalid_input ∧
    gwnWsaKindM 10035 = .would_block ∧
    gwnWsaKindM 10038 = .invalid_input ∧
    gwnWsaKindM 10047 = .unsupported ∧
    gwnWsaKindM 10048 = .already_exists ∧
    gwnWsaKindM 10049 = .not_found ∧
    gwnWsaKindM 10053 = .io_failure ∧
    gwnWsaKindM 10056 = .invalid_state ∧
    gwnWsaKindM 10057 = .invalid_state ∧
    gwnWsaKindM 10060 = .io_failure ∧
    gwnWsaKindM 10061 = .io_failure ∧
    gwnWsaKindM 10064 = .not_found ∧
    gwnWsaKindM 10065 = .not_found ∧
    gwnWsaKindM 10093 = .invalid_state ∧
    gwnWsaKindM 11001 = .not_found ∧
    gwnWsaKindM 11004 = .not_found := by decide

theorem gowinnet_wsa_kind_fallback_to_win_error :
    gwnWsaKindM 2 = .not_found ∧
    gwnWsaKindM 5 = .permission_denied ∧
    gwnWsaKindM 12345 = .other := by decide

def gwnWsaStartupVersionM : Nat := 514

theorem gowinnet_wsa_startup_version : gwnWsaStartupVersionM = 514 := rfl

def gwnWideUnitsAux : Nat → List Nat → Nat
  | 0, _ => 0
  | _, [] => 0
  | fuel + 1, w :: ws =>
      if w = 0 then 0 else 1 + gwnWideUnitsAux fuel ws

def gwnWideUnitsM (words : List Nat) (maxUnits : Nat) : Nat :=
  gwnWideUnitsAux maxUnits words

theorem gowinnet_wide_units_examples :
    gwnWideUnitsM [65, 66, 0, 67] 10 = 2 ∧
    gwnWideUnitsM [65, 66, 67] 5 = 3 ∧
    gwnWideUnitsM [0, 65] 5 = 0 ∧
    gwnWideUnitsM [] 5 = 0 ∧
    gwnWideUnitsM [65, 66, 0, 67] 1 = 1 := by decide

theorem gowinnet_wide_units_aux_le_fuel (fuel : Nat) (words : List Nat) :
    gwnWideUnitsAux fuel words ≤ fuel := by
  induction fuel generalizing words with
  | zero => simp [gwnWideUnitsAux]
  | succ fuel ih =>
      cases words with
      | nil => simp [gwnWideUnitsAux]
      | cons w ws =>
          unfold gwnWideUnitsAux
          by_cases hw : w = 0
          · simp [hw]
          · simp [hw]
            have := ih ws
            omega

theorem gowinnet_wide_units_le_max (words : List Nat) (maxUnits : Nat) :
    gwnWideUnitsM words maxUnits ≤ maxUnits := by
  unfold gwnWideUnitsM
  exact gowinnet_wide_units_aux_le_fuel maxUnits words

def gwnU16BeM (data : Str) (offset : Nat) : Nat :=
  if offset + 1 ≥ data.length then 0
  else
    match data.drop offset with
    | hi :: lo :: _ => hi * 256 + lo
    | _ => 0

theorem gowinnet_u16_be_out_of_bounds (data : Str) (offset : Nat)
    (h : offset + 1 ≥ data.length) :
    gwnU16BeM data offset = 0 := by
  unfold gwnU16BeM
  rw [if_pos h]

theorem gowinnet_u16_be_valid (hi lo : Nat) (rest : Str) :
    gwnU16BeM (hi :: lo :: rest) 0 = hi * 256 + lo := by
  unfold gwnU16BeM
  have hlen : ¬ ((0 : Nat) + 1 ≥ (hi :: lo :: rest).length) := by
    simp
  rw [if_neg hlen]
  simp

theorem gowinnet_u16_be_examples :
    gwnU16BeM [0x12, 0x34] 0 = 0x1234 ∧
    gwnU16BeM [0x12, 0x34] 1 = 0 ∧
    gwnU16BeM [1, 2, 3, 4] 2 = 0x0304 ∧
    gwnU16BeM [] 0 = 0 := by decide

theorem gowinnet_wsai_connectex_data :
    ([142, 233, 118, 229, 140, 116, 6, 62] : Str).length = 8 := rfl

def gwnInet4RawM (port : Int) (addr : Str) : Option (Str × Nat) :=
  if addr.length ≠ 4 ∨ port < 0 ∨ port > 65535 then none
  else
    let p := port.toNat
    some ([2, 0, (p / 256) % 256, p % 256] ++ addr ++
      [0, 0, 0, 0, 0, 0, 0, 0], 16)

theorem gowinnet_inet4_raw_reject_addr (port : Int) (addr : Str)
    (h : addr.length ≠ 4) :
    gwnInet4RawM port addr = none := by
  unfold gwnInet4RawM
  have hc : addr.length ≠ 4 ∨ port < 0 ∨ port > 65535 := Or.inl h
  rw [if_pos hc]

theorem gowinnet_inet4_raw_reject_port (port : Int) (addr : Str)
    (h : port < 0 ∨ port > 65535) :
    gwnInet4RawM port addr = none := by
  unfold gwnInet4RawM
  have hc : addr.length ≠ 4 ∨ port < 0 ∨ port > 65535 := Or.inr h
  rw [if_pos hc]

theorem gowinnet_inet4_raw_example :
    gwnInet4RawM 80 [127, 0, 0, 1] =
      some ([2, 0, 0, 80, 127, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0], 16) := by
  decide

theorem gowinnet_inet4_raw_valid (port : Int) (addr : Str)
    (ha : addr.length = 4) (hp1 : 0 ≤ port) (hp2 : port ≤ 65535) :
    ∃ raw, gwnInet4RawM port addr = some (raw, 16) ∧
      raw.length = 16 ∧ raw.take 2 = [2, 0] := by
  unfold gwnInet4RawM
  have hc1 : ¬ addr.length ≠ 4 := by exact fun h => h ha
  have hc2 : ¬ port < 0 := by omega
  have hc3 : ¬ port > 65535 := by omega
  have hc : ¬ (addr.length ≠ 4 ∨ port < 0 ∨ port > 65535) := by
    intro h
    rcases h with h | h | h
    · exact hc1 h
    · exact hc2 h
    · exact hc3 h
  rw [if_neg hc]
  refine ⟨_, rfl, ?_, ?_⟩
  · simp [List.length_append, ha]
  · simp

def gwnInet6RawM (port : Int) (zone : Nat) (addr : Str) :
    Option (Str × Nat) :=
  if addr.length ≠ 16 ∨ port < 0 ∨ port > 65535 then none
  else
    let p := port.toNat
    let z := zone
    some ([23, 0, (p / 256) % 256, p % 256, 0, 0, 0, 0] ++ addr ++
      [z % 256, (z / 256) % 256, (z / 65536) % 256,
        (z / 16777216) % 256], 28)

theorem gowinnet_inet6_raw_reject_addr (port : Int) (zone : Nat) (addr : Str)
    (h : addr.length ≠ 16) :
    gwnInet6RawM port zone addr = none := by
  unfold gwnInet6RawM
  have hc : addr.length ≠ 16 ∨ port < 0 ∨ port > 65535 := Or.inl h
  rw [if_pos hc]

theorem gowinnet_inet6_raw_reject_port (port : Int) (zone : Nat) (addr : Str)
    (h : port < 0 ∨ port > 65535) :
    gwnInet6RawM port zone addr = none := by
  unfold gwnInet6RawM
  have hc : addr.length ≠ 16 ∨ port < 0 ∨ port > 65535 := Or.inr h
  rw [if_pos hc]

theorem gowinnet_inet6_raw_example :
    gwnInet6RawM 8080 1 (List.replicate 16 0) =
      some ([23, 0, 31, 144, 0, 0, 0, 0] ++ List.replicate 16 0 ++
        [1, 0, 0, 0], 28) := by decide

def gwnUnixRawM (name : Str) : Option (Str × Nat) :=
  if name.length > 107 then none
  else
    some ([1, 0] ++ name ++ List.replicate (108 - name.length) 0, 110)

theorem gowinnet_unix_raw_too_long (name : Str) (h : name.length > 107) :
    gwnUnixRawM name = none := by
  unfold gwnUnixRawM
  rw [if_pos h]

theorem gowinnet_unix_raw_valid (name : Str) (h : name.length ≤ 107) :
    gwnUnixRawM name =
      some ([1, 0] ++ name ++ List.replicate (108 - name.length) 0, 110) := by
  unfold gwnUnixRawM
  have hnot : ¬ name.length > 107 := by omega
  rw [if_neg hnot]

theorem gowinnet_unix_raw_length (name : Str) (h : name.length ≤ 107) :
    ∃ raw, gwnUnixRawM name = some (raw, 110) ∧ raw.length = 110 := by
  refine ⟨[1, 0] ++ name ++ List.replicate (108 - name.length) 0, ?_, ?_⟩
  · exact gowinnet_unix_raw_valid name h
  · simp [List.length_append]
    omega

theorem gowinnet_unix_raw_example :
    gwnUnixRawM [97, 98] =
      some ([1, 0, 97, 98] ++ List.replicate 106 0, 110) := by decide

def gwnTakeUntilZero : Nat → Str → Str
  | 0, _ => []
  | fuel + 1, [] => []
  | fuel + 1, x :: xs =>
      if x = 0 then [] else x :: gwnTakeUntilZero fuel xs

def gwnUnixPathM (data : Str) (limit : Nat) : Str :=
  if limit ≤ 2 then []
  else
    match data.drop 2 with
    | [] => []
    | 0 :: rest => 64 :: gwnTakeUntilZero (limit - 3) rest
    | b :: rest => gwnTakeUntilZero (limit - 2) (b :: rest)

def gwnZoneFromBytesM : Str → Nat
  | b0 :: b1 :: b2 :: b3 :: _ =>
      b0 + b1 * 256 + b2 * 65536 + b3 * 16777216
  | _ => 0

inductive GwnSockaddrM where
  | inet4 (port : Nat) (addr : Str)
  | inet6 (port : Nat) (zone : Nat) (addr : Str)
  | unix (name : Str)
  | bad (code : Nat)
  deriving DecidableEq, Repr

def gwnParseSockaddrM (data : Str) : GwnSockaddrM :=
  match data with
  | [] => .bad 10022
  | [_] => .bad 10022
  | f0 :: f1 :: rest =>
      let family := f0 + f1 * 256
      if family = 2 then
        if data.length < 8 then .bad 10022
        else .inet4 (gwnU16BeM data 2) ((data.drop 4).take 4)
      else if family = 23 then
        if data.length < 28 then .bad 10022
        else
          .inet6 (gwnU16BeM data 2) (gwnZoneFromBytesM ((data.drop 24).take 4))
            ((data.drop 8).take 16)
      else if family = 1 then
        let limit := min 110 data.length
        .unix (gwnUnixPathM data limit)
      else .bad 10047

theorem gowinnet_parse_sockaddr_short :
    gwnParseSockaddrM [] = .bad 10022 ∧
    gwnParseSockaddrM [2] = .bad 10022 := by decide

theorem gowinnet_parse_sockaddr_inet4_short :
    gwnParseSockaddrM [2, 0, 0, 80] = .bad 10022 := by decide

theorem gowinnet_parse_sockaddr_inet4_example :
    gwnParseSockaddrM [2, 0, 0, 80, 127, 0, 0, 1] =
      .inet4 80 [127, 0, 0, 1] := by decide

theorem gowinnet_parse_sockaddr_inet6_short :
    gwnParseSockaddrM [23, 0, 0, 80] = .bad 10022 := by decide

theorem gowinnet_parse_sockaddr_inet6_example :
    gwnParseSockaddrM
      ([23, 0, 31, 144, 0, 0, 0, 0] ++ List.replicate 16 0 ++ [1, 0, 0, 0]) =
      .inet6 8080 1 (List.replicate 16 0) := by decide

theorem gowinnet_parse_sockaddr_unknown_family :
    gwnParseSockaddrM [99, 0] = .bad 10047 ∧
    gwnParseSockaddrM [2, 1, 0, 0, 127, 0, 0, 1] = .bad 10047 := by
  decide

theorem gowinnet_parse_sockaddr_unix_examples :
    gwnParseSockaddrM [1, 0, 47, 116, 109, 112, 0, 255] =
      .unix (lit "/tmp") ∧
    gwnParseSockaddrM [1, 0, 0, 97, 98, 0] = .unix (lit "@ab") ∧
    gwnParseSockaddrM [1, 0, 0] = .unix (lit "@") := by decide

structure GwnRawConnM where
  handle : Int
  network : Str
  deriving DecidableEq, Repr

def gwnNewRawConnM (handle : Int) (network : Str) : GwnRawConnM :=
  { handle := handle, network := network }

def gwnNewConnM (handle : Int) (network : Str) : GwnRawConnM :=
  gwnNewRawConnM handle network

def gwnRawConnHandleValidM (handle : Int) : Bool :=
  decide (handle > 0)

theorem gowinnet_new_raw_conn_fields (handle : Int) (network : Str) :
    (gwnNewRawConnM handle network).handle = handle ∧
    (gwnNewRawConnM handle network).network = network := by
  simp [gwnNewRawConnM]

theorem gowinnet_new_conn_wraps_raw (handle : Int) (network : Str) :
    gwnNewConnM handle network = gwnNewRawConnM handle network := rfl

theorem gowinnet_raw_conn_handle_valid_iff (handle : Int) :
    gwnRawConnHandleValidM handle = true ↔ handle > 0 := by
  unfold gwnRawConnHandleValidM
  simp

theorem gowinnet_raw_conn_handle_valid_examples :
    gwnRawConnHandleValidM 1 = true ∧
    gwnRawConnHandleValidM 0 = false ∧
    gwnRawConnHandleValidM (-1) = false := by decide

-- RawConn read/write invoke the callback repeatedly until it returns true.
def gwnRawConnRunCallbacks : List Bool → Option Nat
  | [] => none
  | true :: _ => some 1
  | false :: rest =>
      match gwnRawConnRunCallbacks rest with
      | some n => some (n + 1)
      | none => none

def gwnRawConnRunM (handle : Int) (callbacks : List Bool) :
    Option (Option Nat) :=
  if handle > 0 then some (gwnRawConnRunCallbacks callbacks) else none

theorem gowinnet_raw_conn_loop_true (rest : List Bool) :
    gwnRawConnRunCallbacks (true :: rest) = some 1 := rfl

theorem gowinnet_raw_conn_loop_false (rest : List Bool) :
    gwnRawConnRunCallbacks (false :: rest) =
      (match gwnRawConnRunCallbacks rest with
       | some n => some (n + 1)
       | none => none) := rfl

theorem gowinnet_raw_conn_loop_examples :
    gwnRawConnRunCallbacks [true] = some 1 ∧
    gwnRawConnRunCallbacks [false, true] = some 2 ∧
    gwnRawConnRunCallbacks [false, false, true] = some 3 ∧
    gwnRawConnRunCallbacks [false, false] = none := by decide

theorem gowinnet_raw_conn_loop_closed :
    gwnRawConnRunM 0 [true] = none ∧
    gwnRawConnRunM (-1) [true] = none := by
  simp [gwnRawConnRunM]

theorem gowinnet_raw_conn_loop_valid (callbacks : List Bool) :
    gwnRawConnRunM 123 callbacks = some (gwnRawConnRunCallbacks callbacks) := rfl

theorem gowinnet_raw_conn_loop_replicate_false (n : Nat) (tail : List Bool) :
    gwnRawConnRunCallbacks (List.replicate n false ++ tail) =
      (match gwnRawConnRunCallbacks tail with
       | some k => some (n + k)
       | none => none) := by
  induction n with
  | zero =>
      cases h : gwnRawConnRunCallbacks tail <;> simp [h]
  | succ n ih =>
      simp [List.replicate_succ, gwnRawConnRunCallbacks, ih]
      cases h : gwnRawConnRunCallbacks tail <;> simp [h] <;> omega


-- ===========================================================================
-- Wave-6 deepening: additional pure-helper laws closing documented gaps
-- ===========================================================================

/-! ### Shared helpers: startsWith / containsChar / trim lemmas -/

theorem startsWith_nil_left (s : Str) : startsWith [] s = true := by
  cases s <;> rfl

theorem startsWith_nil_right (pre : Str) : startsWith pre [] = (pre = []) := by
  cases pre with
  | nil => decide
  | cons c cs => simp [startsWith]

theorem startsWith_append_true (pre rest : Str) :
    startsWith pre (pre ++ rest) = true := by
  induction pre with
  | nil => rfl
  | cons c cs ih =>
      have h : (c == c) = true := by simp
      simp [startsWith, h, ih]

theorem startsWith_refl (s : Str) : startsWith s s = true := by
  have := startsWith_append_true s []
  simpa using this

theorem startsWith_length_le (a b : Str) (h : startsWith a b = true) :
    a.length ≤ b.length := by
  induction a generalizing b with
  | nil => simp
  | cons x xs ih =>
      cases b with
      | nil => simp [startsWith] at h
      | cons y ys =>
          simp only [startsWith, Bool.and_eq_true] at h
          have := ih ys h.2
          simp only [List.length_cons]
          omega

theorem containsChar_append (c : Nat) (a b : Str) :
    containsChar c (a ++ b) = (containsChar c a || containsChar c b) := by
  induction a with
  | nil => simp [containsChar]
  | cons x xs ih =>
      have h1 : containsChar c (x :: (xs ++ b)) = ((x == c) || containsChar c (xs ++ b)) := rfl
      have h2 : containsChar c (x :: xs) = ((x == c) || containsChar c xs) := rfl
      rw [List.cons_append, h1, h2, ih, Bool.or_assoc]

theorem containsChar_single_iff (c x : Nat) :
    containsChar c [x] = true ↔ x = c := by
  simp [containsChar]

theorem trimL_idempotent (s : Str) : trimL (trimL s) = trimL s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hdef : trimL (c :: cs) = if isWS c then trimL cs else c :: cs := rfl
      by_cases hc : isWS c = true
      · simp only [hdef, hc, if_true]; exact ih
      · have hcf : isWS c = false := by cases hb : isWS c <;> simp_all
        simp only [hdef, hcf, Bool.false_eq_true, if_false]

theorem trimL_length_le (s : Str) : (trimL s).length ≤ s.length := by
  induction s with
  | nil => simp [trimL]
  | cons c cs ih =>
      have hdef : trimL (c :: cs) = if isWS c = true then trimL cs else c :: cs := rfl
      by_cases hc : isWS c = true
      · simp only [hdef, hc, if_true, List.length_cons]
        omega
      · have hcf : isWS c = false := by cases hb : isWS c <;> simp_all
        simp only [hdef, hcf, Bool.false_eq_true, if_false, List.length_cons]
        exact Nat.le_refl _

theorem trimR_length_le (s : Str) : (trimR s).length ≤ s.length := by
  unfold trimR
  have h1 := trimL_length_le s.reverse
  rw [List.length_reverse] at h1
  rw [List.length_reverse]
  exact h1

theorem trimStr_length_le (s : Str) : (trimStr s).length ≤ s.length := by
  unfold trimStr
  have h1 := trimR_length_le (trimL s)
  have h2 := trimL_length_le s
  omega

theorem lowerChar_idem (c : Nat) : lowerChar (lowerChar c) = lowerChar c := by
  unfold lowerChar
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have hcond : (decide (65 ≤ c) && decide (c ≤ 90)) = true := by simp [h]
    have hnot : (decide (65 ≤ c + 32) && decide (c + 32 ≤ 90)) = false := by
      rw [Bool.and_eq_false_iff]
      -- one of the sides false
      by_cases h2 : c + 32 ≤ 90
      · left; rw [decide_eq_false_iff_not]; omega
      · right; rw [decide_eq_false_iff_not]; omega
    simp only [hcond, hnot, if_true, Bool.false_eq_true, if_false]
  · have hcond : (decide (65 ≤ c) && decide (c ≤ 90)) = false := by
      rw [Bool.and_eq_false_iff]
      by_cases h1 : 65 ≤ c
      · right; rw [decide_eq_false_iff_not]; omega
      · left; rw [decide_eq_false_iff_not]; omega
    simp only [hcond, Bool.false_eq_true, if_false]

theorem lowerStr_append (a b : Str) : lowerStr (a ++ b) = lowerStr a ++ lowerStr b := by
  induction a with
  | nil => rfl
  | cons c cs ih => simp [lowerStr, ih]

theorem lowerStr_idem (s : Str) : lowerStr (lowerStr s) = lowerStr s := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [lowerStr, lowerChar_idem, ih]

/-! ### network.x — socket text and family properties -/

theorem network_address_text_v4_len (ip : Str) (port : Nat) :
    (networkAddressText .v4 ip port).length = ip.length + 1 + (portText port).length := by
  simp [networkAddressText]
  omega

theorem network_address_text_v6_len (ip : Str) (port : Nat) :
    (networkAddressText .v6 ip port).length = ip.length + 3 + (portText port).length := by
  simp [networkAddressText]
  omega

theorem network_socket_address_reject_negative (ip : Str) (f : Fam) (port : Int)
    (h : port < 0) : socketAddress? ip f port = none := by
  unfold socketAddress? validPort
  simp [h]

theorem network_socket_address_reject_large (ip : Str) (f : Fam) (port : Int)
    (h : port > 65535) : socketAddress? ip f port = none := by
  unfold socketAddress? validPort
  by_cases hneg : port < 0
  · simp [hneg]
  · simp [hneg, h]

/-! ### net.x — service ports, errors and masks -/

theorem net_service_port_lowercase (service : Str) :
    netServicePort (lowerStr service) = netServicePort service := by
  unfold netServicePort
  dsimp only
  rw [lowerStr_idem]

theorem net_join_bar_singleton (x : Str) : netJoinBar [x] = x := rfl

theorem net_dns_error_text_append_detail (name server detail : Str) :
    netDnsErrorText name server detail false false false =
      (if server.length > 0 then lit "lookup " ++ name ++ lit " on " ++ server
       else lit "lookup " ++ name) ++ lit ": " ++ detail := by
  unfold netDnsErrorText
  by_cases hs : server.length > 0 <;> simp [hs]

theorem net_op_error_text_append_err (op netName source addr err : Str) :
    netOpErrorText op netName source addr err =
      (op ++ lit " " ++ netName ++
        (if source.length > 0 then lit " " ++ source else []) ++
        (if addr.length > 0 then lit " " ++ addr else [])) ++ lit ": " ++ err := by
  unfold netOpErrorText
  by_cases hs : source.length > 0 <;> by_cases ha : addr.length > 0 <;> simp [hs, ha]

theorem net_mask_size_zero_bounds (bs : List Nat) :
    (netIpMaskSize bs).2 = 0 ∨ (netIpMaskSize bs).2 = bs.length * 8 := by
  unfold netIpMaskSize
  cases maskSizeAux false 0 (flatByteBits bs) <;> simp

/-! ### netconn.x — outcomes and keepalive -/

theorem netconn_keepalive_configured_refl (enable : Bool) (idle interval count : Int) :
    netconnKeepAliveConfigured enable idle interval count =
      (enable || (idle != 0) || (interval != 0) || (count != 0)) := rfl

theorem netconn_tcp_read_outcome_examples :
    netconnTcpReadOutcome false 0 = .ok ∧
    netconnTcpReadOutcome false (-1) = .errInvalid ∧
    netconnTcpReadOutcome true (-1) = .errClosed := by decide

theorem netconn_legacy_keepalive_round_ceil (ns : Int) (h : ns > 0) :
    netconnLegacyKeepAlive ns =
      .enable (max 1 ((ns.toNat + 999999999) / 1000000000)) := by
  unfold netconnLegacyKeepAlive
  have h1 : ¬ ns < 0 := by omega
  have h2 : ¬ ns = 0 := by omega
  simp [h1, h2]

/-! ### netext.x — MX/SRV parse laws -/

theorem netext_map_some_nil {α β : Type} (f : α → Option β) :
    @netextMapSome α β f [] = [] := rfl

theorem netext_map_some_cons_some {α β : Type} (f : α → Option β) (x : α)
    (y : β) (xs : List α) (h : f x = some y) :
    netextMapSome f (x :: xs) = y :: netextMapSome f xs := by
  simp [netextMapSome, h]

theorem netext_map_some_nil_of_all_none {α β : Type} (f : α → Option β) :
    ∀ (xs : List α), (∀ x ∈ xs, f x = none) → netextMapSome f xs = [] := by
  intro xs h
  induction xs with
  | nil => rfl
  | cons x rest ih =>
      have hx : f x = none := h x (by simp)
      simp [netextMapSome, hx, ih (fun y hy => h y (by simp [hy]))]

theorem netext_iface_line_parts_length (line : Str) :
    (netextIfaceLineParts line).isSome = true →
      (splitOn cPipe line).length ≥ 8 := by
  intro h
  unfold netextIfaceLineParts at h
  by_cases hp : (splitOn cPipe line).length ≥ 8
  · exact hp
  · simp [hp] at h

/-! ### netfile.x — kind classification laws -/

theorem netfile_conn_kind_tcp_iff (socketType : Nat) (isUnix : Bool) :
    netfileConnKind socketType isUnix = some .tcp ↔
      socketType = 1 ∧ isUnix = false := by
  unfold netfileConnKind
  by_cases h1 : socketType = 1
  · subst h1; cases isUnix <;> decide
  · by_cases h5 : socketType = 5
    · subst h5; cases isUnix <;> decide
    · by_cases h2 : socketType = 2
      · subst h2; cases isUnix <;> decide
      · by_cases h3 : socketType = 3
        · subst h3; cases isUnix <;> decide
        · simp [h1, h5, h2, h3, netfileConnKind]

theorem netfile_packet_kind_udp_iff (socketType : Nat) (isUnix : Bool) :
    netfilePacketKind socketType isUnix = some .udp ↔
      socketType = 2 ∧ isUnix = false := by
  unfold netfilePacketKind
  by_cases ht : socketType = 2
  · subst ht; cases isUnix <;> simp
  · simp [ht]

/-! ### netfinal.x — deadline and control laws -/

theorem netfinal_deadline_from_ms_exact (now ms : Int) (hms : 0 < ms) :
    deadlineFromMs now ms = now + ms * 1000000 := by
  unfold deadlineFromMs
  have h1 : ¬ ms ≤ 0 := by omega
  have h2 : ¬ ms * 1000000 < 0 := by omega
  simp [h1, h2]

theorem netfinal_deadline_remaining_bound (now deadline : Int)
    (hpos : deadline > 0) (hnow : now < deadline) :
    (deadlineRemainingMs now deadline - 1) * 1000000 < deadline - now ∧
    deadline - now ≤ deadlineRemainingMs now deadline * 1000000 := by
  unfold deadlineRemainingMs
  have h1 : ¬ deadline ≤ 0 := by omega
  have h2 : ¬ now ≥ deadline := by omega
  simp [h1, h2]
  constructor <;> omega

theorem minPos_zero_right {x : Int} (hx : x ≠ 0) : minPos x 0 = x := by
  unfold minPos
  simp [hx]

theorem minPos_pos (a b : Int) (ha : a ≠ 0) (hb : b ≠ 0) :
    minPos a b = (if a ≤ b then a else b) := by
  unfold minPos imin
  simp [ha, hb]

theorem netfinal_min_deadline_two (d t : Int) (hd : d > 0) (ht : t > 0) :
    netfinalMinDeadline (some d) (some t) none =
      (if d ≤ t then d else t) := by
  have hd' : normDeadline (some d) = d := by
    unfold normDeadline; simp [show d > 0 by omega]
  have ht' : normDeadline (some t) = t := by
    unfold normDeadline; simp [show t > 0 by omega]
  unfold netfinalMinDeadline
  rw [hd', ht']
  show minPos (minPos d t) (normDeadline none) = _
  have hc : normDeadline none = 0 := rfl
  rw [hc, minPos_zero_right (by
    have := minPos_pos d t (by omega) (by omega)
    rw [this]
    by_cases h : d ≤ t <;> simp [h] <;> omega)]
  exact minPos_pos d t (by omega) (by omega)

/-! ### netif.x — mask and dedupe laws -/

theorem netif_mask_bits_valid_nil : netifMaskBitsValid [] = true := rfl

theorem netif_mask_bits_valid_ff_cons (bs : List Nat) :
    netifMaskBitsValid (255 :: bs) = netifMaskBitsValid bs := by
  have hdef : netifMaskBitsValid (255 :: bs) =
      (let k := leadingOnes8 255
       let w := 255 % 256
       if k = 8 then netifMaskBitsValid bs
       else if w = 256 - 2 ^ (8 - k) then allBytesZero bs else false) := rfl
  rw [hdef]
  have hk : leadingOnes8 255 = 8 := by decide
  simp [hk]

theorem netif_dedupe_aux_mem (entries : List (Nat × Bool)) (target : Nat)
    (h0 : target ∈ netifDedupe entries) :
    target ∈ entries.map Prod.fst := by
  unfold netifDedupe at h0
  have aux : ∀ (seen : List Nat) (es : List (Nat × Bool)),
      target ∈ netifDedupeAux seen es → ∃ e ∈ es, e.1 = target := by
    intro seen es
    induction es generalizing seen with
    | nil => intro h; simp [netifDedupeAux] at h
    | cons e es ih =>
        intro h
        rcases e with ⟨a, m⟩
        have hdef : netifDedupeAux seen ((a, m) :: es) =
            (if (m || decide (a ∈ seen)) = true then netifDedupeAux seen es
             else a :: netifDedupeAux (a :: seen) es) := rfl
        rw [hdef] at h
        by_cases hc : (m || decide (a ∈ seen)) = true
        · simp only [hc, ite_true] at h
          rcases ih seen h with ⟨e', he', h1⟩
          exact ⟨e', by simp [he'], h1⟩
        · have hcf : (m || decide (a ∈ seen)) = false := by
            cases hb : (m || decide (a ∈ seen)) <;> simp_all
          simp only [hcf, Bool.false_eq_true, ite_false] at h
          rcases List.mem_cons.mp h with hh | hrest
          · exact ⟨(a, m), by simp, hh.symm⟩
          · rcases ih (a :: seen) hrest with ⟨e', he', h1⟩
            exact ⟨e', by simp [he'], h1⟩
  rcases aux [] entries h0 with ⟨e, he, h1⟩
  rw [List.mem_map]
  exact ⟨e, he, h1⟩

theorem netif_mask_ones_cons_ff (rest : List Nat) :
    netifMaskOnes (255 :: rest) = 8 + netifMaskOnes rest := by
  have hdef : netifMaskOnes (255 :: rest) =
      (let k := leadingOnes8 255
       if k = 8 then 8 + netifMaskOnes rest else k) := rfl
  rw [hdef]
  have hk : leadingOnes8 255 = 8 := by decide
  simp [hk]

theorem netif_find_entry_some_mem {α : Type} (getIndex : α → Nat)
    (entries : List α) (target : Nat) (e : α)
    (h : netifFindEntry getIndex entries target = some e) :
    e ∈ entries ∧ getIndex e = target := by
  induction entries with
  | nil => simp [netifFindEntry] at h
  | cons x xs ih =>
      unfold netifFindEntry at h
      by_cases hc : getIndex x = target
      · simp only [hc, if_true, Option.some.injEq] at h
        subst h
        exact ⟨by simp, hc⟩
      · have hif : (if getIndex x = target then some x else netifFindEntry getIndex xs target) =
            netifFindEntry getIndex xs target := by simp [hc]
        rw [hif] at h
        rcases ih h with ⟨hm, hg⟩
        exact ⟨by simp [hm], hg⟩

/-! ### netraw.x — raw validation laws -/

theorem netraw_validate_dial_ok_iff (lower remoteText : Str) (remoteV6 : Bool)
    (localOpt : Option Bool) :
    netrawValidateDial lower remoteText remoteV6 localOpt = .ok ↔
      remoteText ≠ [] ∧
      ¬ (lower = lit "ip4" ∧ remoteV6 = true) ∧
      ¬ (lower = lit "ip6" ∧ remoteV6 = false) ∧
      (∀ v, localOpt = some v → v = remoteV6) := by
  unfold netrawValidateDial
  by_cases h1 : remoteText = []
  · simp [h1]
  · have hne : ¬ remoteText = [] := h1
    by_cases h2 : lower = lit "ip4" ∧ remoteV6 = true
    · simp [hne, h2]
    · by_cases h3 : lower = lit "ip6" ∧ remoteV6 = false
      · simp [hne, h3]
      · cases localOpt with
        | none =>
            simp [hne, h2, h3]
        | some v =>
            by_cases hv : v = remoteV6
            · have hb : (v != remoteV6) = false := by simp [hv]
              simp [hne, h2, h3, hv, hb]
            · have hb : (v != remoteV6) = true := by
                cases hvb : (v != remoteV6) <;> simp_all
              simp [hne, h2, h3, hb, hv]

theorem netraw_write_msg_ok_iff (oobLen : Nat) (closed connected : Bool) :
    netrawWriteMsgOutcome oobLen closed connected = .ok ↔
      oobLen = 0 ∧ closed = false ∧ connected = false := by
  unfold netrawWriteMsgOutcome
  by_cases h1 : oobLen > 0
  · rw [if_pos h1]
    constructor
    · intro hcontra; cases hcontra
    · intro h; omega
  · rw [if_neg h1]
    by_cases h2 : closed = true
    · rw [if_pos h2]
      constructor
      · intro hcontra; cases hcontra
      · intro h; have hf : closed = false := h.2.1; rw [h2] at hf; cases hf
    · rw [if_neg h2]
      by_cases h3 : connected = true
      · rw [if_pos h3]
        constructor
        · intro hcontra; cases hcontra
        · intro h; have hf : connected = false := h.2.2; rw [h3] at hf; cases hf
      · rw [if_neg h3]
        have hco : connected = false := by cases connected <;> simp_all
        have hc : closed = false := by cases closed <;> simp_all
        have ho : oobLen = 0 := by omega
        simp [ho, hc, hco]

/-! ### netsock.x — byte readers and IPv4 checker helpers -/

theorem netsock_wN_nil (v : Nat) : wN 0 v = [] := rfl

theorem netsock_byteAt_ge_length (data : Str) (off : Int) (h : (data.length : Int) ≤ off) :
    byteAt data off = 0 := by
  unfold byteAt
  by_cases hneg : off < 0
  · simp [hneg]
  · simp only [hneg, ↓reduceIte]
    unfold byteAtN
    have hnone : data[off.toNat]? = none := List.getElem?_eq_none (by omega)
    simp [hnone]

theorem digitsAux_ne_nil (f n : Nat) : digitsAux f n ≠ [] := by
  induction f generalizing n with
  | zero => simp [digitsAux]
  | succ f ih =>
      unfold digitsAux
      split <;> simp [ih]

theorem netsock_portText_nonempty (n : Nat) : (portText n).length ≥ 1 := by
  unfold portText
  cases h : digitsAux 20 n with
  | nil => exact absurd h (digitsAux_ne_nil 20 n)
  | cons c cs => simp

theorem netsock_format_ipv4_length (data : Str) (off : Int) :
    3 ≤ (netsockFormatV4 data off).length := by
  unfold netsockFormatV4
  have h1 := netsock_portText_nonempty (byteAt data off)
  have h2 := netsock_portText_nonempty (byteAt data (off + 1))
  have h3 := netsock_portText_nonempty (byteAt data (off + 2))
  have h4 := netsock_portText_nonempty (byteAt data (off + 3))
  simp only [List.length_append, List.length_singleton, List.length_cons]
  omega

theorem netsock_parse_ipv4_octet_head_zero (rest : Str) (h : rest ≠ []) :
    parseIpv4Octet (48 :: rest) = none := by
  unfold parseIpv4Octet
  have hbeq : (48 == (48 : Nat)) = true := by decide
  simp [hbeq, h]

theorem netsock_ipv6_groups_length (data : Str) (off : Int) :
    (ipv6GroupsAt data off).length = 8 := rfl

theorem ipv6BestRunAux_le (idx bs bl : Nat) (rs : Option Nat) (rl : Nat)
    (l : List Nat) :
    (ipv6BestRunAux idx bs bl rs rl l).2 ≤ max bl (rl + l.length) := by
  induction l generalizing idx bs bl rs rl with
  | nil =>
      simp [ipv6BestRunAux]
      exact Nat.le_max_left _ _
  | cons g gs ih =>
      unfold ipv6BestRunAux
      by_cases hg : g = 0
      · simp only [hg, ite_true]
        by_cases hc : rl + 1 > bl
        · rw [if_pos hc]
          have hrec := ih (idx + 1) (match rs with | none => idx | some s => s)
            (rl + 1) (some (match rs with | none => idx | some s => s)) (rl + 1)
          simp only [List.length_cons] at hrec ⊢
          have h2 : max (rl + 1) (rl + 1 + gs.length) ≤ max bl (rl + (gs.length + 1)) := by
            apply Nat.max_le.mpr
            constructor
            · have := Nat.le_max_right bl (rl + (gs.length + 1))
              omega
            · have := Nat.le_max_right bl (rl + (gs.length + 1))
              omega
          exact Nat.le_trans hrec h2
        · rw [if_neg hc]
          have hrec := ih (idx + 1) bs bl (some (match rs with | none => idx | some s => s)) (rl + 1)
          simp only [List.length_cons] at hrec ⊢
          have h2 : max bl (rl + 1 + gs.length) ≤ max bl (rl + (gs.length + 1)) := by
            apply Nat.max_le.mpr
            constructor
            · exact Nat.le_max_left _ _
            · have := Nat.le_max_right bl (rl + (gs.length + 1))
              omega
          exact Nat.le_trans hrec h2
      · simp only [hg, ite_false]
        have hrec := ih (idx + 1) bs bl none 0
        simp only [List.length_cons] at hrec ⊢
        have h2 : max bl (0 + gs.length) ≤ max bl (rl + (gs.length + 1)) := by
          apply Nat.max_le.mpr
          constructor
          · exact Nat.le_max_left _ _
          · have := Nat.le_max_right bl (rl + (gs.length + 1))
            omega
        exact Nat.le_trans hrec h2

theorem ipv6BestRunAux_le_sum (idx bs bl : Nat) (rs : Option Nat) (rl : Nat)
    (l : List Nat) :
    (ipv6BestRunAux idx bs bl rs rl l).2 ≤ bl + rl + l.length := by
  have h := ipv6BestRunAux_le idx bs bl rs rl l
  have h1 : max bl (rl + l.length) ≤ bl + rl + l.length := by
    apply Nat.max_le.mpr
    constructor <;> omega
  exact Nat.le_trans h h1

theorem netsock_ipv6_best_run_le_list_length (gs : List Nat) :
    (ipv6BestRun gs).2 ≤ gs.length := by
  unfold ipv6BestRun
  dsimp only
  have h := ipv6BestRunAux_le 0 0 0 none 0 gs
  have h2 : max 0 (0 + gs.length) = gs.length := by
    have : 0 + gs.length = gs.length := Nat.zero_add _
    rw [this, Nat.max_eq_right (Nat.zero_le _)]
  rw [h2] at h
  by_cases hlt : (ipv6BestRunAux 0 0 0 none 0 gs).2 < 2
  · simp [hlt]
  · simp [hlt]
    exact h

theorem netsock_ipv6_best_run_le_eight (gs : List Nat) (h8 : gs.length ≤ 8) :
    (ipv6BestRun gs).2 ≤ 8 := by
  have h := netsock_ipv6_best_run_le_list_length gs
  omega

/-! ### netunix.x — guard and unlink laws -/

theorem netunix_guard_closed_ok_iff (closed : Bool) :
    netunixGuardClosed closed = .ok ↔ closed = false := by
  unfold netunixGuardClosed
  cases closed <;> decide

theorem netunix_effective_unlink_false_path (flag : Bool) (path : Str)
    (h : startsWith [cAt] path = true) :
    netunixEffectiveUnlink flag path = false := by
  unfold netunixEffectiveUnlink netunixUnlinkWanted
  have hne : path ≠ [] := by
    intro hnil
    rw [hnil] at h
    simp [startsWith] at h
  simp [hne, h]

/-! ### netip.x — prefix, zone and v4-in-v6 laws -/

theorem netip_prefix_bits_allowed_examples :
    netipPrefixBitsAllowed false 0 = true ∧
    netipPrefixBitsAllowed false 32 = true ∧
    netipPrefixBitsAllowed false 33 = false ∧
    netipPrefixBitsAllowed true 128 = true ∧
    netipPrefixBitsAllowed true 129 = false ∧
    netipPrefixBitsAllowed false (-1) = false := by decide

theorem netip_prefix_bits_allowed_iff (a6 : Bool) (bits : Int) :
    netipPrefixBitsAllowed a6 bits = true ↔
      0 ≤ bits ∧ bits ≤ (if a6 then (128 : Int) else 32) := by
  unfold netipPrefixBitsAllowed
  by_cases h : a6 = true
  · subst h; simp [Bool.and_eq_true, decide_eq_true_eq]
  · have hf : a6 = false := by cases a6 <;> simp_all
    subst hf
    simp [Bool.and_eq_true, decide_eq_true_eq]

theorem netip_prefix_single_ip_of_full_bits (a6 : Bool) :
    netipPrefixIsSingleIP (netipPrefixFrom true a6 [] (if a6 then 128 else 32)) = true := by
  cases a6 <;> decide

theorem netip_addr_port_compare_antisym (c p1 p2 : Int) :
    netipAddrPortCompare (-c) p2 p1 = -netipAddrPortCompare c p1 p2 := by
  unfold netipAddrPortCompare
  by_cases hc : c = 0
  · subst hc
    simp only [Int.neg_zero, ne_eq, not_true_eq_false, ite_false]
    by_cases h1 : p1 < p2
    · have h2 : ¬ p2 < p1 := by omega
      have h3 : p2 > p1 := by omega
      simp [h1, h2, h3]
    · by_cases h2 : p1 > p2
      · have h3 : p2 < p1 := by omega
        have h4 : ¬ p2 > p1 := by omega
        simp [h2, h3, h4]
      · have heq : p1 = p2 := by omega
        subst heq
        simp [h1, h2]
  · have hcn : -c ≠ 0 := by omega
    simp [hc, hcn]

theorem netip_zone_split_none (text base zone : Str)
    (h : findChar cPercent text = none) :
    (netipZoneSplit text = some (base, zone) ↔ base = text ∧ zone = []) := by
  unfold netipZoneSplit
  rw [h]
  simp [eq_comm]

theorem netip_zone_split_some (text : Str) (pos : Nat) (base zone : Str)
    (h : findChar cPercent text = some pos) (hz : text.drop (pos + 1) ≠ []) :
    (netipZoneSplit text = some (base, zone) ↔
      base = text.take pos ∧ zone = text.drop (pos + 1)) := by
  unfold netipZoneSplit
  rw [h]
  simp only [hz, ↓reduceIte, Option.some.injEq, Prod.mk.injEq]
  constructor
  · intro heq; exact ⟨heq.1.symm, heq.2.symm⟩
  · intro hb; exact ⟨hb.1.symm, hb.2.symm⟩

theorem netip_zone_split_some_none (text : Str) (pos : Nat) (base zone : Str)
    (h : findChar cPercent text = some pos) (hz : text.drop (pos + 1) = []) :
    netipZoneSplit text ≠ some (base, zone) := by
  unfold netipZoneSplit
  rw [h]
  simp [hz]

theorem netip_format_raw_v4_valid (octets zone : Str) :
    netipFormatRawM true false octets zone = netsockFormatV4 octets 0 := by
  unfold netipFormatRawM
  simp

theorem netip_zeros_nonneg_length (count : Int) (h : 0 ≤ count) :
    (netipZeros count).length = count.toNat := by
  unfold netipZeros
  by_cases hc : count ≤ 0
  · simp [hc]
    omega
  · simp [hc, zerosN_length]

theorem netip_parse_bits_text_leading_zero (rest : Str) :
    netipParseBitsText (48 :: rest) = -1 ↔ rest ≠ [] := by
  cases rest with
  | nil => decide
  | cons c cs =>
      unfold netipParseBitsText netipBitsLeadingZero
      have h1 : (48 :: c :: cs).length ≠ 0 := by simp
      by_cases hlong : (48 :: c :: cs).length > 3
      · simp [hlong]
      · have hlead : ((48 :: c :: cs).length > 1 &&
            (match (48 :: c :: cs) with | [] => false | x :: _ => x == 48)) = true := by
          simp
        simp [hlong, hlead]

/-! ### sync.x / atomic_ext.x / context.x / sync_ext.x / sync3x.x / threadx.x -/

theorem sync_atomic_or_step_comm (v a b : Nat) :
    (syncAtomicOrStep (syncAtomicOrStep v a).2 b).2 =
      (syncAtomicOrStep (syncAtomicOrStep v b).2 a).2 := by
  unfold syncAtomicOrStep
  simp only
  rw [Nat.or_assoc, Nat.or_assoc, Nat.or_comm a b]

theorem sync_atomic_xor_step_comm (v a b : Nat) :
    (syncAtomicXorStep (syncAtomicXorStep v a).2 b).2 =
      (syncAtomicXorStep (syncAtomicXorStep v b).2 a).2 := by
  unfold syncAtomicXorStep
  simp only
  rw [Nat.xor_assoc, Nat.xor_assoc, Nat.xor_comm a b]

theorem atomic_ref_swap_twice (v x : Option Nat) :
    atomicRefSwap (atomicRefSwap v x).2 (atomicRefSwap v x).1 = (x, v) := by
  unfold atomicRefSwap
  rfl

theorem ctx_value_with_value_chain_outer (parent : CtxChain) (k1 k2 : Str)
    (v1 v2 : CtxValueM) (h : k2 ≠ k1) :
    ctxValue k2 (ctxWithValue (ctxWithValue parent k1 v1) k2 v2) = some v2 ∧
    ctxValue k1 (ctxWithValue (ctxWithValue parent k1 v1) k2 v2) = some v1 := by
  constructor
  · exact ctx_value_with_value_hit _ k2 v2
  · have h1 : ctxValue k1 (ctxWithValue parent k1 v1) = some v1 :=
      ctx_value_with_value_hit parent k1 v1
    rw [← h1]
    apply ctx_value_framed_miss
    have hm : lookupValues k1 [(k2, v2)] = none := by
      simp [lookupValues, h]
    exact hm

theorem ctx_value_child_child_none (parent : CtxChain) (key : Str) :
    ctxValue key (ctxChild (ctxChild parent)) = ctxValue key parent := by
  rw [ctx_value_child_falls_back_to_parent, ctx_value_child_falls_back_to_parent]

theorem ctx_deadline_with_deadline_overrides (parent : CtxChain) (d1 d2 : Int) :
    ctxDeadline (ctxWithDeadline (ctxWithDeadline parent d1) d2) = some d2 :=
  ctx_deadline_with_deadline _ d2

theorem ctxDeadline_child (parent : CtxChain) :
    ctxDeadline (ctxChild parent) = ctxDeadline parent := by
  unfold ctxChild
  cases parent with
  | nil => rfl
  | cons f fs => rfl

theorem ctx_deadline_passed_child (now : Int) (parent : CtxChain) :
    ctxDeadlinePassed now (ctxChild parent) = ctxDeadlinePassed now parent := by
  unfold ctxDeadlinePassed
  rw [ctxDeadline_child]

theorem sync_ext_map_store_load_other (m : MapN) (k j v : Nat) (h : j ≠ k) :
    mapLoad (mapStore m k v) j = m j := by
  unfold mapLoad mapStore
  exact if_neg h

theorem sync_ext_map_delete_other (m : MapN) (k j : Nat) (h : j ≠ k) :
    mapLoad (mapDelete m k) j = m j := by
  unfold mapLoad mapDelete
  exact if_neg h

theorem sync_ext_map_load_or_store_existing_preserves (m : MapN) (k old v : Nat)
    (h : mapLoad m k = some old) :
    (mapLoadOrStore m k v).1 = m ∧ (mapLoadOrStore m k v).2 = old := by
  rw [sync_ext_map_load_or_store_existing m k old v h]
  simp

theorem sync_ext_map_cas_success_loads_new (m : MapN) (k old new : Nat)
    (h : mapLoad m k = some old) :
    mapLoad (mapCAS m k old new).2 k = some new := by
  rw [sync_ext_map_cas_success m k old new h]
  exact sync_ext_map_load_store_same m k new

theorem sync_ext_map_cad_success_deletes (m : MapN) (k old : Nat)
    (h : mapLoad m k = some old) :
    mapLoad (mapCAD m k old).2 k = none := by
  rw [sync_ext_map_cad_success m k old h]
  exact sync_ext_map_delete_removes m k

theorem sync_ext_pool_put_length (stack : List Nat) (v : Nat) :
    (poolPut stack v).length = stack.length + 1 := by
  simp [poolPut]

theorem sync_ext_once_value_fresh_some (cached : Option Nat) (compute : Unit → Nat) :
    onceValueRun false cached compute = some (compute ()) := rfl

theorem sync3x_run_gate_ops_empty (g : Bool) : sync3xRunGateOps g [] = some g := rfl

theorem sync3x_gate_ops_require_unlocked_start (rest : List LockOpM) :
    sync3xRunGateOps true (.gateLock :: rest) = none := by
  unfold sync3xRunGateOps
  have h : sync3xApplyGateOp true .gateLock = none := rfl
  rw [h]

theorem sync3x_reentrant_lock_unlock_roundtrip (tid : Int) (st : ReentrantStateM)
    (ho : st.owner = tid) (hd : st.depth = 1) :
    sync3xReentrantUnlockStep tid (sync3xReentrantLockStep tid st) =
      { owner := tid, depth := 1 } := by
  have hlock :
      sync3xReentrantLockStep tid st = { owner := st.owner, depth := st.depth + 1 } := by
    unfold sync3xReentrantLockStep
    have h1 : st.owner = tid ∧ st.depth > 0 := by omega
    rw [if_pos h1]
  rw [hlock]
  have hc : st.owner = tid ∧ st.depth + 1 > 0 := by omega
  have hne : st.depth + 1 ≠ 1 := by omega
  unfold sync3xReentrantUnlockStep
  rw [if_pos hc]
  rw [if_neg hne]
  subst ho
  dsimp only
  simp [hd]

theorem threadx_once_lock_take_init (v : Nat) :
    (onceLockTakeStep (onceLockGetOrInitStep none v).1).1 = some v := rfl

/-! ### sql.x / sqldriver.x -/

theorem sql_int_text_zero : sqlIntText 0 = [48] := by decide

theorem sql_bool_text_values :
    sqlBoolText true = lit "true" ∧ sqlBoolText false = lit "false" := by decide

theorem sql_value_equal_int_float_trans (a b : Int) :
    sqlValueEqual (.int a) (.float b) = (a == b) ∧
    sqlValueEqual (.float a) (.int b) = (a == b) := by
  constructor <;> rfl

theorem sql_is_value_and_scan_all (v : SqlVal) :
    sqlIsValueM v = true ∧ sqlIsScanValueM v = true := by
  constructor <;> rfl

theorem sql_bounded_int_scan_text_in_range (lo hi : Int) (s : Str) (n : Int)
    (hparse : parseIntStr s = some n) (hlo : lo ≤ n) (hhi : n ≤ hi) :
    sqlBoundedIntScan lo hi (.text s) = some (n, true) := by
  unfold sqlBoundedIntScan
  dsimp only
  rw [hparse]
  simp [hlo, hhi]

theorem sql_normalize_duration_zero (d : Int) (h : d ≤ 0) :
    sqlNormalizeDurationM d = 0 := by
  unfold sqlNormalizeDurationM
  by_cases hlt : d < 0
  · simp [hlt]
  · have hz : d = 0 := by omega
    simp [hlt, hz]

theorem sql_idle_base_uses_last_used (opened lastUsed : Int) (h : 0 < lastUsed) :
    sqlIdleBaseM opened lastUsed = lastUsed := by
  unfold sqlIdleBaseM
  have hnot : ¬ lastUsed <= 0 := by omega
  simp [hnot]

theorem sql_create_columns_accepted_single (name : Str) (h : name ≠ []) :
    sqlCreateColumnsAccepted [name] = true := by
  unfold sqlCreateColumnsAccepted
  simp [h]

theorem sql_classify_keyword_select (t : Str) (h : lowerStr t = lit "select") :
    sqlClassifyKeywordM t = .select := by
  unfold sqlClassifyKeywordM
  simp [h]

theorem sql_allow_statement_read_only (kind : SqlStmtKindM) (allow : Bool)
    (hnw : sqlStmtIsWriteM kind = false) :
    sqlAllowStatementM kind allow = true := by
  unfold sqlAllowStatementM
  simp [hnw]

theorem sqldriver_convert_default_any (v : SqlVal) :
    sqldriverConvertValue .default v = some v := rfl

theorem sqldriver_notnull_default_passthrough (v : SqlVal) (h : v ≠ .null) :
    sqldriverNotNullConvert .default v = some v := by
  cases v <;> simp_all [sqldriverNotNullConvert, sqldriverConvertValue]

/-! ### binmax.x / buildinfo.x / goplugin.x / rcover.x -/

theorem binmax_writer_little_roundtrip (out : List Nat) (value width : Nat) :
    (out ++ binmaxEncodeM .little value width).drop out.length =
      binmaxEncodeM .little value width := by
  simp

theorem goplugin_lookup_zero_address_none (p : GoPluginM) :
    gopluginLookupModel p 0 = none := by
  unfold gopluginLookupModel
  by_cases h : p.handle = 0 <;> simp [h]

/-! ### synctest, goruntime, runtime_ext, gosyswin, gowinffi, gowinnet -/

theorem synctest_outcome_involutive (b : Bool) :
    synctestTestOutcomeM (synctestTestOutcomeM b) = b := by
  unfold synctestTestOutcomeM
  cases b <;> rfl

theorem goruntime_add_last_single (x r : Nat) :
    grAddLastM [x] r = [x + r] := rfl

theorem runtime_ext_cleanup_stop_idem (it : CleanupM) (h : it.stopped = true) :
    (reCleanupStopM (reCleanupStopM it).1).2 = false := by
  unfold reCleanupStopM
  simp [h]

theorem runtime_ext_lock_depth_after_lock (st : ReThreadLockM) (tid : Int) :
    (reLockM st tid).depth ≥ 1 := by
  unfold reLockM
  by_cases h : st.tid = tid <;> simp [h]

theorem gosyswin_startup_cb_le_104 (cb : Nat) :
    gsStartupCbM cb = 104 ∨ gsStartupCbM cb = cb := by
  unfold gsStartupCbM
  by_cases h : cb = 0 <;> simp [h]

theorem gosyswin_env_block_total_even (lens : List Nat) :
    gsEnvBlockTotalM lens % 2 = 0 := by
  unfold gsEnvBlockTotalM
  exact Nat.mul_mod_right 2 (gsEnvBlockUnitsM lens)

theorem gwWideZLengthWordsAux_zero_cons (fuel : Nat) (w : Nat) (ws : List Nat)
    (h : w ≠ 0) :
    gwWideZLengthWordsAux (fuel + 1) (w :: ws) =
      1 + gwWideZLengthWordsAux fuel ws := by
  have hrec : gwWideZLengthWordsAux (fuel + 1) (w :: ws) =
      (if w = 0 then 0 else 1 + gwWideZLengthWordsAux fuel ws) := rfl
  rw [hrec]
  simp [h]

theorem gowinffi_wide_z_length_mono_prefix (w : Nat) (ws : List Nat)
    (h : w ≠ 0) :
    gwWideZLengthWordsM (w :: ws) = 1 + gwWideZLengthWordsAux 65535 ws := by
  unfold gwWideZLengthWordsM
  exact gwWideZLengthWordsAux_zero_cons 65535 w ws h

theorem gowinffi_call_raw_guard_le (n : Nat) (h : n ≤ 18) :
    gwCallRawGuardM n = none := by
  unfold gwCallRawGuardM
  have : ¬ n > 18 := by omega
  simp [this]

theorem gowinnet_cleanup_success_roundtrip (st : GwnStateM) :
    gwnCleanupStateM (gwnAddRefM st) true = st := by
  unfold gwnCleanupStateM
  exact gowinnet_sub_ref_add_ref st

theorem gowinnet_sub_ref_not_increases (st : GwnStateM) :
    (gwnSubRefM st).wsaRefs ≤ st.wsaRefs := by
  unfold gwnSubRefM
  split
  · exact Nat.sub_le _ _
  · exact Nat.le_refl _

/-- Network/helper summary laws added by wave 6. -/
theorem wave6_net_summary :
    joinHostPort (lit "1.2.3.4") 80 = lit "1.2.3.4:80" ∧
    joinHostPort (lit "::1") 443 = lit "[::1]:443" ∧
    netipParsePortText (lit "8080") = 8080 ∧
    netipZoneSplit (lit "fe80::1%eth0") = some (lit "fe80::1", lit "eth0") ∧
    netifMaskOnesM [255, 128] = 9 := by decide

end XDesign.Stdlib.PlatformNetSync
