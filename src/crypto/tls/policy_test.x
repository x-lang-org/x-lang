// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/policy_test.go
module tls

import bytes
import context
import crypto.ecdh
import crypto.elliptic
import crypto.fips140
import crypto.hpke
import crypto.internal.cryptotest
import crypto.tls.internal.fips140tls
import crypto.x509
import fmt
import internal.testenv
import io
import os
import slices
import strings
import testing
import time
import "golang.org/x/crypto/cryptobyte"

function set_policy(mutable t: &testing::T, kex: string, auth: string) {
    t.common.helper()
    for v in [kex, auth] {
        if v != "all" and v != "no256ecc" and v != "pq" {
            t.common.fatalf("unknown policy %q", v)
        }
    }
    if auth == "pq" {
        cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
    }
    let old_kex = kex_policy
    let old_auth = auth_policy
    (kex_policy, auth_policy) = (kex, auth)
    t.common.cleanup(function() {
        (kex_policy, auth_policy) = (old_kex, old_auth)
    })
}

export function test_policy_curves(mutable t: &testing::T) {
    let all: [CurveID] = [
        X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, MLKEM1024, CURVE_P384,
        CURVE_P521, X25519, CURVE_P256
    ]
    let tests: [struct { kex: string, auth: string, version: uint16, want: [CurveID] }] = [struct { kex: string, auth: string, version: uint16, want: [CurveID] } {
        kex: "all",
        auth: "all",
        version: VERSION_TLS13,
        want: all,
    }, struct { kex: string, auth: string, version: uint16, want: [CurveID] } {
        kex: "no256ecc",
        auth: "all",
        version: VERSION_TLS13,
        want: [X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, MLKEM1024, CURVE_P384, CURVE_P521],
    }, struct { kex: string, auth: string, version: uint16, want: [CurveID] } {
        kex: "no256ecc",
        auth: "all",
        version: VERSION_TLS12,
        want: [CURVE_P384, CURVE_P521],
    }, struct { kex: string, auth: string, version: uint16, want: [CurveID] } {
        kex: "pq",
        auth: "all",
        version: VERSION_TLS13,
        want: [X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, MLKEM1024],
    }, struct { kex: string, auth: string, version: uint16, want: [CurveID] } {
        kex: "pq",
        auth: "all",
        version: VERSION_TLS12,
        want: [],
    }, struct { kex: string, auth: string, version: uint16, want: [CurveID] } {
        kex: "all",
        auth: "pq",
        version: VERSION_TLS13,
        want: all,
    }]
    for test in tests {
        t.run(fmt::sprintf("tlskex=%s/tlsauth=%s/%s", test.kex, test.auth, version_name(test.version)), function(mutable t: &testing::T) {
            set_policy(t, test.kex, test.auth)
            let want = slices::delete_func(slices::clone(test.want), function(c: CurveID) -> boolean {
                return fips140tls::required() and c == X25519
            })
            let mutable config = &Config { curve_preferences: all }
            {
                let got = config.curve_preferences(test.version)
                if not slices::equal(got, want) {
                    t.common.errorf("got curves %v, want %v", got, want)
                }
            }
        })
    }
}

export function test_policy_signature_algorithms(mutable t: &testing::T) {
    if fips140tls::required() {
        t.common.skip("the lists are different in TLS FIPS mode")
    }
    cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
    let mldsa: [SignatureScheme] = [MLDSA44, MLDSA65, MLDSA87]
    let tls13: [SignatureScheme] = [
        MLDSA44, MLDSA65, MLDSA87, PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256, ED25519,
        PSS_WITH_SHA384, PSS_WITH_SHA512, ECDSA_WITH_P384_AND_SHA384, ECDSA_WITH_P521_AND_SHA512
    ]
    let tls12: [SignatureScheme] = [
        PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256, ED25519, PSS_WITH_SHA384, PSS_WITH_SHA512,
        PKCS1_WITH_SHA256, PKCS1_WITH_SHA384, PKCS1_WITH_SHA512, ECDSA_WITH_P384_AND_SHA384,
        ECDSA_WITH_P521_AND_SHA512
    ]
    let tests: [struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] }] = [struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] } {
        kex: "all",
        auth: "all",
        version: VERSION_TLS13,
        want: tls13,
    }, struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] } {
        kex: "all",
        auth: "all",
        version: VERSION_TLS12,
        want: tls12,
    }, struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] } {
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS13,
        want: [
            MLDSA44, MLDSA65, MLDSA87, PSS_WITH_SHA256, PSS_WITH_SHA384, PSS_WITH_SHA512,
            ECDSA_WITH_P384_AND_SHA384, ECDSA_WITH_P521_AND_SHA512
        ],
    }, struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] } {
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS12,
        want: [
            PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256, PSS_WITH_SHA384, PSS_WITH_SHA512,
            PKCS1_WITH_SHA256, PKCS1_WITH_SHA384, PKCS1_WITH_SHA512, ECDSA_WITH_P384_AND_SHA384,
            ECDSA_WITH_P521_AND_SHA512
        ],
    }, struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] } {
        kex: "all",
        auth: "pq",
        version: VERSION_TLS13,
        want: mldsa,
    }, struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] } {
        kex: "all",
        auth: "pq",
        version: VERSION_TLS12,
        want: [],
    }, struct { kex: string, auth: string, version: uint16, want: [SignatureScheme] } {
        kex: "pq",
        auth: "all",
        version: VERSION_TLS13,
        want: tls13,
    }]
    for test in tests {
        t.run(fmt::sprintf("tlskex=%s/tlsauth=%s/%s", test.kex, test.auth, version_name(test.version)), function(mutable t: &testing::T) {
            set_policy(t, test.kex, test.auth)
            {
                let got = supported_signature_algorithms(test.version, test.version)
                if not slices::equal(got, test.want) {
                    t.common.errorf("got signature algorithms %v, want %v", got, test.want)
                }
            }
        })
    }
    set_policy(t, "all", "no256ecc")
    let sig_algs: [SignatureScheme] = [ECDSA_WITH_P256_AND_SHA256]
    {
        let (got, err) = select_signature_scheme(VERSION_TLS12, &test_ecdsap384_cert, sig_algs)
        if err != nil or got != ECDSA_WITH_P256_AND_SHA256 {
            t.common.errorf("selected %v, %v for a P-384 key in TLS 1.2, want ECDSAWithP256AndSHA256", got, err)
        }
    }
    t.setenv("GODEBUG", "tlssha1=1")
    let sha1: [SignatureScheme] = [PKCS1_WITH_SHA1, ECDSA_WITH_SHA1]
    {
        let got = supported_signature_algorithms(VERSION_TLS12, VERSION_TLS12)
        if not slices::equal(got[max(got.length() - 2, 0)..], sha1) {
            t.common.errorf("got signature algorithms %v with tlssha1=1, want them to end with %v", got, sha1)
        }
    }
}

