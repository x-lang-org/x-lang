// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// HTTP reverse proxy handler

// Translated from go1.27.5 src/net/http/httputil/reverseproxy.go
module httputil

import context
import errors
import fmt
import internal.godebug
import internal.mediatype
import io
import log
import net
import net.http
import net.http.httptrace
import net.http.internal.ascii
import net.textproto
import net.url
import strings
import sync
import time
import "golang.org/x/net/http/httpguts"

// A ProxyRequest contains a request to be rewritten by a `ReverseProxy`.
export struct ProxyRequest {
    export in: &http::Request,
    export out: &http::Request,
}

// ProxyRequest.set_url routes the outbound request to the scheme, host, and base path
// provided in target. If the target's path is "/base" and the incoming
// request was for "/dir", the target request will be for "/base/dir".
// To route requests without joining the incoming path,
// set r.Out.URL directly.
// SetURL rewrites the outbound Host header to match the target's host.
// To preserve the inbound request's Host header (the default behavior
// of `new_single_host_reverse_proxy`):
// rewriteFunc := func(r *httputil.ProxyRequest) {
// r.SetURL(url)
// r.Out.Host = r.In.Host
// }
export function (mutable r: &ProxyRequest).set_url(target: &url::URL) {
    rewrite_request_url(r.out, target)
    r.out.host = ""
}

// ProxyRequest.set_x_forwarded sets the X-Forwarded-For, X-Forwarded-Host, and
// X-Forwarded-Proto headers of the outbound request.
// - The X-Forwarded-For header is set to the client IP address.
// - The X-Forwarded-Host header is set to the host name requested
// by the client.
// - The X-Forwarded-Proto header is set to "http" or "https", depending
// on whether the inbound request was made on a TLS-enabled connection.
// If the outbound request contains an existing X-Forwarded-For header,
// SetXForwarded appends the client IP address to it. To append to the
// inbound request's X-Forwarded-For header (the default behavior of
// `ReverseProxy` when using a Director function), copy the header
// from the inbound request before calling SetXForwarded:
// rewriteFunc := func(r *httputil.ProxyRequest) {
// r.Out.Header["X-Forwarded-For"] = r.In.Header["X-Forwarded-For"]
// r.SetXForwarded()
// }
export function (r: &ProxyRequest).set_x_forwarded() {
    let (mutable client_ip, _, err) = net::split_host_port(r.in.remote_addr)
    if err == nil {
        let prior = r.out.header["X-Forwarded-For"]
        if prior.length() > 0 {
            client_ip = strings::join(prior, ", ") + ", " + client_ip
        }
        r.out.header.set("X-Forwarded-For", client_ip)
    } else {
        r.out.header.del("X-Forwarded-For")
    }
    r.out.header.set("X-Forwarded-Host", r.in.host)
    if r.in.tls == nil {
        r.out.header.set("X-Forwarded-Proto", "http")
    } else {
        r.out.header.set("X-Forwarded-Proto", "https")
    }
}

// ReverseProxy is an HTTP Handler that takes an incoming request and
// sends it to another server, proxying the response back to the
// client.
// 1xx responses are forwarded to the client if the underlying
// transport supports ClientTrace.Got1xxResponse.
// Hop-by-hop headers (see RFC 9110, section 7.6.1), including
// Connection, Proxy-Connection, Keep-Alive, Proxy-Authenticate,
// Proxy-Authorization, TE, Trailer, Transfer-Encoding, and Upgrade,
// are removed from client requests and backend responses.
// The Rewrite function may be used to add hop-by-hop headers to the request,
// and the ModifyResponse function may be used to remove them from the response.
export struct ReverseProxy {
    export rewrite: (&ProxyRequest) -> unit,
    export transport: http::RoundTripper,
    export flush_interval: time::Duration,
    export error_log: &log::Logger,
    export buffer_pool: BufferPool,
    export modify_response: (&http::Response) -> Error,
    export error_handler: (http::ResponseWriter, &http::Request, Error) -> unit,
    export director: (&http::Request) -> unit,
}

