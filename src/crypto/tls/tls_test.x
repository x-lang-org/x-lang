// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/tls_test.go
module tls

import bytes
import context
import crypto
import crypto.ecdh
import crypto.ecdsa
import crypto.elliptic
import crypto.fips140
import crypto.internal.boring
import crypto.internal.cryptotest
import crypto.mldsa
import crypto.rand
import crypto.tls.internal.fips140tls
import crypto.x509
import crypto.x509.pkix
import encoding.asn1
import encoding.json
import encoding.pem
import errors
import fmt
import internal.testenv
import io
import math
import math.big
import net
import os
import reflect
import slices
import strings
import testing
import time
import "golang.org/x/crypto/cryptobyte"

let test_time = function() -> time::Time {
    return time::unix(1476984729, 0)
}

let mutable test_config_server = &Config { time: test_time, certificates: [
    test_ecdsap256_cert, test_rsa2048_cert, test_ed25519_cert, test_sni_cert,
    test_mldsa44_cert, test_mldsa65_cert, test_mldsa87_cert
], client_c_as: test_client_root_cert_pool }

let mutable test_config_client = &Config {
    time: test_time,
    certificates: [
        test_client_ecdsap256_cert, test_client_rsa2048_cert, test_client_ed25519_cert,
        test_client_mldsa44_cert, test_client_mldsa65_cert, test_client_mldsa87_cert
    ],
    root_c_as: test_root_cert_pool,
    server_name: "test.golang.example",
}

export function test_x509_key_pair(mutable t: &testing::T) {
    let rsa_cert_pem = "-----BEGIN CERTIFICATE-----\nMIIB0zCCAX2gAwIBAgIJAI/M7BYjwB+uMA0GCSqGSIb3DQEBBQUAMEUxCzAJBgNV\nBAYTAkFVMRMwEQYDVQQIDApTb21lLVN0YXRlMSEwHwYDVQQKDBhJbnRlcm5ldCBX\naWRnaXRzIFB0eSBMdGQwHhcNMTIwOTEyMjE1MjAyWhcNMTUwOTEyMjE1MjAyWjBF\nMQswCQYDVQQGEwJBVTETMBEGA1UECAwKU29tZS1TdGF0ZTEhMB8GA1UECgwYSW50\nZXJuZXQgV2lkZ2l0cyBQdHkgTHRkMFwwDQYJKoZIhvcNAQEBBQADSwAwSAJBANLJ\nhPHhITqQbPklG3ibCVxwGMRfp/v4XqhfdQHdcVfHap6NQ5Wok/4xIA+ui35/MmNa\nrtNuC+BdZ1tMuVCPFZcCAwEAAaNQME4wHQYDVR0OBBYEFJvKs8RfJaXTH08W+SGv\nzQyKn0H8MB8GA1UdIwQYMBaAFJvKs8RfJaXTH08W+SGvzQyKn0H8MAwGA1UdEwQF\nMAMBAf8wDQYJKoZIhvcNAQEFBQADQQBJlffJHybjDGxRMqaRmDhX0+6v02TUKZsW\nr5QuVbpQhH6u+0UgcW0jp9QwpxoPTLTWGXEWBBBurxFwiCBhkQ+V\n-----END CERTIFICATE-----\n"
    let rsa_key_pem = testing_key("-----BEGIN RSA TESTING KEY-----\nMIIBOwIBAAJBANLJhPHhITqQbPklG3ibCVxwGMRfp/v4XqhfdQHdcVfHap6NQ5Wo\nk/4xIA+ui35/MmNartNuC+BdZ1tMuVCPFZcCAwEAAQJAEJ2N+zsR0Xn8/Q6twa4G\n6OB1M1WO+k+ztnX/1SvNeWu8D6GImtupLTYgjZcHufykj09jiHmjHx8u8ZZB/o1N\nMQIhAPW+eyZo7ay3lMz1V01WVjNKK9QSn1MJlb06h/LuYv9FAiEA25WPedKgVyCW\nSmUwbPw8fnTcpqDWE3yTO3vKcebqMSsCIBF3UmVue8YU3jybC3NxuXq3wNm34R8T\nxVLHwDXh/6NJAiEAl2oHGGLz64BuAfjKrqwz7qMYr9HCLIe/YsoWq/olzScCIQDi\nD2lWusoe2/nEqfDVVWGWlyJ7yOmqaVm/iNUN9B2N2g==\n-----END RSA TESTING KEY-----\n")
    let key_pem = testing_key("-----BEGIN TESTING KEY-----\nMIIBOwIBAAJBANLJhPHhITqQbPklG3ibCVxwGMRfp/v4XqhfdQHdcVfHap6NQ5Wo\nk/4xIA+ui35/MmNartNuC+BdZ1tMuVCPFZcCAwEAAQJAEJ2N+zsR0Xn8/Q6twa4G\n6OB1M1WO+k+ztnX/1SvNeWu8D6GImtupLTYgjZcHufykj09jiHmjHx8u8ZZB/o1N\nMQIhAPW+eyZo7ay3lMz1V01WVjNKK9QSn1MJlb06h/LuYv9FAiEA25WPedKgVyCW\nSmUwbPw8fnTcpqDWE3yTO3vKcebqMSsCIBF3UmVue8YU3jybC3NxuXq3wNm34R8T\nxVLHwDXh/6NJAiEAl2oHGGLz64BuAfjKrqwz7qMYr9HCLIe/YsoWq/olzScCIQDi\nD2lWusoe2/nEqfDVVWGWlyJ7yOmqaVm/iNUN9B2N2g==\n-----END TESTING KEY-----\n")
    let ecdsa_cert_pem = "-----BEGIN CERTIFICATE-----\nMIIB/jCCAWICCQDscdUxw16XFDAJBgcqhkjOPQQBMEUxCzAJBgNVBAYTAkFVMRMw\nEQYDVQQIEwpTb21lLVN0YXRlMSEwHwYDVQQKExhJbnRlcm5ldCBXaWRnaXRzIFB0\neSBMdGQwHhcNMTIxMTE0MTI0MDQ4WhcNMTUxMTE0MTI0MDQ4WjBFMQswCQYDVQQG\nEwJBVTETMBEGA1UECBMKU29tZS1TdGF0ZTEhMB8GA1UEChMYSW50ZXJuZXQgV2lk\nZ2l0cyBQdHkgTHRkMIGbMBAGByqGSM49AgEGBSuBBAAjA4GGAAQBY9+my9OoeSUR\nlDQdV/x8LsOuLilthhiS1Tz4aGDHIPwC1mlvnf7fg5lecYpMCrLLhauAc1UJXcgl\n01xoLuzgtAEAgv2P/jgytzRSpUYvgLBt1UA0leLYBy6mQQbrNEuqT3INapKIcUv8\nXxYP0xMEUksLPq6Ca+CRSqTtrd/23uTnapkwCQYHKoZIzj0EAQOBigAwgYYCQXJo\nA7Sl2nLVf+4Iu/tAX/IF4MavARKC4PPHK3zfuGfPR3oCCcsAoz3kAzOeijvd0iXb\nH5jBImIxPL4WxQNiBTexAkF8D1EtpYuWdlVQ80/h/f4pBcGiXPqX5h2PQSQY7hP1\n+jwM1FGS4fREIOvlBYr/SzzQRtwrvrzGYxDEDbsC0ZGRnA==\n-----END CERTIFICATE-----\n"
    let ecdsa_key_pem = testing_key("-----BEGIN EC PARAMETERS-----\nBgUrgQQAIw==\n-----END EC PARAMETERS-----\n-----BEGIN EC TESTING KEY-----\nMIHcAgEBBEIBrsoKp0oqcv6/JovJJDoDVSGWdirrkgCWxrprGlzB9o0X8fV675X0\nNwuBenXFfeZvVcwluO7/Q9wkYoPd/t3jGImgBwYFK4EEACOhgYkDgYYABAFj36bL\n06h5JRGUNB1X/Hwuw64uKW2GGJLVPPhoYMcg/ALWaW+d/t+DmV5xikwKssuFq4Bz\nVQldyCXTXGgu7OC0AQCC/Y/+ODK3NFKlRi+AsG3VQDSV4tgHLqZBBus0S6pPcg1q\nkohxS/xfFg/TEwRSSws+roJr4JFKpO2t3/be5OdqmQ==\n-----END EC TESTING KEY-----\n")
    struct Test {
        algo: string,
        cert: string,
        key: string,
    }
    let mutable key_pair_tests: [Test] = [Test { algo: "ECDSA", cert: ecdsa_cert_pem, key: ecdsa_key_pem }, Test { algo: "RSA", cert: rsa_cert_pem, key: rsa_key_pem }, Test { algo: "RSA-untyped", cert: rsa_cert_pem, key: key_pem }]
    if fips140::version() != "v1.0.0" {
        key_pair_tests = key_pair_tests.appending_all([Test { algo: "ML-DSA-44", cert: TEST_MLDSA44_CERT_PEM, key: testing_key(TEST_MLDSA44_KEY_PEM) }, Test { algo: "ML-DSA-65", cert: TEST_MLDSA65_CERT_PEM, key: testing_key(TEST_MLDSA65_KEY_PEM) }, Test { algo: "ML-DSA-87", cert: TEST_MLDSA87_CERT_PEM, key: testing_key(TEST_MLDSA87_KEY_PEM) }])
    }
    t.parallel()
    let mutable pem: [byte] = nil
    for test in key_pair_tests {
        pem = (test.cert + test.key) as [byte]
        {
            let (_, err) = x509_key_pair(pem, pem)
            if err != nil {
                t.common.errorf("Failed to load %s cert followed by %s key: %s", test.algo, test.algo, err)
            }
        }
        pem = (test.key + test.cert) as [byte]
        {
            let (_, err) = x509_key_pair(pem, pem)
            if err != nil {
                t.common.errorf("Failed to load %s key followed by %s cert: %s", test.algo, test.algo, err)
            }
        }
    }
    let (_, mutable err) = x509_key_pair(rsa_key_pem as [byte], rsa_cert_pem as [byte])
    if err == nil {
        t.common.fatalf("X509KeyPair didn't return an error when arguments were switched")
    }
    {
        let sub_str = "been switched"
        if not strings::contains(err.error(), sub_str) {
            t.common.fatalf("Expected %q in the error when switching arguments to X509KeyPair, but the error was %q", sub_str, err)
        }
    }
    (_, err) = x509_key_pair(rsa_cert_pem as [byte], rsa_cert_pem as [byte])
    if err == nil {
        t.common.fatalf("X509KeyPair didn't return an error when both arguments were certificates")
    }
    {
        let sub_str = "certificate"
        if not strings::contains(err.error(), sub_str) {
            t.common.fatalf("Expected %q in the error when both arguments to X509KeyPair were certificates, but the error was %q", sub_str, err)
        }
    }
    const NONSENSE_PEM = "\n-----BEGIN NONSENSE-----\nZm9vZm9vZm9v\n-----END NONSENSE-----\n"
    (_, err) = x509_key_pair(NONSENSE_PEM as [byte], NONSENSE_PEM as [byte])
    if err == nil {
        t.common.fatalf("X509KeyPair didn't return an error when both arguments were nonsense")
    }
    {
        let sub_str = "NONSENSE"
        if not strings::contains(err.error(), sub_str) {
            t.common.fatalf("Expected %q in the error when both arguments to X509KeyPair were nonsense, but the error was %q", sub_str, err)
        }
    }
    {
        let (_, err) = x509_key_pair(rsa_cert_pem as [byte], ecdsa_key_pem as [byte])
        if err == nil {
            t.common.error("Load of RSA certificate succeeded with ECDSA private key")
        }
    }
    {
        let (_, err) = x509_key_pair(ecdsa_cert_pem as [byte], rsa_key_pem as [byte])
        if err == nil {
            t.common.error("Load of ECDSA certificate succeeded with RSA private key")
        }
    }
}

function new_local_listener(t: testing::TB) -> net::Listener {
    t.helper()
    let (mutable ln, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        (ln, err) = net::listen("tcp6", "[::1]:0")
    }
    if err != nil {
        t.fatal(err)
    }
    return ln
}

function run_with_fips_enabled(mutable t: &testing::T, test_func: (&testing::T) -> unit) {
    let original_fips = fips140tls::required()
    defer function() {
        if original_fips {
            fips140tls::force()
        } else {
            fips140tls::testing_only_abandon()
        }
    }()
    fips140tls::force()
    t.run("fips140tls", test_func)
}

function run_with_fips_disabled(mutable t: &testing::T, test_func: (&testing::T) -> unit) {
    if fips140::enforced() {
        t.run("no-fips140tls", function(mutable t: &testing::T) {
            t.common.skip("can't run no-fips140tls tests in fips140=only mode")
        })
        return
    }
    let original_fips = fips140tls::required()
    defer function() {
        if original_fips {
            fips140tls::force()
        } else {
            fips140tls::testing_only_abandon()
        }
    }()
    fips140tls::testing_only_abandon()
    t.run("no-fips140tls", test_func)
}

function skip_fips(mutable t: &testing::T) {
    if fips140tls::required() {
        t.common.skip("skipping test in FIPS mode")
    }
}

export function test_dial_timeout(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let mutable timeout = 100 * time::MICROSECOND
    while not t.common.failed() {
        let acceptc = Channel<net::Conn>::new()
        let listener = new_local_listener(t)
        concurrently { function() {
            loop {
                let (conn, err) = listener.accept()
                if err != nil {
                    acceptc.close()
                    return
                }
                acceptc.send(conn)
            }
        }() }
        let addr = listener.addr().string()
        let dialer = &net::Dialer { timeout: timeout }
        {
            let (mutable conn, err) = dial_with_dialer(dialer, "tcp", addr, nil)
            if err == nil {
                conn.close()
                t.common.errorf("DialWithTimeout unexpectedly completed successfully")
            } else if not is_timeout_error(err) {
                t.common.errorf("resulting error not a timeout: %v\nType %T: %#v", err, err, err)
            }
        }
        listener.close()
        let (lconn, ok) = acceptc.receive()
        if ok {
            t.common.logf("Listener accepted a connection from %s", lconn.remote_addr())
            lconn.close()
        }
        for extra_conn in acceptc {
            t.common.logf("spurious extra connection from %s", extra_conn.remote_addr())
            extra_conn.close()
        }
        if ok {
            break
        }
        t.common.logf("with timeout %v, DialWithDialer returned before listener accepted any connections; retrying", timeout)
        timeout *= 2
    }
}