export function test_policy_handshake(mutable t: &testing::T) {
    let tests: [struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string }] = [struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "no256ecc/RSA/TLSv12",
        kex: "no256ecc",
        auth: "no256ecc",
        cert: test_rsa2048_cert,
        max_version: VERSION_TLS12,
        want_err: "",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "no256ecc/P384/TLSv12",
        kex: "no256ecc",
        auth: "no256ecc",
        cert: test_ecdsap384_cert,
        max_version: VERSION_TLS12,
        want_err: "",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "no256ecc/P384/TLSv13",
        kex: "no256ecc",
        auth: "no256ecc",
        cert: test_ecdsap384_cert,
        max_version: VERSION_TLS13,
        want_err: "",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "no256ecc/P256/TLSv11",
        kex: "all",
        auth: "no256ecc",
        cert: test_ecdsap256_cert,
        max_version: VERSION_TLS11,
        want_err: "server: tls: certificate is not allowed",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "no256ecc/P256/TLSv12",
        kex: "all",
        auth: "no256ecc",
        cert: test_ecdsap256_cert,
        max_version: VERSION_TLS12,
        want_err: "tlsauth=no256ecc",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "no256ecc/P256/TLSv13",
        kex: "all",
        auth: "no256ecc",
        cert: test_ecdsap256_cert,
        max_version: VERSION_TLS13,
        want_err: "tlsauth=no256ecc",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "no256ecc/Ed25519/TLSv13",
        kex: "all",
        auth: "no256ecc",
        cert: test_ed25519_cert,
        max_version: VERSION_TLS13,
        want_err: "tlsauth=no256ecc",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "kexpq/TLSv13",
        kex: "pq",
        auth: "all",
        cert: test_ecdsap256_cert,
        max_version: VERSION_TLS13,
        want_err: "",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "kexpq/TLSv12",
        kex: "pq",
        auth: "all",
        cert: test_ecdsap256_cert,
        max_version: VERSION_TLS12,
        want_err: "GODEBUG setting tlskex=pq requires TLS 1.3",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "pq/MLDSA/TLSv13",
        kex: "pq",
        auth: "pq",
        cert: test_mldsa65_cert,
        max_version: VERSION_TLS13,
        want_err: "",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "pq/RSA/TLSv13",
        kex: "all",
        auth: "pq",
        cert: test_rsa2048_cert,
        max_version: VERSION_TLS13,
        want_err: "tlsauth=pq",
    }, struct { name: string, kex: string, auth: string, cert: Certificate, max_version: uint16, want_err: string } {
        name: "authpq/MLDSA/TLSv12",
        kex: "all",
        auth: "pq",
        cert: test_mldsa65_cert,
        max_version: VERSION_TLS12,
        want_err: "GODEBUG setting tlsauth=pq requires TLS 1.3",
    }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            if fips140tls::required() and (test.cert.leaf == test_ed25519_cert.leaf or test.max_version < VERSION_TLS12) {
                t.common.skip("skipping test not compatible with TLS FIPS mode")
            }
            set_policy(t, test.kex, test.auth)
            let server_config = &Config { certificates: [test.cert], time: test_time, min_version: VERSION_TLS10 }
            let client_config = &Config {
                insecure_skip_verify: true,
                server_name: "servername",
                min_version: VERSION_TLS10,
                max_version: test.max_version,
                time: test_time,
            }
            let (ss, cs, err) = test_handshake(t, client_config, server_config)
            if test.want_err != "" {
                if err == nil or not strings::contains(err.error(), test.want_err) {
                    t.common.errorf("got error %v, want it to contain %q", err, test.want_err)
                }
                return
            }
            if err != nil {
                t.common.fatal(err)
            }
            if ss.version != test.max_version or cs.version != test.max_version {
                t.common.errorf("got versions %#x and %#x, want %#x", ss.version, cs.version, test.max_version)
            }
            if not kex_policy_allows_curve(ss.curve_id) or ss.curve_id != cs.curve_id {
                t.common.errorf("got curves %v and %v", ss.curve_id, cs.curve_id)
            }
        })
    }
}

