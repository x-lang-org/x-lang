// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// HTTP client implementation. See RFC 7230 through 7235.
//
// This is the low-level Transport implementation of RoundTripper.
// The high-level interface is in client.go.

// Translated from go1.27.5 src/net/http/transport.go
module http

import bufio
import compress.flate
import compress.gzip
import container.list
import context
import crypto.tls
import errors
import fmt
import internal.godebug
import io
import log
import maps
import net
import net.http.httptrace
import net.http.internal
import net.http.internal.ascii
import net.textproto
import net.url
import reflect
import strings
import sync
import sync.atomic
import time
import unsafe as _
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/http/httpproxy"
import mime.multipart

//go:linkname default_transport net/http.DefaultTransport
// default_transport is the default implementation of `Transport` and is
// used by `default_client`. It establishes network connections as needed
// and caches them for reuse by subsequent calls. It uses HTTP proxies
// as directed by the environment variables HTTP_PROXY, HTTPS_PROXY
// and NO_PROXY (or the lowercase versions thereof).
export let mutable default_transport: RoundTripper = &Transport {
    proxy: proxy_from_environment,
    dial_context: default_transport_dial_context(&net::Dialer { timeout: 30 * time::SECOND, keep_alive: 30 * time::SECOND }),
    force_attempt_http2: true,
    max_idle_conns: 100,
    idle_conn_timeout: 90 * time::SECOND,
    tls_handshake_timeout: 10 * time::SECOND,
    expect_continue_timeout: 1 * time::SECOND,
}

// DEFAULT_MAX_IDLE_CONNS_PER_HOST is the default value of `Transport`'s
// MaxIdleConnsPerHost.
export const DEFAULT_MAX_IDLE_CONNS_PER_HOST = 2

// Transport is an implementation of `RoundTripper` that supports HTTP,
// HTTPS, and HTTP proxies (for either HTTP or HTTPS with CONNECT).
// By default, Transport caches connections for future re-use.
// This may leave many open connections when accessing many hosts.
// This behavior can be managed using `Transport.close_idle_connections` method
// and the `Transport.max_idle_conns_per_host` and `Transport.disable_keep_alives` fields.
// Transports should be reused instead of created as needed.
// Transports are safe for concurrent use by multiple tasks.
// A Transport is a low-level primitive for making HTTP and HTTPS requests.
// For high-level functionality, such as cookies and redirects, see `Client`.
// Transport uses HTTP/1.1 for HTTP URLs and either HTTP/1.1 or HTTP/2
// for HTTPS URLs, depending on whether the server supports HTTP/2,
// and how the Transport is configured. The `default_transport` supports HTTP/2.
// To explicitly enable HTTP/2 on a transport, set `Transport.protocols`.
// Responses with status codes in the 1xx range are either handled
// automatically (100 expect-continue) or ignored. The one
// exception is HTTP status code 101 (Switching Protocols), which is
// considered a terminal status and returned by `Transport.round_trip`. To see the
// ignored 1xx responses, use the httptrace trace package's
// ClientTrace.Got1xxResponse.
// Transport only retries a request upon encountering a network error
// if the connection has already been used successfully and if the
// request is idempotent and either has no body or has its `Request.get_body`
// defined. HTTP requests are considered idempotent if they have HTTP methods
// GET, HEAD, OPTIONS, or TRACE; or if their `Header` map contains an
// "Idempotency-Key" or "X-Idempotency-Key" entry. If the idempotency key
// value is a zero-length slice, the request is treated as idempotent but the
// header is not sent on the wire.
export struct Transport {
    idle_mu: sync::Mutex,
    close_idle: boolean,
    idle_conn: {ConnectMethodKey: [&PersistConn]},
    idle_conn_wait: {ConnectMethodKey: WantConnQueue},
    idle_lru: ConnLRU,
    req_mu: sync::Mutex,
    req_canceler: {&Request: context::CancelCauseFunc},
    alt_mu: sync::Mutex,
    alt_proto: atomic::Value,
    conns_per_host_mu: sync::Mutex,
    conns_per_host: {ConnectMethodKey: integer},
    conns_per_host_wait: {ConnectMethodKey: WantConnQueue},
    dials_in_progress: WantConnQueue,
    export proxy: (&Request) -> (&url::URL, Error),
    export on_proxy_connect_response: (context::Context, &url::URL, &Request, &Response) -> Error,
    export dial_context: (context::Context, string, string) -> (net::Conn, Error),
    export dial: (string, string) -> (net::Conn, Error),
    export dial_tls_context: (context::Context, string, string) -> (net::Conn, Error),
    export dial_tls: (string, string) -> (net::Conn, Error),
    export tls_client_config: &tls::Config,
    export tls_handshake_timeout: time::Duration,
    export disable_keep_alives: boolean,
    export disable_compression: boolean,
    export max_idle_conns: integer,
    export max_idle_conns_per_host: integer,
    export max_conns_per_host: integer,
    export idle_conn_timeout: time::Duration,
    export response_header_timeout: time::Duration,
    export expect_continue_timeout: time::Duration,
    export tls_next_proto: {string: (string, &tls::Conn) -> RoundTripper},
    export proxy_connect_header: Header,
    export get_proxy_connect_header: (context::Context, &url::URL, string) -> (Header, Error),
    export max_response_header_bytes: int64,
    export write_buffer_size: integer,
    export read_buffer_size: integer,
    next_proto_once: sync::Once,
    close_idle_func: CloseIdleConnectionser,
    h2_transport: &Http2Transport,
    h2_config: Http2ExternalTransportConfig,
    h3_transport: DialClientConner,
    tls_next_proto_was_nil: boolean,
    export force_attempt_http2: boolean,
    export http2: &HTTP2Config,
    export protocols: &Protocols,
}

function (t: &Transport).write_buffer_size_inner() -> integer {
    if t.write_buffer_size > 0 {
        return t.write_buffer_size
    }
    return 4 << 10
}

function (t: &Transport).read_buffer_size_inner() -> integer {
    if t.read_buffer_size > 0 {
        return t.read_buffer_size
    }
    return 4 << 10
}

function (t: &Transport).max_header_response_size() -> int64 {
    if t.max_response_header_bytes > 0 {
        return t.max_response_header_bytes
    }
    return 10 << 20
}

// Transport.clone returns a deep copy of t's exported fields.
export function (mutable t: &Transport).clone() -> &Transport {
    t.next_proto_once.do(t.once_set_next_proto_defaults)
    let mutable t2 = &Transport {
        proxy: t.proxy,
        on_proxy_connect_response: t.on_proxy_connect_response,
        dial_context: t.dial_context,
        dial: t.dial,
        dial_tls: t.dial_tls,
        dial_tls_context: t.dial_tls_context,
        tls_handshake_timeout: t.tls_handshake_timeout,
        disable_keep_alives: t.disable_keep_alives,
        disable_compression: t.disable_compression,
        max_idle_conns: t.max_idle_conns,
        max_idle_conns_per_host: t.max_idle_conns_per_host,
        max_conns_per_host: t.max_conns_per_host,
        idle_conn_timeout: t.idle_conn_timeout,
        response_header_timeout: t.response_header_timeout,
        expect_continue_timeout: t.expect_continue_timeout,
        proxy_connect_header: t.proxy_connect_header.clone(),
        get_proxy_connect_header: t.get_proxy_connect_header,
        max_response_header_bytes: t.max_response_header_bytes,
        force_attempt_http2: t.force_attempt_http2,
        write_buffer_size: t.write_buffer_size,
        read_buffer_size: t.read_buffer_size,
    }
    if t.tls_client_config != nil {
        t2.tls_client_config = t.tls_client_config.clone()
    }
    if t.http2 != nil {
        t2.http2 = &HTTP2Config {}
        *t2.http2 = *t.http2
    }
    if t.protocols != nil {
        t2.protocols = &Protocols {}
        *t2.protocols = *t.protocols
    }
    if not t.tls_next_proto_was_nil {
        let mutable npm = maps::clone(t.tls_next_proto)
        if npm == nil {
            npm = ({string: (string, &tls::Conn) -> RoundTripper})::new()
        }
        t2.tls_next_proto = npm
    }
    return t2
}

interface DialClientConner {
    function dial_client_conn(ctx: context::Context, address: string, proxy: &url::URL, internal_state_hook: () -> unit) -> (RoundTripper, Error)
}

interface CloseIdleConnectionser {
    function close_idle_connections()
}

function (t: &Transport).has_custom_tls_dialer() -> boolean {
    return t.dial_tls != nil or t.dial_tls_context != nil
}

let mutable http2client = godebug::new("http2client")

// Transport.once_set_next_proto_defaults initializes TLSNextProto.
// It must be called via t.nextProtoOnce.Do.
function (mutable t: &Transport).once_set_next_proto_defaults() {
    t.tls_next_proto_was_nil = t.tls_next_proto == nil
    if http2client.value() == "0" {
        http2client.inc_non_default()
        return
    }
    let (alt_proto, _) = try_as<{string: RoundTripper}>(t.alt_proto.load())
    {
        let rv = reflect::value_of(alt_proto["https"])
        if rv.is_valid() and rv.type().kind() == reflect::STRUCT and rv.type().num_field() == 1 {
            {
                let v = rv.field(0)
                if v.can_interface() {
                    {
                        let (h2i, ok) = try_as<CloseIdleConnectionser>(v.interface())
                        if ok {
                            t.close_idle_func = h2i
                            return
                        }
                    }
                }
            }
        }
    }
    {
        let (_, ok) = t.tls_next_proto["h2"]
        if ok {
            return
        }
    }
    let protocols = t.protocols_inner()
    if not protocols.http2() and not protocols.unencrypted_http2() {
        return
    }
    if omit_bundled_http2 {
        return
    }
    t.configure_http2(protocols)
}

function (mutable t: &Transport).protocols_inner() -> Protocols {
    if t.protocols != nil {
        return *t.protocols
    }
    let mutable p = Protocols {}
    p.set_http1(true)
    when {
        t.tls_next_proto != nil => {
            if t.tls_next_proto["h2"] != nil {
                p.set_http2(true)
            }
        }
        not t.force_attempt_http2 and (t.tls_client_config != nil or t.dial != nil or t.dial_context != nil or t.has_custom_tls_dialer()) => {
        }
        http2client.value() == "0" => {
        }
        _ => {
            p.set_http2(true)
        }
    }
    return p
}

//go:linkname proxy_from_environment net/http.ProxyFromEnvironment
// proxy_from_environment returns the URL of the proxy to use for a
// given request, as indicated by the environment variables
// HTTP_PROXY, HTTPS_PROXY and NO_PROXY (or the lowercase versions
// thereof). Requests use the proxy from the environment variable
// matching their scheme, unless excluded by NO_PROXY.
// The environment values may be either a complete URL or a
// "host[:port]", in which case the "http" scheme is assumed.
// An error is returned if the value is a different form.
// A nil URL and nil error are returned if no proxy is defined in the
// environment, or a proxy should not be used for the given request,
// as defined by NO_PROXY.
// As a special case, if req.URL.Host is "localhost" (with or without
// a port number), then a nil URL and nil error will be returned.
export function proxy_from_environment(req: &Request) -> (&url::URL, Error) {
    return env_proxy_func()(req.url)
}

//go:linkname proxy_url net/http.ProxyURL
// proxy_url returns a proxy function (for use in a `Transport`)
// that always returns the same URL.
export function proxy_url(fixed_url: &url::URL) -> (&Request) -> (&url::URL, Error) {
    return function(_: &Request) -> (&url::URL, Error) {
        return (fixed_url, nil)
    }
}

// TransportRequest is a wrapper around a *Request that adds
// optional extra headers to write and stores any error to return
// from roundTrip.
struct TransportRequest {
    export request: &Request,
    extra: Header,
    trace: &httptrace::ClientTrace,
    ctx: context::Context,
    cancel: context::CancelCauseFunc,
    mu: sync::Mutex,
    err: Error,
}

export function (self_recv: TransportRequest).add_cookie(c: &Cookie) {
    self_recv.request.add_cookie(c)
}

export function (self_recv: TransportRequest).basic_auth() -> (string, string, boolean) {
    return self_recv.request.basic_auth()
}

export function (self_recv: TransportRequest).clone(ctx: context::Context) -> &Request {
    return self_recv.request.clone(ctx)
}

export function (self_recv: TransportRequest).context() -> context::Context {
    return self_recv.request.context()
}

export function (self_recv: TransportRequest).cookie(name: string) -> (&Cookie, Error) {
    return self_recv.request.cookie(name)
}

export function (self_recv: TransportRequest).cookies() -> [&Cookie] {
    return self_recv.request.cookies()
}

export function (self_recv: TransportRequest).cookies_named(name: string) -> [&Cookie] {
    return self_recv.request.cookies_named(name)
}

export function (self_recv: TransportRequest).form_file(key: string) -> (multipart::File, &multipart::FileHeader, Error) {
    return self_recv.request.form_file(key)
}

export function (self_recv: TransportRequest).form_value(key: string) -> string {
    return self_recv.request.form_value(key)
}

