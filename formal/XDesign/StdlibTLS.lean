/-
  XDesign.Stdlib.TLS
  ------------------
  Lean 4 models and machine-checked laws for the pure algorithmic core of
  X's TLS stack:

  * `stdlib/ext/tls/pkix.x`        (PKIX names, RDN conversion, CRL expiry helper)
  * `stdlib/ext/tls/x509.x`        (DER length/TLV/OID/integer/time, key usage,
                                    EKU, hostname matching, signature maps, errors)
  * `stdlib/ext/tls/tls.x`         (record framing, nonce, HKDF labels, key
                                    schedule, inner plaintext, handshake framing,
                                    CertificateVerify/Finished, time check)
  * `stdlib/ext/tls/tls_ech.x`     (ECH readers, config list framing, DNS name
                                    validation, extension wire struct, padding,
                                    raw extensions, accept confirmation)
  * `stdlib/ext/tls/tls_session.x`  (session state reader/writer, validation,
                                    resumption state, LRU session cache)
  * `stdlib/ext/tls/tls_quic.x`    (QUIC handshake message split, Encrypted
                                    Extensions, NewSessionTicket, event queue)

  Conventions
  * Bytes are `List Nat`; byte values are masked to 8 bits where the X source
    uses `& 255`.
  * `Option` models X `Result` where only success/failure matters.
  * Cryptographic primitives (SHA-256/HMAC/HKDF-Expand/AEAD/signature
    verification) are abstracted as parameters; only structural/algebraic laws
    are proved (see ProofLedgerTLS.md for explicit security assumptions).
  * No Mathlib, no `sorry`, no custom axioms.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.TLS

abbrev Bytes := List Nat

def bts (s : String) : Bytes := s.toList.map (fun c => c.toNat % 256)

def ByteList (bs : Bytes) : Prop := ∀ b ∈ bs, b < 256

-- ===========================================================================
-- 0. Byte / fixed-width big-endian encodings (shared by tls_session, tls, ech)
-- ===========================================================================

def u8b (v : Nat) : Bytes := [v % 256]

def dec8 : Bytes → Option (Nat × Bytes)
  | a :: r => some (a % 256, r)
  | [] => none

theorem dec8_append (v : Nat) (r : Bytes) (h : v < 256) :
    dec8 (u8b v ++ r) = some (v, r) := by
  unfold u8b
  simp only [List.singleton_append, dec8]
  have hv : v % 256 = v := Nat.mod_eq_of_lt h
  simp [hv]

def u16b (v : Nat) : Bytes := [(v / 256) % 256, v % 256]

def dec16 : Bytes → Option (Nat × Bytes)
  | a :: b :: r => some ((a % 256) * 256 + b % 256, r)
  | _ => none

theorem u16_val (v : Nat) (h : v < 65536) :
    (((v / 256) % 256) % 256) * 256 + (v % 256) % 256 = v := by
  have h1 : v / 256 < 256 := by omega
  have h2 : v % 256 < 256 := Nat.mod_lt v (by decide)
  have hm1 : ((v / 256) % 256) % 256 = (v / 256) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hm2 : (v % 256) % 256 = v % 256 := Nat.mod_eq_of_lt h2
  rw [hm1, hm2, Nat.mod_eq_of_lt h1]
  have hdm := Nat.div_add_mod v 256
  omega

theorem dec16_append (v : Nat) (r : Bytes) (h : v < 65536) :
    dec16 (u16b v ++ r) = some (v, r) := by
  unfold u16b dec16
  simp only [List.cons_append, List.nil_append]
  rw [u16_val v h]

theorem dec16_append_rest (a b : Nat) (r : Bytes) :
    dec16 (a :: b :: r) = some ((a % 256) * 256 + b % 256, r) := rfl

def u24b (v : Nat) : Bytes := [(v / 65536) % 256, (v / 256) % 256, v % 256]

def dec24 : Bytes → Option (Nat × Bytes)
  | a :: b :: c :: r => some ((a % 256) * 65536 + (b % 256) * 256 + c % 256, r)
  | _ => none

theorem u24_val (v : Nat) (h : v < 16777216) :
    (((v / 65536) % 256) % 256) * 65536 + ((((v / 256) % 256) % 256) * 256) +
      (v % 256) % 256 = v := by
  have h3 : v / 65536 < 256 := by omega
  have hb : v % 256 < 256 := Nat.mod_lt v (by decide)
  have ha : ((v / 65536) % 256) % 256 = (v / 65536) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb2 : ((v / 256) % 256) % 256 = (v / 256) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hc : (v % 256) % 256 = v % 256 := Nat.mod_eq_of_lt hb
  have hm : (v / 256) % 256 = (v % 65536) / 256 := by
    have hh := Nat.mod_mul_right_div_self v 256 256
    rw [show 256 * 256 = 65536 by decide] at hh
    exact hh.symm
  have hm2 : v % 256 = (v % 65536) % 256 := by
    have hh := Nat.mod_mod_of_dvd v (show 256 ∣ 65536 by decide)
    exact hh.symm
  rw [ha, hb2, hc, Nat.mod_eq_of_lt h3, hm, hm2]
  have hv := Nat.div_add_mod v 65536
  have hr := Nat.div_add_mod (v % 65536) 256
  omega

theorem dec24_append (v : Nat) (r : Bytes) (h : v < 16777216) :
    dec24 (u24b v ++ r) = some (v, r) := by
  unfold u24b dec24
  simp only [List.cons_append, List.nil_append]
  rw [u24_val v h]

def u32b (v : Nat) : Bytes := u16b (v / 65536) ++ u16b (v % 65536)

def dec32 (bs : Bytes) : Option (Nat × Bytes) :=
  match dec16 bs with
  | none => none
  | some (hi, r1) =>
      match dec16 r1 with
      | none => none
      | some (lo, r2) => some (hi * 65536 + lo, r2)

theorem dec32_append (v : Nat) (r : Bytes) (h : v < 4294967296) :
    dec32 (u32b v ++ r) = some (v, r) := by
  unfold u32b dec32
  rw [List.append_assoc]
  have hhi : v / 65536 < 65536 := by omega
  have hlo : v % 65536 < 65536 := Nat.mod_lt v (by decide)
  rw [dec16_append (v / 65536) (u16b (v % 65536) ++ r) hhi]
  simp only
  rw [dec16_append (v % 65536) r hlo]
  simp only
  refine congrArg (fun x => some (x, r)) ?_
  have hdm := Nat.div_add_mod v 65536
  rw [Nat.mul_comm (v / 65536) 65536]
  exact hdm

def u64b (v : Nat) : Bytes := u32b (v / 4294967296) ++ u32b (v % 4294967296)

def dec64 (bs : Bytes) : Option (Nat × Bytes) :=
  match dec32 bs with
  | none => none
  | some (hi, r1) =>
      match dec32 r1 with
      | none => none
      | some (lo, r2) => some (hi * 4294967296 + lo, r2)

theorem dec64_append (v : Nat) (r : Bytes) (h : v < 18446744073709551616) :
    dec64 (u64b v ++ r) = some (v, r) := by
  unfold u64b dec64
  rw [List.append_assoc]
  have hhi : v / 4294967296 < 4294967296 := by omega
  have hlo : v % 4294967296 < 4294967296 := Nat.mod_lt v (by decide)
  rw [dec32_append (v / 4294967296) (u32b (v % 4294967296) ++ r) hhi]
  simp only
  rw [dec32_append (v % 4294967296) r hlo]
  simp only
  refine congrArg (fun x => some (x, r)) ?_
  have hdm := Nat.div_add_mod v 4294967296
  rw [Nat.mul_comm (v / 4294967296) 4294967296]
  exact hdm

theorem u8b_length (v : Nat) : (u8b v).length = 1 := rfl
theorem u16b_length (v : Nat) : (u16b v).length = 2 := rfl
theorem u24b_length (v : Nat) : (u24b v).length = 3 := rfl
theorem u32b_length (v : Nat) : (u32b v).length = 4 := by
  unfold u32b
  simp [u16b, List.length_append]
theorem u64b_length (v : Nat) : (u64b v).length = 8 := by
  unfold u64b
  simp [u32b_length, List.length_append]

theorem u64b_zero : u64b 0 = [0, 0, 0, 0, 0, 0, 0, 0] := by decide

/-- Read a fixed number of leading bytes. -/
def readFixed : Nat → Bytes → Option (Bytes × Bytes)
  | 0, bs => some ([], bs)
  | Nat.succ n, [] => none
  | Nat.succ n, b :: bs =>
      match readFixed n bs with
      | none => none
      | some (xs, rest) => some (b :: xs, rest)

theorem readFixed_append : ∀ (xs rest : Bytes),
    readFixed xs.length (xs ++ rest) = some (xs, rest)
  | [], rest => by simp [readFixed]
  | b :: bs, rest => by
      have ih := readFixed_append bs rest
      simp [readFixed, ih]

theorem readFixed_none_of_lt : ∀ (n : Nat) (bs : Bytes),
    bs.length < n → readFixed n bs = none
  | 0, bs, h => by omega
  | Nat.succ n, [], h => by simp [readFixed]
  | Nat.succ n, b :: bs, h => by
      have hlt : bs.length < n := by simp at h; omega
      have ih := readFixed_none_of_lt n bs hlt
      simp [readFixed, ih]

theorem readFixed_some : ∀ (n : Nat) (bs xs rest : Bytes),
    readFixed n bs = some (xs, rest) → xs.length = n ∧ xs ++ rest = bs
  | 0, bs, xs, rest, h => by
      unfold readFixed at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      simp
  | Nat.succ n, [], xs, rest, h => by
      simp [readFixed] at h
  | Nat.succ n, b :: bs, xs, rest, h => by
      simp only [readFixed] at h
      cases hr : readFixed n bs with
      | none => rw [hr] at h; simp at h
      | some p =>
          rcases p with ⟨ys, rs⟩
          rw [hr] at h
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨rfl, rfl⟩
          have ih := readFixed_some n bs ys rs hr
          constructor
          · simp [ih.1]
          · simp [ih.2]

/-- Model of `tls_session_read_bytes` / `tls_ech_read_vec*` core:
    decode a length with `d`, then take that many bytes. -/
def readVecWith (d : Bytes → Option (Nat × Bytes)) (bs : Bytes) :
    Option (Bytes × Bytes) :=
  match d bs with
  | none => none
  | some (n, r) =>
      if r.length < n then none
      else some (r.take n, r.drop n)

theorem readVecWith_append (d : Bytes → Option (Nat × Bytes))
    (lenBytes payload rest : Bytes)
    (h : d (lenBytes ++ payload ++ rest) = some (payload.length, payload ++ rest)) :
    readVecWith d (lenBytes ++ payload ++ rest) = some (payload, rest) := by
  unfold readVecWith
  rw [h]
  simp only
  have hge : ¬ (payload ++ rest).length < payload.length := by
    simp [List.length_append]
  simp only [hge, ite_false]
  rw [List.take_left, List.drop_left]

theorem readVecWith_truncates (d : Bytes → Option (Nat × Bytes))
    (lenBytes payload : Bytes)
    (h : d (lenBytes ++ payload) = some (payload.length + 1, payload)) :
    readVecWith d (lenBytes ++ payload) = none := by
  unfold readVecWith
  rw [h]
  simp

def readVec8 : Bytes → Option (Bytes × Bytes) := readVecWith dec8
def readVec16 : Bytes → Option (Bytes × Bytes) := readVecWith dec16
def readVec24 : Bytes → Option (Bytes × Bytes) := readVecWith dec24

theorem readVec8_append (payload rest : Bytes) (h : payload.length < 256) :
    readVec8 (u8b payload.length ++ payload ++ rest) = some (payload, rest) :=
  readVecWith_append dec8 (u8b payload.length) payload rest
    (dec8_append payload.length (payload ++ rest) h)

theorem readVec16_append (payload rest : Bytes) (h : payload.length < 65536) :
    readVec16 (u16b payload.length ++ payload ++ rest) = some (payload, rest) :=
  readVecWith_append dec16 (u16b payload.length) payload rest
    (dec16_append payload.length (payload ++ rest) h)

theorem readVec24_append (payload rest : Bytes) (h : payload.length < 16777216) :
    readVec24 (u24b payload.length ++ payload ++ rest) = some (payload, rest) :=
  readVecWith_append dec24 (u24b payload.length) payload rest
    (dec24_append payload.length (payload ++ rest) h)

/-- Encode a list of byte blocks with u24 length prefixes. -/
def encBlocks24 : List Bytes → Bytes
  | [] => []
  | b :: bs => u24b b.length ++ b ++ encBlocks24 bs

theorem readFixed_one (a : Nat) (r : Bytes) :
    readFixed 1 (a :: r) = some ([a], r) := by
  have h := readFixed_append [a] r
  simpa using h

theorem readFixed_two (a b : Nat) (r : Bytes) :
    readFixed 2 (a :: b :: r) = some ([a, b], r) := by
  have h := readFixed_append [a, b] r
  simpa using h

theorem readFixed_three (a b c : Nat) (r : Bytes) :
    readFixed 3 (a :: b :: c :: r) = some ([a, b, c], r) := by
  have h := readFixed_append [a, b, c] r
  simpa using h

def parseBlocks24Fuel : Nat → Bytes → Option (List Bytes)
  | 0, [] => some []
  | 0, _ :: _ => none
  | Nat.succ _, [] => some []
  | Nat.succ fuel, bs =>
      match dec24 bs with
      | none => none
      | some (n, r) =>
          if r.length < n then none
          else
            match parseBlocks24Fuel fuel (r.drop n) with
            | none => none
            | some blocks => some (r.take n :: blocks)

def parseBlocks24 (bs : Bytes) : Option (List Bytes) :=
  parseBlocks24Fuel (bs.length + 1) bs

theorem parseBlocks24Fuel_enc : ∀ (blocks : List Bytes) (fuel : Nat),
    (∀ b ∈ blocks, b.length < 16777216) →
    (encBlocks24 blocks).length + 1 ≤ fuel →
    parseBlocks24Fuel fuel (encBlocks24 blocks) = some blocks := by
  intro blocks
  induction blocks with
  | nil =>
      intro fuel _ hf
      cases fuel with
      | zero => simp at hf
      | succ f => simp [encBlocks24, parseBlocks24Fuel]
  | cons b bs ih =>
      intro fuel hbound hf
      cases fuel with
      | zero => simp at hf
      | succ f =>
          have hb : b.length < 16777216 := hbound b (by simp)
          have hbound' : ∀ x ∈ bs, x.length < 16777216 := by
            intro x hx; exact hbound x (by simp [hx])
          rw [encBlocks24]
          have hdec := dec24_append b.length (b ++ encBlocks24 bs) hb
          show (match dec24 (u24b b.length ++ (b ++ encBlocks24 bs)) with
            | none => none
            | some (n, r) =>
                if r.length < n then none
                else match parseBlocks24Fuel f (r.drop n) with
                  | none => none
                  | some blocks => some (r.take n :: blocks)) = some (b :: bs)
          rw [hdec]
          have hge : ¬ (b ++ encBlocks24 bs).length < b.length := by
            simp [List.length_append]
          simp only [hge, ite_false]
          rw [List.take_left, List.drop_left]
          have hf' : (encBlocks24 bs).length + 1 ≤ f := by
            rw [encBlocks24] at hf
            rw [List.length_append, List.length_append] at hf
            have h3 : (u24b b.length).length = 3 := by simp [u24b]
            rw [h3] at hf
            omega
          rw [ih f hbound' hf']

theorem parseBlocks24_enc (blocks : List Bytes)
    (hbound : ∀ b ∈ blocks, b.length < 16777216) :
    parseBlocks24 (encBlocks24 blocks) = some blocks := by
  unfold parseBlocks24
  exact parseBlocks24Fuel_enc blocks ((encBlocks24 blocks).length + 1) hbound (by omega)

-- ===========================================================================
-- 1. `pokix.x` / `pkix.x`: names, RDN conversion, CRL expiry
-- ===========================================================================

section Pkix

def joinSep (sep : Bytes) : List Bytes → Bytes
  | [] => []
  | [x] => x
  | x :: y :: ys => x ++ sep ++ joinSep sep (y :: ys)

theorem joinSep_nil (sep : Bytes) : joinSep sep [] = [] := rfl
theorem joinSep_single (sep x : Bytes) : joinSep sep [x] = x := rfl

theorem joinSep_cons (sep x y : Bytes) (ys : List Bytes) :
    joinSep sep (x :: y :: ys) = x ++ sep ++ joinSep sep (y :: ys) := rfl

structure PkixName where
  commonName : Bytes := []
  country : Bytes := []
  locality : Bytes := []
  province : Bytes := []
  organization : Bytes := []
  organizationalUnit : Bytes := []
  serialNumber : Bytes := []
  streetAddress : Bytes := []
  postalCode : Bytes := []
  extraNames : List Bytes := []

def optLabel (label value : Bytes) : List Bytes :=
  if value = [] then [] else [label ++ value]

def pkixNameParts (n : PkixName) : List Bytes :=
  optLabel (bts "C=") n.country ++
  optLabel (bts "ST=") n.province ++
  optLabel (bts "L=") n.locality ++
  optLabel (bts "STREET=") n.streetAddress ++
  optLabel (bts "POSTALCODE=") n.postalCode ++
  optLabel (bts "O=") n.organization ++
  optLabel (bts "OU=") n.organizationalUnit ++
  optLabel (bts "CN=") n.commonName ++
  optLabel (bts "SERIALNUMBER=") n.serialNumber

def pkixNameString (n : PkixName) : Bytes :=
  joinSep (bts ",") (pkixNameParts n)

theorem pkixNameString_empty : pkixNameString {} = [] := by
  unfold pkixNameString pkixNameParts optLabel
  simp [joinSep]

theorem pkixNameString_country_cn :
    pkixNameString { country := bts "US", commonName := bts "x" } = bts "C=US,CN=x" := by
  decide

theorem pkixNameString_order :
    pkixNameString { country := [67], province := [80], locality := [76],
                     streetAddress := [83], postalCode := [90], organization := [79],
                     organizationalUnit := [85], commonName := [78], serialNumber := [73] } =
      bts "C=C,ST=P,L=L,STREET=S,POSTALCODE=Z,O=O,OU=U,CN=N,SERIALNUMBER=I" := by
  decide

/-- `pkix_attribute_list_to_rdn` (`pkix.x:122`). -/
def attListToRdn (attrs : List Bytes) : List (List Bytes) :=
  attrs.map (fun a => [a])

theorem attListToRdn_length (attrs : List Bytes) :
    (attListToRdn attrs).length = attrs.length := by
  unfold attListToRdn; simp

theorem attListToRdn_flatten (attrs : List Bytes) :
    (attListToRdn attrs).flatten = attrs := by
  unfold attListToRdn
  induction attrs with
  | nil => rfl
  | cons a as ih => simp [ih]

/-- Standard attributes emitted by `pkix_name_to_rdn_sequence`. -/
def standardAttrs (n : PkixName) : List Bytes :=
  (if n.country = [] then [] else [bts "2.5.4.6" ++ n.country]) ++
  (if n.province = [] then [] else [bts "2.5.4.8" ++ n.province]) ++
  (if n.locality = [] then [] else [bts "2.5.4.7" ++ n.locality]) ++
  (if n.streetAddress = [] then [] else [bts "2.5.4.9" ++ n.streetAddress]) ++
  (if n.postalCode = [] then [] else [bts "2.5.4.17" ++ n.postalCode]) ++
  (if n.organization = [] then [] else [bts "2.5.4.10" ++ n.organization]) ++
  (if n.organizationalUnit = [] then [] else [bts "2.5.4.11" ++ n.organizationalUnit]) ++
  (if n.commonName = [] then [] else [bts "2.5.4.3" ++ n.commonName]) ++
  (if n.serialNumber = [] then [] else [bts "2.5.4.5" ++ n.serialNumber])

theorem standardAttrs_extra_append (n : PkixName) :
    (standardAttrs n ++ n.extraNames).drop (standardAttrs n).length = n.extraNames := by
  rw [List.drop_left]

/-- `pkix_certificate_list_has_expired` (`pkix.x:211`), with ISO timestamp
    strings abstracted as optional unix times (lexicographic order on normalized
    UTC strings equals chronological order). -/
def effectiveNext (top : Option Nat) (tbs : Option Nat) : Option Nat :=
  match tbs with
  | some t => some t
  | none => top

def listExpired (next : Option Nat) (now : Nat) : Bool :=
  match next with
  | none => true
  | some t => now ≥ t

theorem effectiveNext_prefers_tbs (top : Option Nat) (t : Nat) :
    effectiveNext top (some t) = some t := rfl

theorem effectiveNext_fallback_top (t : Nat) :
    effectiveNext (some t) none = some t := rfl

theorem effectiveNext_none : effectiveNext none none = none := rfl

theorem listExpired_none (now : Nat) : listExpired none now = true := rfl

theorem listExpired_some (t now : Nat) :
    listExpired (some t) now = true ↔ now ≥ t := by
  unfold listExpired
  simp

theorem listExpired_boundary (t : Nat) (h : t > 0) :
    listExpired (some t) (t - 1) = false ∧ listExpired (some t) t = true := by
  unfold listExpired
  constructor <;> simp <;> omega

end Pkix

-- ===========================================================================
-- 2. `x509.x`: DER lengths, TLV parser, OID, INTEGER, key usage, EKU, names
-- ===========================================================================

section X509Der

/-- Number of base-256 bytes in the minimal big-endian encoding of `n`
    (at least one), matching the loop in `x509_der_length_bytes`. -/
def derLenCount (n : Nat) : Nat :=
  if n < 256 then 1 else 1 + derLenCount (n / 256)
termination_by n
decreasing_by omega

/-- Big-endian `k`-byte encoding of `n` (high bytes first), matching the
    long-form DER length loop. -/
def natToBE (n : Nat) : Nat → Bytes
  | 0 => []
  | k + 1 => natToBE (n / 256) k ++ [n % 256]

/-- `x509_der_length_bytes` (`x509.x:650` after the length fix): short form for
    lengths < 128, and a general long form with tag `128 ||| count` followed by
    the minimal big-endian length bytes.  The source loop is specialized here
    for the common 1-4 byte ranges; longer lengths use the same generic
    `derLenCount`/`natToBE` construction instead of truncating at 24 bits. -/
def derLenBytes (len : Nat) : Bytes :=
  if len < 128 then [len]
  else if len < 256 then [129, len]
  else if len < 65536 then [130, (len / 256) % 256, len % 256]
  else if len < 16777216 then [131, (len / 65536) % 256, (len / 256) % 256, len % 256]
  else if len < 4294967296 then [132] ++ u32b len
  else
    let count := derLenCount len
    (128 ||| count) :: natToBE len count

theorem derLenBytes_length_short (n : Nat) (h : n < 128) :
    (derLenBytes n).length = 1 := by
  unfold derLenBytes; simp [h]

theorem derLenBytes_length_256 (n : Nat) (h1 : 128 ≤ n) (h2 : n < 256) :
    (derLenBytes n).length = 2 := by
  unfold derLenBytes; simp [show ¬ n < 128 by omega, show n < 256 by omega]

theorem derLenBytes_length_64k (n : Nat) (h1 : 256 ≤ n) (h2 : n < 65536) :
    (derLenBytes n).length = 3 := by
  unfold derLenBytes; simp [show ¬ n < 128 by omega, show ¬ n < 256 by omega, show n < 65536 by omega]

theorem derLenBytes_length_large (n : Nat) (h1 : 65536 ≤ n) (h2 : n < 16777216) :
    (derLenBytes n).length = 4 := by
  unfold derLenBytes
  simp [show ¬ n < 128 by omega, show ¬ n < 256 by omega, show ¬ n < 65536 by omega,
    show n < 16777216 by omega]

theorem derLenBytes_length_2_24 (n : Nat) (h1 : 16777216 ≤ n) (h2 : n < 4294967296) :
    (derLenBytes n).length = 5 := by
  unfold derLenBytes
  have hnot1 : ¬ n < 128 := by omega
  have hnot2 : ¬ n < 256 := by omega
  have hnot3 : ¬ n < 65536 := by omega
  have hnot4 : ¬ n < 16777216 := by omega
  simp [hnot1, hnot2, hnot3, hnot4, h2, u32b, u16b]

theorem derLenBytes_2_24_example :
    derLenBytes 16777216 = [132, 1, 0, 0, 0] := by
  decide

theorem derLenBytes_2_32_minus_one_example :
    derLenBytes 4294967295 = [132, 255, 255, 255, 255] := by
  decide

theorem derLenBytes_2_24_not_truncated :
    derLenBytes 16777216 ≠ [131, 0, 0, 0] := by
  decide

def beValAux : Nat → Bytes → Nat
  | acc, [] => acc
  | acc, b :: bs => beValAux (acc * 256 + b % 256) bs

def beVal (bs : Bytes) : Nat := beValAux 0 bs

theorem beVal_single (a : Nat) : beVal [a] = a % 256 := by
  simp [beVal, beValAux]

theorem beVal_pair (a b : Nat) : beVal [a, b] = (a % 256) * 256 + b % 256 := by
  simp [beVal, beValAux]

theorem beVal_triple (a b c : Nat) :
    beVal [a, b, c] = ((a % 256) * 256 + b % 256) * 256 + c % 256 := by
  simp [beVal, beValAux]

/-- `x509_der_node` length field parser (`x509.x:416-438`). -/
def parseDerLen : Bytes → Option (Nat × Bytes)
  | [] => none
  | b :: r =>
      let bb := b % 256
      if bb < 128 then some (bb, r)
      else
        let n := bb % 128
        if n = 0 ∨ n > 4 then none
        else
          match readFixed n r with
          | none => none
          | some (ls, r2) => some (beVal ls, r2)

theorem parseDerLen_short_cons (n : Nat) (r : Bytes) (h : n < 128) :
    parseDerLen (n :: r) = some (n, r) := by
  unfold parseDerLen
  have hn256 : n % 256 = n := Nat.mod_eq_of_lt (by omega)
  simp [hn256, h]

theorem parseDerLen_long1_cons (n : Nat) (r : Bytes) (h : n < 256) :
    parseDerLen (129 :: n :: r) = some (n, r) := by
  unfold parseDerLen
  have h129 : (129 : Nat) % 256 = 129 := by decide
  have hn : n % 256 = n := Nat.mod_eq_of_lt h
  have hnot : ¬ (129 : Nat) < 128 := by decide
  simp only [h129, hnot, ite_false]
  have hmod : (129 : Nat) % 128 = 1 := by decide
  rw [hmod]
  simp only [show ¬ ((1 : Nat) = 0 ∨ (1 : Nat) > 4) by decide, ite_false]
  rw [readFixed_one n r]
  simp [beVal_single, hn]

