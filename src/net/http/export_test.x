// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Bridge package to expose http internals to tests in the http_test
// package.

// Translated from go1.27.5 src/net/http/export_test.go
module http

import context
import fmt
import net
import net.url
import slices
import sync
import testing
import time

export let default_user_agent = DEFAULT_USER_AGENT

export let new_logging_conn = new_logging_conn_inner

export let export_referer_for_url = referer_for_url

export let export_server_new_conn = &Server::new_conn

export let export_close_write_and_wait = &Conn::close_write_and_wait

export let export_err_request_canceled = err_request_canceled

export let export_err_request_canceled_conn = err_request_canceled_conn

export let export_err_server_closed_idle = err_server_closed_idle

export let export_serve_file = serve_file_inner

export let export_scan_e_tag = scan_e_tag

export let export_should_copy_header_on_redirect = should_copy_header_on_redirect

export let export_write_status_line = write_status_line

export let export_is408_message = is408_message

export let max_post_close_read_time = MAX_POST_CLOSE_READ_TIME

export let protocol_set_http3 = protocol_set_http3_inner

export let max_write_wait_before_conn_reuse = &max_write_wait_before_conn_reuse_inner

function init() {
    test_hook_mu = &sync::Mutex {}
    test_hook_client_do_result = function(res: &Response, err: Error) {
        if err != nil {
            {
                let (_, ok) = try_as<&url::ErrorValue>(err)
                if not ok {
                    panic(fmt::sprintf("unexpected Client.Do error of type %T; want *url.Error", err))
                }
            }
        } else {
            if res == nil {
                panic("Client.Do returned nil, nil")
            }
            if res.body == nil {
                panic("Client.Do returned nil res.Body and no error")
            }
        }
    }
}

export function cond_skip_http2(t: testing::TB) {
    if omit_bundled_http2 {
        t.skip("skipping HTTP/2 test when nethttpomithttp2 build tag in use")
    }
}

export let set_enter_round_trip_hook = hook_setter(&test_hook_enter_round_trip)

export let set_round_trip_retried = hook_setter(&test_hook_round_trip_retried)

export function set_read_loop_before_next_read_hook(mutable f: () -> unit) {
    unnil_test_hook(&f)
    test_hook_read_loop_before_next_read = f
}

// set_pending_dial_hooks sets the hooks that run before and after handling
// pending dials.
export function set_pending_dial_hooks(mutable before: () -> unit, mutable after: () -> unit) {
    unnil_test_hook(&before)
    unnil_test_hook(&after)
    (test_hook_pre_pending_dial, test_hook_post_pending_dial) = (before, after)
}

export function set_test_hook_server_serve(fn: (&Server, net::Listener) -> unit) {
    test_hook_server_serve = fn
}

export function set_test_hook_proxy_connect_timeout(mutable t: &testing::T, f: (context::Context, time::Duration) -> (context::Context, context::CancelFunc)) {
    let orig = test_hook_proxy_connect_timeout
    t.common.cleanup(function() {
        test_hook_proxy_connect_timeout = orig
    })
    test_hook_proxy_connect_timeout = f
}

export function new_test_timeout_handler(handler: Handler, ctx: context::Context) -> Handler {
    return &TimeoutHandler { handler: handler, test_context: ctx }
}

export function reset_cached_environment() {
    reset_proxy_config()
}

export function (mutable t: &Transport).num_pending_requests_for_testing() -> integer {
    t.req_mu.lock()
    defer t.req_mu.unlock()
    return t.req_canceler.length()
}

export function (mutable t: &Transport).idle_conn_keys_for_testing() -> [string] {
    let mutable keys: [string] = nil
    keys = ([string])::with_length(0)
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    for key in t.idle_conn.keys() {
        keys = keys.appending(key.string())
    }
    slices::sort(keys)
    return keys
}

export function (mutable t: &Transport).idle_conn_key_count_for_testing() -> integer {
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    return t.idle_conn.length()
}

export function (mutable t: &Transport).idle_conn_strs_for_testing() -> [string] {
    let mutable ret: [string] = nil
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    for conns in t.idle_conn.values() {
        for pc in conns {
            if pc.conn == nil {
                continue
            }
            ret = ret.appending(pc.conn.local_addr().string() + "/" + pc.conn.remote_addr().string())
        }
    }
    if t.h2_transport != nil {
        ret = ret.extend(t.h2_transport.idle_conn_strs_for_testing())
    }
    slices::sort(ret)
    return ret
}

export function (mutable t: &Transport).idle_conn_count_for_testing(scheme: string, addr: string) -> integer {
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    let key = ConnectMethodKey { proxy: "", scheme: scheme, addr: addr, only_h1: false }
    let cache_key = key.string()
    for (k, conns) in t.idle_conn {
        if k.string() == cache_key {
            return conns.length()
        }
    }
    return 0
}