export function test_policy_kex_certificate_curve(mutable t: &testing::T) {
    set_policy(t, "no256ecc", "all")
    let mutable chi = &ClientHelloInfo {
        supported_versions: [VERSION_TLS12],
        supported_curves: [CURVE_P256, CURVE_P384],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        signature_schemes: [ECDSA_WITH_P256_AND_SHA256],
    }
    {
        let err = chi.supports_certificate(&test_ecdsap256_cert)
        if err != nil {
            t.common.fatalf("P-256 signing key with P-384 key exchange: %v", err)
        }
    }
    chi.supported_curves = [CURVE_P384]
    {
        let err = chi.supports_certificate(&test_ecdsap256_cert)
        if err == nil {
            t.common.error("accepted certificate on a curve the client did not offer")
        }
    }
}

export function test_policy_client_hello_signature_algorithms(mutable t: &testing::T) {
    set_policy(t, "all", "no256ecc")
    for max_version in [VERSION_TLS12, VERSION_TLS13] {
        let mutable c = client(nil, &Config { server_name: "example.com", min_version: VERSION_TLS12, max_version: max_version })
        let (hello, _, _, err) = c.make_client_hello()
        if err != nil {
            t.common.fatal(err)
        }
        for algorithms in [hello.supported_signature_algorithms, hello.supported_signature_algorithms_cert] {
            {
                let got = slices::contains(algorithms, ECDSA_WITH_P256_AND_SHA256)
                let want = max_version == VERSION_TLS12
                if got != want {
                    t.common.errorf("max %s: got %v, want ECDSA/SHA-256 present = %t", version_name(max_version), algorithms, want)
                }
            }
        }
    }
}

export function test_policy_certificate_selection(mutable t: &testing::T) {
    for version in [VERSION_TLS10, VERSION_TLS11, VERSION_TLS12, VERSION_TLS13] {
        t.run(version_name(version), function(mutable t: &testing::T) {
            if fips140tls::required() and version < VERSION_TLS12 {
                t.common.skip("skipping test not compatible with TLS FIPS mode")
            }
            set_policy(t, "all", "no256ecc")
            let server_config = &Config { certificates: [test_ecdsap256_cert, test_ecdsap384_cert], time: test_time, min_version: VERSION_TLS10 }
            let client_config = &Config { insecure_skip_verify: true, min_version: VERSION_TLS10, max_version: version, time: test_time }
            let (_, cs, err) = test_handshake(t, client_config, server_config)
            if err != nil {
                t.common.fatal(err)
            }
            {
                let mutable got = cs.peer_certificates[0]
                if not got.equal(test_ecdsap384_cert.leaf) {
                    t.common.errorf("server selected the certificate of %v, want the P-384 one", got.subject)
                }
            }
        })
    }
}

struct PolicyCerts {
    root_p384: &FipsCertificate,
    root_p256: &FipsCertificate,
    p384: &FipsCertificate,
    p256: &FipsCertificate,
    p384_under_p256: &FipsCertificate,
}

function new_policy_certs(t: &testing::T) -> PolicyCerts {
    const CA = FIPS_CERT_CA | FIPS_CERT_FIPSOK
    const LEAF = FIPS_CERT_LEAF | FIPS_CERT_FIPSOK
    let mutable c = PolicyCerts {}
    c.root_p384 = fips_cert(t, "RP384", fips_ecdsa_key(t, elliptic::p384()), nil, CA)
    c.root_p256 = fips_cert(t, "RP256", fips_ecdsa_key(t, elliptic::p256()), nil, CA)
    c.p384 = fips_cert(t, "L1_RP384", fips_ecdsa_key(t, elliptic::p384()), c.root_p384, LEAF)
    c.p256 = fips_cert(t, "L2_RP384", fips_ecdsa_key(t, elliptic::p256()), c.root_p384, LEAF)
    c.p384_under_p256 = fips_cert(t, "L3_RP256", fips_ecdsa_key(t, elliptic::p384()), c.root_p256, LEAF)
    return c
}

struct PolicyPeers {
    server_cert: &FipsCertificate,
    server_root: &FipsCertificate,
    client_cert: &FipsCertificate,
    client_root: &FipsCertificate,
}

function (p: PolicyPeers).configs(version: uint16) -> (&Config, &Config) {
    let mutable client_config: &Config = nil
    let mutable server_config: &Config = nil
    let now = function() -> time::Time {
        return time::unix(0, 0)
    }
    let certificate = function(c: &FipsCertificate) -> [Certificate] {
        return [Certificate { certificate: [c.der], private_key: c.key, leaf: c.cert }]
    }
    let pool = function(c: &FipsCertificate) -> &x509::CertPool {
        let mutable pool = x509::new_cert_pool()
        pool.add_cert(c.cert)
        return pool
    }
    client_config = &Config { server_name: "example.com", time: now, max_version: version }
    server_config = &Config { time: now, certificates: certificate(p.server_cert) }
    if p.server_root != nil {
        client_config.root_c_as = pool(p.server_root)
    } else {
        client_config.insecure_skip_verify = true
    }
    if p.client_cert != nil {
        client_config.certificates = certificate(p.client_cert)
        server_config.client_auth = REQUIRE_ANY_CLIENT_CERT
    }
    if p.client_root != nil {
        server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
        server_config.client_c_as = pool(p.client_root)
    }
    return (client_config, server_config)
}

