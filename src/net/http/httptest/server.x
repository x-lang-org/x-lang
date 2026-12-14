// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Implementation of Server

// Translated from go1.27.5 src/net/http/httptest/server.go
module httptest

import context
import crypto.tls
import crypto.x509
import flag
import fmt
import internal.nettest
import log
import net
import net.http
import net.http.internal.testcert
import os
import runtime
import strings
import sync
import testing
import time
import unsafe as _

// A Server is an HTTP server for use in end-to-end HTTP tests.
// Most tests should create a server with `new_test_server`.
// The `Server.client` method returns a client which sends requests to the test server.
// // Create a test server and send a request to it.
// server := httptest.NewTestServer(t, handler)
// resp, err := server.Client().Get("http://www.example.com/")
// # Configuration
// Tests may change a Server's configuration prior to using it.
// The configuration must not be changed after the first call to
// `Server.client`, `Server.start`, or `Server.start_tls`.
// // Configure a test server before using.
// server := httptest.NewTestServer(t, handler)
// server.Config.MaxHeaderBytes = 1024
// resp, err := server.Client().Get("http://www.example.com/")
// # Tests
// Servers created with `new_test_server` will:
// - Fail the test if the server handler panics with
// any value other than `http::err_abort_handler`.
// - Register a Cleanup function to shut down the server at the end of the test.
// Servers created in any other way must be manually shut down with `Server.close`.
// # In-Memory Network
// A Server may use an in-memory network implementation or
// listen on a local network loopback interface.
// Most tests should use the in-memory network,
// which avoids port exhaustion and other transient networking issues
// and is suitable for use with the [testing/synctest] package.
// To use the in-memory network, create a server with `new_test_server`.
// Do not call `Server.start` or `Server.start_tls`.
// When using the in-memory network, the `http::Client` returned by `Server.client`
// is configured to send all requests to the server.
// The client will direct HTTP and HTTPS requests,
// regardless of destination address or hostname, to the server.
// Requests do not need to use `Server.url` as the base URL.
// server := httptest.NewTestServer(t, handler)
// client := server.Client()
// // All of these requests are sent to the test server.
// // https:// requests use TLS over the in-memory network.
// _, _ = client.Get("http://www.example.com/")
// _, _ = client.Get("https://go.dev/")
// _, _ = client.Get("http://10.0.0.1/")
// The `Server.listener` field is not set when using the in-memory network.
// # Loopback Network
// To listen on a loopback interface, call `Server.start` or `Server.start_tls`.
// The server will listen on a system-chosen port.
// Loopback servers serve one of HTTP (when started with `Server.start`)
// or HTTPS (when started with `Server.start_tls`).
// When using the loopback network, the `http::Client` returned by `Server.client`
// is configured to send requests with a hostname of "example.com" or a subdomain
// of ".example.com" to the server.
// Requests may also be sent to the server's loopback address.
// The `Server.url` field is set to a base URL containing the server's address.
// server := httptest.NewTestServer(t, handler)
// server.Start()
// client := server.Client()
// // This request is sent to the test server.
// _, _ = server.Client().Get(server.URL + "/")
// // This request (using http.DefaultClient) is also sent to the test server,
// // since server.URL contains the server's local IP address.
// _, _ = http.Get(server.URL + "/")
export struct Server {
    export url: string,
    export listener: net::Listener,
    export enable_http2: boolean,
    export tls: &tls::Config,
    export config: &http::Server,
    t: testing::TB,
    certificate_field: &x509::Certificate,
    start_once: sync::Once,
    started: boolean,
    fake_listener: &nettest::Listener,
    fake_tls_listener: &nettest::Listener,
    wg: sync::WaitGroup,
    mu: sync::Mutex,
    closed: boolean,
    conns: {net::Conn: http::ConnState},
    client_field: &http::Client,
}

// new_test_server returns a new `Server` for a test.
// The server will use an in-memory network implementation by default.
// If the handler is nil, the server will serve 500 responses to all requests.
// It will not use `http::default_serve_mux`.
// See the `Server` documentation for more details.
export function new_test_server(t: testing::TB, handler: http::Handler) -> &Server {
    let mutable s = &Server { t: t, config: &http::Server { handler: TestServerHandler { t: t, h: handler } } }
    t.cleanup(function() {
        s.close()
    })
    return s
}

struct TestServerHandler {
    t: testing::TB,
    h: http::Handler,
}

