// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// HTTP client. See RFC 7230 through 7235.
//
// This is the high-level Client interface.
// The low-level implementation is in transport.go.

// Translated from go1.27.5 src/net/http/client.go
module http

import context
import crypto.tls
import encoding.base64
import errors
import fmt
import io
import log
import net.http.internal.ascii
import net.url
import reflect
import slices
import strings
import sync
import sync.atomic
import time
import "golang.org/x/net/http/httpguts"

// A Client is an HTTP client. Its zero value (`default_client`) is a
// usable client that uses `default_transport`.
// The `Client.transport` typically has internal state (cached TCP
// connections), so Clients should be reused instead of created as
// needed. Clients are safe for concurrent use by multiple tasks.
// A Client is higher-level than a `RoundTripper` (such as `Transport`)
// and additionally handles HTTP details such as cookies and
// redirects.
// When following redirects, the Client will forward all headers set on the
// initial `Request` except:
// - when forwarding sensitive headers like "Authorization",
// "WWW-Authenticate", and "Cookie" to untrusted targets.
// These headers will be ignored when following a redirect to a domain
// that is not a subdomain match or exact match of the initial domain.
// For example, a redirect from "foo.com" to either "foo.com" or "sub.foo.com"
// will forward the sensitive headers, but a redirect to "bar.com" will not.
// - when forwarding the "Cookie" header with a non-nil cookie Jar.
// Since each redirect may mutate the state of the cookie jar,
// a redirect may possibly alter a cookie set in the initial request.
// When forwarding the "Cookie" header, any mutated cookies will be omitted,
// with the expectation that the Jar will insert those mutated cookies
// with the updated values (assuming the origin matches).
// If Jar is nil, the initial cookies are forwarded without change.
export struct Client {
    export transport: RoundTripper,
    export check_redirect: (&Request, [&Request]) -> Error,
    export jar: CookieJar,
    export timeout: time::Duration,
}

// default_client is the default `Client` and is used by `get`, `head`, and `post`.
export let mutable default_client = &Client {}

// RoundTripper is an interface representing the ability to execute a
// single HTTP transaction, obtaining the `Response` for a given `Request`.
// A RoundTripper must be safe for concurrent use by multiple
// tasks.
export interface RoundTripper {
    function round_trip(_: &Request) -> (&Response, Error)
}

// referer_for_url returns a referer without any authentication info or
// an empty string if lastReq scheme is https and newReq scheme is http.
// If the referer was explicitly set, then it will continue to be used.
function referer_for_url(mutable last_req: &url::URL, new_req: &url::URL, explicit_ref: string) -> string {
    if last_req.scheme == "https" and new_req.scheme == "http" {
        return ""
    }
    if explicit_ref != "" {
        return explicit_ref
    }
    let mutable referer = last_req.string()
    if last_req.user != nil {
        let auth = last_req.user.string() + "@"
        referer = strings::replace(referer, auth, "", 1)
    }
    return referer
}

// didTimeout is non-nil only if err != nil.
function (mutable c: &Client).send(mutable req: &Request, deadline: time::Time) -> (&Response, () -> boolean, Error) {
    let mutable resp: &Response = nil
    let mutable did_timeout: () -> boolean = nil
    let mutable err: Error = nil
    let mutable cookie_url = req.url
    if req.host != "" {
        cookie_url = clone_url(cookie_url)
        cookie_url.host = req.host
    }
    if c.jar != nil {
        for cookie in c.jar.cookies(cookie_url) {
            req.add_cookie(cookie)
        }
    }
    (resp, did_timeout, err) = send(req, c.transport_inner(), deadline)
    if err != nil {
        return (nil, did_timeout, err)
    }
    if c.jar != nil {
        {
            let rc = resp.cookies()
            if rc.length() > 0 {
                c.jar.set_cookies(cookie_url, rc)
            }
        }
    }
    return (resp, nil, nil)
}

function (c: &Client).deadline() -> time::Time {
    if c.timeout > 0 {
        return time::now().add(c.timeout)
    }
    return time::Time {}
}

function (c: &Client).transport_inner() -> RoundTripper {
    if c.transport != nil {
        return c.transport
    }
    return default_transport
}

// err_scheme_mismatch is returned when a server returns an HTTP response to an HTTPS client.
export let err_scheme_mismatch = errors::new("http: server gave HTTP response to HTTPS client")

