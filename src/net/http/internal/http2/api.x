// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/api.go
module http2

import context
import crypto.tls
import errors
import io
import log
import mime.multipart
import net
import net.http.internal
import net.textproto
import net.url
import time

export let mutable no_body: io::ReadCloser = nil

export let mutable local_addr_context_key: any = nil

export let err_abort_handler = internal::err_abort_handler

export let err_body_not_allowed = internal::err_body_not_allowed

export let err_not_supported = errors::err_unsupported

export let err_skip_alt_protocol = internal::err_skip_alt_protocol

// A ClientRequest is a Request used by the HTTP/2 client (Transport).
export struct ClientRequest {
    export context: context::Context,
    export method: string,
    export url: &url::URL,
    export header: Header,
    export trailer: Header,
    export body: io::ReadCloser,
    export host: string,
    export get_body: () -> (io::ReadCloser, Error),
    export content_length: int64,
    export cancel: Channel<struct {}>,
    export close: boolean,
    export res_trailer: &Header,
    stream: ClientStream,
}

// ClientRequest.clone makes a shallow copy of ClientRequest.
// Clone is only used in shouldRetryRequest.
// We can drop it if we ever get rid of or rework that function.
export function (req: &ClientRequest).clone() -> &ClientRequest {
    return &ClientRequest {
        context: req.context,
        method: req.method,
        url: req.url,
        header: req.header,
        trailer: req.trailer,
        body: req.body,
        host: req.host,
        get_body: req.get_body,
        content_length: req.content_length,
        cancel: req.cancel,
        close: req.close,
        res_trailer: req.res_trailer,
    }
}

// A ClientResponse is a Request used by the HTTP/2 client (Transport).
export struct ClientResponse {
    export status: string,
    export status_code: integer,
    export content_length: int64,
    export uncompressed: boolean,
    export header: Header,
    export trailer: Header,
    export body: io::ReadCloser,
    export tls: &tls::ConnectionState,
}

export alias Header = textproto::MIMEHeader

// TransportConfig is configuration from an http.Transport.
export interface TransportConfig {
    function max_header_list_size() -> int64
    function max_response_header_bytes() -> int64
    function disable_compression() -> boolean
    function disable_keep_alives() -> boolean
    function expect_continue_timeout() -> time::Duration
    function response_header_timeout() -> time::Duration
    function idle_conn_timeout() -> time::Duration
    function http2_config() -> Config
}

// ServerConfig is configuration from an http.Server.
export interface ServerConfig {
    function max_header_bytes() -> integer
    function max_header_value_count() -> integer
    function conn_state(_: net::Conn, _: ConnState)
    function do_keep_alives() -> boolean
    function write_timeout() -> time::Duration
    function send_ping_timeout() -> time::Duration
    function error_log() -> &log::Logger
    function read_timeout() -> time::Duration
    function http2_config() -> Config
    function disable_client_priority() -> boolean
    function idle_timeout() -> time::Duration
}

export interface Handler {
    function serve_http(_: &ResponseWriter, _: &ServerRequest)
}

export alias ResponseWriter = ResponseWriter_inner

export struct PushOptions {
    export method: string,
    export header: Header,
}

// A ServerRequest is a Request used by the HTTP/2 server.
export struct ServerRequest {
    export context: context::Context,
    export proto: string,
    export proto_major: integer,
    export proto_minor: integer,
    export method: string,
    export url: &url::URL,
    export header: Header,
    export trailer: Header,
    export body: io::ReadCloser,
    export host: string,
    export content_length: int64,
    export remote_addr: string,
    export request_uri: string,
    export tls: &tls::ConnectionState,
    export multipart_form: &multipart::Form,
}

// ConnState is identical to net/http.ConnState.
export type ConnState = integer

export const CONN_STATE_NEW: ConnState = 0

export const CONN_STATE_ACTIVE: ConnState = 1

export const CONN_STATE_IDLE: ConnState = 2

export const CONN_STATE_HIJACKED: ConnState = 3

export const CONN_STATE_CLOSED: ConnState = 4
