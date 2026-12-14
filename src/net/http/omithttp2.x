// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build nethttpomithttp2

// Translated from go1.27.5 src/net/http/omithttp2.go
module http

import context
import errors
import net

function init() {
    omit_bundled_http2 = true
}

const NO_HTTP2 = "no bundled HTTP/2"

function (s: &Server).configure_http2() {
}

function (s: &Server).set_http2_config(conf: Http2ExternalServerConfig) {
}

function (s: &Server).serve_http2_conn(ctx: context::Context, nc: net::Conn, h: Handler, saw_client_preface: boolean, upgrade_req: &Request, settings: [byte]) {
}

function (t: &Transport).configure_http2(protocols: Protocols) {
}

function (t: &Transport).http2_add_conn(scheme: string, authority: string, nc: net::Conn) -> (RoundTripper, Error) {
    return (nil, errors::err_unsupported)
}

function (t: &Transport).http2_external_dial(ctx: context::Context, cm: ConnectMethod) -> (RoundTripper, Error) {
    return (nil, errors::err_unsupported)
}

function (t: &Transport).http2_new_client_conn(nc: net::Conn, internal_state_hook: () -> unit) -> (RoundTripper, Error) {
    return (nil, errors::err_unsupported)
}

function (t: &Transport).http2_new_client_conn_from_context(ctx: context::Context) -> (&ClientConn, Error) {
    return (nil, errors::err_unsupported)
}

struct Http2Server {}

interface Http2ExternalServerConfig {
    private function unimplementable()
}

struct Http2Transport {}

interface Http2ExternalTransportConfig {
    function external_round_trip() -> boolean
    function round_trip(_: &Request) -> (&Response, Error)
    function registered(_: &Transport)
    private function unimplementable()
}

export function (&Http2Transport).close_idle_connections() {
}

export function (&Http2Transport).idle_conn_strs_for_testing() -> [string] {
    return nil
}

struct Http2RoundTripper {}

export function (Http2RoundTripper).round_trip(_: &Request) -> (&Response, Error) {
    panic(NO_HTTP2)
}