// send issues an HTTP request.
// Caller should close resp.Body when done reading from it.
function send(ireq: &Request, rt: RoundTripper, deadline: time::Time) -> (&Response, () -> boolean, Error) {
    let mutable resp: &Response = nil
    let mutable did_timeout: () -> boolean = nil
    let mutable err: Error = nil
    let mutable req = ireq
    if rt == nil {
        req.close_body()
        return (nil, always_false, errors::new("http: no Client.Transport or DefaultTransport"))
    }
    if req.url == nil {
        req.close_body()
        return (nil, always_false, errors::new("http: nil Request.URL"))
    }
    if req.request_uri != "" {
        req.close_body()
        return (nil, always_false, errors::new("http: Request.RequestURI can't be set in client requests"))
    }
    let fork_req = function() {
        if ireq == req {
            req = &Request {}
            *req = *ireq
        }
    }
    if req.header == nil {
        fork_req()
        req.header = Header::new()
    }
    {
        let mutable u = req.url.user
        if u != nil and req.header.get("Authorization") == "" {
            let username = u.username()
            let (password, _) = u.password()
            fork_req()
            req.header = clone_or_make_header(ireq.header)
            req.header.set("Authorization", "Basic " + basic_auth(username, password))
        }
    }
    if not deadline.is_zero() {
        fork_req()
    }
    let mutable stop_timer: () -> unit = nil
    (stop_timer, did_timeout) = set_request_cancel(req, rt, deadline)
    (resp, err) = rt.round_trip(req)
    if err != nil {
        stop_timer()
        if resp != nil {
            log::printf("RoundTripper returned a response & error; ignoring response")
        }
        {
            let (tls_err, ok) = try_as<tls::RecordHeaderError>(err)
            if ok {
                if tls_err.record_header[..] as string == "HTTP/" {
                    err = err_scheme_mismatch
                }
            }
        }
        return (nil, did_timeout, err)
    }
    if resp == nil {
        return (nil, did_timeout, fmt::errorf("http: RoundTripper implementation (%T) returned a nil *Response with a nil error", rt))
    }
    if resp.body == nil {
        if resp.content_length > 0 and req.method != "HEAD" {
            return (nil, did_timeout, fmt::errorf("http: RoundTripper implementation (%T) returned a *Response with content length %d but a nil Body", rt, resp.content_length))
        }
        resp.body = io::nop_closer(strings::new_reader(""))
    }
    if not deadline.is_zero() {
        resp.body = &CancelTimerBody { stop: stop_timer, rc: resp.body, req_did_timeout: did_timeout }
    }
    return (resp, nil, nil)
}

// time_before_context_deadline reports whether the non-zero Time t is
// before ctx's deadline, if any. If ctx does not have a deadline, it
// always reports true (the deadline is considered infinite).
function time_before_context_deadline(t: time::Time, ctx: context::Context) -> boolean {
    let (d, ok) = ctx.deadline()
    if not ok {
        return true
    }
    return t.before(d)
}

// known_round_tripper_impl reports whether rt is a RoundTripper that's
// maintained by the Go team and known to implement the latest
// optional semantics (notably contexts). The Request is used
// to check whether this particular request is using an alternate protocol,
// in which case we need to check the RoundTripper for that protocol.
function known_round_tripper_impl(rt: RoundTripper, req: &Request) -> boolean {
    when rt is {
        &Transport as t => {
            {
                let alt_rt = t.alternate_round_tripper(req)
                if alt_rt != nil {
                    return known_round_tripper_impl(alt_rt, req)
                }
            }
            return true
        }
        Http2RoundTripper => {
            return true
        }
    }
    if reflect::type_of(rt).string() == "*http2.Transport" {
        return true
    }
    return false
}