export function (self_recv: TransportRequest).multipart_reader() -> (&multipart::Reader, Error) {
    return self_recv.request.multipart_reader()
}

export function (self_recv: TransportRequest).parse_form() -> Error {
    return self_recv.request.parse_form()
}

export function (self_recv: TransportRequest).parse_multipart_form(max_memory: int64) -> Error {
    return self_recv.request.parse_multipart_form(max_memory)
}

export function (self_recv: TransportRequest).path_value(name: string) -> string {
    return self_recv.request.path_value(name)
}

export function (self_recv: TransportRequest).post_form_value(key: string) -> string {
    return self_recv.request.post_form_value(key)
}

export function (self_recv: TransportRequest).proto_at_least(major: integer, minor: integer) -> boolean {
    return self_recv.request.proto_at_least(major, minor)
}

export function (self_recv: TransportRequest).referer() -> string {
    return self_recv.request.referer()
}

export function (self_recv: TransportRequest).set_basic_auth(username: string, password: string) {
    self_recv.request.set_basic_auth(username, password)
}

export function (self_recv: TransportRequest).set_path_value(name: string, value: string) {
    self_recv.request.set_path_value(name, value)
}

export function (self_recv: TransportRequest).user_agent() -> string {
    return self_recv.request.user_agent()
}

export function (self_recv: TransportRequest).with_context(ctx: context::Context) -> &Request {
    return self_recv.request.with_context(ctx)
}

export function (self_recv: TransportRequest).write(w: io::Writer) -> Error {
    return self_recv.request.write(w)
}

export function (self_recv: TransportRequest).write_proxy(w: io::Writer) -> Error {
    return self_recv.request.write_proxy(w)
}

function (self_recv: TransportRequest).close_body() -> Error {
    return self_recv.request.close_body()
}

function (self_recv: TransportRequest).expects_continue() -> boolean {
    return self_recv.request.expects_continue()
}

function (self_recv: TransportRequest).is_h2_upgrade() -> boolean {
    return self_recv.request.is_h2_upgrade()
}

function (self_recv: TransportRequest).is_replayable() -> boolean {
    return self_recv.request.is_replayable()
}

function (self_recv: TransportRequest).multipart_reader_inner(allow_mixed: boolean) -> (&multipart::Reader, Error) {
    return self_recv.request.multipart_reader_inner(allow_mixed)
}

function (self_recv: TransportRequest).outgoing_length() -> int64 {
    return self_recv.request.outgoing_length()
}

function (self_recv: TransportRequest).pat_index(name: string) -> integer {
    return self_recv.request.pat_index(name)
}

function (self_recv: TransportRequest).requires_http1() -> boolean {
    return self_recv.request.requires_http1()
}

function (self_recv: TransportRequest).wants_close() -> boolean {
    return self_recv.request.wants_close()
}

function (self_recv: TransportRequest).wants_http10_keep_alive() -> boolean {
    return self_recv.request.wants_http10_keep_alive()
}

function (self_recv: TransportRequest).write_inner(w: io::Writer, using_proxy: boolean, extra_headers: Header, wait_for_continue: () -> boolean) -> Error {
    return self_recv.request.write_inner(w, using_proxy, extra_headers, wait_for_continue)
}

function (mutable tr: &TransportRequest).extra_headers() -> Header {
    if tr.extra == nil {
        tr.extra = Header::new()
    }
    return tr.extra
}

function (mutable tr: &TransportRequest).set_error(err: Error) {
    tr.mu.lock()
    if tr.err == nil {
        tr.err = err
    }
    tr.mu.unlock()
}

// Transport.use_registered_protocol reports whether an alternate protocol (as registered
// with Transport.RegisterProtocol) should be respected for this request.
function (t: &Transport).use_registered_protocol(mutable req: &Request) -> boolean {
    if req.url.scheme == "https" and req.requires_http1() {
        return false
    }
    return true
}

// Transport.alternate_round_tripper returns the alternate RoundTripper to use
// for this request if the Request's URL scheme requires one,
// or nil for the normal case of using the Transport.
function (mutable t: &Transport).alternate_round_tripper(req: &Request) -> RoundTripper {
    if not t.use_registered_protocol(req) {
        return nil
    }
    if req.url.scheme == "https" and t.h2_config != nil and t.h2_config.external_round_trip() {
        return t.h2_config
    }
    let (alt_proto, _) = try_as<{string: RoundTripper}>(t.alt_proto.load())
    return alt_proto[req.url.scheme]
}

//go:linkname validate_headers net/http.validateHeaders
function validate_headers(hdrs: Header) -> string {
    for (k, vv) in hdrs {
        if not httpguts::valid_header_field_name(k) {
            return fmt::sprintf("field name %q", k)
        }
        for v in vv {
            if not httpguts::valid_header_field_value(v) {
                return fmt::sprintf("field value for %q", k)
            }
        }
    }
    return ""
}

// Transport.round_trip_inner implements a RoundTripper over HTTP.
function (mutable t: &Transport).round_trip_inner(mutable req: &Request) -> (&Response, Error) {
    let err: Error = nil
    t.next_proto_once.do(t.once_set_next_proto_defaults)
    let mutable ctx = req.context()
    let trace = httptrace::context_client_trace(ctx)
    if req.url == nil {
        req.close_body()
        return (nil, errors::new("http: nil Request.URL"))
    }
    if req.header == nil {
        req.close_body()
        return (nil, errors::new("http: nil Request.Header"))
    }
    let scheme = req.url.scheme
    let is_http = scheme == "http" or scheme == "https"
    if is_http {
        {
            let err = validate_headers(req.header)
            if err != "" {
                req.close_body()
                return (nil, fmt::errorf("net/http: invalid header %s", err))
            }
        }
        {
            let err = validate_headers(req.trailer)
            if err != "" {
                req.close_body()
                return (nil, fmt::errorf("net/http: invalid trailer %s", err))
            }
        }
    }
    let orig_req = req
    req = setup_rewind_body(req)
    {
        let alt_rt = t.alternate_round_tripper(req)
        if alt_rt != nil {
            {
                let (resp, err) = alt_rt.round_trip(req)
                if err != err_skip_alt_protocol {
                    return (resp, err)
                }
            }
            let mutable err: Error = nil
            (req, err) = rewind_body(req)
            if err != nil {
                return (nil, err)
            }
        }
    }
    if not is_http {
        req.close_body()
        return (nil, bad_string_error("unsupported protocol scheme", scheme))
    }
    if req.method != "" and not valid_method(req.method) {
        req.close_body()
        return (nil, fmt::errorf("net/http: invalid method %q", req.method))
    }
    if req.url.host == "" {
        req.close_body()
        return (nil, errors::new("http: no Host in request URL"))
    }
    let mutable cancel: context::CancelCauseFunc = nil
    (ctx, cancel) = context::with_cancel_cause(req.context())
    if orig_req.cancel != nil {
        concurrently { await_legacy_cancel(ctx, cancel, orig_req) }
    }
    cancel = t.prepare_transport_cancel(orig_req, cancel)
    defer function() {
        if err != nil {
            cancel(err)
        }
    }()
    loop {
        wait race {
            ctx.done().receive() => {
                req.close_body()
                return (nil, context::cause(ctx))
            }
            _ => {
            }
        }
        let treq = &TransportRequest { request: req, trace: trace, ctx: ctx, cancel: cancel }
        let (cm, mutable err) = t.connect_method_for_request(treq)
        if err != nil {
            req.close_body()
            return (nil, err)
        }
        let mutable pconn: &PersistConn = nil
        (pconn, err) = t.get_conn(treq, cm)
        if err != nil {
            req.close_body()
            return (nil, err)
        }
        let mutable resp: &Response = nil
        if pconn.alt != nil {
            (resp, err) = pconn.alt.round_trip(req)
        } else {
            (resp, err) = pconn.round_trip(treq)
        }
        if err == nil {
            if pconn.alt != nil {
                cancel(err_request_done)
            }
            resp.request = orig_req
            return (resp, nil)
        }
        if http2is_no_cached_conn_error(err) {
            if t.remove_idle_conn(pconn) {
                t.dec_conns_per_host(pconn.cache_key)
            }
        } else if not pconn.should_retry_request(req, err) {
            {
                let (e, ok) = try_as<NothingWrittenError>(err)
                if ok {
                    err = e.error_field
                }
            }
            {
                let (e, ok) = try_as<TransportReadFromServerError>(err)
                if ok {
                    err = e.err
                }
            }
            {
                let (mutable b, ok) = try_as<&ReadTrackingBody>(req.body)
                if ok and not b.did_close.load() {
                    req.close_body()
                }
            }
            return (nil, err)
        }
        test_hook_round_trip_retried()
        (req, err) = rewind_body(req)
        if err != nil {
            return (nil, err)
        }
    }
}

//go:linkname http2is_no_cached_conn_error net/http.http2isNoCachedConnError
function http2is_no_cached_conn_error(err: Error) -> boolean {
    let (_, ok) = try_as<interface { function is_http2_no_cached_conn_error() }>(err)
    return ok
}

//go:linkname await_legacy_cancel net/http.awaitLegacyCancel
function await_legacy_cancel(ctx: context::Context, cancel: context::CancelCauseFunc, req: &Request) {
    wait race {
        req.cancel.receive() => {
            cancel(err_request_canceled)
        }
        ctx.done().receive() => {
        }
    }
}

//go:linkname err_cannot_rewind net/http.errCannotRewind
let err_cannot_rewind = errors::new("net/http: cannot rewind body after connection loss")

struct ReadTrackingBody {
    export read_closer: io::ReadCloser,
    did_read: boolean,
    did_close: atomic::Bool,
}

export function (mutable r: &ReadTrackingBody).read(data: [byte]) -> (integer, Error) {
    r.did_read = true
    return r.read_closer.read(data)
}

export function (mutable r: &ReadTrackingBody).close() -> Error {
    if not r.did_close.compare_and_swap(false, true) {
        return nil
    }
    return r.read_closer.close()
}

//go:linkname setup_rewind_body net/http.setupRewindBody
// setup_rewind_body returns a new request with a custom body wrapper
// that can report whether the body needs rewinding.
// This lets rewindBody avoid an error result when the request
// does not have GetBody but the body hasn't been read at all yet.
function setup_rewind_body(req: &Request) -> &Request {
    if req.body == nil or req.body == no_body {
        return req
    }
    let mutable new_req = *req
    new_req.body = &ReadTrackingBody { read_closer: req.body }
    return &new_req
}

//go:linkname rewind_body net/http.rewindBody
// rewind_body returns a new request with the body rewound.
// It returns req unmodified if the body does not need rewinding.
// rewindBody takes care of closing req.Body when appropriate
// (in all cases except when rewindBody returns req unmodified).
function rewind_body(mutable req: &Request) -> (&Request, Error) {
    let mutable err: Error = nil
    if req.body == nil or req.body == no_body or (not (assert_as<&ReadTrackingBody>(req.body)).did_read and not (assert_as<&ReadTrackingBody>(req.body)).did_close.load()) {
        return (req, nil)
    }
    if not (assert_as<&ReadTrackingBody>(req.body)).did_close.load() {
        req.close_body()
    }
    if req.get_body == nil {
        return (nil, err_cannot_rewind)
    }
    let mutable body: io::ReadCloser = nil
    (body, err) = req.get_body()
    if err != nil {
        return (nil, err)
    }
    let mutable new_req = *req
    new_req.body = &ReadTrackingBody { read_closer: body }
    return (&new_req, nil)
}

// PersistConn.should_retry_request reports whether we should retry sending a failed
// HTTP request on a new connection. The non-nil input error is the
// error from roundTrip.
function (mutable pc: &PersistConn).should_retry_request(mutable req: &Request, err: Error) -> boolean {
    if http2is_no_cached_conn_error(err) {
        return true
    }
    if err == err_missing_host {
        return false
    }
    if not pc.is_reused() {
        return false
    }
    {
        let (_, ok) = try_as<NothingWrittenError>(err)
        if ok {
            return req.outgoing_length() == 0 or req.get_body != nil
        }
    }
    if not req.is_replayable() {
        return false
    }
    {
        let (_, ok) = try_as<TransportReadFromServerError>(err)
        if ok {
            return true
        }
    }
    if err == err_server_closed_idle {
        return true
    }
    return false
}

//go:linkname err_skip_alt_protocol net/http.ErrSkipAltProtocol
// err_skip_alt_protocol is a sentinel error value defined by Transport.RegisterProtocol.
export let err_skip_alt_protocol = internal::err_skip_alt_protocol

// Transport.register_protocol registers a new protocol with scheme.
// The `Transport` will pass requests using the given scheme to rt.
// It is rt's responsibility to simulate HTTP request semantics.
// RegisterProtocol can be used by other packages to provide
// implementations of protocol schemes like "ftp" or "file".
// If rt.RoundTrip returns `err_skip_alt_protocol`, the Transport will
// handle the `Transport.round_trip` itself for that one request, as if the
// protocol were not registered.
export function (mutable t: &Transport).register_protocol(scheme: string, rt: RoundTripper) {
    {
        let err = t.register_protocol_inner(scheme, rt)
        if err != nil {
            panic(err)
        }
    }
}

