// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package vcstest serves the repository scripts in cmd/go/testdata/vcstest
// using the [vcweb] script engine.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/vcstest/vcstest.go
module vcstest

import bytes
import cmd.go.internal.vcs
import cmd.go.internal.vcweb
import cmd.go.internal.web.intercept
import crypto.tls
import crypto.x509
import encoding.pem
import fmt
import internal.testenv
import io
import log
import net.http
import net.http.httptest
import net.url
import os
import path.filepath
import testing

export let hosts = ["vcs-test.golang.org"]

export struct Server {
    vcweb: &vcweb::Server,
    work_dir: string,
    export http: &httptest::Server,
    export https: &httptest::Server,
}

// new_server returns a new test-local vcweb server that serves VCS requests
// for modules with paths that begin with "vcs-test.golang.org" using the
// scripts in cmd/go/testdata/vcstest.
export function new_server() -> (&Server, Error) {
    let mutable srv: &Server = nil
    let mutable err: Error = nil
    if vcs::vcs_test_repo_url != "" {
        panic("vcs URL hooks already set")
    }
    let script_dir = filepath::join(testenv::goroot(nil), "src/cmd/go/testdata/vcstest")
    let mutable work_dir: string = ""
    (work_dir, err) = os::mkdir_temp("", "vcstest")
    if err != nil {
        return (nil, err)
    }
    defer function() {
        if err != nil {
            os::remove_all(work_dir)
        }
    }()
    let mutable logger = log::default()
    if not testing::verbose() {
        logger = log::new(io::discard, "", log::LSTD_FLAGS)
    }
    let mutable handler: &vcweb::Server = nil
    (handler, err) = vcweb::new_server(script_dir, work_dir, logger)
    if err != nil {
        return (nil, err)
    }
    defer function() {
        if err != nil {
            handler.close()
        }
    }()
    let mutable srv_http = httptest::new_unstarted_server(handler)
    srv_http.config.error_log = test_logger()
    srv_http.start()
    let mutable http_url: &url::URL = nil
    (http_url, err) = url::parse(srv_http.url)
    if err != nil {
        return (nil, err)
    }
    defer function() {
        if err != nil {
            srv_http.close()
        }
    }()
    let mutable srv_https = httptest::new_unstarted_server(handler)
    srv_https.config.error_log = test_logger()
    srv_https.start_tls()
    let mutable https_url: &url::URL = nil
    (https_url, err) = url::parse(srv_https.url)
    if err != nil {
        return (nil, err)
    }
    defer function() {
        if err != nil {
            srv_https.close()
        }
    }()
    srv = &Server { vcweb: handler, work_dir: work_dir, http: srv_http, https: srv_https }
    vcs::vcs_test_repo_url = srv.http.url
    vcs::vcs_test_hosts = hosts
    let mutable interceptors = ([intercept::Interceptor])::with_capacity(2 * hosts.length())
    for host in hosts {
        interceptors = interceptors.appending_all([intercept::Interceptor { scheme: "http", from_host: host, to_host: http_url.host, client: srv.http.client() }, intercept::Interceptor { scheme: "https", from_host: host, to_host: https_url.host, client: srv.https.client() }])
    }
    intercept::enable_test_hooks(interceptors)
    fmt::fprintln(os::stderr, "vcs-test.golang.org rerouted to " + srv.http.url)
    fmt::fprintln(os::stderr, "https://vcs-test.golang.org rerouted to " + srv.https.url)
    return (srv, nil)
}

function test_logger() -> &log::Logger {
    return log::new(HttpLogger {}, "vcweb: ", 0)
}

struct HttpLogger {}

export function (HttpLogger).write(b: [byte]) -> (integer, Error) {
    if bytes::contains(b, "TLS handshake error" as [byte]) {
        return (b.length(), nil)
    }
    return os::stdout.write(b)
}

export function (mutable srv: &Server).close() -> Error {
    if vcs::vcs_test_repo_url != srv.http.url {
        panic("vcs URL hooks modified before Close")
    }
    vcs::vcs_test_repo_url = ""
    vcs::vcs_test_hosts = nil
    intercept::disable_test_hooks()
    srv.http.close()
    srv.https.close()
    let mutable err = srv.vcweb.close()
    {
        let rm_err = os::remove_all(srv.work_dir)
        if err == nil {
            err = rm_err
        }
    }
    return err
}

export function (mutable srv: &Server).write_certificate_file() -> (string, Error) {
    let b = pem::encode_to_memory(&pem::Block { type: "CERTIFICATE", bytes: srv.https.certificate().raw })
    let filename = filepath::join(srv.work_dir, "cert.pem")
    {
        let err = os::write_file(filename, b, 0o644)
        if err != nil {
            return ("", err)
        }
    }
    return (filename, nil)
}

// tls_client returns an http.Client that can talk to the httptest.Server
// whose certificate is written to the given file path.
export function tls_client(cert_file: string) -> (&http::Client, Error) {
    let client = &http::Client { transport: (assert_as<&http::Transport>(http::default_transport)).clone() }
    let (pem_bytes, err) = os::read_file(cert_file)
    if err != nil {
        return (nil, err)
    }
    let mutable certpool = x509::new_cert_pool()
    if not certpool.append_certs_from_pem(pem_bytes) {
        return (nil, fmt::errorf("no certificates found in %s", cert_file))
    }
    (assert_as<&http::Transport>(client.transport)).tls_client_config = &tls::Config { root_c_as: certpool }
    return (client, nil)
}