export function test_deadline_on_write(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let ln = new_local_listener(t)
    defer ln.close()
    let srv_ch = Channel<&Conn>::new(1)
    concurrently { function() {
        let (sconn, err) = ln.accept()
        if err != nil {
            srv_ch.send(nil)
            return
        }
        let mutable srv = server(sconn, test_config_server.clone())
        {
            let err = srv.handshake()
            if err != nil {
                srv_ch.send(nil)
                return
            }
        }
        srv_ch.send(srv)
    }() }
    let mutable client_config = test_config_client.clone()
    client_config.max_version = VERSION_TLS12
    let (mutable conn, mutable err) = dial("tcp", ln.addr().string(), client_config)
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    let mutable srv = srv_ch.receive()
    if srv == nil {
        t.common.error(err)
    }
    let buf = ([byte])::with_length(6)
    {
        let (_, err) = srv.write("foobar" as [byte])
        if err != nil {
            t.common.errorf("Write err: %v", err)
        }
    }
    {
        let (n, err) = conn.read(buf)
        if n != 6 or err != nil or buf as string != "foobar" {
            t.common.errorf("Read = %d, %v, data %q; want 6, nil, foobar", n, err, buf)
        }
    }
    {
        err = srv.set_deadline(time::now())
        if err != nil {
            t.common.fatalf("SetDeadline(time.Now()) err: %v", err)
        }
    }
    {
        (_, err) = srv.write("should fail" as [byte])
        if err == nil {
            t.common.fatal("Write should have timed out")
        }
    }
    {
        err = srv.set_deadline(time::Time {})
        if err != nil {
            t.common.fatalf("SetDeadline(time.Time{}) err: %v", err)
        }
    }
    {
        (_, err) = srv.write("This connection is permanently broken" as [byte])
        if err == nil {
            t.common.fatal("Write which previously failed should still time out")
        }
    }
    {
        let ne = assert_as<net::ErrorValue>(err)
        if ne.temporary() != false {
            t.common.error("Write timed out but incorrectly classified the error as Temporary")
        }
    }
    if not is_timeout_error(err) {
        t.common.error("Write timed out but did not classify the error as a Timeout")
    }
}

type ReaderFunc = ([byte]) -> (integer, Error)

export function (f: ReaderFunc).read(b: [byte]) -> (integer, Error) {
    return f(b)
}

// test_dialer tests that tls.Dialer.DialContext can abort in the middle of a handshake.
// (The other cases are all handled by the existing dial tests in this package, which
// all also flow through the same code shared code paths)
export function test_dialer(mutable t: &testing::T) {
    let ln = new_local_listener(t)
    defer ln.close()
    let unblock_server = Channel<struct {}>::new()
    defer unblock_server.close()
    concurrently { function() {
        let (conn, err) = ln.accept()
        if err != nil {
            return
        }
        defer conn.close()
        unblock_server.receive()
    }() }
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable d = Dialer { config: &Config { rand: function(b: [byte]) -> (integer, Error) {
        cancel()
        return (b.length(), nil)
    } as ReaderFunc, server_name: "foo" } }
    let (_, err) = d.dial_context(ctx, "tcp", ln.addr().string())
    if err != context::canceled {
        t.common.errorf("err = %v; want context.Canceled", err)
    }
}

function is_timeout_error(err: Error) -> boolean {
    {
        let (ne, ok) = try_as<net::ErrorValue>(err)
        if ok {
            return ne.timeout()
        }
    }
    return false
}

// tests that Conn.Read returns (non-zero, io.EOF) instead of
// (non-zero, nil) when a Close (alertCloseNotify) is sitting right
// behind the application data in the buffer.
export function test_conn_read_nonzero_and_eof(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let mutable err: Error = nil
    {
        let mutable delay = time::MILLISECOND
        while delay <= 64 * time::MILLISECOND {
            {
                err = test_conn_read_nonzero_and_eof_inner(t, delay)
                if err == nil {
                    return
                }
            }
            delay *= 2
        }
    }
    t.common.error(err)
}

function test_conn_read_nonzero_and_eof_inner(mutable t: &testing::T, delay: time::Duration) -> Error {
    let ln = new_local_listener(t)
    defer ln.close()
    let srv_ch = Channel<&Conn>::new(1)
    let mutable serr: Error = nil
    concurrently { function() {
        let (sconn, err) = ln.accept()
        if err != nil {
            serr = err
            srv_ch.send(nil)
            return
        }
        let server_config = test_config_server.clone()
        let mutable srv = server(sconn, server_config)
        {
            let err = srv.handshake()
            if err != nil {
                serr = fmt::errorf("handshake: %v", err)
                srv_ch.send(nil)
                return
            }
        }
        srv_ch.send(srv)
    }() }
    let mutable client_config = test_config_client.clone()
    client_config.max_version = VERSION_TLS12
    let (mutable conn, mutable err) = dial("tcp", ln.addr().string(), client_config)
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    let mutable srv = srv_ch.receive()
    if srv == nil {
        return serr
    }
    let buf = ([byte])::with_length(6)
    srv.write("foobar" as [byte])
    let mutable n: integer = 0
    (n, err) = conn.read(buf)
    if n != 6 or err != nil or buf as string != "foobar" {
        return fmt::errorf("Read = %d, %v, data %q; want 6, nil, foobar", n, err, buf)
    }
    srv.write("abcdef" as [byte])
    srv.close()
    time::sleep(delay)
    (n, err) = conn.read(buf)
    if n != 6 or buf as string != "abcdef" {
        return fmt::errorf("Read = %d, buf= %q; want 6, abcdef", n, buf)
    }
    if err != io::eof {
        return fmt::errorf("Second Read error = %v; want io.EOF", err)
    }
    return nil
}

export function test_tls_unique_matches(mutable t: &testing::T) {
    let ln = new_local_listener(t)
    defer ln.close()
    let mutable server_config = test_config_server.clone()
    server_config.max_version = VERSION_TLS12
    let server_tls_uniques = Channel<[byte]>::new()
    let parent_done = Channel<struct {}>::new()
    let child_done = Channel<struct {}>::new()
    defer parent_done.close()
    concurrently { function() {
        defer child_done.close()
        {
            let mutable i = 0
            while i < 2 {
                let (sconn, err) = ln.accept()
                if err != nil {
                    t.common.error(err)
                    return
                }
                let mutable srv = server(sconn, server_config)
                {
                    let err = srv.handshake()
                    if err != nil {
                        t.common.error(err)
                        return
                    }
                }
                wait race {
                    parent_done.receive() => {
                        return
                    }
                    server_tls_uniques.send(srv.connection_state().tls_unique) => {
                    }
                }
                i += 1
            }
        }
    }() }
    let mutable client_config = test_config_client.clone()
    client_config.client_session_cache = new_lru_client_session_cache(1)
    let (mutable conn, mutable err) = dial("tcp", ln.addr().string(), client_config)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable server_tls_uniques_value: [byte] = nil
    wait race {
        child_done.receive() => {
            return
        }
        server_tls_uniques_value = server_tls_uniques.receive() => {
        }
    }
    if not bytes::equal(conn.connection_state().tls_unique, server_tls_uniques_value) {
        t.common.error("client and server channel bindings differ")
    }
    if server_tls_uniques_value == nil or bytes::equal(server_tls_uniques_value, ([byte])::with_length(12)) {
        t.common.error("tls-unique is empty or zero")
    }
    conn.close()
    (conn, err) = dial("tcp", ln.addr().string(), client_config)
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    if not conn.connection_state().did_resume {
        t.common.error("second session did not use resumption")
    }
    wait race {
        child_done.receive() => {
            return
        }
        server_tls_uniques_value = server_tls_uniques.receive() => {
        }
    }
    if not bytes::equal(conn.connection_state().tls_unique, server_tls_uniques_value) {
        t.common.error("client and server channel bindings differ when session resumption is used")
    }
    if server_tls_uniques_value == nil or bytes::equal(server_tls_uniques_value, ([byte])::with_length(12)) {
        t.common.error("resumption tls-unique is empty or zero")
    }
}

export function test_verify_hostname(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let (mutable c, mutable err) = dial("tcp", "www.google.com:https", nil)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = c.verify_hostname("www.google.com")
        if err != nil {
            t.common.fatalf("verify www.google.com: %v", err)
        }
    }
    {
        let err = c.verify_hostname("www.yahoo.com")
        if err == nil {
            t.common.fatalf("verify www.yahoo.com succeeded")
        }
    }
    (c, err) = dial("tcp", "www.google.com:https", &Config { insecure_skip_verify: true })
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = c.verify_hostname("www.google.com")
        if err == nil {
            t.common.fatalf("verify www.google.com succeeded with InsecureSkipVerify=true")
        }
    }
}

export function test_real_resumption(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let config = &Config { server_name: "yahoo.com", client_session_cache: new_lru_client_session_cache(0) }
    for _ in 0..<10 {
        let (mutable conn, mutable err) = dial("tcp", "yahoo.com:443", config)
        if err != nil {
            t.common.log("Dial error:", err)
            continue
        }
        fmt::fprintf(conn, "GET / HTTP/1.1\r\nHost: yahoo.com\r\nConnection: close\r\n\r\n")
        conn.read(([byte])::with_length(4096))
        conn.close()
        (conn, err) = dial("tcp", "yahoo.com:443", config)
        if err != nil {
            t.common.log("second Dial error:", err)
            continue
        }
        let state = conn.connection_state()
        conn.close()
        if state.did_resume {
            return
        }
    }
    t.common.fatal("no connection used session resumption")
}

