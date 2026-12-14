// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/fips140_test.go
module tls

import crypto.ecdsa
import crypto.elliptic
import crypto.fips140
import crypto.internal.boring
import crypto.internal.cryptotest
import crypto.mldsa
import crypto.rand
import crypto.rsa
import crypto.x509
import crypto.x509.pkix
import fmt
import internal.testenv
import math.big
import net
import runtime
import strings
import testing
import time

let mutable test_config_fips140 = &Config {
    time: test_time,
    certificates: [
        test_ecdsap256_cert, test_rsapss_cert, test_ed25519_cert, test_mldsa44_cert,
        test_mldsa65_cert, test_mldsa87_cert
    ],
    root_c_as: test_root_cert_pool,
    server_name: "test.golang.example",
}

function all_cipher_suites_including_tls13() -> [uint16] {
    let mutable s = ([uint16])::with_capacity(cipher_suites_inner.length())
    for suite in cipher_suites_inner {
        s = s.appending(suite.id)
    }
    for suite in cipher_suites_tls13 {
        s = s.appending(suite.id)
    }
    return s
}

function is_tls13_cipher_suite(id: uint16) -> boolean {
    for suite in cipher_suites_tls13 {
        if id == suite.id {
            return true
        }
    }
    return false
}

function generate_key_share(group: CurveID) -> KeyShare {
    let (ke, mutable err) = key_exchange_for_curve_id(group)
    if err != nil {
        panic(err)
    }
    let mutable shares: [KeyShare] = nil
    (_, shares, err) = ke.key_shares(rand::reader)
    if err != nil {
        panic(err)
    }
    return shares[0]
}

export function test_fips_server_protocol_version(t: &testing::T) {
    let test = function(mutable t: &testing::T, name: string, v: uint16, msg: string) {
        t.run(name, function(mutable t: &testing::T) {
            let mutable server_config = test_config_fips140.clone()
            server_config.min_version = VERSION_SSL30
            server_config.max_version = VERSION_TLS13
            let mutable client_config = test_config_fips140.clone()
            client_config.min_version = v
            client_config.max_version = v
            let (_, _, err) = test_handshake(t, client_config, server_config)
            if msg == "" {
                if err != nil {
                    t.common.fatalf("got error: %v, expected success", err)
                }
            } else {
                if err == nil {
                    t.common.fatalf("got success, expected error")
                }
                if not strings::contains(err.error(), msg) {
                    t.common.fatalf("got error %v, expected %q", err, msg)
                }
            }
        })
    }
    run_with_fips_disabled(t, function(t: &testing::T) {
        test(t, "VersionTLS10", VERSION_TLS10, "")
        test(t, "VersionTLS11", VERSION_TLS11, "")
        test(t, "VersionTLS12", VERSION_TLS12, "")
        test(t, "VersionTLS13", VERSION_TLS13, "")
    })
    run_with_fips_enabled(t, function(t: &testing::T) {
        test(t, "VersionTLS10", VERSION_TLS10, "supported versions")
        test(t, "VersionTLS11", VERSION_TLS11, "supported versions")
        test(t, "VersionTLS12", VERSION_TLS12, "")
        test(t, "VersionTLS13", VERSION_TLS13, "")
    })
    if not fips140::enforced() {
        cryptotest::rerun_with_fips140_enforced(t)
    }
}

function is_fips_version(v: uint16) -> boolean {
    return v == VERSION_TLS12 or v == VERSION_TLS13
}

function is_fips_cipher_suite(id: uint16) -> boolean {
    let name = cipher_suite_name(id)
    if is_tls13_cipher_suite(id) {
        when id is {
            TLS_AES_128_GCM_SHA256 | TLS_AES_256_GCM_SHA384 => {
                return true
            }
            TLS_CHACHA20_POLY1305_SHA256 => {
                return false
            }
            _ => {
                panic("unknown TLS 1.3 cipher suite: " + name)
            }
        }
    }
    when id is {
        TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256 | TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384 | TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256 | TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384 => {
            return true
        }
        TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256 | TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256 => {
            return not boring::ENABLED
        }
    }
    when {
        strings::contains(name, "CHACHA20") => {
            return false
        }
        strings::has_suffix(name, "_SHA") => {
            return false
        }
        strings::has_prefix(name, "TLS_RSA") => {
            return false
        }
        _ => {
            panic("unknown cipher suite: " + name)
        }
    }
}