export function test_policy_certificates(mutable t: &testing::T) {
    let c = new_policy_certs(t)
    const CHAIN_ERR = "certificate chain is not allowed by GODEBUG setting tlsauth=no256ecc"
    let tests: [struct { name: string, peers: PolicyPeers, want_err: string }] = [
        struct { name: string, peers: PolicyPeers, want_err: string } { name: "Server/P384", peers: PolicyPeers { server_cert: c.p384, server_root: c.root_p384 }, want_err: "" },
        struct { name: string, peers: PolicyPeers, want_err: string } { name: "Server/P384UnderP256", peers: PolicyPeers { server_cert: c.p384_under_p256, server_root: c.root_p256 }, want_err: CHAIN_ERR },
        struct { name: string, peers: PolicyPeers, want_err: string } { name: "Client/P384", peers: PolicyPeers { server_cert: c.p384, client_cert: c.p384, client_root: c.root_p384 }, want_err: "" },
        struct { name: string, peers: PolicyPeers, want_err: string } { name: "Client/P384UnderP256", peers: PolicyPeers { server_cert: c.p384, client_cert: c.p384_under_p256, client_root: c.root_p256 }, want_err: CHAIN_ERR },
        struct { name: string, peers: PolicyPeers, want_err: string } { name: "Client/P256", peers: PolicyPeers { server_cert: c.p384, client_cert: c.p256 }, want_err: "client didn't provide a certificate" }
    ]
    for test in tests {
        for version in [VERSION_TLS12, VERSION_TLS13] {
            t.run(test.name + "/" + version_name(version), function(mutable t: &testing::T) {
                set_policy(t, "all", "no256ecc")
                let (client_config, server_config) = test.peers.configs(version)
                let (ss, cs, err) = test_handshake(t, client_config, server_config)
                if test.want_err != "" {
                    if err == nil or not strings::contains(err.error(), test.want_err) {
                        t.common.errorf("got error %v, want it to contain %q", err, test.want_err)
                    }
                    return
                }
                if err != nil {
                    t.common.fatal(err)
                }
                {
                    let chains = cs.verified_chains
                    if test.peers.server_root != nil and chains.length() != 1 {
                        t.common.errorf("client got %d verified chains, want 1", chains.length())
                    }
                }
                {
                    let chains = ss.verified_chains
                    if test.peers.client_root != nil and chains.length() != 1 {
                        t.common.errorf("server got %d verified chains, want 1", chains.length())
                    }
                }
            })
        }
    }
}

export function test_policy_legacy_client_certificate(mutable t: &testing::T) {
    if fips140tls::required() {
        t.common.skip("skipping test not compatible with TLS FIPS mode")
    }
    set_policy(t, "all", "no256ecc")
    let (c, s) = local_pipe(t)
    defer c.close()
    defer s.close()
    let server_config = &Config {
        certificates: [test_rsa2048_cert],
        time: test_time,
        min_version: VERSION_TLS10,
        client_auth: REQUIRE_ANY_CLIENT_CERT,
    }
    let client_config = &Config {
        insecure_skip_verify: true,
        time: test_time,
        min_version: VERSION_TLS10,
        max_version: VERSION_TLS11,
        get_client_certificate: function(_: &CertificateRequestInfo) -> (&Certificate, Error) {
            return (&test_ecdsap256_cert, nil)
        },
    }
    let done = Channel<struct {}>::new()
    concurrently { function() {
        defer done.close()
        server(s, server_config).handshake()
    }() }
    let err = client(c, client_config).handshake()
    c.close()
    done.receive()
    {
        let want = "tls: certificate is not allowed by GODEBUG setting tlsauth=no256ecc"
        if err == nil or err.error() != want {
            t.common.errorf("got error %v, want %q", err, want)
        }
    }
}

export function test_policy_peer_leaf(mutable t: &testing::T) {
    set_policy(t, "all", "no256ecc")
    let new_conn = function(mutable t: &testing::T, client: boolean, config: &Config) -> &Conn {
        let (c, s) = local_pipe(t)
        t.common.cleanup(function() {
            c.close()
            s.close()
        })
        concurrently { io::copy(io::discard, s) }
        let mutable conn = server(c, config)
        if client {
            conn = client(c, config)
        }
        conn.vers = VERSION_TLS13
        return conn
    }
    let check = function(side: string, p256_err: Error, p384_err: Error) {
        let want = side + "'s certificate is not allowed by GODEBUG setting tlsauth=no256ecc"
        if p256_err == nil or not strings::contains(p256_err.error(), want) {
            t.common.errorf("got error %v, want %q", p256_err, want)
        }
        if p384_err != nil {
            t.common.errorf("%s's P-384 certificate rejected: %v", side, p384_err)
        }
    }
    let config = &Config { insecure_skip_verify: true, client_auth: REQUIRE_ANY_CLIENT_CERT }
    check("server", new_conn(t, true, config).verify_server_certificate(test_ecdsap256_cert.certificate), new_conn(t, true, config).verify_server_certificate(test_ecdsap384_cert.certificate))
    check("client", new_conn(t, false, config).process_certs_from_client(test_ecdsap256_cert), new_conn(t, false, config).process_certs_from_client(test_ecdsap384_cert))
}