export function test_conn_close_breaking_write(mutable t: &testing::T) {
    let ln = new_local_listener(t)
    defer ln.close()
    let srv_ch = Channel<&Conn>::new(1)
    let mutable serr: Error = nil
    let mutable sconn: net::Conn = nil
    concurrently { function() {
        let mutable err: Error = nil
        (sconn, err) = ln.accept()
        if err != nil {
            serr = err
            srv_ch.send(nil)
            return
        }
        let server_config = test_config_server.clone()
        let mutable srv = server(sconn, server_config)
        {
            let err = srv.handshake()
            if err != nil {
                serr = fmt::errorf("handshake: %v", err)
                srv_ch.send(nil)
                return
            }
        }
        srv_ch.send(srv)
    }() }
    let (cconn, mutable err) = net::dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer cconn.close()
    let mutable conn = &ChangeImplConn { conn: cconn }
    let client_config = test_config_client.clone()
    let mutable tconn = client(conn, client_config)
    {
        let err = tconn.handshake()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let srv = srv_ch.receive()
    if srv == nil {
        t.common.fatal(serr)
    }
    defer sconn.close()
    let conn_closed = Channel<struct {}>::new()
    conn.close_func = function() -> Error {
        conn_closed.close()
        return nil
    }
    let in_write = Channel<boolean>::new(1)
    let err_conn_closed = errors::new("conn closed for test")
    conn.write_func = function(p: [byte]) -> (integer, Error) {
        in_write.send(true)
        conn_closed.receive()
        return (0, err_conn_closed)
    }
    let close_returned = Channel<boolean>::new(1)
    concurrently { function() {
        in_write.receive()
        tconn.close()
        close_returned.send(true)
    }() }
    (_, err) = tconn.write("foo" as [byte])
    if err != err_conn_closed {
        t.common.errorf("Write error = %v; want errConnClosed", err)
    }
    close_returned.receive()
    {
        let err = tconn.close()
        if err != net::err_closed {
            t.common.errorf("Close error = %v; want net.ErrClosed", err)
        }
    }
}

export function test_conn_close_write(mutable t: &testing::T) {
    let ln = new_local_listener(t)
    defer ln.close()
    let client_done_chan = Channel<struct {}>::new()
    let server_close_write = function() -> Error {
        let (sconn, mutable err) = ln.accept()
        if err != nil {
            return fmt::errorf("accept: %v", err)
        }
        defer sconn.close()
        let server_config = test_config_server.clone()
        let mutable srv = server(sconn, server_config)
        {
            let err = srv.handshake()
            if err != nil {
                return fmt::errorf("handshake: %v", err)
            }
        }
        defer srv.close()
        let mutable data: [byte] = nil
        (data, err) = io::read_all(srv)
        if err != nil {
            return err
        }
        if data.length() > 0 {
            return fmt::errorf("Read data = %q; want nothing", data)
        }
        {
            let err = srv.close_write()
            if err != nil {
                return fmt::errorf("server CloseWrite: %v", err)
            }
        }
        client_done_chan.receive()
        return nil
    }
    let client_close_write = function() -> Error {
        defer client_done_chan.close()
        let client_config = test_config_client.clone()
        let (mutable conn, mutable err) = dial("tcp", ln.addr().string(), client_config)
        if err != nil {
            return err
        }
        {
            let err = conn.handshake()
            if err != nil {
                return err
            }
        }
        defer conn.close()
        {
            let err = conn.close_write()
            if err != nil {
                return fmt::errorf("client CloseWrite: %v", err)
            }
        }
        {
            let (_, err) = conn.write([0])
            if err != err_shutdown {
                return fmt::errorf("CloseWrite error = %v; want errShutdown", err)
            }
        }
        let mutable data: [byte] = nil
        (data, err) = io::read_all(conn)
        if err != nil {
            return err
        }
        if data.length() > 0 {
            return fmt::errorf("Read data = %q; want nothing", data)
        }
        return nil
    }
    let err_chan = Channel<Error>::new(2)
    concurrently { function() {
        err_chan.send(server_close_write())
    }() }
    concurrently { function() {
        err_chan.send(client_close_write())
    }() }
    {
        let mutable i = 0
        while i < 2 {
            wait race {
                let err = err_chan.receive() => {
                    if err != nil {
                        t.common.fatal(err)
                    }
                }
                time::after(10 * time::SECOND).receive() => {
                    t.common.fatal("deadlock")
                }
            }
            i += 1
        }
    }
    {
        let ln2 = new_local_listener(t)
        defer ln2.close()
        let (net_conn, err) = net::dial("tcp", ln2.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer net_conn.close()
        let mutable conn = client(net_conn, test_config_client.clone())
        {
            let err = conn.close_write()
            if err != err_early_close_write {
                t.common.errorf("CloseWrite error = %v; want errEarlyCloseWrite", err)
            }
        }
    }
}

export function test_warning_alert_flood(mutable t: &testing::T) {
    let ln = new_local_listener(t)
    defer ln.close()
    let server = function() -> Error {
        let (sconn, mutable err) = ln.accept()
        if err != nil {
            return fmt::errorf("accept: %v", err)
        }
        defer sconn.close()
        let server_config = test_config_server.clone()
        let mutable srv = server(sconn, server_config)
        {
            let err = srv.handshake()
            if err != nil {
                return fmt::errorf("handshake: %v", err)
            }
        }
        defer srv.close()
        (_, err) = io::read_all(srv)
        if err == nil {
            return errors::new("unexpected lack of error from server")
        }
        const EXPECTED = "too many ignored"
        {
            let str = err.error()
            if not strings::contains(str, EXPECTED) {
                return fmt::errorf("expected error containing %q, but saw: %s", EXPECTED, str)
            }
        }
        return nil
    }
    let err_chan = Channel<Error>::new(1)
    concurrently { function() {
        err_chan.send(server())
    }() }
    let mutable client_config = test_config_client.clone()
    client_config.max_version = VERSION_TLS12
    let (mutable conn, err) = dial("tcp", ln.addr().string(), client_config)
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    {
        let err = conn.handshake()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let mutable i = 0
        while i < MAX_USELESS_RECORDS + 1 {
            conn.send_alert(ALERT_NO_RENEGOTIATION)
            i += 1
        }
    }
    {
        let err = err_chan.receive()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_clone_func_fields(mutable t: &testing::T) {
    const EXPECTED_COUNT = 10
    let mutable called = 0
    let mutable c1 = Config {
        time: function() -> time::Time {
            called |= 1 << 0
            return time::Time {}
        },
        get_certificate: function(_: &ClientHelloInfo) -> (&Certificate, Error) {
            called |= 1 << 1
            return (nil, nil)
        },
        get_client_certificate: function(_: &CertificateRequestInfo) -> (&Certificate, Error) {
            called |= 1 << 2
            return (nil, nil)
        },
        get_config_for_client: function(_: &ClientHelloInfo) -> (&Config, Error) {
            called |= 1 << 3
            return (nil, nil)
        },
        verify_peer_certificate: function(raw_certs: [[byte]], verified_chains: [[&x509::Certificate]]) -> Error {
            called |= 1 << 4
            return nil
        },
        verify_connection: function(_: ConnectionState) -> Error {
            called |= 1 << 5
            return nil
        },
        unwrap_session: function(identity: [byte], cs: ConnectionState) -> (&SessionState, Error) {
            called |= 1 << 6
            return (nil, nil)
        },
        wrap_session: function(cs: ConnectionState, ss: &SessionState) -> ([byte], Error) {
            called |= 1 << 7
            return (nil, nil)
        },
        encrypted_client_hello_rejection_verify: function(_: ConnectionState) -> Error {
            called |= 1 << 8
            return nil
        },
        get_encrypted_client_hello_keys: function(_: &ClientHelloInfo) -> ([EncryptedClientHelloKey], Error) {
            called |= 1 << 9
            return (nil, nil)
        },
    }
    let c2 = c1.clone()
    c2.time()
    c2.get_certificate(nil)
    c2.get_client_certificate(nil)
    c2.get_config_for_client(nil)
    c2.verify_peer_certificate(nil, nil)
    c2.verify_connection(ConnectionState {})
    c2.unwrap_session(nil, ConnectionState {})
    c2.wrap_session(ConnectionState {}, nil)
    c2.encrypted_client_hello_rejection_verify(ConnectionState {})
    c2.get_encrypted_client_hello_keys(nil)
    if called != (1 << EXPECTED_COUNT) - 1 {
        t.common.fatalf("expected %d calls but saw calls %b", EXPECTED_COUNT, called)
    }
}

export function test_clone_non_func_fields(mutable t: &testing::T) {
    let mutable c1 = Config {}
    let v = reflect::value_of(&c1).elem()
    let typ = v.type()
    {
        let mutable i = 0
        while i < typ.num_field() {
            let f = v.field(i)
            {
                let fn = typ.field(i).name
                when fn is {
                    "Rand" => {
                        f.set(reflect::value_of(os::stdin as io::Reader))
                    }
                    "Time" | "GetCertificate" | "GetConfigForClient" | "VerifyPeerCertificate" | "VerifyConnection" | "GetClientCertificate" | "WrapSession" | "UnwrapSession" | "EncryptedClientHelloRejectionVerify" | "GetEncryptedClientHelloKeys" => {
                    }
                    "Certificates" => {
                        f.set(reflect::value_of([Certificate { certificate: [['b']] }]))
                    }
                    "NameToCertificate" => {
                        f.set(reflect::value_of({ "a": nil }))
                    }
                    "RootCAs" | "ClientCAs" => {
                        f.set(reflect::value_of(x509::new_cert_pool()))
                    }
                    "ClientSessionCache" => {
                        f.set(reflect::value_of(new_lru_client_session_cache(10)))
                    }
                    "KeyLogWriter" => {
                        f.set(reflect::value_of(os::stdout as io::Writer))
                    }
                    "NextProtos" => {
                        f.set(reflect::value_of(["a", "b"]))
                    }
                    "ServerName" => {
                        f.set(reflect::value_of("b"))
                    }
                    "ClientAuth" => {
                        f.set(reflect::value_of(VERIFY_CLIENT_CERT_IF_GIVEN))
                    }
                    "InsecureSkipVerify" | "SessionTicketsDisabled" | "DynamicRecordSizingDisabled" | "PreferServerCipherSuites" => {
                        f.set(reflect::value_of(true))
                    }
                    "MinVersion" | "MaxVersion" => {
                        f.set(reflect::value_of(VERSION_TLS12 as uint16))
                    }
                    "SessionTicketKey" => {
                        f.set(reflect::value_of(([byte; 32])::zero()))
                    }
                    "CipherSuites" => {
                        f.set(reflect::value_of([1, 2]))
                    }
                    "CurvePreferences" => {
                        f.set(reflect::value_of([CURVE_P256]))
                    }
                    "Renegotiation" => {
                        f.set(reflect::value_of(RENEGOTIATE_ONCE_AS_CLIENT))
                    }
                    "EncryptedClientHelloConfigList" => {
                        f.set(reflect::value_of(['x']))
                    }
                    "EncryptedClientHelloKeys" => {
                        f.set(reflect::value_of([EncryptedClientHelloKey { config: [1], private_key: [1] }]))
                    }
                    "mutex" | "autoSessionTicketKeys" | "sessionTicketKeys" => {
                        i += 1
                        continue
                    }
                    _ => {
                        t.common.errorf("all fields must be accounted for, but saw unknown field %q", fn)
                    }
                }
            }
            i += 1
        }
    }
    c1.auto_session_ticket_keys = [c1.ticket_key_from_bytes(c1.session_ticket_key)]
    c1.session_ticket_keys = [c1.ticket_key_from_bytes(c1.session_ticket_key)]
    let c2 = c1.clone()
    if not reflect::deep_equal(&c1, c2) {
        t.common.errorf("clone failed to copy a field")
    }
}

export function test_clone_nil_config(mutable t: &testing::T) {
    let mutable config: &Config = nil
    {
        let cc = config.clone()
        if cc != nil {
            t.common.fatalf("Clone with nil should return nil, got: %+v", cc)
        }
    }
}

// ChangeImplConn is a net.Conn which can change its Write and Close
// methods.
struct ChangeImplConn {
    export conn: net::Conn,
    write_func: ([byte]) -> (integer, Error),
    close_func: () -> Error,
}

export function (self_recv: ChangeImplConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: ChangeImplConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: ChangeImplConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: ChangeImplConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: ChangeImplConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: ChangeImplConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (w: &ChangeImplConn).write(p: [byte]) -> (integer, Error) {
    if w.write_func != nil {
        return w.write_func(p)
    }
    return w.conn.write(p)
}

export function (w: &ChangeImplConn).close() -> Error {
    if w.close_func != nil {
        return w.close_func()
    }
    return w.conn.close()
}

function throughput(mutable b: &testing::B, version: uint16, total_bytes: int64, dynamic_record_sizing_disabled: boolean) {
    let ln = new_local_listener(b)
    defer ln.close()
    let n = b.n
    // Less than 64KB because Windows appears to use a TCP rwin < 64KB.
    // See Issue #15899.
    const BUFSIZE = 32 << 10
    concurrently { function() {
        let buf = ([byte])::with_length(BUFSIZE)
        {
            let mutable i = 0
            while i < n {
                let (sconn, err) = ln.accept()
                if err != nil {
                    panic(fmt::errorf("accept: %v", err))
                }
                let mutable server_config = test_config_server.clone()
                server_config.cipher_suites = nil
                server_config.dynamic_record_sizing_disabled = dynamic_record_sizing_disabled
                let mutable srv = server(sconn, server_config)
                {
                    let err = srv.handshake()
                    if err != nil {
                        panic(fmt::errorf("handshake: %v", err))
                    }
                }
                {
                    let (_, err) = io::copy_buffer(srv, srv, buf)
                    if err != nil {
                        panic(fmt::errorf("copy buffer: %v", err))
                    }
                }
                i += 1
            }
        }
    }() }
    b.set_bytes(total_bytes)
    let mutable client_config = test_config_client.clone()
    client_config.cipher_suites = nil
    client_config.dynamic_record_sizing_disabled = dynamic_record_sizing_disabled
    client_config.max_version = version
    let buf = ([byte])::with_length(BUFSIZE)
    let chunks = math::ceil((total_bytes as float) / (buf.length() as float)) as integer
    {
        let mutable i = 0
        while i < n {
            let (mutable conn, err) = dial("tcp", ln.addr().string(), client_config)
            if err != nil {
                b.common.fatal(err)
            }
            {
                let mutable j = 0
                while j < chunks {
                    let (_, mutable err) = conn.write(buf)
                    if err != nil {
                        b.common.fatal(err)
                    }
                    (_, err) = io::read_full(conn, buf)
                    if err != nil {
                        b.common.fatal(err)
                    }
                    j += 1
                }
            }
            conn.close()
            i += 1
        }
    }
}

export function benchmark_throughput(mutable b: &testing::B) {
    for mode in ["Max", "Dynamic"] {
        {
            let mutable size = 1
            while size <= 64 {
                let name = fmt::sprintf("%sPacket/%dMB", mode, size)
                b.run(name, function(mutable b: &testing::B) {
                    b.run("TLSv12", function(b: &testing::B) {
                        throughput(b, VERSION_TLS12, (size << 20) as int64, mode == "Max")
                    })
                    b.run("TLSv13", function(b: &testing::B) {
                        throughput(b, VERSION_TLS13, (size << 20) as int64, mode == "Max")
                    })
                })
                size <<= 1
            }
        }
    }
}

struct SlowConn {
    export conn: net::Conn,
    bps: integer,
}

export function (self_recv: SlowConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: SlowConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: SlowConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: SlowConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: SlowConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: SlowConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: SlowConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (c: &SlowConn).write(p: [byte]) -> (integer, Error) {
    if c.bps == 0 {
        panic("too slow")
    }
    let t0 = time::now()
    let mutable wrote = 0
    while wrote < p.length() {
        time::sleep(100 * time::MICROSECOND)
        let mutable allowed = ((time::since(t0).seconds() * (c.bps as float)) as integer) / 8
        if allowed > p.length() {
            allowed = p.length()
        }
        if wrote < allowed {
            let (n, err) = c.conn.write(p[wrote..<allowed])
            wrote += n
            if err != nil {
                return (wrote, err)
            }
        }
    }
    return (p.length(), nil)
}

function latency(mutable b: &testing::B, version: uint16, bps: integer, dynamic_record_sizing_disabled: boolean) {
    let ln = new_local_listener(b)
    defer ln.close()
    let n = b.n
    concurrently { function() {
        {
            let mutable i = 0
            while i < n {
                let (sconn, err) = ln.accept()
                if err != nil {
                    panic(fmt::errorf("accept: %v", err))
                }
                let mutable server_config = test_config_server.clone()
                server_config.dynamic_record_sizing_disabled = dynamic_record_sizing_disabled
                let mutable srv = server(&SlowConn { conn: sconn, bps: bps }, server_config)
                {
                    let err = srv.handshake()
                    if err != nil {
                        panic(fmt::errorf("handshake: %v", err))
                    }
                }
                io::copy(srv, srv)
                i += 1
            }
        }
    }() }
    let mutable client_config = test_config_client.clone()
    client_config.dynamic_record_sizing_disabled = dynamic_record_sizing_disabled
    client_config.max_version = version
    let buf = ([byte])::with_length(16384)
    let peek = ([byte])::with_length(1)
    {
        let mutable i = 0
        while i < n {
            let (mutable conn, mutable err) = dial("tcp", ln.addr().string(), client_config)
            if err != nil {
                b.common.fatal(err)
            }
            {
                let (_, err) = conn.write(buf[..<1])
                if err != nil {
                    b.common.fatal(err)
                }
            }
            {
                let (_, err) = io::read_full(conn, peek)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            {
                let (_, err) = conn.write(buf)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            {
                (_, err) = io::read_full(conn, peek)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            conn.close()
            i += 1
        }
    }
}

export function benchmark_latency(mutable b: &testing::B) {
    for mode in ["Max", "Dynamic"] {
        for kbps in [200, 500, 1000, 2000, 5000] {
            let name = fmt::sprintf("%sPacket/%dkbps", mode, kbps)
            b.run(name, function(mutable b: &testing::B) {
                b.run("TLSv12", function(b: &testing::B) {
                    latency(b, VERSION_TLS12, kbps * 1000, mode == "Max")
                })
                b.run("TLSv13", function(b: &testing::B) {
                    latency(b, VERSION_TLS13, kbps * 1000, mode == "Max")
                })
            })
        }
    }
}

export function test_connection_state_marshal(mutable t: &testing::T) {
    let cs = &ConnectionState {}
    let (_, err) = json::marshal(cs)
    if err != nil {
        t.common.errorf("json.Marshal failed on ConnectionState: %v", err)
    }
}

export function test_connection_state(mutable t: &testing::T) {
    const ALPN_PROTOCOL = "golang"
    const SERVER_NAME = "test.golang.example"
    let scts: [[byte]] = ["dummy sct 1" as [byte], "dummy sct 2" as [byte]]
    let ocsp = "dummy ocsp" as [byte]
    let check_connection_state = function(mutable t: &testing::T, cs: ConnectionState, version: uint16, is_client: boolean) {
        let mutable peer_leaf = test_rsa2048_cert.certificate[0]
        let mutable peer_root = test_root_cert.certificate[0]
        if not is_client {
            (peer_leaf, peer_root) = (test_client_rsa2048_cert.certificate[0], test_client_root_cert.certificate[0])
        }
        if cs.version != version {
            t.common.errorf("got Version %x, expected %x", cs.version, version)
        }
        if not cs.handshake_complete {
            t.common.errorf("got HandshakeComplete %v, expected true", cs.handshake_complete)
        }
        if cs.did_resume {
            t.common.errorf("got DidResume %v, expected false", cs.did_resume)
        }
        if cs.cipher_suite == 0 {
            t.common.errorf("got zero CipherSuite")
        }
        if cs.curve_id == 0 {
            t.common.errorf("got zero CurveID")
        }
        if cs.negotiated_protocol != ALPN_PROTOCOL {
            t.common.errorf("got ALPN protocol %q, expected %q", cs.negotiated_protocol, ALPN_PROTOCOL)
        }
        if not cs.negotiated_protocol_is_mutual {
            t.common.errorf("got NegotiatedProtocolIsMutual %v, expected true", cs.negotiated_protocol_is_mutual)
        }
        if cs.server_name != SERVER_NAME {
            t.common.errorf("got ServerName %q, expected %q", cs.server_name, SERVER_NAME)
        }
        if cs.peer_certificates.length() != 1 {
            t.common.errorf("got %d PeerCertificates, expected %d", cs.peer_certificates.length(), 1)
        } else if not bytes::equal(cs.peer_certificates[0].raw, peer_leaf) {
            t.common.errorf("got PeerCertificates %x, expected %x", cs.peer_certificates[0].raw, peer_leaf)
        }
        if cs.verified_chains.length() != 1 {
            t.common.errorf("got %d long verified chain, expected %d", cs.verified_chains.length(), 1)
        } else if cs.verified_chains[0].length() != 2 {
            t.common.errorf("got %d verified chain, expected %d", cs.verified_chains[0].length(), 2)
        } else if not bytes::equal(cs.verified_chains[0][0].raw, peer_leaf) {
            t.common.errorf("got verified chain[0][0] %x, expected %x", cs.verified_chains[0][0].raw, peer_leaf)
        } else if not bytes::equal(cs.verified_chains[0][1].raw, peer_root) {
            t.common.errorf("got verified chain[0][1] %x, expected %x", cs.verified_chains[0][1].raw, peer_root)
        }
        if is_client or version == VERSION_TLS13 {
            if cs.signed_certificate_timestamps.length() != 2 {
                t.common.errorf("got %d SCTs, expected %d", cs.signed_certificate_timestamps.length(), 2)
            } else if not bytes::equal(cs.signed_certificate_timestamps[0], scts[0]) {
                t.common.errorf("got SCTs %x, expected %x", cs.signed_certificate_timestamps[0], scts[0])
            } else if not bytes::equal(cs.signed_certificate_timestamps[1], scts[1]) {
                t.common.errorf("got SCTs %x, expected %x", cs.signed_certificate_timestamps[1], scts[1])
            }
            if not bytes::equal(cs.ocsp_response, ocsp) {
                t.common.errorf("got OCSP %x, expected %x", cs.ocsp_response, ocsp)
            }
        } else {
            if cs.signed_certificate_timestamps != nil {
                t.common.errorf("got %d SCTs, expected nil", cs.signed_certificate_timestamps.length())
            }
            if cs.ocsp_response != nil {
                t.common.errorf("got OCSP %x, expected nil", cs.ocsp_response)
            }
        }
        if version == VERSION_TLS13 {
            if cs.tls_unique != nil {
                t.common.errorf("got TLSUnique %x, expected nil", cs.tls_unique)
            }
        } else {
            if cs.tls_unique == nil {
                t.common.errorf("got nil TLSUnique")
            }
        }
    }
    let compare_connection_states = function(mutable t: &testing::T, cs1: ConnectionState, cs2: ConnectionState) {
        if cs1.version != cs2.version {
            t.common.errorf("Version mismatch: %x != %x", cs1.version, cs2.version)
        }
        if cs1.handshake_complete != cs2.handshake_complete {
            t.common.errorf("HandshakeComplete mismatch: %v != %v", cs1.handshake_complete, cs2.handshake_complete)
        }
        if cs1.cipher_suite != cs2.cipher_suite {
            t.common.errorf("CipherSuite mismatch: %x != %x", cs1.cipher_suite, cs2.cipher_suite)
        }
        if cs1.curve_id != cs2.curve_id {
            t.common.errorf("CurveID mismatch: %s != %s", cs1.curve_id, cs2.curve_id)
        }
        if cs1.negotiated_protocol != cs2.negotiated_protocol {
            t.common.errorf("NegotiatedProtocol mismatch: %q != %q", cs1.negotiated_protocol, cs2.negotiated_protocol)
        }
        if cs1.negotiated_protocol_is_mutual != cs2.negotiated_protocol_is_mutual {
            t.common.errorf("NegotiatedProtocolIsMutual mismatch: %v != %v", cs1.negotiated_protocol_is_mutual, cs2.negotiated_protocol_is_mutual)
        }
        if cs1.server_name != cs2.server_name {
            t.common.errorf("ServerName mismatch: %q != %q", cs1.server_name, cs2.server_name)
        }
        if not reflect::deep_equal(cs1.peer_certificates, cs2.peer_certificates) {
            t.common.errorf("PeerCertificates mismatch")
        }
        if not reflect::deep_equal(cs1.verified_chains, cs2.verified_chains) {
            t.common.errorf("VerifiedChains mismatch")
        }
        if not reflect::deep_equal(cs1.signed_certificate_timestamps, cs2.signed_certificate_timestamps) {
            t.common.errorf("SignedCertificateTimestamps mismatch: %x != %x", cs1.signed_certificate_timestamps, cs2.signed_certificate_timestamps)
        }
        if not bytes::equal(cs1.ocsp_response, cs2.ocsp_response) {
            t.common.errorf("OCSPResponse mismatch: %x != %x", cs1.ocsp_response, cs2.ocsp_response)
        }
    }
    for v in [VERSION_TLS10, VERSION_TLS12, VERSION_TLS13] {
        if not is_fips_version(v) and fips140tls::required() {
            t.common.skipf("skipping test in FIPS 140-3 mode for non-FIPS version %x", v)
        }
        let mutable name: string = ""
        when v is {
            VERSION_TLS10 => {
                name = "TLSv10"
            }
            VERSION_TLS12 => {
                name = "TLSv12"
            }
            VERSION_TLS13 => {
                name = "TLSv13"
            }
        }
        t.run(name, function(mutable t: &testing::T) {
            let mutable server_cert = test_rsa2048_cert
            server_cert.signed_certificate_timestamps = scts
            server_cert.ocsp_staple = ocsp
            let mutable client_cert = test_client_rsa2048_cert
            client_cert.signed_certificate_timestamps = scts
            client_cert.ocsp_staple = ocsp
            let server_config = &Config {
                time: test_time,
                certificates: [server_cert],
                min_version: v,
                max_version: v,
                client_c_as: test_client_root_cert_pool,
                client_auth: REQUIRE_AND_VERIFY_CLIENT_CERT,
                next_protos: [ALPN_PROTOCOL],
            }
            let client_config = &Config {
                time: test_time,
                certificates: [client_cert],
                min_version: v,
                max_version: v,
                root_c_as: test_root_cert_pool,
                next_protos: [ALPN_PROTOCOL],
                server_name: SERVER_NAME,
                client_session_cache: new_lru_client_session_cache(1),
            }
            let (ss, cs, err) = test_handshake(t, client_config, server_config)
            if err != nil {
                t.common.fatalf("handshake failed: %v", err)
            }
            t.run("Client", function(t: &testing::T) {
                check_connection_state(t, cs, v, true)
            })
            t.run("Server", function(t: &testing::T) {
                check_connection_state(t, ss, v, false)
            })
            t.run("Resume", function(mutable t: &testing::T) {
                let (ss1, cs1, err) = test_handshake(t, client_config, server_config)
                if err != nil {
                    t.common.fatalf("handshake failed: %v", err)
                }
                if not cs1.did_resume or not ss1.did_resume {
                    t.common.errorf("DidResume is false")
                }
                t.run("Client", function(t: &testing::T) {
                    compare_connection_states(t, cs, cs1)
                })
                t.run("Server", function(t: &testing::T) {
                    compare_connection_states(t, ss, ss1)
                })
            })
        })
    }
}

// Issue 28744: Ensure that we don't modify memory
// that Config doesn't own such as Certificates.
export function test_build_name_to_certificate_doesnt_modify_certificates(mutable t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.certificates = [test_rsa2048_cert, test_sni_cert]
    config.build_name_to_certificate()
    let got = config.certificates
    let want: [Certificate] = [test_rsa2048_cert, test_sni_cert]
    if not reflect::deep_equal(got, want) {
        t.common.fatalf("Certificates were mutated by BuildNameToCertificate\nGot: %#v\nWant: %#v\n", got, want)
    }
}

function testing_key(s: string) -> string {
    return strings::replace_all(s, "TESTING KEY", "PRIVATE KEY")
}

export function test_client_hello_info_supports_certificate(mutable t: &testing::T) {
    skip_fips(t)
    let mutable pkcs1_cert = test_rsa2048_cert
    pkcs1_cert.supported_signature_algorithms = [PKCS1_WITH_SHA1, PKCS1_WITH_SHA256]
    let tests: [struct { c: Certificate, chi: &ClientHelloInfo, want_err: string }] = [struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_rsa2048_cert, chi: &ClientHelloInfo { server_name: "test.golang.example", signature_schemes: [PSS_WITH_SHA256], supported_versions: [VERSION_TLS13] }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo { signature_schemes: [PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256], supported_versions: [VERSION_TLS13, VERSION_TLS12] }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_rsa2048_cert, chi: &ClientHelloInfo { server_name: "example.com", signature_schemes: [PSS_WITH_SHA256], supported_versions: [VERSION_TLS13] }, want_err: "not valid for requested server name" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo { signature_schemes: [ECDSA_WITH_P384_AND_SHA384], supported_versions: [VERSION_TLS13] }, want_err: "signature algorithms" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: pkcs1_cert, chi: &ClientHelloInfo { signature_schemes: [PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256], supported_versions: [VERSION_TLS13] }, want_err: "signature algorithms" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_rsa2048_cert, chi: &ClientHelloInfo { cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256], signature_schemes: [PKCS1_WITH_SHA1], supported_versions: [VERSION_TLS13, VERSION_TLS12] }, want_err: "signature algorithms" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_rsa2048_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256],
        signature_schemes: [PKCS1_WITH_SHA1],
        supported_versions: [VERSION_TLS13, VERSION_TLS12],
        config: &Config { cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256], max_version: VERSION_TLS12 },
    }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ECDSA_WITH_P256_AND_SHA256],
        supported_versions: [VERSION_TLS12],
    }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ECDSA_WITH_P384_AND_SHA384],
        supported_versions: [VERSION_TLS12],
    }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: nil,
        supported_versions: [VERSION_TLS12],
    }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ECDSA_WITH_P256_AND_SHA256],
        supported_versions: [VERSION_TLS12],
    }, want_err: "cipher suite" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ECDSA_WITH_P256_AND_SHA256],
        supported_versions: [VERSION_TLS12],
        config: &Config { cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256] },
    }, want_err: "cipher suite" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ECDSA_WITH_P256_AND_SHA256],
        supported_versions: [VERSION_TLS12],
    }, want_err: "certificate curve" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [1],
        signature_schemes: [ECDSA_WITH_P256_AND_SHA256],
        supported_versions: [VERSION_TLS12],
    }, want_err: "only incompatible point formats" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ecdsap256_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [PSS_WITH_SHA256],
        supported_versions: [VERSION_TLS12],
    }, want_err: "signature algorithms" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ed25519_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ED25519],
        supported_versions: [VERSION_TLS12],
    }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ed25519_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ED25519],
        supported_versions: [VERSION_TLS10],
        config: &Config { min_version: VERSION_TLS10 },
    }, want_err: "doesn't support Ed25519" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_ed25519_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        signature_schemes: [ED25519],
        supported_versions: [VERSION_TLS12],
    }, want_err: "doesn't support ECDHE" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_rsa2048_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        supported_versions: [VERSION_TLS10],
        config: &Config { min_version: VERSION_TLS10 },
    }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_rsa2048_cert, chi: &ClientHelloInfo { cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256], supported_versions: [VERSION_TLS12], config: &Config { cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256] } }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_mldsa44_cert, chi: &ClientHelloInfo { signature_schemes: [MLDSA44], supported_versions: [VERSION_TLS13] }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_mldsa65_cert, chi: &ClientHelloInfo { signature_schemes: [MLDSA65], supported_versions: [VERSION_TLS13] }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_mldsa87_cert, chi: &ClientHelloInfo { signature_schemes: [MLDSA87], supported_versions: [VERSION_TLS13] }, want_err: "" }, struct { c: Certificate, chi: &ClientHelloInfo, want_err: string } { c: test_mldsa44_cert, chi: &ClientHelloInfo {
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        supported_versions: [VERSION_TLS12],
    }, want_err: "doesn't support ML-DSA" }]
    for (i, tt) in tests {
        let err = tt.chi.supports_certificate(&tt.c)
        when {
            tt.want_err == "" and err != nil => {
                t.common.errorf("%d: unexpected error: %v", i, err)
            }
            tt.want_err != "" and err == nil => {
                t.common.errorf("%d: unexpected success", i)
            }
            tt.want_err != "" and not strings::contains(err.error(), tt.want_err) => {
                t.common.errorf("%d: got error %q, expected %q", i, err, tt.want_err)
            }
        }
    }
}

