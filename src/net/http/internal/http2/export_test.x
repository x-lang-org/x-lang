// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/export_test.go
module http2

import context
import fmt
import net
import net.textproto
import sync
import testing
import time
import net.http.internal.httpcommon
import "golang.org/x/net/http2/hpack"

function init() {
    in_tests = true
}

export const DEFAULT_MAX_READ_FRAME_SIZE = DEFAULT_MAX_READ_FRAME_SIZE_inner

export const DEFAULT_MAX_STREAMS = DEFAULT_MAX_STREAMS_inner

export const INFLOW_MIN_REFRESH = INFLOW_MIN_REFRESH_inner

export const INITIAL_HEADER_TABLE_SIZE = INITIAL_HEADER_TABLE_SIZE_inner

export const INITIAL_MAX_CONCURRENT_STREAMS = INITIAL_MAX_CONCURRENT_STREAMS_inner

export const INITIAL_WINDOW_SIZE = INITIAL_WINDOW_SIZE_inner

export const MAX_FRAME_SIZE = MAX_FRAME_SIZE_inner

export const MAX_QUEUED_CONTROL_FRAMES = MAX_QUEUED_CONTROL_FRAMES_inner

export const MIN_MAX_FRAME_SIZE = MIN_MAX_FRAME_SIZE_inner

export alias ServerConn = ServerConn_inner

export alias Stream = Stream_inner

export alias StreamState = StreamState_inner

export alias PseudoHeaderError = PseudoHeaderError_inner

export alias HeaderFieldNameError = HeaderFieldNameError_inner

export alias HeaderFieldValueError = HeaderFieldValueError_inner

export const STATE_IDLE = STATE_IDLE_inner

export const STATE_OPEN = STATE_OPEN_inner

export const STATE_HALF_CLOSED_LOCAL = STATE_HALF_CLOSED_LOCAL_inner

export const STATE_HALF_CLOSED_REMOTE = STATE_HALF_CLOSED_REMOTE_inner

export const STATE_CLOSED = STATE_CLOSED_inner

export let err_client_conn_force_closed = err_client_conn_force_closed_inner

export let err_client_conn_not_established = err_client_conn_not_established_inner

export let err_client_conn_unusable = err_client_conn_unusable_inner

export let err_extended_connect_not_supported = err_extended_connect_not_supported_inner

export let err_req_body_too_long = err_req_body_too_long_inner

export let err_request_header_list_size = err_request_header_list_size_inner

export let err_response_header_list_size = err_response_header_list_size_inner

export function (mutable s: &Server).test_serve_conn(c: net::Conn, opts: &ServeConnOpts, newf: (&ServerConn_inner) -> unit) {
    s.serve_conn_inner(c, opts, newf)
}

export function (mutable sc: &ServerConn_inner).test_flow_control_consumed() -> int32 {
    let mutable consumed: int32 = 0
    let conf = config_from_server(sc.hs)
    let donec = Channel<struct {}>::new()
    sc.send_serve_msg(function(sc: &ServerConn_inner) {
        defer donec.close()
        let initial = conf.max_receive_buffer_per_connection as int32
        let avail = sc.inflow.avail + sc.inflow.unsent
        consumed = initial - avail
    })
    donec.receive()
    return consumed
}

export function (sc: &ServerConn_inner).test_stream_exists(id: uint32) -> boolean {
    let ch = Channel<boolean>::new(1)
    sc.serve_msg_ch.send(function(_: integer) {
        ch.send(sc.streams[id] != nil)
    })
    return ch.receive()
}

export function (mutable sc: &ServerConn_inner).test_stream_state(id: uint32) -> StreamState_inner {
    let ch = Channel<StreamState_inner>::new(1)
    sc.serve_msg_ch.send(function(_: integer) {
        let (state, _) = sc.state(id)
        ch.send(state)
    })
    return ch.receive()
}

export function (mutable sc: &ServerConn_inner).start_graceful_shutdown() {
    sc.start_graceful_shutdown_inner()
}

export function (sc: &ServerConn_inner).test_hpack_encoder() -> &hpack::Encoder {
    return sc.hpack_encoder
}

export function (mutable sc: &ServerConn_inner).test_framer_max_header_string_len() -> integer {
    return sc.framer_field.max_header_string_len()
}

export function (mutable t: &Transport).dial_client_conn(ctx: context::Context, addr: string, single_use: boolean) -> (&ClientConn, Error) {
    return t.dial_client_conn_inner(ctx, addr, single_use)
}

