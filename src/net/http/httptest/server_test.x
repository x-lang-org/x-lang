// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httptest/server_test.go
module httptest

import bufio
import internal.testenv
import io
import net
import net.http
import os
import regexp
import strings
import sync
import testing
import testing.synctest

type NewServerFunc = (&testing::T, http::Handler) -> &Server

let new_servers = {
    "NewServer": function(t: &testing::T, h: http::Handler) -> &Server {
        return new_server(h)
    },
    "NewTLSServer": function(t: &testing::T, h: http::Handler) -> &Server {
        return new_tls_server(h)
    },
    "NewServerManual": function(t: &testing::T, h: http::Handler) -> &Server {
        let mutable ts = &Server { listener: new_local_listener(), config: &http::Server { handler: h } }
        ts.start()
        return ts
    },
    "NewTLSServerManual": function(t: &testing::T, h: http::Handler) -> &Server {
        let mutable ts = &Server { listener: new_local_listener(), config: &http::Server { handler: h } }
        ts.start_tls()
        return ts
    },
    "NewTestServerMemory": function(t: &testing::T, h: http::Handler) -> &Server {
        return new_test_server(t, h)
    },
    "NewTestServerLoopback": function(t: &testing::T, h: http::Handler) -> &Server {
        let mutable ts = new_test_server(t, h)
        ts.start()
        return ts
    },
    "NewTestServerLoopbackTLS": function(t: &testing::T, h: http::Handler) -> &Server {
        let mutable ts = new_test_server(t, h)
        ts.start_tls()
        return ts
    },
}

export function test_server(mutable t: &testing::T) {
    for name in ["NewServer", "NewServerManual", "NewTestServerLoopback"] {
        t.run(name, function(mutable t: &testing::T) {
            let new_server = new_servers[name]
            t.run("Server", function(t: &testing::T) {
                test_server_inner(t, new_server)
            })
            t.run("GetAfterClose", function(t: &testing::T) {
                test_get_after_close(t, new_server)
            })
            t.run("ServerCloseBlocking", function(t: &testing::T) {
                test_server_close_blocking(t, new_server)
            })
            t.run("ServerCloseClientConnections", function(t: &testing::T) {
                test_server_close_client_connections(t, new_server)
            })
            t.run("ServerClientTransportType", function(t: &testing::T) {
                test_server_client_transport_type(t, new_server)
            })
        })
    }
    for name in ["NewTLSServer", "NewTLSServerManual", "NewTestServerMemory", "NewTestServerLoopbackTLS"] {
        t.run(name, function(mutable t: &testing::T) {
            let new_server = new_servers[name]
            t.run("ServerClient", function(t: &testing::T) {
                test_server_client(t, new_server)
            })
            t.run("TLSServerClientTransportType", function(t: &testing::T) {
                test_tls_server_client_transport_type(t, new_server)
            })
        })
    }
}

function test_server_inner(mutable t: &testing::T, new_server: NewServerFunc) {
    let mutable ts = new_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write("hello" as [byte])
    } as http::HandlerFunc)
    defer ts.close()
    let (res, mutable err) = http::get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        t.common.fatal(err)
    }
    if got as string != "hello" {
        t.common.errorf("got %q, want hello", got as string)
    }
}

// Issue 12781
function test_get_after_close(mutable t: &testing::T, new_server: NewServerFunc) {
    let mutable ts = new_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write("hello" as [byte])
    } as http::HandlerFunc)
    let (mutable res, mutable err) = http::get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        t.common.fatal(err)
    }
    if got as string != "hello" {
        t.common.fatalf("got %q, want hello", got as string)
    }
    ts.close()
    (res, err) = http::get(ts.url)
    if err == nil {
        let (body, _) = io::read_all(res.body)
        t.common.fatalf("Unexpected response after close: %v, %v, %s", res.status, res.header, body)
    }
}

function test_server_close_blocking(mutable t: &testing::T, new_server: NewServerFunc) {
    let mutable ts = new_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write("hello" as [byte])
    } as http::HandlerFunc)
    let dial = function() -> net::Conn {
        let (c, err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        return c
    }
    let cnew = dial()
    defer cnew.close()
    let cidle = dial()
    defer cidle.close()
    cidle.write("HEAD / HTTP/1.1\r\nHost: foo\r\n\r\n" as [byte])
    let (_, err) = http::read_response(bufio::new_reader(cidle), nil)
    if err != nil {
        t.common.fatal(err)
    }
    ts.close()
}