// A BufferPool is an interface for getting and returning temporary
// byte slices for use by `io::copy_buffer`.
export interface BufferPool {
    function get() -> [byte]
    function put(_: [byte])
}

function single_joining_slash(a: string, b: string) -> string {
    let aslash = strings::has_suffix(a, "/")
    let bslash = strings::has_prefix(b, "/")
    when {
        aslash and bslash => {
            return a + b[1..]
        }
        not aslash and not bslash => {
            return a + "/" + b
        }
    }
    return a + b
}

function join_url_path(mutable a: &url::URL, mutable b: &url::URL) -> (string, string) {
    if a.raw_path == "" and b.raw_path == "" {
        return (single_joining_slash(a.path, b.path), "")
    }
    let apath = a.escaped_path()
    let bpath = b.escaped_path()
    let aslash = strings::has_suffix(apath, "/")
    let bslash = strings::has_prefix(bpath, "/")
    when {
        aslash and bslash => {
            return (a.path + b.path[1..], apath + bpath[1..])
        }
        not aslash and not bslash => {
            return (a.path + "/" + b.path, apath + "/" + bpath)
        }
    }
    return (a.path + b.path, apath + bpath)
}

// new_single_host_reverse_proxy returns a new `ReverseProxy` that routes
// URLs to the scheme, host, and base path provided in target. If the
// target's path is "/base" and the incoming request was for "/dir",
// the target request will be for /base/dir.
// NewSingleHostReverseProxy does not rewrite the Host header.
// For backwards compatibility reasons, NewSingleHostReverseProxy
// returns a ReverseProxy using the deprecated Director function.
// This proxy preserves X-Forwarded-* headers sent by the client.
// To customize the ReverseProxy behavior beyond what
// NewSingleHostReverseProxy provides, use ReverseProxy directly
// with a Rewrite function. The ProxyRequest SetURL method
// may be used to route the outbound request. (Note that SetURL,
// unlike NewSingleHostReverseProxy, rewrites the Host header
// of the outbound request by default.)
// proxy := &ReverseProxy{
// Rewrite: func(r *ProxyRequest) {
// r.SetURL(target)
// r.Out.Host = r.In.Host // if desired
// },
// }
export function new_single_host_reverse_proxy(target: &url::URL) -> &ReverseProxy {
    let director = function(req: &http::Request) {
        rewrite_request_url(req, target)
    }
    return &ReverseProxy { director: director }
}

function rewrite_request_url(mutable req: &http::Request, target: &url::URL) {
    let target_query = target.raw_query
    req.url.scheme = target.scheme
    req.url.host = target.host
    (req.url.path, req.url.raw_path) = join_url_path(target, req.url)
    if target_query == "" or req.url.raw_query == "" {
        req.url.raw_query = target_query + req.url.raw_query
    } else {
        req.url.raw_query = target_query + "&" + req.url.raw_query
    }
}

function copy_header(dst: http::Header, src: http::Header) {
    for (k, vv) in src {
        for v in vv {
            dst.add(k, v)
        }
    }
}

// Hop-by-hop headers. These are removed when sent to the backend.
// As of RFC 7230, hop-by-hop headers are required to appear in the
// Connection header field. These are the headers defined by the
// obsoleted RFC 2616 (section 13.5.1) and are used for backward
// compatibility.
let hop_headers = [
    "Connection", "Proxy-Connection", "Keep-Alive", "Proxy-Authenticate",
    "Proxy-Authorization", "Te", "Trailer", "Transfer-Encoding", "Upgrade"
]

function (mutable p: &ReverseProxy).default_error_handler(rw: http::ResponseWriter, req: &http::Request, err: Error) {
    p.logf("http: proxy error: %v", err)
    rw.write_header(http::STATUS_BAD_GATEWAY)
}