export function test_cipher_suites(mutable t: &testing::T) {
    let mutable last_id: uint16 = 0
    for c in cipher_suites() {
        if last_id > c.id {
            t.common.errorf("CipherSuites are not ordered by ID: got %#04x after %#04x", c.id, last_id)
        } else {
            last_id = c.id
        }
        if c.insecure {
            t.common.errorf("%#04x: Insecure CipherSuite returned by CipherSuites()", c.id)
        }
    }
    last_id = 0
    for c in insecure_cipher_suites() {
        if last_id > c.id {
            t.common.errorf("InsecureCipherSuites are not ordered by ID: got %#04x after %#04x", c.id, last_id)
        } else {
            last_id = c.id
        }
        if not c.insecure {
            t.common.errorf("%#04x: not Insecure CipherSuite returned by InsecureCipherSuites()", c.id)
        }
    }
    let cipher_suite_by_id = function(id: uint16) -> &CipherSuite {
        for c in cipher_suites() {
            if c.id == id {
                return c
            }
        }
        for c in insecure_cipher_suites() {
            if c.id == id {
                return c
            }
        }
        return nil
    }
    for c in cipher_suites_inner {
        let cc = cipher_suite_by_id(c.id)
        if cc == nil {
            t.common.errorf("%#04x: no CipherSuite entry", c.id)
            continue
        }
        {
            let tls12_only = c.flags & SUITE_TLS12 != 0
            if tls12_only and cc.supported_versions.length() != 1 {
                t.common.errorf("%#04x: suite is TLS 1.2 only, but SupportedVersions is %v", c.id, cc.supported_versions)
            } else if not tls12_only and cc.supported_versions.length() != 3 {
                t.common.errorf("%#04x: suite TLS 1.0-1.2, but SupportedVersions is %v", c.id, cc.supported_versions)
            }
        }
        if cc.insecure {
            if slices::contains(default_cipher_suites(false), c.id) {
                t.common.errorf("%#04x: insecure suite in default list", c.id)
            }
        } else {
            if not slices::contains(default_cipher_suites(false), c.id) {
                t.common.errorf("%#04x: secure suite not in default list", c.id)
            }
        }
        {
            let got = cipher_suite_name(c.id)
            if got != cc.name {
                t.common.errorf("%#04x: unexpected CipherSuiteName: got %q, expected %q", c.id, got, cc.name)
            }
        }
    }
    for c in cipher_suites_tls13 {
        let cc = cipher_suite_by_id(c.id)
        if cc == nil {
            t.common.errorf("%#04x: no CipherSuite entry", c.id)
            continue
        }
        if cc.insecure {
            t.common.errorf("%#04x: Insecure %v, expected false", c.id, cc.insecure)
        }
        if cc.supported_versions.length() != 1 or cc.supported_versions[0] != VERSION_TLS13 {
            t.common.errorf("%#04x: suite is TLS 1.3 only, but SupportedVersions is %v", c.id, cc.supported_versions)
        }
        {
            let got = cipher_suite_name(c.id)
            if got != cc.name {
                t.common.errorf("%#04x: unexpected CipherSuiteName: got %q, expected %q", c.id, got, cc.name)
            }
        }
    }
    {
        let got = cipher_suite_name(0xabc)
        if got != "0x0ABC" {
            t.common.errorf("unexpected fallback CipherSuiteName: got %q, expected 0x0ABC", got)
        }
    }
    if cipher_suites_preference_order.length() != cipher_suites_inner.length() {
        t.common.errorf("cipherSuitesPreferenceOrder is not the same size as cipherSuites")
    }
    if cipher_suites_preference_order_no_aes.length() != cipher_suites_preference_order.length() {
        t.common.errorf("cipherSuitesPreferenceOrderNoAES is not the same size as cipherSuitesPreferenceOrder")
    }
    for id in disabled_cipher_suites.keys() {
        let c = cipher_suite_by_id(id)
        if c == nil {
            t.common.errorf("%#04x: no CipherSuite entry", id)
            continue
        }
        if not c.insecure {
            t.common.errorf("%#04x: disabled by default but not marked insecure", id)
        }
    }
    for (i, pref_order) in [cipher_suites_preference_order, cipher_suites_preference_order_no_aes] {
        let mutable saw_insecure: boolean = false
        let mutable saw_bad: boolean = false
        for id in pref_order {
            let c = cipher_suite_by_id(id)
            if c == nil {
                t.common.errorf("%#04x: no CipherSuite entry", id)
                continue
            }
            if c.insecure {
                saw_insecure = true
            } else if saw_insecure {
                t.common.errorf("%#04x: secure suite after insecure one(s)", id)
            }
            if http2is_bad_cipher(id) {
                saw_bad = true
            } else if saw_bad {
                t.common.errorf("%#04x: non-bad suite after bad HTTP/2 one(s)", id)
            }
        }
        let is_better = function(a: uint16, b: uint16) -> integer {
            let a_suite = cipher_suite_by_id(a)
            let b_suite = cipher_suite_by_id(b)
            let a_name = cipher_suite_name(a)
            let b_name = cipher_suite_name(b)
            if not strings::contains(a_name, "RC4") and strings::contains(b_name, "RC4") {
                return -1
            } else if strings::contains(a_name, "RC4") and not strings::contains(b_name, "RC4") {
                return +1
            }
            if not strings::contains(a_name, "CBC_SHA256") and strings::contains(b_name, "CBC_SHA256") {
                return -1
            } else if strings::contains(a_name, "CBC_SHA256") and not strings::contains(b_name, "CBC_SHA256") {
                return +1
            }
            if not strings::contains(a_name, "3DES") and strings::contains(b_name, "3DES") {
                return -1
            } else if strings::contains(a_name, "3DES") and not strings::contains(b_name, "3DES") {
                return +1
            }
            if a_suite.flags & SUITE_ECDHE != 0 and b_suite.flags & SUITE_ECDHE == 0 {
                return -1
            } else if a_suite.flags & SUITE_ECDHE == 0 and b_suite.flags & SUITE_ECDHE != 0 {
                return +1
            }
            if a_suite.aead != nil and b_suite.aead == nil {
                return -1
            } else if a_suite.aead == nil and b_suite.aead != nil {
                return +1
            }
            if strings::contains(a_name, "AES") and strings::contains(b_name, "CHACHA20") {
                if i == 0 {
                    return -1
                } else {
                    return +1
                }
            } else if strings::contains(a_name, "CHACHA20") and strings::contains(b_name, "AES") {
                if i != 0 {
                    return -1
                } else {
                    return +1
                }
            }
            if strings::contains(a_name, "AES_128") and strings::contains(b_name, "AES_256") {
                return -1
            } else if strings::contains(a_name, "AES_256") and strings::contains(b_name, "AES_128") {
                return +1
            }
            if a_suite.flags & SUITE_EC_SIGN != 0 and b_suite.flags & SUITE_EC_SIGN == 0 {
                return -1
            } else if a_suite.flags & SUITE_EC_SIGN == 0 and b_suite.flags & SUITE_EC_SIGN != 0 {
                return +1
            }
            t.common.fatalf("two ciphersuites are equal by all criteria: %v and %v", a_name, b_name)
            panic("unreachable")
        }
        if not slices::is_sorted_func(pref_order, is_better) {
            t.common.error("preference order is not sorted according to the rules")
        }
    }
}

