/-
  XDesign.Stdlib.NetOsDebugMore
  -----------------------------
  Lean 4 contract models (Init only, no Mathlib) for uncovered pure
  helpers in six standard-library platform/debug modules:

  * `stdlib/platform/net/net.x` — host:port joining and address/zone text
    formatting, IPv4 loopback classification, and interface-local multicast
    containment;
  * `stdlib/platform/net/netip.x` — raw address unmapping, address:port and
    IPv4/IPv6 formatting (with zone and v4-in-v6 rendering), unspecified and
    loopback predicates, interface-local multicast implication, private
    classification preservation under unmap, global-unicast exclusion, and
    address comparison (bit-length, octet, and zone tie-break laws);
  * `stdlib/platform/net/netconn.x` — host:port parse composition, zero
    address fields, socket-info IP projection, TCP close state transition
    and shutdown read/write codes, and disconnected UDP remote-address
    fallback;
  * `stdlib/platform/os/osx.x` — seek constants, file-mode type bit
    composition (including the source `OSX_MODE_TYPE` omission quirk), iofs
    path validation, rooted-path closed/join/`.` branches, root close state,
    and unsupported chown error mapping;
  * `stdlib/platform/os/slog.x` — group attribute rendering, text/JSON
    handler attribute/group-prefix laws, LogValuer resolution steps, and
    default handler options;
  * `stdlib/ext/debug/dwarf.x` — DWARF attribute/tag/class string tables
    with fallback, safe ULEB/SLEB wrapper contracts, and path joining.

  Runtime effects (sockets, OS metadata, filesystem, process state, writers)
  are abstracted; see `formal/ProofLedgerNetOsDebugMore.md` for model
  conventions, source line references, and honest gaps.  Every proof uses
  core Lean tactics only; every proof is complete and kernel-checked.
-/

namespace XDesign.Stdlib.NetOsDebugMore

abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

def containsChar (c : Nat) : Str → Bool
  | [] => false
  | x :: xs => x == c || containsChar c xs

def allOf (p : Nat → Bool) : Str → Bool
  | [] => true
  | x :: xs => p x && allOf p xs

def natStrAux : Nat → Nat → Str
  | 0, n => [48 + n % 10]
  | f + 1, n =>
      if n < 10 then [48 + n]
      else natStrAux f (n / 10) ++ [48 + n % 10]

def natStr (n : Nat) : Str := natStrAux 20 n

def octetAt (bs : Str) (i : Nat) : Nat := (bs.getD i 0) % 256

theorem allOf_eq_true_iff (p : Nat → Bool) (s : Str) :
    allOf p s = true ↔ ∀ x ∈ s, p x = true := by
  induction s with
  | nil => simp [allOf]
  | cons a as ih =>
      simp [allOf, ih, Bool.and_eq_true]

-- net.x
def netJoinHostPort (host port : Str) : Str :=
  if containsChar 58 host then [91] ++ host ++ [93, 58] ++ port
  else host ++ [58] ++ port

theorem net_join_host_port_no_colon (host port : Str)
    (h : containsChar 58 host = false) :
    netJoinHostPort host port = host ++ 58 :: port := by
  unfold netJoinHostPort
  simp [h]

theorem net_join_host_port_colon (host port : Str)
    (h : containsChar 58 host = true) :
    netJoinHostPort host port = [91] ++ host ++ [93, 58] ++ port := by
  unfold netJoinHostPort
  simp [h]

theorem net_join_host_port_examples :
    netJoinHostPort (lit "::1") (lit "80") = lit "[::1]:80" ∧
    netJoinHostPort (lit "1.2.3.4") (lit "80") = lit "1.2.3.4:80" ∧
    netJoinHostPort [] (lit "0") = lit ":0" := by decide

def netUnixAddrNetwork (net : Str) : Str :=
  if net = [] then lit "unix" else net

def netIpAddrText (ipText zone : Str) : Str :=
  if zone = [] then ipText else ipText ++ [37] ++ zone

theorem net_ip_addr_text_zone (ipText zone : Str) (h : zone ≠ []) :
    netIpAddrText ipText zone = ipText ++ [37] ++ zone := by
  unfold netIpAddrText; simp [h]

def netTcpAddrStringM (ipText : Str) (port : Nat) : Str :=
  netJoinHostPort ipText (natStr port)

def netIpMulticastScopeByte (octets : Str) : Int :=
  if 2 ≤ octets.length then ((octetAt octets 1 % 16 : Nat) : Int) else -1

def loopbackOctets (bs : Str) : Bool :=
  if bs.length = 4 then (octetAt bs 0 == 127)
  else if bs.length = 16 then
    allOf (fun b => b == 0) (bs.take 15) && (octetAt bs 15 == 1)
  else false

theorem net_ip_loopback_v4_iff (bs : Str) (h : bs.length = 4) :
    loopbackOctets bs = true ↔ octetAt bs 0 = 127 := by
  unfold loopbackOctets
  simp [h]

def multicastOctets (bs : Str) : Bool :=
  if bs.length = 4 then
    decide (224 ≤ octetAt bs 0 ∧ octetAt bs 0 ≤ 239)
  else if bs.length = 16 then (octetAt bs 0 == 255)
  else false

def unspecifiedOctets (bs : Str) : Bool := allOf (fun b => b == 0) bs

def linkLocalUnicastOctets (bs : Str) : Bool :=
  if bs.length = 4 then
    (octetAt bs 0 == 169) && (octetAt bs 1 == 254)
  else if bs.length = 16 then
    (octetAt bs 0 == 254) && ((octetAt bs 1 &&& 192) == 128)
  else false

theorem bool_and_left {a b : Bool} (h : (a && b) = true) : a = true := by
  cases a <;> simp_all

theorem bool_and_right {a b : Bool} (h : (a && b) = true) : b = true := by
  cases b <;> simp_all

def interfaceLocalMulticast (isV4 : Bool) (bs : Str) : Bool :=
  if isV4 then
    bs.length = 4 && (octetAt bs 0 == 224) && (octetAt bs 1 == 0) && (octetAt bs 2 == 0)
  else multicastOctets bs && (netIpMulticastScopeByte bs == (1 : Int))

def linkLocalMulticast (isV4 : Bool) (bs : Str) : Bool :=
  if isV4 then
    bs.length = 4 && (octetAt bs 0 == 224) && (octetAt bs 1 == 0) && (octetAt bs 2 == 0)
  else multicastOctets bs && (netIpMulticastScopeByte bs == (2 : Int))

theorem net_ip_interface_local_multicast_implies_multicast (isV4 : Bool) (bs : Str)
    (h : interfaceLocalMulticast isV4 bs = true) : multicastOctets bs = true := by
  unfold interfaceLocalMulticast at h
  by_cases hv : isV4 = true
  · simp only [hv, ↓reduceIte] at h
    have h1 := bool_and_left h
    have h2 := bool_and_left h1
    have hlen : bs.length = 4 := of_decide_eq_true (bool_and_left h2)
    have h0 : octetAt bs 0 = 224 := beq_iff_eq.mp (bool_and_right h2)
    unfold multicastOctets
    simp [hlen, h0]
  · have hvf : isV4 = false := by cases isV4 <;> simp_all
    simp only [hvf] at h
    exact bool_and_left h