function (mutable t: &Transport).register_protocol_inner(scheme: string, rt: RoundTripper) -> Error {
    t.alt_mu.lock()
    defer t.alt_mu.unlock()
    if scheme == "http/2" {
        if t.h2_config != nil {
            panic("http: HTTP/2 Transport already registered")
        }
        let mutable ok: boolean = false
        {
            (t.h2_config, ok) = try_as<Http2ExternalTransportConfig>(rt)
            if not ok {
                panic("http: HTTP/2 configuration does not implement ExternalTransportConfig")
            }
        }
        t.h2_config.registered(t)
    }
    if scheme == "http/3" {
        let mutable ok: boolean = false
        {
            (t.h3_transport, ok) = try_as<DialClientConner>(rt)
            if not ok {
                panic("http: HTTP/3 RoundTripper does not implement DialClientConn")
            }
        }
    }
    let (old_map, _) = try_as<{string: RoundTripper}>(t.alt_proto.load())
    {
        let (_, exists) = old_map[scheme]
        if exists {
            return errors::new("protocol " + scheme + " already registered")
        }
    }
    let mutable new_map = maps::clone(old_map)
    if new_map == nil {
        new_map = ({string: RoundTripper})::new()
    }
    new_map[scheme] = rt
    t.alt_proto.store(new_map)
    return nil
}

// Transport.close_idle_connections closes any connections which were previously
// connected from previous requests but are now sitting idle in
// a "keep-alive" state. It does not interrupt any connections currently
// in use.
export function (mutable t: &Transport).close_idle_connections() {
    t.next_proto_once.do(t.once_set_next_proto_defaults)
    t.idle_mu.lock()
    let m = t.idle_conn
    t.idle_conn = nil
    t.close_idle = true
    t.idle_lru = ConnLRU {}
    t.idle_mu.unlock()
    for conns in m.values() {
        for pconn in conns {
            pconn.close(err_close_idle_conns)
        }
    }
    t.conns_per_host_mu.lock()
    t.dials_in_progress.all(function(mutable w: &WantConn) {
        if w.cancel_ctx != nil and not w.waiting() {
            w.cancel_ctx()
        }
    })
    t.conns_per_host_mu.unlock()
    {
        let mutable tr2 = t.h2_transport
        if tr2 != nil {
            tr2.close_idle_connections()
        }
    }
    {
        let t2 = t.close_idle_func
        if t2 != nil {
            t2.close_idle_connections()
        }
    }
    {
        let (cc, ok) = try_as<CloseIdleConnectionser>(t.h3_transport)
        if ok {
            cc.close_idle_connections()
        }
    }
}

// Transport.prepare_transport_cancel sets up state to convert Transport.CancelRequest into context cancellation.
function (mutable t: &Transport).prepare_transport_cancel(req: &Request, orig_cancel: context::CancelCauseFunc) -> context::CancelCauseFunc {
    let cancel = function(err: Error) {
        orig_cancel(err)
        t.req_mu.lock()
        t.req_canceler.remove(req)
        t.req_mu.unlock()
    }
    t.req_mu.lock()
    if t.req_canceler == nil {
        t.req_canceler = ({&Request: context::CancelCauseFunc})::new()
    }
    t.req_canceler[req] = cancel
    t.req_mu.unlock()
    return cancel
}

// Transport.cancel_request cancels an in-flight request by closing its connection.
// CancelRequest should only be called after `Transport.round_trip` has returned.
// Deprecated: Use `Request.with_context` to create a request with a
// cancelable context instead. CancelRequest cannot cancel HTTP/2
// requests. This may become a no-op in a future release of Go.
export function (mutable t: &Transport).cancel_request(req: &Request) {
    t.req_mu.lock()
    let cancel = t.req_canceler[req]
    t.req_mu.unlock()
    if cancel != nil {
        cancel(err_request_canceled)
    }
}

//go:linkname env_proxy_once net/http.envProxyOnce
let mutable env_proxy_once: sync::Once

//go:linkname env_proxy_func_value net/http.envProxyFuncValue
let mutable env_proxy_func_value: (&url::URL) -> (&url::URL, Error)

//go:linkname env_proxy_func net/http.envProxyFunc
// env_proxy_func returns a function that reads the
// environment variable to determine the proxy address.
function env_proxy_func() -> (&url::URL) -> (&url::URL, Error) {
    env_proxy_once.do(function() {
        env_proxy_func_value = httpproxy::from_environment().proxy_func()
    })
    return env_proxy_func_value
}

//go:linkname reset_proxy_config net/http.resetProxyConfig
// reset_proxy_config is used by tests.
function reset_proxy_config() {
    env_proxy_once = sync::Once {}
    env_proxy_func_value = nil
}

function (t: &Transport).connect_method_for_request(mutable treq: &TransportRequest) -> (ConnectMethod, Error) {
    let mutable cm = ConnectMethod {}
    let mutable err: Error = nil
    cm.target_scheme = treq.request.url.scheme
    cm.target_addr = canonical_addr(treq.request.url)
    if t.proxy != nil {
        (cm.proxy_url, err) = t.proxy(treq.request)
    }
    cm.only_h1 = treq.request.requires_http1()
    return (cm, err)
}

// ConnectMethod.proxy_auth returns the Proxy-Authorization header to set
// on requests, if applicable.
function (cm: &ConnectMethod).proxy_auth() -> string {
    if cm.proxy_url == nil {
        return ""
    }
    {
        let mutable u = cm.proxy_url.user
        if u != nil {
            let username = u.username()
            let (password, _) = u.password()
            return "Basic " + basic_auth(username, password)
        }
    }
    return ""
}

//go:linkname err_keep_alives_disabled net/http.errKeepAlivesDisabled
let err_keep_alives_disabled = errors::new("http: putIdleConn: keep alives disabled")

//go:linkname err_conn_broken net/http.errConnBroken
let err_conn_broken = errors::new("http: putIdleConn: connection is in bad state")

//go:linkname err_close_idle net/http.errCloseIdle
let err_close_idle = errors::new("http: putIdleConn: CloseIdleConnections was called")

//go:linkname err_too_many_idle net/http.errTooManyIdle
let err_too_many_idle = errors::new("http: putIdleConn: too many idle connections")

//go:linkname err_too_many_idle_host net/http.errTooManyIdleHost
let err_too_many_idle_host = errors::new("http: putIdleConn: too many idle connections for host")

//go:linkname err_close_idle_conns net/http.errCloseIdleConns
let err_close_idle_conns = errors::new("http: CloseIdleConnections called")

//go:linkname err_read_loop_exiting net/http.errReadLoopExiting
let err_read_loop_exiting = errors::new("http: persistConn.readLoop exiting")

//go:linkname err_idle_conn_timeout net/http.errIdleConnTimeout
let err_idle_conn_timeout = errors::new("http: idle connection timeout")

//go:linkname err_server_closed_idle net/http.errServerClosedIdle
// err_server_closed_idle is not seen by users for idempotent requests, but may be
// seen by a user if the server shuts down an idle connection and sends its FIN
// in flight with already-written POST body bytes from the client.
// See https://github.com/golang/go/issues/19943#issuecomment-355607646
let err_server_closed_idle = errors::new("http: server closed idle connection")

// TransportReadFromServerError is used by Transport.readLoop when the
// 1 byte peek read fails and we're actually anticipating a response.
// Usually this is just due to the inherent keep-alive shut down race,
// where the server closed the connection at the same time the client
// wrote. The underlying err field is usually io.EOF or some
// ECONNRESET sort of thing which varies by platform. But it might be
// the user's custom net.Conn.Read error too, so we carry it along for
// them to return from Transport.RoundTrip.
struct TransportReadFromServerError {
    err: Error,
}

export function (e: TransportReadFromServerError).unwrap() -> Error {
    return e.err
}

export function (e: TransportReadFromServerError).error() -> string {
    return fmt::sprintf("net/http: Transport failed to read from server: %v", e.err)
}

function (mutable t: &Transport).put_or_close_idle_conn(mutable pconn: &PersistConn) {
    {
        let err = t.try_put_idle_conn(pconn)
        if err != nil {
            pconn.close(err)
        }
    }
}

function (t: &Transport).max_idle_conns_per_host_inner() -> integer {
    {
        let v = t.max_idle_conns_per_host
        if v != 0 {
            return v
        }
    }
    return DEFAULT_MAX_IDLE_CONNS_PER_HOST
}

// Transport.try_put_idle_conn adds pconn to the list of idle persistent connections awaiting
// a new request.
// If pconn is no longer needed or not in a good state, tryPutIdleConn returns
// an error explaining why it wasn't registered.
// tryPutIdleConn does not close pconn. Use putOrCloseIdleConn instead for that.
function (mutable t: &Transport).try_put_idle_conn(mutable pconn: &PersistConn) -> Error {
    if t.disable_keep_alives or t.max_idle_conns_per_host < 0 {
        return err_keep_alives_disabled
    }
    if pconn.is_broken() {
        return err_conn_broken
    }
    pconn.mark_reused()
    if pconn.is_client_conn {
        defer pconn.internal_state_hook()
        pconn.mu.lock()
        defer pconn.mu.unlock()
        if not pconn.in_flight {
            panic("pconn is not in flight")
        }
        pconn.in_flight = false
        wait race {
            pconn.availch.send(struct {}) => {
            }
            _ => {
                panic("unable to make pconn available")
            }
        }
        return nil
    }
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    if pconn.alt != nil and t.idle_lru.m[pconn] != nil {
        return nil
    }
    let key = pconn.cache_key
    {
        let (mutable q, ok) = t.idle_conn_wait[key]
        if ok {
            let mutable done = false
            if pconn.alt == nil {
                while q.len() > 0 {
                    let mutable w = q.pop_front()
                    if w.try_deliver(pconn, nil, time::Time {}) {
                        done = true
                        break
                    }
                }
            } else {
                while q.len() > 0 {
                    let mutable w = q.pop_front()
                    w.try_deliver(pconn, nil, time::Time {})
                }
            }
            if q.len() == 0 {
                t.idle_conn_wait.remove(key)
            } else {
                t.idle_conn_wait[key] = q
            }
            if done {
                return nil
            }
        }
    }
    if t.close_idle {
        return err_close_idle
    }
    if t.idle_conn == nil {
        t.idle_conn = ({ConnectMethodKey: [&PersistConn]})::new()
    }
    let idles = t.idle_conn[key]
    if idles.length() >= t.max_idle_conns_per_host_inner() {
        return err_too_many_idle_host
    }
    for exist in idles {
        if exist == pconn {
            log::fatalf("dup idle pconn %p in freelist", pconn)
        }
    }
    t.idle_conn[key] = idles.appending(pconn)
    t.idle_lru.add(pconn)
    if t.max_idle_conns != 0 and t.idle_lru.len() > t.max_idle_conns {
        let mutable oldest = t.idle_lru.remove_oldest()
        oldest.close(err_too_many_idle)
        t.remove_idle_conn_locked(oldest)
    }
    if t.idle_conn_timeout > 0 and pconn.alt == nil {
        if pconn.idle_timer != nil {
            pconn.idle_timer.reset(t.idle_conn_timeout)
        } else {
            pconn.idle_timer = time::after_func(t.idle_conn_timeout, pconn.close_conn_if_still_idle)
        }
    }
    pconn.idle_at = time::now()
    return nil
}

// Transport.queue_for_idle_conn queues w to receive the next idle connection for w.cm.
// As an optimization hint to the caller, queueForIdleConn reports whether
// it successfully delivered an already-idle connection.
function (mutable t: &Transport).queue_for_idle_conn(mutable w: &WantConn) -> boolean {
    if t.disable_keep_alives {
        return false
    }
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    t.close_idle = false
    if w == nil {
        return false
    }
    let mutable old_time = time::Time {}
    if t.idle_conn_timeout > 0 {
        old_time = time::now().add(-t.idle_conn_timeout)
    }
    {
        let (mutable list, ok) = t.idle_conn[w.key]
        if ok {
            let mutable stop = false
            let mutable delivered = false
            while list.length() > 0 and not stop {
                let mutable pconn = list[list.length() - 1]
                let too_old = not old_time.is_zero() and pconn.idle_at.round(0).before(old_time)
                if too_old {
                    concurrently { pconn.close_conn_if_still_idle() }
                }
                if pconn.is_broken() or too_old {
                    list = list[..<list.length() - 1]
                    continue
                }
                delivered = w.try_deliver(pconn, nil, pconn.idle_at)
                if delivered {
                    if pconn.alt != nil {
                    } else {
                        t.idle_lru.remove(pconn)
                        list = list[..<list.length() - 1]
                    }
                }
                stop = true
            }
            if list.length() > 0 {
                t.idle_conn[w.key] = list
            } else {
                t.idle_conn.remove(w.key)
            }
            if stop {
                return delivered
            }
        }
    }
    if t.idle_conn_wait == nil {
        t.idle_conn_wait = ({ConnectMethodKey: WantConnQueue})::new()
    }
    let mutable q = t.idle_conn_wait[w.key]
    q.clean_front_not_waiting()
    q.push_back(w)
    t.idle_conn_wait[w.key] = q
    return false
}

