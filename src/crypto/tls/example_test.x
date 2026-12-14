// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/example_test.go
module tls_test

import crypto.tls
import crypto.x509
import log
import net.http
import net.http.httptest
import os
import time
import net

export function example_dial() {
    const ROOT_PEM = "\n-- GlobalSign Root R2, valid until Dec 15, 2021\n-----BEGIN CERTIFICATE-----\nMIIDujCCAqKgAwIBAgILBAAAAAABD4Ym5g0wDQYJKoZIhvcNAQEFBQAwTDEgMB4G\nA1UECxMXR2xvYmFsU2lnbiBSb290IENBIC0gUjIxEzARBgNVBAoTCkdsb2JhbFNp\nZ24xEzARBgNVBAMTCkdsb2JhbFNpZ24wHhcNMDYxMjE1MDgwMDAwWhcNMjExMjE1\nMDgwMDAwWjBMMSAwHgYDVQQLExdHbG9iYWxTaWduIFJvb3QgQ0EgLSBSMjETMBEG\nA1UEChMKR2xvYmFsU2lnbjETMBEGA1UEAxMKR2xvYmFsU2lnbjCCASIwDQYJKoZI\nhvcNAQEBBQADggEPADCCAQoCggEBAKbPJA6+Lm8omUVCxKs+IVSbC9N/hHD6ErPL\nv4dfxn+G07IwXNb9rfF73OX4YJYJkhD10FPe+3t+c4isUoh7SqbKSaZeqKeMWhG8\neoLrvozps6yWJQeXSpkqBy+0Hne/ig+1AnwblrjFuTosvNYSuetZfeLQBoZfXklq\ntTleiDTsvHgMCJiEbKjNS7SgfQx5TfC4LcshytVsW33hoCmEofnTlEnLJGKRILzd\nC9XZzPnqJworc5HGnRusyMvo4KD0L5CLTfuwNhv2GXqF4G3yYROIXJ/gkwpRl4pa\nzq+r1feqCapgvdzZX99yqWATXgAByUr6P6TqBwMhAo6CygPCm48CAwEAAaOBnDCB\nmTAOBgNVHQ8BAf8EBAMCAQYwDwYDVR0TAQH/BAUwAwEB/zAdBgNVHQ4EFgQUm+IH\nV2ccHsBqBt5ZtJot39wZhi4wNgYDVR0fBC8wLTAroCmgJ4YlaHR0cDovL2NybC5n\nbG9iYWxzaWduLm5ldC9yb290LXIyLmNybDAfBgNVHSMEGDAWgBSb4gdXZxwewGoG\n3lm0mi3f3BmGLjANBgkqhkiG9w0BAQUFAAOCAQEAmYFThxxol4aR7OBKuEQLq4Gs\nJ0/WwbgcQ3izDJr86iw8bmEbTUsp9Z8FHSbBuOmDAGJFtqkIk7mpM0sYmsL4h4hO\n291xNBrBVNpGP+DTKqttVCL1OmLNIG+6KYnX3ZHu01yiPqFbQfXf5WRDLenVOavS\not+3i9DAgBkcRcAtjOj4LaR0VknFBbVPFd5uRHg5h6h+u/N5GJG79G+dwfCMNYxd\nAfvDbbnvRG15RjF+Cv6pgsH/76tuIMRQyV+dTZsXjAzlAcmgQWpzU/qlULRuJQ/7\nTBj0/VLZjmmx6BEP3ojY+x1J96relc8geMJgEtslQIxq/H5COEBkEveegeGTLg==\n-----END CERTIFICATE-----"
    let mutable roots = x509::new_cert_pool()
    let ok = roots.append_certs_from_pem(ROOT_PEM as [byte])
    if not ok {
        panic("failed to parse root certificate")
    }
    let (mutable conn, err) = tls::dial("tcp", "mail.google.com:443", &tls::Config { root_c_as: roots })
    if err != nil {
        panic("failed to connect: " + err.error())
    }
    conn.close()
}

export function example_config_key_log_writer() {
    let mutable server = httptest::new_unstarted_server(function(w: http::ResponseWriter, r: &http::Request) {
    } as http::HandlerFunc)
    server.start_tls()
    defer server.close()
    let mutable pool = x509::new_cert_pool()
    pool.add_cert(server.certificate())
    let w = os::stdout
    let mutable client = &http::Client { transport: &http::Transport { tls_client_config: &tls::Config { key_log_writer: w, root_c_as: pool } } }
    let (resp, err) = client.get(server.url)
    if err != nil {
        log::fatalf("Failed to get URL: %v", err)
    }
    resp.body.close()
}

export function example_load_x509_key_pair() {
    let (cert, mutable err) = tls::load_x509_key_pair("testdata/example-cert.pem", "testdata/example-key.pem")
    if err != nil {
        log::fatal(err)
    }
    let cfg = &tls::Config { certificates: [cert] }
    let mutable listener: net::Listener = nil
    (listener, err) = tls::listen("tcp", ":2000", cfg)
    if err != nil {
        log::fatal(err)
    }
    _ = listener
}