// Issue 14290
function test_server_close_client_connections(mutable t: &testing::T, new_server: NewServerFunc) {
    let mutable s: &Server = nil
    s = new_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        s.close_client_connections()
    } as http::HandlerFunc)
    defer s.close()
    let (res, err) = http::get(s.url)
    if err == nil {
        res.body.close()
        t.common.fatalf("Unexpected response: %#v", res)
    }
}

// Tests that the Server.Client method works and returns an http.Client that can hit
// NewTLSServer without cert warnings.
function test_server_client(mutable t: &testing::T, new_tls_server: NewServerFunc) {
    let mutable ts = new_tls_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write("hello" as [byte])
    } as http::HandlerFunc)
    defer ts.close()
    let mutable client = ts.client()
    let (res, mutable err) = client.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        t.common.fatal(err)
    }
    if got as string != "hello" {
        t.common.errorf("got %q, want hello", got as string)
    }
}

// Tests that the Server.Client.Transport interface is implemented
// by a *http.Transport.
function test_server_client_transport_type(mutable t: &testing::T, new_server: NewServerFunc) {
    let mutable ts = new_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    } as http::HandlerFunc)
    defer ts.close()
    let client = ts.client()
    {
        let (_, ok) = try_as<&http::Transport>(client.transport)
        if not ok {
            t.common.errorf("got %T, want *http.Transport", client.transport)
        }
    }
}

// Tests that the TLS Server.Client.Transport interface is implemented
// by a *http.Transport.
function test_tls_server_client_transport_type(mutable t: &testing::T, new_tls_server: NewServerFunc) {
    let mutable ts = new_tls_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    } as http::HandlerFunc)
    defer ts.close()
    let client = ts.client()
    {
        let (_, ok) = try_as<&http::Transport>(client.transport)
        if not ok {
            t.common.errorf("got %T, want *http.Transport", client.transport)
        }
    }
}

struct OnlyCloseListener {
    export listener: net::Listener,
}

export function (self_recv: OnlyCloseListener).accept() -> (net::Conn, Error) {
    return self_recv.listener.accept()
}

export function (self_recv: OnlyCloseListener).addr() -> net::Addr {
    return self_recv.listener.addr()
}

export function (OnlyCloseListener).close() -> Error {
    return nil
}

// Issue 19729: panic in Server.Close for values created directly
// without a constructor (so the unexported client field is nil).
export function test_server_zero_value_close(t: &testing::T) {
    let mutable ts = &Server { listener: OnlyCloseListener {}, config: &http::Server {} }
    ts.close()
}

// Issue 51799: test hijacking a connection and then closing it
// concurrently with closing the server.
export function test_close_hijacked_connection(mutable t: &testing::T) {
    let hijacked = Channel<net::Conn>::new()
    let mutable ts = new_server(function(w: http::ResponseWriter, r: &http::Request) {
        defer hijacked.close()
        let (hj, ok) = try_as<http::Hijacker>(w)
        if not ok {
            t.common.fatal("failed to hijack")
        }
        let (c, _, err) = hj.hijack()
        if err != nil {
            t.common.fatal(err)
        }
        hijacked.send(c)
    } as http::HandlerFunc)
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (req, mutable err) = http::new_request("GET", ts.url, nil)
        if err != nil {
            t.common.log(err)
        }
        let mutable c = http::Client {}
        let mutable resp: &http::Response = nil
        (resp, err) = c.do(req)
        if err != nil {
            t.common.log(err)
            return
        }
        resp.body.close()
    }() }
    wg.add(1)
    let conn = hijacked.receive()
    concurrently { function(conn: net::Conn) {
        defer wg.done()
        conn.close()
        ts.config.conn_state(conn, http::STATE_CLOSED)
    }(conn) }
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        ts.close()
    }() }
    wg.wait()
}