export function test_policy_resumption(mutable t: &testing::T) {
    set_policy(t, "all", "all")
    type Outcome = integer
    const RESUMES: Outcome = 0
    const FULL_HANDSHAKE: Outcome = 1
    // FAILS means the session is declined and then the full handshake
    // fails, since a resumption would have succeeded.
    const FAILS: Outcome = 2
    let c = new_policy_certs(t)
    let unverified = PolicyPeers { server_cert: c.p384 }
    let client_chain = PolicyPeers { server_cert: c.p384, client_cert: c.p384_under_p256, client_root: c.root_p256 }
    const P256 = CURVE_P256
    const P384 = CURVE_P384
    let tests: [struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome }] = [struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "tlskex=no256ecc/Client",
        kex: "no256ecc",
        auth: "all",
        version: VERSION_TLS12,
        peers: unverified,
        client: P256,
        server: P384,
        want: FULL_HANDSHAKE,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "tlskex=no256ecc/Server",
        kex: "no256ecc",
        auth: "all",
        version: VERSION_TLS12,
        peers: unverified,
        client: P384,
        server: P256,
        want: FULL_HANDSHAKE,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "tlskex=no256ecc/Allowed",
        kex: "no256ecc",
        auth: "all",
        version: VERSION_TLS12,
        peers: unverified,
        client: P384,
        server: P384,
        want: RESUMES,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "tlskex=no256ecc/RSA",
        kex: "no256ecc",
        auth: "all",
        version: VERSION_TLS12,
        peers: unverified,
        client: 0,
        server: 0,
        want: RESUMES,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "tlskex=no256ecc",
        kex: "no256ecc",
        auth: "all",
        version: VERSION_TLS13,
        peers: unverified,
        client: P256,
        server: P256,
        want: RESUMES,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "tlskex=pq",
        kex: "pq",
        auth: "all",
        version: VERSION_TLS13,
        peers: unverified,
        client: P256,
        server: P256,
        want: RESUMES,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "ServerLeaf",
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS12,
        peers: PolicyPeers { server_cert: c.p256 },
        client: P256,
        server: P256,
        want: FAILS,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "ServerChain",
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS13,
        peers: PolicyPeers { server_cert: c.p384_under_p256, server_root: c.root_p256 },
        client: P256,
        server: P256,
        want: FAILS,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "ServerAllowed",
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS12,
        peers: PolicyPeers { server_cert: c.p384, server_root: c.root_p384 },
        client: P256,
        server: P256,
        want: RESUMES,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "ClientChain",
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS12,
        peers: client_chain,
        client: P256,
        server: P256,
        want: FAILS,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "ClientChain",
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS13,
        peers: client_chain,
        client: P256,
        server: P256,
        want: FAILS,
    }, struct { name: string, kex: string, auth: string, version: uint16, peers: PolicyPeers, client: CurveID, server: CurveID, want: Outcome } {
        name: "ClientAllowed",
        kex: "all",
        auth: "no256ecc",
        version: VERSION_TLS13,
        peers: PolicyPeers { server_cert: c.p384, client_cert: c.p384, client_root: c.root_p384 },
        client: P256,
        server: P256,
        want: RESUMES,
    }]
    for test in tests {
        t.run(test.name + "/" + version_name(test.version), function(mutable t: &testing::T) {
            let (mutable client_config, mutable server_config) = test.peers.configs(test.version)
            client_config.client_session_cache = new_lru_client_session_cache(1)
            client_config.curve_preferences = [P256]
            {
                let (_, _, err) = test_handshake(t, client_config, server_config)
                if err != nil {
                    t.common.fatalf("handshake failed: %v", err)
                }
            }
            let (mutable state, _, mutable err) = test_handshake(t, client_config, server_config)
            if err != nil or not state.did_resume or state.curve_id != P256 {
                t.common.fatalf("got DidResume = %v with %v, %v, want resumption with P-256", state.did_resume, state.curve_id, err)
            }
            let (mutable session, ok) = client_config.client_session_cache.get("example.com")
            if not ok {
                t.common.fatal("session not found in the client cache")
            }
            session.session.curve_id = test.client
            server_config.unwrap_session = function(identity: [byte], cs: ConnectionState) -> (&SessionState, Error) {
                let (mutable session, err) = server_config.decrypt_ticket(identity, cs)
                if session != nil {
                    session.curve_id = test.server
                }
                return (session, err)
            }
            client_config.curve_preferences = nil
            set_policy(t, test.kex, test.auth)
            (state, _, err) = test_handshake(t, client_config, server_config)
            if test.want == FAILS {
                if err == nil {
                    t.common.errorf("handshake succeeded (resumed: %v), want error", state.did_resume)
                }
                return
            }
            if err != nil {
                t.common.fatalf("handshake failed: %v", err)
            }
            if state.did_resume != (test.want == RESUMES) {
                t.common.errorf("DidResume = %v", state.did_resume)
            }
            if state.curve_id != 0 and not kex_policy_allows_curve(state.curve_id) {
                t.common.errorf("connection used disallowed key exchange %v", state.curve_id)
            }
        })
    }
}