export function (mutable t: &Transport).test_new_client_conn(c: net::Conn, single_use: boolean, internal_state_hook: () -> unit) -> (&ClientConn, Error) {
    return t.new_client_conn_inner(c, single_use, internal_state_hook)
}

export function (mutable t: &Transport).test_set_new_client_conn_hook(f: (&ClientConn) -> unit) {
    t.transport_test_hooks = &TransportTestHooks { newclientconn: f }
}

export function (cc: &ClientConn).test_net_conn() -> net::Conn {
    return cc.tconn
}

export function (mutable cc: &ClientConn).test_set_net_conn(c: net::Conn) {
    cc.tconn = c
}

export function (mutable cc: &ClientConn).test_round_trip(req: &ClientRequest, f: (uint32) -> unit) -> (&ClientResponse, Error) {
    return cc.round_trip_inner(req, function(cs: &ClientStream) {
        f(cs.id)
    })
}

export function (cc: &ClientConn).test_hpack_encoder() -> &hpack::Encoder {
    return cc.henc
}

export function (mutable cc: &ClientConn).test_peer_max_header_table_size() -> uint32 {
    cc.mu.lock()
    defer cc.mu.unlock()
    return cc.peer_max_header_table_size
}

export function (mutable cc: &ClientConn).test_inflow_window(stream_id: uint32) -> (int32, Error) {
    cc.mu.lock()
    defer cc.mu.unlock()
    if stream_id == 0 {
        return (cc.inflow.avail + cc.inflow.unsent, nil)
    }
    let cs = cc.streams[stream_id]
    if cs == nil {
        return (-1, fmt::errorf("no stream with id %v", stream_id))
    }
    return (cs.inflow.avail + cs.inflow.unsent, nil)
}

export function (mutable fr: &Framer).test_set_debug_read_loggerf(f: (string, [any]) -> unit) {
    fr.log_reads = true
    fr.debug_read_loggerf = f
}

export function (mutable fr: &Framer).test_set_debug_write_loggerf(f: (string, [any]) -> unit) {
    fr.log_writes = true
    fr.debug_write_loggerf = f
}

export function summarize_frame(f: Frame) -> string {
    return summarize_frame_inner(f)
}

function init() {
    test_hook_on_panic_mu = &sync::Mutex {}
}

export function set_test_hook_on_panic(t: testing::TB, f: (&ServerConn_inner, any) -> boolean) {
    test_hook_on_panic_mu.lock()
    defer test_hook_on_panic_mu.unlock()
    let old = test_hook_on_panic
    test_hook_on_panic = f
    t.cleanup(function() {
        test_hook_on_panic_mu.lock()
        defer test_hook_on_panic_mu.unlock()
        test_hook_on_panic = old
    })
}

export function set_test_hook_got1xx(t: testing::TB, f: (integer, textproto::MIMEHeader) -> Error) {
    set_for_test(t, &got1xx_func_for_tests, f)
}

export function set_disable_extended_connect_protocol(t: testing::TB, v: boolean) {
    set_for_test(t, &disable_extended_connect_protocol, v)
}

export function log_frame_reads() -> boolean {
    return log_frame_reads_inner
}

export function log_frame_writes() -> boolean {
    return log_frame_writes_inner
}

export const GO_AWAY_TIMEOUT = 25 * time::MILLISECOND

function init() {
    go_away_timeout = GO_AWAY_TIMEOUT
}

export function encode_header_raw(t: testing::TB, headers: [string]...) -> [byte] {
    return encode_header_raw_inner(t, headers...)
}

export function new_priority_write_scheduler_rfc9218() -> WriteScheduler {
    return new_priority_write_scheduler_rfc9218_inner()
}

export function new_round_robin_write_scheduler() -> WriteScheduler {
    return new_round_robin_write_scheduler_inner()
}

export function disable_goroutine_tracking(t: testing::TB) {
    disable_debug_goroutines.store(true)
    t.cleanup(function() {
        disable_debug_goroutines.store(false)
    })
}

export function invalid_http1_looking_frame_header() -> FrameHeader {
    return invalid_http1_looking_frame_header_inner()
}

export function encode_request_headers(req: &ClientRequest, add_gzip_header: boolean, peer_max_header_list_size: uint64, headerf: (string, string) -> unit) -> (httpcommon::EncodeHeadersResult, Error) {
    return encode_request_headers_inner(req, add_gzip_header, peer_max_header_list_size, headerf)
}