theorem parseDerLen_derLenBytes_append (n : Nat) (r : Bytes) (h : n < 16777216) :
    parseDerLen (derLenBytes n ++ r) = some (n, r) := by
  unfold derLenBytes
  by_cases h1 : n < 128
  · simp only [h1, ite_true, List.singleton_append]
    exact parseDerLen_short_cons n r h1
  · by_cases h2 : n < 256
    · simp only [h1, h2, ite_false, ite_true]
      exact parseDerLen_long1_cons n r h2
    · by_cases h3 : n < 65536
      · simp only [h1, h2, h3, ite_false, ite_true]
        unfold parseDerLen
        have h130 : (130 : Nat) % 256 = 130 := by decide
        have h130r : (130 : Nat) % 128 = 2 := by decide
        have hnot : ¬ (130 : Nat) < 128 := by decide
        simp only [List.cons_append, List.nil_append, h130, h130r, hnot,
          show ¬ ((2 : Nat) = 0 ∨ (2 : Nat) > 4) by decide, ite_false]
        rw [readFixed_two ((n / 256) % 256) (n % 256) r]
        simp only [beVal_pair]
        have ha : ((n / 256) % 256) % 256 = (n / 256) % 256 :=
          Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
        have hb : (n % 256) % 256 = n % 256 := Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
        rw [ha, hb]
        have hval2 : ((n / 256) % 256) * 256 + n % 256 = n := by
          have hlt : n / 256 < 256 := by omega
          rw [Nat.mod_eq_of_lt hlt]
          have hdm := Nat.div_add_mod n 256
          omega
        rw [hval2]
      · simp only [h1, h2, h3, h, ite_false, ite_true]
        unfold parseDerLen
        have h131 : (131 : Nat) % 256 = 131 := by decide
        have h131r : (131 : Nat) % 128 = 3 := by decide
        have hnot : ¬ (131 : Nat) < 128 := by decide
        simp only [List.cons_append, List.nil_append, h131, h131r, hnot,
          show ¬ ((3 : Nat) = 0 ∨ (3 : Nat) > 4) by decide, ite_false]
        rw [readFixed_three ((n / 65536) % 256) ((n / 256) % 256) (n % 256) r]
        simp only [beVal_triple]
        have hshape : ((n / 65536) % 256 % 256 * 256 + (n / 256) % 256 % 256) * 256 + n % 256 % 256
            = (n / 65536) % 256 % 256 * 65536 + (n / 256) % 256 % 256 * 256 + n % 256 % 256 := by
          omega
        rw [hshape]
        exact congrArg (fun x => some (x, r)) (u24_val n h)

theorem parseDerLen_derLenBytes_append_2_24 (r : Bytes) :
    parseDerLen (derLenBytes 16777216 ++ r) = some (16777216, r) := by
  rw [derLenBytes_2_24_example]
  unfold parseDerLen
  have h132 : (132 : Nat) % 256 = 132 := by decide
  have hnot : ¬ (132 : Nat) < 128 := by decide
  have hmod : (132 : Nat) % 128 = 4 := by decide
  have hcount : ¬ ((4 : Nat) = 0 ∨ (4 : Nat) > 4) := by decide
  simp only [List.cons_append, List.nil_append, h132, hnot, hmod, hcount, ite_false]
  have hread : readFixed 4 (1 :: 0 :: 0 :: 0 :: r) = some ([1, 0, 0, 0], r) := by
    simpa using readFixed_append [1, 0, 0, 0] r
  rw [hread]
  have hval : beVal [1, 0, 0, 0] = 16777216 := by
    simp [beVal, beValAux]
  simp [hval]

theorem parseDerLen_rejects_count_zero (r : Bytes) :
    parseDerLen ([128] ++ r) = none := by
  unfold parseDerLen
  simp

theorem parseDerLen_rejects_count_over_four (r : Bytes) :
    parseDerLen ([133] ++ r) = none := by
  unfold parseDerLen
  simp

theorem parseDerLen_rejects_truncated :
    parseDerLen [130, 1] = none := by decide

-- DER node parser (single node prefix + remainder)
structure DerNode where
  tagClass : Nat
  constructed : Bool
  tag : Nat
  content : Bytes
  raw : Bytes
  total : Nat
  deriving DecidableEq