export function (mutable t: &Transport).idle_conn_wait_map_size_for_testing() -> integer {
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    return t.idle_conn_wait.length()
}

export function (mutable t: &Transport).is_idle_for_testing() -> boolean {
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    return t.close_idle
}

export function (mutable t: &Transport).queue_for_idle_conn_for_testing() {
    t.queue_for_idle_conn(nil)
}

// Transport.put_idle_test_conn reports whether it was able to insert a fresh
// persistConn for scheme, addr into the idle connection pool.
export function (mutable t: &Transport).put_idle_test_conn(scheme: string, addr: string) -> boolean {
    let (c, _) = net::pipe()
    let key = ConnectMethodKey { proxy: "", scheme: scheme, addr: addr, only_h1: false }
    if t.max_conns_per_host > 0 {
        t.conns_per_host_mu.lock()
        if t.conns_per_host == nil {
            t.conns_per_host = ({ConnectMethodKey: integer})::new()
        }
        t.conns_per_host[key] += 1
        t.conns_per_host_mu.unlock()
    }
    return t.try_put_idle_conn(&PersistConn { t: t, conn: c, closech: Channel<struct {}>::new(), cache_key: key }) == nil
}

// Transport.put_idle_test_conn_h2 reports whether it was able to insert a fresh
// HTTP/2 persistConn for scheme, addr into the idle connection pool.
export function (mutable t: &Transport).put_idle_test_conn_h2(scheme: string, addr: string, alt: RoundTripper) -> boolean {
    let key = ConnectMethodKey { proxy: "", scheme: scheme, addr: addr, only_h1: false }
    if t.max_conns_per_host > 0 {
        t.conns_per_host_mu.lock()
        if t.conns_per_host == nil {
            t.conns_per_host = ({ConnectMethodKey: integer})::new()
        }
        t.conns_per_host[key] += 1
        t.conns_per_host_mu.unlock()
    }
    return t.try_put_idle_conn(&PersistConn { t: t, alt: alt, cache_key: key }) == nil
}

// All test hooks must be non-nil so they can be called directly,
// but the tests use nil to mean hook disabled.
function unnil_test_hook(mutable f: &() -> unit) {
    if *f == nil {
        *f = nop
    }
}

function hook_setter(mutable dst: &() -> unit) -> (() -> unit) -> unit {
    return function(mutable fn: () -> unit) {
        unnil_test_hook(&fn)
        *dst = fn
    }
}

export function (mutable s: &Server).export_all_conns_idle() -> boolean {
    s.mu.lock()
    defer s.mu.unlock()
    for c in s.active_conn.keys() {
        let (st, unix_sec) = c.get_state()
        if unix_sec == 0 or st != STATE_IDLE {
            return false
        }
    }
    return true
}

export function (mutable s: &Server).export_all_conns_by_state() -> {ConnState: integer} {
    let mutable states = ({ConnState: integer})::new()
    s.mu.lock()
    defer s.mu.unlock()
    for c in s.active_conn.keys() {
        let (st, _) = c.get_state()
        states[st] += 1
    }
    return states
}

export function (mutable r: &Request).with_t(t: &testing::T) -> &Request {
    return r.with_context(context::with_value(r.context(), TLogKey {}, t.common.logf))
}

export function (mutable r: &Request).export_is_replayable() -> boolean {
    return r.is_replayable()
}

// export_close_transport_conns_abruptly closes all idle connections from
// tr in an abrupt way, just reaching into the underlying Conns and
// closing them, without telling the Transport or its persistConns
// that it's doing so. This is to simulate the server closing connections
// on the Transport.
export function export_close_transport_conns_abruptly(mutable tr: &Transport) {
    tr.idle_mu.lock()
    for pcs in tr.idle_conn.values() {
        for pc in pcs {
            pc.conn.close()
        }
    }
    tr.idle_mu.unlock()
}

// response_writer_conn_for_testing returns w's underlying connection, if w
// is a regular *response ResponseWriter.
export function response_writer_conn_for_testing(w: ResponseWriter) -> (net::Conn, boolean) {
    {
        let (r, ok) = try_as<&Response_inner>(w)
        if ok {
            return (r.conn.rwc, true)
        }
    }
    return (nil, false)
}

function init() {
    rst_avoidance_delay = 1 * time::NANOSECOND
}

// set_rst_avoidance_delay sets how long we are willing to wait between calling
// CloseWrite on a connection and fully closing the connection.
export function set_rst_avoidance_delay(mutable t: &testing::T, d: time::Duration) {
    let prev_delay = rst_avoidance_delay
    t.common.cleanup(function() {
        rst_avoidance_delay = prev_delay
    })
    rst_avoidance_delay = d
}