function (p: &ReverseProxy).get_error_handler() -> (http::ResponseWriter, &http::Request, Error) -> unit {
    if p.error_handler != nil {
        return p.error_handler
    }
    return p.default_error_handler
}

// ReverseProxy.modify_response_inner conditionally runs the optional ModifyResponse hook
// and reports whether the request should proceed.
function (mutable p: &ReverseProxy).modify_response_inner(rw: http::ResponseWriter, res: &http::Response, req: &http::Request) -> boolean {
    if p.modify_response == nil {
        return true
    }
    {
        let err = p.modify_response(res)
        if err != nil {
            res.body.close()
            p.get_error_handler()(rw, req, err)
            return false
        }
    }
    return true
}

export function (mutable p: &ReverseProxy).serve_http(rw: http::ResponseWriter, mutable req: &http::Request) {
    let mutable transport = p.transport
    if transport == nil {
        transport = http::default_transport
    }
    let mutable ctx = req.context()
    if ctx.done() != nil {
    } else {
        {
            let (cn, ok) = try_as<http::CloseNotifier>(rw)
            if ok {
                let mutable cancel: context::CancelFunc = nil
                (ctx, cancel) = context::with_cancel(ctx)
                defer cancel()
                let notify_chan = cn.close_notify()
                concurrently { function() {
                    wait race {
                        notify_chan.receive() => {
                            cancel()
                        }
                        ctx.done().receive() => {
                        }
                    }
                }() }
            }
        }
    }
    let mutable outreq = req.clone(ctx)
    if req.content_length == 0 {
        outreq.body = nil
    }
    if outreq.body != nil {
        defer outreq.body.close()
    }
    if outreq.header == nil {
        outreq.header = http::Header::new()
    }
    if (p.director != nil) == (p.rewrite != nil) {
        p.get_error_handler()(rw, req, errors::new("ReverseProxy must have exactly one of Director or Rewrite set"))
        return
    }
    if p.director != nil {
        p.director(outreq)
        if outreq.form != nil {
            outreq.url.raw_query = clean_query_params(outreq.url.raw_query)
        }
    }
    outreq.close = false
    let req_up_type = upgrade_type(outreq.header)
    if not ascii::is_print(req_up_type) {
        p.get_error_handler()(rw, req, fmt::errorf("client tried to switch to invalid protocol %q", req_up_type))
        return
    }
    remove_hop_by_hop_headers(outreq.header)
    if httpguts::header_values_contains_token(req.header["Te"], "trailers") {
        outreq.header.set("Te", "trailers")
    }
    if req_up_type != "" {
        outreq.header.set("Connection", "Upgrade")
        outreq.header.set("Upgrade", req_up_type)
    }
    if p.rewrite != nil {
        outreq.header.del("Forwarded")
        outreq.header.del("X-Forwarded-For")
        outreq.header.del("X-Forwarded-Host")
        outreq.header.del("X-Forwarded-Proto")
        outreq.url.raw_query = clean_query_params(outreq.url.raw_query)
        let pr = &ProxyRequest { in: req, out: outreq }
        p.rewrite(pr)
        outreq = pr.out
    } else {
        {
            let (mutable client_ip, _, err) = net::split_host_port(req.remote_addr)
            if err == nil {
                let (prior, ok) = outreq.header["X-Forwarded-For"]
                let omit = ok and prior == nil
                if prior.length() > 0 {
                    client_ip = strings::join(prior, ", ") + ", " + client_ip
                }
                if not omit {
                    outreq.header.set("X-Forwarded-For", client_ip)
                }
            }
        }
    }
    if outreq.method == "CONNECT" {
        let err = errors::new("client sent unsupported CONNECT request")
        if p.error_handler != nil {
            p.error_handler(rw, outreq, err)
        } else {
            p.logf("http: proxy error: %v", err)
            rw.write_header(http::STATUS_METHOD_NOT_ALLOWED)
        }
        return
    }
    {
        let (_, ok) = outreq.header["User-Agent"]
        if not ok {
            outreq.header.set("User-Agent", "")
        }
    }
    let mutable round_trip_mutex = sync::Mutex {}
    let mutable round_trip_done: boolean = false
    let trace = &httptrace::ClientTrace { got1xx_response: function(code: integer, header: textproto::MIMEHeader) -> Error {
        round_trip_mutex.lock()
        defer round_trip_mutex.unlock()
        if round_trip_done {
            return nil
        }
        let h = rw.header()
        copy_header(h, header as http::Header)
        rw.write_header(code)
        h.clear()
        return nil
    } }
    outreq = outreq.with_context(httptrace::with_client_trace(outreq.context(), trace))
    let (res, mutable err) = transport.round_trip(outreq)
    round_trip_mutex.lock()
    round_trip_done = true
    round_trip_mutex.unlock()
    if err != nil {
        p.get_error_handler()(rw, outreq, err)
        return
    }
    if res.status_code == http::STATUS_SWITCHING_PROTOCOLS {
        if not p.modify_response_inner(rw, res, outreq) {
            return
        }
        p.handle_upgrade_response(rw, outreq, res)
        return
    }
    remove_hop_by_hop_headers(res.header)
    if not p.modify_response_inner(rw, res, outreq) {
        return
    }
    copy_header(rw.header(), res.header)
    let announced_trailers = res.trailer.length()
    if announced_trailers > 0 {
        let mutable trailer_keys = ([string])::with_capacity(res.trailer.length())
        for k in res.trailer.keys() {
            trailer_keys = trailer_keys.appending(k)
        }
        rw.header().add("Trailer", strings::join(trailer_keys, ", "))
    }
    rw.write_header(res.status_code)
    err = p.copy_response(rw, res.body, p.flush_interval_inner(res))
    if err != nil {
        defer res.body.close()
        if not should_panic_on_copy_error(req) {
            p.logf("suppressing panic for copyResponse error in test; copy error: %v", err)
            return
        }
        panic(http::err_abort_handler)
    }
    res.body.close()
    if res.trailer.length() > 0 {
        http::new_response_controller(rw).flush()
    }
    if res.trailer.length() == announced_trailers {
        copy_header(rw.header(), res.trailer)
        return
    }
    for (k, vv) in res.trailer {
        k = http::TRAILER_PREFIX + k
        for v in vv {
            rw.header().add(k, v)
        }
    }
}