// set_request_cancel sets req.Cancel and adds a deadline context to req
// if deadline is non-zero. The RoundTripper's type is used to
// determine whether the legacy CancelRequest behavior should be used.
// As background, there are three ways to cancel a request:
// First was Transport.CancelRequest. (deprecated)
// Second was Request.Cancel.
// Third was Request.Context.
// This function populates the second and third, and uses the first if it really needs to.
function set_request_cancel(mutable req: &Request, rt: RoundTripper, deadline: time::Time) -> (() -> unit, () -> boolean) {
    let mutable stop_timer: () -> unit = nil
    if deadline.is_zero() {
        return (nop, always_false)
    }
    let known_transport = known_round_tripper_impl(rt, req)
    let old_ctx = req.context()
    if req.cancel == nil and known_transport {
        if not time_before_context_deadline(deadline, old_ctx) {
            return (nop, always_false)
        }
        let mutable cancel_ctx: () -> unit = nil
        (req.ctx, cancel_ctx) = context::with_deadline(old_ctx, deadline)
        return (cancel_ctx, function() -> boolean {
            return time::now().after(deadline)
        })
    }
    let initial_req_cancel = req.cancel
    let mutable cancel_ctx: () -> unit = nil
    if time_before_context_deadline(deadline, old_ctx) {
        (req.ctx, cancel_ctx) = context::with_deadline(old_ctx, deadline)
    }
    let cancel = Channel<struct {}>::new()
    req.cancel = cancel
    let do_cancel = function() {
        cancel.close()
        // The first way, used only for RoundTripper
        // implementations written before Go 1.5 or Go 1.6.
        interface Canceler {
            function cancel_request(_: &Request)
        }
        {
            let (v, ok) = try_as<Canceler>(rt)
            if ok {
                v.cancel_request(req)
            }
        }
    }
    let stop_timer_ch = Channel<struct {}>::new()
    stop_timer = sync::once_func(function() {
        stop_timer_ch.close()
        if cancel_ctx != nil {
            cancel_ctx()
        }
    })
    let mutable timer = time::new_timer(time::until(deadline))
    let mutable timed_out = atomic::Bool {}
    concurrently { function() {
        wait race {
            initial_req_cancel.receive() => {
                do_cancel()
                timer.stop()
            }
            timer.c.receive() => {
                timed_out.store(true)
                do_cancel()
            }
            stop_timer_ch.receive() => {
                timer.stop()
            }
        }
    }() }
    return (stop_timer, timed_out.load)
}

// See 2 (end of page 4) https://www.ietf.org/rfc/rfc2617.txt
// "To receive authorization, the client sends the userid and password,
// separated by a single colon (":") character, within a base64
// encoded string in the credentials."
// It is not meant to be urlencoded.
function basic_auth(username: string, password: string) -> string {
    let auth = username + ":" + password
    return base64::std_encoding.encode_to_string(auth as [byte])
}

// get issues a GET to the specified URL. If the response is one of
// the following redirect codes, Get follows the redirect, up to a
// maximum of 10 redirects:
// 301 (Moved Permanently)
// 302 (Found)
// 303 (See Other)
// 307 (Temporary Redirect)
// 308 (Permanent Redirect)
// An error is returned if there were too many redirects or if there
// was an HTTP protocol error. A non-2xx response doesn't cause an
// error. Any returned error will be of type `&url::ErrorValue`. The url.Error
// value's Timeout method will report true if the request timed out.
// When err is nil, resp always contains a non-nil resp.Body.
// Caller should close resp.Body when done reading from it.
// Get is a wrapper around DefaultClient.Get.
// To make a request with custom headers, use `new_request` and
// DefaultClient.Do.
// To make a request with a specified context.Context, use `new_request_with_context`
// and DefaultClient.Do.
export function get(url: string) -> (&Response, Error) {
    return default_client.get(url)
}

// Client.get issues a GET to the specified URL. If the response is one of the
// following redirect codes, Get follows the redirect after calling the
// `Client.check_redirect` function:
// 301 (Moved Permanently)
// 302 (Found)
// 303 (See Other)
// 307 (Temporary Redirect)
// 308 (Permanent Redirect)
// An error is returned if the `Client.check_redirect` function fails
// or if there was an HTTP protocol error. A non-2xx response doesn't
// cause an error. Any returned error will be of type `&url::ErrorValue`. The
// url.Error value's Timeout method will report true if the request
// timed out.
// When err is nil, resp always contains a non-nil resp.Body.
// Caller should close resp.Body when done reading from it.
// To make a request with custom headers, use `new_request` and `Client.do`.
// To make a request with a specified context.Context, use `new_request_with_context`
// and Client.Do.
export function (mutable c: &Client).get(url: string) -> (&Response, Error) {
    let mutable err: Error = nil
    let mutable req: &Request = nil
    (req, err) = new_request("GET", url, nil)
    if err != nil {
        return (nil, err)
    }
    return c.do(req)
}