def globalUnicastModel (bs : Str) : Bool :=
  !(multicastOctets bs || unspecifiedOctets bs || loopbackOctets bs || linkLocalUnicastOctets bs)

def privateOctets (isV4 : Bool) (bs : Str) : Bool :=
  if isV4 then
    let a := octetAt bs 0
    let b := octetAt bs 1
    bs.length = 4 &&
      (decide (a = 10) || (decide (a = 172) && decide (16 ≤ b ∧ b ≤ 31)) ||
        (decide (a = 192) && decide (b = 168)))
  else
    bs.length = 16 && ((octetAt bs 0 &&& 254) == 252)

-- netip.x
structure RawM where
  valid : Bool
  is6 : Bool
  octets : Str
  zone : Str
  deriving DecidableEq

def rawInvalid : RawM := { valid := false, is6 := false, octets := [], zone := [] }

def isV4In6Raw (r : RawM) : Bool :=
  r.valid && r.is6 && allOf (fun b => b == 0) (r.octets.take 10) &&
    (octetAt r.octets 10 == 255) && (octetAt r.octets 11 == 255)

def tail4 (bs : Str) : Str :=
  [octetAt bs 12, octetAt bs 13, octetAt bs 14, octetAt bs 15]

def rawUnmap (r : RawM) : RawM :=
  if isV4In6Raw r then
    { valid := true, is6 := false, octets := tail4 r.octets, zone := [] }
  else r