// Transport.remove_idle_conn marks pconn as dead.
function (mutable t: &Transport).remove_idle_conn(pconn: &PersistConn) -> boolean {
    if pconn.is_client_conn {
        return true
    }
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    return t.remove_idle_conn_locked(pconn)
}

// t.idleMu must be held.
function (mutable t: &Transport).remove_idle_conn_locked(mutable pconn: &PersistConn) -> boolean {
    if pconn.idle_timer != nil {
        pconn.idle_timer.stop()
    }
    t.idle_lru.remove(pconn)
    let key = pconn.cache_key
    let pconns = t.idle_conn[key]
    let mutable removed: boolean = false
    when pconns.length() is {
        0 => {
        }
        1 => {
            if pconns[0] == pconn {
                t.idle_conn.remove(key)
                removed = true
            }
        }
        _ => {
            for (i, v) in pconns {
                if v != pconn {
                    continue
                }
                pconns[i..].copy_from(pconns[i + 1..])
                t.idle_conn[key] = pconns[..<pconns.length() - 1]
                removed = true
                break
            }
        }
    }
    return removed
}

//go:linkname zero_dialer net/http.zeroDialer
let mutable zero_dialer: net::Dialer

function (t: &Transport).dial_inner(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
    if t.dial_context != nil {
        let (c, mutable err) = t.dial_context(ctx, network, addr)
        if c == nil and err == nil {
            err = errors::new("net/http: Transport.DialContext hook returned (nil, nil)")
        }
        return (c, err)
    }
    if t.dial != nil {
        let (c, mutable err) = t.dial(network, addr)
        if c == nil and err == nil {
            err = errors::new("net/http: Transport.Dial hook returned (nil, nil)")
        }
        return (c, err)
    }
    return zero_dialer.dial_context(ctx, network, addr)
}

// A wantConn records state about a wanted connection
// (that is, an active call to getConn).
// The conn may be gotten by dialing or by finding an idle connection,
// or a cancellation may make the conn no longer wanted.
// These three options are racing against each other and use
// wantConn to coordinate and agree about the winning outcome.
struct WantConn {
    cm: ConnectMethod,
    key: ConnectMethodKey,
    before_dial: () -> unit,
    after_dial: () -> unit,
    mu: sync::Mutex,
    ctx: context::Context,
    cancel_ctx: context::CancelFunc,
    done: boolean,
    result: Channel<ConnOrError>,
}

struct ConnOrError {
    pc: &PersistConn,
    err: Error,
    idle_at: time::Time,
}

// WantConn.waiting reports whether w is still waiting for an answer (connection or error).
function (mutable w: &WantConn).waiting() -> boolean {
    w.mu.lock()
    defer w.mu.unlock()
    return not w.done
}

// WantConn.get_ctx_for_dial returns context for dial or nil if connection was delivered or canceled.
function (mutable w: &WantConn).get_ctx_for_dial() -> context::Context {
    w.mu.lock()
    defer w.mu.unlock()
    return w.ctx
}

// WantConn.try_deliver attempts to deliver pc, err to w and reports whether it succeeded.
function (mutable w: &WantConn).try_deliver(pc: &PersistConn, err: Error, idle_at: time::Time) -> boolean {
    w.mu.lock()
    defer w.mu.unlock()
    if w.done {
        return false
    }
    if (pc == nil) == (err == nil) {
        panic("net/http: internal error: misuse of tryDeliver")
    }
    w.ctx = nil
    w.done = true
    w.result.send(ConnOrError { pc: pc, err: err, idle_at: idle_at })
    w.result.close()
    return true
}

// WantConn.cancel marks w as no longer wanting a result (for example, due to cancellation).
// If a connection has been delivered already, cancel returns it with t.putOrCloseIdleConn.
function (mutable w: &WantConn).cancel(mutable t: &Transport) {
    w.mu.lock()
    let mutable pc: &PersistConn = nil
    if w.done {
        {
            let (r, ok) = w.result.receive()
            if ok {
                pc = r.pc
            }
        }
    } else {
        w.result.close()
    }
    w.ctx = nil
    w.done = true
    w.mu.unlock()
    if pc != nil and pc.alt == nil {
        t.put_or_close_idle_conn(pc)
    }
}

// A wantConnQueue is a queue of wantConns.
struct WantConnQueue {
    head: [&WantConn],
    head_pos: integer,
    tail: [&WantConn],
}

// WantConnQueue.len returns the number of items in the queue.
function (q: &WantConnQueue).len() -> integer {
    return q.head.length() - q.head_pos + q.tail.length()
}

// WantConnQueue.push_back adds w to the back of the queue.
function (mutable q: &WantConnQueue).push_back(w: &WantConn) {
    q.tail = q.tail.appending(w)
}

// WantConnQueue.pop_front removes and returns the wantConn at the front of the queue.
function (mutable q: &WantConnQueue).pop_front() -> &WantConn {
    if q.head_pos >= q.head.length() {
        if q.tail.length() == 0 {
            return nil
        }
        (q.head, q.head_pos, q.tail) = (q.tail, 0, q.head[..<0])
    }
    let w = q.head[q.head_pos]
    q.head[q.head_pos] = nil
    q.head_pos += 1
    return w
}

// WantConnQueue.peek_front returns the wantConn at the front of the queue without removing it.
function (q: &WantConnQueue).peek_front() -> &WantConn {
    if q.head_pos < q.head.length() {
        return q.head[q.head_pos]
    }
    if q.tail.length() > 0 {
        return q.tail[0]
    }
    return nil
}

// WantConnQueue.clean_front_not_waiting pops any wantConns that are no longer waiting from the head of the
// queue, reporting whether any were popped.
function (mutable q: &WantConnQueue).clean_front_not_waiting() -> boolean {
    let mutable cleaned: boolean = false
    loop {
        let mutable w = q.peek_front()
        if w == nil or w.waiting() {
            return cleaned
        }
        q.pop_front()
        cleaned = true
    }
}

// WantConnQueue.clean_front_canceled pops any wantConns with canceled dials from the head of the queue.
function (mutable q: &WantConnQueue).clean_front_canceled() {
    loop {
        let w = q.peek_front()
        if w == nil or w.cancel_ctx != nil {
            return
        }
        q.pop_front()
    }
}

// WantConnQueue.all iterates over all wantConns in the queue.
// The caller must not modify the queue while iterating.
function (q: &WantConnQueue).all(f: (&WantConn) -> unit) {
    for w in q.head[q.head_pos..] {
        f(w)
    }
    for w in q.tail {
        f(w)
    }
}

function (t: &Transport).custom_dial_tls(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
    let mutable conn: net::Conn = nil
    let mutable err: Error = nil
    if t.dial_tls_context != nil {
        (conn, err) = t.dial_tls_context(ctx, network, addr)
    } else {
        (conn, err) = t.dial_tls(network, addr)
    }
    if conn == nil and err == nil {
        err = errors::new("net/http: Transport.DialTLS or DialTLSContext returned (nil, nil)")
    }
    return (conn, err)
}

// Transport.get_conn dials and creates a new persistConn to the target as
// specified in the connectMethod. This includes doing a proxy CONNECT
// and/or setting up TLS.  If this doesn't return an error, the persistConn
// is ready to write requests to.
function (mutable t: &Transport).get_conn(treq: &TransportRequest, mutable cm: ConnectMethod) -> (&PersistConn, Error) {
    let err: Error = nil
    let mutable req = treq.request
    let trace = treq.trace
    let ctx = req.context()
    if trace != nil and trace.get_conn != nil {
        trace.get_conn(cm.addr())
    }
    let (dial_ctx, dial_cancel) = context::with_cancel(context::without_cancel(ctx))
    let mutable w = &WantConn {
        cm: cm,
        key: cm.key(),
        ctx: dial_ctx,
        cancel_ctx: dial_cancel,
        result: Channel<ConnOrError>::new(1),
        before_dial: test_hook_pre_pending_dial,
        after_dial: test_hook_post_pending_dial,
    }
    defer function() {
        if err != nil {
            w.cancel(t)
        }
    }()
    {
        let delivered = t.queue_for_idle_conn(w)
        if not delivered {
            t.queue_for_dial(w)
        }
    }
    wait race {
        let mutable r = w.result.receive() => {
            if r.pc != nil and r.pc.alt == nil and trace != nil and trace.got_conn != nil {
                let mutable info = httptrace::GotConnInfo { conn: r.pc.conn, reused: r.pc.is_reused() }
                if not r.idle_at.is_zero() {
                    info.was_idle = true
                    info.idle_time = time::since(r.idle_at)
                }
                trace.got_conn(info)
            }
            if r.err != nil {
                wait race {
                    treq.ctx.done().receive() => {
                        let mutable err = context::cause(treq.ctx)
                        if err == err_request_canceled {
                            err = err_request_canceled_conn
                        }
                        return (nil, err)
                    }
                    _ => {
                    }
                }
            }
            return (r.pc, r.err)
        }
        treq.ctx.done().receive() => {
            let mutable err = context::cause(treq.ctx)
            if err == err_request_canceled {
                err = err_request_canceled_conn
            }
            return (nil, err)
        }
    }
}

// Transport.queue_for_dial queues w to wait for permission to begin dialing.
// Once w receives permission to dial, it will do so in a separate task.
function (mutable t: &Transport).queue_for_dial(w: &WantConn) {
    w.before_dial()
    t.conns_per_host_mu.lock()
    defer t.conns_per_host_mu.unlock()
    if t.max_conns_per_host <= 0 {
        t.start_dial_conn_for_locked(w)
        return
    }
    {
        let n = t.conns_per_host[w.key]
        if n < t.max_conns_per_host {
            if t.conns_per_host == nil {
                t.conns_per_host = ({ConnectMethodKey: integer})::new()
            }
            t.conns_per_host[w.key] = n + 1
            t.start_dial_conn_for_locked(w)
            return
        }
    }
    if t.conns_per_host_wait == nil {
        t.conns_per_host_wait = ({ConnectMethodKey: WantConnQueue})::new()
    }
    let mutable q = t.conns_per_host_wait[w.key]
    q.clean_front_not_waiting()
    q.push_back(w)
    t.conns_per_host_wait[w.key] = q
}

// startDialConnFor calls dialConn in a new task.
// t.connsPerHostMu must be held.
function (mutable t: &Transport).start_dial_conn_for_locked(mutable w: &WantConn) {
    t.dials_in_progress.clean_front_canceled()
    t.dials_in_progress.push_back(w)
    concurrently { function() {
        t.dial_conn_for(w)
        t.conns_per_host_mu.lock()
        defer t.conns_per_host_mu.unlock()
        w.cancel_ctx = nil
    }() }
}

// Transport.dial_conn_for dials on behalf of w and delivers the result to w.
// dialConnFor has received permission to dial w.cm and is counted in t.connCount[w.cm.key()].
// If the dial is canceled or unsuccessful, dialConnFor decrements t.connCount[w.cm.key()].
function (mutable t: &Transport).dial_conn_for(mutable w: &WantConn) {
    defer w.after_dial()
    let ctx = w.get_ctx_for_dial()
    if ctx == nil {
        t.dec_conns_per_host(w.key)
        return
    }
    const IS_CLIENT_CONN = false
    let (pc, err) = t.dial_conn(ctx, w.cm, IS_CLIENT_CONN, nil)
    let delivered = w.try_deliver(pc, err, time::Time {})
    if err == nil and (not delivered or pc.alt != nil) {
        t.put_or_close_idle_conn(pc)
    }
    if err != nil {
        t.dec_conns_per_host(w.key)
    }
}

// Transport.dec_conns_per_host decrements the per-host connection count for key,
// which may in turn give a different waiting task permission to dial.
function (mutable t: &Transport).dec_conns_per_host(key: ConnectMethodKey) {
    if t.max_conns_per_host <= 0 {
        return
    }
    t.conns_per_host_mu.lock()
    defer t.conns_per_host_mu.unlock()
    let mutable n = t.conns_per_host[key]
    if n == 0 {
        panic("net/http: internal error: connCount underflow")
    }
    {
        let mutable q = t.conns_per_host_wait[key]
        if q.len() > 0 {
            let mutable done = false
            while q.len() > 0 {
                let mutable w = q.pop_front()
                if w.waiting() {
                    t.start_dial_conn_for_locked(w)
                    done = true
                    break
                }
            }
            if q.len() == 0 {
                t.conns_per_host_wait.remove(key)
            } else {
                t.conns_per_host_wait[key] = q
            }
            if done {
                return
            }
        }
    }
    {
        n -= 1
        if n == 0 {
            t.conns_per_host.remove(key)
        } else {
            t.conns_per_host[key] = n
        }
    }
}