function always_false() -> boolean {
    return false
}

// err_use_last_response can be returned by Client.CheckRedirect hooks to
// control how redirects are processed. If returned, the next request
// is not sent and the most recent response is returned with its body
// unclosed.
export let err_use_last_response = errors::new("net/http: use last response")

// Client.check_redirect_inner calls either the user's configured CheckRedirect
// function, or the default.
function (c: &Client).check_redirect_inner(req: &Request, via: [&Request]) -> Error {
    let mutable fn = c.check_redirect
    if fn == nil {
        fn = default_check_redirect
    }
    return fn(req, via)
}

// redirect_behavior describes what should happen when the
// client encounters a 3xx status code from the server.
function redirect_behavior(req_method: string, resp: &Response, mutable ireq: &Request) -> (string, boolean, boolean) {
    let mutable redirect_method: string = ""
    let mutable should_redirect: boolean = false
    let mutable include_body: boolean = false
    when resp.status_code is {
        301 | 302 | 303 => {
            redirect_method = req_method
            should_redirect = true
            include_body = false
            if req_method != "GET" and req_method != "HEAD" {
                redirect_method = "GET"
            }
        }
        307 | 308 => {
            redirect_method = req_method
            should_redirect = true
            include_body = true
            if ireq.get_body == nil and ireq.outgoing_length() != 0 {
                should_redirect = false
            }
        }
    }
    return (redirect_method, should_redirect, include_body)
}

// url_error_op returns the (*url.Error).Op value to use for the
// provided (*Request).Method value.
function url_error_op(method: string) -> string {
    if method == "" {
        return "Get"
    }
    {
        let (lower_method, ok) = ascii::to_lower(method)
        if ok {
            return method[..<1] + lower_method[1..]
        }
    }
    return method
}

// Client.do sends an HTTP request and returns an HTTP response, following
// policy (such as redirects, cookies, auth) as configured on the
// client.
// An error is returned if caused by client policy (such as
// CheckRedirect), or failure to speak HTTP (such as a network
// connectivity problem). A non-2xx status code doesn't cause an
// error.
// If the returned error is nil, the `Response` will contain a non-nil
// Body which the user is expected to close. If the Body is not both
// read to EOF and closed, the `Client`'s underlying `RoundTripper`
// (typically `Transport`) may not be able to re-use a persistent TCP
// connection to the server for a subsequent "keep-alive" request.
// Note, however, that `Transport` will automatically try to read a
// `Response` Body to EOF asynchronously up to a conservative limit
// when a Body is closed.
// The request Body, if non-nil, will be closed by the underlying
// Transport, even on errors. The Body may be closed asynchronously after
// Do returns.
// On error, any Response can be ignored. A non-nil Response with a
// non-nil error only occurs when CheckRedirect fails, and even then
// the returned `Response.body` is already closed.
// Generally `get`, `post`, or `post_form` will be used instead of Do.
// If the server replies with a redirect, the Client first uses the
// CheckRedirect function to determine whether the redirect should be
// followed. If permitted, a 301, 302, or 303 redirect causes
// subsequent requests to use HTTP method GET
// (or HEAD if the original request was HEAD), with no body.
// A 307 or 308 redirect preserves the original HTTP method and body,
// provided that the `Request.get_body` function is defined.
// The `new_request` function automatically sets GetBody for common
// standard library body types.
// Note that the `Client` redirect behavior does not follow the WHATWG
// Fetch standard. This is because it was written before established
// standards existed. As such, by modern standards, `Client` has a
// rather permissive behavior. For example, sensitive headers are
// retained on redirect to a subdomain or to a different scheme on the
// same host.
// Any returned error will be of type `&url::ErrorValue`. The url.Error
// value's Timeout method will report true if the request timed out.
export function (mutable c: &Client).do(req: &Request) -> (&Response, Error) {
    return c.do_inner(req)
}

let mutable test_hook_client_do_result: (&Response, Error) -> unit