function is_fips_curve(id: CurveID) -> boolean {
    when id is {
        CURVE_P256 | CURVE_P384 | CURVE_P521 => {
            return true
        }
        X25519_MLKEM768 | SEC_P256R1_MLKEM768 | SEC_P384R1_MLKEM1024 | MLKEM1024 => {
            return not boring::ENABLED
        }
        X25519 => {
            return false
        }
        _ => {
            panic("unknown curve: " + id.string())
        }
    }
}

function is_ecdsa(id: uint16) -> boolean {
    for suite in cipher_suites_inner {
        if suite.id == id {
            return suite.flags & SUITE_EC_SIGN == SUITE_EC_SIGN
        }
    }
    return false
}

function is_fips_signature_scheme(alg: SignatureScheme) -> boolean {
    when alg is {
        PKCS1_WITH_SHA256 | ECDSA_WITH_P256_AND_SHA256 | PKCS1_WITH_SHA384 | ECDSA_WITH_P384_AND_SHA384 | PKCS1_WITH_SHA512 | ECDSA_WITH_P521_AND_SHA512 | PSS_WITH_SHA256 | PSS_WITH_SHA384 | PSS_WITH_SHA512 => {
            return true
        }
        ED25519 | MLDSA44 | MLDSA65 | MLDSA87 => {
            return not boring::ENABLED
        }
        PKCS1_WITH_SHA1 | ECDSA_WITH_SHA1 => {
            return false
        }
        _ => {
            panic("unknown signature scheme: " + alg.string())
        }
    }
}

export function test_fips_server_cipher_suites(mutable t: &testing::T) {
    for id in all_cipher_suites_including_tls13() {
        t.run(fmt::sprintf("suite=%s", cipher_suite_name(id)), function(t: &testing::T) {
            let mutable server_config = test_config_fips140.clone()
            let mutable client_hello = &ClientHelloMsg {
                vers: VERSION_TLS12,
                random: ([byte])::with_length(32),
                cipher_suites: [id],
                compression_methods: [COMPRESSION_NONE],
                supported_curves: [CURVE_P384],
                key_shares: [generate_key_share(CURVE_P384)],
                supported_points: [POINT_FORMAT_UNCOMPRESSED],
                supported_versions: [VERSION_TLS12],
                supported_signature_algorithms: allowed_signature_algorithms_fips,
            }
            if is_tls13_cipher_suite(id) {
                client_hello.supported_versions = [VERSION_TLS13]
            } else {
                server_config.cipher_suites = [id]
            }
            run_with_fips_disabled(t, function(t: &testing::T) {
                test_client_hello(t, server_config, client_hello)
            })
            run_with_fips_enabled(t, function(t: &testing::T) {
                let mutable msg = ""
                if not is_fips_cipher_suite(id) {
                    msg = "no cipher suite supported by both client and server"
                }
                test_client_hello_failure(t, server_config, client_hello, msg)
            })
        })
    }
    if not fips140::enforced() {
        cryptotest::rerun_with_fips140_enforced(t)
    }
}

export function test_fips_server_curves(mutable t: &testing::T) {
    set_policy(t, "all", "all")
    for curveid in curve_preference_order() {
        t.run(fmt::sprintf("curve=%v", curveid), function(t: &testing::T) {
            let mutable test_config = test_config_fips140.clone()
            test_config.curve_preferences = [curveid]
            run_with_fips_disabled(t, function(mutable t: &testing::T) {
                {
                    let (_, _, err) = test_handshake(t, test_config, test_config)
                    if err != nil {
                        t.common.fatalf("got error: %v, expected success", err)
                    }
                }
            })
            run_with_fips_enabled(t, function(mutable t: &testing::T) {
                let (_, _, err) = test_handshake(t, test_config, test_config)
                if err != nil and is_fips_curve(curveid) {
                    t.common.fatalf("got error: %v, expected success", err)
                } else if err == nil and not is_fips_curve(curveid) {
                    t.common.fatalf("got success, expected error")
                }
            })
        })
    }
    if not fips140::enforced() {
        cryptotest::rerun_with_fips140_enforced(t)
    }
}