export function (h: TestServerHandler).serve_http(w: http::ResponseWriter, req: &http::Request) {
    defer function() {
        {
            let err = recover()
            if err != nil {
                if err != http::err_abort_handler {
                    // This is the same logging http.Server would do,
                    // but we can put it into the test output rather than stderr.
                    const SIZE = 64 << 10
                    let mutable buf = ([byte])::with_length(SIZE)
                    buf = buf[..<runtime::stack(buf, false)]
                    h.t.errorf("httptest: panic in server handler: %v\n%s", err, buf)
                }
                panic(http::err_abort_handler)
            }
        }
    }()
    if h.h != nil {
        h.h.serve_http(w, req)
    } else {
        w.write_header(500)
    }
}

function new_local_listener() -> net::Listener {
    if serve_flag != "" {
        let (l, err) = net::listen("tcp", serve_flag)
        if err != nil {
            panic(fmt::sprintf("httptest: failed to listen on %v: %v", serve_flag, err))
        }
        return l
    }
    let (mutable l, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        {
            (l, err) = net::listen("tcp6", "[::1]:0")
            if err != nil {
                panic(fmt::sprintf("httptest: failed to listen on a port: %v", err))
            }
        }
    }
    return l
}

// When debugging a particular http server-based test,
// this flag lets you run
// go test -run='^BrokenTest$' -httptest.serve=127.0.0.1:8000
// to start the broken server so you can interact with it manually.
// We only register this flag if it looks like the caller knows about it
// and is trying to use it as we don't want to pollute flags and this
// isn't really part of our API. Don't depend on this.
let mutable serve_flag: string = ""

function init() {
    if str_slice_contains_prefix(os::args, "-httptest.serve=") or str_slice_contains_prefix(os::args, "--httptest.serve=") {
        flag::string_var(&serve_flag, "httptest.serve", "", "if non-empty, httptest.NewServer serves on this address and blocks.")
    }
}

function str_slice_contains_prefix(v: [string], pre: string) -> boolean {
    for s in v {
        if strings::has_prefix(s, pre) {
            return true
        }
    }
    return false
}

// new_server starts and returns a new `Server` listening on a
// local network loopback interface.
// This is equivalent to calling `new_unstarted_server` followed by `Server.start`.
// The caller should call `Server.close` when finished, to shut it down.
// Most users should use `new_test_server` instead.
// See the `Server` documentation for details.
export function new_server(handler: http::Handler) -> &Server {
    let mutable ts = new_unstarted_server(handler)
    ts.start()
    return ts
}

// new_unstarted_server returns a new `Server` listening on a
// local network loopback interface. It does not start the server.
// After changing the server's configuration, the caller should
// call `Server.start` or `Server.start_tls`.
// The caller should call `Server.close` when finished, to shut it down.
// Most users should use `new_test_server` instead.
// See the `Server` documentation for details.
export function new_unstarted_server(handler: http::Handler) -> &Server {
    return &Server { listener: new_local_listener(), config: &http::Server { handler: handler } }
}

function (mutable s: &Server).start_common(use_loopback: boolean) {
    s.mu.lock()
    defer s.mu.unlock()
    if s.started {
        panic("Server already started")
    }
    if s.closed {
        panic("Start of closed Server")
    }
    s.started = true
    if s.t != nil and use_loopback {
        s.start_once.do(function() {
        })
        if s.listener != nil {
            panic("Server.Listener is unexpectedly set")
        }
        s.listener = new_local_listener()
    }
    s.wrap()
}

// Server.start starts a server on a local loopback network interface.
// The server should have been created by `new_test_server` or `new_unstarted_server`.
export function (mutable s: &Server).start() {
    s.start_common(true)
    let mutable tr = &http::Transport {}
    s.client_field = &http::Client { transport: tr }
    if s.listener == nil {
        return
    }
    let mutable dialer = net::Dialer {}
    tr.dial_context = function(ctx: context::Context, network: string, mutable addr: string) -> (net::Conn, Error) {
        if tr.dial != nil {
            return tr.dial(network, addr)
        }
        if addr == "example.com:80" or strings::has_suffix(addr, ".example.com:80") {
            addr = s.listener.addr().string()
        }
        return dialer.dial_context(ctx, network, addr)
    }
    s.url = "http://" + s.listener.addr().string()
    s.go_serve(s.listener)
    if serve_flag != "" {
        fmt::fprintln(os::stderr, "httptest: serving on", s.url)
        wait race {
        }
    }
}

