// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/http1_transport_test.go
module http_test

import bufio
import context
import errors
import internal.nettest
import net
import net.http
import slices
import sync
import testing
import testing.synctest

// test_http1_transport_test is an example of using http1TransportTest.
export function test_http1_transport_test(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable tt = new_http1_transport_test(t)
        let (sent_req, _) = http::new_request("GET", "http://example.tld/request/path", nil)
        let mutable rt = tt.round_trip(sent_req)
        if rt.done() {
            t.common.fatalf("RoundTrip unexpectedly returned before reading response")
        }
        let mutable dial = tt.want_dial("tcp", "example.tld:80")
        let mutable conn = dial.connect()
        let req = conn.read_request()
        {
            let got = req.url.path
            let want = sent_req.url.path
            if got != want {
                t.common.fatalf("read request path %q, want %q", got, want)
            }
        }
        conn.write_message("HTTP/1.1 200 OK", "Content-Length: 0", "")
        rt.want_status(200)
    })
}

// An http1TransportTest tests an HTTP/1 transport using a fake network.
// It must be used in a synctest bubble.
struct Http1TransportTest {
    t: &testing::T,
    tr: &http::Transport,
    dials_mu: sync::Mutex,
    dials: [&Http1TestDial],
}

function new_http1_transport_test(t: &testing::T) -> &Http1TransportTest {
    let mutable tt = &Http1TransportTest { t: t, tr: &http::Transport {} }
    tt.tr.dial_context = (tt as &Http1TransportTestDialer).dial_context
    return tt
}

function (tt: &Http1TransportTest).round_trip(req: &http::Request) -> &TestRoundTrip {
    return new_test_round_trip(tt.t, tt.tr, req)
}

function new_test_round_trip(mutable t: &testing::T, round_tripper: http::RoundTripper, mutable req: &http::Request) -> &TestRoundTrip {
    let (ctx, cancel) = context::with_cancel(req.context())
    req = req.with_context(ctx)
    let mutable rt = &TestRoundTrip { t: t, donec: Channel<struct {}>::new(), cancel: cancel }
    concurrently { function() {
        defer rt.donec.close()
        (rt.resp, rt.resp_err) = round_tripper.round_trip(req)
    }() }
    synctest::wait()
    t.common.cleanup(function() {
        if not rt.done() {
            return
        }
        let (res, _) = rt.result()
        if res != nil {
            res.body.close()
        }
    })
    return rt
}

function (mutable tt: &Http1TransportTest).new_client_conn(scheme: string, address: string) -> (&http::ClientConn, &Http1TestConn) {
    let mutable t = tt.t
    t.common.helper()
    let mutable client_conn: &http::ClientConn = nil
    let mutable err = errors::new("still running")
    concurrently { function() {
        (client_conn, err) = tt.tr.new_client_conn(t.common.context(), scheme, address)
    }() }
    synctest::wait()
    let mutable net_conn = tt.want_dial("tcp", address).connect()
    synctest::wait()
    if err != nil {
        t.common.fatalf("NewClientConn: %v (want success)", err)
    }
    t.common.cleanup(function() {
        net_conn.conn.close()
        client_conn.close()
    })
    return (client_conn, net_conn)
}

function (mutable tt: &Http1TransportTest).want_dial(network: string, address: string) -> &Http1TestDial {
    tt.t.common.helper()
    synctest::wait()
    tt.dials_mu.lock()
    defer tt.dials_mu.unlock()
    for (i, dial) in tt.dials {
        if dial.network == network and dial.address == address {
            tt.dials = slices::delete(tt.dials, i, i + 1)
            return dial
        }
    }
    if tt.dials.length() == 0 {
        tt.t.common.fatalf("want dial for %q, %q; got none", network, address)
    } else {
        tt.t.common.fatalf("want dial for %q, %q; got %q, %q", network, address, tt.dials[0].network, tt.dials[0].address)
    }
    return nil
}

struct ConnOrError {
    conn: net::Conn,
    err: Error,
}

struct Http1TestDial {
    t: &testing::T,
    network: string,
    address: string,
    resultc: Channel<ConnOrError>,
}

function (mutable dial: &Http1TestDial).connect() -> &Http1TestConn {
    let (cli_conn, mutable srv_conn) = nettest::new_conn_pair()
    dial.t.common.cleanup(function() {
        srv_conn.close()
    })
    dial.resultc.send(ConnOrError { conn: cli_conn })
    srv_conn.set_read_error(err_would_block)
    return &Http1TestConn { t: dial.t, conn: srv_conn, bufr: bufio::new_reader(srv_conn) }
}

type Http1TransportTestDialer = Http1TransportTest

function (mutable tt: &Http1TransportTestDialer).dial_context(ctx: context::Context, network: string, address: string) -> (net::Conn, Error) {
    let dial = &Http1TestDial { t: tt.t, network: network, address: address, resultc: Channel<ConnOrError>::new(1) }
    tt.dials_mu.lock()
    tt.dials = tt.dials.appending(dial)
    tt.dials_mu.unlock()
    wait race {
        let res = dial.resultc.receive() => {
            return (res.conn, res.err)
        }
        tt.t.common.context().done().receive() => {
            return (nil, errors::new("test ended"))
        }
    }
}

// TestRoundTrip manages a RoundTrip in progress.
struct TestRoundTrip {
    t: &testing::T,
    resp: &http::Response,
    resp_err: Error,
    donec: Channel<struct {}>,
    cancel: context::CancelFunc,
}

// TestRoundTrip.done reports whether RoundTrip has returned.
function (rt: &TestRoundTrip).done() -> boolean {
    synctest::wait()
    wait race {
        rt.donec.receive() => {
            return true
        }
        _ => {
            return false
        }
    }
}

// TestRoundTrip.result returns the result of the RoundTrip.
function (rt: &TestRoundTrip).result() -> (&http::Response, Error) {
    let mutable t = rt.t
    t.common.helper()
    synctest::wait()
    wait race {
        rt.donec.receive() => {
        }
        _ => {
            t.common.fatalf("RoundTrip is not done; want it to be")
        }
    }
    return (rt.resp, rt.resp_err)
}

// TestRoundTrip.response returns the response of a successful RoundTrip.
// If the RoundTrip unexpectedly failed, it calls t.Fatal.
function (mutable rt: &TestRoundTrip).response() -> &http::Response {
    let mutable t = rt.t
    t.common.helper()
    let (resp, err) = rt.result()
    if err != nil {
        t.common.fatalf("RoundTrip returned unexpected error: %v", rt.resp_err)
    }
    if resp == nil {
        t.common.fatalf("RoundTrip returned nil *Response and nil error")
    }
    return resp
}

// TestRoundTrip.err returns the (possibly nil) error result of RoundTrip.
function (mutable rt: &TestRoundTrip).err() -> Error {
    let mutable t = rt.t
    t.common.helper()
    let (_, err) = rt.result()
    return err
}

// TestRoundTrip.want_status indicates the expected response StatusCode.
function (mutable rt: &TestRoundTrip).want_status(want: integer) {
    let mutable t = rt.t
    t.common.helper()
    {
        let got = rt.response().status_code
        if got != want {
            t.common.fatalf("got response status %v, want %v", got, want)
        }
    }
}