function fips_handshake(t: &testing::T, client_config: &Config, server_config: &Config) -> (Error, Error) {
    let mutable client_err: Error = nil
    let mutable server_err: Error = nil
    let (c, s) = local_pipe(t)
    let mutable client = client(c, client_config)
    let mutable server = server(s, server_config)
    let done = Channel<Error>::new(1)
    concurrently { function() {
        done.send(client.handshake())
        c.close()
    }() }
    server_err = server.handshake()
    s.close()
    client_err = done.receive()
    return (client_err, server_err)
}

export function test_fips_server_signature_and_hash(mutable t: &testing::T) {
    defer function() {
        testing_only_supported_signature_algorithms = nil
    }()
    testenv::set_godebug(t, "tlssha1=1")
    for sig_hash in default_supported_signature_algorithms() {
        t.run(fmt::sprintf("%v", sig_hash), function(t: &testing::T) {
            let is_mldsa = sig_hash == MLDSA44 or sig_hash == MLDSA65 or sig_hash == MLDSA87
            if is_mldsa {
                cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
            }
            let mutable server_config = test_config_fips140.clone()
            testing_only_supported_signature_algorithms = [sig_hash]
            if not is_mldsa {
                server_config.max_version = VERSION_TLS12
            }
            run_with_fips_disabled(t, function(mutable t: &testing::T) {
                let (client_err, server_err) = fips_handshake(t, test_config_fips140, server_config)
                if client_err != nil {
                    t.common.fatalf("expected handshake with %v to succeed; client error: %v; server error: %v", sig_hash, client_err, server_err)
                }
            })
            run_with_fips_enabled(t, function(mutable t: &testing::T) {
                let (client_err, _) = fips_handshake(t, test_config_fips140, server_config)
                if is_fips_signature_scheme(sig_hash) {
                    if client_err != nil {
                        t.common.fatalf("expected handshake with %v to succeed; err=%v", sig_hash, client_err)
                    }
                } else {
                    if client_err == nil {
                        t.common.fatalf("expected handshake with %v to fail, but it succeeded", sig_hash)
                    }
                }
            })
        })
    }
    if not fips140::enforced() {
        cryptotest::rerun_with_fips140_enforced(t)
    }
}

export function test_fips_client_hello(t: &testing::T) {
    run_with_fips_enabled(t, test_fips_client_hello_inner)
}

function test_fips_client_hello_inner(mutable t: &testing::T) {
    let (c, s) = net::pipe()
    defer c.close()
    defer s.close()
    let mutable client_config = test_config_fips140.clone()
    client_config.min_version = VERSION_SSL30
    client_config.max_version = VERSION_TLS13
    client_config.cipher_suites = all_cipher_suites_including_tls13()
    client_config.curve_preferences = curve_preference_order()
    concurrently { client(c, client_config).handshake() }
    let mutable srv = server(s, test_config_fips140)
    let (msg, err) = srv.read_handshake(nil)
    if err != nil {
        t.common.fatal(err)
    }
    let (hello, ok) = try_as<&ClientHelloMsg>(msg)
    if not ok {
        t.common.fatalf("unexpected message type %T", msg)
    }
    if not is_fips_version(hello.vers) {
        t.common.errorf("client vers=%#x", hello.vers)
    }
    for v in hello.supported_versions {
        if not is_fips_version(v) {
            t.common.errorf("client offered disallowed version %#x", v)
        }
    }
    for id in hello.cipher_suites {
        if not is_fips_cipher_suite(id) {
            t.common.errorf("client offered disallowed suite %v", cipher_suite_name(id))
        }
    }
    for id in hello.supported_curves {
        if not is_fips_curve(id) {
            t.common.errorf("client offered disallowed curve %v", id)
        }
    }
    for sig_hash in hello.supported_signature_algorithms {
        if not is_fips_signature_scheme(sig_hash) {
            t.common.errorf("client offered disallowed signature-and-hash %v", sig_hash)
        }
    }
}