export function test_version_name(mutable t: &testing::T) {
    {
        let got = version_name(VERSION_TLS13)
        let exp = "TLS 1.3"
        if got != exp {
            t.common.errorf("unexpected VersionName: got %q, expected %q", got, exp)
        }
    }
    {
        let got = version_name(0x12a)
        let exp = "0x012A"
        if got != exp {
            t.common.errorf("unexpected fallback VersionName: got %q, expected %q", got, exp)
        }
    }
}

// http2is_bad_cipher is copied from net/http.
// TODO: if it ends up exposed somewhere, use that instead.
function http2is_bad_cipher(cipher: uint16) -> boolean {
    when cipher is {
        TLS_RSA_WITH_RC4_128_SHA | TLS_RSA_WITH_3_DES_EDE_CBC_SHA | TLS_RSA_WITH_AES_128_CBC_SHA | TLS_RSA_WITH_AES_256_CBC_SHA | TLS_RSA_WITH_AES_128_CBC_SHA256 | TLS_RSA_WITH_AES_128_GCM_SHA256 | TLS_RSA_WITH_AES_256_GCM_SHA384 | TLS_ECDHE_ECDSA_WITH_RC4_128_SHA | TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA | TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA | TLS_ECDHE_RSA_WITH_RC4_128_SHA | TLS_ECDHE_RSA_WITH_3_DES_EDE_CBC_SHA | TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA | TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA | TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256 | TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256 => {
            return true
        }
        _ => {
            return false
        }
    }
}

struct BrokenSigner {
    export signer: crypto::Signer,
}

export function (self_recv: BrokenSigner).public() -> crypto::PublicKey {
    return self_recv.signer.public()
}

export function (s: BrokenSigner).sign(rand: io::Reader, digest: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    return s.signer.sign(rand, digest, opts.hash_func())
}

// test_pkcs1_only_cert uses a client certificate with a broken crypto.Signer that
// always makes PKCS #1 v1.5 signatures, so can't be used with RSA-PSS.
export function test_pkcs1_only_cert(mutable t: &testing::T) {
    let mutable client_config = test_config_client.clone()
    client_config.certificates = [Certificate { certificate: test_client_rsa2048_cert.certificate, private_key: BrokenSigner { signer: test_client_rsa2048_key } }]
    let mutable server_config = test_config_server.clone()
    server_config.max_version = VERSION_TLS12
    server_config.client_auth = REQUIRE_ANY_CLIENT_CERT
    {
        let (_, _, err) = test_handshake(t, client_config, server_config)
        if err == nil {
            t.common.fatal("expected broken certificate to cause connection to fail")
        }
    }
    client_config.certificates[0].supported_signature_algorithms = [PKCS1_WITH_SHA1, PKCS1_WITH_SHA256]
    {
        let (_, _, err) = test_handshake(t, client_config, server_config)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_verify_certificates(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_verify_certificates_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_verify_certificates_inner(t, VERSION_TLS13)
    })
}

function test_verify_certificates_inner(mutable t: &testing::T, version: uint16) {
    let tests: [struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean }] = [
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "defaults" },
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "InsecureSkipVerify", insecure_skip_verify: true },
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "RequestClientCert with no certs", client_auth: REQUEST_CLIENT_CERT },
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "RequestClientCert with certs", client_auth: REQUEST_CLIENT_CERT, client_certificates: true },
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "RequireAnyClientCert", client_auth: REQUIRE_ANY_CLIENT_CERT, client_certificates: true },
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "VerifyClientCertIfGiven with no certs", client_auth: VERIFY_CLIENT_CERT_IF_GIVEN },
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "VerifyClientCertIfGiven with certs", client_auth: VERIFY_CLIENT_CERT_IF_GIVEN, client_certificates: true },
        struct { name: string, export insecure_skip_verify: boolean, export client_auth: ClientAuthType, export client_certificates: boolean } { name: "RequireAndVerifyClientCert", client_auth: REQUIRE_AND_VERIFY_CLIENT_CERT, client_certificates: true }
    ]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable server_verify_connection: boolean = false
            let mutable client_verify_connection: boolean = false
            let mutable server_verify_peer_certificates: boolean = false
            let mutable client_verify_peer_certificates: boolean = false
            let mutable client_config = test_config_client.clone()
            client_config.max_version = version
            client_config.min_version = version
            client_config.client_session_cache = new_lru_client_session_cache(1)
            let mutable server_config = test_config_server.clone()
            server_config.max_version = version
            server_config.min_version = version
            client_config.verify_connection = function(cs: ConnectionState) -> Error {
                client_verify_connection = true
                return nil
            }
            client_config.verify_peer_certificate = function(raw_certs: [[byte]], verified_chains: [[&x509::Certificate]]) -> Error {
                client_verify_peer_certificates = true
                return nil
            }
            server_config.verify_connection = function(cs: ConnectionState) -> Error {
                server_verify_connection = true
                return nil
            }
            server_config.verify_peer_certificate = function(raw_certs: [[byte]], verified_chains: [[&x509::Certificate]]) -> Error {
                server_verify_peer_certificates = true
                return nil
            }
            client_config.insecure_skip_verify = test.insecure_skip_verify
            server_config.client_auth = test.client_auth
            if not test.client_certificates {
                client_config.certificates = nil
            }
            {
                let (_, _, err) = test_handshake(t, client_config, server_config)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let want = server_config.client_auth != NO_CLIENT_CERT
            if server_verify_peer_certificates != want {
                t.common.errorf("VerifyPeerCertificates on the server: got %v, want %v", server_verify_peer_certificates, want)
            }
            if not client_verify_peer_certificates {
                t.common.errorf("VerifyPeerCertificates not called on the client")
            }
            if not server_verify_connection {
                t.common.error("VerifyConnection did not get called on the server")
            }
            if not client_verify_connection {
                t.common.error("VerifyConnection did not get called on the client")
            }
            (server_verify_peer_certificates, client_verify_peer_certificates) = (false, false)
            (server_verify_connection, client_verify_connection) = (false, false)
            let (cs, _, err) = test_handshake(t, client_config, server_config)
            if err != nil {
                t.common.fatal(err)
            }
            if not cs.did_resume {
                t.common.error("expected resumption")
            }
            if server_verify_peer_certificates {
                t.common.error("VerifyPeerCertificates got called on the server on resumption")
            }
            if client_verify_peer_certificates {
                t.common.error("VerifyPeerCertificates got called on the client on resumption")
            }
            if not server_verify_connection {
                t.common.error("VerifyConnection did not get called on the server on resumption")
            }
            if not client_verify_connection {
                t.common.error("VerifyConnection did not get called on the client on resumption")
            }
        })
    }
}