export function test_tls_server_with_http2(mutable t: &testing::T) {
    let modes: [struct { name: string, want_proto: string }] = [struct { name: string, want_proto: string } { name: "http1", want_proto: "HTTP/1.1" }, struct { name: string, want_proto: string } { name: "http2", want_proto: "HTTP/2.0" }]
    for tt in modes {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable cst = new_unstarted_server(function(w: http::ResponseWriter, r: &http::Request) {
                w.header().set("X-Proto", r.proto)
            } as http::HandlerFunc)
            when tt.name is {
                "http2" => {
                    cst.enable_http2 = true
                    cst.start_tls()
                }
                _ => {
                    cst.start()
                }
            }
            defer cst.close()
            let (res, err) = cst.client().get(cst.url)
            if err != nil {
                t.common.fatalf("Failed to make request: %v", err)
            }
            {
                let g = res.header.get("X-Proto")
                let w = tt.want_proto
                if g != w {
                    t.common.fatalf("X-Proto header mismatch:\n\tgot:  %q\n\twant: %q", g, w)
                }
            }
        })
    }
}

export function test_client_example_com(mutable t: &testing::T) {
    let modes: [struct { proto: string, host: string }] = [struct { proto: string, host: string } { proto: "http", host: "example.com" }, struct { proto: string, host: string } { proto: "http", host: "foo.example.com" }, struct { proto: string, host: string } { proto: "https", host: "example.com" }, struct { proto: string, host: string } { proto: "https", host: "foo.example.com" }]
    for tt in modes {
        t.run(tt.proto + " " + tt.host, function(mutable t: &testing::T) {
            let mutable cst = new_unstarted_server(function(w: http::ResponseWriter, r: &http::Request) {
                w.header().set("requested-hostname", r.host)
            } as http::HandlerFunc)
            when tt.proto is {
                "https" => {
                    cst.enable_http2 = true
                    cst.start_tls()
                }
                _ => {
                    cst.start()
                }
            }
            defer cst.close()
            let (res, err) = cst.client().get(tt.proto + "://" + tt.host)
            if err != nil {
                t.common.fatalf("Failed to make request: %v", err)
            }
            {
                let got = res.header.get("requested-hostname")
                let want = tt.host
                if got != want {
                    t.common.fatalf("Requested hostname mismatch\ngot: %q\nwant: %q", got, want)
                }
            }
        })
    }
}

export function test_server_in_memory_network(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        } as http::HandlerFunc)
        for u in [
            "http://example.tld/", "https://example.tld/", "https://go.dev/", "http://127.0.0.1/",
            "http://[::1]/", "https://127.0.0.1/"
        ] {
            let (resp, err) = ts.client().get(u)
            if err != nil {
                t.common.errorf("Get(%q): %v", u, err)
                continue
            }
            resp.body.close()
            if resp.status_code != 200 {
                t.common.errorf("Get(%q): Response.StatusCode = %v, want 200", u, resp.status_code)
            }
            {
                let got_tls = resp.tls != nil
                let want_tls = strings::has_prefix(u, "https://")
                if got_tls != want_tls {
                    t.common.errorf("Get(%q): TLS: %v; want %v", u, got_tls, want_tls)
                }
            }
        }
    })
}

export function test_server_nil_handler(mutable t: &testing::T) {
    let mutable ts = new_test_server(t, nil)
    let (resp, err) = ts.client().get("http://example.tld/")
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    resp.body.close()
    {
        let got = resp.status_code
        let want = 500
        if got != want {
            t.common.errorf("Response.StatusCode = %v, want %v", got, want)
        }
    }
}

export function test_server_panic_err_abort_handler(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
            panic(http::err_abort_handler)
        } as http::HandlerFunc)
        let (resp, err) = ts.client().get("http://example.com/")
        if err == nil {
            resp.body.close()
            t.common.errorf("request succeeded; want failure")
        }
    })
}

export function test_server_panic_fails_test(t: &testing::T) {
    run_test(t, function() {
        synctest::test(t, function(t: &testing::T) {
            let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
                panic("PANIC MESSAGE")
            } as http::HandlerFunc)
            ts.client().get("http://example.com/")
        })
    }, "--- FAIL: TestServerPanicFailsTest.*\n    .*: httptest: panic in server handler: PANIC MESSAGE\n")
}

function run_test(mutable t: &testing::T, f: () -> unit, pattern: string) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        f()
        return
    }
    t.common.helper()
    let mutable re = regexp::must_compile(pattern)
    testenv::must_have_exec(t)
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + regexp::quote_meta(t.common.name()) + "$", "-test.count=1")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    if not re.match(out) {
        t.common.errorf("got output:\n%s\nwant matching:\n%s", out, pattern)
    }
}