// Add TLS to a persistent connection, i.e. negotiate a TLS session. If pconn is already a TLS
// tunnel, this function establishes a nested TLS session inside the encrypted channel.
// The remote endpoint's name may be overridden by TLSClientConfig.ServerName.
function (mutable pconn: &PersistConn).add_tls(ctx: context::Context, name: string, only_h1: boolean, trace: &httptrace::ClientTrace) -> Error {
    let mutable cfg = clone_tls_config(pconn.t.tls_client_config)
    if cfg.server_name == "" {
        cfg.server_name = name
    }
    if pconn.cache_key.only_h1 or only_h1 {
        cfg.next_protos = nil
    }
    let plain_conn = pconn.conn
    let mutable tls_conn = tls::client(plain_conn, cfg)
    let errc = Channel<Error>::new(2)
    let mutable timer: &time::Timer = nil
    {
        let d = pconn.t.tls_handshake_timeout
        if d != 0 {
            timer = time::after_func(d, function() {
                errc.send(TlsHandshakeTimeoutError {})
            })
        }
    }
    concurrently { function() {
        if trace != nil and trace.tls_handshake_start != nil {
            trace.tls_handshake_start()
        }
        let err = tls_conn.handshake_context(ctx)
        if timer != nil {
            timer.stop()
        }
        errc.send(err)
    }() }
    {
        let err = errc.receive()
        if err != nil {
            plain_conn.close()
            if err == TlsHandshakeTimeoutError {} {
                errc.receive()
            }
            if trace != nil and trace.tls_handshake_done != nil {
                trace.tls_handshake_done(tls::ConnectionState {}, err)
            }
            return err
        }
    }
    let mutable cs = tls_conn.connection_state()
    if trace != nil and trace.tls_handshake_done != nil {
        trace.tls_handshake_done(cs, nil)
    }
    pconn.tls_state = &cs
    pconn.conn = tls_conn
    return nil
}

interface ErringRoundTripper {
    function round_trip_err() -> Error
}

//go:linkname test_hook_proxy_connect_timeout net/http.testHookProxyConnectTimeout
let test_hook_proxy_connect_timeout = context::with_timeout

function (mutable t: &Transport).dial_conn(ctx: context::Context, mutable cm: ConnectMethod, is_client_conn: boolean, internal_state_hook: () -> unit) -> (&PersistConn, Error) {
    let mutable pconn: &PersistConn = nil
    {
        let p = t.protocols_inner()
        if p.http3() {
            if p.http1() or p.http2() or p.unencrypted_http2() {
                return (nil, errors::new("http: when using HTTP3, Transport.Protocols must contain only HTTP3"))
            }
            if t.h3_transport == nil {
                return (nil, errors::new("http: Transport.Protocols contains HTTP3, but Transport does not support HTTP/3"))
            }
            let (rt, err) = t.h3_transport.dial_client_conn(ctx, cm.addr(), cm.proxy_url, internal_state_hook)
            if err != nil {
                return (nil, err)
            }
            return (&PersistConn { t: t, cache_key: cm.key(), alt: rt }, nil)
        }
    }
    pconn = &PersistConn {
        t: t,
        cache_key: cm.key(),
        reqch: Channel<RequestAndChan>::new(1),
        writech: Channel<WriteRequest>::new(1),
        closech: Channel<struct {}>::new(),
        write_err_ch: Channel<Error>::new(1),
        write_loop_done: Channel<struct {}>::new(),
        is_client_conn: is_client_conn,
        internal_state_hook: internal_state_hook,
    }
    let trace = httptrace::context_client_trace(ctx)
    let wrap_err = function(err: Error) -> Error {
        if cm.proxy_url != nil {
            return &net::OpError { op: "proxyconnect", net: "tcp", err: err }
        }
        return err
    }
    {
        let (rt, err) = t.http2_external_dial(ctx, cm)
        if err != errors::err_unsupported {
            if err != nil {
                return (nil, err)
            }
            return (&PersistConn { t: t, cache_key: pconn.cache_key, alt: rt }, nil)
        }
    }
    if cm.scheme() == "https" and t.has_custom_tls_dialer() {
        let mutable err: Error = nil
        (pconn.conn, err) = t.custom_dial_tls(ctx, "tcp", cm.addr())
        if err != nil {
            return (nil, wrap_err(err))
        }
        interface ConnectionStater {
            function connection_state() -> tls::ConnectionState
        }
        interface Handshaker {
            function handshake_context(_: context::Context) -> Error
        }
        {
            let (cstater, ok) = try_as<ConnectionStater>(pconn.conn)
            if ok {
                if trace != nil and trace.tls_handshake_start != nil {
                    trace.tls_handshake_start()
                }
                {
                    let (handshaker, ok) = try_as<Handshaker>(cstater)
                    if ok {
                        {
                            let err = handshaker.handshake_context(ctx)
                            if err != nil {
                                concurrently { pconn.conn.close() }
                                if trace != nil and trace.tls_handshake_done != nil {
                                    trace.tls_handshake_done(tls::ConnectionState {}, err)
                                }
                                return (nil, err)
                            }
                        }
                    }
                }
                let mutable cs = cstater.connection_state()
                if trace != nil and trace.tls_handshake_done != nil {
                    trace.tls_handshake_done(cs, nil)
                }
                pconn.tls_state = &cs
            }
        }
    } else {
        let (conn, mutable err) = t.dial_inner(ctx, "tcp", cm.addr())
        if err != nil {
            return (nil, wrap_err(err))
        }
        pconn.conn = conn
        if cm.scheme() == "https" {
            let mutable first_tls_host: string = ""
            {
                (first_tls_host, _, err) = net::split_host_port(cm.addr())
                if err != nil {
                    return (nil, wrap_err(err))
                }
            }
            let only_h1 = cm.proxy_url != nil
            {
                err = pconn.add_tls(ctx, first_tls_host, only_h1, trace)
                if err != nil {
                    return (nil, wrap_err(err))
                }
            }
        }
    }
    when {
        cm.proxy_url == nil => {
        }
        cm.proxy_url.scheme == "socks5" or cm.proxy_url.scheme == "socks5h" => {
            let conn = pconn.conn
            let mutable d = socks_new_dialer("tcp", conn.remote_addr().string())
            {
                let mutable u = cm.proxy_url.user
                if u != nil {
                    let mutable auth = &SocksUsernamePassword { username: u.username() }
                    (auth.password, _) = u.password()
                    d.auth_methods = [SOCKS_AUTH_METHOD_NOT_REQUIRED, SOCKS_AUTH_METHOD_USERNAME_PASSWORD]
                    d.authenticate = auth.authenticate
                }
            }
            {
                let (_, err) = d.dial_with_conn(ctx, conn, "tcp", cm.target_addr)
                if err != nil {
                    conn.close()
                    return (nil, err)
                }
            }
        }
        cm.target_scheme == "http" => {
            pconn.is_proxy = true
            {
                let pa = cm.proxy_auth()
                if pa != "" {
                    pconn.mutate_header_func = function(h: Header) {
                        h.set("Proxy-Authorization", pa)
                    }
                }
            }
        }
        cm.target_scheme == "https" => {
            let conn = pconn.conn
            let mutable hdr: Header = nil
            if t.get_proxy_connect_header != nil {
                let mutable err: Error = nil
                (hdr, err) = t.get_proxy_connect_header(ctx, cm.proxy_url, cm.target_addr)
                if err != nil {
                    conn.close()
                    return (nil, err)
                }
            } else {
                hdr = t.proxy_connect_header
            }
            if hdr == nil {
                hdr = Header::new()
            }
            {
                let pa = cm.proxy_auth()
                if pa != "" {
                    hdr = hdr.clone()
                    hdr.set("Proxy-Authorization", pa)
                }
            }
            let mutable connect_req = &Request { method: "CONNECT", url: &url::URL { opaque: cm.target_addr }, host: cm.target_addr, header: hdr }
            let (connect_ctx, cancel) = test_hook_proxy_connect_timeout(ctx, 1 * time::MINUTE)
            defer cancel()
            let did_read_response = Channel<struct {}>::new()
            let mutable resp: &Response = nil
            let mutable err: Error = nil
            concurrently { function() {
                defer did_read_response.close()
                err = connect_req.write(conn)
                if err != nil {
                    return
                }
                let br = bufio::new_reader(&io::LimitedReader { r: conn, n: t.max_header_response_size() })
                (resp, err) = read_response(br, connect_req)
            }() }
            wait race {
                connect_ctx.done().receive() => {
                    conn.close()
                    did_read_response.receive()
                    return (nil, connect_ctx.err())
                }
                did_read_response.receive() => {
                }
            }
            if err != nil {
                conn.close()
                return (nil, err)
            }
            if t.on_proxy_connect_response != nil {
                err = t.on_proxy_connect_response(ctx, cm.proxy_url, connect_req, resp)
                if err != nil {
                    conn.close()
                    return (nil, err)
                }
            }
            if resp.status_code != 200 {
                let (_, text, ok) = strings::cut(resp.status, " ")
                conn.close()
                if not ok {
                    return (nil, errors::new("unknown status code"))
                }
                return (nil, errors::new(text))
            }
        }
    }
    if cm.proxy_url != nil and cm.target_scheme == "https" {
        const ONLY_H1 = false
        {
            let err = pconn.add_tls(ctx, cm.tls_host(), ONLY_H1, trace)
            if err != nil {
                return (nil, err)
            }
        }
    }
    if not pconn.is_proxy {
        let unencrypted_http2 = pconn.tls_state == nil and t.protocols != nil and t.protocols.unencrypted_http2() and not t.protocols.http1()
        let http2 = unencrypted_http2 or (pconn.tls_state != nil and pconn.tls_state.negotiated_protocol == "h2")
        if http2 and t.h2_transport != nil {
            if is_client_conn {
                let (cc, err) = t.http2_new_client_conn(pconn.conn, internal_state_hook)
                if err == nil {
                    return (&PersistConn { t: t, cache_key: pconn.cache_key, alt: cc, is_client_conn: true }, nil)
                }
                if err != errors::err_unsupported {
                    return (nil, err)
                }
            } else {
                let (rt, err) = t.http2_add_conn(cm.target_scheme, cm.target_addr, pconn.conn)
                if err == nil {
                    return (&PersistConn { t: t, cache_key: pconn.cache_key, alt: rt }, nil)
                }
                if err != errors::err_unsupported {
                    return (nil, err)
                }
            }
        }
        if is_client_conn and (unencrypted_http2 or (pconn.tls_state != nil and pconn.tls_state.negotiated_protocol == "h2")) {
            let (alt_proto, _) = try_as<{string: RoundTripper}>(t.alt_proto.load())
            let (h2, ok) = try_as<NewClientConner>(alt_proto["https"])
            if not ok {
                return (nil, errors::new("http: HTTP/2 implementation does not support NewClientConn (update golang.org/x/net?)"))
            }
            let (alt, err) = h2.new_client_conn(pconn.conn, internal_state_hook)
            if err != nil {
                pconn.conn.close()
                return (nil, err)
            }
            return (&PersistConn { t: t, cache_key: pconn.cache_key, alt: alt, is_client_conn: true }, nil)
        }
        if unencrypted_http2 {
            let (next, ok) = t.tls_next_proto[NEXT_PROTO_UNENCRYPTED_HTTP2]
            if not ok {
                return (nil, errors::new("http: Transport does not support unencrypted HTTP/2"))
            }
            let alt = next(cm.target_addr, unencrypted_tls_conn(pconn.conn))
            {
                let (e, ok) = try_as<ErringRoundTripper>(alt)
                if ok {
                    return (nil, e.round_trip_err())
                }
            }
            return (&PersistConn { t: t, cache_key: pconn.cache_key, alt: alt }, nil)
        }
        {
            let s = pconn.tls_state
            if s != nil and s.negotiated_protocol_is_mutual and s.negotiated_protocol != "" {
                let (tls_conn, tls_conn_ok) = try_as<&tls::Conn>(pconn.conn)
                {
                    let (next, ok) = t.tls_next_proto[s.negotiated_protocol]
                    if tls_conn_ok and ok {
                        let alt = next(cm.target_addr, tls_conn)
                        {
                            let (e, ok) = try_as<ErringRoundTripper>(alt)
                            if ok {
                                return (nil, e.round_trip_err())
                            }
                        }
                        return (&PersistConn { t: t, cache_key: pconn.cache_key, alt: alt }, nil)
                    }
                }
            }
        }
    }
    pconn.br = bufio::new_reader_size(pconn, t.read_buffer_size_inner())
    pconn.bw = bufio::new_writer_size(PersistConnWriter { pc: pconn }, t.write_buffer_size_inner())
    concurrently { pconn.read_loop() }
    concurrently { pconn.write_loop() }
    return (pconn, nil)
}

// PersistConnWriter is the io.Writer written to by pc.bw.
// It accumulates the number of bytes written to the underlying conn,
// so the retry logic can determine whether any bytes made it across
// the wire.
// This is exactly 1 pointer field wide so it can go into an interface
// without allocation.
struct PersistConnWriter {
    pc: &PersistConn,
}

export function (mutable w: PersistConnWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = w.pc.conn.write(p)
    w.pc.nwrite += n as int64
    return (n, err)
}

// PersistConnWriter.read_from exposes persistConnWriter's underlying Conn to io.Copy and if
// the Conn implements io.ReaderFrom, it can take advantage of optimizations
// such as sendfile.
export function (mutable w: PersistConnWriter).read_from(r: io::Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    (n, err) = io::copy(w.pc.conn, r)
    w.pc.nwrite += n
    return (n, err)
}