export function test_handshake_mlkem(mutable t: &testing::T) {
    set_policy(t, "all", "all")
    if boring::ENABLED and fips140tls::required() {
        t.common.skip("ML-KEM not supported in BoringCrypto FIPS mode")
    }
    let default_with_pq: [CurveID] = [
        X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, CURVE_P384, CURVE_P521, X25519,
        CURVE_P256
    ]
    let default_without_pq: [CurveID] = [CURVE_P384, CURVE_P521, X25519, CURVE_P256]
    let tests: [struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean }] = [struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } { name: "Default", expect_client: default_with_pq, expect_selected: X25519_MLKEM768 }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ClientCurvePreferences",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519]
        },
        expect_client: [X25519],
        expect_selected: X25519,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ServerCurvePreferencesX25519",
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519]
        },
        expect_client: default_with_pq,
        expect_selected: X25519,
        expect_hrr: true,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ServerCurvePreferencesP384",
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P384]
        },
        expect_client: default_with_pq,
        expect_selected: CURVE_P384,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ServerPrefersP521OverP256",
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P256, CURVE_P521]
        },
        expect_client: default_with_pq,
        expect_selected: CURVE_P521,
        expect_hrr: true,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ServerWithoutPQ",
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519, CURVE_P256, CURVE_P384, CURVE_P521]
        },
        expect_client: default_with_pq,
        expect_selected: CURVE_P384,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ClientClassicalCurvePreferences",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519, CURVE_P256, CURVE_P384]
        },
        expect_client: [CURVE_P384, X25519, CURVE_P256],
        expect_selected: CURVE_P384,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "GODEBUG tlsdemote256ecc=0",
        preparation: function(t: &testing::T) {
            testenv::set_godebug(t, "tlsdemote256ecc=0")
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519]
        },
        expect_client: [
            X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, X25519, CURVE_P256, CURVE_P384,
            CURVE_P521
        ],
        expect_selected: X25519,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ServerCurvePreferencesHRR",
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P256]
        },
        expect_client: default_with_pq,
        expect_selected: CURVE_P256,
        expect_hrr: true,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "SecP256r1MLKEM768-Only",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [SEC_P256R1_MLKEM768]
        },
        expect_client: [SEC_P256R1_MLKEM768],
        expect_selected: SEC_P256R1_MLKEM768,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "SecP256r1MLKEM768-HRR",
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [SEC_P256R1_MLKEM768, CURVE_P256]
        },
        expect_client: default_with_pq,
        expect_selected: SEC_P256R1_MLKEM768,
        expect_hrr: true,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "SecP384r1MLKEM1024",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [SEC_P384R1_MLKEM1024, CURVE_P384]
        },
        expect_client: [SEC_P384R1_MLKEM1024, CURVE_P384],
        expect_selected: SEC_P384R1_MLKEM1024,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "CurveP256NoHRR",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [SEC_P256R1_MLKEM768, CURVE_P256]
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P256]
        },
        expect_client: [SEC_P256R1_MLKEM768, CURVE_P256],
        expect_selected: CURVE_P256,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "CurveP384HRR",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [SEC_P256R1_MLKEM768, CURVE_P384]
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P384]
        },
        expect_client: [SEC_P256R1_MLKEM768, CURVE_P384],
        expect_selected: CURVE_P384,
        expect_hrr: true,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ClientMLKEMOnly",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519_MLKEM768]
        },
        expect_client: [X25519_MLKEM768],
        expect_selected: X25519_MLKEM768,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ClientSortedCurvePreferences",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P256, X25519_MLKEM768]
        },
        expect_client: [X25519_MLKEM768, CURVE_P256],
        expect_selected: X25519_MLKEM768,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ClientTLSv12",
        client_config: function(mutable config: &Config) {
            config.max_version = VERSION_TLS12
        },
        expect_client: default_without_pq,
        expect_selected: CURVE_P384,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ServerTLSv12",
        server_config: function(mutable config: &Config) {
            config.max_version = VERSION_TLS12
        },
        expect_client: default_with_pq,
        expect_selected: CURVE_P384,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "GODEBUG tlsmlkem=0",
        preparation: function(t: &testing::T) {
            testenv::set_godebug(t, "tlsmlkem=0")
        },
        expect_client: default_without_pq,
        expect_selected: CURVE_P384,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "GODEBUG tlsmlkem=0 tlsdemote256ecc=0",
        preparation: function(t: &testing::T) {
            testenv::set_godebug(t, "tlsmlkem=0")
            testenv::set_godebug(t, "tlsdemote256ecc=0")
        },
        expect_client: [X25519, CURVE_P256, CURVE_P384, CURVE_P521],
        expect_selected: X25519,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "GODEBUG tlssecpmlkem=0",
        preparation: function(t: &testing::T) {
            testenv::set_godebug(t, "tlssecpmlkem=0")
        },
        expect_client: [X25519_MLKEM768, CURVE_P384, CURVE_P521, X25519, CURVE_P256],
        expect_selected: X25519_MLKEM768,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "CurvePreferences override GODEBUG",
        preparation: function(t: &testing::T) {
            testenv::set_godebug(t, "tlsmlkem=0")
            testenv::set_godebug(t, "tlssecpmlkem=0")
        },
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P256, SEC_P256R1_MLKEM768, MLKEM1024]
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [CURVE_P256, SEC_P256R1_MLKEM768, MLKEM1024]
        },
        expect_client: [SEC_P256R1_MLKEM768, MLKEM1024, CURVE_P256],
        expect_selected: SEC_P256R1_MLKEM768,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ClientMLKEM1024Only",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [MLKEM1024]
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = default_with_pq.appending(MLKEM1024)
        },
        expect_client: [MLKEM1024],
        expect_selected: MLKEM1024,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "ServerMLKEM1024Only",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = default_with_pq.appending(MLKEM1024)
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [MLKEM1024]
        },
        expect_client: [
            X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, MLKEM1024, CURVE_P384,
            CURVE_P521, X25519, CURVE_P256
        ],
        expect_selected: MLKEM1024,
        expect_hrr: true,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "MLKEM1024NotPreferredOverHybrid",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [MLKEM1024, X25519_MLKEM768]
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [MLKEM1024, X25519_MLKEM768]
        },
        expect_client: [X25519_MLKEM768, MLKEM1024],
        expect_selected: X25519_MLKEM768,
    }, struct { name: string, client_config: (&Config) -> unit, server_config: (&Config) -> unit, preparation: (&testing::T) -> unit, expect_client: [CurveID], expect_selected: CurveID, expect_hrr: boolean } {
        name: "MLKEM1024PreferredOverECC",
        client_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519, MLKEM1024]
        },
        server_config: function(mutable config: &Config) {
            config.curve_preferences = [X25519, MLKEM1024]
        },
        expect_client: [MLKEM1024, X25519],
        expect_selected: MLKEM1024,
    }]
    let mutable base_server_config = test_config_server.clone()
    let mutable base_client_config = test_config_client.clone()
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            if fips140tls::required() and test.expect_selected == X25519 {
                t.common.skip("X25519 not supported in FIPS mode")
            }
            if test.preparation != nil {
                test.preparation(t)
            } else {
                t.parallel()
            }
            let mutable server_config = base_server_config.clone()
            if test.server_config != nil {
                test.server_config(server_config)
            }
            server_config.get_config_for_client = function(hello: &ClientHelloInfo) -> (&Config, Error) {
                let mutable expect_client = slices::clone(test.expect_client)
                expect_client = slices::delete_func(expect_client, function(c: CurveID) -> boolean {
                    return fips140tls::required() and c == X25519
                })
                if not slices::equal(hello.supported_curves, expect_client) {
                    t.common.errorf("got client curves %v, expected %v", hello.supported_curves, expect_client)
                }
                return (nil, nil)
            }
            let client_config = base_client_config.clone()
            if test.client_config != nil {
                test.client_config(client_config)
            }
            let (ss, cs, err) = test_handshake(t, client_config, server_config)
            if err != nil {
                t.common.fatal(err)
            }
            if ss.curve_id != test.expect_selected {
                t.common.errorf("server selected curve %v, expected %v", ss.curve_id, test.expect_selected)
            }
            if cs.curve_id != test.expect_selected {
                t.common.errorf("client selected curve %v, expected %v", cs.curve_id, test.expect_selected)
            }
            if test.expect_hrr {
                if not ss.hello_retry_request {
                    t.common.error("server did not use HRR")
                }
                if not cs.hello_retry_request {
                    t.common.error("client did not use HRR")
                }
            } else {
                if ss.hello_retry_request {
                    t.common.error("server used HRR")
                }
                if cs.hello_retry_request {
                    t.common.error("client used HRR")
                }
            }
        })
    }
}

export function test_supported_signature_algorithms_cert(mutable t: &testing::T) {
    let mutable want: [SignatureScheme] = [
        PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256, ED25519, PSS_WITH_SHA384, PSS_WITH_SHA512,
        PKCS1_WITH_SHA256, PKCS1_WITH_SHA384, PKCS1_WITH_SHA512, ECDSA_WITH_P384_AND_SHA384,
        ECDSA_WITH_P521_AND_SHA512, PKCS1_WITH_SHA1, ECDSA_WITH_SHA1
    ]
    if fips140tls::required() {
        want = slices::delete_func(want, function(s: SignatureScheme) -> boolean {
            return not slices::contains(allowed_signature_algorithms_fips, s)
        })
    }
    for tt in [struct { min_vers: uint16, max_vers: uint16 } { min_vers: VERSION_TLS12, max_vers: VERSION_TLS12 }, struct { min_vers: uint16, max_vers: uint16 } { min_vers: VERSION_TLS12, max_vers: VERSION_TLS13 }, struct { min_vers: uint16, max_vers: uint16 } { min_vers: VERSION_TLS13, max_vers: VERSION_TLS13 }, struct { min_vers: uint16, max_vers: uint16 } { min_vers: VERSION_TLS10, max_vers: VERSION_TLS13 }] {
        t.run(version_name(tt.min_vers) + "-" + version_name(tt.max_vers), function(mutable t: &testing::T) {
            let got = supported_signature_algorithms_cert(tt.min_vers, tt.max_vers)
            if not slices::equal(got, want) {
                t.common.errorf("supportedSignatureAlgorithmsCert = %v, want %v", got, want)
            }
        })
    }
}

// test_supported_signature_algorithms_mldsa_gating asserts the spec-mandated
// version-level gating of ML-DSA in signature_algorithms. Outside the FIPS 140-3
// v1.0.0 module, ML-DSA MUST NOT appear in the TLS 1.2 advertised list, MUST appear in
// the TLS 1.3 advertised list. Under FIPS 140-3 v1.0.0 (which doesn't include
// ML-DSA), ML-DSA MUST NOT be advertised in either extension.
// ML-DSA is omitted from signature_algorithms_cert for middlebox compatibility.
export function test_supported_signature_algorithms_mldsa_gating(mutable t: &testing::T) {
    let mldsa_schemes: [SignatureScheme] = [MLDSA44, MLDSA65, MLDSA87]
    if fips140::version() == "v1.0.0" {
        let full_range = supported_signature_algorithms(VERSION_TLS10, VERSION_TLS13)
        let cert_ext = supported_signature_algorithms_cert(VERSION_TLS10, VERSION_TLS13)
        for s in mldsa_schemes {
            if slices::contains(full_range, s) {
                t.common.errorf("supportedSignatureAlgorithms contains %v under FIPS 140-3 v1.0.0", s)
            }
            if slices::contains(cert_ext, s) {
                t.common.errorf("supportedSignatureAlgorithmsCert contains %v under FIPS 140-3 v1.0.0", s)
            }
        }
        return
    }
    let tls12_only = supported_signature_algorithms(VERSION_TLS12, VERSION_TLS12)
    let tls12_only_cert = supported_signature_algorithms_cert(VERSION_TLS12, VERSION_TLS12)
    for s in mldsa_schemes {
        if slices::contains(tls12_only, s) {
            t.common.errorf("supportedSignatureAlgorithms(TLS12, TLS12) contains %v; ML-DSA must not be advertised in TLS 1.2", s)
        }
        if slices::contains(tls12_only_cert, s) {
            t.common.errorf("supportedSignatureAlgorithmsCert(TLS12, TLS12) contains %v; ML-DSA must not be advertised in TLS 1.2", s)
        }
    }
    let tls13_only = supported_signature_algorithms(VERSION_TLS13, VERSION_TLS13)
    let tls12_and13 = supported_signature_algorithms(VERSION_TLS12, VERSION_TLS13)
    let tls13_only_cert = supported_signature_algorithms_cert(VERSION_TLS13, VERSION_TLS13)
    for s in mldsa_schemes {
        if not slices::contains(tls13_only, s) {
            t.common.errorf("supportedSignatureAlgorithms(TLS13, TLS13) is missing %v", s)
        }
        if not slices::contains(tls12_and13, s) {
            t.common.errorf("supportedSignatureAlgorithms(TLS12, TLS13) is missing %v", s)
        }
        if slices::contains(tls13_only_cert, s) {
            t.common.errorf("supportedSignatureAlgorithmsCert(TLS13, TLS13) contains %v", s)
        }
    }
}