export function test_policy_resumption_chains(mutable t: &testing::T) {
    const CA = FIPS_CERT_CA | FIPS_CERT_FIPSOK
    const LEAF = FIPS_CERT_LEAF | FIPS_CERT_FIPSOK
    let root_p384 = fips_cert(t, "RA", fips_ecdsa_key(t, elliptic::p384()), nil, CA)
    let root_p256 = fips_cert(t, "RB", fips_ecdsa_key(t, elliptic::p256()), nil, CA)
    let intermediate_key = fips_ecdsa_key(t, elliptic::p384())
    let intermediate_a = fips_cert(t, "I_RA", intermediate_key, root_p384, CA)
    let intermediate_b = fips_cert(t, "I_RB", intermediate_key, root_p256, CA)
    let l = fips_cert(t, "L_I", fips_ecdsa_key(t, elliptic::p384()), intermediate_a, LEAF)
    let cert = Certificate { certificate: [l.der, intermediate_a.der, intermediate_b.der], private_key: l.key }
    let mutable roots = x509::new_cert_pool()
    roots.add_cert(root_p384.cert)
    roots.add_cert(root_p256.cert)
    let now = function() -> time::Time {
        return time::unix(0, 0)
    }
    t.run("RebuiltChain", function(mutable t: &testing::T) {
        set_policy(t, "all", "no256ecc")
        let mutable trusted = x509::new_cert_pool()
        trusted.add_cert(root_p256.cert)
        let cached: [[&x509::Certificate]] = [[l.cert, intermediate_b.cert]]
        if any_valid_verified_chain(cached, x509::VerifyOptions { roots: trusted, current_time: now() }) {
            t.common.error("accepted a cached chain whose trust anchor was replaced")
        }
    })
    for version in [VERSION_TLS12, VERSION_TLS13] {
        t.run(version_name(version), function(mutable t: &testing::T) {
            let mutable client_config = &Config {
                server_name: "example.com",
                time: now,
                max_version: version,
                root_c_as: roots,
                certificates: [cert],
                client_session_cache: new_lru_client_session_cache(1),
            }
            let mutable server_config = &Config { time: now, certificates: [cert], client_auth: REQUIRE_AND_VERIFY_CLIENT_CERT, client_c_as: roots }
            let handshake = function(want_resume: boolean, want_chains: integer) {
                t.common.helper()
                let (ss, cs, err) = test_handshake(t, client_config, server_config)
                if err != nil {
                    t.common.fatalf("handshake failed: %v", err)
                }
                if ss.did_resume != want_resume {
                    t.common.errorf("DidResume = %v, want %v", ss.did_resume, want_resume)
                }
                for (side, chains) in { "client": cs.verified_chains, "server": ss.verified_chains } {
                    if chains.length() != want_chains {
                        t.common.errorf("%s got %d verified chains, want %d", side, chains.length(), want_chains)
                    }
                    for chain in chains {
                        for c in chain {
                            if not auth_policy_allows_public_key(c.public_key) {
                                t.common.errorf("%s got a verified chain with disallowed certificate %v", side, c.subject)
                            }
                        }
                    }
                }
            }
            handshake(false, 2)
            handshake(true, 2)
            let (session, ok) = client_config.client_session_cache.get("example.com")
            if not ok {
                t.common.fatal("session not found in client cache")
            }
            set_policy(t, "all", "no256ecc")
            handshake(true, 1)
            let mutable p256_only = x509::new_cert_pool()
            p256_only.add_cert(root_p256.cert)
            for side in ["Client", "Server"] {
                t.run(side, function(mutable t: &testing::T) {
                    let mutable cli = client_config.clone()
                    let mutable srv = server_config.clone()
                    cli.client_session_cache = new_lru_client_session_cache(1)
                    cli.client_session_cache.put("example.com", session)
                    if side == "Client" {
                        cli.root_c_as = p256_only
                    } else {
                        srv.client_c_as = p256_only
                    }
                    let (_, _, err) = test_handshake(t, cli, srv)
                    if err == nil or not strings::contains(err.error(), "certificate chain is not allowed by GODEBUG setting tlsauth=no256ecc") {
                        t.common.errorf("got %v, want full handshake rejecting the P-256 chain", err)
                    }
                })
            }
        })
    }
}