let mutable in_our_tests: boolean

// should_panic_on_copy_error reports whether the reverse proxy should
// panic with http.ErrAbortHandler. This is the right thing to do by
// default, but Go 1.10 and earlier did not, so existing unit tests
// weren't expecting panics. Only panic in our own tests, or when
// running under the HTTP server.
function should_panic_on_copy_error(mutable req: &http::Request) -> boolean {
    if in_our_tests {
        return true
    }
    if req.context().value(http::server_context_key) != nil {
        return true
    }
    return false
}

// remove_hop_by_hop_headers removes hop-by-hop headers.
function remove_hop_by_hop_headers(h: http::Header) {
    for f in h["Connection"] {
        for sf in strings::split_seq(f, ",") {
            {
                sf = textproto::trim_string(sf)
                if sf != "" {
                    h.del(sf)
                }
            }
        }
    }
    for f in hop_headers {
        h.del(f)
    }
}

// ReverseProxy.flush_interval_inner returns the p.FlushInterval value, conditionally
// overriding its value for a specific request/response.
function (p: &ReverseProxy).flush_interval_inner(res: &http::Response) -> time::Duration {
    let res_ct = res.header.get("Content-Type")
    {
        let (base_ct, _, _) = mediatype::parse(res_ct)
        if base_ct == "text/event-stream" {
            return -1
        }
    }
    if res.content_length == -1 {
        return -1
    }
    return p.flush_interval
}