export function test_handshake_mldsa(mutable t: &testing::T) {
    for tt in [struct { name: string, cert: Certificate, client: Certificate } { name: "MLDSA44", cert: test_mldsa44_cert, client: test_client_mldsa44_cert }, struct { name: string, cert: Certificate, client: Certificate } { name: "MLDSA65", cert: test_mldsa65_cert, client: test_client_mldsa65_cert }, struct { name: string, cert: Certificate, client: Certificate } { name: "MLDSA87", cert: test_mldsa87_cert, client: test_client_mldsa87_cert }] {
        t.run(tt.name + "/ServerAuth", function(mutable t: &testing::T) {
            t.parallel()
            let mutable server_config = test_config_server.clone()
            server_config.certificates = [tt.cert]
            let client_config = test_config_client.clone()
            let (_, cs, err) = test_handshake(t, client_config, server_config)
            if fips140::version() == "v1.0.0" {
                if err == nil {
                    t.common.errorf("ML-DSA handshake unexpectedly succeeded with FIPS 140-3 module v1.0.0")
                }
                if tt.cert.certificate.length() == 0 {
                    t.common.errorf("certificate bytes missing")
                }
                if tt.cert.private_key != nil {
                    t.common.errorf("PrivateKey = %T, want nil under v1.0.0", tt.cert.private_key)
                }
                return
            }
            if err != nil {
                t.common.fatalf("handshake: %v", err)
            }
            {
                let (_, ok) = try_as<&mldsa::PublicKey>(cs.peer_certificates[0].public_key)
                if not ok {
                    t.common.errorf("server peer cert public key = %T, want *mldsa.PublicKey", cs.peer_certificates[0].public_key)
                }
            }
        })
        t.run(tt.name + "/ClientAuth", function(mutable t: &testing::T) {
            t.parallel()
            let mutable server_config = test_config_server.clone()
            server_config.certificates = [test_ecdsap256_cert]
            server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
            let mutable client_config = test_config_client.clone()
            client_config.certificates = [tt.client]
            let (ss, _, err) = test_handshake(t, client_config, server_config)
            if fips140::version() == "v1.0.0" {
                if err == nil {
                    t.common.errorf("ML-DSA handshake unexpectedly succeeded with FIPS 140-3 module v1.0.0")
                }
                if tt.client.certificate.length() == 0 {
                    t.common.errorf("certificate bytes missing")
                }
                if tt.client.private_key != nil {
                    t.common.errorf("PrivateKey = %T, want nil under v1.0.0", tt.client.private_key)
                }
                return
            }
            if err != nil {
                t.common.fatalf("handshake: %v", err)
            }
            {
                let (_, ok) = try_as<&mldsa::PublicKey>(ss.peer_certificates[0].public_key)
                if not ok {
                    t.common.errorf("client peer cert public key = %T, want *mldsa.PublicKey", ss.peer_certificates[0].public_key)
                }
            }
        })
        t.run(tt.name + "/MutualAuth", function(mutable t: &testing::T) {
            t.parallel()
            let mutable server_config = test_config_server.clone()
            server_config.certificates = [tt.cert]
            server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
            let mutable client_config = test_config_client.clone()
            client_config.certificates = [tt.client]
            let (ss, cs, err) = test_handshake(t, client_config, server_config)
            if fips140::version() == "v1.0.0" {
                if err == nil {
                    t.common.errorf("ML-DSA handshake unexpectedly succeeded with FIPS 140-3 module v1.0.0")
                }
                return
            }
            if err != nil {
                t.common.fatalf("handshake: %v", err)
            }
            {
                let (_, ok) = try_as<&mldsa::PublicKey>(cs.peer_certificates[0].public_key)
                if not ok {
                    t.common.errorf("client-side peer cert public key = %T, want *mldsa.PublicKey", cs.peer_certificates[0].public_key)
                }
            }
            {
                let (_, ok) = try_as<&mldsa::PublicKey>(ss.peer_certificates[0].public_key)
                if not ok {
                    t.common.errorf("server-side peer cert public key = %T, want *mldsa.PublicKey", ss.peer_certificates[0].public_key)
                }
            }
        })
        for v in [VERSION_TLS10, VERSION_TLS12] {
            let name = tt.name + "/RejectedVersion/" + version_name(v)
            t.run(name + "/Server", function(mutable t: &testing::T) {
                if v == VERSION_TLS10 {
                    skip_fips(t)
                }
                cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
                t.parallel()
                let mutable server_config = test_config_server.clone()
                server_config.min_version = VERSION_TLS10
                server_config.certificates = [tt.cert]
                server_config.max_version = v
                let mutable client_config = test_config_client.clone()
                client_config.min_version = VERSION_TLS10
                {
                    let (_, _, err) = test_handshake(t, client_config, server_config)
                    if err == nil {
                        t.common.fatal("expected handshake failure when ML-DSA is the only server cert and the negotiation is not TLS 1.3")
                    } else if not strings::contains(err.error(), "ML-DSA") {
                        t.common.errorf("error message should mention ML-DSA, got %q", err)
                    }
                }
                server_config.max_version = 0
                client_config.max_version = v
                {
                    let (_, _, err) = test_handshake(t, client_config, server_config)
                    if err == nil {
                        t.common.fatal("expected handshake failure when ML-DSA is the only server cert and the negotiation is not TLS 1.3")
                    } else if not strings::contains(err.error(), "ML-DSA") {
                        t.common.errorf("error message should mention ML-DSA, got %q", err)
                    }
                }
            })
            t.run(name + "/Client", function(mutable t: &testing::T) {
                cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
                t.parallel()
                let mutable server_config = test_config_server.clone()
                server_config.min_version = VERSION_TLS10
                server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
                let mutable client_config = test_config_client.clone()
                client_config.min_version = VERSION_TLS10
                client_config.certificates = [tt.client]
                client_config.max_version = v
                {
                    let (_, _, err) = test_handshake(t, client_config, server_config)
                    if err == nil {
                        t.common.fatal("expected handshake failure when ML-DSA is the only client cert and the negotiation is not TLS 1.3")
                    }
                }
                client_config.max_version = 0
                server_config.max_version = v
                {
                    let (_, _, err) = test_handshake(t, client_config, server_config)
                    if err == nil {
                        t.common.fatal("expected handshake failure when ML-DSA is the only client cert and the negotiation is not TLS 1.3")
                    }
                }
            })
        }
        t.run(tt.name + "/CorruptedSignature/Server", function(mutable t: &testing::T) {
            cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
            t.parallel()
            let mutable server_config = test_config_server.clone()
            server_config.certificates = [Certificate { certificate: tt.cert.certificate, private_key: BitFlippingSigner { signer: assert_as<crypto::Signer>(tt.cert.private_key) } }]
            let client_config = test_config_client.clone()
            let (_, _, err) = test_handshake(t, client_config, server_config)
            if err == nil {
                t.common.fatal("handshake unexpectedly succeeded with corrupted ML-DSA signature")
            }
            if not strings::contains(err.error(), "decrypt") and not strings::contains(err.error(), "ML-DSA verification failure") {
                t.common.errorf("error = %q; want one mentioning decrypt_error or ML-DSA verification", err)
            }
        })
        t.run(tt.name + "/CorruptedSignature/Client", function(mutable t: &testing::T) {
            cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
            t.parallel()
            let mutable server_config = test_config_server.clone()
            server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
            let mutable client_config = test_config_client.clone()
            client_config.certificates = [Certificate { certificate: tt.client.certificate, private_key: BitFlippingSigner { signer: assert_as<crypto::Signer>(tt.client.private_key) } }]
            let (_, _, err) = test_handshake(t, client_config, server_config)
            if err == nil {
                t.common.fatal("handshake unexpectedly succeeded with corrupted ML-DSA signature")
            }
            if not strings::contains(err.error(), "decrypt") and not strings::contains(err.error(), "ML-DSA verification failure") {
                t.common.errorf("error = %q; want one mentioning decrypt_error or ML-DSA verification", err)
            }
        })
    }
}