function (mutable c: &Client).do_inner(mutable req: &Request) -> (&Response, Error) {
    let retres: &Response = nil
    let reterr: Error = nil
    if test_hook_client_do_result != nil {
        defer function() {
            test_hook_client_do_result(retres, reterr)
        }()
    }
    if req.url == nil {
        req.close_body()
        return (nil, &url::ErrorValue { op: url_error_op(req.method), err: errors::new("http: nil Request.URL") })
    }
    _ = *c
    let deadline = c.deadline()
    let mutable reqs: [&Request] = nil
    let mutable resp: &Response = nil
    let copy_headers = c.make_headers_copier(req)
    let mutable req_body_closed = false
    let mutable redirect_method: string = ""
    let mutable include_body = true
    let mutable strip_sensitive_headers = false
    let uerr = function(err: Error) -> Error {
        if not req_body_closed {
            req.close_body()
        }
        let mutable url_str: string = ""
        if resp != nil and resp.request != nil {
            url_str = strip_password(resp.request.url)
        } else {
            url_str = strip_password(req.url)
        }
        return &url::ErrorValue { op: url_error_op(reqs[0].method), url: url_str, err: err }
    }
    loop {
        if reqs.length() > 0 {
            let loc = resp.header.get("Location")
            if loc == "" {
                return (resp, nil)
            }
            let (u, mutable err) = req.url.parse(loc)
            if err != nil {
                resp.close_body()
                return (nil, uerr(fmt::errorf("failed to parse Location header %q: %v", loc, err)))
            }
            let mutable host = ""
            if req.host != "" and req.host != req.url.host {
                {
                    let (mutable u, _) = url::parse(loc)
                    if u != nil and not u.is_abs() {
                        host = req.host
                    }
                }
            }
            let ireq = reqs[0]
            req = &Request {
                method: redirect_method,
                response: resp,
                url: u,
                header: Header::new(),
                host: host,
                cancel: ireq.cancel,
                ctx: ireq.ctx,
            }
            if include_body and ireq.get_body != nil {
                (req.body, err) = ireq.get_body()
                if err != nil {
                    resp.close_body()
                    return (nil, uerr(err))
                }
                req.get_body = ireq.get_body
                req.content_length = ireq.content_length
            }
            if not strip_sensitive_headers and reqs[0].url.host != req.url.host {
                if not should_copy_header_on_redirect(reqs[0].url, req.url) {
                    strip_sensitive_headers = true
                }
            }
            copy_headers(req, strip_sensitive_headers, not include_body)
            {
                let ref = referer_for_url(reqs[reqs.length() - 1].url, req.url, req.header.get("Referer"))
                if ref != "" {
                    req.header.set("Referer", ref)
                }
            }
            err = c.check_redirect_inner(req, reqs)
            if err == err_use_last_response {
                return (resp, nil)
            }
            // Close the previous response's body. But
            // read at least some of the body so if it's
            // small the underlying TCP connection will be
            // re-used. No need to check for errors: if it
            // fails, the Transport won't reuse it anyway.
            const MAX_BODY_SLURP_SIZE = 2 << 10
            if resp.content_length == -1 or resp.content_length <= MAX_BODY_SLURP_SIZE {
                io::copy_n(io::discard, resp.body, MAX_BODY_SLURP_SIZE)
            }
            resp.body.close()
            if err != nil {
                let ue = uerr(err)
                (assert_as<&url::ErrorValue>(ue)).url = loc
                return (resp, ue)
            }
        }
        reqs = reqs.appending(req)
        let mutable err: Error = nil
        let mutable did_timeout: () -> boolean = nil
        {
            (resp, did_timeout, err) = c.send(req, deadline)
            if err != nil {
                req_body_closed = true
                if not deadline.is_zero() and did_timeout() {
                    err = &TimeoutError { err: err.error() + " (Client.Timeout exceeded while awaiting headers)" }
                }
                return (nil, uerr(err))
            }
        }
        let mutable should_redirect: boolean = false
        let mutable include_body_on_hop: boolean = false
        (redirect_method, should_redirect, include_body_on_hop) = redirect_behavior(req.method, resp, reqs[0])
        if not should_redirect {
            return (resp, nil)
        }
        if not include_body_on_hop {
            include_body = false
        }
        req.close_body()
    }
}