def parseHighTag (acc : Nat) : Bytes → Option (Nat × Bytes)
  | [] => none
  | b :: r =>
      let bb := b % 256
      let acc' := acc * 128 + bb % 128
      if bb < 128 then some (acc', r)
      else parseHighTag acc' r

def parseDerTag : Bytes → Option (Nat × Bool × Nat × Bytes)
  | [] => none
  | b :: r =>
      let first := b % 256
      let cls := first / 64
      let cons := (first / 32) % 2 = 1
      let low := first % 32
      if low = 31 then
        match parseHighTag 0 r with
        | none => none
        | some (tag, r2) => some (cls, cons, tag, r2)
      else some (cls, cons, low, r)

def parseDerNode (orig : Bytes) : Bytes → Option (DerNode × Bytes)
  | rest =>
      match parseDerTag rest with
      | none => none
      | some (cls, cons, tag, afterTag) =>
          match parseDerLen afterTag with
          | none => none
          | some (len, afterLen) =>
              match readFixed len afterLen with
              | none => none
              | some (content, afterContent) =>
                  let rawLen := orig.length - afterContent.length
                  some ({ tagClass := cls, constructed := cons, tag := tag,
                          content := content,
                          raw := orig.take rawLen,
                          total := rawLen }, afterContent)

def parseDerNode0 (bs : Bytes) : Option (DerNode × Bytes) :=
  parseDerNode bs bs

theorem parseDerNode0_nil : parseDerNode0 [] = none := by
  unfold parseDerNode0 parseDerNode; rfl

theorem parseDerNode0_rejects_bad_length (r : Bytes) :
    parseDerNode0 ([4, 128] ++ r) = none := by
  unfold parseDerNode0 parseDerNode parseDerTag parseDerLen
  simp

theorem parseDerNode0_rejects_truncated_content :
    parseDerNode0 [4, 5, 1, 2] = none := by
  decide

theorem parseDerNode0_accepts_simple :
    parseDerNode0 [4, 2, 1, 2, 9] =
      some ({ tagClass := 0, constructed := false, tag := 4,
              content := [1, 2], raw := [4, 2, 1, 2], total := 4 }, [9]) := by
  decide

-- OID encoding/decoding -----------------------------------------------------

def chunks7 (v : Nat) : List Nat :=
  if h : v < 128 then [v]
  else chunks7 (v / 128) ++ [v % 128]
termination_by v
decreasing_by omega

theorem chunks7_digits_lt (v : Nat) : ∀ d ∈ chunks7 v, d < 128 := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
      by_cases hv : v < 128
      · rw [chunks7.eq_def, dite_eq_left hv]; simp [hv]
      · rw [chunks7.eq_def, dite_eq_right hv]
        intro d hd
        rw [List.mem_append] at hd
        rcases hd with hd | hd
        · exact ih (v / 128) (by omega) d hd
        · simp only [List.mem_singleton] at hd
          subst hd
          exact Nat.mod_lt v (by decide)

theorem chunks7_nonempty (v : Nat) : chunks7 v ≠ [] := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
      by_cases hv : v < 128
      · rw [chunks7.eq_def, dite_eq_left hv]; simp
      · rw [chunks7.eq_def, dite_eq_right hv]
        intro h
        have hmem : [] = chunks7 (v / 128) ++ [v % 128] := h.symm
        simp at hmem

def markCont : List Nat → Bytes
  | [] => []
  | [x] => [x % 128]
  | x :: y :: ys => (128 + x % 128) :: markCont (y :: ys)

def base128Enc (v : Nat) : Bytes := markCont (chunks7 v)

def foldAcc : Nat → List Nat → Nat
  | acc, [] => acc
  | acc, d :: ds => foldAcc (acc * 128 + d) ds

theorem foldAcc_append (acc : Nat) (xs ys : List Nat) :
    foldAcc acc (xs ++ ys) = foldAcc (foldAcc acc xs) ys := by
  induction xs generalizing acc with
  | nil => simp [foldAcc]
  | cons x xs ih =>
      simp only [List.cons_append, foldAcc]
      exact ih (acc * 128 + x)

theorem foldAcc_chunks7 (v : Nat) : foldAcc 0 (chunks7 v) = v := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
      by_cases hv : v < 128
      · rw [chunks7.eq_def, dite_eq_left hv]; simp [foldAcc]
      · rw [chunks7.eq_def, dite_eq_right hv]
        rw [foldAcc_append, ih (v / 128) (by omega)]
        simp [foldAcc]
        have hdm := Nat.div_add_mod v 128
        omega

def parseBase128One : Nat → Bytes → Option (Nat × Bytes)
  | _, [] => none
  | acc, b :: r =>
      let bb := b % 256
      let acc' := acc * 128 + bb % 128
      if bb < 128 then some (acc', r)
      else parseBase128One acc' r

theorem parseBase128One_enc : ∀ (ds : List Nat) (acc : Nat) (r : Bytes),
    (∀ d ∈ ds, d < 128) → ds ≠ [] →
    parseBase128One acc (markCont ds ++ r) = some (foldAcc acc ds, r)
  | [], acc, r, _, hne => by contradiction
  | [d], acc, r, hlt, _ => by
      have hd : d < 128 := hlt d (by simp)
      unfold markCont parseBase128One foldAcc
      simp only [List.singleton_append]
      have hd128 : d % 128 = d := Nat.mod_eq_of_lt hd
      have hd256 : d % 256 = d := Nat.mod_eq_of_lt (by omega)
      simp only [hd128, hd256, hd, ite_true]
      rfl
  | d :: e :: es, acc, r, hlt, _ => by
      have hd : d < 128 := hlt d (by simp)
      have hrest : ∀ x ∈ (e :: es), x < 128 := by
        intro x hx; exact hlt x (by simp [hx])
      have ih := parseBase128One_enc (e :: es) (acc * 128 + d) r hrest (by simp)
      have hdmod : d % 128 = d := Nat.mod_eq_of_lt hd
      unfold markCont parseBase128One foldAcc
      simp only [List.cons_append, hdmod]
      have hbyte256 : (128 + d) % 256 = 128 + d := Nat.mod_eq_of_lt (by omega)
      have hbyte128 : (128 + d) % 128 = d := by
        rw [Nat.add_comm 128 d, Nat.add_mod_right, hdmod]
      simp only [hbyte256, hbyte128]
      simp only [show ¬ (128 + d < 128) by omega, ite_false]
      exact ih

theorem parseBase128One_base128Enc (v : Nat) (r : Bytes) :
    parseBase128One 0 (base128Enc v ++ r) = some (v, r) := by
  unfold base128Enc
  rw [parseBase128One_enc (chunks7 v) 0 r (chunks7_digits_lt v) (chunks7_nonempty v)]
  rw [foldAcc_chunks7]

def parseBase128sFuel : Nat → Bytes → Option (List Nat)
  | 0, [] => some []
  | 0, _ :: _ => none
  | Nat.succ _, [] => some []
  | Nat.succ fuel, bs =>
      match parseBase128One 0 bs with
      | none => none
      | some (v, r) =>
          match parseBase128sFuel fuel r with
          | none => none
          | some vs => some (v :: vs)

def parseBase128s (bs : Bytes) : Option (List Nat) :=
  parseBase128sFuel (bs.length + 1) bs

theorem markCont_length_pos (ds : List Nat) (h : ds ≠ []) : 0 < (markCont ds).length := by
  cases ds with
  | nil => contradiction
  | cons x xs =>
      cases xs with
      | nil => simp [markCont]
      | cons y ys => simp [markCont]

theorem base128Enc_length_pos (v : Nat) : 0 < (base128Enc v).length :=
  markCont_length_pos (chunks7 v) (chunks7_nonempty v)

theorem base128Enc_exists_cons (v : Nat) : ∃ x xs, base128Enc v = x :: xs := by
  have h := base128Enc_length_pos v
  cases hb : base128Enc v with
  | nil => simp [hb] at h
  | cons x xs => exact ⟨x, xs, rfl⟩

theorem parseBase128sFuel_succ_cons (f : Nat) (x : Nat) (xs : Bytes) :
    parseBase128sFuel (f + 1) (x :: xs) =
      match parseBase128One 0 (x :: xs) with
      | none => none
      | some (v, r) =>
          match parseBase128sFuel f r with
          | none => none
          | some vs => some (v :: vs) := by
  rfl

theorem parseBase128sFuel_flatMap : ∀ (arcs : List Nat) (fuel : Nat),
    (arcs.flatMap base128Enc).length + 1 ≤ fuel →
    parseBase128sFuel fuel (arcs.flatMap base128Enc) = some arcs := by
  intro arcs
  induction arcs with
  | nil =>
      intro fuel hf
      cases fuel with
      | zero => simp at hf
      | succ f => simp [parseBase128sFuel]
  | cons a as ih =>
      intro fuel hf
      cases fuel with
      | zero => simp at hf
      | succ f =>
          have hf' : (as.flatMap base128Enc).length + 1 ≤ f := by
            simp only [List.flatMap_cons, List.length_append] at hf
            have hpos := base128Enc_length_pos a
            omega
          rcases base128Enc_exists_cons a with ⟨x, xs, hx⟩
          have hinput : base128Enc a ++ as.flatMap base128Enc
              = x :: (xs ++ as.flatMap base128Enc) := by
            rw [hx]; rfl
          have hback : x :: (xs ++ as.flatMap base128Enc)
              = base128Enc a ++ as.flatMap base128Enc := by
            rw [hx]; rfl
          rw [List.flatMap_cons, hinput, parseBase128sFuel_succ_cons]
          rw [hback, parseBase128One_base128Enc a (as.flatMap base128Enc)]
          simp only
          rw [ih f hf']

theorem parseBase128s_flatMap (arcs : List Nat) :
    parseBase128s (arcs.flatMap base128Enc) = some arcs := by
  unfold parseBase128s
  exact parseBase128sFuel_flatMap arcs _ (by omega)

def oidEncFirst (first : Nat) : Bytes :=
  base128Enc first

def oidEncContent (arcs : List Nat) : Bytes :=
  match arcs with
  | a :: b :: rest => oidEncFirst (a * 40 + b) ++ rest.flatMap base128Enc
  | _ => []

def oidDecContent (bs : Bytes) : Option (List Nat) :=
  match parseBase128One 0 bs with
  | none => none
  | some (first, r) =>
      let p0 := if first < 40 then 0 else if first < 80 then 1 else 2
      let p1 := first - p0 * 40
      match parseBase128s r with
      | none => none
      | some rest => some (p0 :: p1 :: rest)

/-- The first OID subidentifier is a complete base-128 value (not a single
    byte), so valid arcs roundtrip for combined values ≥ 128 and ≥ 16384. -/
theorem oidDecContent_oidEncContent (a b : Nat) (rest : List Nat)
    (ha : a ≤ 2) (hvalid : a < 2 → b < 40) :
    oidDecContent (oidEncContent (a :: b :: rest)) = some (a :: b :: rest) := by
  unfold oidEncContent oidEncFirst
  have hp0eq : (if a * 40 + b < 40 then 0 else if a * 40 + b < 80 then 1 else 2) = a := by
    by_cases ha0 : a = 0
    · subst a
      have hb : b < 40 := hvalid (by omega)
      have hlt : 0 * 40 + b < 40 := by omega
      rw [if_pos hlt]
    · by_cases ha1 : a = 1
      · subst a
        have hb : b < 40 := hvalid (by omega)
        have hlt1 : ¬ (1 * 40 + b < 40) := by omega
        have hlt2 : 1 * 40 + b < 80 := by omega
        rw [if_neg hlt1, if_pos hlt2]
      · have ha2 : a = 2 := by omega
        subst a
        have hlt1 : ¬ (2 * 40 + b < 40) := by omega
        have hlt2 : ¬ (2 * 40 + b < 80) := by omega
        rw [if_neg hlt1, if_neg hlt2]
  have hp1 : a * 40 + b - a * 40 = b := by omega
  unfold oidDecContent
  rw [parseBase128One_base128Enc (a * 40 + b) (rest.flatMap base128Enc)]
  dsimp only
  simp only [hp0eq, hp1]
  rw [parseBase128s_flatMap]

theorem oidDecContent_2_999_roundtrip :
    oidDecContent (oidEncContent [2, 999]) = some [2, 999] := by
  have h := oidDecContent_oidEncContent 2 999 [] (by decide) (by decide)
  simpa using h

theorem chunks7_1079 : chunks7 1079 = [8, 55] := by
  rw [chunks7.eq_def]
  have h1 : ¬ 1079 < 128 := by decide
  rw [dite_eq_right h1]
  have hdiv : 1079 / 128 = 8 := by decide
  have hmod : 1079 % 128 = 55 := by decide
  rw [hdiv, hmod]
  have hc8 : chunks7 8 = [8] := by
    rw [chunks7.eq_def, dite_eq_left (by decide : 8 < 128)]
  rw [hc8]
  rfl

theorem oidEncContent_2_999_bytes :
    oidEncContent [2, 999] = [136, 55] := by
  unfold oidEncContent oidEncFirst
  dsimp only
  have h1079 : 2 * 40 + 999 = 1079 := by decide
  rw [h1079]
  unfold base128Enc
  rw [chunks7_1079]
  rfl

theorem oidDecContent_2_16384_roundtrip :
    oidDecContent (oidEncContent [2, 16384]) = some [2, 16384] := by
  have h := oidDecContent_oidEncContent 2 16384 [] (by decide) (by decide)
  simpa using h

theorem chunks7_16464 : chunks7 16464 = [1, 0, 80] := by
  rw [chunks7.eq_def]
  have h1 : ¬ 16464 < 128 := by decide
  rw [dite_eq_right h1]
  have hdiv : 16464 / 128 = 128 := by decide
  have hmod : 16464 % 128 = 80 := by decide
  rw [hdiv, hmod]
  have hc128 : chunks7 128 = [1, 0] := by
    rw [chunks7.eq_def]
    have hnot : ¬ 128 < 128 := by omega
    rw [dite_eq_right hnot]
    have hd1 : 128 / 128 = 1 := by decide
    have hm1 : 128 % 128 = 0 := by decide
    rw [hd1, hm1]
    have hc1 : chunks7 1 = [1] := by
      rw [chunks7.eq_def, dite_eq_left (by decide : 1 < 128)]
    rw [hc1]
    rfl
  rw [hc128]
  rfl

theorem oidEncContent_2_16384_bytes :
    oidEncContent [2, 16384] = [129, 128, 80] := by
  unfold oidEncContent oidEncFirst
  dsimp only
  have h16464 : 2 * 40 + 16384 = 16464 := by decide
  rw [h16464]
  unfold base128Enc
  rw [chunks7_16464]
  rfl

theorem oidDecContent_empty : oidDecContent [] = none := rfl

theorem oidDecContent_truncated :
    oidDecContent [42, 128] = none := by
  decide

/-- `x509_oid_new` (`x509.x:3043`) core validation: parse dotted decimal arcs. -/
def decimalVal (bs : Bytes) : Nat :=
  bs.foldl (fun acc c => if 48 ≤ c ∧ c ≤ 57 then acc * 10 + (c - 48) else acc) 0

def oidArcsWellFormed (parts : List Nat) : Bool :=
  match parts with
  | a :: b :: _ => decide (a ≤ 2) && (decide (a = 2) || decide (b < 40)) && decide (parts.length ≥ 2)
  | _ => false

def oidFromArcs (parts : List Nat) : Option (List Nat) :=
  if oidArcsWellFormed parts then some parts else none

theorem oidFromArcs_rejects_single (a : Nat) : oidFromArcs [a] = none := by
  unfold oidFromArcs oidArcsWellFormed; simp

theorem oidFromArcs_rejects_bad_first (a b : Nat) (ha : a > 2) :
    oidFromArcs (a :: b :: []) = none := by
  unfold oidFromArcs oidArcsWellFormed
  have : ¬ (a ≤ 2) := by omega
  simp [this]

theorem oidFromArcs_rejects_large_second (b : Nat) (h : 40 ≤ b) :
    oidFromArcs [1, b] = none := by
  unfold oidFromArcs oidArcsWellFormed
  have hb : ¬ b < 40 := by omega
  simp [hb]

theorem oidFromArcs_accepts_valid :
    oidFromArcs [2, 999] = some [2, 999] ∧ oidFromArcs [1, 2, 840] = some [1, 2, 840] := by
  decide

-- DER positive INTEGER encoding (big-endian magnitude + sign pad) -------------

def beBytes (n : Nat) : Bytes :=
  if h : n < 256 then [n]
  else beBytes (n / 256) ++ [n % 256]
termination_by n
decreasing_by omega

theorem beBytes_head_lt_256 (n : Nat) : ∀ b ∈ beBytes n, b < 256 := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
      by_cases hn : n < 256
      · rw [beBytes.eq_def, dite_eq_left hn]; simp [hn]
      · rw [beBytes.eq_def, dite_eq_right hn]
        intro b hb
        rw [List.mem_append] at hb
        rcases hb with hb | hb
        · exact ih (n / 256) (by omega) b hb
        · simp only [List.mem_singleton] at hb
          subst hb
          exact Nat.mod_lt n (by decide)

theorem beBytes_nonempty (n : Nat) : beBytes n ≠ [] := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
      by_cases hn : n < 256
      · rw [beBytes.eq_def, dite_eq_left hn]; simp
      · rw [beBytes.eq_def, dite_eq_right hn]
        intro h
        simp at h

theorem beBytes_head_ne_zero (n : Nat) (h : n > 0) :
    (beBytes n).headD 0 ≠ 0 := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
      by_cases hn : n < 256
      · rw [beBytes.eq_def, dite_eq_left hn]; simp; omega
      · rw [beBytes.eq_def, dite_eq_right hn]
        have hne : beBytes (n / 256) ≠ [] := beBytes_nonempty (n / 256)
        cases hb : beBytes (n / 256) with
        | nil => exact absurd hb hne
        | cons x xs =>
            simp only [List.cons_append, List.headD_cons]
            have hx : x ≠ 0 := by
              have := ih (n / 256) (by omega) (by omega)
              simpa [hb] using this
            exact hx

theorem beValAux_append (acc : Nat) (xs ys : Bytes) :
    beValAux acc (xs ++ ys) = beValAux (beValAux acc xs) ys := by
  induction xs generalizing acc with
  | nil => simp [beValAux]
  | cons x xs ih =>
      simp only [List.cons_append, beValAux]
      exact ih (acc * 256 + x % 256)

theorem beVal_beBytes (n : Nat) : beVal (beBytes n) = n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
      by_cases hn : n < 256
      · rw [beBytes.eq_def, dite_eq_left hn]
        simp [beVal, beValAux, Nat.mod_eq_of_lt hn]
      · rw [beBytes.eq_def, dite_eq_right hn]
        unfold beVal
        rw [beValAux_append]
        rw [show beValAux 0 (beBytes (n / 256)) = n / 256 from ih (n / 256) (by omega)]
        simp [beValAux]
        exact Nat.div_add_mod' n 256

def intContent (n : Nat) : Bytes :=
  let bs := beBytes n
  if (bs.headD 0) ≥ 128 then 0 :: bs else bs

theorem beBytes_zero : beBytes 0 = [0] := by
  rw [beBytes.eq_def, dite_eq_left (by decide : 0 < 256)]

theorem intContent_zero : intContent 0 = [0] := by
  unfold intContent
  rw [beBytes_zero]
  rfl

theorem intContent_nonempty (n : Nat) : intContent n ≠ [] := by
  cases hb : beBytes n with
  | nil => exact absurd hb (beBytes_nonempty n)
  | cons x xs =>
      unfold intContent
      rw [hb]
      by_cases h : x ≥ 128 <;> simp [h]

theorem intContent_head_lt_128 (n : Nat) : (intContent n).headD 0 < 128 := by
  cases hb : beBytes n with
  | nil => unfold intContent; rw [hb]; simp
  | cons x xs =>
      unfold intContent
      rw [hb]
      by_cases h : x ≥ 128
      · simp [h]
      · simp [h]; omega

def stripLeadingZero : Bytes → Bytes
  | 0 :: rest => if rest = [] then [0] else rest
  | bs => bs

theorem stripLeadingZero_cons_zero_nonempty (xs : Bytes) (h : xs ≠ []) :
    stripLeadingZero (0 :: xs) = xs := by
  unfold stripLeadingZero
  simp [h]

theorem stripLeadingZero_id_of_head_ne_zero (bs : Bytes) (h : (bs.headD 0) ≠ 0) :
    stripLeadingZero bs = bs := by
  cases bs with
  | nil => rfl
  | cons b rest =>
      simp only [stripLeadingZero]
      have hb : b ≠ 0 := by simpa using h
      cases b with
      | zero => contradiction
      | succ b' => rfl

theorem intContent_decodes (n : Nat) :
    beVal (stripLeadingZero (intContent n)) = n := by
  by_cases hn : n = 0
  · subst n
    rw [intContent_zero]
    decide
  · have hpos : n > 0 := by omega
    unfold intContent
    by_cases hh : (beBytes n).headD 0 ≥ 128
    · simp only [hh, ite_true]
      rw [stripLeadingZero_cons_zero_nonempty (beBytes n) (beBytes_nonempty n)]
      exact beVal_beBytes n
    · simp only [hh, ite_false]
      have hne : (beBytes n).headD 0 ≠ 0 := beBytes_head_ne_zero n hpos
      rw [stripLeadingZero_id_of_head_ne_zero (beBytes n) hne]
      exact beVal_beBytes n

-- Key usage BIT STRING encode/decode -----------------------------------------

def bitAt (v k : Nat) : Bool := (v / 2 ^ k) % 2 = 1

def b2n (b : Bool) (w : Nat) : Nat := if b then w else 0

/-- `x509_apply_key_usage` (`x509.x:1291`) over the two data octets following
    the unused-bits octet. -/
def keyUsageDecodeData (data : Bytes) : Nat :=
  let b0 := data.getD 0 0 % 256
  let b1 := data.getD 1 0 % 256
  b2n (bitAt b0 7) 1 + b2n (bitAt b0 6) 2 + b2n (bitAt b0 5) 4 +
  b2n (bitAt b0 4) 8 + b2n (bitAt b0 3) 16 + b2n (bitAt b0 2) 32 +
  b2n (bitAt b0 1) 64 + b2n (bitAt b0 0) 128 + b2n (bitAt b1 7) 256

def keyUsageB0 (u : Nat) : Nat :=
  b2n (bitAt u 0) 128 + b2n (bitAt u 1) 64 + b2n (bitAt u 2) 32 +
  b2n (bitAt u 3) 16 + b2n (bitAt u 4) 8 + b2n (bitAt u 5) 4 +
  b2n (bitAt u 6) 2 + b2n (bitAt u 7) 1

def keyUsageB1 (u : Nat) : Nat := b2n (bitAt u 8) 128

def keyUsageData (u : Nat) : Bytes :=
  if keyUsageB1 u = 0 then [keyUsageB0 u] else [keyUsageB0 u, keyUsageB1 u]

def keyUsageUnused (u : Nat) : Nat :=
  let b0 := keyUsageB0 u
  let b1 := keyUsageB1 u
  if b1 ≠ 0 then 7
  else if b0 = 0 then 0
  else if bitAt b0 0 then 0
  else if bitAt b0 1 then 1
  else if bitAt b0 2 then 2
  else if bitAt b0 3 then 3
  else if bitAt b0 4 then 4
  else if bitAt b0 5 then 5
  else if bitAt b0 6 then 6
  else 7

theorem keyUsage_encode_decode_lt_512 :
    (List.range 512).all (fun u => decide (keyUsageDecodeData (keyUsageData u) = u)) = true := by
  decide

theorem keyUsage_roundtrip (u : Nat) (h : u < 512) :
    keyUsageDecodeData (keyUsageData u) = u := by
  have hall := keyUsage_encode_decode_lt_512
  rw [List.all_eq_true] at hall
  exact of_decide_eq_true (hall u (List.mem_range.mpr h))

theorem keyUsage_bits_examples :
    keyUsageB0 1 = 128 ∧ keyUsageB0 128 = 1 ∧ keyUsageB0 255 = 255 ∧
    keyUsageB1 256 = 128 ∧ keyUsageData 0 = [0] ∧ keyUsageData 256 = [0, 128] := by
  decide

theorem keyUsage_unused_examples :
    keyUsageUnused 0 = 0 ∧ keyUsageUnused 1 = 7 ∧ keyUsageUnused 128 = 0 ∧
    keyUsageUnused 256 = 7 ∧ keyUsageUnused 511 = 7 := by
  decide

theorem keyUsage_unused_lt_8 (u : Nat) : keyUsageUnused u < 8 := by
  unfold keyUsageUnused
  dsimp only
  repeat (split <;> try omega)
  all_goals omega

-- Extended key usage OID mapping ---------------------------------------------

def ekuFromOid (oid : Bytes) : Int :=
  if oid = bts "2.5.29.37.0" then 0
  else if oid = bts "1.3.6.1.5.5.7.3.1" then 1
  else if oid = bts "1.3.6.1.5.5.7.3.2" then 2
  else if oid = bts "1.3.6.1.5.5.7.3.3" then 3
  else if oid = bts "1.3.6.1.5.5.7.3.4" then 4
  else if oid = bts "1.3.6.1.5.5.7.3.5" then 5
  else if oid = bts "1.3.6.1.5.5.7.3.6" then 6
  else if oid = bts "1.3.6.1.5.5.7.3.7" then 7
  else if oid = bts "1.3.6.1.5.5.7.3.8" then 8
  else if oid = bts "1.3.6.1.5.5.7.3.9" then 9
  else if oid = bts "1.3.6.1.4.1.311.10.3.3" then 10
  else if oid = bts "2.16.840.1.113730.4.1" then 11
  else if oid = bts "1.3.6.1.4.1.311.2.1.22" then 12
  else if oid = bts "1.3.6.1.4.1.311.61.1.1" then 13
  else -1

def ekuOid (eku : Nat) : Bytes :=
  if eku = 0 then bts "2.5.29.37.0"
  else if eku = 1 then bts "1.3.6.1.5.5.7.3.1"
  else if eku = 2 then bts "1.3.6.1.5.5.7.3.2"
  else if eku = 3 then bts "1.3.6.1.5.5.7.3.3"
  else if eku = 4 then bts "1.3.6.1.5.5.7.3.4"
  else if eku = 5 then bts "1.3.6.1.5.5.7.3.5"
  else if eku = 6 then bts "1.3.6.1.5.5.7.3.6"
  else if eku = 7 then bts "1.3.6.1.5.5.7.3.7"
  else if eku = 8 then bts "1.3.6.1.5.5.7.3.8"
  else if eku = 9 then bts "1.3.6.1.5.5.7.3.9"
  else if eku = 10 then bts "1.3.6.1.4.1.311.10.3.3"
  else if eku = 11 then bts "2.16.840.1.113730.4.1"
  else if eku = 12 then bts "1.3.6.1.4.1.311.2.1.22"
  else bts "1.3.6.1.4.1.311.61.1.1"

theorem eku_roundtrip_range :
    (List.range 14).all (fun i => decide (ekuFromOid (ekuOid i) = (i : Int))) = true := by
  decide

theorem eku_unknown :
    ekuFromOid (bts "1.2.3.4") = -1 := by decide

theorem eku_examples :
    ekuFromOid (ekuOid 1) = 1 ∧ ekuFromOid (ekuOid 9) = 9 ∧
    ekuOid 0 = bts "2.5.29.37.0" := by decide

end X509Der

-- ===========================================================================
-- 2b. `x509.x`: hostname matching, time formatting/encoding, signature maps,
--     error/alert classification
-- ===========================================================================

section X509HostTime

def asciiLowerByte (b : Nat) : Nat :=
  if 65 ≤ b ∧ b ≤ 90 then b + 32 else b

def asciiLower (bs : Bytes) : Bytes := bs.map asciiLowerByte

theorem asciiLower_length (bs : Bytes) : (asciiLower bs).length = bs.length := by
  simp [asciiLower]

theorem asciiLowerByte_lt_256 (b : Nat) (h : b < 256) : asciiLowerByte b < 256 := by
  unfold asciiLowerByte
  split <;> omega

def countDots : Bytes → Nat
  | [] => 0
  | b :: bs => (if b = 46 then 1 else 0) + countDots bs

theorem countDots_eq_zero_iff (bs : Bytes) :
    countDots bs = 0 ↔ (46 : Nat) ∉ bs := by
  induction bs with
  | nil => simp [countDots]
  | cons b bs ih =>
      have hstep : countDots (b :: bs) = (if b = 46 then 1 else 0) + countDots bs := rfl
      rw [hstep]
      by_cases hb : b = 46
      · simp [hb]
      · have hb' : (46 : Nat) ≠ b := by omega
        simp [hb, hb', ih]

def bytesHasSuffix (suf host : Bytes) : Bool :=
  host.length ≥ suf.length && host.drop (host.length - suf.length) = suf

def matchHostPattern (pattern host : Bytes) : Bool :=
  let p := asciiLower pattern
  let h := asciiLower host
  if p = h then true
  else if p.length > 2 ∧ p.headD 0 = 42 ∧ (p.drop 1).headD 0 = 46 then
    let suffix := p.drop 1
    if h.length > suffix.length ∧ bytesHasSuffix suffix h then
      countDots (h.take (h.length - suffix.length)) = 0
    else false
  else false

theorem matchHostPattern_exact (p h : Bytes) (heq : asciiLower p = asciiLower h) :
    matchHostPattern p h = true := by
  unfold matchHostPattern
  simp [heq]

theorem matchHostPattern_examples :
    matchHostPattern (bts "*.example.com") (bts "www.example.com") = true ∧
    matchHostPattern (bts "*.example.com") (bts "a.b.example.com") = false ∧
    matchHostPattern (bts "*.example.com") (bts "example.com") = false ∧
    matchHostPattern (bts "*.example.com") (bts "badexample.com") = false ∧
    matchHostPattern (bts "WWW.Example.COM") (bts "www.example.com") = true := by
  decide

def matchAnyDns : List Bytes → Bytes → Bool
  | [], _ => false
  | p :: ps, h => if matchHostPattern p h then true else matchAnyDns ps h

def stripTrailingDot (bs : Bytes) : Bytes :=
  if bs.length > 0 ∧ bs.getD (bs.length - 1) 0 = 46 then bs.take (bs.length - 1) else bs

def verifyHostname (dnsNames : List Bytes) (cn : Bytes) (hostname : Bytes) : Bool :=
  let host := stripTrailingDot hostname
  if matchAnyDns dnsNames host then true
  else if dnsNames = [] then (cn ≠ [] ∧ matchHostPattern cn host)
  else false

theorem stripTrailingDot_length_le (bs : Bytes) : (stripTrailingDot bs).length ≤ bs.length := by
  unfold stripTrailingDot
  split
  · simp [List.length_take]
  · omega

theorem stripTrailingDot_strip_example :
    stripTrailingDot (bts "example.com.") = bts "example.com" := by decide

theorem verifyHostname_examples :
    verifyHostname [bts "example.com"] [] (bts "EXAMPLE.COM") = true ∧
    verifyHostname [bts "example.com"] [] (bts "example.com.") = true ∧
    verifyHostname [] (bts "example.com") (bts "example.com") = true ∧
    verifyHostname [bts "a.com"] (bts "b.com") (bts "b.com") = false := by
  decide

theorem verifyHostname_no_san_match (pats : List Bytes) (cn : Bytes) (hostname : Bytes)
    (hne : pats ≠ []) (h : matchAnyDns pats (stripTrailingDot hostname) = false) :
    verifyHostname pats cn hostname = false := by
  unfold verifyHostname
  simp [h, hne]

-- UTC time formatting / DER time encoding classification ---------------------

def timeTail (d : Bytes) (o : Nat) : Bytes :=
  [45] ++ (d.drop o).take 2 ++ [45] ++ (d.drop (o + 2)).take 2 ++
  [84] ++ (d.drop (o + 4)).take 2 ++ [58] ++ (d.drop (o + 6)).take 2 ++
  [58] ++ (d.drop (o + 8)).take 2 ++ [90]

def fmtTimeDigits (digits : Bytes) (yearLen : Nat) : Option Bytes :=
  if yearLen = 2 then
    if digits.length < 12 then none
    else
      let yy := digits.take 2
      let year := (if decimalVal yy ≥ 50 then bts "19" else bts "20") ++ yy
      some (year ++ timeTail digits 2)
  else if yearLen = 4 then
    if digits.length < 14 then none
    else some (digits.take 4 ++ timeTail digits 4)
  else none

def timeEncodeYear (digits : Bytes) : Nat := decimalVal (digits.take 4)

def timeEncodeTag (digits : Bytes) : Nat :=
  if 1950 ≤ timeEncodeYear digits ∧ timeEncodeYear digits ≤ 2049 then 23 else 24

def timeEncodePayload (digits : Bytes) : Bytes :=
  if 1950 ≤ timeEncodeYear digits ∧ timeEncodeYear digits ≤ 2049 then
    (digits.drop 2).take 12 ++ [90]
  else
    digits.take 14 ++ [90]

def timeEncode (digits : Bytes) : Option (Nat × Bytes) :=
  if digits.length < 14 then none
  else some (timeEncodeTag digits, timeEncodePayload digits)

theorem fmtTimeDigits_short_reject (digits : Bytes) (yearLen : Nat)
    (h : digits.length < 12) : fmtTimeDigits digits yearLen = none := by
  unfold fmtTimeDigits
  by_cases h2 : yearLen = 2
  · simp [h2, h]
  · by_cases h4 : yearLen = 4
    · simp [h2, h4]; omega
    · simp [h2, h4]

theorem fmtTimeDigits_examples :
    fmtTimeDigits (bts "991231235959") 2 = some (bts "1999-12-31T23:59:59Z") ∧
    fmtTimeDigits (bts "240101000000") 2 = some (bts "2024-01-01T00:00:00Z") ∧
    fmtTimeDigits (bts "20240101000000") 4 = some (bts "2024-01-01T00:00:00Z") ∧
    fmtTimeDigits (bts "240101") 2 = none ∧
    fmtTimeDigits (bts "240101000000") 3 = none := by
  decide

theorem timeEncode_short_reject (digits : Bytes) (h : digits.length < 14) :
    timeEncode digits = none := by
  unfold timeEncode
  simp [h]

theorem timeEncodeTag_boundaries :
    timeEncodeTag (bts "19490101000000") = 24 ∧
    timeEncodeTag (bts "19500101000000") = 23 ∧
    timeEncodeTag (bts "20491231235959") = 23 ∧
    timeEncodeTag (bts "20500101000000") = 24 := by
  decide

theorem timeEncodePayload_lengths :
    (timeEncodePayload (bts "20240101000000")).length = 13 ∧
    (timeEncodePayload (bts "20500101000000")).length = 15 := by
  decide

-- Signature algorithm OID maps ------------------------------------------------

def sigAlgName (oid : Bytes) : Bytes :=
  if oid = bts "1.3.101.112" then bts "Ed25519"
  else if oid = bts "1.2.840.10045.4.3.2" then bts "ECDSA-SHA256"
  else if oid = bts "1.2.840.10045.4.3.3" then bts "ECDSA-SHA384"
  else if oid = bts "1.2.840.10045.4.3.4" then bts "ECDSA-SHA512"
  else if oid = bts "1.2.840.10045.4.1" then bts "ECDSA-SHA1"
  else if oid = bts "1.2.840.113549.1.1.5" then bts "SHA1-RSA"
  else if oid = bts "1.2.840.113549.1.1.11" then bts "SHA256-RSA"
  else if oid = bts "1.2.840.113549.1.1.12" then bts "SHA384-RSA"
  else if oid = bts "1.2.840.113549.1.1.13" then bts "SHA512-RSA"
  else if oid = bts "1.2.840.113549.1.1.10" then bts "RSAPSS"
  else oid

def bytesHasPrefix (pre bs : Bytes) : Bool := bs.take pre.length = pre

def sigAlgOid (name : Bytes) : Bytes :=
  if name = bts "Ed25519" then bts "1.3.101.112"
  else if name = bts "ECDSA-SHA256" then bts "1.2.840.10045.4.3.2"
  else if name = bts "ECDSA-SHA384" then bts "1.2.840.10045.4.3.3"
  else if name = bts "ECDSA-SHA512" then bts "1.2.840.10045.4.3.4"
  else if name = bts "ECDSA-SHA1" then bts "1.2.840.10045.4.1"
  else if name = bts "SHA1-RSA" then bts "1.2.840.113549.1.1.5"
  else if name = bts "SHA256-RSA" then bts "1.2.840.113549.1.1.11"
  else if name = bts "SHA384-RSA" then bts "1.2.840.113549.1.1.12"
  else if name = bts "SHA512-RSA" then bts "1.2.840.113549.1.1.13"
  else if name = bts "SHA256-RSAPSS" then bts "1.2.840.113549.1.1.10"
  else if name = bts "SHA384-RSAPSS" then bts "1.2.840.113549.1.1.10"
  else if name = bts "SHA512-RSAPSS" then bts "1.2.840.113549.1.1.10"
  else if name = bts "RSASSA-PSS" then bts "1.2.840.113549.1.1.10"
  else if name = bts "RSAPSS" then bts "1.2.840.113549.1.1.10"
  else if bytesHasPrefix (bts "PSS-") name then bts "1.2.840.113549.1.1.10"
  else []

theorem sigAlg_roundtrip_examples :
    sigAlgOid (sigAlgName (bts "1.3.101.112")) = bts "1.3.101.112" ∧
    sigAlgOid (sigAlgName (bts "1.2.840.10045.4.3.2")) = bts "1.2.840.10045.4.3.2" ∧
    sigAlgOid (sigAlgName (bts "1.2.840.113549.1.1.11")) = bts "1.2.840.113549.1.1.11" := by
  decide

/-- Parsing the RSASSA-PSS OID produces the canonical `"RSAPSS"` name, and
    `x509_sig_algorithm_oid` now maps `"RSAPSS"` back to that OID so parsed PSS
    certificates can be re-encoded and created. -/
theorem sigAlg_RSAPSS_roundtrip :
    sigAlgOid (sigAlgName (bts "1.2.840.113549.1.1.10")) = bts "1.2.840.113549.1.1.10" := by
  decide

theorem sigAlg_RSAPSS_name :
    sigAlgName (bts "1.2.840.113549.1.1.10") = bts "RSAPSS" := by
  decide

theorem bts_PSS_take1 (suffix : Bytes) :
    (bts "PSS-" ++ suffix).take 1 = [80] := by
  rw [List.take_append_of_le_length (by decide : 1 ≤ (bts "PSS-").length)]
  decide

theorem bts_PSS_ne_of_take1 (name : String) (suffix : Bytes)
    (h : (bts name).take 1 ≠ [80]) :
    bts "PSS-" ++ suffix ≠ bts name := by
  intro heq
  have hc := congrArg (fun xs => xs.take 1) heq
  rw [bts_PSS_take1 suffix] at hc
  exact h hc.symm

theorem sigAlgOid_PSS_prefix (suffix : Bytes) :
    sigAlgOid (bts "PSS-" ++ suffix) = bts "1.2.840.113549.1.1.10" := by
  have h1 : bts "PSS-" ++ suffix ≠ bts "Ed25519" :=
    bts_PSS_ne_of_take1 "Ed25519" suffix (by decide)
  have h2 : bts "PSS-" ++ suffix ≠ bts "ECDSA-SHA256" :=
    bts_PSS_ne_of_take1 "ECDSA-SHA256" suffix (by decide)
  have h3 : bts "PSS-" ++ suffix ≠ bts "ECDSA-SHA384" :=
    bts_PSS_ne_of_take1 "ECDSA-SHA384" suffix (by decide)
  have h4 : bts "PSS-" ++ suffix ≠ bts "ECDSA-SHA512" :=
    bts_PSS_ne_of_take1 "ECDSA-SHA512" suffix (by decide)
  have h5 : bts "PSS-" ++ suffix ≠ bts "ECDSA-SHA1" :=
    bts_PSS_ne_of_take1 "ECDSA-SHA1" suffix (by decide)
  have h6 : bts "PSS-" ++ suffix ≠ bts "SHA1-RSA" :=
    bts_PSS_ne_of_take1 "SHA1-RSA" suffix (by decide)
  have h7 : bts "PSS-" ++ suffix ≠ bts "SHA256-RSA" :=
    bts_PSS_ne_of_take1 "SHA256-RSA" suffix (by decide)
  have h8 : bts "PSS-" ++ suffix ≠ bts "SHA384-RSA" :=
    bts_PSS_ne_of_take1 "SHA384-RSA" suffix (by decide)
  have h9 : bts "PSS-" ++ suffix ≠ bts "SHA512-RSA" :=
    bts_PSS_ne_of_take1 "SHA512-RSA" suffix (by decide)
  have h10 : bts "PSS-" ++ suffix ≠ bts "SHA256-RSAPSS" :=
    bts_PSS_ne_of_take1 "SHA256-RSAPSS" suffix (by decide)
  have h11 : bts "PSS-" ++ suffix ≠ bts "SHA384-RSAPSS" :=
    bts_PSS_ne_of_take1 "SHA384-RSAPSS" suffix (by decide)
  have h12 : bts "PSS-" ++ suffix ≠ bts "SHA512-RSAPSS" :=
    bts_PSS_ne_of_take1 "SHA512-RSAPSS" suffix (by decide)
  have h13 : bts "PSS-" ++ suffix ≠ bts "RSASSA-PSS" :=
    bts_PSS_ne_of_take1 "RSASSA-PSS" suffix (by decide)
  have h14 : bts "PSS-" ++ suffix ≠ bts "RSAPSS" :=
    bts_PSS_ne_of_take1 "RSAPSS" suffix (by decide)
  have hpre : bytesHasPrefix (bts "PSS-") (bts "PSS-" ++ suffix) = true := by
    unfold bytesHasPrefix
    have htake : (bts "PSS-" ++ suffix).take (bts "PSS-").length = bts "PSS-" :=
      List.take_left
    simp [htake]
  unfold sigAlgOid
  simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, hpre]

def shaOidName (oid : Bytes) : Bytes :=
  if oid = bts "1.3.14.3.2.26" then bts "SHA1"
  else if oid = bts "2.16.840.1.101.3.4.2.1" then bts "SHA256"
  else if oid = bts "2.16.840.1.101.3.4.2.2" then bts "SHA384"
  else if oid = bts "2.16.840.1.101.3.4.2.3" then bts "SHA512"
  else []

theorem shaOidName_unknown_rejected :
    shaOidName (bts "1.2.3.4") = [] ∧
    shaOidName (bts "1.2.3.4") ≠ bts "SHA1" := by
  decide

theorem shaOidName_known :
    shaOidName (bts "2.16.840.1.101.3.4.2.1") = bts "SHA256" ∧
    shaOidName (bts "2.16.840.1.101.3.4.2.3") = bts "SHA512" := by
  decide

-- TLS alert classification (RFC 8446 alert descriptions) ---------------------

/-- Coarse classification of TLS alert codes: 0 = close_notify, 1 = warning
    cancellation, 2 = fatal error, 3 = unknown alert code. -/
def tlsAlertClass (alertValue : Nat) : Nat :=
  if alertValue = 0 then 0
  else if alertValue = 90 then 1
  else if alertValue = 10 ∨ alertValue = 20 ∨ alertValue = 21 ∨ alertValue = 22 ∨
          alertValue = 40 ∨ alertValue = 42 ∨ alertValue = 43 ∨ alertValue = 44 ∨
          alertValue = 45 ∨ alertValue = 46 ∨ alertValue = 47 ∨ alertValue = 48 ∨
          alertValue = 49 ∨ alertValue = 50 ∨ alertValue = 51 ∨ alertValue = 60 ∨
          alertValue = 70 ∨ alertValue = 71 ∨ alertValue = 80 ∨ alertValue = 86 ∨
          alertValue = 100 ∨ alertValue = 109 ∨ alertValue = 110 ∨ alertValue = 111 ∨
          alertValue = 112 ∨ alertValue = 113 ∨ alertValue = 114 ∨ alertValue = 115 ∨
          alertValue = 116 ∨ alertValue = 120 ∨ alertValue = 121 then 2
  else 3

theorem tlsAlertClass_examples :
    tlsAlertClass 0 = 0 ∧ tlsAlertClass 90 = 1 ∧ tlsAlertClass 40 = 2 ∧
    tlsAlertClass 42 = 2 ∧ tlsAlertClass 116 = 2 ∧ tlsAlertClass 255 = 3 := by
  decide

theorem tlsAlertClass_range (v : Nat) : tlsAlertClass v ≤ 3 := by
  unfold tlsAlertClass
  split <;> try omega
  split <;> try omega
  split <;> omega

def tlsCertVerifyErrorString (msg : Bytes) : Bytes :=
  bts "tls: failed to verify certificate: " ++ msg

theorem tlsCertVerifyErrorString_prefix (msg : Bytes) :
    (tlsCertVerifyErrorString msg).take (bts "tls: failed to verify certificate: ").length
      = bts "tls: failed to verify certificate: " := by
  unfold tlsCertVerifyErrorString
  rw [List.take_left]

theorem tlsCertVerifyErrorString_length (msg : Bytes) :
    (tlsCertVerifyErrorString msg).length =
      (bts "tls: failed to verify certificate: ").length + msg.length := by
  simp [tlsCertVerifyErrorString, List.length_append]

end X509HostTime

-- ===========================================================================
-- 3. `tls.x`: record framing, nonce, HKDF labels, handshake framing,
--    certificate verify content, Finished/time/export checks, scheme lists
-- ===========================================================================

section TlsCore

def tlsBuildRecordHeader (recordType version length : Nat) : Bytes :=
  u8b recordType ++ (u16b version ++ u16b length)

def tlsParseRecordHeader (h : Bytes) : Option (Nat × Nat × Nat × Bytes) :=
  match dec8 h with
  | none => none
  | some (rt, r1) =>
      match dec16 r1 with
      | none => none
      | some (ver, r2) =>
          match dec16 r2 with
          | none => none
          | some (len, r3) => some (rt, ver, len, r3)

def tlsParsePlaintextRecordHeader (h : Bytes) : Option (Nat × Nat × Bytes) :=
  match tlsParseRecordHeader h with
  | none => none
  | some (rt, _ver, len, rest) =>
      if len > 18432 then none else some (rt, len, rest)

theorem tlsBuildRecordHeader_length (rt ver len : Nat) :
    (tlsBuildRecordHeader rt ver len).length = 5 := by
  unfold tlsBuildRecordHeader u8b u16b
  simp [List.length_append]

theorem tlsParseRecordHeader_roundtrip (rt ver len : Nat) (rest : Bytes)
    (hrt : rt < 256) (hver : ver < 65536) (hlen : len < 65536) :
    tlsParseRecordHeader (tlsBuildRecordHeader rt ver len ++ rest) =
      some (rt, ver, len, rest) := by
  unfold tlsParseRecordHeader tlsBuildRecordHeader
  simp only [List.append_assoc]
  rw [dec8_append rt _ hrt]
  simp only
  rw [dec16_append ver _ hver]
  simp only
  rw [dec16_append len rest hlen]

theorem tlsParsePlaintextRecordHeader_roundtrip (rt ver len : Nat) (rest : Bytes)
    (hrt : rt < 256) (hver : ver < 65536) (hlen : len ≤ 18432) :
    tlsParsePlaintextRecordHeader (tlsBuildRecordHeader rt ver len ++ rest) =
      some (rt, len, rest) := by
  unfold tlsParsePlaintextRecordHeader
  rw [tlsParseRecordHeader_roundtrip rt ver len rest hrt hver (by omega)]
  have hn : ¬ len > 18432 := by omega
  simp [hn]

theorem tlsParsePlaintextRecordHeader_rejects_oversize (rt ver len : Nat) (rest : Bytes)
    (hrt : rt < 256) (hver : ver < 65536) (hlen : len < 65536) (hbig : len > 18432) :
    tlsParsePlaintextRecordHeader (tlsBuildRecordHeader rt ver len ++ rest) = none := by
  unfold tlsParsePlaintextRecordHeader
  rw [tlsParseRecordHeader_roundtrip rt ver len rest hrt hver hlen]
  simp [hbig]

-- TLS 1.3 nonce (XOR sequence into the last 8 bytes of the 12-byte IV) -------

def tlsNonceAux : Nat → Bytes → Nat → Bytes
  | i, [], _ => []
  | i, b :: bs, seq =>
      let v := if i ≥ 4 ∧ i < 12 then
          Nat.xor (b % 256) ((seq / 2 ^ (8 * (11 - i))) % 256)
        else b
      v :: tlsNonceAux (i + 1) bs seq

def tlsNonce (iv : Bytes) (sequence : Nat) : Bytes := tlsNonceAux 0 iv sequence

theorem tlsNonceAux_length : ∀ (i : Nat) (bs : Bytes) (seq : Nat),
    (tlsNonceAux i bs seq).length = bs.length := by
  intro i bs seq
  induction bs generalizing i with
  | nil => rfl
  | cons b bs ih =>
      unfold tlsNonceAux
      simp [ih]

theorem tlsNonce_length (iv : Bytes) (sequence : Nat) :
    (tlsNonce iv sequence).length = iv.length :=
  tlsNonceAux_length 0 iv sequence

theorem tlsNonceAux_zero_of_bytes : ∀ (i : Nat) (bs : Bytes)
    (hb : ∀ b ∈ bs, b < 256), tlsNonceAux i bs 0 = bs := by
  intro i bs
  induction bs generalizing i with
  | nil => intro _; rfl
  | cons b bs ih =>
      intro hb
      have hb0 : b % 256 = b := Nat.mod_eq_of_lt (hb b (by simp))
      have hbt : ∀ x ∈ bs, x < 256 := by intro x hx; exact hb x (by simp [hx])
      unfold tlsNonceAux
      by_cases hwin : i ≥ 4 ∧ i < 12
      · simp [hwin, hb0, Nat.xor_zero, ih (i + 1) hbt]
      · simp [hwin, ih (i + 1) hbt]

theorem tlsNonce_zero (iv : Bytes) (hb : ∀ b ∈ iv, b < 256) :
    tlsNonce iv 0 = iv :=
  tlsNonceAux_zero_of_bytes 0 iv hb

theorem tlsNonce_examples :
    tlsNonce [0,0,0,0,0,0,0,0,0,0,0,0] 1 = [0,0,0,0,0,0,0,0,0,0,0,1] ∧
    tlsNonce [1,2,3,4] 99 = [1,2,3,4] := by
  decide

-- HKDF-Expand-Label info encoding -------------------------------------------

def tlsZeroBytes (count : Nat) : Bytes := List.replicate count 0

theorem tlsZeroBytes_length (count : Nat) : (tlsZeroBytes count).length = count := by
  simp [tlsZeroBytes]

theorem tlsZeroBytes_zero : tlsZeroBytes 0 = [] := rfl

def tlsHkdfLabelInfo (length : Nat) (label context : Bytes) : Bytes :=
  u16b length ++ (u8b label.length ++ (label ++ (u8b context.length ++ context)))

theorem tlsHkdfLabelInfo_length (length : Nat) (label context : Bytes) :
    (tlsHkdfLabelInfo length label context).length = 4 + label.length + context.length := by
  unfold tlsHkdfLabelInfo u16b u8b
  simp [List.length_append]
  omega

theorem tlsHkdfLabelInfo_dec16 (length : Nat) (label context : Bytes)
    (h : length < 65536) :
    dec16 (tlsHkdfLabelInfo length label context) =
      some (length, u8b label.length ++ (label ++ (u8b context.length ++ context))) := by
  unfold tlsHkdfLabelInfo
  exact dec16_append length _ h

theorem tlsHkdfLabelInfo_drop_label (length : Nat) (label context : Bytes) :
    (tlsHkdfLabelInfo length label context).drop 3 =
      label ++ (u8b context.length ++ context) := by
  unfold tlsHkdfLabelInfo u16b u8b
  rfl

theorem tlsHkdfLabelInfo_context_length_byte (length : Nat) (label context : Bytes) :
    ((tlsHkdfLabelInfo length label context).drop (3 + label.length)).headD 0 =
      context.length % 256 := by
  rw [← List.drop_drop (i := label.length) (j := 3)]
  rw [tlsHkdfLabelInfo_drop_label]
  rw [List.drop_left]
  unfold u8b
  rfl

theorem tlsHkdfLabelInfo_mask_example :
    ((tlsHkdfLabelInfo 32 (bts "key") (List.replicate 256 0)).drop (3 + (bts "key").length)).headD 0 = 0 := by
  rw [tlsHkdfLabelInfo_context_length_byte]
  simp

-- Handshake message framing / next-message reassembly ----------------------

def tlsBuildHandshakeMessage (msgType : Nat) (body : Bytes) : Bytes :=
  u8b msgType ++ (u24b body.length ++ body)

def tlsParseHandshakeMessage (bs : Bytes) : Option (Nat × Bytes × Bytes) :=
  match dec8 bs with
  | none => none
  | some (t, r1) =>
      match dec24 r1 with
      | none => none
      | some (len, r2) =>
          if r2.length < len then none
          else some (t, r2.take len, r2.drop len)

def tlsNextMessage (buffer : Bytes) : Option (Bytes × Bytes) :=
  match dec8 buffer with
  | none => none
  | some (_t, r1) =>
      match dec24 r1 with
      | none => none
      | some (len, _) =>
          if buffer.length < 4 + len then none
          else some (buffer.take (4 + len), buffer.drop (4 + len))

theorem tlsBuildHandshakeMessage_length (t : Nat) (body : Bytes) :
    (tlsBuildHandshakeMessage t body).length = 4 + body.length := by
  unfold tlsBuildHandshakeMessage u8b u24b
  simp
  omega

theorem tlsParseHandshakeMessage_roundtrip (t : Nat) (body rest : Bytes)
    (ht : t < 256) (hb : body.length < 16777216) :
    tlsParseHandshakeMessage (tlsBuildHandshakeMessage t body ++ rest) =
      some (t, body, rest) := by
  unfold tlsParseHandshakeMessage tlsBuildHandshakeMessage
  simp only [List.append_assoc]
  rw [dec8_append t _ ht]
  simp only
  rw [dec24_append body.length _ hb]
  simp only
  have hge : ¬ (body ++ rest).length < body.length := by
    simp
  simp only [hge, ite_false]
  rw [List.take_left, List.drop_left]

theorem tlsParseHandshakeMessage_truncated (t n : Nat) (rest : Bytes)
    (ht : t < 256) (hn : n < 16777216) (hshort : rest.length < n) :
    tlsParseHandshakeMessage (u8b t ++ (u24b n ++ rest)) = none := by
  unfold tlsParseHandshakeMessage
  rw [dec8_append t _ ht]
  simp only
  rw [dec24_append n rest hn]
  simp [hshort]

theorem tlsNextMessage_roundtrip (t : Nat) (body rest : Bytes)
    (ht : t < 256) (hb : body.length < 16777216) :
    tlsNextMessage (tlsBuildHandshakeMessage t body ++ rest) =
      some (tlsBuildHandshakeMessage t body, rest) := by
  have hbuf : tlsBuildHandshakeMessage t body ++ rest =
      u8b t ++ (u24b body.length ++ (body ++ rest)) := by
    simp [tlsBuildHandshakeMessage, List.append_assoc]
  rw [hbuf]
  unfold tlsNextMessage
  rw [dec8_append t _ ht]
  simp only
  rw [dec24_append body.length _ hb]
  simp only
  have hlen : (u8b t ++ (u24b body.length ++ (body ++ rest))).length =
      4 + body.length + rest.length := by
    simp [u8b, u24b]
    omega
  have hnot : ¬ (u8b t ++ (u24b body.length ++ (body ++ rest))).length < 4 + body.length := by
    rw [hlen]; omega
  simp only [hnot, ite_false]
  have hsplit : u8b t ++ (u24b body.length ++ (body ++ rest)) =
      tlsBuildHandshakeMessage t body ++ rest := by
    simp [tlsBuildHandshakeMessage, List.append_assoc]
  rw [hsplit]
  have htlen : (tlsBuildHandshakeMessage t body).length = 4 + body.length :=
    tlsBuildHandshakeMessage_length t body
  rw [← htlen, List.take_left, List.drop_left]

theorem tlsNextMessage_none_short : tlsNextMessage [1, 2, 3] = none := by decide

-- CertificateVerify signed content ------------------------------------------

def tlsCertVerifyLabel (server : Bool) : Bytes :=
  if server then bts "TLS 1.3, server CertificateVerify"
  else bts "TLS 1.3, client CertificateVerify"

def tlsCertVerifyContent (server : Bool) (transcriptHash : Bytes) : Bytes :=
  List.replicate 64 32 ++ (tlsCertVerifyLabel server ++ ([0] ++ transcriptHash))

theorem tlsCertVerifyContent_length (server : Bool) (h : Bytes) :
    (tlsCertVerifyContent server h).length =
      64 + (tlsCertVerifyLabel server).length + 1 + h.length := by
  unfold tlsCertVerifyContent
  simp [List.length_append]
  omega

theorem tlsCertVerifyContent_prefix (server : Bool) (h : Bytes) :
    (tlsCertVerifyContent server h).take 64 = List.replicate 64 32 := by
  unfold tlsCertVerifyContent
  rw [List.take_left' (l₁ := List.replicate 64 32) (i := 64) (by simp)]

theorem tlsCertVerifyContent_drop (server : Bool) (h : Bytes) :
    (tlsCertVerifyContent server h).drop 64 =
      tlsCertVerifyLabel server ++ ([0] ++ h) := by
  unfold tlsCertVerifyContent
  rw [List.drop_left' (l₁ := List.replicate 64 32) (i := 64) (by simp)]

theorem tlsCertVerifyContent_server_ne_client (h : Bytes) :
    tlsCertVerifyContent true h ≠ tlsCertVerifyContent false h := by
  intro heq
  have hlen : (tlsCertVerifyLabel true).length = (tlsCertVerifyLabel false).length := by
    decide
  have hsub : tlsCertVerifyLabel true ++ ([0] ++ h) =
      tlsCertVerifyLabel false ++ ([0] ++ h) := by
    unfold tlsCertVerifyContent at heq
    exact List.append_cancel_left heq
  have htake := congrArg (fun bs => bs.take (tlsCertVerifyLabel true).length) hsub
  rw [List.take_left, hlen, List.take_left] at htake
  have hne : tlsCertVerifyLabel true ≠ tlsCertVerifyLabel false := by decide
  exact hne htake

-- Finished verification (PRF abstracted as parameters) ----------------------

/-- Source `tls_verify_finished`: derive finished key via HKDF label, compute
    HMAC over transcript hash, compare constant-time with verify_data.  Here
    `expand`/`hmac` are abstract parameters; acceptance is exact equality. -/
def tlsVerifyFinishedModel (expand : Bytes → Bytes) (hmac : Bytes → Bytes → Bytes)
    (secret transcriptHash verifyData : Bytes) : Bool :=
  hmac (expand secret) transcriptHash == verifyData

theorem tlsVerifyFinishedModel_true_iff (expand hmac secret th vd) :
    tlsVerifyFinishedModel expand hmac secret th vd = true ↔
      hmac (expand secret) th = vd := by
  unfold tlsVerifyFinishedModel
  simp

theorem tlsVerifyFinishedModel_false (expand hmac secret th vd)
    (h : hmac (expand secret) th ≠ vd) :
    tlsVerifyFinishedModel expand hmac secret th vd = false := by
  unfold tlsVerifyFinishedModel
  simp [h]

-- Certificate time window (UTC text order abstracted to ordinal time) --------

/-- `tls_certificate_time_check`: time 0 disables the check; otherwise the
    formatted UTC text must lie between `notBefore` and `notAfter`.  On the
    fixed-width `YYYY-MM-DDTHH:MM:SSZ` format, text order agrees with ordinal
    time; this model captures the comparison on ordinal seconds. -/
def tlsCertificateTimeCheckModel (now notBefore notAfter : Nat) : Bool :=
  if now = 0 then true
  else decide (notBefore ≤ now ∧ now ≤ notAfter)

theorem tlsCertificateTimeCheckModel_zero (nb na : Nat) :
    tlsCertificateTimeCheckModel 0 nb na = true := by
  unfold tlsCertificateTimeCheckModel; simp

theorem tlsCertificateTimeCheckModel_iff (now nb na : Nat) (hnow : now ≠ 0) :
    tlsCertificateTimeCheckModel now nb na = true ↔ nb ≤ now ∧ now ≤ na := by
  unfold tlsCertificateTimeCheckModel
  simp [hnow]

theorem tlsCertificateTimeCheckModel_rejects (now nb na : Nat) (hnow : now ≠ 0)
    (hbad : now < nb ∨ now > na) :
    tlsCertificateTimeCheckModel now nb na = false := by
  unfold tlsCertificateTimeCheckModel
  have : ¬ decide (nb ≤ now ∧ now ≤ na) = true := by
    simp; omega
  simp [hnow, this]

-- ExportKeyingMaterial argument validation ---------------------------------

def tlsExportArgsValid (exporterSecret : Bytes) (length : Int) : Bool :=
  decide (exporterSecret ≠ []) && decide (0 ≤ length)

theorem tlsExportArgsValid_iff (secret : Bytes) (length : Int) :
    tlsExportArgsValid secret length = true ↔ secret ≠ [] ∧ 0 ≤ length := by
  unfold tlsExportArgsValid
  simp

theorem tlsExportArgsValid_rejects (secret : Bytes) (length : Int)
    (h : secret = [] ∨ length < 0) : tlsExportArgsValid secret length = false := by
  unfold tlsExportArgsValid
  rcases h with h | h
  · simp [h]
  · have : ¬ (0 : Int) ≤ length := by omega
    simp [this]

-- Scheme list intersection --------------------------------------------------

def tlsIntInList : List Nat → Nat → Bool
  | [], _ => false
  | x :: xs, w => if x = w then true else tlsIntInList xs w

def tlsIntListsIntersect : List Nat → List Nat → Bool
  | [], _ => false
  | x :: xs, ys => if tlsIntInList ys x then true else tlsIntListsIntersect xs ys

theorem tlsIntInList_iff (xs : List Nat) (w : Nat) :
    tlsIntInList xs w = true ↔ w ∈ xs := by
  induction xs with
  | nil => simp [tlsIntInList]
  | cons x xs ih =>
      unfold tlsIntInList
      by_cases h : x = w
      · subst h; simp
      · have hwx : ¬ w = x := fun hw => h hw.symm
        simp [h, hwx, ih]

theorem tlsIntListsIntersect_iff (xs ys : List Nat) :
    tlsIntListsIntersect xs ys = true ↔ ∃ w, w ∈ xs ∧ w ∈ ys := by
  induction xs with
  | nil => simp [tlsIntListsIntersect]
  | cons x xs ih =>
      unfold tlsIntListsIntersect
      by_cases h : tlsIntInList ys x = true
      · have hx : x ∈ ys := (tlsIntInList_iff ys x).mp h
        simp [h, hx]
      · have hx : x ∉ ys := fun hm => h ((tlsIntInList_iff ys x).mpr hm)
        simp [h, ih, hx]

end TlsCore

-- ===========================================================================
-- 4. `tls_ech.x`: ECH reader, config list framing, DNS validation,
--    extension wire struct, padding, raw extensions, accept confirmation,
--    retry config list
-- ===========================================================================

section EchCore

abbrev EchReader := Bytes × Nat

def echReaderRemaining (r : EchReader) : Nat := r.1.length - r.2

def echReadU8 (r : EchReader) : Option (Nat × EchReader) :=
  if r.2 + 1 > r.1.length then none
  else some (r.1.getD r.2 0 % 256, (r.1, r.2 + 1))

def echReadBytes (r : EchReader) (count : Nat) : Option (Bytes × EchReader) :=
  if r.2 + count > r.1.length then none
  else some ((r.1.drop r.2).take count, (r.1, r.2 + count))

def echReadU16 (r : EchReader) : Option (Nat × EchReader) :=
  match echReadBytes r 2 with
  | none => none
  | some (b, _) =>
      match dec16 b with
      | none => none
      | some (v, _) => some (v, (r.1, r.2 + 2))

def echReadVec8 (r : EchReader) : Option (Bytes × EchReader) :=
  match echReadU8 r with
  | none => none
  | some (len, r1) => echReadBytes r1 len

def echReadVec16 (r : EchReader) : Option (Bytes × EchReader) :=
  match echReadU16 r with
  | none => none
  | some (len, r1) => echReadBytes r1 len

theorem echReadU8_append (v : Nat) (rest : Bytes) (h : v < 256) :
    echReadU8 (u8b v ++ rest, 0) = some (v, (u8b v ++ rest, 1)) := by
  unfold echReadU8 u8b
  have hlen : (v % 256 :: rest).length = rest.length + 1 := rfl
  have hcond : ¬ (0 + 1 > (v % 256 :: rest).length) := by rw [hlen]; omega
  simp [hcond, Nat.mod_eq_of_lt h]

theorem echReadU8_empty : echReadU8 ([], 0) = none := by decide

theorem echReadBytes_at (pre payload rest : Bytes) :
    echReadBytes (pre ++ (payload ++ rest), pre.length) payload.length =
      some (payload, (pre ++ (payload ++ rest), pre.length + payload.length)) := by
  unfold echReadBytes
  have hlen : pre.length + payload.length ≤ (pre ++ (payload ++ rest)).length := by
    simp [List.length_append]
  have hcond : ¬ (pre.length + payload.length > (pre ++ (payload ++ rest)).length) := by omega
  simp only [hcond, ite_false]
  rw [List.drop_left, List.take_left]

theorem echReadBytes_rejects (r : EchReader) (count : Nat)
    (h : r.2 + count > r.1.length) : echReadBytes r count = none := by
  unfold echReadBytes; simp [h]

theorem echReadBytes_append (payload rest : Bytes) :
    echReadBytes (payload ++ rest, 0) payload.length =
      some (payload, (payload ++ rest, payload.length)) := by
  have h := echReadBytes_at [] payload rest
  simpa using h

theorem echReadU16_append (v : Nat) (rest : Bytes) (h : v < 65536) :
    echReadU16 (u16b v ++ rest, 0) = some (v, (u16b v ++ rest, 2)) := by
  unfold echReadU16
  have hb : echReadBytes (u16b v ++ rest, 0) 2 = some (u16b v, (u16b v ++ rest, 2)) := by
    have hlen : (u16b v ++ rest).length = 2 + rest.length := by
      simp [u16b]
      omega
    have hcond : ¬ (0 + 2 > (u16b v ++ rest).length) := by rw [hlen]; omega
    unfold echReadBytes
    simp only [hcond, ite_false]
    have htake : (u16b v ++ rest).take 2 = u16b v := by
      rw [List.take_left' (l₁ := u16b v) (i := 2) (by simp [u16b])]
    simp [htake]
  rw [hb]
  simp only
  have hdec : dec16 (u16b v) = some (v, []) := by
    have hh := dec16_append v [] h
    simpa using hh
  rw [hdec]

theorem echReadVec8_append (payload rest : Bytes) (h : payload.length < 256) :
    echReadVec8 (u8b payload.length ++ (payload ++ rest), 0) =
      some (payload, (u8b payload.length ++ (payload ++ rest), 1 + payload.length)) := by
  unfold echReadVec8
  rw [echReadU8_append payload.length (payload ++ rest) h]
  simp only
  have hb := echReadBytes_at (u8b payload.length) payload rest
  simpa [u8b] using hb

theorem echReadVec16_append (payload rest : Bytes) (h : payload.length < 65536) :
    echReadVec16 (u16b payload.length ++ (payload ++ rest), 0) =
      some (payload, (u16b payload.length ++ (payload ++ rest), 2 + payload.length)) := by
  unfold echReadVec16
  rw [echReadU16_append payload.length (payload ++ rest) h]
  simp only
  have hb := echReadBytes_at (u16b payload.length) payload rest
  simpa [u16b] using hb

theorem echReadVec8_truncated :
    echReadVec8 (u8b 5 ++ [1, 2], 0) = none := by decide

theorem echReadVec16_truncated :
    echReadVec16 (u16b 5 ++ [1, 2], 0) = none := by decide

-- ECHConfigList outer framing ------------------------------------------------

def echConfigListEncode (payload : Bytes) : Bytes := u16b payload.length ++ payload

def echConfigListFrameOk (data : Bytes) : Bool :=
  match dec16 data with
  | none => false
  | some (len, rest) => len == rest.length

theorem echConfigListFrameOk_iff (n : Nat) (rest : Bytes) (h : n < 65536) :
    echConfigListFrameOk (u16b n ++ rest) = true ↔ rest.length = n := by
  unfold echConfigListFrameOk
  rw [dec16_append n rest h]
  simp only
  rw [Nat.beq_eq_true_eq]
  exact eq_comm

theorem echConfigListFrameOk_encode (payload : Bytes) (h : payload.length < 65536) :
    echConfigListFrameOk (echConfigListEncode payload) = true := by
  unfold echConfigListEncode
  exact (echConfigListFrameOk_iff payload.length payload h).mpr rfl

theorem echConfigListFrameOk_rejects_trailing (payload rest : Bytes)
    (hp : payload.length < 65536) (hne : rest ≠ []) :
    echConfigListFrameOk (u16b payload.length ++ (payload ++ rest)) = false := by
  unfold echConfigListFrameOk
  rw [dec16_append payload.length (payload ++ rest) hp]
  change (payload.length == (payload ++ rest).length) = false
  rw [Bool.eq_false_iff]
  intro htrue
  have heq : payload.length = (payload ++ rest).length := by simpa using htrue
  have hlen' : (payload ++ rest).length = payload.length + rest.length :=
    List.length_append
  have hpos : 0 < rest.length := by
    cases rest with
    | nil => contradiction
    | cons _ _ => simp
  omega

theorem echConfigListFrameOk_short : echConfigListFrameOk [0] = false := by decide

-- Single ECHConfig outer header (version, declared length, content, rest) ----

def echSingleHeader (data : Bytes) : Option (Nat × Nat × Bytes × Bytes) :=
  match dec16 data with
  | none => none
  | some (version, r1) =>
      match dec16 r1 with
      | none => none
      | some (len, r2) =>
          if r2.length < len then none
          else if r2.length > len then none
          else some (version, len, r2.take len, r2.drop len)

theorem echSingleHeader_roundtrip (version : Nat) (body : Bytes)
    (hv : version < 65536) (hl : body.length < 65536) :
    echSingleHeader (u16b version ++ (u16b body.length ++ body)) =
      some (version, body.length, body, []) := by
  unfold echSingleHeader
  rw [dec16_append version _ hv]
  simp only
  rw [dec16_append body.length body hl]
  simp only
  have hlt : ¬ body.length < body.length := by omega
  have hgt : ¬ body.length > body.length := by omega
  simp only [hlt, hgt, ite_false]
  simp

theorem echSingleHeader_rejects_trailing (version : Nat) (body rest : Bytes)
    (hv : version < 65536) (hl : body.length < 65536) (hrest : rest ≠ []) :
    echSingleHeader (u16b version ++ (u16b body.length ++ (body ++ rest))) = none := by
  unfold echSingleHeader
  rw [dec16_append version _ hv]
  simp only
  rw [dec16_append body.length (body ++ rest) hl]
  simp only
  have hgt : (body ++ rest).length > body.length := by
    have hlen : (body ++ rest).length = body.length + rest.length := by simp
    have hpos : 0 < rest.length := by
      cases rest with
      | nil => contradiction
      | cons _ _ => simp
    omega
  have hnotlt : ¬ ((body ++ rest).length < body.length) := by omega
  rw [if_neg hnotlt, if_pos hgt]

theorem echSingleHeader_rejects_declared_larger (version n : Nat) (rest : Bytes)
    (hv : version < 65536) (hn : n < 65536) (hshort : rest.length < n) :
    echSingleHeader (u16b version ++ (u16b n ++ rest)) = none := by
  unfold echSingleHeader
  rw [dec16_append version _ hv]
  simp only
  rw [dec16_append n rest hn]
  simp [hshort]

theorem echSingleHeader_short : echSingleHeader [0, 1, 2] = none := by decide

-- ECH public-name DNS validation --------------------------------------------

def isDigitB (b : Nat) : Bool := decide (48 ≤ b ∧ b ≤ 57)
def isUpperB (b : Nat) : Bool := decide (65 ≤ b ∧ b ≤ 90)
def isLowerB (b : Nat) : Bool := decide (97 ≤ b ∧ b ≤ 122)
def isAlphaB (b : Nat) : Bool := isUpperB b || isLowerB b
def isAlnumB (b : Nat) : Bool := isDigitB b || isAlphaB b
def isHexB (b : Nat) : Bool := isDigitB b || decide (65 ≤ b ∧ b ≤ 70) || decide (97 ≤ b ∧ b ≤ 102)
def isDnsChar (b : Nat) : Bool := isAlnumB b || b == 45

def lastByte? : Bytes → Option Nat
  | [] => none
  | [x] => some x
  | _ :: xs => lastByte? xs

def splitLabels : Bytes → List Bytes
  | [] => [[]]
  | b :: bs =>
      if b = 46 then [] :: splitLabels bs
      else match splitLabels bs with
        | [] => [[b]]
        | l :: ls => (b :: l) :: ls

def labelValid (l : Bytes) : Bool :=
  !l.isEmpty && decide (l.length ≤ 63) && l.headD 0 != 45 &&
  (match lastByte? l with | some b => b != 45 | none => false) &&
  l.all isDnsChar

def finalLabelOk (l : Bytes) : Bool :=
  if l.all isDigitB then false
  else if decide (l.length ≥ 2) && l.headD 0 == 48 &&
          ((l.drop 1).headD 0 == 120 || (l.drop 1).headD 0 == 88) then
    if (l.drop 2).all isHexB then false else true
  else true

def listLast? : List Bytes → Option Bytes
  | [] => none
  | [x] => some x
  | _ :: xs => listLast? xs

def echValidateDnsName (bs : Bytes) : Bool :=
  if bs.isEmpty || decide (bs.length > 253) then false
  else
    let ls := splitLabels bs
    if ls.length < 2 then false
    else if ls.all labelValid then
      match listLast? ls with
      | some l => finalLabelOk l
      | none => false
    else false

theorem echValidateDnsName_empty : echValidateDnsName [] = false := by decide

theorem echValidateDnsName_too_long (bs : Bytes) (h : bs.length > 253) :
    echValidateDnsName bs = false := by
  unfold echValidateDnsName
  simp [h]

theorem echValidateDnsName_length_le (bs : Bytes) (h : echValidateDnsName bs = true) :
    bs.length ≤ 253 := by
  unfold echValidateDnsName at h
  by_cases hlong : bs.length > 253
  · have hc : (bs.isEmpty || decide (bs.length > 253)) = true := by simp [hlong]
    simp [hc] at h
  · omega

theorem echValidateDnsName_examples :
    echValidateDnsName (bts "example.com") = true ∧
    echValidateDnsName (bts "sub.example.com") = true ∧
    echValidateDnsName (bts "EXAMPLE.COM") = true ∧
    echValidateDnsName (bts "example.1a") = true ∧
    echValidateDnsName (bts "-bad.com") = false ∧
    echValidateDnsName (bts "bad-.com") = false ∧
    echValidateDnsName (bts "a..com") = false ∧
    echValidateDnsName (bts "example") = false ∧
    echValidateDnsName (bts "example.123") = false ∧
    echValidateDnsName (bts "example.0xabc") = false ∧
    echValidateDnsName (bts "exa_mple.com") = false := by
  decide

-- encrypted_client_hello extension wire struct --------------------------------

structure EchParsedExt where
  kind : Nat
  configId : Nat
  kdfId : Nat
  aeadId : Nat
  enc : Bytes
  payload : Bytes
  deriving DecidableEq

def echExtensionInner : Bytes := [1]

def echExtensionOuter (configId kdfId aeadId : Nat) (enc payload : Bytes) : Bytes :=
  [0] ++ (u16b kdfId ++ (u16b aeadId ++
    (u8b configId ++ (u16b enc.length ++ (enc ++ (u16b payload.length ++ payload))))))

def echParseExtension (data : Bytes) : Option EchParsedExt :=
  match data with
  | [] => none
  | k :: rest =>
      if k % 256 = 1 then
        if rest = [] then
          some { kind := 1, configId := 0, kdfId := 0, aeadId := 0, enc := [], payload := [] }
        else none
      else if k % 256 ≠ 0 then none
      else
        match dec16 rest with
        | none => none
        | some (kdf, r1) =>
            match dec16 r1 with
            | none => none
            | some (aead, r2) =>
                match dec8 r2 with
                | none => none
                | some (cid, r3) =>
                    match readVec16 r3 with
                    | none => none
                    | some (enc, r4) =>
                        match readVec16 r4 with
                        | none => none
                        | some (payload, r5) =>
                            if r5 ≠ [] ∨ payload = [] then none
                            else some { kind := 0, configId := cid, kdfId := kdf,
                                        aeadId := aead, enc := enc, payload := payload }

theorem echParseExtension_inner :
    echParseExtension echExtensionInner =
      some { kind := 1, configId := 0, kdfId := 0, aeadId := 0, enc := [], payload := [] } := by
  decide

theorem echParseExtension_inner_trailing :
    echParseExtension [1, 0] = none := by decide

theorem echParseExtension_invalid_kind :
    echParseExtension [2] = none := by decide

theorem echParseExtension_empty_payload :
    echParseExtension (echExtensionOuter 0 1 1 [9] []) = none := by decide

theorem echParseExtension_outer_roundtrip (configId kdfId aeadId : Nat)
    (enc payload : Bytes)
    (hc : configId < 256) (hk : kdfId < 65536) (ha : aeadId < 65536)
    (he : enc.length < 65536) (hp : payload.length < 65536)
    (hpne : payload ≠ []) :
    echParseExtension (echExtensionOuter configId kdfId aeadId enc payload) =
      some { kind := 0, configId := configId, kdfId := kdfId, aeadId := aeadId,
             enc := enc, payload := payload } := by
  unfold echParseExtension echExtensionOuter
  simp only [List.singleton_append]
  have h0 : (0 : Nat) % 256 ≠ 1 := by decide
  have h0' : ¬ ((0 : Nat) % 256 ≠ 0) := by decide
  simp only [h0, h0', ite_false]
  rw [dec16_append kdfId _ hk]
  simp only
  rw [dec16_append aeadId _ ha]
  simp only
  rw [dec8_append configId _ hc]
  simp only
  have hv1 : readVec16 (u16b enc.length ++ (enc ++ (u16b payload.length ++ payload))) =
      some (enc, u16b payload.length ++ payload) := by
    rw [← List.append_assoc]
    exact readVec16_append enc (u16b payload.length ++ payload) he
  rw [hv1]
  simp only
  have hv2 : readVec16 (u16b payload.length ++ payload) = some (payload, []) := by
    simpa using readVec16_append payload [] hp
  rw [hv2]
  simp only
  have hcond : ¬ (([] : Bytes) ≠ [] ∨ payload = []) := by simp [hpne]
  simp only [hcond, ite_false]

theorem echParseExtension_outer_rejects_trailing (configId kdfId aeadId : Nat)
    (enc payload rest : Bytes)
    (hc : configId < 256) (hk : kdfId < 65536) (ha : aeadId < 65536)
    (he : enc.length < 65536) (hp : payload.length < 65536)
    (hrest : rest ≠ []) :
    echParseExtension (echExtensionOuter configId kdfId aeadId enc payload ++ rest) = none := by
  unfold echParseExtension echExtensionOuter
  simp only [List.singleton_append, List.cons_append, List.nil_append, List.append_assoc]
  have h0 : (0 : Nat) % 256 ≠ 1 := by decide
  have h0' : ¬ ((0 : Nat) % 256 ≠ 0) := by decide
  simp only [h0, h0', ite_false]
  rw [dec16_append kdfId _ hk]
  simp only
  rw [dec16_append aeadId _ ha]
  simp only
  rw [dec8_append configId _ hc]
  simp only
  have hv1 : readVec16 (u16b enc.length ++ (enc ++ (u16b payload.length ++ (payload ++ rest)))) =
      some (enc, u16b payload.length ++ (payload ++ rest)) := by
    rw [← List.append_assoc]
    exact readVec16_append enc (u16b payload.length ++ (payload ++ rest)) he
  rw [hv1]
  simp only
  have hv2 : readVec16 (u16b payload.length ++ (payload ++ rest)) = some (payload, rest) := by
    rw [← List.append_assoc]
    exact readVec16_append payload rest hp
  rw [hv2]
  simp only
  have hcond : rest ≠ [] ∨ payload = [] := Or.inl hrest
  simp [hcond]

-- Inner ClientHello padding --------------------------------------------------

def echPadAmount (maxNameLen serverNameLen : Nat) (hasServerName : Bool) : Nat :=
  if hasServerName then
    (if maxNameLen > serverNameLen then maxNameLen - serverNameLen else 0)
  else maxNameLen + 9

def echRoundPad (total : Nat) : Nat := 31 - ((total - 1) % 32)

def echPadInnerHello (body : Bytes) (maxNameLen serverNameLen : Nat) (hasSN : Bool) : Bytes :=
  let pad := echPadAmount maxNameLen serverNameLen hasSN
  let total := body.length + pad
  let rp := echRoundPad total
  body ++ List.replicate (pad + rp) 0

theorem echPadAmount_has_server_gt (m s : Nat) (h : m > s) :
    echPadAmount m s true = m - s := by
  unfold echPadAmount; simp [h]

theorem echPadAmount_has_server_le (m s : Nat) (h : m ≤ s) :
    echPadAmount m s true = 0 := by
  unfold echPadAmount
  have hnot : ¬ m > s := by omega
  simp [hnot]

theorem echPadAmount_no_server (m s : Nat) :
    echPadAmount m s false = m + 9 := by
  unfold echPadAmount; rfl

theorem echRoundPad_mod (t : Nat) (ht : 0 < t) :
    (t + echRoundPad t) % 32 = 0 := by
  unfold echRoundPad
  have hlt : (t - 1) % 32 < 32 := Nat.mod_lt _ (by decide)
  have hdm := Nat.div_add_mod (t - 1) 32
  have hrw : t + (31 - (t - 1) % 32) = 32 * ((t - 1) / 32 + 1) := by omega
  rw [hrw]
  simp

theorem echPadInnerHello_length (body : Bytes) (maxName serverName : Nat) (hasSN : Bool) :
    (echPadInnerHello body maxName serverName hasSN).length =
      body.length + echPadAmount maxName serverName hasSN +
        echRoundPad (body.length + echPadAmount maxName serverName hasSN) := by
  unfold echPadInnerHello
  simp [List.length_append]
  omega

theorem echPadInnerHello_prefix (body : Bytes) (maxName serverName : Nat) (hasSN : Bool) :
    (echPadInnerHello body maxName serverName hasSN).take body.length = body := by
  unfold echPadInnerHello
  simp only
  rw [List.take_left]

theorem echPadInnerHello_mod32 (body : Bytes) (maxName serverName : Nat) (hasSN : Bool)
    (ht : 0 < body.length + echPadAmount maxName serverName hasSN) :
    (echPadInnerHello body maxName serverName hasSN).length % 32 = 0 := by
  rw [echPadInnerHello_length]
  have h := echRoundPad_mod (body.length + echPadAmount maxName serverName hasSN) ht
  -- reassociate sum
  have heq : body.length + echPadAmount maxName serverName hasSN +
      echRoundPad (body.length + echPadAmount maxName serverName hasSN) =
      (body.length + echPadAmount maxName serverName hasSN) +
      echRoundPad (body.length + echPadAmount maxName serverName hasSN) := rfl
  rw [heq]
  exact h

-- Raw ClientHello extensions ------------------------------------------------

def echParseRawExtFuel : Nat → Bytes → Option (List (Nat × Bytes))
  | 0, bs => (match bs with | [] => some [] | _ :: _ => none)
  | f + 1, bs =>
      match bs with
      | [] => some []
      | _ :: _ =>
          match dec16 bs with
          | none => none
          | some (typ, r1) =>
              match dec16 r1 with
              | none => none
              | some (len, r2) =>
                  if r2.length < len then none
                  else
                    match echParseRawExtFuel f (r2.drop len) with
                    | none => none
                    | some xs => some ((typ, r2.take len) :: xs)

def echParseRawExtensions (bs : Bytes) : Option (List (Nat × Bytes)) :=
  echParseRawExtFuel (bs.length + 1) bs

def echEncodeRawExt (e : Nat × Bytes) : Bytes :=
  u16b e.1 ++ (u16b e.2.length ++ e.2)

def echEncodeRawExtensions (es : List (Nat × Bytes)) : Bytes :=
  es.flatMap echEncodeRawExt

theorem echParseRawExtFuel_succ_cons (f : Nat) (x : Nat) (xs : Bytes) :
    echParseRawExtFuel (f + 1) (x :: xs) =
      match dec16 (x :: xs) with
      | none => none
      | some (typ, r1) =>
          match dec16 r1 with
          | none => none
          | some (len, r2) =>
              if r2.length < len then none
              else
                match echParseRawExtFuel f (r2.drop len) with
                | none => none
                | some es => some ((typ, r2.take len) :: es) := by
  rfl

theorem echParseRawExtensions_empty : echParseRawExtensions [] = some [] := by decide

theorem echParseRawExtensions_truncated_header :
    echParseRawExtensions [0, 1, 0] = none := by decide

theorem echParseRawExtensions_truncated_value :
    echParseRawExtensions [0, 1, 0, 2, 9] = none := by decide

theorem echEncodeRawExt_length (typ : Nat) (data : Bytes) :
    (echEncodeRawExt (typ, data)).length = 4 + data.length := by
  unfold echEncodeRawExt u16b
  simp [List.length_append]
  omega

theorem echParseRawExtFuel_enc : ∀ (es : List (Nat × Bytes)) (fuel : Nat),
    (∀ e ∈ es, e.1 < 65536 ∧ e.2.length < 65536) →
    (echEncodeRawExtensions es).length + 1 ≤ fuel →
    echParseRawExtFuel fuel (echEncodeRawExtensions es) = some es := by
  intro es
  induction es with
  | nil =>
      intro fuel _ hf
      cases fuel with
      | zero => simp [echEncodeRawExtensions] at hf
      | succ f => simp [echEncodeRawExtensions, echParseRawExtFuel]
  | cons e es ih =>
      intro fuel hbound hf
      cases fuel with
      | zero => simp [echEncodeRawExtensions] at hf
      | succ f =>
          rcases e with ⟨typ, data⟩
          have htyp : typ < 65536 := (hbound (typ, data) (by simp)).1
          have hdata : data.length < 65536 := (hbound (typ, data) (by simp)).2
          have hbound' : ∀ x ∈ es, x.1 < 65536 ∧ x.2.length < 65536 := by
            intro x hx; exact hbound x (by simp [hx])
          have hf' : (echEncodeRawExtensions es).length + 1 ≤ f := by
            have hconslen : echEncodeRawExtensions ((typ, data) :: es) =
                echEncodeRawExt (typ, data) ++ echEncodeRawExtensions es := rfl
            rw [hconslen, List.length_append] at hf
            have hlen : (echEncodeRawExt (typ, data)).length = 4 + data.length :=
              echEncodeRawExt_length typ data
            omega
          have hinput : echEncodeRawExtensions ((typ, data) :: es) =
              ((typ / 256) % 256) :: ((typ % 256) ::
                (u16b data.length ++ (data ++ echEncodeRawExtensions es))) := by
            unfold echEncodeRawExtensions echEncodeRawExt u16b
            simp [List.append_assoc]
          rw [hinput, echParseRawExtFuel_succ_cons]
          have hdec1 : dec16 (((typ / 256) % 256) :: ((typ % 256) ::
              (u16b data.length ++ (data ++ echEncodeRawExtensions es)))) =
              some (typ, u16b data.length ++ (data ++ echEncodeRawExtensions es)) := by
            simpa [u16b] using dec16_append typ (u16b data.length ++ (data ++ echEncodeRawExtensions es)) htyp
          rw [hdec1]
          simp only
          rw [dec16_append data.length _ hdata]
          simp only
          have hge : ¬ (data ++ echEncodeRawExtensions es).length < data.length := by simp
          simp only [hge, ite_false]
          rw [List.take_left, List.drop_left]
          rw [ih f hbound' hf']

theorem echParseRawExtensions_enc (es : List (Nat × Bytes))
    (hbound : ∀ e ∈ es, e.1 < 65536 ∧ e.2.length < 65536) :
    echParseRawExtensions (echEncodeRawExtensions es) = some es := by
  unfold echParseRawExtensions
  exact echParseRawExtFuel_enc es _ hbound (by omega)

-- ECH accept confirmation label separation -----------------------------------

def echAcceptLabel (hrr : Bool) : Bytes :=
  if hrr then bts "hrr ech accept confirmation"
  else bts "ech accept confirmation"

def echAcceptInfo (hrr : Bool) (transcriptHash : Bytes) : Bytes :=
  tlsHkdfLabelInfo 8 (bts "tls13 " ++ echAcceptLabel hrr) transcriptHash

theorem echAcceptInfo_length (hrr : Bool) (th : Bytes) :
    (echAcceptInfo hrr th).length =
      4 + (bts "tls13 " ++ echAcceptLabel hrr).length + th.length := by
  unfold echAcceptInfo
  exact tlsHkdfLabelInfo_length _ _ _

theorem echAcceptInfo_hrr_ne (th : Bytes) :
    echAcceptInfo true th ≠ echAcceptInfo false th := by
  intro heq
  have hlen := congrArg List.length heq
  rw [echAcceptInfo_length, echAcceptInfo_length] at hlen
  have hdiff : (bts "tls13 " ++ echAcceptLabel true).length ≠
      (bts "tls13 " ++ echAcceptLabel false).length := by decide
  omega

-- Retry config list framing -------------------------------------------------

def echRetryConfigList (raws : List Bytes) : Bytes :=
  match raws with
  | [] => []
  | _ => u16b (raws.flatten.length) ++ raws.flatten

theorem echRetryConfigList_empty : echRetryConfigList [] = [] := rfl

theorem echRetryConfigList_frameOk (c : Bytes) (cs : List Bytes)
    (h : (c :: cs).flatten.length < 65536) :
    echConfigListFrameOk (echRetryConfigList (c :: cs)) = true := by
  unfold echRetryConfigList
  simp only
  have hiff := echConfigListFrameOk_iff ((c :: cs).flatten.length) ((c :: cs).flatten) h
  exact hiff.mpr rfl

end EchCore

-- ===========================================================================
-- 5. `tls_session.x`: block list extra data, header encode/parse validation,
--    trailing field rules, ALPN length masking, LRU cache order operations
-- ===========================================================================

section SessionCore

def tlsSessionEncodeExtra (es : List Bytes) : Bytes :=
  u24b (encBlocks24 es).length ++ encBlocks24 es

def tlsSessionDecodeExtra (bs : Bytes) : Option (List Bytes × Bytes) :=
  match dec24 bs with
  | none => none
  | some (n, r) =>
      if r.length < n then none
      else
        match parseBlocks24 (r.take n) with
        | none => none
        | some es => some (es, r.drop n)

theorem tlsSessionDecodeExtra_roundtrip (es : List Bytes) (rest : Bytes)
    (hbound : ∀ b ∈ es, b.length < 16777216)
    (hlen : (encBlocks24 es).length < 16777216) :
    tlsSessionDecodeExtra (tlsSessionEncodeExtra es ++ rest) = some (es, rest) := by
  unfold tlsSessionDecodeExtra tlsSessionEncodeExtra
  simp only [List.append_assoc]
  rw [dec24_append (encBlocks24 es).length _ hlen]
  simp only
  have hge : ¬ (encBlocks24 es ++ rest).length < (encBlocks24 es).length := by simp
  simp only [hge, ite_false]
  rw [List.take_left, List.drop_left, parseBlocks24_enc es hbound]

theorem tlsSessionDecodeExtra_truncated (n : Nat) (rest : Bytes)
    (hn : n < 16777216) (hshort : rest.length < n) :
    tlsSessionDecodeExtra (u24b n ++ rest) = none := by
  unfold tlsSessionDecodeExtra
  rw [dec24_append n rest hn]
  simp [hshort]

structure TlsSessionHeader where
  version : Nat
  kind : Nat
  cipherSuite : Nat
  createdAt : Nat
  secret : Bytes
  extra : Bytes
  extMaster : Nat
  earlyData : Nat
  deriving DecidableEq

def tlsSessionHeaderEncode (h : TlsSessionHeader) : Bytes :=
  u16b h.version ++
    (u8b h.kind ++
      (u16b h.cipherSuite ++
        (u64b h.createdAt ++
          (u8b h.secret.length ++
            (h.secret ++
              (u24b h.extra.length ++
                (h.extra ++ [h.extMaster, h.earlyData])))))))

def tlsSessionHeaderParse (bs : Bytes) : Option (TlsSessionHeader × Bytes) :=
  match dec16 bs with
  | none => none
  | some (version, r1) =>
      match dec8 r1 with
      | none => none
      | some (kind, r2) =>
          if kind ≠ 1 ∧ kind ≠ 2 then none
          else
            match dec16 r2 with
            | none => none
            | some (suite, r3) =>
                match dec64 r3 with
                | none => none
                | some (created, r4) =>
                    match dec8 r4 with
                    | none => none
                    | some (slen, r5) =>
                        if slen = 0 then none
                        else if r5.length < slen then none
                        else
                          match dec24 (r5.drop slen) with
                          | none => none
                          | some (elen, r7) =>
                              if r7.length < elen then none
                              else
                                match dec8 (r7.drop elen) with
                                | none => none
                                | some (em, r9) =>
                                    if em ≠ 0 ∧ em ≠ 1 then none
                                    else
                                      match dec8 r9 with
                                      | none => none
                                      | some (ed, r10) =>
                                          if ed ≠ 0 ∧ ed ≠ 1 then none
                                          else
                                            some ({ version := version,
                                                    kind := kind,
                                                    cipherSuite := suite,
                                                    createdAt := created,
                                                    secret := r5.take slen,
                                                    extra := r7.take elen,
                                                    extMaster := em,
                                                    earlyData := ed }, r10)

theorem tlsSessionHeaderParse_rejects_bad_kind (v k c t : Nat) (rest : Bytes)
    (hv : v < 65536) (hk256 : k < 256) (hk : k ≠ 1 ∧ k ≠ 2) :
    tlsSessionHeaderParse (u16b v ++ (u8b k ++ (u16b c ++ (u64b t ++ rest)))) = none := by
  unfold tlsSessionHeaderParse
  rw [dec16_append v _ hv]
  simp only
  rw [dec8_append k _ hk256]
  simp [hk]

theorem tlsSessionHeaderParse_rejects_empty_secret (h : TlsSessionHeader) (rest : Bytes)
    (hv : h.version < 65536) (hk : h.kind = 1 ∨ h.kind = 2)
    (hs : h.cipherSuite < 65536)
    (hc : h.createdAt < 18446744073709551616)
    (hsec : h.secret = [])
    (hextra : h.extra.length < 16777216) :
    tlsSessionHeaderParse (tlsSessionHeaderEncode h ++ rest) = none := by
  unfold tlsSessionHeaderParse tlsSessionHeaderEncode
  simp only [List.append_assoc]
  rw [dec16_append h.version _ hv]
  simp only
  rw [dec8_append h.kind _ (by omega)]
  simp only
  have hkcond : ¬ (h.kind ≠ 1 ∧ h.kind ≠ 2) := by
    rcases hk with hk | hk <;> simp [hk]
  simp only [hkcond, ite_false]
  rw [dec16_append h.cipherSuite _ hs]
  simp only
  rw [dec64_append h.createdAt _ hc]
  simp only
  rw [dec8_append h.secret.length _ (by rw [hsec]; simp)]
  simp [hsec]

-- Trailing version/type-dependent fields ------------------------------------

def tlsSessionTailEncode (version kind : Nat) (useBy ageAdd curve : Nat) : Bytes :=
  if version ≥ 772 then
    if kind = 2 then u64b useBy ++ u32b ageAdd else []
  else u16b curve

def tlsSessionTailParse (version kind : Nat) (bs : Bytes) :
    Option (Nat × Nat × Nat × Bytes) :=
  if version ≥ 772 then
    if kind = 2 then
      match dec64 bs with
      | none => none
      | some (useBy, r1) =>
          match dec32 r1 with
          | none => none
          | some (ageAdd, r2) => some (useBy, ageAdd, 0, r2)
    else some (0, 0, 0, bs)
  else
    match dec16 bs with
    | none => none
    | some (curve, r1) => some (0, 0, curve, r1)

theorem tlsSessionTail_roundtrip_tls13_client (useBy ageAdd : Nat) (rest : Bytes)
    (hu : useBy < 18446744073709551616) (ha : ageAdd < 4294967296) :
    tlsSessionTailParse 772 2 (u64b useBy ++ (u32b ageAdd ++ rest)) =
      some (useBy, ageAdd, 0, rest) := by
  unfold tlsSessionTailParse
  rw [if_pos (by decide : (772 : Nat) ≥ 772)]
  rw [if_pos (by decide : (2 : Nat) = 2)]
  rw [dec64_append useBy _ hu]
  simp only
  rw [dec32_append ageAdd rest ha]

theorem tlsSessionTail_server_tls13_drops_curve (curve : Nat) (rest : Bytes) :
    tlsSessionTailParse 772 1 (u16b curve ++ rest) = some (0, 0, 0, u16b curve ++ rest) := by
  unfold tlsSessionTailParse
  simp [show ¬ ((1 : Nat) = 2) by decide]

theorem tlsSessionTail_roundtrip_pre13 (kind curve : Nat) (rest : Bytes)
    (hc : curve < 65536) :
    tlsSessionTailParse 771 kind (u16b curve ++ rest) = some (0, 0, curve, rest) := by
  unfold tlsSessionTailParse
  have hnot : ¬ ((771 : Nat) ≥ 772) := by decide
  simp only [hnot, ite_false]
  rw [dec16_append curve rest hc]

theorem tlsSessionTail_encode_server_tls13 (useBy ageAdd curve : Nat) :
    tlsSessionTailEncode 772 1 useBy ageAdd curve = [] := by
  unfold tlsSessionTailEncode
  simp [show ¬ ((1 : Nat) = 2) by decide]

-- ALPN length validation (source rejects lengths > 255) ----------------------

def tlsSessionAlpnEncode (alpn : Bytes) : Option Bytes :=
  if alpn.length > 255 then none
  else some (u8b alpn.length ++ alpn)

theorem tlsSessionAlpnEncode_ok (alpn : Bytes) (h : alpn.length ≤ 255) :
    tlsSessionAlpnEncode alpn = some (alpn.length :: alpn) := by
  unfold tlsSessionAlpnEncode
  have hnot : ¬ alpn.length > 255 := by omega
  have hlt : alpn.length < 256 := by omega
  have hmod : alpn.length % 256 = alpn.length := Nat.mod_eq_of_lt hlt
  simp [hnot, u8b, hmod]

theorem tlsSessionAlpnEncode_length (alpn : Bytes) (h : alpn.length ≤ 255) :
    ∃ out, tlsSessionAlpnEncode alpn = some out ∧ out.length = alpn.length + 1 := by
  refine ⟨alpn.length :: alpn, tlsSessionAlpnEncode_ok alpn h, ?_⟩
  simp

theorem tlsSessionAlpnEncode_rejects_256 :
    tlsSessionAlpnEncode (List.replicate 256 0) = none := by
  unfold tlsSessionAlpnEncode
  simp

-- LRU order/capacity operations ---------------------------------------------

def tlsSessionOrderRemove (order : List Nat) (key : Nat) : List Nat :=
  order.filter (fun k => k ≠ key)

def tlsSessionTouch (order : List Nat) (key : Nat) : List Nat :=
  tlsSessionOrderRemove order key ++ [key]

def tlsSessionNewLruCapacity (capacity : Nat) : Nat :=
  if capacity < 1 then 64 else capacity

theorem tlsSessionNewLruCapacity_zero : tlsSessionNewLruCapacity 0 = 64 := by
  unfold tlsSessionNewLruCapacity; decide

theorem tlsSessionNewLruCapacity_pos (capacity : Nat) (h : capacity ≥ 1) :
    tlsSessionNewLruCapacity capacity = capacity := by
  unfold tlsSessionNewLruCapacity
  have hnot : ¬ capacity < 1 := by omega
  simp [hnot]

theorem tlsSessionNewLruCapacity_ge_one (capacity : Nat) :
    tlsSessionNewLruCapacity capacity ≥ 1 := by
  unfold tlsSessionNewLruCapacity
  split <;> omega

theorem tlsSessionOrderRemove_mem (order : List Nat) (key x : Nat) :
    x ∈ tlsSessionOrderRemove order key ↔ x ∈ order ∧ x ≠ key := by
  unfold tlsSessionOrderRemove
  simp [List.mem_filter]

theorem tlsSessionOrderRemove_no_key (order : List Nat) (key : Nat) :
    key ∉ tlsSessionOrderRemove order key := by
  rw [tlsSessionOrderRemove_mem]
  simp

theorem tlsSessionTouch_mem (order : List Nat) (key x : Nat) :
    x ∈ tlsSessionTouch order key ↔ x ∈ order ∨ x = key := by
  unfold tlsSessionTouch
  rw [List.mem_append, tlsSessionOrderRemove_mem]
  simp only [List.mem_singleton]
  constructor
  · intro h
    rcases h with ⟨hx, _⟩ | hx
    · exact Or.inl hx
    · exact Or.inr hx
  · intro h
    rcases h with hx | rfl
    · by_cases hk : x = key
      · exact Or.inr hk
      · exact Or.inl ⟨hx, hk⟩
    · exact Or.inr rfl

theorem tlsSessionTouch_last (order : List Nat) (key : Nat) :
    (tlsSessionTouch order key).getLast? = some key := by
  unfold tlsSessionTouch
  rw [List.getLast?_append]
  simp

end SessionCore

-- ===========================================================================
-- 6. `tls_quic.x`: TLS-over-QUIC handshake message splitting, event queue,
--    fatal-error latch, NewSessionTicket framing, EncryptedExtensions ALPN
--
-- Note: the inspected `tls_quic.x` contains no RFC 9000 varint, transport
-- parameter, or QUIC frame parser; transport parameters are opaque bytes
-- carried in TLS extension 57 and forwarded by the QUIC connector.  This
-- section therefore models only the TLS-level QUIC code that exists.
-- ===========================================================================

section QuicCore

def quicSplitMessage := tlsNextMessage

theorem quicSplitMessage_roundtrip (t : Nat) (body rest : Bytes)
    (ht : t < 256) (hb : body.length < 16777216) :
    quicSplitMessage (tlsBuildHandshakeMessage t body ++ rest) =
      some (tlsBuildHandshakeMessage t body, rest) :=
  tlsNextMessage_roundtrip t body rest ht hb

theorem quicSplitMessage_short : quicSplitMessage [1, 2, 3] = none := by decide

def quicMessageType (bs : Bytes) : Nat := bs.headD 0 % 256

theorem quicMessageType_build (t : Nat) (body : Bytes) :
    quicMessageType (tlsBuildHandshakeMessage t body) = t % 256 := by
  unfold quicMessageType tlsBuildHandshakeMessage u8b
  simp

def quicContains : List Nat → Nat → Bool
  | [], _ => false
  | x :: xs, w => if x = w then true else quicContains xs w

theorem quicContains_iff (xs : List Nat) (w : Nat) :
    quicContains xs w = true ↔ w ∈ xs := by
  induction xs with
  | nil => simp [quicContains]
  | cons x xs ih =>
      unfold quicContains
      by_cases h : x = w
      · subst h; simp
      · have hwx : ¬ w = x := fun hw => h hw.symm
        simp [h, hwx, ih]

def quicHasFatal : Option Nat → Bool
  | some _ => true
  | none => false

def quicSetFatal (current : Option Nat) (e : Nat) : Option Nat :=
  match current with
  | some _ => current
  | none => some e

theorem quicSetFatal_none (e : Nat) : quicSetFatal none e = some e := rfl

theorem quicSetFatal_preserves_first (a e : Nat) :
    quicSetFatal (some a) e = some a := rfl

theorem quicSetFatal_idempotent (current : Option Nat) (e : Nat) :
    quicSetFatal (quicSetFatal current e) e = quicSetFatal current e := by
  cases current <;> rfl

theorem quicHasFatal_iff (current : Option Nat) :
    quicHasFatal current = true ↔ ∃ a, current = some a := by
  cases current with
  | none => simp [quicHasFatal]
  | some a => simp [quicHasFatal]

structure QuicEvent where
  kind : Nat
  level : Nat
  data : Bytes
  deriving DecidableEq

def quicWriteKind : Nat := 1

def quicMkWrite (level : Nat) (data : Bytes) : QuicEvent :=
  { kind := quicWriteKind, level := level, data := data }

def quicEmit (events : List QuicEvent) (e : QuicEvent) : List QuicEvent :=
  events ++ [e]

theorem quicEmit_length (events : List QuicEvent) (e : QuicEvent) :
    (quicEmit events e).length = events.length + 1 := by
  simp [quicEmit]

def quicEmitWrite : List QuicEvent → Nat → Bytes → List QuicEvent
  | [], level, data => [quicMkWrite level data]
  | e :: rest, level, data =>
      match rest with
      | [] =>
          if e.kind = quicWriteKind ∧ e.level = level then
            [quicMkWrite level (e.data ++ data)]
          else
            [e, quicMkWrite level data]
      | _ :: _ => e :: quicEmitWrite rest level data

theorem quicEmitWrite_empty (level : Nat) (data : Bytes) :
    quicEmitWrite [] level data = [quicMkWrite level data] := rfl

theorem quicEmitWrite_singleton_same (e : QuicEvent) (level : Nat) (data : Bytes)
    (hk : e.kind = quicWriteKind) (hl : e.level = level) :
    quicEmitWrite [e] level data = [quicMkWrite level (e.data ++ data)] := by
  unfold quicEmitWrite
  simp [hk, hl]

theorem quicEmitWrite_singleton_other (e : QuicEvent) (level : Nat) (data : Bytes)
    (h : ¬ (e.kind = quicWriteKind ∧ e.level = level)) :
    quicEmitWrite [e] level data = [e, quicMkWrite level data] := by
  unfold quicEmitWrite
  simp [h]

theorem quicEmitWrite_nonempty : ∀ (events : List QuicEvent) (level : Nat) (data : Bytes),
    quicEmitWrite events level data ≠ [] := by
  intro events
  induction events with
  | nil => intro; simp [quicEmitWrite]
  | cons e rest ih =>
      intro level data
      cases rest with
      | nil =>
          intro h
          unfold quicEmitWrite at h
          by_cases hc : e.kind = quicWriteKind ∧ e.level = level
          · simp [hc] at h
          · simp [hc] at h
      | cons e2 rest2 =>
          have hstep : quicEmitWrite (e :: e2 :: rest2) level data =
              e :: quicEmitWrite (e2 :: rest2) level data := rfl
          rw [hstep]
          simp

-- NewSessionTicket framing ---------------------------------------------------

def quicEarlyDataExt : Bytes := u16b 42 ++ (u16b 4 ++ u32b 4294967295)

theorem quicEarlyDataExt_length : quicEarlyDataExt.length = 8 := by decide

def quicTicketExt (early : Bool) : Bytes :=
  u16b (if early then 8 else 0) ++ (if early then quicEarlyDataExt else [])

def quicTicketBody (lifetime ageAdd : Nat) (nonce label : Bytes) (early : Bool) : Bytes :=
  u32b lifetime ++
    (u32b ageAdd ++
      (u8b nonce.length ++
        (nonce ++
          (u16b label.length ++
            (label ++ quicTicketExt early)))))

def quicBuildNewSessionTicket (lifetime ageAdd : Nat) (nonce label : Bytes)
    (early : Bool) : Bytes :=
  tlsBuildHandshakeMessage 4 (quicTicketBody lifetime ageAdd nonce label early)

theorem quicTicketExt_length (early : Bool) : (quicTicketExt early).length = if early then 10 else 2 := by
  cases early <;> simp [quicTicketExt, quicEarlyDataExt_length, u16b_length]

theorem quicTicketBody_length (lifetime ageAdd : Nat) (nonce label : Bytes) (early : Bool) :
    (quicTicketBody lifetime ageAdd nonce label early).length =
      11 + nonce.length + label.length + (if early then 10 else 2) := by
  unfold quicTicketBody
  simp [List.length_append, quicTicketExt_length, u32b_length, u16b_length, u8b_length]
  omega

theorem quicBuildNewSessionTicket_length (lifetime ageAdd : Nat) (nonce label : Bytes)
    (early : Bool) :
    (quicBuildNewSessionTicket lifetime ageAdd nonce label early).length =
      4 + (quicTicketBody lifetime ageAdd nonce label early).length :=
  tlsBuildHandshakeMessage_length 4 _

theorem quicBuildNewSessionTicket_messageType (lifetime ageAdd : Nat) (nonce label : Bytes)
    (early : Bool) :
    quicMessageType (quicBuildNewSessionTicket lifetime ageAdd nonce label early) = 4 := by
  unfold quicBuildNewSessionTicket
  rw [quicMessageType_build]

theorem quicBuildNewSessionTicket_split (lifetime ageAdd : Nat) (nonce label : Bytes)
    (early : Bool) (rest : Bytes)
    (hbody : (quicTicketBody lifetime ageAdd nonce label early).length < 16777216) :
    quicSplitMessage (quicBuildNewSessionTicket lifetime ageAdd nonce label early ++ rest) =
      some (quicBuildNewSessionTicket lifetime ageAdd nonce label early, rest) :=
  tlsNextMessage_roundtrip 4 _ rest (by decide) hbody

def quicTicketLifetimeOk (lifetime : Nat) : Bool := decide (lifetime ≤ 604800)

theorem quicTicketLifetimeOk_iff (lifetime : Nat) :
    quicTicketLifetimeOk lifetime = true ↔ lifetime ≤ 604800 := by
  unfold quicTicketLifetimeOk; simp

def quicTicketEarlyValueOk (v : Nat) : Bool :=
  decide (v = 0 ∨ v = 4294967295)

theorem quicTicketEarlyValueOk_iff (v : Nat) :
    quicTicketEarlyValueOk v = true ↔ v = 0 ∨ v = 4294967295 := by
  unfold quicTicketEarlyValueOk; simp

theorem quicTicketEarlyValueOk_examples :
    quicTicketEarlyValueOk 0 = true ∧
    quicTicketEarlyValueOk 4294967295 = true ∧
    quicTicketEarlyValueOk 1 = false := by decide

-- EncryptedExtensions ALPN extension ----------------------------------------

def quicBuildAlpnExtension (proto : Bytes) : Bytes :=
  u16b (proto.length + 1) ++ (u8b proto.length ++ proto)

def quicParseAlpnExtension (ext : Bytes) : Option Bytes :=
  match dec16 ext with
  | none => none
  | some (listLen, r1) =>
      match dec8 r1 with
      | none => none
      | some (nameLen, r2) =>
          if listLen + 2 ≠ ext.length ∨ nameLen + 3 ≠ ext.length ∨ r2.length < nameLen then
            none
          else
            some (r2.take nameLen)

theorem quicParseAlpnExtension_roundtrip (proto : Bytes) (h : proto.length < 256) :
    quicParseAlpnExtension (quicBuildAlpnExtension proto) = some proto := by
  unfold quicParseAlpnExtension quicBuildAlpnExtension
  have hlist : proto.length + 1 < 65536 := by omega
  have hname : proto.length < 256 := h
  rw [dec16_append (proto.length + 1) _ hlist]
  simp only
  rw [dec8_append proto.length _ hname]
  simp only
  have hlen : (u8b proto.length ++ proto).length = proto.length + 1 := by
    simp [u8b]
  have hcond : ¬ ((proto.length + 1) + 2 ≠ (u16b (proto.length + 1) ++ (u8b proto.length ++ proto)).length ∨
      proto.length + 3 ≠ (u16b (proto.length + 1) ++ (u8b proto.length ++ proto)).length ∨
      proto.length < proto.length) := by
    have hL : (u16b (proto.length + 1) ++ (u8b proto.length ++ proto)).length = proto.length + 3 := by
      simp [u16b, u8b]
    rw [hL]
    simp
  simp only [hcond, ite_false]
  have htake : proto.take proto.length = proto := List.take_of_length_le (Nat.le_refl _)
  rw [htake]

theorem quicParseAlpnExtension_rejects_short :
    quicParseAlpnExtension [0, 1, 0, 2] = none := by decide

theorem quicParseAlpnExtension_rejects_empty : quicParseAlpnExtension [] = none := by decide

end QuicCore

-- ===========================================================================
-- 7. `x509.x`: RFC 5280 name constraints (DNS/email/URI/IP/directoryName),
--    URI host extraction, IP CIDR mask/prefix matching, self-issued pathLen
--    and name-constraint exemptions
-- ===========================================================================

section X509NameConstraints

def asciiCaseEqual (a b : Bytes) : Bool := decide (asciiLower a = asciiLower b)

theorem asciiCaseEqual_refl (a : Bytes) : asciiCaseEqual a a = true := by
  unfold asciiCaseEqual
  simp

theorem asciiCaseEqual_examples :
    asciiCaseEqual (bts "Example.TEST") (bts "example.test") = true ∧
    asciiCaseEqual (bts "A") (bts "B") = false := by
  decide

def dropLeadingDotsRev : Bytes → Bytes
  | [] => []
  | b :: bs => if b = 46 then dropLeadingDotsRev bs else b :: bs

def stripTrailingDots (bs : Bytes) : Bytes :=
  (dropLeadingDotsRev bs.reverse).reverse

theorem dropLeadingDotsRev_length_le : ∀ (bs : Bytes),
    (dropLeadingDotsRev bs).length ≤ bs.length
  | [] => by simp [dropLeadingDotsRev]
  | b :: bs => by
      unfold dropLeadingDotsRev
      split
      · have ih := dropLeadingDotsRev_length_le bs
        simp
        omega
      · simp

theorem stripTrailingDots_length_le (bs : Bytes) :
    (stripTrailingDots bs).length ≤ bs.length := by
  unfold stripTrailingDots
  have h := dropLeadingDotsRev_length_le bs.reverse
  simp only [List.length_reverse] at h ⊢
  exact h

theorem stripTrailingDots_examples :
    stripTrailingDots (bts "example.test.") = bts "example.test" ∧
    stripTrailingDots (bts "Example.COM..") = bts "Example.COM" ∧
    stripTrailingDots (bts "...") = [] ∧
    stripTrailingDots (bts ".example.test") = bts ".example.test" := by
  decide

-- DNS constraints (RFC 5280 4.2.1.10): non-leading-dot matches the exact name
-- or any name formed by adding labels on the left; a leading-dot constraint
-- matches subdomains only, never the apex.
def domainConstraintMatch (constraint name : Bytes) : Bool :=
  let c := asciiLower (stripTrailingDots constraint)
  let n := asciiLower (stripTrailingDots name)
  if c.isEmpty || n.isEmpty then false
  else if c.headD 0 = 46 then
    decide (c.length > 1) && decide (n.length > c.length) && bytesHasSuffix c n
  else if n = c then true
  else
    let suffix := 46 :: c
    decide (n.length > suffix.length) && bytesHasSuffix suffix n

theorem domainConstraintMatch_examples :
    domainConstraintMatch (bts "example.test") (bts "example.test") = true ∧
    domainConstraintMatch (bts "example.test") (bts "www.example.test") = true ∧
    domainConstraintMatch (bts "EXAMPLE.TEST.") (bts "WWW.Example.Test.") = true ∧
    domainConstraintMatch (bts ".example.test") (bts "a.example.test") = true ∧
    domainConstraintMatch (bts ".example.test") (bts "a.b.example.test") = true ∧
    domainConstraintMatch (bts ".example.test") (bts "example.test") = false ∧
    domainConstraintMatch (bts "example.test") (bts "badexample.test") = false ∧
    domainConstraintMatch (bts "example.test") (bts "example.test.evil") = false ∧
    domainConstraintMatch (bts "") (bts "example.test") = false ∧
    domainConstraintMatch (bts ".") (bts "example.test") = false := by
  decide

theorem domainConstraintMatch_empty_constraint_false (name : Bytes) :
    domainConstraintMatch [] name = false := by
  unfold domainConstraintMatch stripTrailingDots
  simp [dropLeadingDotsRev, asciiLower]

-- URI/email host and domain constraints: non-leading-dot is an exact host;
-- leading-dot matches one or more labels below the constraint and not the apex.
def hostConstraintMatch (constraint host : Bytes) : Bool :=
  let c := asciiLower (stripTrailingDots constraint)
  let h := asciiLower (stripTrailingDots host)
  if c.isEmpty || h.isEmpty then false
  else if c.headD 0 = 46 then
    decide (c.length > 1) && decide (h.length > c.length) && bytesHasSuffix c h
  else h = c

theorem hostConstraintMatch_examples :
    hostConstraintMatch (bts "example.test") (bts "EXAMPLE.TEST.") = true ∧
    hostConstraintMatch (bts "example.test") (bts "sub.example.test") = false ∧
    hostConstraintMatch (bts ".example.test") (bts "sub.example.test") = true ∧
    hostConstraintMatch (bts ".example.test") (bts "a.b.example.test") = true ∧
    hostConstraintMatch (bts ".example.test") (bts "example.test") = false ∧
    hostConstraintMatch (bts "") (bts "example.test") = false := by
  decide

def bytesContains (wanted : Nat) : Bytes → Bool
  | [] => false
  | b :: bs => decide (b = wanted) || bytesContains wanted bs

def lastAtAux (idx : Nat) (best : Option Nat) : Bytes → Option Nat
  | [] => best
  | b :: bs => lastAtAux (idx + 1) (if b = 64 then some idx else best) bs

def lastAt (bs : Bytes) : Option Nat := lastAtAux 0 none bs

def emailAddressValid (email : Bytes) : Bool :=
  match lastAt email with
  | some pos => decide (pos > 0) && decide (pos + 1 < email.length)
  | none => false

theorem emailAddressValid_examples :
    emailAddressValid (bts "root@example.test") = true ∧
    emailAddressValid (bts "no-at.example.test") = false ∧
    emailAddressValid (bts "@example.test") = false ∧
    emailAddressValid (bts "root@") = false := by
  decide

-- RFC 822 email constraints: complete mailbox (local part case-sensitive,
-- domain case-insensitive), exact host, or leading-dot domain subtree.
def emailConstraintMatch (constraint email : Bytes) : Bool :=
  let c := stripTrailingDots constraint
  if c.isEmpty || email.isEmpty then false
  else if bytesContains 64 c then
    match lastAt c, lastAt email with
    | some cat, some eat =>
        decide (cat > 0) && decide (cat + 1 < c.length) &&
        decide (eat > 0) && decide (eat + 1 < email.length) &&
        decide (c.take cat = email.take eat) &&
        decide (asciiLower (c.drop (cat + 1)) =
          asciiLower (stripTrailingDots (email.drop (eat + 1))))
    | _, _ => false
  else
    match lastAt email with
    | some eat =>
        decide (eat > 0) && decide (eat + 1 < email.length) &&
        hostConstraintMatch c (email.drop (eat + 1))
    | none => false

theorem emailConstraintMatch_examples :
    emailConstraintMatch (bts "root@example.test") (bts "root@example.test") = true ∧
    emailConstraintMatch (bts "root@example.test") (bts "root@EXAMPLE.TEST") = true ∧
    emailConstraintMatch (bts "root@example.test") (bts "Root@example.test") = false ∧
    emailConstraintMatch (bts "root@example.test") (bts "other@example.test") = false ∧
    emailConstraintMatch (bts "example.test") (bts "any@example.test") = true ∧
    emailConstraintMatch (bts "example.test") (bts "any@sub.example.test") = false ∧
    emailConstraintMatch (bts ".example.test") (bts "any@sub.example.test") = true ∧
    emailConstraintMatch (bts ".example.test") (bts "any@example.test") = false ∧
    emailConstraintMatch (bts "example.test") (bts "not-an-email") = false ∧
    emailConstraintMatch (bts "@example.test") (bts "a@example.test") = false ∧
    emailConstraintMatch (bts "root@") (bts "a@example.test") = false := by
  decide

-- URI host extraction with scheme check, userinfo (last '@' in authority),
-- bracketed IPv6 literal, port validation, and path/query/fragment delimiters.
def bytesSlice (bs : Bytes) (start stop : Nat) : Bytes :=
  (bs.drop start).take (stop - start)

def isSchemeByte (b : Nat) : Bool :=
  isAlnumB b || decide (b = 43) || decide (b = 45) || decide (b = 46)

def scanSchemeColon (uri : Bytes) : Nat → Nat → Nat
  | i, 0 => uri.length
  | i, fuel + 1 =>
      if i ≥ uri.length then uri.length
      else
        let b := uri.getD i 0
        if b = 58 then i
        else if isSchemeByte b then scanSchemeColon uri (i + 1) fuel
        else uri.length

def uriAuthorityEnd (uri : Bytes) : Nat → Nat → Nat
  | pos, 0 => pos
  | pos, fuel + 1 =>
      if pos ≥ uri.length then pos
      else
        let b := uri.getD pos 0
        if b = 47 || b = 63 || b = 35 then pos
        else uriAuthorityEnd uri (pos + 1) fuel

def uriFindLastAt (uri : Bytes) (stop : Nat) : Nat → Nat → Option Nat → Option Nat
  | pos, 0, best => best
  | pos, fuel + 1, best =>
      if pos ≥ stop then best
      else
        let best' := if uri.getD pos 0 = 64 then some pos else best
        uriFindLastAt uri stop (pos + 1) fuel best'

def uriLastAt (uri : Bytes) (start stop : Nat) : Option Nat :=
  uriFindLastAt uri stop start (stop - start + 1) none

def uriFindByte (uri : Bytes) (wanted stop : Nat) : Nat → Nat → Option Nat
  | pos, 0 => none
  | pos, fuel + 1 =>
      if pos ≥ stop then none
      else if uri.getD pos 0 = wanted then some pos
      else uriFindByte uri wanted stop (pos + 1) fuel

def uriDigitsOkAux (uri : Bytes) (stop : Nat) : Nat → Nat → Bool
  | pos, 0 => true
  | pos, fuel + 1 =>
      if pos ≥ stop then true
      else
        let b := uri.getD pos 0
        if decide (48 ≤ b) && decide (b ≤ 57) then
          uriDigitsOkAux uri stop (pos + 1) fuel
        else false

def uriDigitsOk (uri : Bytes) (start stop : Nat) : Bool :=
  uriDigitsOkAux uri stop start (stop - start + 1)

def uriHost (uri : Bytes) : Bytes :=
  let n := uri.length
  if n = 0 then []
  else
    let first := uri.getD 0 0
    if !isAlphaB first then []
    else
      let i := scanSchemeColon uri 1 n
      if i ≥ n then []
      else if decide (i + 2 ≥ n) then []
      else if uri.getD i 0 != 58 || uri.getD (i + 1) 0 != 47 ||
          uri.getD (i + 2) 0 != 47 then []
      else
        let start := i + 3
        if decide (start ≥ n) then []
        else
          let authEnd := uriAuthorityEnd uri start n
          if decide (authEnd ≤ start) then []
          else
            let hs :=
              match uriLastAt uri start authEnd with
              | some k => k + 1
              | none => start
            if decide (hs ≥ authEnd) then []
            else if uri.getD hs 0 = 91 then
              match uriFindByte uri 93 authEnd (hs + 1) (authEnd - hs) with
              | none => []
              | some close =>
                  if decide (close ≤ hs + 1) then []
                  else if decide (close + 1 < authEnd) then
                    if uri.getD (close + 1) 0 = 58 &&
                        uriDigitsOk uri (close + 2) authEnd then
                      bytesSlice uri (hs + 1) close
                    else []
                  else bytesSlice uri (hs + 1) close
            else
              match uriFindByte uri 58 authEnd hs (authEnd - hs) with
              | none =>
                  if decide (authEnd ≤ hs) then [] else bytesSlice uri hs authEnd
              | some colon =>
                  if (uriFindByte uri 58 authEnd (colon + 1) (authEnd - colon)).isSome then []
                  else if decide (colon ≤ hs) then []
                  else if !uriDigitsOk uri (colon + 1) authEnd then []
                  else bytesSlice uri hs colon

theorem uriHost_examples :
    uriHost (bts "https://example.test/path") = bts "example.test" ∧
    uriHost (bts "https://user:pass@example.test:8443/path?x=1#f") = bts "example.test" ∧
    uriHost (bts "spiffe://svc.example.test/workload") = bts "svc.example.test" ∧
    uriHost (bts "https://[2001:db8::1]:443/x") = bts "2001:db8::1" ∧
    uriHost (bts "https://example.test?x=1") = bts "example.test" ∧
    uriHost (bts "https://example.test#frag") = bts "example.test" ∧
    uriHost (bts "mailto:ops@example.test") = [] ∧
    uriHost (bts "https:///path") = [] ∧
    uriHost (bts "https://example.test:abc/") = [] ∧
    uriHost (bts "1http://example.test/") = [] := by
  decide

def splitDotsAux (cur : Bytes) (acc : List Bytes) : Bytes → List Bytes
  | [] => cur.reverse :: acc
  | b :: bs =>
      if b = 46 then splitDotsAux [] (cur.reverse :: acc) bs
      else splitDotsAux (b :: cur) acc bs

def splitDots (bs : Bytes) : List Bytes :=
  (splitDotsAux [] [] bs).reverse

def allDigitsB (bs : Bytes) : Bool :=
  bs.all isDigitB

def isIPv4LiteralShape (bs : Bytes) : Bool :=
  let labels := splitDots bs
  decide (labels.length = 4) && labels.all (fun l => !l.isEmpty && allDigitsB l)

def labelOk (l : Bytes) : Bool :=
  !l.isEmpty && decide (l.length ≤ 63) &&
  !(l.headD 0 == 45) && !(l.getD (l.length - 1) 0 == 45) &&
  l.all (fun b =>
    isDigitB b || (decide (97 ≤ b) && decide (b ≤ 122)) || b == 45)

def uriHostValid (host : Bytes) : Bool :=
  let h := asciiLower (stripTrailingDots host)
  if h.isEmpty then false
  else if bytesContains 58 h then false
  else if isIPv4LiteralShape h then false
  else if !bytesContains 46 h then false
  else (splitDots h).all labelOk

theorem uriHostValid_examples :
    uriHostValid (bts "example.test") = true ∧
    uriHostValid (bts "EXAMPLE.TEST.") = true ∧
    uriHostValid (bts "192.0.2.1") = false ∧
    uriHostValid (bts "2001:db8::1") = false ∧
    uriHostValid (bts "localhost") = false ∧
    uriHostValid (bts "-bad.test") = false ∧
    uriHostValid (bts "bad-.test") = false ∧
    uriHostValid (bts "bad..test") = false ∧
    uriHostValid (bts "") = false := by
  decide

def uriConstraintMatch (constraint uri : Bytes) : Bool :=
  let host := uriHost uri
  if uriHostValid host then hostConstraintMatch constraint host else false

theorem uriConstraintMatch_examples :
    uriConstraintMatch (bts "example.test") (bts "https://example.test/x") = true ∧
    uriConstraintMatch (bts "example.test") (bts "https://sub.example.test/x") = false ∧
    uriConstraintMatch (bts ".example.test") (bts "https://sub.example.test/x") = true ∧
    uriConstraintMatch (bts ".example.test") (bts "https://a.b.example.test/x") = true ∧
    uriConstraintMatch (bts ".example.test") (bts "https://example.test/x") = false ∧
    uriConstraintMatch (bts ".example.test") (bts "mailto:ops@a.example.test") = false ∧
    uriConstraintMatch (bts ".example.test") (bts "https://192.0.2.1/") = false ∧
    uriConstraintMatch (bts "example.test")
      (bts "https://user:pass@example.test:8443/path") = true := by
  decide

-- Constraint text validation (x509_constraint_text_ok): DNS/email/URI text
-- payloads must be non-empty, not dot-only, have a well-formed mailbox when
-- '@' is present for email constraints, and URI constraints must be plain
-- host/domain strings without URI delimiters.
def constraintTextOk (kind : Nat) (text : Bytes) : Bool :=
  let trimmed := stripTrailingDots text
  if text.isEmpty || trimmed.isEmpty then false
  else if trimmed.headD 0 == 46 && decide (trimmed.length ≤ 1) then false
  else if kind == 1 && bytesContains 64 trimmed then
    match lastAt trimmed with
    | some pos => decide (pos > 0) && decide (pos + 1 < trimmed.length)
    | none => false
  else if kind == 2 then
    trimmed.all (fun b =>
      b != 47 && b != 58 && b != 64 && b != 63 && b != 35)
  else true

theorem constraintTextOk_examples :
    constraintTextOk 0 (bts ".example.test") = true ∧
    constraintTextOk 0 (bts "example.test") = true ∧
    constraintTextOk 0 (bts "") = false ∧
    constraintTextOk 0 (bts ".") = false ∧
    constraintTextOk 1 (bts "root@example.test") = true ∧
    constraintTextOk 1 (bts "@example.test") = false ∧
    constraintTextOk 1 (bts "root@") = false ∧
    constraintTextOk 2 (bts ".example.test") = true ∧
    constraintTextOk 2 (bts "https://example.test") = false ∧
    constraintTextOk 2 (bts "mailto:a@example.test") = false := by
  decide

-- IPv4/IPv6 CIDR masks and prefix containment.  `maskPrefixLen` models
-- x509_ip_mask_prefix_len (option none = non-contiguous/invalid mask), and
-- `cidrContains` models byte-level family/length/bits containment performed in
-- source by netip.parse_addr/parse_prefix/prefix_contains.
def bitVal (byte bit : Nat) : Bool :=
  decide ((byte / 2 ^ bit) % 2 = 1)

def byteBits (byte : Nat) : List Bool :=
  [bitVal byte 7, bitVal byte 6, bitVal byte 5, bitVal byte 4,
   bitVal byte 3, bitVal byte 2, bitVal byte 1, bitVal byte 0]

def maskBits : Bytes → List Bool
  | [] => []
  | b :: bs => byteBits b ++ maskBits bs

def prefixFold (seenZero : Bool) (count : Nat) : List Bool → Option Nat
  | [] => some count
  | bit :: rest =>
      match bit, seenZero with
      | true, true => none
      | true, false => prefixFold false (count + 1) rest
      | false, _ => prefixFold true count rest

def maskPrefixLen (mask : Bytes) : Option Nat :=
  prefixFold false 0 (maskBits mask)

theorem byteBits_length (byte : Nat) : (byteBits byte).length = 8 := rfl

theorem maskBits_length : ∀ (mask : Bytes), (maskBits mask).length = mask.length * 8
  | [] => rfl
  | b :: bs => by
      have ih := maskBits_length bs
      simp [maskBits, byteBits_length, ih]
      omega

theorem prefixFold_le : ∀ (bs : List Bool) (seenZero : Bool) (count n : Nat),
    prefixFold seenZero count bs = some n → n ≤ count + bs.length
  | [], seenZero, count, n, h => by
      simp [prefixFold] at h
      omega
  | bit :: rest, seenZero, count, n, h => by
      cases bit with
      | false =>
          simp [prefixFold] at h
          have ih := prefixFold_le rest true count n h
          simp
          omega
      | true =>
          cases seenZero with
          | true =>
              simp [prefixFold] at h
          | false =>
              simp [prefixFold] at h
              have ih := prefixFold_le rest false (count + 1) n h
              simp
              omega

theorem maskPrefixLen_le (mask : Bytes) (n : Nat)
    (h : maskPrefixLen mask = some n) : n ≤ mask.length * 8 := by
  unfold maskPrefixLen at h
  have hle := prefixFold_le (maskBits mask) false 0 n h
  rw [maskBits_length] at hle
  simpa using hle

theorem maskPrefixLen_examples :
    maskPrefixLen [255, 0, 0, 0] = some 8 ∧
    maskPrefixLen [255, 255, 255, 0] = some 24 ∧
    maskPrefixLen [255, 255, 255, 255] = some 32 ∧
    maskPrefixLen [0] = some 0 ∧
    maskPrefixLen [] = some 0 ∧
    maskPrefixLen [128] = some 1 ∧
    maskPrefixLen [255, 0, 255, 0] = none ∧
    maskPrefixLen [255, 255, 0, 1] = none := by
  decide

def cidrContains (network addr : Bytes) (prefixLen : Nat) : Bool :=
  if network.length = addr.length then
    if prefixLen ≤ network.length * 8 then
      decide ((maskBits network).take prefixLen = (maskBits addr).take prefixLen)
    else false
  else false

theorem cidrContains_self (bs : Bytes) (prefixLen : Nat)
    (h : prefixLen ≤ bs.length * 8) : cidrContains bs bs prefixLen = true := by
  unfold cidrContains
  simp [h]

theorem cidrContains_ipv4_examples :
    cidrContains [192, 0, 2, 0] [192, 0, 2, 5] 24 = true ∧
    cidrContains [192, 0, 2, 0] [192, 0, 3, 5] 24 = false ∧
    cidrContains [10, 0, 0, 0] [10, 9, 8, 7] 8 = true ∧
    cidrContains [192, 0, 2, 1] [192, 0, 2, 1] 32 = true ∧
    cidrContains [192, 0, 2, 0] [192, 0, 2, 1] 32 = false ∧
    cidrContains [0, 0, 0, 0] [203, 0, 113, 7] 0 = true ∧
    cidrContains [192, 0, 2, 0] [192, 0, 2, 5] 33 = false ∧
    cidrContains [192, 0, 2, 0] (List.replicate 16 0) 24 = false := by
  decide

def ipv6Net : Bytes := [32, 1, 13, 184] ++ List.replicate 12 0
def ipv6AddrIn : Bytes := [32, 1, 13, 184] ++ List.replicate 11 0 ++ [1]
def ipv6AddrOut : Bytes := [32, 1, 13, 185] ++ List.replicate 11 0 ++ [1]

theorem cidrContains_ipv6_examples :
    cidrContains ipv6Net ipv6AddrIn 32 = true ∧
    cidrContains ipv6Net ipv6AddrOut 32 = false ∧
    cidrContains ipv6Net ipv6AddrIn 128 = false := by
  decide

def constraintValueValid (kind : Nat) (value : Bytes) : Bool :=
  if kind == 1 then emailAddressValid value
  else if kind == 2 then uriHostValid (uriHost value)
  else true

theorem constraintValueValid_examples :
    constraintValueValid 0 (bts "anything") = true ∧
    constraintValueValid 1 (bts "root@example.test") = true ∧
    constraintValueValid 1 (bts "no-at") = false ∧
    constraintValueValid 2 (bts "https://example.test/x") = true ∧
    constraintValueValid 2 (bts "mailto:ops@example.test") = false := by
  decide

-- DirectoryName constraints and DN equality over the supported PkixName
-- fields plus extra attributes.
def listHasCI (x : Bytes) : List Bytes → Bool
  | [] => false
  | y :: ys => asciiCaseEqual x y || listHasCI x ys

def listSubsetCI : List Bytes → List Bytes → Bool
  | [], _ => true
  | x :: xs, ys => listHasCI x ys && listSubsetCI xs ys

theorem listHasCI_mono (x z : Bytes) (ys : List Bytes)
    (h : listHasCI x ys = true) : listHasCI x (z :: ys) = true := by
  simp [listHasCI, h]

theorem listSubsetCI_mono_cons (xs ys : List Bytes) (z : Bytes)
    (h : listSubsetCI xs ys = true) : listSubsetCI xs (z :: ys) = true := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      unfold listSubsetCI at h ⊢
      rw [Bool.and_eq_true] at h ⊢
      exact ⟨listHasCI_mono x z ys h.1, ih h.2⟩

theorem listSubsetCI_self : ∀ (xs : List Bytes), listSubsetCI xs xs = true
  | [] => rfl
  | x :: xs => by
      unfold listSubsetCI
      rw [Bool.and_eq_true]
      constructor
      · simp [listHasCI, asciiCaseEqual]
      · exact listSubsetCI_mono_cons xs xs x (listSubsetCI_self xs)

def nameFieldMatch (constraintField subjectField : Bytes) : Bool :=
  constraintField.isEmpty || asciiCaseEqual constraintField subjectField

def nameBlank (n : PkixName) : Bool :=
  n.commonName.isEmpty && n.country.isEmpty && n.locality.isEmpty &&
  n.province.isEmpty && n.organization.isEmpty && n.organizationalUnit.isEmpty &&
  n.serialNumber.isEmpty && n.streetAddress.isEmpty && n.postalCode.isEmpty &&
  n.extraNames.isEmpty

def nameFieldsEqual (a b : PkixName) : Bool :=
  asciiCaseEqual a.commonName b.commonName &&
  asciiCaseEqual a.country b.country &&
  asciiCaseEqual a.locality b.locality &&
  asciiCaseEqual a.province b.province &&
  asciiCaseEqual a.organization b.organization &&
  asciiCaseEqual a.organizationalUnit b.organizationalUnit &&
  asciiCaseEqual a.serialNumber b.serialNumber &&
  asciiCaseEqual a.streetAddress b.streetAddress &&
  asciiCaseEqual a.postalCode b.postalCode

def directoryNameMatches (constraint subject : PkixName) : Bool :=
  if nameBlank constraint then true
  else if nameBlank subject then false
  else
    nameFieldMatch constraint.commonName subject.commonName &&
    nameFieldMatch constraint.country subject.country &&
    nameFieldMatch constraint.locality subject.locality &&
    nameFieldMatch constraint.province subject.province &&
    nameFieldMatch constraint.organization subject.organization &&
    nameFieldMatch constraint.organizationalUnit subject.organizationalUnit &&
    nameFieldMatch constraint.serialNumber subject.serialNumber &&
    nameFieldMatch constraint.streetAddress subject.streetAddress &&
    nameFieldMatch constraint.postalCode subject.postalCode &&
    listSubsetCI constraint.extraNames subject.extraNames

def nameEqual (a b : PkixName) : Bool :=
  nameFieldsEqual a b &&
  decide (a.extraNames.length = b.extraNames.length) &&
  listSubsetCI a.extraNames b.extraNames &&
  listSubsetCI b.extraNames a.extraNames

def isSelfIssued (subject issuer : PkixName) : Bool :=
  !nameBlank subject && nameEqual subject issuer

theorem directoryNameMatches_empty_constraint (subject : PkixName) :
    directoryNameMatches {} subject = true := by
  unfold directoryNameMatches nameBlank
  simp

def usaOrgName : PkixName :=
  { country := bts "US", organization := bts "X Test Org" }

theorem directoryNameMatches_examples :
    directoryNameMatches usaOrgName
      { commonName := bts "leaf", country := bts "US", organization := bts "X Test Org" } = true ∧
    directoryNameMatches usaOrgName
      { commonName := bts "leaf", country := bts "us", organization := bts "x test org" } = true ∧
    directoryNameMatches usaOrgName
      { commonName := bts "leaf", country := bts "US", organization := bts "Other" } = false ∧
    directoryNameMatches { commonName := bts "Blocked" }
      { commonName := bts "Blocked", country := bts "US" } = true ∧
    directoryNameMatches { commonName := bts "Blocked" }
      { commonName := bts "Allowed", country := bts "US" } = false ∧
    directoryNameMatches {}
      { commonName := bts "leaf" } = true ∧
    directoryNameMatches usaOrgName {} = false := by
  decide

theorem nameEqual_refl (n : PkixName) : nameEqual n n = true := by
  unfold nameEqual nameFieldsEqual
  simp [asciiCaseEqual, listSubsetCI_self]

theorem nameEqual_examples :
    nameEqual { commonName := bts "A", country := bts "US" }
      { commonName := bts "a", country := bts "us" } = true ∧
    nameEqual { commonName := bts "A", country := bts "US" }
      { commonName := bts "B", country := bts "US" } = false := by
  decide

theorem isSelfIssued_examples :
    isSelfIssued { commonName := bts "A" } { commonName := bts "a" } = true ∧
    isSelfIssued { commonName := bts "A" } { commonName := bts "B" } = false ∧
    isSelfIssued {} {} = false := by
  decide

-- Self-issued exception for NameConstraints (skipped for non-final
-- certificates, still applied to the final certificate) and pathLen counting
-- (self-issued intermediate certificates are not counted).
def shouldCheckNameConstraints (isSelfIssuedCert isLeaf : Bool) : Bool :=
  !(isSelfIssuedCert && !isLeaf)

theorem shouldCheckNameConstraints_examples :
    shouldCheckNameConstraints true false = false ∧
    shouldCheckNameConstraints true true = true ∧
    shouldCheckNameConstraints false false = true ∧
    shouldCheckNameConstraints false true = true := by
  decide

theorem shouldCheckNameConstraints_iff (isSelfIssuedCert isLeaf : Bool) :
    shouldCheckNameConstraints isSelfIssuedCert isLeaf = true ↔
      (isSelfIssuedCert = false ∨ isLeaf = true) := by
  cases isSelfIssuedCert <;> cases isLeaf <;> decide

def countNonSelfIssued : List Bool → Nat
  | [] => 0
  | b :: bs => (if b then 0 else 1) + countNonSelfIssued bs

theorem countNonSelfIssued_le_length : ∀ (flags : List Bool),
    countNonSelfIssued flags ≤ flags.length
  | [] => by simp [countNonSelfIssued]
  | b :: bs => by
      have ih := countNonSelfIssued_le_length bs
      cases b <;> simp [countNonSelfIssued] <;> omega

def pathLenExceeded (maxPathLen : Nat) (maxPathLenZero : Bool) (count : Nat) : Bool :=
  if maxPathLenZero then decide (count > 0)
  else decide (maxPathLen > 0) && decide (count > maxPathLen)

theorem pathLenExceeded_examples :
    pathLenExceeded 0 true 0 = false ∧
    pathLenExceeded 0 true 1 = true ∧
    pathLenExceeded 1 false 0 = false ∧
    pathLenExceeded 1 false 1 = false ∧
    pathLenExceeded 1 false 2 = true ∧
    pathLenExceeded 0 false 0 = false := by
  decide

theorem pathLenExceeded_self_issued_counts :
    countNonSelfIssued [true] = 0 ∧
    countNonSelfIssued [false] = 1 ∧
    countNonSelfIssued [false, true] = 1 ∧
    countNonSelfIssued [true, false, true] = 1 ∧
    pathLenExceeded 0 true (countNonSelfIssued [true]) = false ∧
    pathLenExceeded 0 true (countNonSelfIssued [false]) = true ∧
    pathLenExceeded 1 false (countNonSelfIssued [false, true]) = false ∧
    pathLenExceeded 1 false (countNonSelfIssued [false, false]) = true := by
  decide

-- Excluded subtrees take precedence over permitted subtrees; a permitted list
-- requires at least one matching subtree.
def nameAllowedByConstraints (excludedMatch permittedMatch hasPermitted : Bool) : Bool :=
  !excludedMatch && (!hasPermitted || permittedMatch)

theorem nameAllowed_excluded_wins (permittedMatch hasPermitted : Bool) :
    nameAllowedByConstraints true permittedMatch hasPermitted = false := by
  unfold nameAllowedByConstraints
  simp

theorem nameAllowed_examples :
    nameAllowedByConstraints false false true = false ∧
    nameAllowedByConstraints false true true = true ∧
    nameAllowedByConstraints false false false = true ∧
    nameAllowedByConstraints true true true = false := by
  decide

end X509NameConstraints

-- ===========================================================================
-- 7. X.509 CA EKU, policy constraints, self-issued counters, path search
-- ===========================================================================

section X509PolicyChain

-- Extended-key-usage chain model: a certificate with no EKU extension imposes
-- no restriction; anyExtendedKeyUsage (0) imposes no restriction; otherwise
-- every requested usage must be present. A request containing usage 0 accepts
-- any chain. This mirrors x509_chain_check_key_usages in x509.x.
def anyEKU : Nat := 0

def natInList (x : Nat) : List Nat → Bool
  | [] => false
  | y :: ys => decide (x = y) || natInList x ys

theorem natInList_cons_self (x : Nat) (xs : List Nat) :
    natInList x (x :: xs) = true := by
  simp [natInList]

theorem natInList_iff_mem (x : Nat) : ∀ (xs : List Nat),
    natInList x xs = true ↔ x ∈ xs
  | [] => by simp [natInList]
  | y :: ys => by
      unfold natInList
      by_cases h : x = y
      · subst h
        simp
      · simp [h, natInList_iff_mem x ys]

def ekuCertOk (hasExt : Bool) (certEku : List Nat) (usages : List Nat) : Bool :=
  !hasExt || natInList anyEKU certEku || usages.all (fun u => natInList u certEku)

def ekuChainOk (certs : List (Bool × List Nat)) (usages : List Nat) : Bool :=
  usages.isEmpty || natInList anyEKU usages ||
    certs.all (fun c => ekuCertOk c.1 c.2 usages)

theorem ekuChainOk_nil (usages : List Nat) : ekuChainOk [] usages = true := by
  unfold ekuChainOk
  simp

theorem ekuChainOk_empty_usages (certs : List (Bool × List Nat)) :
    ekuChainOk certs [] = true := by
  unfold ekuChainOk
  simp

theorem ekuChainOk_any_requested (certs : List (Bool × List Nat)) (usages : List Nat)
    (h : natInList anyEKU usages = true) : ekuChainOk certs usages = true := by
  unfold ekuChainOk
  simp [h]

theorem ekuCertOk_no_extension (certEku usages : List Nat) :
    ekuCertOk false certEku usages = true := by
  unfold ekuCertOk
  simp

theorem ekuCertOk_any_ext (certEku usages : List Nat)
    (h : natInList anyEKU certEku = true) :
    ekuCertOk true certEku usages = true := by
  unfold ekuCertOk
  simp [h]

theorem ekuCertOk_all_usages (certEku usages : List Nat)
    (h : usages.all (fun u => natInList u certEku) = true) :
    ekuCertOk true certEku usages = true := by
  unfold ekuCertOk
  simp [h]

def ekuNoExt : Bool × List Nat := (false, [])
def ekuServer : Bool × List Nat := (true, [1])
def ekuClient : Bool × List Nat := (true, [2])
def ekuAny : Bool × List Nat := (true, [0])

theorem ekuChainOk_examples :
    ekuChainOk [ekuServer] [1] = true ∧
    ekuChainOk [ekuServer] [2] = false ∧
    ekuChainOk [ekuNoExt] [1] = true ∧
    ekuChainOk [ekuAny] [1, 2] = true ∧
    ekuChainOk [ekuNoExt, ekuServer] [1] = true ∧
    ekuChainOk [ekuNoExt, ekuServer] [2] = false ∧
    ekuChainOk [ekuNoExt, ekuAny] [1, 2] = true ∧
    ekuChainOk [ekuServer, ekuAny] [2] = false ∧
    ekuChainOk [ekuNoExt, (true, [])] [1] = false ∧
    ekuChainOk [ekuServer] [0, 2] = true := by
  decide

-- Policy processing helpers (top-down concrete-policy model). OID 0 stands for
-- anyPolicy (2.5.29.32.0); concrete policies are positive Nat labels.
def anyPolicyOid : Nat := 0

def policyIntersect (active certPolicies : List Nat) (anyAllowed : Bool) : List Nat :=
  active.filter (fun p =>
    natInList p certPolicies || (anyAllowed && natInList anyPolicyOid certPolicies))

theorem policyIntersect_subset (active certPolicies : List Nat) (anyAllowed : Bool) (p : Nat)
    (h : natInList p (policyIntersect active certPolicies anyAllowed) = true) :
    natInList p active = true := by
  unfold policyIntersect at h
  rw [natInList_iff_mem] at h
  rw [List.mem_filter] at h
  exact (natInList_iff_mem p active).mpr h.1

theorem policyIntersect_any_allowed (active certPolicies : List Nat) (p : Nat)
    (hp : natInList p active = true) (hany : natInList anyPolicyOid certPolicies = true) :
    natInList p (policyIntersect active certPolicies true) = true := by
  unfold policyIntersect
  rw [natInList_iff_mem]
  rw [List.mem_filter]
  constructor
  · exact (natInList_iff_mem p active).mp hp
  · simp [hany]

theorem policyIntersect_any_inhibited (active certPolicies : List Nat) (p : Nat)
    (hno : natInList p certPolicies = false) :
    natInList p (policyIntersect active certPolicies false) = false := by
  unfold policyIntersect
  cases h : natInList p (List.filter (fun q => natInList q certPolicies || (false && natInList anyPolicyOid certPolicies)) active) with
  | false => rfl
  | true =>
      exfalso
      have hm : p ∈ List.filter (fun q => natInList q certPolicies || (false && natInList anyPolicyOid certPolicies)) active :=
        (natInList_iff_mem p _).mp h
      rw [List.mem_filter] at hm
      rcases hm with ⟨_, hc⟩
      simp [hno] at hc

theorem policyIntersect_examples :
    policyIntersect [1] [0] true = [1] ∧
    policyIntersect [1] [0] false = [] ∧
    policyIntersect [1, 2] [2] false = [2] ∧
    policyIntersect [1] [1, 0] false = [1] ∧
    policyIntersect [1, 2] [0] true = [1, 2] := by
  decide

def mapTargets (p : Nat) : List (Nat × Nat) → List Nat
  | [] => []
  | (a, b) :: rest => if a = p then b :: mapTargets p rest else mapTargets p rest

def applyPolicyMaps (active : List Nat) (maps : List (Nat × Nat)) (mappingAllowed : Bool) : List Nat :=
  if !mappingAllowed then active
  else active.flatMap (fun p =>
    let ts := mapTargets p maps
    if ts.isEmpty then [p] else ts)

theorem applyPolicyMaps_disabled (active : List Nat) (maps : List (Nat × Nat)) :
    applyPolicyMaps active maps false = active := by
  unfold applyPolicyMaps
  simp

theorem applyPolicyMaps_examples :
    applyPolicyMaps [1] [(1, 2)] false = [1] ∧
    applyPolicyMaps [1] [(1, 2)] true = [2] ∧
    applyPolicyMaps [1] [(1, 2), (1, 3)] true = [2, 3] ∧
    applyPolicyMaps [1, 2] [(1, 3)] true = [3, 2] ∧
    policyIntersect (applyPolicyMaps [1] [(1, 2)] true) [2] false = [2] ∧
    policyIntersect (applyPolicyMaps [1] [(1, 2)] false) [2] false = [] := by
  decide

-- Skip-cert counters use `Option Nat`: none = not required/unrestricted,
-- some n = remaining certificates before the constraint takes effect.
def counterMin (cur : Option Nat) (k : Nat) : Option Nat :=
  match cur with
  | none => some k
  | some c => some (if k < c then k else c)

def counterDecrement (cur : Option Nat) (selfIssued : Bool) : Option Nat :=
  if selfIssued then cur
  else
    match cur with
    | none => none
    | some c => some (if c > 0 then c - 1 else 0)

def explicitRequired (cur : Option Nat) : Bool :=
  match cur with
  | some 0 => true
  | _ => false

theorem counterMin_none (k : Nat) : counterMin none k = some k := by
  rfl

theorem counterMin_some (c k : Nat) :
    counterMin (some c) k = some (if k < c then k else c) := by
  rfl

theorem counterDecrement_self (cur : Option Nat) :
    counterDecrement cur true = cur := by
  unfold counterDecrement
  simp

theorem counterDecrement_none_false :
    counterDecrement none false = none := by
  rfl

theorem counterDecrement_zero :
    counterDecrement (some 0) false = some 0 := by
  unfold counterDecrement
  simp

theorem counterDecrement_succ (n : Nat) :
    counterDecrement (some (n + 1)) false = some n := by
  unfold counterDecrement
  simp

theorem explicitRequired_iff (cur : Option Nat) :
    explicitRequired cur = true ↔ cur = some 0 := by
  cases cur with
  | none => simp [explicitRequired]
  | some n => cases n with
      | zero => simp [explicitRequired]
      | succ m => simp [explicitRequired]

theorem self_issued_counter_examples :
    counterDecrement (counterDecrement (some 2) true) false = some 1 ∧
    counterDecrement (counterDecrement (some 2) false) false = some 0 ∧
    explicitRequired (counterDecrement (counterDecrement (some 2) true) false) = false ∧
    explicitRequired (counterDecrement (counterDecrement (some 2) false) false) = true ∧
    counterMin none 2 = some 2 ∧
    counterMin (some 5) 2 = some 2 ∧
    counterMin (some 1) 3 = some 1 := by
  decide

-- Blank-subject directoryName hardening: a non-empty permitted directoryName
-- constraint rejects a blank subject; the empty DN constraint matches all.
theorem directoryNameMatches_blank_subject :
    directoryNameMatches usaOrgName {} = false ∧
    directoryNameMatches {} {} = true := by
  decide

-- Path search helpers: a candidate is usable only when names match, the
-- signature verifies, and the certificate was not already visited; searching
-- all branches succeeds iff some branch succeeds (backtracking model).
def candidateCompatible (issuerMatch sigOk visited : Bool) : Bool :=
  issuerMatch && sigOk && !visited

theorem candidateCompatible_iff (issuerMatch sigOk visited : Bool) :
    candidateCompatible issuerMatch sigOk visited = true ↔
      issuerMatch = true ∧ sigOk = true ∧ visited = false := by
  cases issuerMatch <;> cases sigOk <;> cases visited <;> decide

theorem candidateCompatible_visited_false (issuerMatch sigOk : Bool) :
    candidateCompatible issuerMatch sigOk true = false := by
  cases issuerMatch <;> cases sigOk <;> decide

def searchBranches : List Bool → Bool
  | [] => false
  | b :: bs => b || searchBranches bs

theorem searchBranches_true_iff (bs : List Bool) :
    searchBranches bs = true ↔ ∃ b ∈ bs, b = true := by
  induction bs with
  | nil => simp [searchBranches]
  | cons b bs ih =>
      unfold searchBranches
      cases b with
      | true => simp
      | false => simp [ih]

theorem searchBranches_examples :
    searchBranches [] = false ∧
    searchBranches [false, true, false] = true ∧
    searchBranches [false, false] = false := by
  decide

end X509PolicyChain

-- ===========================================================================
-- 8. X.509 parser hardening: strict DER INTEGER/BOOLEAN/time validation,
--    key-usage BIT STRING validation, TBS/outer signature algorithm equality,
--    directoryName SAN constraint matching, legacy email fallback,
--    strict ASCII constraint handling, and EKU non-emptiness
-- ===========================================================================

section X509ParserHardening

-- Strict DER positive INTEGER content: non-empty, non-negative (high bit of
-- the first octet clear), and minimal (a leading 0x00 pad is allowed only
-- when the next octet has its high bit set).
def derIntContentOk : Bytes → Bool
  | [] => false
  | [b] => decide (b % 256 < 128)
  | b0 :: b1 :: _ =>
      decide (b0 % 256 < 128) && decide (b0 % 256 ≠ 0 ∨ 128 ≤ b1 % 256)

theorem derIntContentOk_empty : derIntContentOk [] = false := rfl

theorem derIntContentOk_single (b : Nat) :
    derIntContentOk [b] = true ↔ b % 256 < 128 := by
  unfold derIntContentOk
  simp

theorem derIntContentOk_negative (b : Nat) (rest : Bytes) (h : 128 ≤ b % 256) :
    derIntContentOk (b :: rest) = false := by
  have hnot : ¬ (b % 256 < 128) := by omega
  cases rest with
  | nil => simp [derIntContentOk, hnot]
  | cons b1 tail => simp [derIntContentOk, hnot]

theorem derIntContentOk_nonminimal :
    derIntContentOk [0, 127] = false ∧ derIntContentOk [0, 0] = false := by
  decide

theorem derIntContentOk_examples :
    derIntContentOk [0] = true ∧ derIntContentOk [127] = true ∧
    derIntContentOk [0, 128] = true ∧ derIntContentOk [1, 0] = true := by
  decide

-- Strict DER BOOLEAN content must be exactly 0x00 or 0xFF.
def derBoolContentOk (bs : Bytes) : Bool :=
  bs == [0] || bs == [255]

theorem derBoolContentOk_examples :
    derBoolContentOk [0] = true ∧ derBoolContentOk [255] = true ∧
    derBoolContentOk [1] = false ∧ derBoolContentOk [] = false := by
  decide

-- TBS and outer signatureAlgorithm identifiers are compared byte-for-byte.
def sigAlgIdentifierMatch (inner outer : Bytes) : Bool := inner == outer

theorem sigAlgIdentifierMatch_iff (inner outer : Bytes) :
    sigAlgIdentifierMatch inner outer = true ↔ inner = outer := by
  unfold sigAlgIdentifierMatch
  simp

theorem sigAlgIdentifierMatch_refl (alg : Bytes) :
    sigAlgIdentifierMatch alg alg = true := by
  unfold sigAlgIdentifierMatch
  simp

theorem sigAlgIdentifierMatch_ne (a b : Bytes) (h : a ≠ b) :
    sigAlgIdentifierMatch a b = false := by
  unfold sigAlgIdentifierMatch
  simp [h]

-- Strict UTCTime/GeneralizedTime text validation: exact digit width, trailing
-- ASCII 'Z', numeric digits only, and calendar/clock range bounds.
def digitCode (b : Nat) : Bool :=
  decide (48 ≤ b % 256 ∧ b % 256 ≤ 57)

def timeRangesOk (yearLen : Nat) (digits : Bytes) : Bool :=
  let month := decimalVal ((digits.drop yearLen).take 2)
  let day := decimalVal ((digits.drop (yearLen + 2)).take 2)
  let hour := decimalVal ((digits.drop (yearLen + 4)).take 2)
  let minute := decimalVal ((digits.drop (yearLen + 6)).take 2)
  let second := decimalVal ((digits.drop (yearLen + 8)).take 2)
  decide (1 ≤ month ∧ month ≤ 12 ∧ 1 ≤ day ∧ day ≤ 31 ∧
    hour ≤ 23 ∧ minute ≤ 59 ∧ second ≤ 59)

def timeDigitsOk (yearLen : Nat) (digits : Bytes) : Bool :=
  decide (digits.length = yearLen + 10) &&
    digits.all digitCode && timeRangesOk yearLen digits

def timeTextOk (yearLen : Nat) (text : Bytes) : Bool :=
  decide (yearLen = 2 ∨ yearLen = 4) &&
    decide (text.length = yearLen + 11) &&
    (match lastByte? text with
     | some b => b == 90
     | none => false) &&
    timeDigitsOk yearLen (text.take (yearLen + 10))

theorem timeTextOk_examples :
    timeTextOk 2 (bts "250101000000Z") = true ∧
    timeTextOk 2 (bts "251301000000Z") = false ∧
    timeTextOk 2 (bts "250101000000") = false ∧
    timeTextOk 2 (bts "25010100000aZ") = false ∧
    timeTextOk 4 (bts "20500101000000Z") = true ∧
    timeTextOk 4 (bts "20500101000000") = false := by
  decide

theorem timeTextOk_short_false (yearLen : Nat) (text : Bytes)
    (h : text.length < yearLen + 11) : timeTextOk yearLen text = false := by
  unfold timeTextOk
  have hne : decide (text.length = yearLen + 11) = false := by
    simp [Nat.ne_of_lt h]
  rw [hne]
  simp

-- Strict KeyUsage BIT STRING content (unused-bits octet followed by 1 or 2
-- data octets): minimal unused count (trailing zero bits), 0x80-only second
-- octet for the decipherOnly bit, and nonempty bits.
def keyUsageTrailingOk (unused last : Nat) : Bool :=
  decide (unused ≤ 7) &&
    decide (last % 256 ≠ 0) &&
    (List.range unused).all (fun k => !bitAt (last % 256) k) &&
    (if unused < 7 then bitAt (last % 256) unused else true)

def keyUsageDataOk : Bytes → Bool
  | [] => false
  | [b] => decide (b % 256 ≠ 0)
  | [_, b1] => decide (b1 % 256 = 128)
  | _ => false

def keyUsageContentOk : Bytes → Bool
  | [] => false
  | unused :: data =>
      decide (unused ≤ 7) && keyUsageDataOk data &&
        (match lastByte? data with
         | some last => keyUsageTrailingOk unused last
         | none => false)

theorem keyUsageContentOk_examples :
    keyUsageContentOk (keyUsageUnused 5 :: keyUsageData 5) = true ∧
    keyUsageContentOk (keyUsageUnused 256 :: keyUsageData 256) = true ∧
    keyUsageContentOk [8, 128] = false ∧
    keyUsageContentOk [0, 128] = false ∧
    keyUsageContentOk [1, 129] = false ∧
    keyUsageContentOk [0, 0] = false ∧
    keyUsageContentOk [0, 128, 0, 1] = false := by
  decide

theorem keyUsageContentOk_one_to_511 :
    (List.range 511).all
      (fun i => keyUsageContentOk (keyUsageUnused (i + 1) :: keyUsageData (i + 1))) = true := by
  decide

theorem keyUsageEncoded_valid (u : Nat) (hpos : 1 ≤ u) (h : u < 512) :
    keyUsageContentOk (keyUsageUnused u :: keyUsageData u) = true := by
  have hall := keyUsageContentOk_one_to_511
  rw [List.all_eq_true] at hall
  have hm := hall (u - 1) (List.mem_range.mpr (by omega))
  have heq : u - 1 + 1 = u := by omega
  rw [heq] at hm
  exact of_decide_eq_true hm

-- directoryName SAN entries must satisfy permitted directoryName constraints
-- (when any are present); excluded constraints are checked separately.
def anyMatchName : List PkixName → PkixName → Bool
  | [], _ => false
  | c :: cs, n => if directoryNameMatches c n then true else anyMatchName cs n

theorem anyMatchName_nil (n : PkixName) : anyMatchName [] n = false := rfl

theorem anyMatchName_true_iff : ∀ (cs : List PkixName) (n : PkixName),
    anyMatchName cs n = true ↔ ∃ c ∈ cs, directoryNameMatches c n = true
  | [], n => by simp [anyMatchName]
  | c :: cs, n => by
      unfold anyMatchName
      cases h : directoryNameMatches c n <;> simp [h, anyMatchName_true_iff cs n]

def directoryNameSANsPermittedOk (permitted sans : List PkixName) : Bool :=
  permitted.isEmpty || sans.all (fun n => anyMatchName permitted n)

theorem directoryNameSANsPermittedOk_empty_constraints (sans : List PkixName) :
    directoryNameSANsPermittedOk [] sans = true := by
  unfold directoryNameSANsPermittedOk
  simp

theorem directoryNameSANsPermittedOk_empty_sans (permitted : List PkixName) :
    directoryNameSANsPermittedOk permitted [] = true := by
  unfold directoryNameSANsPermittedOk
  simp

theorem directoryNameSANsPermittedOk_examples :
    directoryNameSANsPermittedOk [usaOrgName]
      [{ commonName := bts "leaf", country := bts "US", organization := bts "X Test Org" }] = true ∧
    directoryNameSANsPermittedOk [usaOrgName]
      [{ commonName := bts "leaf", country := bts "US", organization := bts "Other" }] = false ∧
    directoryNameSANsPermittedOk [] [{ commonName := bts "x" }] = true := by
  decide

-- RFC 5280 legacy rfc822Name fallback: subject-DN emailAddress attributes are
-- checked only when the subject carries no subjectAltName extension.
def legacyEmailFallback (hasSan : Bool) (legacy : List Bytes) : List Bytes :=
  if hasSan then [] else legacy

theorem legacyEmailFallback_with_san (legacy : List Bytes) :
    legacyEmailFallback true legacy = [] := rfl

theorem legacyEmailFallback_without_san (legacy : List Bytes) :
    legacyEmailFallback false legacy = legacy := rfl

theorem legacyEmailFallback_empty (hasSan : Bool) :
    legacyEmailFallback hasSan [] = [] := by
  cases hasSan <;> rfl

def emailFallbackGate (onlyEmailConstraints : Bool) (legacy : List Bytes) : Bool :=
  onlyEmailConstraints && !legacy.isEmpty

theorem emailFallbackGate_iff (onlyEmailConstraints : Bool) (legacy : List Bytes) :
    emailFallbackGate onlyEmailConstraints legacy = true ↔
      onlyEmailConstraints = true ∧ legacy ≠ [] := by
  unfold emailFallbackGate
  cases onlyEmailConstraints <;> cases legacy <;> simp

-- Strict ASCII handling: raw UTF-8/control bytes are rejected; IDNA names must
-- be supplied as ASCII A-labels (e.g. xn--...), which pass this predicate.
def asciiOnly (bs : Bytes) : Bool :=
  bs.all (fun b => decide (32 ≤ b % 256 ∧ b % 256 ≤ 126))

theorem asciiOnly_nil : asciiOnly [] = true := rfl

theorem asciiOnly_cons (b : Nat) (bs : Bytes) :
    asciiOnly (b :: bs) =
      (decide (32 ≤ b % 256 ∧ b % 256 ≤ 126) && asciiOnly bs) := rfl

theorem asciiOnly_non_ascii (b : Nat) (bs : Bytes) (h : 127 ≤ b % 256) :
    asciiOnly (b :: bs) = false := by
  unfold asciiOnly
  have hnot : ¬ (32 ≤ b % 256 ∧ b % 256 ≤ 126) := by omega
  simp [hnot]

theorem asciiOnly_append_iff (a b : Bytes) :
    asciiOnly (a ++ b) = true ↔ asciiOnly a = true ∧ asciiOnly b = true := by
  unfold asciiOnly
  rw [List.all_append, Bool.and_eq_true]

theorem asciiOnly_examples :
    asciiOnly (bts "xn--bcher-kva.example") = true ∧
    asciiOnly (bts "bücher.example") = false := by
  decide

-- Extended key usage extension requires a non-empty KeyPurposeId sequence.
def ekuFieldsOk (fields : List Nat) : Bool := !fields.isEmpty

theorem ekuFieldsOk_empty : ekuFieldsOk [] = false := rfl

theorem ekuFieldsOk_nonempty (x : Nat) (xs : List Nat) :
    ekuFieldsOk (x :: xs) = true := rfl

theorem ekuFieldsOk_iff (fields : List Nat) :
    ekuFieldsOk fields = true ↔ fields ≠ [] := by
  cases fields with
  | nil => simp [ekuFieldsOk]
  | cons x xs => simp [ekuFieldsOk]

end X509ParserHardening


-- ===========================================================================
-- 8b. TLS wire parser hardening: ServerHello extension uniqueness/bounds
-- ===========================================================================

section TlsWireHardening

/-- A parsed extension record as (type, payload) bytes. -/
structure ExtEntry where
  ty : Nat
  body : Bytes
  deriving DecidableEq, Repr

/-- Decode one type/length-prefixed extension (big-endian 16-bit type and
length), returning the entry and remaining bytes; none when truncated. -/
def readExt : Bytes → Option (ExtEntry × Bytes)
  | a :: b :: c :: d :: rest =>
      let ty := (a % 256) * 256 + b % 256
      let len := (c % 256) * 256 + d % 256
      if rest.length < len then none
      else some ({ ty := ty, body := rest.take len }, rest.drop len)
  | _ => none

theorem readExt_body_length_le (bs : Bytes) (e : ExtEntry) (rest : Bytes)
    (h : readExt bs = some (e, rest)) : e.body.length ≤ bs.length := by
  cases bs with
  | nil => simp [readExt] at h
  | cons a bs1 =>
      cases bs1 with
      | nil => simp [readExt] at h
      | cons b bs2 =>
          cases bs2 with
          | nil => simp [readExt] at h
          | cons c bs3 =>
              cases bs3 with
              | nil => simp [readExt] at h
              | cons d rest0 =>
                  unfold readExt at h
                  by_cases hlen : rest0.length < (c % 256) * 256 + d % 256
                  · simp [hlen] at h
                  · simp only [hlen, if_false, Option.some.injEq, Prod.mk.injEq] at h
                    rcases h with ⟨rfl, rfl⟩
                    have ht := List.length_take_le ((c % 256) * 256 + d % 256) rest0
                    simp only [List.length_cons]
                    omega

theorem readExt_rest_length_le (bs : Bytes) (e : ExtEntry) (rest : Bytes)
    (h : readExt bs = some (e, rest)) : rest.length ≤ bs.length := by
  cases bs with
  | nil => simp [readExt] at h
  | cons a bs1 =>
      cases bs1 with
      | nil => simp [readExt] at h
      | cons b bs2 =>
          cases bs2 with
          | nil => simp [readExt] at h
          | cons c bs3 =>
              cases bs3 with
              | nil => simp [readExt] at h
              | cons d rest0 =>
                  unfold readExt at h
                  by_cases hlen : rest0.length < (c % 256) * 256 + d % 256
                  · simp [hlen] at h
                  · simp only [hlen, if_false, Option.some.injEq, Prod.mk.injEq] at h
                    rcases h with ⟨rfl, rfl⟩
                    have hd : (rest0.drop ((c % 256) * 256 + d % 256)).length ≤ rest0.length := by
                      rw [List.length_drop]
                      omega
                    simp only [List.length_cons]
                    omega

/-- Fuel parser for a sequence of extensions.  Returns none on a truncated
extension; an empty remainder finishes the list successfully. -/
def parseExtList : Nat → Bytes → Option (List ExtEntry)
  | 0, bs => if bs.isEmpty then some [] else none
  | fuel + 1, bs =>
      match readExt bs with
      | none => if bs.isEmpty then some [] else none
      | some (e, rest) => match parseExtList fuel rest with
          | some es => some (e :: es)
          | none => none

theorem parseExtList_nil (fuel : Nat) : parseExtList fuel [] = some [] := by
  cases fuel <;> rfl

theorem parseExtList_cons_readExt (fuel : Nat) (bs : Bytes) (e : ExtEntry) (rest : Bytes) (es : List ExtEntry)
    (hread : readExt bs = some (e, rest)) (hrest : parseExtList fuel rest = some es) :
    parseExtList (fuel + 1) bs = some (e :: es) := by
  unfold parseExtList
  rw [hread]
  simp [hrest]

theorem parseExtList_short_fails (fuel : Nat) (a b c : Nat) :
    parseExtList fuel [a, b, c] = none := by
  cases fuel with
  | zero => simp [parseExtList]
  | succ f =>
      have hr : readExt [a, b, c] = none := rfl
      unfold parseExtList
      simp [hr]

/-- The extension type sequence of a well-formed list. -/
def extTypes (entries : List ExtEntry) : List Nat := entries.map (fun e => e.ty)

def countType (ty : Nat) : List ExtEntry → Nat
  | [] => 0
  | e :: es => (if e.ty = ty then 1 else 0) + countType ty es

theorem countType_le_length (ty : Nat) : ∀ (es : List ExtEntry),
    countType ty es ≤ es.length
  | [] => by simp [countType]
  | e :: es => by
      unfold countType
      have ih := countType_le_length ty es
      by_cases h : e.ty = ty
      · simp [h]; omega
      · simp [h]; omega

theorem countType_eq_map_count (ty : Nat) : ∀ (es : List ExtEntry),
    countType ty es = (extTypes es).count ty
  | [] => by simp [countType, extTypes]
  | e :: es => by
      have ih := countType_eq_map_count ty es
      have hmap : extTypes (e :: es) = e.ty :: extTypes es := rfl
      rw [hmap]
      unfold countType
      simp only [List.count_cons]
      rw [ih]
      by_cases h : e.ty = ty
      · have hbeq : (e.ty == ty) = true := by simp [h]
        rw [if_pos h, if_pos hbeq, Nat.add_comm]
      · have hbeq : ¬ ((e.ty == ty) = true) := by simp [h]
        rw [if_neg h, if_neg hbeq]
        simp

theorem countType_type_le_one (l : List Nat) (n : Nat)
    (h : l.count n ≤ 1) (es : List ExtEntry) (hes : extTypes es = l) :
    countType n es ≤ 1 := by
  rw [countType_eq_map_count, hes]
  exact h

/-- ServerHello extension constraints enforced by tls_parse_server_hello:
supported_versions (43), key_share (51), and ALPN (16) each appear at most
once; supported_versions must be present with a 2-byte payload. -/
def serverHelloExtOk (entries : List ExtEntry) : Bool :=
  decide (countType 43 entries ≤ 1) &&
  decide (countType 51 entries ≤ 1) &&
  decide (countType 16 entries ≤ 1) &&
  entries.any (fun e => e.ty = 43 && e.body.length = 2)

theorem serverHelloExtOk_duplicate_supported_versions (entries : List ExtEntry)
    (h : 2 ≤ countType 43 entries) : serverHelloExtOk entries = false := by
  unfold serverHelloExtOk
  have hdec : decide (countType 43 entries ≤ 1) = false := by simp; omega
  simp [hdec]

theorem serverHelloExtOk_duplicate_key_share (entries : List ExtEntry)
    (h : 2 ≤ countType 51 entries) : serverHelloExtOk entries = false := by
  unfold serverHelloExtOk
  have hdec : decide (countType 51 entries ≤ 1) = false := by simp; omega
  simp [hdec]

theorem serverHelloExtOk_duplicate_alpn (entries : List ExtEntry)
    (h : 2 ≤ countType 16 entries) : serverHelloExtOk entries = false := by
  unfold serverHelloExtOk
  have hdec : decide (countType 16 entries ≤ 1) = false := by simp; omega
  simp [hdec]

theorem serverHelloExtOk_missing_supported_versions (entries : List ExtEntry)
    (h : countType 43 entries = 0) : serverHelloExtOk entries = false := by
  unfold serverHelloExtOk
  have hany : entries.any (fun e => e.ty = 43 && e.body.length = 2) = false := by
    induction entries with
    | nil => rfl
    | cons e es ih =>
        unfold countType at h
        rw [List.any_cons]
        have hterm : (if e.ty = 43 then (1 : Nat) else 0) + countType 43 es = 0 := h
        by_cases h43 : e.ty = 43
        · rw [if_pos h43] at hterm; omega
        · rw [if_neg h43] at hterm
          have hrest : countType 43 es = 0 := by omega
          have ih' := ih hrest
          simp [h43, ih', Bool.false_and]
  have hdec : decide (countType 43 entries ≤ 1) = true := by
    have hle : countType 43 entries ≤ 1 := by omega
    simp [hle]
  simp [hdec, hany]

/-- ALPN extension body shape: list length prefix + single non-empty name. -/
def alpnExtOk (body : Bytes) : Bool :=
  match body with
  | a :: b :: n :: rest =>
      let listLen := (a % 256) * 256 + b % 256
      (n % 256) ≠ 0 && rest.length = (n % 256) && listLen = 1 + (n % 256)
  | _ => false

theorem alpnExtOk_short : ∀ (body : Bytes), body.length < 3 → alpnExtOk body = false
  | [], _ => rfl
  | [a], _ => rfl
  | [a, b], _ => rfl
  | a :: b :: c :: rest, h => by
      have hc : c % 256 ≥ 0 := Nat.zero_le _
      have hrest : rest.length = 0 ∧ c % 256 = 0 := by simp at h; omega
      unfold alpnExtOk
      simp [hrest.2]

theorem alpnExtOk_zero_name (a b : Nat) (rest : Bytes) :
    alpnExtOk (a :: b :: 0 :: rest) = false := by
  unfold alpnExtOk
  simp

theorem alpnExtOk_examples :
    alpnExtOk [0, 3, 2, 104, 50] = true ∧
    alpnExtOk [0, 4, 2, 104, 50] = false ∧
    alpnExtOk [0, 1, 0] = false ∧
    alpnExtOk [0, 2] = false := by decide

/-- key_share server share: group 29 (X25519), 32-byte key, and the declared
key length must equal the extension body length. -/
def keyShareExtOk (body : Bytes) : Bool :=
  match body with
  | a :: b :: c :: d :: rest =>
      let group := (a % 256) * 256 + b % 256
      let keyLen := (c % 256) * 256 + d % 256
      group = 29 && keyLen = 32 && rest.length = keyLen
  | _ => false

theorem keyShareExtOk_x25519 (rest : Bytes) (h : rest.length = 32) :
    keyShareExtOk (u16b 29 ++ u16b 32 ++ rest) = true := by
  unfold keyShareExtOk u16b
  simp [h]

theorem keyShareExtOk_wrong_group (rest : Bytes) (h : rest.length = 32) :
    keyShareExtOk (u16b 23 ++ u16b 32 ++ rest) = false := by
  unfold keyShareExtOk u16b
  simp [h]

theorem keyShareExtOk_wrong_length (g : Nat) (rest : Bytes) (h : rest.length < 32) :
    keyShareExtOk (u16b g ++ u16b 32 ++ rest) = false := by
  unfold keyShareExtOk u16b
  have hne : rest.length ≠ 32 := by omega
  simp [hne]

theorem keyShareExtOk_examples :
    keyShareExtOk (u16b 29 ++ u16b 32 ++ List.replicate 32 7) = true ∧
    keyShareExtOk (u16b 23 ++ u16b 32 ++ List.replicate 32 7) = false ∧
    keyShareExtOk (u16b 29 ++ u16b 31 ++ List.replicate 32 7) = false := by decide

/-- ServerHello cipher-suite check performed after extension parsing. -/
def serverHelloCipherOk (suite : Nat) : Bool :=
  suite = 4865 || suite = 4866

theorem serverHelloCipherOk_rejects (suite : Nat) (h1 : suite ≠ 4865) (h2 : suite ≠ 4866) :
    serverHelloCipherOk suite = false := by
  unfold serverHelloCipherOk
  simp [h1, h2]

theorem serverHelloCipherOk_examples :
    serverHelloCipherOk 4865 = true ∧ serverHelloCipherOk 4866 = true ∧
    serverHelloCipherOk 4867 = false := by decide

end TlsWireHardening

-- ===========================================================================
-- 8c. PKIX DN attribute-value canonicalization (pkix_canonical_value)
-- ===========================================================================

section X509DnCanonical

def dnIsSpace (b : Nat) : Bool :=
  b == 32 || b == 9 || b == 10 || b == 13

def dnLowerByte (b : Nat) : Nat :=
  if 65 ≤ b ∧ b ≤ 90 then b + 32 else b

theorem dnIsSpace_examples :
    dnIsSpace 32 = true ∧ dnIsSpace 9 = true ∧ dnIsSpace 10 = true ∧
    dnIsSpace 13 = true ∧ dnIsSpace 48 = false := by decide

theorem dnLowerByte_ascii_lower (b : Nat) (h1 : 65 ≤ b) (h2 : b ≤ 90) :
    dnLowerByte b = b + 32 := by
  simp [dnLowerByte, h1, h2]

theorem dnLowerByte_preserves_high (b : Nat) (h : 128 ≤ b) : dnLowerByte b = b := by
  unfold dnLowerByte
  have hnot : ¬ (65 ≤ b ∧ b ≤ 90) := by omega
  simp [hnot]

theorem dnLowerByte_idempotent (b : Nat) : dnLowerByte (dnLowerByte b) = dnLowerByte b := by
  by_cases h : 65 ≤ b ∧ b ≤ 90
  · have h1 : dnLowerByte b = b + 32 := by
      unfold dnLowerByte
      exact if_pos h
    have hnot : ¬ (65 ≤ b + 32 ∧ b + 32 ≤ 90) := by omega
    have h2 : dnLowerByte (b + 32) = b + 32 := by
      unfold dnLowerByte
      exact if_neg hnot
    rw [h1, h2]
  · have h0 : dnLowerByte b = b := by
      unfold dnLowerByte
      exact if_neg h
    rw [h0]
    exact h0

theorem dnLowerByte_lt_256 (b : Nat) (h : b < 256) : dnLowerByte b < 256 := by
  unfold dnLowerByte
  split <;> omega

/-- Canonical form: drop leading/trailing ASCII whitespace, collapse interior
whitespace runs to one space, lowercase ASCII letters, preserve other bytes. -/
def dnGo (hasOutput pendingSpace : Bool) : List Nat → List Nat
  | [] => []
  | b :: bs =>
      if dnIsSpace b then
        dnGo hasOutput (pendingSpace || hasOutput) bs
      else
        let sep := if pendingSpace && hasOutput then [32] else []
        sep ++ dnLowerByte b :: dnGo true false bs

def dnCanonical (bs : List Nat) : List Nat := dnGo false false bs

theorem dnCanonical_nil : dnCanonical [] = [] := rfl

theorem dnCanonical_examples :
    dnCanonical (bts "  Example  Corp ") = bts "example corp" ∧
    dnCanonical (bts "EXAMPLE\tCORP\n") = bts "example corp" ∧
    dnCanonical (bts "   \t\r\n ") = [] ∧
    dnCanonical (bts "abc") = bts "abc" := by decide

theorem dnCanonical_whitespace_empty :
    dnCanonical (bts " \t\r\n") = [] := by decide

theorem dnCanonical_lowercases_ascii :
    dnCanonical (bts "ABC") = bts "abc" := by decide

theorem dnCanonical_no_leading_space :
    dnCanonical (bts "   a") = dnCanonical (bts "a") := by decide

theorem dnCanonical_no_trailing_space :
    dnCanonical (bts "a   ") = dnCanonical (bts "a") := by decide

theorem dnCanonical_idempotent_ascii :
    dnCanonical (dnCanonical (bts "  MiXeD   Case ")) = dnCanonical (bts "  MiXeD   Case ") := by decide

theorem dnCanonical_preserves_non_ascii :
    dnCanonical (bts "Straße") = bts "straße" := by decide

end X509DnCanonical

-- ===========================================================================
-- 9. IDNA / RFC 3492 punycode support used by hostname verification
-- ===========================================================================

section X509Idna

/-- RFC 3492 basic digit value: a-z/A-Z -> 0..25, 0-9 -> 26..35, else -1. -/
def idnaDigitValue (code : Nat) : Int :=
  if 97 ≤ code ∧ code ≤ 122 then (code - 97 : Int)
  else if 65 ≤ code ∧ code ≤ 90 then (code - 65 : Int)
  else if 48 ≤ code ∧ code ≤ 57 then (code - 48 + 26 : Int)
  else -1

def idnaDigitValid (code : Nat) : Bool :=
  decide (0 ≤ idnaDigitValue code)

def idnaDigitChar (d : Nat) : Nat :=
  if d < 26 then 97 + d else 48 + d - 26

theorem idnaDigitValue_letter (code : Nat) (h1 : 97 ≤ code) (h2 : code ≤ 122) :
    idnaDigitValue code = (code - 97 : Int) := by
  unfold idnaDigitValue; simp [h1, h2]

theorem idnaDigitValue_upper (code : Nat) (h1 : 65 ≤ code) (h2 : code ≤ 90) :
    idnaDigitValue code = (code - 65 : Int) := by
  unfold idnaDigitValue
  have h : ¬ (97 ≤ code ∧ code ≤ 122) := by omega
  simp [h, h1, h2]

theorem idnaDigitValue_digit (code : Nat) (h1 : 48 ≤ code) (h2 : code ≤ 57) :
    idnaDigitValue code = (code - 48 + 26 : Int) := by
  unfold idnaDigitValue
  have h1' : ¬ (97 ≤ code ∧ code ≤ 122) := by omega
  have h2' : ¬ (65 ≤ code ∧ code ≤ 90) := by omega
  simp [h1', h2', h1, h2]

theorem idnaDigitValue_other (code : Nat)
    (h1 : ¬ (97 ≤ code ∧ code ≤ 122))
    (h2 : ¬ (65 ≤ code ∧ code ≤ 90))
    (h3 : ¬ (48 ≤ code ∧ code ≤ 57)) :
    idnaDigitValue code = -1 := by
  unfold idnaDigitValue; simp [h1, h2, h3]

theorem idnaDigitValid_examples :
    idnaDigitValid 97 = true ∧ idnaDigitValid 90 = true ∧
    idnaDigitValid 57 = true ∧ idnaDigitValid 45 = false ∧
    idnaDigitValid 95 = false := by decide

theorem idnaDigitChar_range (d : Nat) (h : d < 36) :
    (97 ≤ idnaDigitChar d ∧ idnaDigitChar d ≤ 122) ∨
    (48 ≤ idnaDigitChar d ∧ idnaDigitChar d ≤ 57) := by
  unfold idnaDigitChar
  split <;> omega

theorem idnaDigitChar_ascii (d : Nat) (h : d < 36) : idnaDigitChar d < 128 := by
  unfold idnaDigitChar; split <;> omega

theorem idnaDigitValue_digitChar_roundtrip (d : Nat) (h : d < 36) :
    idnaDigitValue (idnaDigitChar d) = (d : Int) := by
  unfold idnaDigitChar
  by_cases hd : d < 26
  · simp only [hd, if_true]
    rw [idnaDigitValue_letter (97 + d) (by omega) (by omega)]
    omega
  · simp only [hd, if_false]
    have hd' : 48 + d - 26 ≤ 57 := by omega
    rw [idnaDigitValue_digit (48 + d - 26) (by omega) hd']
    omega

/-- Bias adaptation step restricted to one reduction iteration, matching the
final formula in x509_idna_adapt after delta has been reduced below 456. -/
def idnaBiasFromReduced (delta : Nat) : Nat :=
  delta + (36 * delta) / (delta + 38)

theorem idnaBiasFromReduced_le (delta : Nat) :
    idnaBiasFromReduced delta ≤ delta + 36 := by
  unfold idnaBiasFromReduced
  have hdiv : (36 * delta) / (delta + 38) ≤ 36 := by
    have hd : delta + 38 > 0 := by omega
    rw [Nat.div_le_iff_le_mul (by omega)]
    omega
  omega

-- Unicode scalar validity predicate (x509_idna_is_scalar).
def idnaIsScalar (code : Nat) : Bool :=
  decide (code ≤ 1114111) && !(decide (55296 ≤ code ∧ code ≤ 57343))

theorem idnaIsScalar_examples :
    idnaIsScalar 0 = true ∧ idnaIsScalar 252 = true ∧
    idnaIsScalar 1114111 = true ∧ idnaIsScalar 55296 = false ∧
    idnaIsScalar 57343 = false ∧ idnaIsScalar 1114112 = false := by decide

-- Label ASCII classification (x509_idna_label_all_ascii): all scalars < 128.
def idnaLabelAllAscii : List Nat → Bool
  | [] => true
  | c :: cs => decide (c < 128) && idnaLabelAllAscii cs

theorem idnaLabelAllAscii_iff : ∀ (l : List Nat),
    idnaLabelAllAscii l = true ↔ ∀ c ∈ l, c < 128
  | [] => by simp [idnaLabelAllAscii]
  | c :: cs => by
      have ih := idnaLabelAllAscii_iff cs
      unfold idnaLabelAllAscii
      simp only [Bool.and_eq_true]
      constructor
      · rintro ⟨hc, hcs⟩
        intro x hx
        rcases List.mem_cons.mp hx with rfl | hmem
        · exact of_decide_eq_true hc
        · exact ih.mp hcs x hmem
      · intro h
        exact ⟨decide_eq_true (h c (by simp)), ih.mpr (fun x hx => h x (List.mem_cons_of_mem c hx))⟩

theorem idnaLabelAllAscii_examples :
    idnaLabelAllAscii (bts "example") = true ∧
    idnaLabelAllAscii (bts "xn--bcher-kva") = true ∧
    idnaLabelAllAscii [98, 252, 99] = false := by decide

-- ASCII-only label hygiene implemented by x509_idna_label_to_ascii:
-- non-empty, length ≤ 63, no leading/trailing hyphen, alphanumeric or hyphen.
def idnaAsciiLabelCharsOk : List Nat → Bool
  | [] => true
  | c :: cs =>
      (decide (48 ≤ c ∧ c ≤ 57) || decide (65 ≤ c ∧ c ≤ 90) ||
       decide (97 ≤ c ∧ c ≤ 122) || decide (c = 45)) && idnaAsciiLabelCharsOk cs

def idnaAsciiLabelOk (l : List Nat) : Bool :=
  !l.isEmpty && decide (l.length ≤ 63) &&
  !(l.headD 0 = 45) && !(l.getD (l.length - 1) 0 = 45) &&
  idnaLabelAllAscii l && idnaAsciiLabelCharsOk l

theorem idnaAsciiLabelOk_empty : idnaAsciiLabelOk [] = false := rfl

theorem idnaAsciiLabelOk_leadingHyphen (cs : List Nat) :
    idnaAsciiLabelOk (45 :: cs) = false := by
  unfold idnaAsciiLabelOk; simp

theorem idnaAsciiLabelOk_tooLong (l : List Nat) (h : 63 < l.length) :
    idnaAsciiLabelOk l = false := by
  unfold idnaAsciiLabelOk
  have hdec : decide (l.length ≤ 63) = false := by simp; omega
  simp [hdec]

theorem idnaAsciiLabelOk_examples :
    idnaAsciiLabelOk (bts "example") = true ∧
    idnaAsciiLabelOk (bts "xn--bcher-kva") = true ∧
    idnaAsciiLabelOk (bts "-bad") = false ∧
    idnaAsciiLabelOk (bts "bad-") = false ∧
    idnaAsciiLabelOk (bts "bad_label") = false ∧
    idnaAsciiLabelOk (bts "") = false := by decide

-- Wildcard pattern prefix conversion (x509_idna_to_ascii_pattern): only a
-- leading "*." is preserved and the remainder is converted recursively.
def idnaPatternPrefix (l : List Nat) : Option (List Nat) :=
  match l with
  | 42 :: 46 :: rest => some rest
  | _ => none

theorem idnaPatternPrefix_wildcard (rest : List Nat) :
    idnaPatternPrefix (42 :: 46 :: rest) = some rest := rfl

-- Wildcard hostname pattern matching in x509_match_host_pattern: equality or
-- "*." followed by a single-label non-empty prefix and matching suffix.
def idnaWildcardMatch (pattern host : List Nat) : Bool :=
  match pattern with
  | 42 :: 46 :: suffix =>
      let n := host.length - suffix.length
      decide (n > 0) && (host.drop n = suffix) &&
      !((host.take n).any (fun c => c = 46))
  | _ => false

theorem idnaWildcardMatch_requires_more (suffix host : List Nat)
    (h : host.length ≤ suffix.length) :
    idnaWildcardMatch (42 :: 46 :: suffix) host = false := by
  unfold idnaWildcardMatch
  have hn : host.length - suffix.length = 0 := by omega
  simp [hn]

theorem idnaWildcardMatch_apex (suffix : List Nat) :
    idnaWildcardMatch (42 :: 46 :: suffix) suffix = false := by
  unfold idnaWildcardMatch
  simp

theorem idnaWildcardMatch_depth (a b suffix : List Nat) (ha : a ≠ [])
    (hb : b ≠ []) :
    idnaWildcardMatch (42 :: 46 :: suffix) (a ++ b ++ suffix) = true →
    (b ++ suffix).length > suffix.length := by
  intro hm
  unfold idnaWildcardMatch at hm
  have hlen : (a ++ b ++ suffix).length - suffix.length = (a ++ b).length := by
    simp only [List.length_append]
    omega
  simp only [hlen, Bool.and_eq_true, decide_eq_true_eq] at hm
  have hbpos : 0 < b.length := by
    cases b with
    | nil => exact absurd rfl hb
    | cons x xs => simp
  have hsum : (b ++ suffix).length = b.length + suffix.length := List.length_append
  rw [hsum]
  omega

end X509Idna

end XDesign.Stdlib.TLS
