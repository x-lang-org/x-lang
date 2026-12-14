// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/rpc/client_test.go
module rpc

import errors
import fmt
import net
import strings
import testing

struct ShutdownCodec {
    responded: Channel<integer>,
    closed: boolean,
}

export function (c: &ShutdownCodec).write_request(_: &Request, _: any) -> Error {
    return nil
}

export function (c: &ShutdownCodec).read_response_body(_: any) -> Error {
    return nil
}

export function (c: &ShutdownCodec).read_response_header(_: &Response) -> Error {
    c.responded.send(1)
    return errors::new("shutdownCodec ReadResponseHeader")
}

export function (mutable c: &ShutdownCodec).close() -> Error {
    c.closed = true
    return nil
}

export function test_close_codec(mutable t: &testing::T) {
    let codec = &ShutdownCodec { responded: Channel<integer>::new() }
    let mutable client = new_client_with_codec(codec)
    codec.responded.receive()
    client.close()
    if not codec.closed {
        t.common.error("client.Close did not close codec")
    }
}

export struct R {
    msg: [byte],
}

export struct S {}

export function (s: &S).recv(nul: &struct {}, mutable reply: &R) -> Error {
    *reply = R { msg: "foo" as [byte] }
    return nil
}

export function test_gob_error(mutable t: &testing::T) {
    defer function() {
        let err = recover()
        if err == nil {
            t.common.fatal("no error")
        }
        if not strings::contains((assert_as<Error>(err)).error(), "reading body unexpected EOF") {
            t.common.fatal("expected `reading body unexpected EOF', got", err)
        }
    }()
    register(&S {})
    let (listen, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        panic(err)
    }
    concurrently { accept(listen) }
    let mutable client: &Client = nil
    (client, err) = dial("tcp", listen.addr().string())
    if err != nil {
        panic(err)
    }
    let mutable reply = Reply {}
    err = client.call("S.Recv", &struct {}, &reply)
    if err != nil {
        panic(err)
    }
    fmt::printf("%#v\n", reply)
    client.close()
    listen.close()
}