function (mutable s: &Server).init_tls() -> (&tls::Config, Error) {
    let mutable err: Error = nil
    let mutable cert = tls::Certificate {}
    (cert, err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        return (nil, err)
    }
    let mutable existing_config = s.tls
    if existing_config != nil {
        s.tls = existing_config.clone()
    } else {
        s.tls = &tls::Config {}
    }
    if s.tls.next_protos == nil {
        let mutable next_protos = ["http/1.1"]
        if s.enable_http2 {
            next_protos = ["h2"]
        }
        s.tls.next_protos = next_protos
    }
    if s.tls.certificates.length() == 0 {
        s.tls.certificates = [cert]
    }
    (s.certificate_field, err) = x509::parse_certificate(s.tls.certificates[0].certificate[0])
    if err != nil {
        return (nil, err)
    }
    let mutable certpool = x509::new_cert_pool()
    certpool.add_cert(s.certificate_field)
    return (&tls::Config { root_c_as: certpool }, nil)
}

// Start starts TLS on a server on a local loopback network interface.
// The server should have been created by `new_test_server` or `new_unstarted_server`.
export function (mutable s: &Server).start_tls() {
    s.start_common(true)
    s.client_field = &http::Client {}
    let (tls_client_config, err) = s.init_tls()
    if err != nil {
        panic(fmt::sprintf("httptest: NewTLSServer: %v", err))
    }
    let mutable tr = &http::Transport { tls_client_config: tls_client_config, force_attempt_http2: s.enable_http2 }
    s.client_field.transport = tr
    if s.listener == nil {
        return
    }
    let mutable dialer = net::Dialer {}
    tr.dial_context = function(ctx: context::Context, network: string, mutable addr: string) -> (net::Conn, Error) {
        if tr.dial != nil {
            return tr.dial(network, addr)
        }
        if addr == "example.com:443" or strings::has_suffix(addr, ".example.com:443") {
            addr = s.listener.addr().string()
        }
        return dialer.dial_context(ctx, network, addr)
    }
    s.listener = tls::new_listener(s.listener, s.tls)
    s.url = "https://" + s.listener.addr().string()
    s.go_serve(s.listener)
}

function (mutable s: &Server).start_fake_net() {
    s.start_common(false)
    s.client_field = &http::Client {}
    let (tls_client_config, err) = s.init_tls()
    if err != nil {
        panic(fmt::sprintf("httptest: NewTestServer: %v", err))
    }
    let mutable tr = &http::Transport { tls_client_config: tls_client_config, force_attempt_http2: s.enable_http2 }
    s.client_field.transport = tr
    s.fake_listener = nettest::new_listener()
    s.fake_tls_listener = nettest::new_listener()
    tr.tls_client_config.insecure_skip_verify = true
    tr.dial_context = function(ctx: context::Context, network: string, address: string) -> (net::Conn, Error) {
        return (s.fake_listener.new_conn(), nil)
    }
    tr.dial_tls_context = function(ctx: context::Context, network: string, address: string) -> (net::Conn, Error) {
        return (tls::client(s.fake_tls_listener.new_conn(), tr.tls_client_config), nil)
    }
    s.url = "http://example.com"
    s.go_serve(s.fake_listener)
    s.go_serve(tls::new_listener(s.fake_tls_listener, s.tls))
}

// new_tls_server starts and returns a new `Server` using TLS and listening on a
// local network loopback interface.
// This is equivalent to calling `new_unstarted_server` followed by `Server.start_tls`.
// The caller should call `Server.close` when finished, to shut it down.
// Most users should use `new_test_server` instead.
// See the `Server` documentation for details.
export function new_tls_server(handler: http::Handler) -> &Server {
    let mutable ts = new_unstarted_server(handler)
    ts.start_tls()
    return ts
}

interface CloseIdleTransport {
    function close_idle_connections()
}

