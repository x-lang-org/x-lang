// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/cert_pool.go
module x509

import bytes
import crypto.sha256
import encoding.pem
import sync

type Sum224 = [byte; sha256::SIZE224]

// CertPool is a set of certificates.
export struct CertPool {
    by_name: {string: [integer]},
    lazy_certs: [LazyCert],
    have_sum: {Sum224: boolean},
    system_pool: boolean,
}

// LazyCert is minimal metadata about a Cert and a func to retrieve it
// in its normal expanded *Certificate form.
struct LazyCert {
    raw_subject: [byte],
    constraint: ([&Certificate]) -> Error,
    get_cert: () -> (&Certificate, Error),
}

// new_cert_pool returns a new, empty CertPool.
export function new_cert_pool() -> &CertPool {
    return &CertPool { by_name: ({string: [integer]})::new(), have_sum: ({Sum224: boolean})::new() }
}

// CertPool.len returns the number of certs in the set.
// A nil set is a valid empty set.
function (s: &CertPool).len() -> integer {
    if s == nil {
        return 0
    }
    return s.lazy_certs.length()
}

// CertPool.cert returns cert index n in s.
function (s: &CertPool).cert(n: integer) -> (&Certificate, ([&Certificate]) -> Error, Error) {
    let (cert, err) = s.lazy_certs[n].get_cert()
    return (cert, s.lazy_certs[n].constraint, err)
}

// CertPool.clone returns a copy of s.
export function (s: &CertPool).clone() -> &CertPool {
    let mutable p = &CertPool {
        by_name: ({string: [integer]})::with_capacity(s.by_name.length()),
        lazy_certs: ([LazyCert])::with_length(s.lazy_certs.length()),
        have_sum: ({Sum224: boolean})::with_capacity(s.have_sum.length()),
        system_pool: s.system_pool,
    }
    for (k, v) in s.by_name {
        let indexes = ([integer])::with_length(v.length())
        indexes.copy_from(v)
        p.by_name[k] = indexes
    }
    for k in s.have_sum.keys() {
        p.have_sum[k] = true
    }
    p.lazy_certs.copy_from(s.lazy_certs)
    return p
}

// system_cert_pool returns a copy of the system cert pool.
// The environment variables SSL_CERT_FILE and SSL_CERT_DIR can be used to
// override the system default locations for the SSL certificate file and SSL
// certificate files directory, respectively. The latter can be a
// colon-separated list, or a semicolon-separated list on Windows. On platforms
// which have system APIs for certificate verification (macOS and Windows),
// setting SSL_CERT_FILE or SSL_CERT_DIR will prevent those APIs from being
// used, unless the x509sslcertoverrideplatform=0 GODEBUG setting is used. (This
// changed in Go 1.27.)
// Any mutations to the returned pool are not written to disk and do not affect
// any other pool returned by SystemCertPool.
// New changes in the system cert pool might not be reflected in subsequent calls.
export function system_cert_pool() -> (&CertPool, Error) {
    {
        let mutable sys_roots = system_roots_pool()
        if sys_roots != nil {
            return (sys_roots.clone(), nil)
        }
    }
    return load_system_roots()
}

struct PotentialParent {
    cert: &Certificate,
    constraint: ([&Certificate]) -> Error,
}

// CertPool.find_potential_parents returns the certificates in s which might have signed
// cert.
function (mutable s: &CertPool).find_potential_parents(cert: &Certificate) -> [PotentialParent] {
    if s == nil {
        return nil
    }
    let mutable matching_key_id: [PotentialParent] = nil
    let mutable one_key_id: [PotentialParent] = nil
    let mutable mismatch_key_id: [PotentialParent] = nil
    for c in s.by_name[cert.raw_issuer as string] {
        let (candidate, constraint, err) = s.cert(c)
        if err != nil {
            continue
        }
        let kid_match = bytes::equal(candidate.subject_key_id, cert.authority_key_id)
        when {
            kid_match => {
                matching_key_id = matching_key_id.appending(PotentialParent { cert: candidate, constraint: constraint })
            }
            (candidate.subject_key_id.length() == 0 and cert.authority_key_id.length() > 0) or (candidate.subject_key_id.length() > 0 and cert.authority_key_id.length() == 0) => {
                one_key_id = one_key_id.appending(PotentialParent { cert: candidate, constraint: constraint })
            }
            _ => {
                mismatch_key_id = mismatch_key_id.appending(PotentialParent { cert: candidate, constraint: constraint })
            }
        }
    }
    let found = matching_key_id.length() + one_key_id.length() + mismatch_key_id.length()
    if found == 0 {
        return nil
    }
    let mutable candidates = ([PotentialParent])::with_capacity(found)
    candidates = candidates.extend(matching_key_id)
    candidates = candidates.extend(one_key_id)
    candidates = candidates.extend(mismatch_key_id)
    return candidates
}