// Client.make_headers_copier makes a function that copies headers from the
// initial Request, ireq. For every redirect, this function must be called
// so that it can copy headers into the upcoming Request.
function (c: &Client).make_headers_copier(mutable ireq: &Request) -> (&Request, boolean, boolean) -> unit {
    let ireqhdr = clone_or_make_header(ireq.header)
    let mutable icookies: {string: [&Cookie]} = nil
    if c.jar != nil and ireq.header.get("Cookie") != "" {
        icookies = ({string: [&Cookie]})::new()
        for c in ireq.cookies() {
            icookies[c.name] = icookies[c.name].appending(c)
        }
    }
    return function(mutable req: &Request, strip_sensitive_headers: boolean, strip_body_headers: boolean) {
        if c.jar != nil and icookies != nil {
            let mutable changed: boolean = false
            let mutable resp = req.response
            for c in resp.cookies() {
                {
                    let (_, ok) = icookies[c.name]
                    if ok {
                        icookies.remove(c.name)
                        changed = true
                    }
                }
            }
            if changed {
                ireqhdr.del("Cookie")
                let mutable ss: [string] = nil
                for cs in icookies.values() {
                    for c in cs {
                        ss = ss.appending(c.name + "=" + c.value)
                    }
                }
                slices::sort(ss)
                ireqhdr.set("Cookie", strings::join(ss, "; "))
            }
        }
        for (k, vv) in ireqhdr {
            let mutable sensitive = false
            let mutable body = false
            when canonical_header_key(k) is {
                "Authorization" | "Www-Authenticate" | "Cookie" | "Cookie2" | "Proxy-Authorization" | "Proxy-Authenticate" => {
                    sensitive = true
                }
                "Content-Encoding" | "Content-Language" | "Content-Location" | "Content-Type" => {
                    body = true
                }
            }
            if not (sensitive and strip_sensitive_headers) and not (body and strip_body_headers) {
                req.header[k] = vv
            }
        }
    }
}

function default_check_redirect(req: &Request, via: [&Request]) -> Error {
    if via.length() >= 10 {
        return errors::new("stopped after 10 redirects")
    }
    return nil
}

// post issues a POST to the specified URL.
// Caller should close resp.Body when done reading from it.
// If the provided body is an `io::Closer`, it is closed after the
// request.
// Post is a wrapper around DefaultClient.Post.
// To set custom headers, use `new_request` and DefaultClient.Do.
// See the `Client.do` method documentation for details on how redirects
// are handled.
// To make a request with a specified context.Context, use `new_request_with_context`
// and DefaultClient.Do.
export function post(url: string, content_type: string, body: io::Reader) -> (&Response, Error) {
    return default_client.post(url, content_type, body)
}

// Client.post issues a POST to the specified URL.
// Caller should close resp.Body when done reading from it.
// If the provided body is an `io::Closer`, it is closed after the
// request.
// To set custom headers, use `new_request` and `Client.do`.
// To make a request with a specified context.Context, use `new_request_with_context`
// and `Client.do`.
// See the `Client.do` method documentation for details on how redirects
// are handled.
export function (mutable c: &Client).post(url: string, content_type: string, body: io::Reader) -> (&Response, Error) {
    let mutable err: Error = nil
    let mutable req: &Request = nil
    (req, err) = new_request("POST", url, body)
    if err != nil {
        return (nil, err)
    }
    req.header.set("Content-Type", content_type)
    return c.do(req)
}

// post_form issues a POST to the specified URL, with data's keys and
// values URL-encoded as the request body.
// The Content-Type header is set to application/x-www-form-urlencoded.
// To set other headers, use `new_request` and DefaultClient.Do.
// When err is nil, resp always contains a non-nil resp.Body.
// Caller should close resp.Body when done reading from it.
// PostForm is a wrapper around DefaultClient.PostForm.
// See the `Client.do` method documentation for details on how redirects
// are handled.
// To make a request with a specified `context::Context`, use `new_request_with_context`
// and DefaultClient.Do.
export function post_form(url: string, data: url::Values) -> (&Response, Error) {
    return default_client.post_form(url, data)
}

// Client.post_form issues a POST to the specified URL,
// with data's keys and values URL-encoded as the request body.
// The Content-Type header is set to application/x-www-form-urlencoded.
// To set other headers, use `new_request` and `Client.do`.
// When err is nil, resp always contains a non-nil resp.Body.
// Caller should close resp.Body when done reading from it.
// See the `Client.do` method documentation for details on how redirects
// are handled.
// To make a request with a specified context.Context, use `new_request_with_context`
// and Client.Do.
export function (mutable c: &Client).post_form(url: string, data: url::Values) -> (&Response, Error) {
    return c.post(url, "application/x-www-form-urlencoded", strings::new_reader(data.encode()))
}