function (mutable p: &ReverseProxy).copy_response(dst: http::ResponseWriter, src: io::Reader, flush_interval: time::Duration) -> Error {
    let mutable w: io::Writer = dst
    if flush_interval != 0 {
        let mutable mlw = &MaxLatencyWriter { dst: dst, flush: http::new_response_controller(dst).flush, latency: flush_interval }
        defer mlw.stop()
        mlw.flush_pending = true
        mlw.t = time::after_func(flush_interval, mlw.delayed_flush)
        w = mlw
    }
    let mutable buf: [byte] = nil
    if p.buffer_pool != nil {
        buf = p.buffer_pool.get()
        defer p.buffer_pool.put(buf)
    }
    let (_, err) = p.copy_buffer(w, src, buf)
    return err
}

// ReverseProxy.copy_buffer returns any write errors or non-EOF read errors, and the amount
// of bytes written.
function (mutable p: &ReverseProxy).copy_buffer(dst: io::Writer, src: io::Reader, mutable buf: [byte]) -> (int64, Error) {
    if buf.length() == 0 {
        buf = ([byte])::with_length(32 * 1024)
    }
    let mutable written: int64 = 0
    loop {
        let (nr, mutable rerr) = src.read(buf)
        if rerr != nil and rerr != io::eof and rerr != context::canceled {
            p.logf("httputil: ReverseProxy read error during body copy: %v", rerr)
        }
        if nr > 0 {
            let (nw, werr) = dst.write(buf[..<nr])
            if nw > 0 {
                written += nw as int64
            }
            if werr != nil {
                return (written, werr)
            }
            if nr != nw {
                return (written, io::err_short_write)
            }
        }
        if rerr != nil {
            if rerr == io::eof {
                rerr = nil
            }
            return (written, rerr)
        }
    }
}

function (mutable p: &ReverseProxy).logf(format: string, args: [any]...) {
    if p.error_log != nil {
        p.error_log.printf(format, args...)
    } else {
        log::printf(format, args...)
    }
}

struct MaxLatencyWriter {
    dst: io::Writer,
    flush: () -> Error,
    latency: time::Duration,
    mu: sync::Mutex,
    t: &time::Timer,
    flush_pending: boolean,
}

export function (mutable m: &MaxLatencyWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    m.mu.lock()
    defer m.mu.unlock()
    (n, err) = m.dst.write(p)
    if m.latency < 0 {
        m.flush()
        return (n, err)
    }
    if m.flush_pending {
        return (n, err)
    }
    if m.t == nil {
        m.t = time::after_func(m.latency, m.delayed_flush)
    } else {
        m.t.reset(m.latency)
    }
    m.flush_pending = true
    return (n, err)
}

function (mutable m: &MaxLatencyWriter).delayed_flush() {
    m.mu.lock()
    defer m.mu.unlock()
    if not m.flush_pending {
        return
    }
    m.flush()
    m.flush_pending = false
}

function (mutable m: &MaxLatencyWriter).stop() {
    m.mu.lock()
    defer m.mu.unlock()
    m.flush_pending = false
    if m.t != nil {
        m.t.stop()
    }
}

function upgrade_type(h: http::Header) -> string {
    if not httpguts::header_values_contains_token(h["Connection"], "Upgrade") {
        return ""
    }
    return h.get("Upgrade")
}