// Server.close shuts down the server and blocks until all outstanding
// requests on this server have completed.
export function (mutable s: &Server).close() {
    s.mu.lock()
    if not s.closed {
        s.closed = true
        if s.listener != nil {
            s.listener.close()
        }
        if s.fake_listener != nil {
            s.fake_listener.close()
            s.fake_tls_listener.close()
        }
        s.config.set_keep_alives_enabled(false)
        for (c, st) in s.conns {
            if st == http::STATE_IDLE or st == http::STATE_NEW {
                s.close_conn(c)
            }
        }
        let mutable t = time::after_func(5 * time::SECOND, s.log_close_hang_debug_info)
        defer t.stop()
    }
    s.mu.unlock()
    {
        let (t, ok) = try_as<CloseIdleTransport>(http::default_transport)
        if ok {
            t.close_idle_connections()
        }
    }
    if s.client_field != nil {
        {
            let (t, ok) = try_as<CloseIdleTransport>(s.client_field.transport)
            if ok {
                t.close_idle_connections()
            }
        }
    }
    s.wg.wait()
}

function (mutable s: &Server).log_close_hang_debug_info() {
    s.mu.lock()
    defer s.mu.unlock()
    let mutable buf = strings::Builder {}
    buf.write_string("httptest.Server blocked in Close after 5 seconds, waiting for connections:\n")
    for (c, st) in s.conns {
        fmt::fprintf(&buf, "  %T %p %v in state %v\n", c, c, c.remote_addr(), st)
    }
    log::print(buf.string())
}

// Server.close_client_connections closes any open HTTP connections to the test Server.
export function (mutable s: &Server).close_client_connections() {
    s.mu.lock()
    let nconn = s.conns.length()
    let ch = Channel<struct {}>::new(nconn)
    for c in s.conns.keys() {
        concurrently { s.close_conn_chan(c, ch) }
    }
    s.mu.unlock()
    let mutable timer = time::new_timer(5 * time::SECOND)
    defer timer.stop()
    {
        let mutable i = 0
        while i < nconn {
            wait race {
                ch.receive() => {
                }
                timer.c.receive() => {
                    return
                }
            }
            i += 1
        }
    }
}

// Server.certificate returns the certificate used by the server, or nil if
// the server doesn't use TLS.
export function (s: &Server).certificate() -> &x509::Certificate {
    return s.certificate_field
}

// Server.client returns an HTTP client configured for making requests to the server.
// It is configured to trust the server's TLS test certificate and will
// close its idle connections on `Server.close`.
export function (mutable s: &Server).client() -> &http::Client {
    if s.t != nil {
        s.start_once.do(s.start_fake_net)
    }
    return s.client_field
}

function (mutable s: &Server).go_serve(li: net::Listener) {
    s.wg.add(1)
    concurrently { function() {
        defer s.wg.done()
        s.config.serve(li)
    }() }
}

// Server.wrap installs the connection state-tracking hook to know which
// connections are idle.
function (mutable s: &Server).wrap() {
    let old_hook = s.config.conn_state
    s.config.conn_state = function(c: net::Conn, cs: http::ConnState) {
        s.mu.lock()
        defer s.mu.unlock()
        when cs is {
            http::STATE_NEW => {
                {
                    let (_, exists) = s.conns[c]
                    if exists {
                        panic("invalid state transition")
                    }
                }
                if s.conns == nil {
                    s.conns = ({net::Conn: http::ConnState})::new()
                }
                s.wg.add(1)
                s.conns[c] = cs
                if s.closed {
                    s.close_conn(c)
                }
            }
            http::STATE_ACTIVE => {
                {
                    let (old_state, ok) = s.conns[c]
                    if ok {
                        if old_state != http::STATE_NEW and old_state != http::STATE_IDLE {
                            panic("invalid state transition")
                        }
                        s.conns[c] = cs
                    }
                }
            }
            http::STATE_IDLE => {
                {
                    let (old_state, ok) = s.conns[c]
                    if ok {
                        if old_state != http::STATE_ACTIVE {
                            panic("invalid state transition")
                        }
                        s.conns[c] = cs
                    }
                }
                if s.closed {
                    s.close_conn(c)
                }
            }
            http::STATE_HIJACKED | http::STATE_CLOSED => {
                {
                    let (_, ok) = s.conns[c]
                    if ok {
                        s.conns.remove(c)
                        defer s.wg.done()
                    }
                }
            }
        }
        if old_hook != nil {
            old_hook(c, cs)
        }
    }
}

// Server.close_conn closes c.
// s.mu must be held.
function (mutable s: &Server).close_conn(c: net::Conn) {
    s.close_conn_chan(c, nil)
}

// Server.close_conn_chan is like closeConn, but takes an optional channel to receive a value
// when the task closing c is done.
function (s: &Server).close_conn_chan(c: net::Conn, done: Channel<struct {}>) {
    c.close()
    if done != nil {
        done.send(struct {})
    }
}