function (s: &CertPool).contains(cert: &Certificate) -> boolean {
    if s == nil {
        return false
    }
    return s.have_sum[sha256::sum224(cert.raw)]
}

// CertPool.add_cert adds a certificate to a pool.
export function (mutable s: &CertPool).add_cert(cert: &Certificate) {
    if cert == nil {
        panic("adding nil Certificate to CertPool")
    }
    s.add_cert_func(sha256::sum224(cert.raw), cert.raw_subject as string, function() -> (&Certificate, Error) {
        return (cert, nil)
    }, nil)
}

// CertPool.add_cert_func adds metadata about a certificate to a pool, along with
// a func to fetch that certificate later when needed.
// The rawSubject is Certificate.RawSubject and must be non-empty.
// The getCert func may be called 0 or more times.
function (mutable s: &CertPool).add_cert_func(raw_sum224: Sum224, raw_subject: string, get_cert: () -> (&Certificate, Error), constraint: ([&Certificate]) -> Error) {
    if get_cert == nil {
        panic("getCert can't be nil")
    }
    if s.have_sum[raw_sum224] {
        return
    }
    s.have_sum[raw_sum224] = true
    s.lazy_certs = s.lazy_certs.appending(LazyCert { raw_subject: raw_subject as [byte], get_cert: get_cert, constraint: constraint })
    s.by_name[raw_subject] = s.by_name[raw_subject].appending(s.lazy_certs.length() - 1)
}

// CertPool.append_certs_from_pem attempts to parse a series of PEM encoded certificates.
// It appends any certificates found to s and reports whether any certificates
// were successfully parsed.
// On many Linux systems, /etc/ssl/cert.pem will contain the system wide set
// of root CAs in a format suitable for this function.
export function (mutable s: &CertPool).append_certs_from_pem(mutable pem_certs: [byte]) -> boolean {
    let mutable ok: boolean = false
    while pem_certs.length() > 0 {
        let mutable block: &pem::Block = nil
        (block, pem_certs) = pem::decode(pem_certs)
        if block == nil {
            break
        }
        if block.type != "CERTIFICATE" or block.headers.length() != 0 {
            continue
        }
        let mutable cert_bytes = block.bytes
        let (cert, err) = parse_certificate(cert_bytes)
        if err != nil {
            continue
        }
        let mutable lazy_cert = struct { export once: sync::Once, v: &Certificate } {}
        s.add_cert_func(sha256::sum224(cert.raw), cert.raw_subject as string, function() -> (&Certificate, Error) {
            lazy_cert.once.do(function() {
                (lazy_cert.v, _) = parse_certificate(cert_bytes)
                cert_bytes = nil
            })
            return (lazy_cert.v, nil)
        }, nil)
        ok = true
    }
    return ok
}

// CertPool.subjects returns a list of the DER-encoded subjects of
// all of the certificates in the pool.
// Deprecated: if s was returned by `system_cert_pool`, Subjects
// will not include the system roots.
export function (mutable s: &CertPool).subjects() -> [[byte]] {
    let mutable res = ([[byte]])::with_length(s.len())
    for (i, lc) in s.lazy_certs {
        res[i] = lc.raw_subject
    }
    return res
}

// CertPool.equal reports whether s and other are equal.
export function (s: &CertPool).equal(other: &CertPool) -> boolean {
    if s == nil or other == nil {
        return s == other
    }
    if s.system_pool != other.system_pool or s.have_sum.length() != other.have_sum.length() {
        return false
    }
    for h in s.have_sum.keys() {
        if not other.have_sum[h] {
            return false
        }
    }
    return true
}

// CertPool.add_cert_with_constraint adds a certificate to the pool with the additional
// constraint. When Certificate.Verify builds a chain which is rooted by cert,
// it will additionally pass the whole chain to constraint to determine its
// validity. If constraint returns a non-nil error, the chain will be discarded.
// constraint may be called concurrently from multiple tasks.
export function (mutable s: &CertPool).add_cert_with_constraint(cert: &Certificate, constraint: ([&Certificate]) -> Error) {
    if cert == nil {
        panic("adding nil Certificate to CertPool")
    }
    s.add_cert_func(sha256::sum224(cert.raw), cert.raw_subject as string, function() -> (&Certificate, Error) {
        return (cert, nil)
    }, constraint)
}