export function test_policy_early_data(mutable t: &testing::T) {
    set_policy(t, "all", "all")
    let run = function(mutable t: &testing::T, curve: CurveID, unrecorded: boolean) {
        let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
        client_config.tls_config.min_version = VERSION_TLS13
        client_config.tls_config.client_session_cache = new_lru_client_session_cache(1)
        client_config.tls_config.next_protos = ["h3"]
        client_config.tls_config.curve_preferences = [curve]
        let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
        server_config.tls_config.min_version = VERSION_TLS13
        server_config.tls_config.next_protos = ["h3"]
        let mutable cli = new_test_quic_client(t, client_config)
        cli.conn.set_transport_parameters(nil)
        let mutable srv = new_test_quic_server(t, server_config)
        srv.conn.set_transport_parameters(nil)
        srv.ticket_opts.early_data = true
        {
            let err = run_test_quic_connection(context::background(), cli, srv, nil)
            if err != nil {
                t.common.fatalf("error during first connection handshake: %v", err)
            }
        }
        {
            let got = cli.conn.connection_state().curve_id
            if got != curve {
                t.common.fatalf("first connection used %v, want %v", got, curve)
            }
        }
        if unrecorded {
            let (mutable session, ok) = client_config.tls_config.client_session_cache.get(client_config.tls_config.server_name)
            if not ok {
                t.common.fatal("session not found in the client cache")
            }
            session.session.curve_id = 0
        }
        client_config.tls_config.curve_preferences = [CURVE_P384]
        set_policy(t, "no256ecc", "all")
        cli = new_test_quic_client(t, client_config)
        cli.conn.set_transport_parameters(nil)
        srv = new_test_quic_server(t, server_config)
        srv.conn.set_transport_parameters(nil)
        {
            let err = run_test_quic_connection(context::background(), cli, srv, nil)
            if err != nil {
                t.common.fatalf("error during second connection handshake: %v", err)
            }
        }
        if not cli.conn.connection_state().did_resume {
            t.common.errorf("second connection did not use session resumption")
        }
        {
            let got = cli.conn.connection_state().curve_id
            if got != CURVE_P384 {
                t.common.fatalf("second connection used %v, want %v", got, CURVE_P384)
            }
        }
        let cli_secret = cli.write_secret[QUIC_ENCRYPTION_LEVEL_EARLY]
        if cli_secret.secret == nil {
            t.common.errorf("client did not receive early data write secret")
        }
        let srv_secret = srv.read_secret[QUIC_ENCRYPTION_LEVEL_EARLY]
        if srv_secret.secret == nil {
            t.common.errorf("server did not receive early data read secret")
        }
        if cli_secret.suite != srv_secret.suite or not bytes::equal(cli_secret.secret, srv_secret.secret) {
            t.common.errorf("client early data secret does not match server")
        }
        if cli.early_data_rejected {
            t.common.errorf("client received QUICEarlyDataRejected")
        }
    }
    t.run("server", function(t: &testing::T) {
        run(t, X25519_MLKEM768, false)
    })
    t.run("client", function(t: &testing::T) {
        run(t, CURVE_P256, false)
    })
    t.run("client/unrecorded", function(t: &testing::T) {
        run(t, X25519_MLKEM768, true)
    })
}

function test_ech_key(mutable t: &testing::T, id: uint8, kem: hpke::KEM) -> EncryptedClientHelloKey {
    t.common.helper()
    let (priv, mutable err) = kem.generate_key()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable priv_bytes: [byte] = nil
    (priv_bytes, err) = priv.bytes()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b = cryptobyte::Builder {}
    b.add_uint16(EXTENSION_ENCRYPTED_CLIENT_HELLO)
    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint8(id)
        b.add_uint16(kem.id())
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(priv.public_key().bytes())
        })
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_uint16(0x0001)
            b.add_uint16(0x0001)
        })
        b.add_uint8(32)
        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes("public.example" as [byte])
        })
        b.add_uint16(0)
    })
    return EncryptedClientHelloKey { config: b.bytes_or_panic(), private_key: priv_bytes, send_as_retry: true }
}

function test_ech_config_list(keys: [EncryptedClientHelloKey]...) -> [byte] {
    let mutable b = cryptobyte::Builder {}
    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        for k in keys {
            b.add_bytes(k.config)
        }
    })
    return b.bytes_or_panic()
}

function test_ech_configs(keys: [EncryptedClientHelloKey]...) -> (&Config, &Config) {
    let mutable client_config: &Config = nil
    let mutable server_config: &Config = nil
    (client_config, server_config) = (test_config_client.clone(), test_config_server.clone())
    client_config.min_version = VERSION_TLS13
    client_config.server_name = "test.golang.example"
    client_config.encrypted_client_hello_config_list = test_ech_config_list(keys...)
    server_config.encrypted_client_hello_keys = keys
    return (client_config, server_config)
}