// ConnectMethod is the map key (in its String form) for keeping persistent
// TCP connections alive for subsequent HTTP requests.
// A connect method may be of the following types:
// connectMethod.key().String()      Description
// ------------------------------    -------------------------
// |http|foo.com                     http directly to server, no proxy
// |https|foo.com                    https directly to server, no proxy
// |https,h1|foo.com                 https directly to server w/o HTTP/2, no proxy
// http://proxy.com|https|foo.com    http to proxy, then CONNECT to foo.com
// http://proxy.com|http             http to proxy, http to anywhere after that
// socks5://proxy.com|http|foo.com   socks5 to proxy, then http to foo.com
// socks5://proxy.com|https|foo.com  socks5 to proxy, then https to foo.com
// https://proxy.com|https|foo.com   https to proxy, then CONNECT to foo.com
// https://proxy.com|http            https to proxy, http to anywhere after that
struct ConnectMethod {
    _incomparable: Incomparable,
    proxy_url: &url::URL,
    target_scheme: string,
    target_addr: string,
    only_h1: boolean,
}

function (mutable cm: &ConnectMethod).key() -> ConnectMethodKey {
    let mutable proxy_str = ""
    let mutable target_addr = cm.target_addr
    if cm.proxy_url != nil {
        proxy_str = cm.proxy_url.string()
        if (cm.proxy_url.scheme == "http" or cm.proxy_url.scheme == "https") and cm.target_scheme == "http" {
            target_addr = ""
        }
    }
    return ConnectMethodKey { proxy: proxy_str, scheme: cm.target_scheme, addr: target_addr, only_h1: cm.only_h1 }
}

// ConnectMethod.scheme returns the first hop scheme: http, https, or socks5
function (cm: &ConnectMethod).scheme() -> string {
    if cm.proxy_url != nil {
        return cm.proxy_url.scheme
    }
    return cm.target_scheme
}

// ConnectMethod.addr returns the first hop "host:port" to which we need to TCP connect.
function (cm: &ConnectMethod).addr() -> string {
    if cm.proxy_url != nil {
        return canonical_addr(cm.proxy_url)
    }
    return cm.target_addr
}

// ConnectMethod.tls_host returns the host name to match against the peer's
// TLS certificate.
function (cm: &ConnectMethod).tls_host() -> string {
    let h = cm.target_addr
    return remove_port(h)
}

// ConnectMethodKey is the map key version of connectMethod, with a
// stringified proxy URL (or the empty string) instead of a pointer to
// a URL.
struct ConnectMethodKey {
    proxy: string,
    scheme: string,
    addr: string,
    only_h1: boolean,
}

export function (k: ConnectMethodKey).string() -> string {
    let mutable h1: string = ""
    if k.only_h1 {
        h1 = ",h1"
    }
    return fmt::sprintf("%s|%s%s|%s", k.proxy, k.scheme, h1, k.addr)
}

// PersistConn wraps a connection, usually a persistent one
// (but may be used for non-keep-alive requests as well)
struct PersistConn {
    alt: RoundTripper,
    t: &Transport,
    cache_key: ConnectMethodKey,
    conn: net::Conn,
    tls_state: &tls::ConnectionState,
    br: &bufio::Reader,
    bw: &bufio::Writer,
    nwrite: int64,
    reqch: Channel<RequestAndChan>,
    writech: Channel<WriteRequest>,
    closech: Channel<struct {}>,
    availch: Channel<struct {}>,
    is_proxy: boolean,
    saw_eof: boolean,
    is_client_conn: boolean,
    read_limit: int64,
    write_err_ch: Channel<Error>,
    write_loop_done: Channel<struct {}>,
    idle_at: time::Time,
    idle_timer: &time::Timer,
    mu: sync::Mutex,
    num_expected_responses: integer,
    closed: Error,
    canceled_err: Error,
    reused: boolean,
    reserved: boolean,
    in_flight: boolean,
    internal_state_hook: () -> unit,
    mutate_header_func: (Header) -> unit,
}

function (mutable pc: &PersistConn).max_header_response_size() -> int64 {
    return pc.t.max_header_response_size()
}

export function (mutable pc: &PersistConn).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if pc.read_limit <= 0 {
        return (0, fmt::errorf("read limit of %d bytes exhausted", pc.max_header_response_size()))
    }
    if p.length() as int64 > pc.read_limit {
        p = p[..<pc.read_limit]
    }
    (n, err) = pc.conn.read(p)
    if err == io::eof {
        pc.saw_eof = true
    }
    pc.read_limit -= n as int64
    return (n, err)
}

// PersistConn.is_broken reports whether this connection is in a known broken state.
function (mutable pc: &PersistConn).is_broken() -> boolean {
    pc.mu.lock()
    let b = pc.closed != nil
    pc.mu.unlock()
    return b
}

// PersistConn.canceled returns non-nil if the connection was closed due to
// CancelRequest or due to context cancellation.
function (mutable pc: &PersistConn).canceled() -> Error {
    pc.mu.lock()
    defer pc.mu.unlock()
    return pc.canceled_err
}

// PersistConn.is_reused reports whether this connection has been used before.
function (mutable pc: &PersistConn).is_reused() -> boolean {
    pc.mu.lock()
    let r = pc.reused
    pc.mu.unlock()
    return r
}

function (mutable pc: &PersistConn).cancel_request(err: Error) {
    pc.mu.lock()
    defer pc.mu.unlock()
    pc.canceled_err = err
    pc.close_locked(err_request_canceled)
}

// PersistConn.close_conn_if_still_idle closes the connection if it's still sitting idle.
// This is what's called by the persistConn's idleTimer, and is run in its
// own task.
function (mutable pc: &PersistConn).close_conn_if_still_idle() {
    let mutable t = pc.t
    t.idle_mu.lock()
    defer t.idle_mu.unlock()
    {
        let (_, ok) = t.idle_lru.m[pc]
        if not ok {
            return
        }
    }
    t.remove_idle_conn_locked(pc)
    pc.close(err_idle_conn_timeout)
}

// PersistConn.map_round_trip_error returns the appropriate error value for
// persistConn.roundTrip.
// The provided err is the first error that (*persistConn).roundTrip
// happened to receive from its select statement.
// The startBytesWritten value should be the value of pc.nwrite before the roundTrip
// started writing the request.
function (mutable pc: &PersistConn).map_round_trip_error(mutable req: &TransportRequest, start_bytes_written: int64, err: Error) -> Error {
    if err == nil {
        return nil
    }
    pc.write_loop_done.receive()
    {
        let cerr = pc.canceled()
        if cerr != nil {
            return cerr
        }
    }
    req.mu.lock()
    let req_err = req.err
    req.mu.unlock()
    if req_err != nil {
        return req_err
    }
    if err == err_server_closed_idle {
        return err
    }
    {
        let (_, ok) = try_as<TransportReadFromServerError>(err)
        if ok {
            if pc.nwrite == start_bytes_written {
                return NothingWrittenError { error_field: err }
            }
            return err
        }
    }
    if pc.is_broken() {
        if pc.nwrite == start_bytes_written {
            return NothingWrittenError { error_field: err }
        }
        return fmt::errorf("net/http: HTTP/1.x transport connection broken: %w", err)
    }
    return err
}

//go:linkname err_caller_owns_conn net/http.errCallerOwnsConn
// err_caller_owns_conn is an internal sentinel error used when we hand
// off a writable response.Body to the caller. We use this to prevent
// closing a net.Conn that is now owned by the caller.
let err_caller_owns_conn = errors::new("read loop ending; caller owns writable underlying conn")

// MAX_POST_CLOSE_READ_BYTES is the max number of bytes that a client is willing to
// read when draining the response body of any unread bytes after it has been
// closed. This number is chosen for consistency with maxPostHandlerReadBytes.
const MAX_POST_CLOSE_READ_BYTES = 256 << 10

// MAX_POST_CLOSE_READ_TIME defines the maximum amount of time that a client is
// willing to spend on draining a response body of any unread bytes after it
// has been closed.
const MAX_POST_CLOSE_READ_TIME = 50 * time::MILLISECOND

//go:linkname maybe_drain_body net/http.maybeDrainBody
function maybe_drain_body(r: io::Reader) -> boolean {
    let drained_ch = Channel<boolean>::new(1)
    concurrently { function() {
        {
            let (mutable b, ok) = try_as<&Body>(r)
            if ok {
                b.discard_trailer()
            }
        }
        {
            let (_, err) = io::copy_n(io::discard, r, MAX_POST_CLOSE_READ_BYTES + 1)
            if err == io::eof {
                drained_ch.send(true)
            } else {
                drained_ch.send(false)
            }
        }
    }() }
    wait race {
        let drained = drained_ch.receive() => {
            return drained
        }
        time::after(MAX_POST_CLOSE_READ_TIME).receive() => {
            return false
        }
    }
}

//go:linkname err_closed_early net/http.errClosedEarly
// err_closed_early is an internal-only error used to indicate that a response body
// was closed early prior to EOF.
let err_closed_early = errors::new("net/http: response body closed early")

function (mutable pc: &PersistConn).read_loop() {
    let mutable close_err = err_read_loop_exiting
    defer function() {
        pc.close(close_err)
        pc.t.remove_idle_conn(pc)
        if pc.internal_state_hook != nil {
            pc.internal_state_hook()
        }
    }()
    let try_put_idle_conn = function(treq: &TransportRequest) -> boolean {
        let trace = treq.trace
        {
            let err = pc.t.try_put_idle_conn(pc)
            if err != nil {
                close_err = err
                if trace != nil and trace.put_idle_conn != nil and err != err_keep_alives_disabled {
                    trace.put_idle_conn(err)
                }
                return false
            }
        }
        if trace != nil and trace.put_idle_conn != nil {
            trace.put_idle_conn(nil)
        }
        return true
    }
    let eofc = Channel<struct {}>::new()
    defer eofc.close()
    test_hook_mu.lock()
    let test_hook_read_loop_before_next_read_1 = test_hook_read_loop_before_next_read
    test_hook_mu.unlock()
    let mutable alive = true
    while alive {
        pc.read_limit = pc.max_header_response_size()
        let (_, mutable err) = pc.br.peek(1)
        pc.mu.lock()
        if pc.num_expected_responses == 0 {
            pc.read_loop_peek_fail_locked(err)
            pc.mu.unlock()
            return
        }
        pc.mu.unlock()
        let rc = pc.reqch.receive()
        let trace = rc.treq.trace
        let mutable resp: &Response = nil
        if err == nil {
            (resp, err) = pc.read_response(rc, trace)
        } else {
            err = TransportReadFromServerError { err: err }
            close_err = err
        }
        if err != nil {
            if pc.read_limit <= 0 {
                err = fmt::errorf("net/http: server response headers exceeded %d bytes; aborted", pc.max_header_response_size())
            }
            wait race {
                rc.ch.send(ResponseAndError { err: err }) => {
                }
                rc.caller_gone.receive() => {
                    return
                }
            }
            return
        }
        pc.read_limit = MAX_INT64
        pc.mu.lock()
        pc.num_expected_responses -= 1
        pc.mu.unlock()
        let body_writable = resp.body_is_writable()
        let is_connect = rc.treq.request.method == "CONNECT"
        let has_body = rc.treq.request.method != "HEAD" and resp.content_length != 0
        if resp.close or rc.treq.request.close or resp.status_code <= 199 or body_writable or is_connect {
            alive = false
        }
        if not has_body or body_writable {
            alive = alive and not pc.saw_eof and pc.wrote_request() and try_put_idle_conn(rc.treq)
            if body_writable {
                close_err = err_caller_owns_conn
            }
            wait race {
                rc.ch.send(ResponseAndError { res: resp }) => {
                }
                rc.caller_gone.receive() => {
                    return
                }
            }
            rc.treq.cancel(err_request_done)
            test_hook_read_loop_before_next_read_1()
            continue
        }
        let wait_for_body_read = Channel<Error>::new(1)
        let body = &BodyEOFSignal { body: resp.body, early_close_fn: function() -> Error {
            wait_for_body_read.send(err_closed_early)
            eofc.receive()
            return nil
        }, fn: function(err: Error) -> Error {
            wait_for_body_read.send(err)
            if err == io::eof {
                eofc.receive()
            } else if err != nil {
                {
                    let cerr = pc.canceled()
                    if cerr != nil {
                        return cerr
                    }
                }
            }
            return err
        } }
        resp.body = body
        if rc.added_gzip and ascii::equal_fold(resp.header.get("Content-Encoding"), "gzip") {
            resp.body = &GzipReader { body: body }
            resp.header.del("Content-Encoding")
            resp.header.del("Content-Length")
            resp.content_length = -1
            resp.uncompressed = true
        }
        wait race {
            rc.ch.send(ResponseAndError { res: resp }) => {
            }
            rc.caller_gone.receive() => {
                return
            }
        }
        wait race {
            let err = wait_for_body_read.receive() => {
                let try_put_idle = function() {
                    alive = alive and not pc.saw_eof and pc.wrote_request() and try_put_idle_conn(rc.treq)
                }
                when err is {
                    io::eof => {
                        try_put_idle()
                        eofc.send(struct {})
                    }
                    err_closed_early => {
                        let try_drain = alive and resp.content_length <= MAX_POST_CLOSE_READ_BYTES
                        eofc.send(struct {})
                        if try_drain and maybe_drain_body(body.body) {
                            try_put_idle()
                        } else {
                            alive = false
                        }
                    }
                    _ => {
                        alive = false
                    }
                }
            }
            rc.treq.ctx.done().receive() => {
                alive = false
                pc.cancel_request(context::cause(rc.treq.ctx))
            }
            pc.closech.receive() => {
                alive = false
            }
        }
        rc.treq.cancel(err_request_done)
        test_hook_read_loop_before_next_read_1()
    }
}