export function test_x509_key_pair_populate_certificate(mutable t: &testing::T) {
    let (mutable key, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable key_der: [byte] = nil
    (key_der, err) = x509::marshal_pkcs8_private_key(key)
    if err != nil {
        t.common.fatal(err)
    }
    let key_pem = pem::encode_to_memory(&pem::Block { type: "PRIVATE KEY", bytes: key_der })
    let tmpl = &x509::Certificate { serial_number: big::new_int(1), subject: pkix::Name { common_name: "test" } }
    let mutable cert_der: [byte] = nil
    (cert_der, err) = x509::create_certificate(rand::reader, tmpl, tmpl, key.public(), key)
    if err != nil {
        t.common.fatal(err)
    }
    let cert_pem = pem::encode_to_memory(&pem::Block { type: "CERTIFICATE", bytes: cert_der })
    let mutable cert = Certificate {}
    (cert, err) = x509_key_pair(cert_pem, key_pem)
    if err != nil {
        t.common.fatal(err)
    }
    if cert.leaf == nil {
        t.common.fatal("Leaf should be populated")
    }
}

export function test_early_large_cert_msg(mutable t: &testing::T) {
    let (client, server) = local_pipe(t)
    concurrently { function() {
        {
            let (_, err) = client.write([RECORD_TYPE_HANDSHAKE as byte, 3, 4, 0, 4, TYPE_CERTIFICATE, 1, 255, 255])
            if err != nil {
                t.common.log(err)
            }
        }
    }() }
    let expected_err = "tls: handshake message of length 131071 bytes exceeds maximum of 65536 bytes"
    let mutable serv_conn = server(server, test_config_server.clone())
    let err = serv_conn.handshake()
    if err == nil {
        t.common.fatal("unexpected success")
    }
    if err.error() != expected_err {
        t.common.fatalf("unexpected error: got %q, want %q", err, expected_err)
    }
}

export function test_large_cert_msg(mutable t: &testing::T) {
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let tmpl = &x509::Certificate { serial_number: big::new_int(1), subject: pkix::Name { common_name: "test" }, extra_extensions: [pkix::Extension { id: [1, 2, 3], value: ([byte])::with_length(65536) }] }
    let mutable cert: [byte] = nil
    (cert, err) = x509::create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    client_config.insecure_skip_verify = true
    server_config.certificates = [Certificate { certificate: [cert], private_key: k }]
    {
        let (_, _, err) = test_handshake(t, client_config, server_config)
        if err != nil {
            t.common.fatalf("unexpected failure: %s", err)
        }
    }
}

export function test_ech(mutable t: &testing::T) {
    set_policy(t, "all", "all")
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable tmpl = &x509::Certificate {
        serial_number: big::new_int(1),
        dns_names: ["public.example"],
        not_before: time::now().add(-time::HOUR),
        not_after: time::now().add(time::HOUR),
    }
    let mutable public_cert_der: [byte] = nil
    (public_cert_der, err) = x509::create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable public_cert: &x509::Certificate = nil
    (public_cert, err) = x509::parse_certificate(public_cert_der)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl.dns_names[0] = "secret.example"
    let mutable secret_cert_der: [byte] = nil
    (secret_cert_der, err) = x509::create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable secret_cert: &x509::Certificate = nil
    (secret_cert, err) = x509::parse_certificate(secret_cert_der)
    if err != nil {
        t.common.fatal(err)
    }
    let marshal_ech_config = function(version: uint16, id: uint8, pub_key: [byte], public_name: string, max_name_len: uint8) -> [byte] {
        let mutable builder = cryptobyte::new_builder(nil)
        builder.add_uint16(version)
        builder.add_uint16_length_prefixed(function(mutable builder: &cryptobyte::Builder) {
            builder.add_uint8(id)
            builder.add_uint16(0x0020)
            builder.add_uint16_length_prefixed(function(mutable builder: &cryptobyte::Builder) {
                builder.add_bytes(pub_key)
            })
            builder.add_uint16_length_prefixed(function(mutable builder: &cryptobyte::Builder) {
                builder.add_uint16(0x0001)
                builder.add_uint16(0x0001)
            })
            builder.add_uint8(max_name_len)
            builder.add_uint8_length_prefixed(function(mutable builder: &cryptobyte::Builder) {
                builder.add_bytes(public_name as [byte])
            })
            builder.add_uint16(0)
        })
        return builder.bytes_or_panic()
    }
    let mutable ech_key: &ecdh::PrivateKey = nil
    (ech_key, err) = ecdh::x25519().generate_key(rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let ech_config = marshal_ech_config(EXTENSION_ENCRYPTED_CLIENT_HELLO, 123, ech_key.public_key().bytes(), "public.example", 32)
    let mutable builder = cryptobyte::new_builder(nil)
    builder.add_uint16_length_prefixed(function(mutable builder: &cryptobyte::Builder) {
        builder.add_bytes(ech_config)
    })
    let ech_config_list = builder.bytes_or_panic()
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    client_config.time = nil
    client_config.min_version = VERSION_TLS13
    client_config.server_name = "secret.example"
    client_config.root_c_as = x509::new_cert_pool()
    client_config.root_c_as.add_cert(secret_cert)
    client_config.root_c_as.add_cert(public_cert)
    client_config.encrypted_client_hello_config_list = ech_config_list
    client_config.client_session_cache = new_lru_client_session_cache(2)
    server_config.insecure_skip_verify = false
    server_config.time = nil
    server_config.min_version = VERSION_TLS13
    server_config.server_name = "public.example"
    server_config.certificates = [Certificate { certificate: [public_cert_der], private_key: k }, Certificate { certificate: [secret_cert_der], private_key: k }]
    server_config.encrypted_client_hello_keys = [EncryptedClientHelloKey { config: ech_config, private_key: ech_key.bytes(), send_as_retry: true }]
    let check = function() {
        let (ss, mutable cs, err) = test_handshake(t, client_config, server_config)
        if err != nil {
            t.common.fatalf("unexpected failure: %s", err)
        }
        if not ss.ech_accepted {
            t.common.fatal("server ConnectionState shows ECH not accepted")
        }
        if not cs.ech_accepted {
            t.common.fatal("client ConnectionState shows ECH not accepted")
        }
        if cs.server_name != "secret.example" or ss.server_name != "secret.example" {
            t.common.fatalf("unexpected ConnectionState.ServerName, want %q, got server:%q, client: %q", "secret.example", ss.server_name, cs.server_name)
        }
        if cs.verified_chains.length() != 1 {
            t.common.fatal("unexpected number of certificate chains")
        }
        if cs.verified_chains[0].length() != 1 {
            t.common.fatal("unexpected number of certificates")
        }
        if not cs.verified_chains[0][0].equal(secret_cert) {
            t.common.fatal("unexpected certificate")
        }
    }
    check()
    server_config.get_encrypted_client_hello_keys = function(_: &ClientHelloInfo) -> ([EncryptedClientHelloKey], Error) {
        return ([EncryptedClientHelloKey { config: ech_config, private_key: ech_key.bytes(), send_as_retry: true }], nil)
    }
    let mutable rand_key: &ecdh::PrivateKey = nil
    (rand_key, err) = ecdh::x25519().generate_key(rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let rand_config = marshal_ech_config(EXTENSION_ENCRYPTED_CLIENT_HELLO, 32, rand_key.public_key().bytes(), "random.example", 32)
    server_config.encrypted_client_hello_keys = [EncryptedClientHelloKey { config: rand_config, private_key: rand_key.bytes(), send_as_retry: true }]
    check()
    let mutable unsupported_key: &ecdh::PrivateKey = nil
    (unsupported_key, err) = ecdh::x25519().generate_key(rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let unsupported_config = marshal_ech_config(0xbadd, 99, unsupported_key.public_key().bytes(), "public.example", 32)
    server_config.get_encrypted_client_hello_keys = nil
    server_config.encrypted_client_hello_keys = [EncryptedClientHelloKey { config: unsupported_config, private_key: unsupported_key.bytes(), send_as_retry: true }, EncryptedClientHelloKey { config: ech_config, private_key: ech_key.bytes(), send_as_retry: true }]
    check()
}

export function test_message_signer(mutable t: &testing::T) {
    t.run("TLSv10", function(t: &testing::T) {
        test_message_signer_inner(t, VERSION_TLS10)
    })
    t.run("TLSv12", function(t: &testing::T) {
        test_message_signer_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_message_signer_inner(t, VERSION_TLS13)
    })
}

function test_message_signer_inner(mutable t: &testing::T, version: uint16) {
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    server_config.client_auth = REQUIRE_ANY_CLIENT_CERT
    client_config.min_version = version
    client_config.max_version = version
    server_config.min_version = version
    server_config.max_version = version
    client_config.certificates = [Certificate { certificate: test_client_rsa2048_cert.certificate, private_key: MessageOnlySigner { signer: test_client_rsa2048_key } }]
    server_config.certificates = [Certificate { certificate: test_rsa2048_cert.certificate, private_key: MessageOnlySigner { signer: test_rsa2048_key } }]
    let (_, _, mutable err) = test_handshake(t, client_config, server_config)
    if version < VERSION_TLS12 {
        if err == nil {
            t.common.fatal("expected failure for TLS 1.0/1.1")
        }
    } else {
        if err != nil {
            t.common.fatalf("unexpected failure: %s", err)
        }
    }
    client_config.certificates = [Certificate { certificate: test_client_ecdsap256_cert.certificate, private_key: MessageOnlySigner { signer: test_client_ecdsap256_key } }]
    server_config.certificates = [Certificate { certificate: test_ecdsap256_cert.certificate, private_key: MessageOnlySigner { signer: test_ecdsap256_key } }]
    (_, _, err) = test_handshake(t, client_config, server_config)
    if version < VERSION_TLS12 {
        if err == nil {
            t.common.fatal("expected failure for TLS 1.0/1.1")
        }
    } else {
        if err != nil {
            t.common.fatalf("unexpected failure: %s", err)
        }
    }
}

struct MessageOnlySigner {
    export signer: crypto::Signer,
}

export function (s: MessageOnlySigner).public() -> crypto::PublicKey {
    return s.signer.public()
}

export function (s: MessageOnlySigner).sign(rand: io::Reader, msg: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    return (nil, errors::new("messageOnlySigner: Sign called"))
}

export function (s: MessageOnlySigner).sign_message(rand: io::Reader, msg: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    let h = opts.hash_func().new()
    h.write(msg)
    let digest = h.sum(nil)
    return s.signer.sign(rand, digest, opts)
}

// BitFlippingSigner wraps a crypto.Signer and flips a bit in the signature,
// producing an invalid signature.
struct BitFlippingSigner {
    export signer: crypto::Signer,
}

export function (s: BitFlippingSigner).public() -> crypto::PublicKey {
    return s.signer.public()
}

export function (s: BitFlippingSigner).sign(rand: io::Reader, digest: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    let (mutable sig, err) = s.signer.sign(rand, digest, opts)
    if err != nil {
        return (nil, err)
    }
    sig[0] ^= 1
    return (sig, nil)
}

// test_invalid_handshake_signature tests that invalid handshake signatures are
// rejected for all TLS versions, for both server and client certificates,
// even when InsecureSkipVerify or RequireAnyClientCert are used (which disable
// certificate chain verification, but not signature verification).
export function test_invalid_handshake_signature(mutable t: &testing::T) {
    t.run("TLSv10", function(t: &testing::T) {
        skip_fips(t)
        test_invalid_handshake_signature_inner(t, VERSION_TLS10)
    })
    t.run("TLSv12", function(t: &testing::T) {
        test_invalid_handshake_signature_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_invalid_handshake_signature_inner(t, VERSION_TLS13)
    })
}

function test_invalid_handshake_signature_inner(mutable t: &testing::T, version: uint16) {
    let mutable server_config = test_config_server.clone()
    server_config.max_version = version
    server_config.min_version = version
    server_config.session_tickets_disabled = true
    let mutable client_config = test_config_client.clone()
    client_config.max_version = version
    client_config.min_version = version
    t.run("ClientSignature", function(mutable t: &testing::T) {
        let mutable server_config = server_config.clone()
        server_config.client_auth = REQUIRE_ANY_CLIENT_CERT
        let mutable client_config = client_config.clone()
        client_config.certificates = [Certificate { certificate: test_client_ecdsap256_cert.certificate, private_key: BitFlippingSigner { signer: assert_as<crypto::Signer>(test_client_ecdsap256_cert.private_key) } }]
        let (client_err, server_err) = test_invalid_signature_handshake(t, client_config, server_config)
        if server_err == nil {
            t.common.fatalf("expected server to reject invalid client signature; client err = %v", client_err)
        }
        if not strings::contains(server_err.error(), "invalid signature") {
            t.common.errorf("expected 'invalid signature' error, got: %v", server_err)
        }
    })
    t.run("ServerSignature", function(mutable t: &testing::T) {
        let mutable server_config = server_config.clone()
        server_config.certificates = [Certificate { certificate: test_rsa2048_cert.certificate, private_key: BitFlippingSigner { signer: assert_as<crypto::Signer>(test_rsa2048_cert.private_key) } }]
        let (client_err, server_err) = test_invalid_signature_handshake(t, client_config, server_config)
        if client_err == nil {
            t.common.fatalf("expected client to reject invalid server signature; server err = %v", server_err)
        }
        if not strings::contains(client_err.error(), "invalid signature") {
            t.common.errorf("expected 'invalid signature' error, got: %v", client_err)
        }
    })
    t.run("ServerSignature/InsecureSkipVerify", function(mutable t: &testing::T) {
        let mutable client_config = client_config.clone()
        client_config.insecure_skip_verify = true
        let mutable server_config = server_config.clone()
        server_config.certificates = [Certificate { certificate: test_rsa2048_cert.certificate, private_key: BitFlippingSigner { signer: assert_as<crypto::Signer>(test_rsa2048_cert.private_key) } }]
        let (client_err, server_err) = test_invalid_signature_handshake(t, client_config, server_config)
        if client_err == nil {
            t.common.fatalf("expected client to reject invalid server signature despite InsecureSkipVerify; server err = %v", server_err)
        }
        if not strings::contains(client_err.error(), "invalid signature") {
            t.common.errorf("expected 'invalid signature' error, got: %v", client_err)
        }
    })
}

// test_invalid_signature_handshake performs a TLS handshake and returns the
// errors from both client and server. Unlike testHandshake, it doesn't try
// to exchange data after the handshake.
function test_invalid_signature_handshake(t: &testing::T, client_config: &Config, server_config: &Config) -> (Error, Error) {
    let mutable client_err: Error = nil
    let mutable server_err: Error = nil
    let (c, s) = local_pipe(t)
    let done = Channel<struct {}>::new()
    concurrently { function() {
        defer done.close()
        client_err = client(c, client_config).handshake()
        c.close()
    }() }
    server_err = server(s, server_config).handshake()
    s.close()
    done.receive()
    return (client_err, server_err)
}

export function test_key_log_writer_err(mutable t: &testing::T) {
    let f: &os::File = nil
    let err = (&Config { key_log_writer: f }).write_key_log("CLIENT_RANDOM", ([byte])::with_length(32), ([byte])::with_length(48))
    if err == nil {
        t.common.fatal("writeKeyLog: expected error, got nil")
    }
    {
        let want = os::err_invalid
        if not errors::is(err, os::err_invalid) {
            t.common.errorf("got %v, want %v", err, want)
        }
    }
    {
        let got = err.error()
        let want = "KeyLogWriter"
        if not strings::contains(got, want) {
            t.common.errorf("got %q, want %q", got, want)
        }
    }
}

function test_local_certificate_inner(mutable t: &testing::T, version: uint16, callback: boolean) {
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    (client_config.min_version, server_config.min_version) = (version, version)
    (client_config.max_version, server_config.max_version) = (version, version)
    if version < VERSION_TLS12 {
        skip_fips(t)
    }
    server_config.client_auth = REQUEST_CLIENT_CERT
    let server_cert = test_config_server.certificates[0]
    let client_cert = test_config_client.certificates[0]
    server_config.certificates = [server_cert]
    if callback {
        client_config.get_client_certificate = function(_: &CertificateRequestInfo) -> (&Certificate, Error) {
            return (&Certificate { certificate: client_cert.certificate, private_key: client_cert.private_key }, nil)
        }
        client_config.certificates = nil
        server_config.get_certificate = function(_: &ClientHelloInfo) -> (&Certificate, Error) {
            return (&Certificate { certificate: server_cert.certificate, private_key: server_cert.private_key }, nil)
        }
        server_config.certificates = nil
    }
    let (ss, cs, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("unexpected failure: %s", err)
    }
    if not slices::equal_func(ss.local_certificate, server_cert.certificate, bytes::equal) {
        t.common.errorf("unexpected server local certificate: %x, want %x", ss.local_certificate, server_cert.certificate)
    }
    if not slices::equal_func(cs.local_certificate, client_cert.certificate, bytes::equal) {
        t.common.errorf("unexpected client local certificate: %x, want %x", cs.local_certificate, client_cert.certificate)
    }
}

export function test_local_certificate(mutable t: &testing::T) {
    for use_callback in [true, false] {
        let mutable name = "UseCertificates"
        if use_callback {
            name = "UseCallbacks"
        }
        t.run(name, function(mutable t: &testing::T) {
            for v in [VERSION_TLS10, VERSION_TLS11, VERSION_TLS12, VERSION_TLS13] {
                t.run(version_name(v), function(t: &testing::T) {
                    test_local_certificate_inner(t, v, use_callback)
                })
            }
        })
    }
}

function test_local_certificate_resumption_inner(mutable t: &testing::T, version: uint16, callback: boolean) {
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    (client_config.min_version, server_config.min_version) = (version, version)
    (client_config.max_version, server_config.max_version) = (version, version)
    if version < VERSION_TLS12 {
        skip_fips(t)
    }
    client_config.client_session_cache = new_lru_client_session_cache(1)
    server_config.client_auth = REQUEST_CLIENT_CERT
    let server_cert = test_config_server.certificates[0]
    let client_cert = test_config_client.certificates[0]
    if callback {
        client_config.get_client_certificate = function(_: &CertificateRequestInfo) -> (&Certificate, Error) {
            return (&Certificate { certificate: client_cert.certificate, private_key: client_cert.private_key }, nil)
        }
        client_config.certificates = nil
        server_config.get_certificate = function(_: &ClientHelloInfo) -> (&Certificate, Error) {
            return (&Certificate { certificate: server_cert.certificate, private_key: server_cert.private_key }, nil)
        }
        server_config.certificates = nil
    }
    {
        let (_, _, err) = test_handshake(t, client_config, server_config)
        if err != nil {
            t.common.fatalf("first handshake failed: %s", err)
        }
    }
    let (ss, cs, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("second handshake failed: %s", err)
    }
    if not ss.did_resume or not cs.did_resume {
        t.common.fatalf("second handshake did not resume (server=%v client=%v)", ss.did_resume, cs.did_resume)
    }
    if ss.local_certificate != nil {
        t.common.errorf("server LocalCertificate on resumed connection: got %x, want nil", ss.local_certificate)
    }
    if cs.local_certificate != nil {
        t.common.errorf("client LocalCertificate on resumed connection: got %x, want nil", cs.local_certificate)
    }
}

export function test_local_certificate_resumption(mutable t: &testing::T) {
    for use_callback in [true, false] {
        let mutable name = "UseCertificates"
        if use_callback {
            name = "UseCallbacks"
        }
        t.run(name, function(mutable t: &testing::T) {
            for v in [VERSION_TLS10, VERSION_TLS11, VERSION_TLS12, VERSION_TLS13] {
                t.run(version_name(v), function(t: &testing::T) {
                    test_local_certificate_resumption_inner(t, v, use_callback)
                })
            }
        })
    }
}