export function example_x509_key_pair() {
    let cert_pem = "-----BEGIN CERTIFICATE-----\nMIIBhTCCASugAwIBAgIQIRi6zePL6mKjOipn+dNuaTAKBggqhkjOPQQDAjASMRAw\nDgYDVQQKEwdBY21lIENvMB4XDTE3MTAyMDE5NDMwNloXDTE4MTAyMDE5NDMwNlow\nEjEQMA4GA1UEChMHQWNtZSBDbzBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABD0d\n7VNhbWvZLWPuj/RtHFjvtJBEwOkhbN/BnnE8rnZR8+sbwnc/KhCk3FhnpHZnQz7B\n5aETbbIgmuvewdjvSBSjYzBhMA4GA1UdDwEB/wQEAwICpDATBgNVHSUEDDAKBggr\nBgEFBQcDATAPBgNVHRMBAf8EBTADAQH/MCkGA1UdEQQiMCCCDmxvY2FsaG9zdDo1\nNDUzgg4xMjcuMC4wLjE6NTQ1MzAKBggqhkjOPQQDAgNIADBFAiEA2zpJEPQyz6/l\nWf86aX6PepsntZv2GYlA5UpabfT2EZICICpJ5h/iI+i341gBmLiAFQOyTDT+/wQc\n6MF9+Yw1Yy0t\n-----END CERTIFICATE-----" as [byte]
    let key_pem = "-----BEGIN EC PRIVATE KEY-----\nMHcCAQEEIIrYSSNQFaA2Hwf1duRSxKtLYX5CB04fSeQ6tF1aY/PuoAoGCCqGSM49\nAwEHoUQDQgAEPR3tU2Fta9ktY+6P9G0cWO+0kETA6SFs38GecTyudlHz6xvCdz8q\nEKTcWGekdmdDPsHloRNtsiCa697B2O9IFA==\n-----END EC PRIVATE KEY-----" as [byte]
    let (cert, mutable err) = tls::x509_key_pair(cert_pem, key_pem)
    if err != nil {
        log::fatal(err)
    }
    let cfg = &tls::Config { certificates: [cert] }
    let mutable listener: net::Listener = nil
    (listener, err) = tls::listen("tcp", ":2000", cfg)
    if err != nil {
        log::fatal(err)
    }
    _ = listener
}

export function example_x509_key_pair_http_server() {
    let cert_pem = "-----BEGIN CERTIFICATE-----\nMIIBhTCCASugAwIBAgIQIRi6zePL6mKjOipn+dNuaTAKBggqhkjOPQQDAjASMRAw\nDgYDVQQKEwdBY21lIENvMB4XDTE3MTAyMDE5NDMwNloXDTE4MTAyMDE5NDMwNlow\nEjEQMA4GA1UEChMHQWNtZSBDbzBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABD0d\n7VNhbWvZLWPuj/RtHFjvtJBEwOkhbN/BnnE8rnZR8+sbwnc/KhCk3FhnpHZnQz7B\n5aETbbIgmuvewdjvSBSjYzBhMA4GA1UdDwEB/wQEAwICpDATBgNVHSUEDDAKBggr\nBgEFBQcDATAPBgNVHRMBAf8EBTADAQH/MCkGA1UdEQQiMCCCDmxvY2FsaG9zdDo1\nNDUzgg4xMjcuMC4wLjE6NTQ1MzAKBggqhkjOPQQDAgNIADBFAiEA2zpJEPQyz6/l\nWf86aX6PepsntZv2GYlA5UpabfT2EZICICpJ5h/iI+i341gBmLiAFQOyTDT+/wQc\n6MF9+Yw1Yy0t\n-----END CERTIFICATE-----" as [byte]
    let key_pem = "-----BEGIN EC PRIVATE KEY-----\nMHcCAQEEIIrYSSNQFaA2Hwf1duRSxKtLYX5CB04fSeQ6tF1aY/PuoAoGCCqGSM49\nAwEHoUQDQgAEPR3tU2Fta9ktY+6P9G0cWO+0kETA6SFs38GecTyudlHz6xvCdz8q\nEKTcWGekdmdDPsHloRNtsiCa697B2O9IFA==\n-----END EC PRIVATE KEY-----" as [byte]
    let (cert, err) = tls::x509_key_pair(cert_pem, key_pem)
    if err != nil {
        log::fatal(err)
    }
    let cfg = &tls::Config { certificates: [cert] }
    let mutable srv = &http::Server { tls_config: cfg, read_timeout: time::MINUTE, write_timeout: time::MINUTE }
    log::fatal(srv.listen_and_serve_tls("", ""))
}

export function example_config_verify_connection() {
    _ = &tls::Config { insecure_skip_verify: true, verify_connection: function(mutable cs: tls::ConnectionState) -> Error {
        let mutable opts = x509::VerifyOptions { dns_name: cs.server_name, intermediates: x509::new_cert_pool() }
        for cert in cs.peer_certificates[1..] {
            opts.intermediates.add_cert(cert)
        }
        let (_, err) = cs.peer_certificates[0].verify(opts)
        return err
    } }
    _ = &tls::Config { client_auth: tls::REQUIRE_ANY_CLIENT_CERT, verify_connection: function(mutable cs: tls::ConnectionState) -> Error {
        let mutable opts = x509::VerifyOptions { dns_name: cs.server_name, intermediates: x509::new_cert_pool(), key_usages: [x509::EXT_KEY_USAGE_CLIENT_AUTH] }
        for cert in cs.peer_certificates[1..] {
            opts.intermediates.add_cert(cert)
        }
        let (_, err) = cs.peer_certificates[0].verify(opts)
        return err
    } }
}