function (mutable pc: &PersistConn).read_loop_peek_fail_locked(peek_err: Error) {
    if pc.closed != nil {
        return
    }
    {
        let n = pc.br.buffered()
        if n > 0 {
            let (buf, _) = pc.br.peek(n)
            if is408_message(buf) {
                pc.close_locked(err_server_closed_idle)
                return
            } else {
                log::printf("Unsolicited response received on idle HTTP channel starting with %q; err=%v", buf, peek_err)
            }
        }
    }
    if peek_err == io::eof {
        pc.close_locked(err_server_closed_idle)
    } else {
        pc.close_locked(fmt::errorf("readLoopPeekFailLocked: %w", peek_err))
    }
}

//go:linkname is408_message net/http.is408Message
// is408_message reports whether buf has the prefix of an
// HTTP 408 Request Timeout response.
// See golang.org/issue/32310.
function is408_message(buf: [byte]) -> boolean {
    if buf.length() < "HTTP/1.x 408".length() {
        return false
    }
    if buf[..<7] as string != "HTTP/1." {
        return false
    }
    return buf[8..<12] as string == " 408"
}

// PersistConn.read_response reads an HTTP response (or two, in the case of "Expect:
// 100-continue") from the server. It returns the final non-100 one.
// trace is optional.
function (mutable pc: &PersistConn).read_response(rc: RequestAndChan, trace: &httptrace::ClientTrace) -> (&Response, Error) {
    let mutable resp: &Response = nil
    let mutable err: Error = nil
    if trace != nil and trace.got_first_response_byte != nil {
        {
            let (peek, err) = pc.br.peek(1)
            if err == nil and peek.length() == 1 {
                trace.got_first_response_byte()
            }
        }
    }
    let mutable continue_ch = rc.continue_ch
    loop {
        (resp, err) = read_response(pc.br, rc.treq.request)
        if err != nil {
            return (resp, err)
        }
        let res_code = resp.status_code
        if continue_ch != nil and res_code == STATUS_CONTINUE {
            if trace != nil and trace.got100_continue != nil {
                trace.got100_continue()
            }
            continue_ch.send(struct {})
            continue_ch = nil
        }
        let is1xx = 100 <= res_code and res_code <= 199
        let is1xx_non_terminal = is1xx and res_code != STATUS_SWITCHING_PROTOCOLS
        if is1xx_non_terminal {
            if trace != nil and trace.got1xx_response != nil {
                {
                    let err = trace.got1xx_response(res_code, resp.header as textproto::MIMEHeader)
                    if err != nil {
                        return (nil, err)
                    }
                }
                pc.read_limit = pc.max_header_response_size()
            }
            continue
        }
        break
    }
    if resp.is_protocol_switch() {
        resp.body = new_read_write_closer_body(pc.br, pc.conn)
    }
    if continue_ch != nil {
        if resp.close or rc.treq.request.close {
            continue_ch.close()
        } else {
            continue_ch.send(struct {})
        }
    }
    resp.tls = pc.tls_state
    return (resp, err)
}

// PersistConn.wait_for_continue returns the function to block until
// any response, timeout or connection close. After any of them,
// the function returns a bool which indicates if the body should be sent.
function (pc: &PersistConn).wait_for_continue(continue_ch: Channel<struct {}>) -> () -> boolean {
    if continue_ch == nil {
        return nil
    }
    return function() -> boolean {
        let mutable timer = time::new_timer(pc.t.expect_continue_timeout)
        defer timer.stop()
        wait race {
            let (_, ok) = continue_ch.receive() => {
                return ok
            }
            timer.c.receive() => {
                return true
            }
            pc.closech.receive() => {
                return false
            }
        }
    }
}

//go:linkname new_read_write_closer_body net/http.newReadWriteCloserBody
function new_read_write_closer_body(mutable br: &bufio::Reader, rwc: io::ReadWriteCloser) -> io::ReadWriteCloser {
    let mutable body = &ReadWriteCloserBody { read_write_closer: rwc }
    if br.buffered() != 0 {
        body.br = br
    }
    return body
}

// ReadWriteCloserBody is the Response.Body type used when we want to
// give users write access to the Body through the underlying
// connection (TCP, unless using custom dialers). This is then
// the concrete type for a Response.Body on the 101 Switching
// Protocols response, as used by WebSockets, h2c, etc.
struct ReadWriteCloserBody {
    _incomparable: Incomparable,
    br: &bufio::Reader,
    export read_write_closer: io::ReadWriteCloser,
}

export function (self_recv: ReadWriteCloserBody).close() -> Error {
    return self_recv.read_write_closer.close()
}

export function (self_recv: ReadWriteCloserBody).write(p: [byte]) -> (integer, Error) {
    return self_recv.read_write_closer.write(p)
}

export function (mutable b: &ReadWriteCloserBody).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if b.br != nil {
        {
            let n = b.br.buffered()
            if p.length() > n {
                p = p[..<n]
            }
        }
        (n, err) = b.br.read(p)
        if b.br.buffered() == 0 {
            b.br = nil
        }
        return (n, err)
    }
    return b.read_write_closer.read(p)
}

export function (b: &ReadWriteCloserBody).close_write() -> Error {
    {
        let (cw, ok) = try_as<interface { function close_write() -> Error }>(b.read_write_closer)
        if ok {
            return cw.close_write()
        }
    }
    return fmt::errorf("CloseWrite: %w", err_not_supported)
}

// NothingWrittenError wraps a write errors which ended up writing zero bytes.
struct NothingWrittenError {
    error_field: Error,
}

export function (self_recv: NothingWrittenError).error() -> string {
    return self_recv.error_field.error()
}

export function (nwe: NothingWrittenError).unwrap() -> Error {
    return nwe.error_field
}

function (mutable pc: &PersistConn).write_loop() {
    defer pc.write_loop_done.close()
    loop {
        wait race {
            let mutable wr = pc.writech.receive() => {
                let start_bytes_written = pc.nwrite
                let mutable err = wr.req.request.write_inner(pc.bw, pc.is_proxy, wr.req.extra, pc.wait_for_continue(wr.continue_ch))
                {
                    let (bre, ok) = try_as<RequestBodyReadError>(err)
                    if ok {
                        err = bre.error_field
                        wr.req.set_error(err)
                    }
                }
                if err == nil {
                    err = pc.bw.flush()
                }
                if err != nil {
                    if pc.nwrite == start_bytes_written {
                        err = NothingWrittenError { error_field: err }
                    }
                }
                pc.write_err_ch.send(err)
                wr.ch.send(err)
                if err != nil {
                    pc.close(err)
                    return
                }
            }
            pc.closech.receive() => {
                return
            }
        }
    }
}

//go:linkname max_write_wait_before_conn_reuse net/http.maxWriteWaitBeforeConnReuse
// max_write_wait_before_conn_reuse is how long the a Transport RoundTrip
// will wait to see the Request's Body.Write result after getting a
// response from the server. See comments in (*persistConn).wroteRequest.
// In tests, we set this to a large value to avoid flakiness from inconsistent
// recycling of connections.
let max_write_wait_before_conn_reuse = 50 * time::MILLISECOND

// PersistConn.wrote_request is a check before recycling a connection that the previous write
// (from writeLoop above) happened and was successful.
function (pc: &PersistConn).wrote_request() -> boolean {
    wait race {
        let err = pc.write_err_ch.receive() => {
            return err == nil
        }
        _ => {
            let mutable t = time::new_timer(max_write_wait_before_conn_reuse)
            defer t.stop()
            wait race {
                let err = pc.write_err_ch.receive() => {
                    return err == nil
                }
                t.c.receive() => {
                    return false
                }
            }
        }
    }
}

// ResponseAndError is how the task reading from an HTTP/1 server
// communicates with the task doing the RoundTrip.
struct ResponseAndError {
    _incomparable: Incomparable,
    res: &Response,
    err: Error,
}

struct RequestAndChan {
    _incomparable: Incomparable,
    treq: &TransportRequest,
    ch: Channel<ResponseAndError>,
    added_gzip: boolean,
    continue_ch: Channel<struct {}>,
    caller_gone: Channel<struct {}>,
}

// A writeRequest is sent by the caller's task to the
// writeLoop's task to write a request while the read loop
// concurrently waits on both the write response and the server's
// reply.
struct WriteRequest {
    req: &TransportRequest,
    ch: Channel<Error>,
    continue_ch: Channel<struct {}>,
}

// httpTimeoutError represents a timeout.
// It implements net.Error and wraps context.DeadlineExceeded.
struct TimeoutError {
    err: string,
}

export function (e: &TimeoutError).error() -> string {
    return e.err
}

export function (e: &TimeoutError).timeout() -> boolean {
    return true
}

export function (e: &TimeoutError).temporary() -> boolean {
    return true
}

export function (e: &TimeoutError).is(err: Error) -> boolean {
    return err == context::deadline_exceeded
}

//go:linkname err_timeout net/http.errTimeout
let err_timeout: Error = &TimeoutError { err: "net/http: timeout awaiting response headers" }

//go:linkname err_request_canceled net/http.errRequestCanceled
// err_request_canceled is set to be identical to the one from h2 to facilitate
// testing.
let err_request_canceled = internal::err_request_canceled

//go:linkname err_request_canceled_conn net/http.errRequestCanceledConn
let err_request_canceled_conn = errors::new("net/http: request canceled while waiting for connection")

//go:linkname err_request_done net/http.errRequestDone
// err_request_done is used to cancel the round trip Context after a request is successfully done.
// It should not be seen by the user.
let err_request_done = errors::new("net/http: request completed")

function nop() {
}

//go:linkname test_hook_enter_round_trip net/http.testHookEnterRoundTrip
let test_hook_enter_round_trip = nop

//go:linkname test_hook_wait_res_loop net/http.testHookWaitResLoop
let test_hook_wait_res_loop = nop

//go:linkname test_hook_round_trip_retried net/http.testHookRoundTripRetried
let test_hook_round_trip_retried = nop

//go:linkname test_hook_pre_pending_dial net/http.testHookPrePendingDial
let test_hook_pre_pending_dial = nop

//go:linkname test_hook_post_pending_dial net/http.testHookPostPendingDial
let test_hook_post_pending_dial = nop

//go:linkname test_hook_mu net/http.testHookMu
let test_hook_mu: sync::Locker = FakeLocker {}

//go:linkname test_hook_read_loop_before_next_read net/http.testHookReadLoopBeforeNextRead
let test_hook_read_loop_before_next_read = nop

function (pc: &PersistConn).wait_for_availability(ctx: context::Context) -> Error {
    wait race {
        pc.availch.receive() => {
            return nil
        }
        pc.closech.receive() => {
            return pc.closed
        }
        ctx.done().receive() => {
            return ctx.err()
        }
    }
}