function (mutable p: &ReverseProxy).handle_upgrade_response(rw: http::ResponseWriter, mutable req: &http::Request, mutable res: &http::Response) {
    let req_up_type = upgrade_type(req.header)
    let res_up_type = upgrade_type(res.header)
    if not ascii::is_print(res_up_type) {
        p.get_error_handler()(rw, req, fmt::errorf("backend tried to switch to invalid protocol %q", res_up_type))
        return
    }
    if not ascii::equal_fold(req_up_type, res_up_type) {
        p.get_error_handler()(rw, req, fmt::errorf("backend tried to switch protocol %q when %q was requested", res_up_type, req_up_type))
        return
    }
    let (back_conn, ok) = try_as<io::ReadWriteCloser>(res.body)
    if not ok {
        p.get_error_handler()(rw, req, fmt::errorf("internal error: 101 switching protocols response with non-writable body"))
        return
    }
    let mutable rc = http::new_response_controller(rw)
    let (conn, mutable brw, hijack_err) = rc.hijack()
    if errors::is(hijack_err, http::err_not_supported) {
        p.get_error_handler()(rw, req, fmt::errorf("can't switch protocols using non-Hijacker ResponseWriter type %T", rw))
        return
    }
    let back_conn_close_ch = Channel<boolean>::new()
    concurrently { function() {
        wait race {
            req.context().done().receive() => {
            }
            back_conn_close_ch.receive() => {
            }
        }
        back_conn.close()
    }() }
    defer back_conn_close_ch.close()
    if hijack_err != nil {
        p.get_error_handler()(rw, req, fmt::errorf("Hijack failed on protocol switch: %v", hijack_err))
        return
    }
    defer conn.close()
    copy_header(rw.header(), res.header)
    res.header = rw.header()
    res.body = nil
    {
        let err = res.write(brw)
        if err != nil {
            p.get_error_handler()(rw, req, fmt::errorf("response write: %v", err))
            return
        }
    }
    {
        let err = brw.writer.flush()
        if err != nil {
            p.get_error_handler()(rw, req, fmt::errorf("response flush: %v", err))
            return
        }
    }
    let errc = Channel<Error>::new(1)
    let spc = SwitchProtocolCopier { user: conn, backend: back_conn }
    concurrently { spc.copy_to_backend(errc) }
    concurrently { spc.copy_from_backend(errc) }
    let mutable err = errc.receive()
    if err == nil {
        err = errc.receive()
    }
}

let err_copy_done = errors::new("hijacked connection copy complete")

// SwitchProtocolCopier exists so tasks proxying data back and
// forth have nice names in stacks.
struct SwitchProtocolCopier {
    user: io::ReadWriter,
    backend: io::ReadWriter,
}

function (c: SwitchProtocolCopier).copy_from_backend(errc: Channel<Error>) {
    {
        let (_, err) = io::copy(c.user, c.backend)
        if err != nil {
            errc.send(err)
            return
        }
    }
    {
        let (wc, ok) = try_as<interface { function close_write() -> Error }>(c.user)
        if ok {
            errc.send(wc.close_write())
            return
        }
    }
    errc.send(err_copy_done)
}

function (c: SwitchProtocolCopier).copy_to_backend(errc: Channel<Error>) {
    {
        let (_, err) = io::copy(c.backend, c.user)
        if err != nil {
            errc.send(err)
            return
        }
    }
    {
        let (wc, ok) = try_as<interface { function close_write() -> Error }>(c.backend)
        if ok {
            errc.send(wc.close_write())
            return
        }
    }
    errc.send(err_copy_done)
}

let mutable urlmaxqueryparams = godebug::new("urlmaxqueryparams")

// Keep this in sync with net/url.
const DEFAULT_MAX_PARAMS = 10000

function clean_query_params(s: string) -> string {
    let reencode = function(s: string) -> string {
        let (v, _) = url::parse_query(s)
        return v.encode()
    }
    if urlmaxqueryparams.value() != "" {
        return reencode(s)
    }
    {
        let num_params = strings::count(s, "&") + 1
        if num_params > DEFAULT_MAX_PARAMS {
            return reencode(s)
        }
    }
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                ';' => {
                    return reencode(s)
                }
                '%' => {
                    if i + 2 >= s.length() or not ishex(s[i + 1]) or not ishex(s[i + 2]) {
                        return reencode(s)
                    }
                    i += 3
                }
                _ => {
                    i += 1
                }
            }
        }
    }
    return s
}

function ishex(c: byte) -> boolean {
    when {
        '0' <= c and c <= '9' => {
            return true
        }
        'a' <= c and c <= 'f' => {
            return true
        }
        'A' <= c and c <= 'F' => {
            return true
        }
    }
    return false
}