export function test_fips_cert_algs(mutable t: &testing::T) {
    if testenv::cpu_is_slow() {
        t.common.skipf("skipping on %s/%s because key generation takes too long", runtime::GOOS, runtime::GOARCH)
    }
    let r1 = fips_cert(t, "R1", fips_rsa_key(t, 2048), nil, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let r2 = fips_cert(t, "R2", fips_rsa_key(t, 1024), nil, FIPS_CERT_CA)
    let r3 = fips_cert(t, "R3", fips_rsa_key(t, 4096), nil, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let m1_r1 = fips_cert(t, "M1_R1", fips_ecdsa_key(t, elliptic::p256()), r1, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let m2_r1 = fips_cert(t, "M2_R1", fips_ecdsa_key(t, elliptic::p224()), r1, FIPS_CERT_CA)
    let i_r1 = fips_cert(t, "I_R1", fips_rsa_key(t, 3072), r1, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let i_r2 = fips_cert(t, "I_R2", i_r1.key, r2, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let i_m1 = fips_cert(t, "I_M1", i_r1.key, m1_r1, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let i_m2 = fips_cert(t, "I_M2", i_r1.key, m2_r1, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let i_r3 = fips_cert(t, "I_R3", fips_rsa_key(t, 3072), r3, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    fips_cert(t, "I_R3", i_r3.key, r3, FIPS_CERT_CA | FIPS_CERT_FIPSOK)
    let l1_i = fips_cert(t, "L1_I", fips_ecdsa_key(t, elliptic::p384()), i_r1, FIPS_CERT_LEAF | FIPS_CERT_FIPSOK)
    let l2_i = fips_cert(t, "L2_I", fips_rsa_key(t, 1024), i_r1, FIPS_CERT_LEAF)
    let mutable l3_i: &FipsCertificate = nil
    if fips140::version() != "v1.0.0" {
        let mutable mldsa_flags = FIPS_CERT_LEAF | FIPS_CERT_FIPSOK
        if boring::ENABLED {
            mldsa_flags = FIPS_CERT_LEAF
        }
        l3_i = fips_cert(t, "L3_I", fips_mldsa_key(t, mldsa::mldsa44()), i_r1, mldsa_flags)
    }
    let test_server_cert = function(mutable t: &testing::T, desc: string, pool: &x509::CertPool, key: any, list: [[byte]], ok: boolean) {
        let mutable client_config = test_config_fips140.clone()
        client_config.root_c_as = pool
        client_config.insecure_skip_verify = false
        client_config.server_name = "example.com"
        client_config.time = function() -> time::Time {
            return time::unix(0, 0)
        }
        let mutable server_config = test_config_fips140.clone()
        server_config.certificates = [Certificate { certificate: list, private_key: key }]
        server_config.time = function() -> time::Time {
            return time::unix(0, 0)
        }
        let (client_err, _) = fips_handshake(t, client_config, server_config)
        if (client_err == nil) == ok {
            if ok {
                t.common.logf("%s: accept", desc)
            } else {
                t.common.logf("%s: reject", desc)
            }
        } else {
            if ok {
                t.common.errorf("%s: BAD reject (%v)", desc, client_err)
            } else {
                t.common.errorf("%s: BAD accept", desc)
            }
        }
    }
    let test_client_cert = function(mutable t: &testing::T, desc: string, pool: &x509::CertPool, key: any, list: [[byte]], ok: boolean) {
        let mutable client_config = test_config_fips140.clone()
        client_config.insecure_skip_verify = true
        client_config.certificates = [Certificate { certificate: list, private_key: key }]
        client_config.time = function() -> time::Time {
            return time::unix(0, 0)
        }
        let mutable server_config = test_config_fips140.clone()
        server_config.client_c_as = pool
        server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
        server_config.time = function() -> time::Time {
            return time::unix(0, 0)
        }
        let (_, server_err) = fips_handshake(t, client_config, server_config)
        if (server_err == nil) == ok {
            if ok {
                t.common.logf("%s: accept", desc)
            } else {
                t.common.logf("%s: reject", desc)
            }
        } else {
            if ok {
                t.common.errorf("%s: BAD reject (%v)", desc, server_err)
            } else {
                t.common.errorf("%s: BAD accept", desc)
            }
        }
    }
    let mutable r1pool = x509::new_cert_pool()
    r1pool.add_cert(r1.cert)
    run_with_fips_disabled(t, function(t: &testing::T) {
        test_server_cert(t, "basic", r1pool, l2_i.key, [l2_i.der, i_r1.der], true)
        test_client_cert(t, "basic (client cert)", r1pool, l2_i.key, [l2_i.der, i_r1.der], true)
        if l3_i != nil {
            test_server_cert(t, "basic ML-DSA", r1pool, l3_i.key, [l3_i.der, i_r1.der], true)
            test_client_cert(t, "basic ML-DSA (client cert)", r1pool, l3_i.key, [l3_i.der, i_r1.der], true)
        }
    })
    run_with_fips_enabled(t, function(t: &testing::T) {
        test_server_cert(t, "basic (fips)", r1pool, l2_i.key, [l2_i.der, i_r1.der], false)
        test_client_cert(t, "basic (fips, client cert)", r1pool, l2_i.key, [l2_i.der, i_r1.der], false)
        if l3_i != nil {
            test_server_cert(t, "basic ML-DSA (fips)", r1pool, l3_i.key, [l3_i.der, i_r1.der], l3_i.fips_ok)
            test_client_cert(t, "basic ML-DSA (fips, client cert)", r1pool, l3_i.key, [l3_i.der, i_r1.der], l3_i.fips_ok)
        }
    })
    if t.common.failed() {
        t.common.fatal("basic test failed, skipping exhaustive test")
    }
    if testing::short() {
        t.common.logf("basic test passed; skipping exhaustive test in -short mode")
        return
    }
    {
        let mutable l = 1
        while l <= 2 {
            let mutable leaf = l1_i
            if l == 2 {
                leaf = l2_i
            }
            {
                let mutable i = 0
                while i < 64 {
                    let mutable reachable = { leaf.parent_org: true }
                    let mutable reachable_fips = { leaf.parent_org: leaf.fips_ok }
                    let mutable list: [[byte]] = [leaf.der]
                    let mutable list_name = leaf.name
                    let add_list = function(cond: integer, c: &FipsCertificate) {
                        if cond != 0 {
                            list = list.appending(c.der)
                            list_name += "," + c.name
                            if reachable[c.org] {
                                reachable[c.parent_org] = true
                            }
                            if reachable_fips[c.org] and c.fips_ok {
                                reachable_fips[c.parent_org] = true
                            }
                        }
                    }
                    add_list(i & 1, i_r1)
                    add_list(i & 2, i_r2)
                    add_list(i & 4, i_m1)
                    add_list(i & 8, i_m2)
                    add_list(i & 16, m1_r1)
                    add_list(i & 32, m2_r1)
                    {
                        let mutable r = 1
                        while r <= 3 {
                            let mutable pool = x509::new_cert_pool()
                            let mutable root_name = ","
                            let mutable should_verify = false
                            let mutable should_verify_fips = false
                            let add_root = function(cond: integer, c: &FipsCertificate) {
                                if cond != 0 {
                                    root_name += "," + c.name
                                    pool.add_cert(c.cert)
                                    if reachable[c.org] {
                                        should_verify = true
                                    }
                                    if reachable_fips[c.org] and c.fips_ok {
                                        should_verify_fips = true
                                    }
                                }
                            }
                            add_root(r & 1, r1)
                            add_root(r & 2, r2)
                            root_name = root_name[1..]
                            run_with_fips_disabled(t, function(t: &testing::T) {
                                test_server_cert(t, list_name + "->" + root_name[1..], pool, leaf.key, list, should_verify)
                                test_client_cert(t, list_name + "->" + root_name[1..] + "(client cert)", pool, leaf.key, list, should_verify)
                            })
                            run_with_fips_enabled(t, function(t: &testing::T) {
                                test_server_cert(t, list_name + "->" + root_name[1..] + " (fips)", pool, leaf.key, list, should_verify_fips)
                                test_client_cert(t, list_name + "->" + root_name[1..] + " (fips, client cert)", pool, leaf.key, list, should_verify_fips)
                            })
                            r += 1
                        }
                    }
                    i += 1
                }
            }
            l += 1
        }
    }
}

const FIPS_CERT_CA = 0

const FIPS_CERT_LEAF = 1

const FIPS_CERT_FIPSOK = 0x80

function fips_rsa_key(mutable t: &testing::T, size: integer) -> &rsa::PrivateKey {
    let (k, err) = rsa::generate_key(rand::reader, size)
    if err != nil {
        t.common.fatal(err)
    }
    return k
}

function fips_ecdsa_key(mutable t: &testing::T, curve: elliptic::Curve) -> &ecdsa::PrivateKey {
    let (k, err) = ecdsa::generate_key(curve, rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    return k
}

function fips_mldsa_key(mutable t: &testing::T, params: mldsa::Parameters) -> &mldsa::PrivateKey {
    let (k, err) = mldsa::generate_key(params)
    if err != nil {
        t.common.fatal(err)
    }
    return k
}

struct FipsCertificate {
    name: string,
    org: string,
    parent_org: string,
    der: [byte],
    cert: &x509::Certificate,
    key: any,
    fips_ok: boolean,
}

function fips_cert(mutable t: &testing::T, name: string, key: any, parent: &FipsCertificate, mode: integer) -> &FipsCertificate {
    let mutable org = name
    let mutable parent_org = ""
    {
        let i = strings::index(org, "_")
        if i >= 0 {
            org = org[..<i]
            parent_org = name[i + 1..]
        }
    }
    let mutable tmpl = &x509::Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { organization: [org] },
        not_before: time::unix(0, 0),
        not_after: time::unix(0, 0),
        key_usage: x509::KEY_USAGE_KEY_ENCIPHERMENT | x509::KEY_USAGE_DIGITAL_SIGNATURE,
        ext_key_usage: [x509::EXT_KEY_USAGE_SERVER_AUTH, x509::EXT_KEY_USAGE_CLIENT_AUTH],
        basic_constraints_valid: true,
    }
    if mode & ~FIPS_CERT_FIPSOK == FIPS_CERT_LEAF {
        tmpl.dns_names = ["example.com"]
    } else {
        tmpl.is_ca = true
        tmpl.key_usage |= x509::KEY_USAGE_CERT_SIGN
    }
    let mutable pcert: &x509::Certificate = nil
    let mutable pkey: any = nil
    if parent != nil {
        pcert = parent.cert
        pkey = parent.key
    } else {
        pcert = tmpl
        pkey = key
    }
    let mutable pub: any = nil
    let mutable desc: string = ""
    when key is {
        &rsa::PrivateKey as k => {
            pub = &k.public_key
            desc = fmt::sprintf("RSA-%d", k.public_key.n.bit_len())
        }
        &ecdsa::PrivateKey as k => {
            pub = &k.public_key
            desc = "ECDSA-" + k.public_key.curve.params().name
        }
        &mldsa::PrivateKey as k => {
            pub = k.public_key()
            desc = k.public_key().parameters().string()
        }
        _ => {
            t.common.fatalf("invalid key %T", key)
        }
    }
    let (der, mutable err) = x509::create_certificate(rand::reader, tmpl, pcert, pub, pkey)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cert: &x509::Certificate = nil
    (cert, err) = x509::parse_certificate(der)
    if err != nil {
        t.common.fatal(err)
    }
    let fips_ok = mode & FIPS_CERT_FIPSOK != 0
    run_with_fips_enabled(t, function(mutable t: &testing::T) {
        if is_certificate_allowed_fips(cert) != fips_ok {
            t.common.errorf("fipsAllowCert(cert with %s key) = %v, want %v", desc, not fips_ok, fips_ok)
        }
    })
    return &FipsCertificate { name: name, org: org, parent_org: parent_org, der: der, cert: cert, key: key, fips_ok: fips_ok }
}