theorem netip_unmap_idempotent (r : RawM) :
    rawUnmap (rawUnmap r) = rawUnmap r := by
  cases h : isV4In6Raw r with
  | false => simp [rawUnmap, h]
  | true =>
      have h' : isV4In6Raw { valid := true, is6 := false, octets := tail4 r.octets, zone := [] } = false := by
        simp [isV4In6Raw]
      simp [rawUnmap, h, h']

def netipHexChar (d : Nat) : Nat := if d < 10 then 48 + d else 87 + d

def netipHexGroup (v : Nat) : Str :=
  let d3 := (v / 4096) % 16
  let d2 := (v / 256) % 16
  let d1 := (v / 16) % 16
  let d0 := v % 16
  let s1 := if d3 ≠ 0 then [netipHexChar d3] else []
  let started1 := d3 ≠ 0
  let s2 := if d2 ≠ 0 ∨ started1 then [netipHexChar d2] else []
  let started2 := started1 ∨ d2 ≠ 0
  let s3 := if d1 ≠ 0 ∨ started2 then [netipHexChar d1] else []
  s1 ++ s2 ++ s3 ++ [netipHexChar d0]

def netipGroupsAux : Nat → Str → List Nat
  | 0, _ => []
  | n + 1, bs =>
      match bs with
      | a :: b :: rest => ((a % 256) * 256 + (b % 256)) :: netipGroupsAux n rest
      | _ => []

def netipGroups (bs : Str) : List Nat := netipGroupsAux 8 bs

def zeroRunAux (gs : List Nat) : Nat → Nat → Nat → Nat
  | 0, _, _ => 0
  | f + 1, idx, limit =>
      if idx >= limit then 0
      else if gs.getD idx 1 == 0 then 1 + zeroRunAux gs f (idx + 1) limit else 0

def bestRunAux (gs : List Nat) : Nat → Nat → Nat → Nat → Nat × Nat
  | 0, _, bestStart, bestLen => (bestStart, bestLen)
  | f + 1, idx, bestStart, bestLen =>
      if idx >= 8 then (bestStart, bestLen)
      else
        let len := zeroRunAux gs 8 idx 8
        if len > bestLen then bestRunAux gs f (idx + len) idx len
        else bestRunAux gs f (idx + 1) bestStart bestLen

def zerosList : Nat → Str
  | 0 => []
  | n + 1 => 0 :: zerosList n

def renderV6Aux (gs : List Nat) (bestStart bestLen : Nat) : Nat → Nat → Str
  | 0, _ => []
  | f + 1, idx =>
      if idx >= 8 then []
      else if bestLen >= 2 && idx = bestStart then
        [58, 58] ++ renderV6Aux gs bestStart bestLen f (idx + bestLen)
      else
        let sep := if idx > 0 && ¬ (bestLen >= 2 && idx = bestStart + bestLen) then [58] else []
        sep ++ netipHexGroup (gs.getD idx 0) ++
          renderV6Aux gs bestStart bestLen f (idx + 1)

def netipFormatV6Plain (bs : Str) : Str :=
  let gs := netipGroups bs
  let best := bestRunAux gs 8 0 0 0
  renderV6Aux gs best.1 best.2 16 0

def netipFormatV4Octets (bs : Str) : Str :=
  natStr (octetAt bs 0) ++ [46] ++ natStr (octetAt bs 1) ++ [46] ++
    natStr (octetAt bs 2) ++ [46] ++ natStr (octetAt bs 3)

def netipFormatRawM (r : RawM) : Str :=
  if !r.valid then lit "invalid IP"
  else if r.is6 then
    let base :=
      if isV4In6Raw r then lit "::ffff:" ++ netipFormatV4Octets (tail4 r.octets)
      else netipFormatV6Plain r.octets
    if r.zone ≠ [] then base ++ [37] ++ r.zone else base
  else netipFormatV4Octets r.octets

def netipAddrPortString (r : RawM) (port : Nat) : Str :=
  if !r.valid then lit "invalid AddrPort"
  else if !r.is6 then netipFormatRawM r ++ [58] ++ natStr port
  else [91] ++ netipFormatRawM r ++ [93, 58] ++ natStr port

theorem netip_addr_port_string_v4 (octets zone : Str) (port : Nat) :
    netipAddrPortString { valid := true, is6 := false, octets := octets, zone := zone } port =
      netipFormatRawM { valid := true, is6 := false, octets := octets, zone := zone } ++ [58] ++ natStr port := by
  unfold netipAddrPortString
  simp

theorem netip_addr_port_string_v6 (octets zone : Str) (port : Nat) :
    netipAddrPortString { valid := true, is6 := true, octets := octets, zone := zone } port =
      [91] ++ netipFormatRawM { valid := true, is6 := true, octets := octets, zone := zone } ++ [93, 58] ++ natStr port := by
  unfold netipAddrPortString
  simp

def v6LoopbackOctets : Str := zerosList 15 ++ [1]
def v4in6TestOctets : Str := zerosList 10 ++ [255, 255, 1, 2, 3, 4]

theorem netip_addr_port_string_examples :
    netipFormatRawM { valid := true, is6 := false, octets := [1, 2, 3, 4], zone := [] } =
      lit "1.2.3.4" ∧
    netipFormatRawM { valid := true, is6 := true, octets := v6LoopbackOctets, zone := [] } =
      lit "::1" ∧
    netipFormatRawM { valid := true, is6 := true, octets := zerosList 16, zone := [] } =
      lit "::" ∧
    netipFormatRawM { valid := true, is6 := true, octets := v6LoopbackOctets, zone := lit "eth0" } =
      lit "::1%eth0" ∧
    netipFormatRawM { valid := true, is6 := true, octets := v4in6TestOctets, zone := [] } =
      lit "::ffff:1.2.3.4" ∧
    netipAddrPortString { valid := true, is6 := false, octets := [1, 2, 3, 4], zone := [] } 80 =
      lit "1.2.3.4:80" ∧
    netipAddrPortString { valid := true, is6 := true, octets := v6LoopbackOctets, zone := [] } 443 =
      lit "[::1]:443" ∧
    netipAddrPortString { valid := true, is6 := true, octets := v6LoopbackOctets, zone := lit "eth0" } 0 =
      lit "[::1%eth0]:0" ∧
    netipAddrPortString { valid := false, is6 := true, octets := [], zone := [] } 0 =
      lit "invalid AddrPort" := by decide

def rawLoopback (r : RawM) : Bool :=
  if !r.valid then false
  else if !r.is6 then (octetAt r.octets 0 == 127)
  else allOf (fun b => b == 0) (r.octets.take 15) && (octetAt r.octets 15 == 1)

def rawUnspecified (r : RawM) : Bool :=
  if !r.valid then false
  else if r.zone ≠ [] then false
  else allOf (fun b => b == 0) r.octets

def rawMulticast (r : RawM) : Bool :=
  if !r.valid then false
  else if !r.is6 then
    let first := octetAt r.octets 0
    decide (224 ≤ first ∧ first ≤ 239)
  else (octetAt r.octets 0 == 255)

theorem netip_unspecified_iff (r : RawM) :
    rawUnspecified r = true ↔
      r.valid = true ∧ r.zone = [] ∧ ∀ b ∈ r.octets, b = 0 := by
  unfold rawUnspecified
  cases hv : r.valid <;> by_cases hz : r.zone = [] <;>
    simp_all [allOf_eq_true_iff, beq_iff_eq]

theorem netip_loopback_v6_iff (r : RawM) (hv : r.valid = true) (h6 : r.is6 = true) :
    rawLoopback r = true ↔
      allOf (fun b => b == 0) (r.octets.take 15) = true ∧ octetAt r.octets 15 = 1 := by
  unfold rawLoopback
  simp [hv, h6, Bool.and_eq_true, beq_iff_eq]

theorem bool_not_true {b : Bool} (h : (!b) = true) : b = false := by
  cases b <;> simp_all

def rawInterfaceLocalMulticast (r : RawM) : Bool :=
  if !r.valid then false
  else if !r.is6 then false
  else (octetAt r.octets 0 == 255) && (octetAt r.octets 1 == 1)

def rawLinkLocalMulticast (r : RawM) : Bool :=
  if !r.valid then false
  else if !r.is6 then
    (octetAt r.octets 0 == 224) && (octetAt r.octets 1 == 0) && (octetAt r.octets 2 == 0)
  else (octetAt r.octets 0 == 255) && (octetAt r.octets 1 == 2)

theorem netip_interface_local_multicast_implies_multicast (r : RawM)
    (h : rawInterfaceLocalMulticast r = true) : rawMulticast r = true := by
  unfold rawInterfaceLocalMulticast at h
  cases hv : r.valid with
  | false => simp [hv] at h
  | true =>
      cases h6 : r.is6 with
      | false => simp [hv, h6] at h
      | true =>
          simp only [hv, h6] at h
          have h0 : octetAt r.octets 0 = 255 := beq_iff_eq.mp (bool_and_left h)
          unfold rawMulticast
          simp [hv, h6, h0]

def rawPrivate (r : RawM) : Bool :=
  let rr := rawUnmap r
  if !rr.valid then false
  else if !rr.is6 then
    let a := octetAt rr.octets 0
    let b := octetAt rr.octets 1
    decide (a = 10 ∨ (a = 172 ∧ 16 ≤ b ∧ b ≤ 31) ∨ (a = 192 ∧ b = 168))
  else
    ((octetAt rr.octets 0 &&& 254) == 252)

theorem netip_private_unmap_invariant (r : RawM) :
    rawPrivate r = rawPrivate (rawUnmap r) := by
  unfold rawPrivate
  rw [netip_unmap_idempotent]

def v4in6Of (bs : Str) : Str := zerosList 10 ++ [255, 255] ++ bs

def rawLinkLocalUnicast (r : RawM) : Bool :=
  if !r.valid then false
  else if !r.is6 then
    (octetAt r.octets 0 == 169) && (octetAt r.octets 1 == 254)
  else (octetAt r.octets 0 == 254) && ((octetAt r.octets 1 &&& 192) == 128)

def rawGlobalUnicast (r : RawM) : Bool :=
  let rr := rawUnmap r
  if rr.valid then
    let v4ok :=
      if !rr.is6 then
        let a := octetAt rr.octets 0
        let b := octetAt rr.octets 1
        let c := octetAt rr.octets 2
        let d := octetAt rr.octets 3
        !(decide (a = 0 ∧ b = 0 ∧ c = 0 ∧ d = 0) ||
          decide (a = 255 ∧ b = 255 ∧ c = 255 ∧ d = 255))
      else true
    v4ok && !(rawUnspecified rr) && !(rawLoopback rr) && !(rawMulticast rr) &&
      !(rawLinkLocalUnicast rr)
  else false

theorem netip_global_unicast_excludes (r : RawM) (h : rawGlobalUnicast r = true) :
    rawUnspecified (rawUnmap r) = false ∧ rawLoopback (rawUnmap r) = false ∧
    rawMulticast (rawUnmap r) = false ∧ rawLinkLocalUnicast (rawUnmap r) = false := by
  unfold rawGlobalUnicast at h
  by_cases hv : (rawUnmap r).valid = true
  · simp only [hv, ↓reduceIte] at h
    have hA := bool_and_left h
    have hK := bool_not_true (bool_and_right h)
    have hB := bool_and_left hA
    have hM := bool_not_true (bool_and_right hA)
    have hC := bool_and_left hB
    have hL := bool_not_true (bool_and_right hB)
    have hU := bool_not_true (bool_and_right hC)
    exact ⟨hU, hL, hM, hK⟩
  · have hvf : (rawUnmap r).valid = false := by cases (rawUnmap r).valid <;> simp_all
    simp [hvf] at h

def lexCompareAux : Str → Str → Int
  | [], [] => 0
  | [], _ => -1
  | _, [] => 1
  | a :: as, b :: bs =>
      if a < b then -1 else if a > b then 1 else lexCompareAux as bs

def rawBitLen (r : RawM) : Nat :=
  if !r.valid then 0 else if r.is6 then 128 else 32

def netipAddrCompare (a b : RawM) : Int :=
  let la := rawBitLen a
  let lb := rawBitLen b
  if la < lb then -1
  else if la > lb then 1
  else if !a.valid then 0
  else
    let c := lexCompareAux a.octets b.octets
    if c ≠ 0 then c
    else if a.is6 then lexCompareAux a.zone b.zone
    else 0

theorem lexCompare_self (xs : Str) : lexCompareAux xs xs = 0 := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      unfold lexCompareAux
      have h1 : ¬ x < x := by omega
      simp [h1, ih]

theorem netip_addr_compare_v4_before_v6 (a b : RawM)
    (ha : a.valid = true) (ha6 : a.is6 = false)
    (hb : b.valid = true) (hb6 : b.is6 = true) :
    netipAddrCompare a b = -1 := by
  unfold netipAddrCompare rawBitLen
  simp [ha, ha6, hb, hb6]

theorem netip_addr_compare_v4_zone_ignored (a b : RawM)
    (ha : a.valid = true) (ha6 : a.is6 = false)
    (hb : b.valid = true) (hb6 : b.is6 = false)
    (hOct : a.octets = b.octets) :
    netipAddrCompare a b = 0 := by
  unfold netipAddrCompare rawBitLen
  have hc : lexCompareAux a.octets b.octets = 0 := by
    rw [hOct]; exact lexCompare_self b.octets
  simp [ha, ha6, hb, hb6, hc]

theorem netip_addr_compare_v6_zone (a b : RawM)
    (ha : a.valid = true) (ha6 : a.is6 = true)
    (hb : b.valid = true) (hb6 : b.is6 = true)
    (hOct : a.octets = b.octets) :
    netipAddrCompare a b = lexCompareAux a.zone b.zone := by
  unfold netipAddrCompare rawBitLen
  have hc : lexCompareAux a.octets b.octets = 0 := by
    rw [hOct]; exact lexCompare_self b.octets
  simp [ha, ha6, hb, hb6, hc]

-- netconn.x
inductive ErrKindM where
  | notFound | permissionDenied | alreadyExists | invalidInput | invalidData
  | outOfRange | unsupported | interrupted | wouldBlock | ioFailure
  | invalidState | other
  deriving DecidableEq

structure ErrM where
  kind : ErrKindM
  message : Str

def connClosedErr : ErrM :=
  { kind := ErrKindM.invalidState, message := lit "use of closed network connection" }

def parseHostPortM (split : Str → Option (Str × Str))
    (lookup : Str → Str → Option Nat) (netName address : Str) : Option (Str × Nat) :=
  if address = [] then none
  else
    match split address with
    | none => none
    | some (h, p) =>
        match lookup netName p with
        | none => none
        | some port => some (h, port)

theorem netconn_parse_host_port_success (split : Str → Option (Str × Str))
    (lookup : Str → Str → Option Nat) (netName address host portText : Str) (port : Nat)
    (hs : split address = some (host, portText))
    (hl : lookup netName portText = some port)
    (hne : address ≠ []) :
    parseHostPortM split lookup netName address = some (host, port) := by
  unfold parseHostPortM
  simp [hne, hs, hl]

structure AddrM where
  ipText : Str
  ipIs6 : Bool
  port : Nat
  zone : Str
  deriving DecidableEq

def zeroAddrM (family6 : Bool) : AddrM :=
  if family6 then { ipText := lit "::", ipIs6 := true, port := 0, zone := [] }
  else { ipText := lit "0.0.0.0", ipIs6 := false, port := 0, zone := [] }

theorem netconn_zero_addr_fields (family6 : Bool) :
    (zeroAddrM family6).port = 0 ∧ (zeroAddrM family6).zone = [] ∧
    ((family6 = true ∧ (zeroAddrM family6).ipText = lit "::" ∧
        (zeroAddrM family6).ipIs6 = true) ∨
      (family6 = false ∧ (zeroAddrM family6).ipText = lit "0.0.0.0" ∧
        (zeroAddrM family6).ipIs6 = false)) := by
  unfold zeroAddrM
  cases family6 <;> simp

structure SockInfoM where
  host : Str
  port : Nat
  familyCode : Nat

structure IpInfoM where
  text : Str
  is6 : Bool
  deriving DecidableEq

def ipFromInfoM (parse : Str → Option IpInfoM) (info : SockInfoM) : IpInfoM :=
  match parse info.host with
  | some ip => ip
  | none =>
      if info.familyCode = 2 then { text := info.host, is6 := false }
      else { text := info.host, is6 := true }

def tcpAddrFromInfoM (parse : Str → Option IpInfoM) (info : SockInfoM) : AddrM :=
  let ip := ipFromInfoM parse info
  { ipText := ip.text, ipIs6 := ip.is6, port := info.port, zone := [] }

theorem netconn_ip_from_info_parsed (parse : Str → Option IpInfoM) (info : SockInfoM)
    (ip : IpInfoM) (h : parse info.host = some ip) :
    ipFromInfoM parse info = ip := by
  unfold ipFromInfoM
  simp [h]

structure KeepAliveM where
  enable : Bool
  idle : Nat
  interval : Nat
  count : Nat
  deriving DecidableEq

def keepAliveNew : KeepAliveM :=
  { enable := false, idle := 0, interval := 0, count := 0 }

def keepAliveEnable (c : KeepAliveM) : Bool := c.enable
def keepAliveIdle (c : KeepAliveM) : Nat := c.idle
def keepAliveInterval (c : KeepAliveM) : Nat := c.interval
def keepAliveCount (c : KeepAliveM) : Nat := c.count

structure ConnStateM where
  fd : Nat
  closed : Bool
  deriving DecidableEq

def tcpCloseStep (conn : ConnStateM) (closeFd : Nat → Except ErrM Unit) :
    ConnStateM × Except ErrM Unit :=
  if conn.closed then (conn, Except.error connClosedErr)
  else ({ conn with closed := true }, closeFd conn.fd)

theorem netconn_tcp_close_twice (fd : Nat) (closeFd : Nat → Except ErrM Unit) :
    let s1 := tcpCloseStep { fd := fd, closed := false } closeFd
    let s2 := tcpCloseStep s1.1 closeFd
    s2.1.closed = true ∧ s2.2 = Except.error connClosedErr := by
  unfold tcpCloseStep
  simp

def tcpShutdownStep (conn : ConnStateM) (code : Nat)
    (shutdown : Nat → Nat → Except ErrM Unit) : Except ErrM Unit :=
  if conn.closed then Except.error connClosedErr
  else shutdown conn.fd code

theorem netconn_tcp_close_read_write_codes (fd : Nat)
    (shutdown : Nat → Nat → Except ErrM Unit) :
    tcpShutdownStep { fd := fd, closed := false } 0 shutdown = shutdown fd 0 ∧
    tcpShutdownStep { fd := fd, closed := false } 1 shutdown = shutdown fd 1 := by
  unfold tcpShutdownStep
  simp

structure UdpStateM where
  remote : AddrM
  connected : Bool
  networkName : Str

def udpRemoteAddrM (conn : UdpStateM) : AddrM :=
  if !conn.connected then zeroAddrM (containsChar 54 conn.networkName)
  else conn.remote

theorem netconn_udp_remote_disconnected (conn : UdpStateM) (h : conn.connected = false) :
    udpRemoteAddrM conn = zeroAddrM (containsChar 54 conn.networkName) := by
  unfold udpRemoteAddrM
  simp [h]

-- osx.x
def osxSeekSet : Nat := 0
def osxSeekCur : Nat := 1
def osxSeekEnd : Nat := 2

theorem osx_seek_constants :
    osxSeekSet = 0 ∧ osxSeekCur = 1 ∧ osxSeekEnd = 2 ∧
    osxSeekSet ≠ osxSeekCur ∧ osxSeekCur ≠ osxSeekEnd ∧ osxSeekSet ≠ osxSeekEnd := by
  unfold osxSeekSet osxSeekCur osxSeekEnd
  decide

def osxModeDir : Nat := 2147483648
def osxModeAppend : Nat := 1073741824
def osxModeExclusive : Nat := 536870912
def osxModeTemporary : Nat := 268435456
def osxModeSymlink : Nat := 134217728
def osxModeDevice : Nat := 67108864
def osxModeNamedPipe : Nat := 33554432
def osxModeSocket : Nat := 16777216
def osxModeSetuid : Nat := 8388608
def osxModeSetgid : Nat := 4194304
def osxModeCharDevice : Nat := 2097152
def osxModeSticky : Nat := 1048576
def osxModeIrregular : Nat := 524288
def osxModePerm : Nat := 511
def osxModeType : Nat := 2181038080

theorem osx_mode_type_bits :
    osxModeType = osxModeDir + osxModeNamedPipe ∧
    (osxModeType &&& osxModeDir) = osxModeDir ∧
    (osxModeType &&& osxModeNamedPipe) = osxModeNamedPipe ∧
    (osxModeType &&& osxModeSymlink) = 0 ∧
    (osxModeType &&& osxModeDevice) = 0 ∧
    (osxModeType &&& osxModeSocket) = 0 ∧
    (osxModeType &&& osxModeCharDevice) = 0 ∧
    (osxModeType &&& osxModeIrregular) = 0 ∧
    (osxModeType &&& osxModePerm) = 0 := by
  unfold osxModeType osxModeDir osxModeNamedPipe osxModeSymlink osxModeDevice
    osxModeSocket osxModeCharDevice osxModeIrregular osxModePerm
  decide

def osxORDONLY : Nat := 0
def osxOWRONLY : Nat := 1
def osxORDWR : Nat := 2
def osxOCREATE : Nat := 64
def osxOEXCL : Nat := 128
def osxOTRUNC : Nat := 512
def osxOAPPEND : Nat := 1024
def osxOSYNC : Nat := 4096

def splitOnCharAux (sep : Nat) : Str → Str → List Str
  | [], cur => [cur]
  | x :: xs, cur =>
      if x == sep then cur :: splitOnCharAux sep xs []
      else splitOnCharAux sep xs (cur ++ [x])

def splitOnChar (sep : Nat) (s : Str) : List Str := splitOnCharAux sep s []

def lastCharOptAux : Str → Option Nat
  | [] => none
  | x :: xs =>
      match lastCharOptAux xs with
      | some y => some y
      | none => some x

def lastCharOpt (s : Str) : Option Nat := lastCharOptAux s

def validPathParts : List Str → Bool
  | [] => true
  | p :: ps =>
      !(decide (p = [])) && !(decide (p = [46])) && !(decide (p = [46, 46])) &&
        validPathParts ps

def validPathM (name : Str) : Bool :=
  if name = [] then false
  else if name = [46] then true
  else if name.head? = some 47 then false
  else if lastCharOpt name = some 47 then false
  else validPathParts (splitOnChar 47 name)

theorem osx_valid_path_examples :
    validPathM [] = false ∧ validPathM [46] = true ∧
    validPathM (lit "a") = true ∧ validPathM (lit "a/b") = true ∧
    validPathM (lit "/a") = false ∧ validPathM (lit "a/") = false ∧
    validPathM (lit "a//b") = false ∧ validPathM (lit "a/../b") = false ∧
    validPathM (lit "a/./b") = false ∧ validPathM (lit "..") = false := by decide

structure RootM where
  name : Str
  closed : Bool

def closedRootPathErr : ErrM :=
  { kind := ErrKindM.invalidState, message := lit "osx.root_path: root is closed" }

def invalidPathErr (name : Str) : ErrM :=
  { kind := ErrKindM.invalidInput, message := lit "osx.root: invalid path " ++ name }

def osxRootPathM (root : RootM) (name sep : Str) : Except ErrM Str :=
  if root.closed then Except.error closedRootPathErr
  else if !validPathM name then Except.error (invalidPathErr name)
  else if name = [46] then Except.ok root.name
  else Except.ok (root.name ++ sep ++ name)

theorem osx_root_path_closed (root : RootM) (name sep : Str) (h : root.closed = true) :
    osxRootPathM root name sep = Except.error closedRootPathErr := by
  unfold osxRootPathM
  simp [h]

theorem osx_root_path_join (root : RootM) (name sep : Str) (h : root.closed = false)
    (hv : validPathM name = true) (hdot : name ≠ [46]) :
    osxRootPathM root name sep = Except.ok (root.name ++ sep ++ name) := by
  unfold osxRootPathM
  simp [h, hv, hdot]

def osxRootCloseErr : ErrM :=
  { kind := ErrKindM.invalidState, message := lit "osx.root_close: root is already closed" }

def rootCloseStep (root : RootM) : RootM × Except ErrM Unit :=
  if root.closed then (root, Except.error osxRootCloseErr)
  else ({ root with closed := true }, Except.ok ())

theorem osx_root_close_twice (name : Str) :
    let s1 := rootCloseStep { name := name, closed := false }
    let s2 := rootCloseStep s1.1
    s1.1.closed = true ∧ s1.2 = Except.ok () ∧ s2.1.closed = true ∧
    s2.2 = Except.error osxRootCloseErr := by
  unfold rootCloseStep
  simp

structure FoundProcessM where
  pid : Int
  available : Bool

def osxFindProcessM (currentPid pid : Int) : FoundProcessM × ErrM :=
  if pid = currentPid then
    ({ pid := pid, available := true }, { kind := ErrKindM.other, message := [] })
  else
    ({ pid := pid, available := false },
      { kind := ErrKindM.unsupported,
        message := lit "os: FindProcess requires a runtime process-open primitive" })

def osxChownErrM (target : Str) : ErrM :=
  { kind := ErrKindM.unsupported,
    message := lit "chown " ++ target ++ lit ": not supported on this platform" }

def osxLchownErrM (target : Str) : ErrM :=
  { kind := ErrKindM.unsupported,
    message := lit "lchown " ++ target ++ lit ": not supported on this platform" }

def osxFileChownErrM : ErrM :=
  { kind := ErrKindM.unsupported,
    message := lit "file.chown: not supported on this platform" }

theorem osx_chown_errors (target : Str) :
    (osxChownErrM target).kind = ErrKindM.unsupported ∧
    (osxLchownErrM target).kind = ErrKindM.unsupported ∧
    osxFileChownErrM.kind = ErrKindM.unsupported ∧
    (osxChownErrM target).message = lit "chown " ++ target ++ lit ": not supported on this platform" ∧
    osxFileChownErrM.message = lit "file.chown: not supported on this platform" := by
  unfold osxChownErrM osxLchownErrM osxFileChownErrM
  simp

-- slog.x
inductive SlogLevelM where
  | debug | info | warn | error
  deriving DecidableEq

structure SlogValueM where
  kind : Str
  text : Str
  ival : Int
  bval : Bool
  valuer : Option Nat
  deriving DecidableEq

structure SlogAttrM where
  key : Str
  value : SlogValueM
  deriving DecidableEq

def slogAttrStringM (a : SlogAttrM) : Str := a.key ++ [61] ++ a.value.text

def renderAttrList : List SlogAttrM → Str
  | [] => []
  | a :: rest =>
      match rest with
      | [] => slogAttrStringM a
      | _ => slogAttrStringM a ++ [32] ++ renderAttrList rest

def slogGroupValueM (attrs : List SlogAttrM) : SlogValueM :=
  { kind := lit "group", text := renderAttrList attrs, ival := 0, bval := false,
    valuer := none }

theorem slog_group_value_render (a b : SlogAttrM) :
    (slogGroupValueM [a]).text = slogAttrStringM a ∧
    (slogGroupValueM [a, b]).text = slogAttrStringM a ++ [32] ++ slogAttrStringM b ∧
    (slogGroupValueM [a, b]).kind = lit "group" := by
  simp [slogGroupValueM, renderAttrList, slogAttrStringM]

structure SlogHandlerM where
  writer : Nat
  level : SlogLevelM
  attrs : List SlogAttrM
  groupPrefix : Str
  deriving DecidableEq

def handlerWithAttrsM (h : SlogHandlerM) (attrs : List SlogAttrM) : SlogHandlerM :=
  { h with attrs := h.attrs ++ attrs }

def handlerWithGroupM (h : SlogHandlerM) (name : Str) : SlogHandlerM :=
  if name = [] then h
  else if h.groupPrefix = [] then { h with groupPrefix := name }
  else { h with groupPrefix := h.groupPrefix ++ [46] ++ name }

theorem slog_handler_with_attrs_append (h : SlogHandlerM) (attrs : List SlogAttrM) :
    (handlerWithAttrsM h attrs).writer = h.writer ∧
    (handlerWithAttrsM h attrs).level = h.level ∧
    (handlerWithAttrsM h attrs).groupPrefix = h.groupPrefix ∧
    (handlerWithAttrsM h attrs).attrs = h.attrs ++ attrs := by
  unfold handlerWithAttrsM
  simp

theorem slog_handler_with_group_prefix (h : SlogHandlerM) (name : Str) (hname : name ≠ []) :
    (handlerWithGroupM h name).groupPrefix =
        (if h.groupPrefix = [] then name else h.groupPrefix ++ [46] ++ name) ∧
    (handlerWithGroupM h name).attrs = h.attrs ∧
    (handlerWithGroupM h name).writer = h.writer ∧
    (handlerWithGroupM h name).level = h.level := by
  unfold handlerWithGroupM
  by_cases hp : h.groupPrefix = []
  · simp [hname, hp]
  · simp [hname, hp]

structure SlogMultiHandlerM where
  textHandlers : List SlogHandlerM
  jsonHandlers : List SlogHandlerM

def multiWithAttrsM (h : SlogMultiHandlerM) (attrs : List SlogAttrM) : SlogMultiHandlerM :=
  { textHandlers := h.textHandlers.map (fun x => handlerWithAttrsM x attrs),
    jsonHandlers := h.jsonHandlers.map (fun x => handlerWithAttrsM x attrs) }

def multiWithGroupM (h : SlogMultiHandlerM) (name : Str) : SlogMultiHandlerM :=
  { textHandlers := h.textHandlers.map (fun x => handlerWithGroupM x name),
    jsonHandlers := h.jsonHandlers.map (fun x => handlerWithGroupM x name) }

def slogValueResolveFuel (resolve : Nat → SlogValueM) : Nat → SlogValueM → SlogValueM
  | 0, v => v
  | f + 1, v =>
      match v.valuer with
      | none => v
      | some tag => slogValueResolveFuel resolve f (resolve tag)

def slogValueResolveM (resolve : Nat → SlogValueM) (v : SlogValueM) : SlogValueM :=
  slogValueResolveFuel resolve 10 v

theorem slogValueResolveFuel_no_valuer (resolve : Nat → SlogValueM) :
    ∀ (f : Nat) (v : SlogValueM), v.valuer = none →
      slogValueResolveFuel resolve f v = v := by
  intro f v h
  cases f with
  | zero => simp [slogValueResolveFuel]
  | succ f => simp [slogValueResolveFuel, h]

theorem slog_value_resolve_one_step (resolve : Nat → SlogValueM) (v w : SlogValueM)
    (tag : Nat) (hv : v.valuer = some tag) (hw : (resolve tag).valuer = none)
    (hres : resolve tag = w) : slogValueResolveM resolve v = w := by
  unfold slogValueResolveM
  have hstep : slogValueResolveFuel resolve 10 v =
      slogValueResolveFuel resolve 9 (resolve tag) := by
    simp [slogValueResolveFuel, hv]
  rw [hstep]
  rw [slogValueResolveFuel_no_valuer resolve 9 (resolve tag) hw, hres]

structure SlogHandlerOptionsM where
  addSource : Bool
  level : SlogLevelM
  replaceAttr : Option Nat

def slogHandlerOptionsDefaultM : SlogHandlerOptionsM :=
  { addSource := false, level := SlogLevelM.info, replaceAttr := none }

theorem slog_handler_options_default_fields :
    slogHandlerOptionsDefaultM.addSource = false ∧
    slogHandlerOptionsDefaultM.level = SlogLevelM.info ∧
    slogHandlerOptionsDefaultM.replaceAttr = none := by
  unfold slogHandlerOptionsDefaultM
  simp

structure SlogRecordM where
  level : SlogLevelM
  message : Str
  attrs : List SlogAttrM
  pc : Int
  hasTimestamp : Bool
  source : Option Str

def slogRecordWithSourceM (rec : SlogRecordM) (src : Str) : SlogRecordM :=
  { rec with source := some src }

-- dwarf.x
def dwarfAttrTable : List (Nat × Str) :=
  [
    (1, lit "AttrSibling"),
    (2, lit "AttrLocation"),
    (3, lit "AttrName"),
    (9, lit "AttrOrdering"),
    (11, lit "AttrByteSize"),
    (12, lit "AttrBitOffset"),
    (13, lit "AttrBitSize"),
    (16, lit "AttrStmtList"),
    (17, lit "AttrLowpc"),
    (18, lit "AttrHighpc"),
    (19, lit "AttrLanguage"),
    (21, lit "AttrDiscr"),
    (22, lit "AttrDiscrValue"),
    (23, lit "AttrVisibility"),
    (24, lit "AttrImport"),
    (25, lit "AttrStringLength"),
    (26, lit "AttrCommonRef"),
    (27, lit "AttrCompDir"),
    (28, lit "AttrConstValue"),
    (29, lit "AttrContainingType"),
    (30, lit "AttrDefaultValue"),
    (32, lit "AttrInline"),
    (33, lit "AttrIsOptional"),
    (34, lit "AttrLowerBound"),
    (37, lit "AttrProducer"),
    (39, lit "AttrPrototyped"),
    (42, lit "AttrReturnAddr"),
    (44, lit "AttrStartScope"),
    (46, lit "AttrStrideSize"),
    (47, lit "AttrUpperBound"),
    (49, lit "AttrAbstractOrigin"),
    (50, lit "AttrAccessibility"),
    (51, lit "AttrAddrClass"),
    (52, lit "AttrArtificial"),
    (53, lit "AttrBaseTypes"),
    (54, lit "AttrCalling"),
    (55, lit "AttrCount"),
    (56, lit "AttrDataMemberLoc"),
    (57, lit "AttrDeclColumn"),
    (58, lit "AttrDeclFile"),
    (59, lit "AttrDeclLine"),
    (60, lit "AttrDeclaration"),
    (61, lit "AttrDiscrList"),
    (62, lit "AttrEncoding"),
    (63, lit "AttrExternal"),
    (64, lit "AttrFrameBase"),
    (65, lit "AttrFriend"),
    (66, lit "AttrIdentifierCase"),
    (67, lit "AttrMacroInfo"),
    (68, lit "AttrNamelistItem"),
    (69, lit "AttrPriority"),
    (70, lit "AttrSegment"),
    (71, lit "AttrSpecification"),
    (72, lit "AttrStaticLink"),
    (73, lit "AttrType"),
    (74, lit "AttrUseLocation"),
    (75, lit "AttrVarParam"),
    (76, lit "AttrVirtuality"),
    (77, lit "AttrVtableElemLoc"),
    (78, lit "AttrAllocated"),
    (79, lit "AttrAssociated"),
    (80, lit "AttrDataLocation"),
    (81, lit "AttrStride"),
    (82, lit "AttrEntrypc"),
    (83, lit "AttrUseUTF8"),
    (84, lit "AttrExtension"),
    (85, lit "AttrRanges"),
    (86, lit "AttrTrampoline"),
    (87, lit "AttrCallColumn"),
    (88, lit "AttrCallFile"),
    (89, lit "AttrCallLine"),
    (90, lit "AttrDescription"),
    (91, lit "AttrBinaryScale"),
    (92, lit "AttrDecimalScale"),
    (93, lit "AttrSmall"),
    (94, lit "AttrDecimalSign"),
    (95, lit "AttrDigitCount"),
    (96, lit "AttrPictureString"),
    (97, lit "AttrMutable"),
    (98, lit "AttrThreadsScaled"),
    (99, lit "AttrExplicit"),
    (100, lit "AttrObjectPointer"),
    (101, lit "AttrEndianity"),
    (102, lit "AttrElemental"),
    (103, lit "AttrPure"),
    (104, lit "AttrRecursive"),
    (105, lit "AttrSignature"),
    (106, lit "AttrMainSubprogram"),
    (107, lit "AttrDataBitOffset"),
    (108, lit "AttrConstExpr"),
    (109, lit "AttrEnumClass"),
    (110, lit "AttrLinkageName"),
    (111, lit "AttrStringLengthBitSize"),
    (112, lit "AttrStringLengthByteSize"),
    (113, lit "AttrRank"),
    (114, lit "AttrStrOffsetsBase"),
    (115, lit "AttrAddrBase"),
    (116, lit "AttrRnglistsBase"),
    (118, lit "AttrDwoName"),
    (119, lit "AttrReference"),
    (120, lit "AttrRvalueReference"),
    (121, lit "AttrMacros"),
    (122, lit "AttrCallAllCalls"),
    (123, lit "AttrCallAllSourceCalls"),
    (124, lit "AttrCallAllTailCalls"),
    (125, lit "AttrCallReturnPC"),
    (126, lit "AttrCallValue"),
    (127, lit "AttrCallOrigin"),
    (128, lit "AttrCallParameter"),
    (129, lit "AttrCallPC"),
    (130, lit "AttrCallTailCall"),
    (131, lit "AttrCallTarget"),
    (132, lit "AttrCallTargetClobbered"),
    (133, lit "AttrCallDataLocation"),
    (134, lit "AttrCallDataValue"),
    (135, lit "AttrNoreturn"),
    (136, lit "AttrAlignment"),
    (137, lit "AttrExportSymbols"),
    (138, lit "AttrDeleted"),
    (139, lit "AttrDefaulted"),
    (140, lit "AttrLoclistsBase")
  ]

def dwarfTagTable : List (Nat × Str) :=
  [
    (1, lit "TagArrayType"),
    (2, lit "TagClassType"),
    (3, lit "TagEntryPoint"),
    (4, lit "TagEnumerationType"),
    (5, lit "TagFormalParameter"),
    (8, lit "TagImportedDeclaration"),
    (10, lit "TagLabel"),
    (11, lit "TagLexDwarfBlock"),
    (13, lit "TagMember"),
    (15, lit "TagPointerType"),
    (16, lit "TagReferenceType"),
    (17, lit "TagCompileUnit"),
    (18, lit "TagStringType"),
    (19, lit "TagStructType"),
    (21, lit "TagSubroutineType"),
    (22, lit "TagTypedef"),
    (23, lit "TagUnionType"),
    (24, lit "TagUnspecifiedParameters"),
    (25, lit "TagVariant"),
    (26, lit "TagCommonDwarfBlock"),
    (27, lit "TagCommonInclusion"),
    (28, lit "TagInheritance"),
    (29, lit "TagInlinedSubroutine"),
    (30, lit "TagModule"),
    (31, lit "TagPtrToMemberType"),
    (32, lit "TagSetType"),
    (33, lit "TagSubrangeType"),
    (34, lit "TagWithStmt"),
    (35, lit "TagAccessDeclaration"),
    (36, lit "TagBaseType"),
    (37, lit "TagCatchDwarfBlock"),
    (38, lit "TagConstType"),
    (39, lit "TagConstant"),
    (40, lit "TagEnumerator"),
    (41, lit "TagFileType"),
    (42, lit "TagFriend"),
    (43, lit "TagNamelist"),
    (44, lit "TagNamelistItem"),
    (45, lit "TagPackedType"),
    (46, lit "TagSubprogram"),
    (47, lit "TagTemplateTypeParameter"),
    (48, lit "TagTemplateValueParameter"),
    (49, lit "TagThrownType"),
    (50, lit "TagTryDwarfBlock"),
    (51, lit "TagVariantPart"),
    (52, lit "TagVariable"),
    (53, lit "TagVolatileType"),
    (54, lit "TagDwarfProcedure"),
    (55, lit "TagRestrictType"),
    (56, lit "TagInterfaceType"),
    (57, lit "TagNamespace"),
    (58, lit "TagImportedModule"),
    (59, lit "TagUnspecifiedType"),
    (60, lit "TagPartialUnit"),
    (61, lit "TagImportedUnit"),
    (62, lit "TagMutableType"),
    (63, lit "TagCondition"),
    (64, lit "TagSharedType"),
    (65, lit "TagTypeUnit"),
    (66, lit "TagRvalueReferenceType"),
    (67, lit "TagTemplateAlias"),
    (68, lit "TagCoarrayType"),
    (69, lit "TagGenericSubrange"),
    (70, lit "TagDynamicType"),
    (71, lit "TagAtomicType"),
    (72, lit "TagCallSite"),
    (73, lit "TagCallSiteParameter"),
    (74, lit "TagSkeletonUnit"),
    (75, lit "TagImmutableType")
  ]

def lookupNatStr : Nat → List (Nat × Str) → Option Str
  | _, [] => none
  | n, (k, v) :: rest => if n = k then some v else lookupNatStr n rest

def dwarfClassTable : List (Nat × Str) :=
  [(0, lit "ClassUnknown"), (2, lit "ClassBlock"), (4, lit "ClassExprLoc"),
   (6, lit "ClassLinePtr"), (8, lit "ClassMacPtr"), (10, lit "ClassReference"),
   (12, lit "ClassString"), (14, lit "ClassStringAlt"), (16, lit "ClassLocList"),
   (18, lit "ClassRngListsPtr")]

def dwarfAttrStringM (n : Nat) : Str :=
  match lookupNatStr n dwarfAttrTable with
  | some s => s
  | none => lit "Attr(" ++ natStr n ++ [41]

def dwarfTagStringM (n : Nat) : Str :=
  match lookupNatStr n dwarfTagTable with
  | some s => s
  | none => lit "Tag(" ++ natStr n ++ [41]

def dwarfClassStringM (n : Nat) : Str :=
  match lookupNatStr n dwarfClassTable with
  | some s => s
  | none => lit "Class(" ++ natStr n ++ [41]

theorem dwarf_attr_string_examples :
    dwarfAttrStringM 1 = lit "AttrSibling" ∧
    dwarfAttrStringM 2 = lit "AttrLocation" ∧
    dwarfAttrStringM 3 = lit "AttrName" ∧
    dwarfAttrStringM 11 = lit "AttrByteSize" ∧
    dwarfAttrStringM 17 = lit "AttrLowpc" ∧
    dwarfAttrStringM 18 = lit "AttrHighpc" ∧
    dwarfAttrStringM 49 = lit "AttrAbstractOrigin" ∧
    dwarfAttrStringM 73 = lit "AttrType" ∧
    dwarfAttrStringM 110 = lit "AttrLinkageName" ∧
    dwarfAttrStringM 140 = lit "AttrLoclistsBase" ∧
    dwarfAttrStringM 4 = lit "Attr(4)" ∧
    dwarfAttrStringM 141 = lit "Attr(141)" := by decide

theorem dwarf_tag_string_examples :
    dwarfTagStringM 1 = lit "TagArrayType" ∧
    dwarfTagStringM 2 = lit "TagClassType" ∧
    dwarfTagStringM 5 = lit "TagFormalParameter" ∧
    dwarfTagStringM 17 = lit "TagCompileUnit" ∧
    dwarfTagStringM 19 = lit "TagStructType" ∧
    dwarfTagStringM 36 = lit "TagBaseType" ∧
    dwarfTagStringM 46 = lit "TagSubprogram" ∧
    dwarfTagStringM 52 = lit "TagVariable" ∧
    dwarfTagStringM 75 = lit "TagImmutableType" ∧
    dwarfTagStringM 0 = lit "Tag(0)" ∧
    dwarfTagStringM 6 = lit "Tag(6)" ∧
    dwarfTagStringM 76 = lit "Tag(76)" := by decide

theorem dwarf_class_string_examples :
    dwarfClassStringM 0 = lit "ClassUnknown" ∧
    dwarfClassStringM 2 = lit "ClassBlock" ∧
    dwarfClassStringM 4 = lit "ClassExprLoc" ∧
    dwarfClassStringM 6 = lit "ClassLinePtr" ∧
    dwarfClassStringM 10 = lit "ClassReference" ∧
    dwarfClassStringM 12 = lit "ClassString" ∧
    dwarfClassStringM 14 = lit "ClassStringAlt" ∧
    dwarfClassStringM 16 = lit "ClassLocList" ∧
    dwarfClassStringM 18 = lit "ClassRngListsPtr" ∧
    dwarfClassStringM 1 = lit "Class(1)" ∧
    dwarfClassStringM 3 = lit "Class(3)" ∧
    dwarfClassStringM 20 = lit "Class(20)" := by decide

theorem dwarf_attr_string_fallback (n : Nat)
    (h : lookupNatStr n dwarfAttrTable = none) :
    dwarfAttrStringM n = lit "Attr(" ++ natStr n ++ [41] := by
  unfold dwarfAttrStringM
  simp [h]

structure DwarfLebM where
  value : Int
  next : Int
  deriving DecidableEq

def ulebSafeM (dec : Str → Int → Option DwarfLebM) (data : Str) (pos : Int) : DwarfLebM :=
  match dec data pos with
  | some l => l
  | none => { value := 0, next := -1 }

def slebSafeM (dec : Str → Int → Option DwarfLebM) (data : Str) (pos : Int) : DwarfLebM :=
  match dec data pos with
  | some l => l
  | none => { value := 0, next := -1 }

theorem dwarf_uleb_safe_ok (dec : Str → Int → Option DwarfLebM) (data : Str) (pos : Int)
    (l : DwarfLebM) (h : dec data pos = some l) :
    ulebSafeM dec data pos = l ∧ (ulebSafeM dec data pos).next = l.next := by
  unfold ulebSafeM
  simp [h]

theorem dwarf_sleb_safe_error (dec : Str → Int → Option DwarfLebM) (data : Str) (pos : Int)
    (h : dec data pos = none) :
    slebSafeM dec data pos = { value := 0, next := -1 } ∧
    (slebSafeM dec data pos).value = 0 ∧ (slebSafeM dec data pos).next = -1 := by
  unfold slebSafeM
  simp [h]

def dwarfDecodeErrMsgM (err name : Str) (offset : Nat) : Str :=
  err ++ lit " (" ++ name ++ lit " at offset " ++ natStr offset ++ lit ")"

def dwarfJoinPathM (directory name : Str) : Str :=
  if directory = [] ∨ name = [] then name
  else if name.head? = some 47 ∨ name.head? = some 92 then name
  else if lastCharOpt directory = some 47 then directory ++ name
  else directory ++ [47] ++ name

theorem dwarf_join_path_components (directory name : Str)
    (hd : directory ≠ []) (hn : name ≠ [])
    (habs : name.head? ≠ some 47 ∧ name.head? ≠ some 92) :
    dwarfJoinPathM directory name =
      (if lastCharOpt directory = some 47 then directory ++ name
       else directory ++ [47] ++ name) := by
  unfold dwarfJoinPathM
  have hnot : ¬ (directory = [] ∨ name = []) := by simp [hd, hn]
  have hnot2 : ¬ (name.head? = some 47 ∨ name.head? = some 92) := by
    intro h; rcases h with h | h
    · exact habs.1 h
    · exact habs.2 h
  simp [hnot, hnot2]


end XDesign.Stdlib.NetOsDebugMore