// head issues a HEAD to the specified URL. If the response is one of
// the following redirect codes, Head follows the redirect, up to a
// maximum of 10 redirects:
// 301 (Moved Permanently)
// 302 (Found)
// 303 (See Other)
// 307 (Temporary Redirect)
// 308 (Permanent Redirect)
// Head is a wrapper around DefaultClient.Head.
// To make a request with a specified `context::Context`, use `new_request_with_context`
// and DefaultClient.Do.
export function head(url: string) -> (&Response, Error) {
    return default_client.head(url)
}

// Client.head issues a HEAD to the specified URL. If the response is one of the
// following redirect codes, Head follows the redirect after calling the
// `Client.check_redirect` function:
// 301 (Moved Permanently)
// 302 (Found)
// 303 (See Other)
// 307 (Temporary Redirect)
// 308 (Permanent Redirect)
// To make a request with a specified `context::Context`, use `new_request_with_context`
// and `Client.do`.
export function (mutable c: &Client).head(url: string) -> (&Response, Error) {
    let mutable err: Error = nil
    let mutable req: &Request = nil
    (req, err) = new_request("HEAD", url, nil)
    if err != nil {
        return (nil, err)
    }
    return c.do(req)
}

// Client.close_idle_connections closes any connections on its `Transport` which
// were previously connected from previous requests but are now
// sitting idle in a "keep-alive" state. It does not interrupt any
// connections currently in use.
// If `Client.transport` does not have a `Client.close_idle_connections` method
// then this method does nothing.
export function (mutable c: &Client).close_idle_connections() {
    interface CloseIdler {
        function close_idle_connections()
    }
    {
        let (tr, ok) = try_as<CloseIdler>(c.transport_inner())
        if ok {
            tr.close_idle_connections()
        }
    }
}

// CancelTimerBody is an io.ReadCloser that wraps rc with two features:
// 1. On Read error or close, the stop func is called.
// 2. On Read failure, if reqDidTimeout is true, the error is wrapped and
// marked as net.Error that hit its timeout.
struct CancelTimerBody {
    stop: () -> unit,
    rc: io::ReadCloser,
    req_did_timeout: () -> boolean,
}

export function (b: &CancelTimerBody).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = b.rc.read(p)
    if err == nil {
        return (n, nil)
    }
    if err == io::eof {
        return (n, err)
    }
    if b.req_did_timeout() {
        err = &TimeoutError { err: err.error() + " (Client.Timeout or context cancellation while reading body)" }
    }
    return (n, err)
}

export function (b: &CancelTimerBody).close() -> Error {
    let err = b.rc.close()
    b.stop()
    return err
}

function should_copy_header_on_redirect(mutable initial: &url::URL, mutable dest: &url::URL) -> boolean {
    let (mutable ihost, err1) = httpguts::punycode_host_port(initial.hostname())
    let (mutable dhost, err2) = httpguts::punycode_host_port(dest.hostname())
    if err1 != nil or err2 != nil {
        return false
    }
    let mutable ok1: boolean = false
    (ihost, ok1) = ascii::to_lower(ihost)
    let mutable ok2: boolean = false
    (dhost, ok2) = ascii::to_lower(dhost)
    return ok1 and ok2 and is_domain_or_subdomain(dhost, ihost)
}

// is_domain_or_subdomain reports whether sub is a subdomain (or exact
// match) of the parent domain.
// Both domains must already be in canonical form.
function is_domain_or_subdomain(sub: string, parent: string) -> boolean {
    if sub == parent {
        return true
    }
    if strings::contains_any(sub, ":%") {
        return false
    }
    if not strings::has_suffix(sub, parent) {
        return false
    }
    return sub[sub.length() - parent.length() - 1] == '.'
}

function strip_password(mutable u: &url::URL) -> string {
    let (_, pass_set) = u.user.password()
    if pass_set {
        return strings::replace(u.string(), u.user.string() + "@", u.user.username() + ":***@", 1)
    }
    return u.string()
}