function (mutable pc: &PersistConn).round_trip(mutable req: &TransportRequest) -> (&Response, Error) {
    test_hook_enter_round_trip()
    pc.mu.lock()
    if pc.is_client_conn {
        if not pc.reserved {
            pc.mu.unlock()
            {
                let err = pc.wait_for_availability(req.ctx)
                if err != nil {
                    return (nil, err)
                }
            }
            pc.mu.lock()
        }
        pc.reserved = false
        pc.in_flight = true
    }
    pc.num_expected_responses += 1
    let header_fn = pc.mutate_header_func
    pc.mu.unlock()
    if header_fn != nil {
        header_fn(req.extra_headers())
    }
    let mutable requested_gzip = false
    if not pc.t.disable_compression and req.request.header.get("Accept-Encoding") == "" and req.request.header.get("Range") == "" and req.request.method != "HEAD" {
        requested_gzip = true
        req.extra_headers().set("Accept-Encoding", "gzip")
    }
    let mutable continue_ch: Channel<struct {}> = nil
    if req.request.proto_at_least(1, 1) and req.request.body != nil and req.request.expects_continue() {
        continue_ch = Channel<struct {}>::new(1)
    }
    if pc.t.disable_keep_alives and not req.request.wants_close() and not is_protocol_switch_header(req.request.header) {
        req.extra_headers().set("Connection", "close")
    }
    let gone = Channel<struct {}>::new()
    defer gone.close()
    const DEBUG_ROUND_TRIP = false
    let start_bytes_written = pc.nwrite
    let write_err_ch = Channel<Error>::new(1)
    pc.writech.send(WriteRequest { req: req, ch: write_err_ch, continue_ch: continue_ch })
    let resc = Channel<ResponseAndError>::new()
    pc.reqch.send(RequestAndChan { treq: req, ch: resc, added_gzip: requested_gzip, continue_ch: continue_ch, caller_gone: gone })
    let handle_response = function(re: ResponseAndError) -> (&Response, Error) {
        if (re.res == nil) == (re.err == nil) {
            panic(fmt::sprintf("internal error: exactly one of res or err should be set; nil=%v", re.res == nil))
        }
        if DEBUG_ROUND_TRIP {
            req.logf("resc recv: %p, %T/%#v", re.res, re.err, re.err)
        }
        if re.err != nil {
            return (nil, pc.map_round_trip_error(req, start_bytes_written, re.err))
        }
        return (re.res, nil)
    }
    let mutable resp_header_timer: Channel<time::Time> = nil
    let ctx_done_chan = req.ctx.done()
    let pc_closed = pc.closech
    loop {
        test_hook_wait_res_loop()
        wait race {
            let err = write_err_ch.receive() => {
                if DEBUG_ROUND_TRIP {
                    req.logf("writeErrCh recv: %T/%#v", err, err)
                }
                if err != nil {
                    pc.close(fmt::errorf("write error: %w", err))
                    return (nil, pc.map_round_trip_error(req, start_bytes_written, err))
                }
                {
                    let d = pc.t.response_header_timeout
                    if d > 0 {
                        if DEBUG_ROUND_TRIP {
                            req.logf("starting timer for %v", d)
                        }
                        let mutable timer = time::new_timer(d)
                        defer timer.stop()
                        resp_header_timer = timer.c
                    }
                }
            }
            pc_closed.receive() => {
                wait race {
                    let re = resc.receive() => {
                        return handle_response(re)
                    }
                    _ => {
                    }
                }
                if DEBUG_ROUND_TRIP {
                    req.logf("closech recv: %T %#v", pc.closed, pc.closed)
                }
                return (nil, pc.map_round_trip_error(req, start_bytes_written, pc.closed))
            }
            resp_header_timer.receive() => {
                if DEBUG_ROUND_TRIP {
                    req.logf("timeout waiting for response headers.")
                }
                pc.close(err_timeout)
                return (nil, err_timeout)
            }
            let re = resc.receive() => {
                return handle_response(re)
            }
            ctx_done_chan.receive() => {
                wait race {
                    let re = resc.receive() => {
                        return handle_response(re)
                    }
                    _ => {
                    }
                }
                pc.cancel_request(context::cause(req.ctx))
            }
        }
    }
}

// TLogKey is a context WithValue key for test debugging contexts containing
// a t.Logf func. See export_test.go's Request.WithT method.
struct TLogKey {}

function (mutable tr: &TransportRequest).logf(format: string, args: [any]...) {
    {
        let (logf, ok) = try_as<(string, [any]) -> unit>(tr.request.context().value(TLogKey {}))
        if ok {
            logf(time::now().format(time::RFC3339_NANO) + ": " + format, args...)
        }
    }
}

// PersistConn.mark_reused marks this connection as having been successfully used for a
// request and response.
function (mutable pc: &PersistConn).mark_reused() {
    pc.mu.lock()
    pc.reused = true
    pc.mu.unlock()
}

// PersistConn.close closes the underlying TCP connection and closes
// the pc.closech channel.
// The provided err is only for testing and debugging; in normal
// circumstances it should never be seen by users.
function (mutable pc: &PersistConn).close(err: Error) {
    pc.mu.lock()
    defer pc.mu.unlock()
    pc.close_locked(err)
}

function (mutable pc: &PersistConn).close_locked(err: Error) {
    if err == nil {
        panic("nil error")
    }
    if pc.closed == nil {
        pc.closed = err
        pc.t.dec_conns_per_host(pc.cache_key)
        if pc.alt == nil {
            if err != err_caller_owns_conn {
                pc.conn.close()
            }
            pc.closech.close()
        } else {
            {
                let (cc, ok) = try_as<io::Closer>(pc.alt)
                if ok {
                    cc.close()
                }
            }
        }
    }
    pc.mutate_header_func = nil
}

//go:linkname scheme_port net/http.schemePort
function scheme_port(scheme: string) -> string {
    when scheme is {
        "http" => {
            return "80"
        }
        "https" => {
            return "443"
        }
        "socks5" | "socks5h" => {
            return "1080"
        }
        _ => {
            return ""
        }
    }
}

//go:linkname idna_ascii_from_url net/http.idnaASCIIFromURL
function idna_ascii_from_url(mutable url: &url::URL) -> string {
    let mutable addr = url.hostname()
    {
        let (v, err) = idna_ascii(addr)
        if err == nil {
            addr = v
        }
    }
    return addr
}

//go:linkname canonical_addr net/http.canonicalAddr
// canonical_addr returns url.Host but always with a ":port" suffix.
function canonical_addr(mutable url: &url::URL) -> string {
    let mutable port = url.port()
    if port == "" {
        port = scheme_port(url.scheme)
    }
    return net::join_host_port(idna_ascii_from_url(url), port)
}

// BodyEOFSignal is used by the HTTP/1 transport when reading response
// bodies to make sure we see the end of a response body before
// proceeding and reading on the connection again.
// It wraps a ReadCloser but runs fn (if non-nil) at most
// once, right before its final (error-producing) Read or Close call
// returns. fn should return the new error to return from Read or Close.
// If earlyCloseFn is non-nil and Close is called before any final error from
// Read is seen, earlyCloseFn is called instead of fn, and its return value is
// the return value from Close.
struct BodyEOFSignal {
    body: io::ReadCloser,
    mu: sync::Mutex,
    closed: boolean,
    rerr: Error,
    fn: (Error) -> Error,
    early_close_fn: () -> Error,
}

//go:linkname err_read_on_closed_res_body net/http.errReadOnClosedResBody
let err_read_on_closed_res_body = errors::new("http: read on closed response body")

//go:linkname err_concurrent_read_on_res_body net/http.errConcurrentReadOnResBody
let err_concurrent_read_on_res_body = errors::new("http: concurrent read on response body")

export function (mutable es: &BodyEOFSignal).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    es.mu.lock()
    let closed = es.closed
    let rerr = es.rerr
    es.mu.unlock()
    if closed {
        return (0, err_read_on_closed_res_body)
    }
    if rerr != nil {
        return (0, rerr)
    }
    (n, err) = es.body.read(p)
    if err != nil {
        es.mu.lock()
        defer es.mu.unlock()
        if es.rerr == nil {
            es.rerr = err
        }
        err = es.condfn(err)
    }
    return (n, err)
}

export function (mutable es: &BodyEOFSignal).close() -> Error {
    es.mu.lock()
    defer es.mu.unlock()
    if es.closed {
        return nil
    }
    es.closed = true
    if es.early_close_fn != nil and es.rerr == nil {
        let early_close_fn = es.early_close_fn
        es.early_close_fn = nil
        es.fn = nil
        return early_close_fn()
    }
    if es.rerr != nil and es.rerr != io::eof {
        return nil
    }
    let err = es.body.close()
    return es.condfn(err)
}

// caller must hold es.mu.
function (mutable es: &BodyEOFSignal).condfn(err: Error) -> Error {
    if es.fn == nil {
        return err
    }
    let fn = es.fn
    es.fn = nil
    es.early_close_fn = nil
    return fn(err)
}

// GzipReader wraps a response body so it can lazily
// get gzip.Reader from the pool on the first call to Read.
// After Close is called it puts gzip.Reader to the pool immediately
// if there is no Read in progress or later when Read completes.
struct GzipReader {
    _incomparable: Incomparable,
    body: &BodyEOFSignal,
    mu: sync::Mutex,
    zr: &gzip::Reader,
    zerr: Error,
}

struct EofReader {}

export function (EofReader).read(_: [byte]) -> (integer, Error) {
    return (0, io::eof)
}

export function (EofReader).read_byte() -> (byte, Error) {
    return (0, io::eof)
}

//go:linkname gzip_pool net/http.gzipPool
let mutable gzip_pool = sync::Pool { new: function() -> any {
    return &gzip::Reader {}
} }

//go:linkname gzip_pool_get net/http.gzipPoolGet
// gzip_pool_get gets a gzip.Reader from the pool and resets it to read from r.
function gzip_pool_get(r: io::Reader) -> (&gzip::Reader, Error) {
    let mutable zr = assert_as<&gzip::Reader>(gzip_pool.get())
    {
        let err = zr.reset(r)
        if err != nil {
            gzip_pool_put(zr)
            return (nil, err)
        }
    }
    return (zr, nil)
}

//go:linkname gzip_pool_put net/http.gzipPoolPut
// gzip_pool_put puts a gzip.Reader back into the pool.
function gzip_pool_put(mutable zr: &gzip::Reader) {
    let r: flate::Reader = EofReader {}
    zr.reset(r)
    gzip_pool.put(zr)
}

// GzipReader.acquire returns a gzip.Reader for reading response body.
// The reader must be released after use.
function (mutable gz: &GzipReader).acquire() -> (&gzip::Reader, Error) {
    gz.mu.lock()
    defer gz.mu.unlock()
    if gz.zerr != nil {
        return (nil, gz.zerr)
    }
    if gz.zr == nil {
        gz.zerr = err_concurrent_read_on_res_body
        gz.mu.unlock()
        let (zr, err) = gzip_pool_get(gz.body)
        gz.mu.lock()
        if gz.zerr != err_concurrent_read_on_res_body {
            if zr != nil {
                gzip_pool_put(zr)
            }
            return (nil, gz.zerr)
        }
        (gz.zr, gz.zerr) = (zr, err)
        if gz.zerr != nil {
            return (nil, gz.zerr)
        }
    }
    let ret = gz.zr
    (gz.zr, gz.zerr) = (nil, err_concurrent_read_on_res_body)
    return (ret, nil)
}

// GzipReader.release returns the gzip.Reader to the pool if Close was called during Read.
function (mutable gz: &GzipReader).release(zr: &gzip::Reader) {
    gz.mu.lock()
    defer gz.mu.unlock()
    if gz.zerr == err_concurrent_read_on_res_body {
        (gz.zr, gz.zerr) = (zr, nil)
    } else {
        gzip_pool_put(zr)
    }
}

// GzipReader.close_inner returns the gzip.Reader to the pool immediately or
// signals release to do so after Read completes.
function (mutable gz: &GzipReader).close_inner() {
    gz.mu.lock()
    defer gz.mu.unlock()
    if gz.zerr == nil and gz.zr != nil {
        gzip_pool_put(gz.zr)
        gz.zr = nil
    }
    gz.zerr = err_read_on_closed_res_body
}

export function (mutable gz: &GzipReader).read(p: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable zr: &gzip::Reader = nil
    (zr, err) = gz.acquire()
    if err != nil {
        return (0, err)
    }
    defer gz.release(zr)
    return zr.read(p)
}

export function (mutable gz: &GzipReader).close() -> Error {
    gz.close_inner()
    return gz.body.close()
}

struct TlsHandshakeTimeoutError {}

export function (TlsHandshakeTimeoutError).timeout() -> boolean {
    return true
}

export function (TlsHandshakeTimeoutError).temporary() -> boolean {
    return true
}

export function (TlsHandshakeTimeoutError).error() -> string {
    return "net/http: TLS handshake timeout"
}

// FakeLocker is a sync.Locker which does nothing. It's used to guard
// test-only fields when not under test, to avoid runtime atomic
// overhead.
struct FakeLocker {}

export function (FakeLocker).lock() {
}

export function (FakeLocker).unlock() {
}

// clone_tls_config returns a shallow clone of cfg, or a new zero tls.Config if
// cfg is nil. This is safe to call even if cfg is in active use by a TLS
// client or server.
// cloneTLSConfig should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/searKing/golang
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname clone_tls_config net/http.cloneTLSConfig
function clone_tls_config(mutable cfg: &tls::Config) -> &tls::Config {
    if cfg == nil {
        return &tls::Config {}
    }
    return cfg.clone()
}

struct ConnLRU {
    ll: &list::List,
    m: {&PersistConn: &list::Element},
}

// ConnLRU.add adds pc to the head of the linked list.
function (mutable cl: &ConnLRU).add(pc: &PersistConn) {
    if cl.ll == nil {
        cl.ll = list::new()
        cl.m = ({&PersistConn: &list::Element})::new()
    }
    let ele = cl.ll.push_front(pc)
    {
        let (_, ok) = cl.m[pc]
        if ok {
            panic("persistConn was already in LRU")
        }
    }
    cl.m[pc] = ele
}

function (mutable cl: &ConnLRU).remove_oldest() -> &PersistConn {
    let ele = cl.ll.back()
    let pc = assert_as<&PersistConn>(ele.value)
    cl.ll.remove(ele)
    cl.m.remove(pc)
    return pc
}

// ConnLRU.remove removes pc from cl.
function (mutable cl: &ConnLRU).remove(pc: &PersistConn) {
    {
        let (ele, ok) = cl.m[pc]
        if ok {
            cl.ll.remove(ele)
            cl.m.remove(pc)
        }
    }
}

// ConnLRU.len returns the number of items in the cache.
function (cl: &ConnLRU).len() -> integer {
    return cl.m.length()
}