export function test_policy_ech(mutable t: &testing::T) {
    if fips140tls::required() {
        t.common.skip("skipping test not compatible with TLS FIPS mode")
    }
    let x25519 = test_ech_key(t, 1, hpke::dhkem(ecdh::x25519()))
    let p256 = test_ech_key(t, 2, hpke::dhkem(ecdh::p256()))
    let p384 = test_ech_key(t, 3, hpke::dhkem(ecdh::p384()))
    let p521 = test_ech_key(t, 4, hpke::dhkem(ecdh::p521()))
    let mlkem768 = test_ech_key(t, 5, hpke::mlkem768())
    let mlkem1024 = test_ech_key(t, 6, hpke::mlkem1024())
    let mlkem768_x25519 = test_ech_key(t, 7, hpke::mlkem768_x25519())
    let mlkem768_p256 = test_ech_key(t, 8, hpke::mlkem768_p256())
    let mlkem1024_p384 = test_ech_key(t, 9, hpke::mlkem1024_p384())
    let all: [EncryptedClientHelloKey] = [x25519, p256, p384, p521, mlkem768, mlkem1024, mlkem768_x25519, mlkem768_p256, mlkem1024_p384]
    let classical: [EncryptedClientHelloKey] = [x25519, p256, p384, p521]
    alias Keys = [EncryptedClientHelloKey]
    let tests: [struct { name: string, kex: string, keys: Keys, allowed: Keys }] = [struct { name: string, kex: string, keys: Keys, allowed: Keys } { name: "all", kex: "all", keys: all, allowed: all }, struct { name: string, kex: string, keys: Keys, allowed: Keys } {
        name: "no256ecc",
        kex: "no256ecc",
        keys: all,
        allowed: [p384, p521, mlkem768, mlkem1024, mlkem768_x25519, mlkem768_p256, mlkem1024_p384],
    }, struct { name: string, kex: string, keys: Keys, allowed: Keys } {
        name: "pq",
        kex: "pq",
        keys: all,
        allowed: [mlkem768, mlkem1024, mlkem768_x25519, mlkem768_p256, mlkem1024_p384],
    }, struct { name: string, kex: string, keys: Keys, allowed: Keys } {
        name: "pq/Classical",
        kex: "pq",
        keys: classical,
        allowed: nil,
    }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            set_policy(t, test.kex, "all")
            let mutable want_retry: [byte] = nil
            if test.allowed != nil {
                want_retry = test_ech_config_list(test.allowed...)
            }
            {
                let (retry, err) = build_retry_config_list(test.keys)
                if err != nil or not bytes::equal(retry, want_retry) {
                    t.common.errorf("got retry configs %x, %v, want %x", retry, err, want_retry)
                }
            }
            let (client_config, server_config) = test_ech_configs(test.keys...)
            let (ss, cs, err) = test_handshake(t, client_config, server_config)
            if test.allowed == nil {
                if err == nil or not strings::contains(err.error(), "no valid configs") {
                    t.common.errorf("got error %v, want no valid configs", err)
                }
                return
            }
            if err != nil {
                t.common.fatal(err)
            }
            if not ss.ech_accepted or not cs.ech_accepted {
                t.common.errorf("ECH not accepted: server %v, client %v", ss.ech_accepted, cs.ech_accepted)
            }
        })
    }
    t.run("retry/invalid", function(mutable t: &testing::T) {
        let invalid = EncryptedClientHelloKey { config: [1, 2, 3], send_as_retry: true }
        for (kex, want) in { "all": test_ech_config_list(invalid, mlkem768), "pq": test_ech_config_list(mlkem768) } {
            set_policy(t, kex, "all")
            {
                let (got, err) = build_retry_config_list([invalid, mlkem768])
                if err != nil or not bytes::equal(got, want) {
                    t.common.errorf("tlskex=%s: got retry configs %x, %v, want %x", kex, got, err, want)
                }
            }
        }
    })
    t.run("server", function(mutable t: &testing::T) {
        set_policy(t, "all", "all")
        let (client_config, server_config) = test_ech_configs(x25519)
        let (c, s) = local_pipe(t)
        defer c.close()
        defer s.close()
        let done = Channel<struct {}>::new()
        concurrently { function() {
            defer done.close()
            client(c, client_config).handshake()
        }() }
        let header = ([byte])::with_length(RECORD_HEADER_LEN)
        {
            let (_, err) = io::read_full(s, header)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let record = ([byte])::with_length(((header[3] as integer) << 8) | (header[4] as integer))
        {
            let (_, err) = io::read_full(s, record)
            if err != nil {
                t.common.fatal(err)
            }
        }
        c.close()
        done.receive()
        let mutable outer = &ClientHelloMsg {}
        if not outer.unmarshal(record) {
            t.common.fatal("failed to parse ClientHello")
        }
        let mutable server = server(nil, server_config)
        let (mutable hello, mutable ech, mutable err) = server.process_ech_client_hello(outer, [x25519])
        if err != nil or hello == outer or ech == nil or not server.ech_accepted {
            t.common.fatalf("ECH not accepted without policy: %v", err)
        }
        set_policy(t, "no256ecc", "all")
        server = server(nil, server_config)
        (hello, ech, err) = server.process_ech_client_hello(outer, [x25519])
        if err != nil {
            t.common.fatal(err)
        }
        if hello != outer or ech != nil or server.ech_accepted {
            t.common.error("server accepted ECH with a disallowed KEM")
        }
    })
}

export function test_policy_godebug(mutable t: &testing::T) {
    if os::getenv("GO_TLS_POLICY_TEST") == "1" {
        fmt::printf("tlskex=%s,tlsauth=%s\n", kex_policy, auth_policy)
        return
    }
    let mutable auth_pq = "tlskex=all,tlsauth=pq"
    if fips140::version() == "v1.0.0" {
        auth_pq = "panic: crypto/tls: GODEBUG setting tlsauth=pq requires ML-DSA"
    }
    for test in [
        struct { godebug: string, want: string } { godebug: "", want: "tlskex=all,tlsauth=all" },
        struct { godebug: string, want: string } { godebug: "tlskex=,tlsauth=", want: "tlskex=all,tlsauth=all" },
        struct { godebug: string, want: string } { godebug: "tlskex=all", want: "tlskex=all,tlsauth=all" },
        struct { godebug: string, want: string } { godebug: "tlskex=pq,tlsauth=no256ecc", want: "tlskex=pq,tlsauth=no256ecc" },
        struct { godebug: string, want: string } { godebug: "tlsauth=pq", want: auth_pq },
        struct { godebug: string, want: string } { godebug: "tlskex=bogus", want: "panic: crypto/tls: unknown GODEBUG setting tlskex=bogus" },
        struct { godebug: string, want: string } { godebug: "tlsauth=1", want: "panic: crypto/tls: unknown GODEBUG setting tlsauth=1" }
    ] {
        t.run(test.godebug, function(mutable t: &testing::T) {
            let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestPolicyGODEBUG$")
            cmd.env = cmd.environ().appending_all(["GODEBUG=" + test.godebug, "GO_TLS_POLICY_TEST=1"])
            let (out, err) = cmd.combined_output()
            if not strings::contains(out as string, test.want) {
                t.common.errorf("got output %q, want it to contain %q", out, test.want)
            }
            {
                let panics = strings::has_prefix(test.want, "panic: ")
                if panics != (err != nil) {
                    t.common.errorf("got error %v", err)
                }
            }
        })
    }
}
