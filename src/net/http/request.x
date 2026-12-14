// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// HTTP Request reading and parsing.

// Translated from go1.27.5 src/net/http/request.go
module http

import bufio
import bytes
import context
import crypto.tls
import encoding.base64
import errors
import fmt
import internal.mediatype
import io
import maps
import math
import mime.multipart
import net.http.httptrace
import net.http.internal.ascii
import net.textproto
import net.url
import net.url as urlpkg
import strconv
import strings
import sync
import unsafe as _
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/idna"

const DEFAULT_MAX_MEMORY = 32 << 20

//go:linkname err_missing_file net/http.ErrMissingFile
// err_missing_file is returned by FormFile when the provided file field name
// is either not present in the request or not a file field.
export let err_missing_file = errors::new("http: no such file")

// ProtocolError represents an HTTP protocol error.
// Deprecated: Not all errors in the http package related to protocol errors
// are of type ProtocolError.
export struct ProtocolError {
    export error_string: string,
}

export function (pe: &ProtocolError).error() -> string {
    return pe.error_string
}

// ProtocolError.is lets http.ErrNotSupported match errors.ErrUnsupported.
export function (pe: &ProtocolError).is(err: Error) -> boolean {
    return pe == err_not_supported and err == errors::err_unsupported
}

//go:linkname err_not_supported net/http.ErrNotSupported
// err_not_supported indicates that a feature is not supported.
// It is returned by ResponseController methods to indicate that
// the handler does not support the method, and by the Push method
// of Pusher implementations to indicate that HTTP/2 Push support
// is not available.
export let err_not_supported = &ProtocolError { error_string: "feature not supported" }

//go:linkname err_unexpected_trailer net/http.ErrUnexpectedTrailer
// Deprecated: ErrUnexpectedTrailer is no longer returned by
// anything in the net/http package. Callers should not
// compare errors against this variable.
export let err_unexpected_trailer = &ProtocolError { error_string: "trailer header without chunked transfer encoding" }

//go:linkname err_missing_boundary net/http.ErrMissingBoundary
// err_missing_boundary is returned by Request.MultipartReader when the
// request's Content-Type does not include a "boundary" parameter.
export let err_missing_boundary = &ProtocolError { error_string: "no multipart boundary param in Content-Type" }

//go:linkname err_not_multipart net/http.ErrNotMultipart
// err_not_multipart is returned by Request.MultipartReader when the
// request's Content-Type is not multipart/form-data.
export let err_not_multipart = &ProtocolError { error_string: "request Content-Type isn't multipart/form-data" }

//go:linkname err_header_too_long net/http.ErrHeaderTooLong
// Deprecated: ErrHeaderTooLong is no longer returned by
// anything in the net/http package. Callers should not
// compare errors against this variable.
export let err_header_too_long = &ProtocolError { error_string: "header too long" }

//go:linkname err_short_body net/http.ErrShortBody
// Deprecated: ErrShortBody is no longer returned by
// anything in the net/http package. Callers should not
// compare errors against this variable.
export let err_short_body = &ProtocolError { error_string: "entity body too short" }

//go:linkname err_missing_content_length net/http.ErrMissingContentLength
// Deprecated: ErrMissingContentLength is no longer returned by
// anything in the net/http package. Callers should not
// compare errors against this variable.
export let err_missing_content_length = &ProtocolError { error_string: "missing ContentLength in HEAD response" }

//go:linkname bad_string_error net/http.badStringError
function bad_string_error(what: string, val: string) -> Error {
    return fmt::errorf("%s %q", what, val)
}

//go:linkname req_write_exclude_header net/http.reqWriteExcludeHeader
// Headers that Request.Write handles itself and should be skipped.
let req_write_exclude_header = {
    "Host": true,
    "User-Agent": true,
    "Content-Length": true,
    "Transfer-Encoding": true,
    "Trailer": true,
}

// A Request represents an HTTP request received by a server
// or to be sent by a client.
// The field semantics differ slightly between client and server
// usage. In addition to the notes on the fields below, see the
// documentation for `Request.write` and `RoundTripper`.
export struct Request {
    export method: string,
    export url: &url::URL,
    export proto: string,
    export proto_major: integer,
    export proto_minor: integer,
    export header: Header,
    export body: io::ReadCloser,
    export get_body: () -> (io::ReadCloser, Error),
    export content_length: int64,
    export transfer_encoding: [string],
    export close: boolean,
    export host: string,
    export form: url::Values,
    export post_form: url::Values,
    export multipart_form: &multipart::Form,
    export trailer: Header,
    export remote_addr: string,
    export request_uri: string,
    export tls: &tls::ConnectionState,
    export cancel: Channel<struct {}>,
    export response: &Response,
    export pattern: string,
    ctx: context::Context,
    pat: &Pattern,
    matches: [string],
    other_values: {string: string},
}

// Request.context returns the request's context. To change the context, use
// `Request.clone` or `Request.with_context`.
// The returned context is always non-nil; it defaults to the
// background context.
// For outgoing client requests, the context controls cancellation.
// For incoming server requests, the context is canceled when the
// client's connection closes, the request is canceled (with HTTP/2),
// or when the ServeHTTP method returns.
export function (r: &Request).context() -> context::Context {
    if r.ctx != nil {
        return r.ctx
    }
    return context::background()
}

// Request.with_context returns a shallow copy of r with its context changed
// to ctx. The provided ctx must be non-nil.
// For outgoing client request, the context controls the entire
// lifetime of a request and its response: obtaining a connection,
// sending the request, and reading the response headers and body.
// To create a new request with a context, use `new_request_with_context`.
// To make a deep copy of a request with a new context, use `Request.clone`.
export function (r: &Request).with_context(ctx: context::Context) -> &Request {
    if ctx == nil {
        panic("nil context")
    }
    let mutable r2 = &Request {}
    *r2 = *r
    r2.ctx = ctx
    return r2
}

// Request.clone returns a deep copy of r with its context changed to ctx.
// The provided ctx must be non-nil.
// Clone only makes a shallow copy of the Body field.
// For an outgoing client request, the context controls the entire
// lifetime of a request and its response: obtaining a connection,
// sending the request, and reading the response headers and body.
export function (r: &Request).clone(ctx: context::Context) -> &Request {
    if ctx == nil {
        panic("nil context")
    }
    let mutable r2 = &Request {}
    *r2 = *r
    r2.ctx = ctx
    r2.url = clone_url(r.url)
    r2.header = r.header.clone()
    r2.trailer = r.trailer.clone()
    {
        let s = r.transfer_encoding
        if s != nil {
            let s2 = ([string])::with_length(s.length())
            s2.copy_from(s)
            r2.transfer_encoding = s2
        }
    }
    r2.form = clone_url_values(r.form)
    r2.post_form = clone_url_values(r.post_form)
    r2.multipart_form = clone_multipart_form(r.multipart_form)
    {
        let s = r.matches
        if s != nil {
            let s2 = ([string])::with_length(s.length())
            s2.copy_from(s)
            r2.matches = s2
        }
    }
    r2.other_values = maps::clone(r.other_values)
    return r2
}

// Request.proto_at_least reports whether the HTTP protocol used
// in the request is at least major.minor.
export function (r: &Request).proto_at_least(major: integer, minor: integer) -> boolean {
    return r.proto_major > major or (r.proto_major == major and r.proto_minor >= minor)
}

// Request.user_agent returns the client's User-Agent, if sent in the request.
export function (r: &Request).user_agent() -> string {
    return r.header.get("User-Agent")
}

// Request.cookies parses and returns the HTTP cookies sent with the request.
export function (r: &Request).cookies() -> [&Cookie] {
    return read_cookies(r.header, "")
}

// Request.cookies_named parses and returns the named HTTP cookies sent with the request
// or an empty slice if none matched.
export function (r: &Request).cookies_named(name: string) -> [&Cookie] {
    if name == "" {
        return []
    }
    return read_cookies(r.header, name)
}

//go:linkname err_no_cookie net/http.ErrNoCookie
// err_no_cookie is returned by Request's Cookie method when a cookie is not found.
export let err_no_cookie = errors::new("http: named cookie not present")

// Request.cookie returns the named cookie provided in the request or
// `err_no_cookie` if not found.
// If multiple cookies match the given name, only one cookie will
// be returned.
export function (r: &Request).cookie(name: string) -> (&Cookie, Error) {
    if name == "" {
        return (nil, err_no_cookie)
    }
    for c in read_cookies(r.header, name) {
        return (c, nil)
    }
    return (nil, err_no_cookie)
}

// Request.add_cookie adds a cookie to the request. Per RFC 6265 section 5.4,
// AddCookie does not attach more than one `Cookie` header field. That
// means all cookies, if any, are written into the same line,
// separated by semicolon.
// AddCookie only sanitizes c's name and value, and does not sanitize
// a Cookie header already present in the request.
export function (r: &Request).add_cookie(c: &Cookie) {
    let s = fmt::sprintf("%s=%s", sanitize_cookie_name(c.name), sanitize_cookie_value(c.value, c.quoted))
    {
        let c = r.header.get("Cookie")
        if c != "" {
            r.header.set("Cookie", c + "; " + s)
        } else {
            r.header.set("Cookie", s)
        }
    }
}

// Request.referer returns the referring URL, if sent in the request.
// Referer is misspelled as in the request itself, a mistake from the
// earliest days of HTTP.  This value can also be fetched from the
// `Header` map as Header["Referer"]; the benefit of making it available
// as a method is that the compiler can diagnose programs that use the
// alternate (correct English) spelling req.Referrer() but cannot
// diagnose programs that use Header["Referrer"].
export function (r: &Request).referer() -> string {
    return r.header.get("Referer")
}

//go:linkname multipart_by_reader net/http.multipartByReader
// multipart_by_reader is a sentinel value.
// Its presence in Request.MultipartForm indicates that parsing of the request
// body has been handed off to a MultipartReader instead of ParseMultipartForm.
let multipart_by_reader = &multipart::Form { value: ({string: [string]})::new(), file: ({string: [&multipart::FileHeader]})::new() }

// Request.multipart_reader returns a MIME multipart reader if this is a
// multipart/form-data or a multipart/mixed POST request, else returns nil and an error.
// Use this function instead of `Request.parse_multipart_form` to
// process the request body as a stream.
export function (mutable r: &Request).multipart_reader() -> (&multipart::Reader, Error) {
    if r.multipart_form == multipart_by_reader {
        return (nil, errors::new("http: MultipartReader called twice"))
    }
    if r.multipart_form != nil {
        return (nil, errors::new("http: multipart handled by ParseMultipartForm"))
    }
    r.multipart_form = multipart_by_reader
    return r.multipart_reader_inner(true)
}

function (r: &Request).multipart_reader_inner(allow_mixed: boolean) -> (&multipart::Reader, Error) {
    let v = r.header.get("Content-Type")
    if v == "" {
        return (nil, err_not_multipart)
    }
    if r.body == nil {
        return (nil, errors::new("missing form body"))
    }
    let (d, params, err) = mediatype::parse(v)
    if err != nil or not (d == "multipart/form-data" or (allow_mixed and d == "multipart/mixed")) {
        return (nil, err_not_multipart)
    }
    let paramset: [mediatype::Param] = [mediatype::Param { name: "boundary" }]
    {
        let err = mediatype::parse_params(params, paramset)
        if err != nil {
            return (nil, err_not_multipart)
        }
    }
    if not paramset[0].is_set {
        return (nil, err_missing_boundary)
    }
    return (multipart::new_reader(r.body, paramset[0].value), nil)
}

// Request.is_h2_upgrade reports whether r represents the http2 "client preface"
// magic string.
function (r: &Request).is_h2_upgrade() -> boolean {
    return r.method == "PRI" and r.header.length() == 0 and r.url.path == "*" and r.proto == "HTTP/2.0"
}

//go:linkname value_or_default net/http.valueOrDefault
// Return value if nonempty, def otherwise.
function value_or_default(value: string, def: string) -> string {
    if value != "" {
        return value
    }
    return def
}

// NOTE: This is not intended to reflect the actual Go version being used.
// It was changed at the time of Go 1.1 release because the former User-Agent
// had ended up blocked by some intrusion detection systems.
// See https://codereview.appspot.com/7532043.
const DEFAULT_USER_AGENT = "Go-http-client/1.1"

// Request.write writes an HTTP/1.1 request, which is the header and body, in wire format.
// This method consults the following fields of the request:
// Host
// URL
// Method (defaults to "GET")
// Header
// ContentLength
// TransferEncoding
// Body
// If Body is present, Content-Length is <= 0 and `Request.transfer_encoding`
// hasn't been set to "identity", Write adds "Transfer-Encoding:
// chunked" to the header. Body is closed after it is sent.
// Header values for Host, Content-Length, Transfer-Encoding,
// and Trailer are not used; these are derived from other Request fields.
// If the Header does not contain a User-Agent value, Write uses
// "Go-http-client/1.1".
export function (mutable r: &Request).write(w: io::Writer) -> Error {
    return r.write_inner(w, false, nil, nil)
}

// Request.write_proxy is like `Request.write` but writes the request in the form
// expected by an HTTP proxy. In particular, `Request.write_proxy` writes the
// initial Request-URI line of the request with an absolute URI, per
// section 5.3 of RFC 7230, including the scheme and host.
// In either case, WriteProxy also writes a Host header, using
// either r.Host or r.URL.Host.
export function (mutable r: &Request).write_proxy(w: io::Writer) -> Error {
    return r.write_inner(w, true, nil, nil)
}

//go:linkname err_missing_host net/http.errMissingHost
// err_missing_host is returned by Write when there is no Host or URL present in
// the Request.
let err_missing_host = errors::new("http: Request.Write on Request with no Host or URL set")

// extraHeaders may be nil
// waitForContinue may be nil
// always closes body
function (mutable r: &Request).write_inner(mutable w: io::Writer, using_proxy: boolean, extra_headers: Header, wait_for_continue: () -> boolean) -> Error {
    let mutable err: Error = nil
    let trace = httptrace::context_client_trace(r.context())
    if trace != nil and trace.wrote_request != nil {
        defer function() {
            trace.wrote_request(httptrace::WroteRequestInfo { err: err })
        }()
    }
    let mutable closed = false
    defer function() {
        if closed {
            return
        }
        {
            let close_err = r.close_body()
            if close_err != nil and err == nil {
                err = close_err
            }
        }
    }()
    let mutable host = r.host
    if host == "" {
        if r.url == nil {
            return err_missing_host
        }
        host = r.url.host
    }
    (host, err) = httpguts::punycode_host_port(host)
    if err != nil {
        return err
    }
    if not httpguts::valid_host_header(host) {
        if not using_proxy {
            host = ""
        } else {
            return errors::new("http: invalid Host header")
        }
    }
    host = remove_zone(host)
    let mutable ruri = r.url.request_uri()
    if using_proxy and r.url.scheme != "" and r.url.opaque == "" {
        ruri = r.url.scheme + "://" + host + ruri
    } else if r.method == "CONNECT" and r.url.path == "" {
        ruri = host
        if r.url.opaque != "" {
            ruri = r.url.opaque
        }
    }
    if string_contains_ctl_byte(ruri) {
        return errors::new("net/http: can't write control character in Request.URL")
    }
    let mutable bw: &bufio::Writer = nil
    {
        let (_, ok) = try_as<io::ByteWriter>(w)
        if not ok {
            bw = bufio::new_writer(w)
            w = bw
        }
    }
    (_, err) = fmt::fprintf(w, "%s %s HTTP/1.1\r\n", value_or_default(r.method, "GET"), ruri)
    if err != nil {
        return err
    }
    (_, err) = fmt::fprintf(w, "Host: %s\r\n", host)
    if err != nil {
        return err
    }
    if trace != nil and trace.wrote_header_field != nil {
        trace.wrote_header_field("Host", [host])
    }
    let mutable user_agent = DEFAULT_USER_AGENT
    if r.header.has("User-Agent") {
        user_agent = r.header.get("User-Agent")
    }
    if user_agent != "" {
        user_agent = header_newline_to_space.replace(user_agent)
        user_agent = textproto::trim_string(user_agent)
        (_, err) = fmt::fprintf(w, "User-Agent: %s\r\n", user_agent)
        if err != nil {
            return err
        }
        if trace != nil and trace.wrote_header_field != nil {
            trace.wrote_header_field("User-Agent", [user_agent])
        }
    }
    let mutable tw: &TransferWriter = nil
    (tw, err) = new_transfer_writer(r)
    if err != nil {
        return err
    }
    err = tw.write_header(w, trace)
    if err != nil {
        return err
    }
    err = r.header.write_subset_inner(w, req_write_exclude_header, trace)
    if err != nil {
        return err
    }
    if extra_headers != nil {
        err = extra_headers.write_inner(w, trace)
        if err != nil {
            return err
        }
    }
    (_, err) = io::write_string(w, "\r\n")
    if err != nil {
        return err
    }
    if trace != nil and trace.wrote_headers != nil {
        trace.wrote_headers()
    }
    if wait_for_continue != nil {
        {
            let (mutable bw, ok) = try_as<&bufio::Writer>(w)
            if ok {
                err = bw.flush()
                if err != nil {
                    return err
                }
            }
        }
        if trace != nil and trace.wait100_continue != nil {
            trace.wait100_continue()
        }
        if not wait_for_continue() {
            closed = true
            r.close_body()
            return nil
        }
    }
    {
        let (mutable bw, ok) = try_as<&bufio::Writer>(w)
        if ok and tw.flush_headers {
            {
                let err = bw.flush()
                if err != nil {
                    return err
                }
            }
        }
    }
    closed = true
    err = tw.write_body(w)
    if err != nil {
        if tw.body_read_error == err {
            err = RequestBodyReadError { error_field: err }
        }
        return err
    }
    if bw != nil {
        return bw.flush()
    }
    return nil
}

// RequestBodyReadError wraps an error from (*Request).write to indicate
// that the error came from a Read call on the Request.Body.
// This error type should not escape the net/http package to users.
struct RequestBodyReadError {
    error_field: Error,
}

export function (self_recv: RequestBodyReadError).error() -> string {
    return self_recv.error_field.error()
}

//go:linkname idna_ascii net/http.idnaASCII
function idna_ascii(v: string) -> (string, Error) {
    if ascii::is(v) {
        return (v, nil)
    }
    return idna::lookup.to_ascii(v)
}

//go:linkname remove_zone net/http.removeZone
// remove_zone removes IPv6 zone identifier from host.
// E.g., "[fe80::1%en0]:8080" to "[fe80::1]:8080"
function remove_zone(host: string) -> string {
    if not strings::has_prefix(host, "[") {
        return host
    }
    let i = strings::last_index(host, "]")
    if i < 0 {
        return host
    }
    let j = strings::last_index(host[..<i], "%")
    if j < 0 {
        return host
    }
    return host[..<j] + host[i..]
}

//go:linkname parse_http_version net/http.ParseHTTPVersion
// parse_http_version parses an HTTP version string according to RFC 7230, section 2.6.
// "HTTP/1.0" returns (1, 0, true). Note that strings without
// a minor version, such as "HTTP/2", are not valid.
export function parse_http_version(vers: string) -> (integer, integer, boolean) {
    when vers is {
        "HTTP/1.1" => {
            return (1, 1, true)
        }
        "HTTP/1.0" => {
            return (1, 0, true)
        }
    }
    if not strings::has_prefix(vers, "HTTP/") {
        return (0, 0, false)
    }
    if vers.length() != "HTTP/X.Y".length() {
        return (0, 0, false)
    }
    if vers[6] != '.' {
        return (0, 0, false)
    }
    let (maj, mutable err) = strconv::parse_uint(vers[5..<6], 10, 0)
    if err != nil {
        return (0, 0, false)
    }
    let mutable min: uint64 = 0
    (min, err) = strconv::parse_uint(vers[7..<8], 10, 0)
    if err != nil {
        return (0, 0, false)
    }
    return (maj as integer, min as integer, true)
}

//go:linkname valid_method net/http.validMethod
function valid_method(method: string) -> boolean {
    return is_token(method)
}

//go:linkname new_request net/http.NewRequest
// new_request wraps `new_request_with_context` using `context::background`.
export function new_request(method: string, url: string, body: io::Reader) -> (&Request, Error) {
    return new_request_with_context(context::background(), method, url, body)
}

//go:linkname new_request_with_context net/http.NewRequestWithContext
// new_request_with_context returns a new `Request` given a method, URL, and
// optional body.
// If the provided body is also an `io::Closer`, the returned
// `Request.body` is set to body and will be closed (possibly
// asynchronously) by the Client methods Do, Post, and PostForm,
// and `Transport.round_trip`.
// NewRequestWithContext returns a Request suitable for use with
// `Client.do` or `Transport.round_trip`. To create a request for use with
// testing a Server Handler, either use the [net/http/httptest.NewRequest] function,
// use `read_request`, or manually update the Request fields.
// For an outgoing client request, the context
// controls the entire lifetime of a request and its response:
// obtaining a connection, sending the request, and reading the
// response headers and body. See the `Request` type's documentation for
// the difference between inbound and outbound request fields.
// If body is of type `&bytes::Buffer`, `&bytes::Reader`, or
// `&strings::Reader`, the returned request's ContentLength is set to its
// exact value (instead of -1), GetBody is populated (so 307 and 308
// redirects can replay the body), and Body is set to `no_body` if the
// ContentLength is 0.
export function new_request_with_context(ctx: context::Context, mutable method: string, url: string, body: io::Reader) -> (&Request, Error) {
    if method == "" {
        method = "GET"
    }
    if not valid_method(method) {
        return (nil, fmt::errorf("net/http: invalid method %q", method))
    }
    if ctx == nil {
        return (nil, errors::new("net/http: nil Context"))
    }
    let (mutable u, err) = url::parse(url)
    if err != nil {
        return (nil, err)
    }
    let (mutable rc, ok) = try_as<io::ReadCloser>(body)
    if not ok and body != nil {
        rc = io::nop_closer(body)
    }
    u.host = strings::trim_suffix(u.host, ":")
    let mutable req = &Request {
        ctx: ctx,
        method: method,
        url: u,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        body: rc,
        host: u.host,
    }
    if body != nil {
        when body is {
            &bytes::Buffer as v => {
                req.content_length = v.len() as int64
                let buf = v.bytes()
                req.get_body = function() -> (io::ReadCloser, Error) {
                    let r = bytes::new_reader(buf)
                    return (io::nop_closer(r), nil)
                }
            }
            &bytes::Reader as v => {
                req.content_length = v.len() as int64
                let snapshot = *v
                req.get_body = function() -> (io::ReadCloser, Error) {
                    let mutable r = snapshot
                    return (io::nop_closer(&r), nil)
                }
            }
            &strings::Reader as v => {
                req.content_length = v.len() as int64
                let snapshot = *v
                req.get_body = function() -> (io::ReadCloser, Error) {
                    let mutable r = snapshot
                    return (io::nop_closer(&r), nil)
                }
            }
            _ => {
            }
        }
        if req.get_body != nil and req.content_length == 0 {
            req.body = no_body
            req.get_body = function() -> (io::ReadCloser, Error) {
                return (no_body, nil)
            }
        }
    }
    return (req, nil)
}

// Request.basic_auth returns the username and password provided in the request's
// Authorization header, if the request uses HTTP Basic Authentication.
// See RFC 2617, Section 2.
export function (r: &Request).basic_auth() -> (string, string, boolean) {
    let auth = r.header.get("Authorization")
    if auth == "" {
        return ("", "", false)
    }
    return parse_basic_auth(auth)
}

// parse_basic_auth parses an HTTP Basic Authentication string.
// "Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ==" returns ("Aladdin", "open sesame", true).
// parseBasicAuth should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/sagernet/sing
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname parse_basic_auth net/http.parseBasicAuth
function parse_basic_auth(auth: string) -> (string, string, boolean) {
    let mutable username: string = ""
    let mutable password: string = ""
    let mutable ok: boolean = false
    const PREFIX = "Basic "
    if auth.length() < PREFIX.length() or not ascii::equal_fold(auth[..<PREFIX.length()], PREFIX) {
        return ("", "", false)
    }
    let (c, err) = base64::std_encoding.decode_string(auth[PREFIX.length()..])
    if err != nil {
        return ("", "", false)
    }
    let cs = c as string
    (username, password, ok) = strings::cut(cs, ":")
    if not ok {
        return ("", "", false)
    }
    return (username, password, true)
}

// Request.set_basic_auth sets the request's Authorization header to use HTTP
// Basic Authentication with the provided username and password.
// With HTTP Basic Authentication the provided username and password
// are not encrypted. It should generally only be used in an HTTPS
// request.
// The username may not contain a colon. Some protocols may impose
// additional requirements on pre-escaping the username and
// password. For instance, when used with OAuth2, both arguments must
// be URL encoded first with `url::query_escape`.
export function (r: &Request).set_basic_auth(username: string, password: string) {
    r.header.set("Authorization", "Basic " + basic_auth(username, password))
}

//go:linkname parse_request_line net/http.parseRequestLine
// parse_request_line parses "GET /foo HTTP/1.1" into its three parts.
function parse_request_line(line: string) -> (string, string, string, boolean) {
    let mutable method: string = ""
    let mutable request_uri: string = ""
    let mutable proto: string = ""
    let mutable rest: string = ""
    let mutable ok1: boolean = false
    (method, rest, ok1) = strings::cut(line, " ")
    let mutable ok2: boolean = false
    (request_uri, proto, ok2) = strings::cut(rest, " ")
    if not ok1 or not ok2 {
        return ("", "", "", false)
    }
    return (method, request_uri, proto, true)
}

//go:linkname textproto_reader_pool net/http.textprotoReaderPool
let mutable textproto_reader_pool: sync::Pool

//go:linkname new_textproto_reader net/http.newTextprotoReader
function new_textproto_reader(br: &bufio::Reader) -> &textproto::Reader {
    {
        let v = textproto_reader_pool.get()
        if v != nil {
            let mutable tr = assert_as<&textproto::Reader>(v)
            tr.r = br
            return tr
        }
    }
    return textproto::new_reader(br)
}

//go:linkname put_textproto_reader net/http.putTextprotoReader
function put_textproto_reader(mutable r: &textproto::Reader) {
    r.r = nil
    textproto_reader_pool.put(r)
}

//go:linkname read_request net/http.ReadRequest
// read_request reads and parses an incoming request from b.
// ReadRequest is a low-level function and should only be used for
// specialized applications; most code should use the `Server` to read
// requests and handle them via the `Handler` interface. ReadRequest
// only supports HTTP/1.x requests. For HTTP/2, use golang.org/x/net/http2.
export function read_request(b: &bufio::Reader) -> (&Request, Error) {
    let (req, err) = read_request_inner(b)
    if err != nil {
        return (nil, err)
    }
    req.header.remove("Host")
    return (req, nil)
}

// read_mime_header is defined in package [net/textproto].
//go:linkname read_mime_header net/textproto.readMIMEHeader
extern function read_mime_header(r: &textproto::Reader, max_memory: int64, max_headers: int64) -> (textproto::MIMEHeader, Error)

// read_request_inner should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/sagernet/sing
// - github.com/v2fly/v2ray-core/v4
// - github.com/v2fly/v2ray-core/v5
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname read_request_inner net/http.readRequest
function read_request_inner(b: &bufio::Reader) -> (&Request, Error) {
    return read_request_limit(b, math::MAX_INT64)
}

//go:linkname read_request_limit net/http.readRequestLimit
function read_request_limit(b: &bufio::Reader, max_headers: int64) -> (&Request, Error) {
    let mutable req: &Request = nil
    let mutable err: Error = nil
    let mutable tp = new_textproto_reader(b)
    defer put_textproto_reader(tp)
    req = &Request {}
    let mutable s: string = ""
    {
        (s, err) = tp.read_line()
        if err != nil {
            return (nil, err)
        }
    }
    defer function() {
        if err == io::eof {
            err = io::err_unexpected_eof
        }
    }()
    let mutable ok: boolean = false
    (req.method, req.request_uri, req.proto, ok) = parse_request_line(s)
    if not ok {
        return (nil, bad_string_error("malformed HTTP request", s))
    }
    if not valid_method(req.method) {
        return (nil, bad_string_error("invalid method", req.method))
    }
    let mutable rawurl = req.request_uri
    {
        (req.proto_major, req.proto_minor, ok) = parse_http_version(req.proto)
        if not ok {
            return (nil, bad_string_error("malformed HTTP version", req.proto))
        }
    }
    let just_authority = req.method == "CONNECT" and not strings::has_prefix(rawurl, "/")
    if just_authority {
        rawurl = "http://" + rawurl
    }
    {
        (req.url, err) = url::parse_request_uri(rawurl)
        if err != nil {
            return (nil, err)
        }
    }
    if just_authority {
        req.url.scheme = ""
    }
    let mutable mime_header: textproto::MIMEHeader = nil
    (mime_header, err) = read_mime_header(tp, math::MAX_INT64, max_headers)
    if err != nil {
        if err.error() == "message too large" {
            return (nil, err_too_large)
        }
        return (nil, err)
    }
    req.header = mime_header as Header
    if req.header["Host"].length() > 1 {
        return (nil, fmt::errorf("too many Host headers"))
    }
    req.host = req.url.host
    if req.host == "" {
        req.host = req.header.get_inner("Host")
    }
    fix_pragma_cache_control(req.header)
    req.close = should_close(req.proto_major, req.proto_minor, req.header, false)
    err = read_transfer(req, b, max_headers)
    if err != nil {
        return (nil, err)
    }
    if req.is_h2_upgrade() {
        req.content_length = -1
        req.close = true
    }
    return (req, nil)
}

//go:linkname max_bytes_reader net/http.MaxBytesReader
// max_bytes_reader is similar to `io::limit_reader` but is intended for
// limiting the size of incoming request bodies. In contrast to
// io.LimitReader, MaxBytesReader's result is a ReadCloser, returns a
// non-nil error of type `&MaxBytesError` for a Read beyond the limit,
// and closes the underlying reader when its Close method is called.
// MaxBytesReader prevents clients from accidentally or maliciously
// sending a large request and wasting server resources. If possible,
// it tells the `ResponseWriter` to close the connection after the limit
// has been reached.
export function max_bytes_reader(w: ResponseWriter, r: io::ReadCloser, mutable n: int64) -> io::ReadCloser {
    if n < 0 {
        n = 0
    }
    return &MaxBytesReader { w: w, r: r, i: n, n: n }
}

// MaxBytesError is returned by `max_bytes_reader` when its read limit is exceeded.
export struct MaxBytesError {
    export limit: int64,
}

export function (e: &MaxBytesError).error() -> string {
    return "http: request body too large"
}

struct MaxBytesReader {
    w: ResponseWriter,
    r: io::ReadCloser,
    i: int64,
    n: int64,
    err: Error,
}

export function (mutable l: &MaxBytesReader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if l.err != nil {
        return (0, l.err)
    }
    if p.length() == 0 {
        return (0, nil)
    }
    if (p.length() as int64) - 1 > l.n {
        p = p[..<l.n + 1]
    }
    (n, err) = l.r.read(p)
    if n as int64 <= l.n {
        l.n -= n as int64
        l.err = err
        return (n, err)
    }
    n = l.n as integer
    l.n = 0
    // The server code and client code both use
    // maxBytesReader. This "requestTooLarge" check is
    // only used by the server code. To prevent binaries
    // which only using the HTTP Client code (such as
    // cmd/go) from also linking in the HTTP server, don't
    // use a static type assertion to the server
    // "*response" type. Check this interface instead:
    interface RequestTooLarger {
        private function request_too_large()
    }
    {
        let (res, ok) = try_as<RequestTooLarger>(l.w)
        if ok {
            res.request_too_large()
        }
    }
    l.err = &MaxBytesError { limit: l.i }
    return (n, l.err)
}

export function (l: &MaxBytesReader).close() -> Error {
    return l.r.close()
}

//go:linkname copy_values net/http.copyValues
function copy_values(mutable dst: url::Values, src: url::Values) {
    for (k, vs) in src {
        dst[k] = dst[k].extend(vs)
    }
}

//go:linkname parse_post_form net/http.parsePostForm
function parse_post_form(r: &Request) -> (url::Values, Error) {
    let mutable vs: url::Values = nil
    let mutable err: Error = nil
    if r.body == nil {
        err = errors::new("missing form body")
        return (vs, err)
    }
    let mutable ct = r.header.get("Content-Type")
    if ct == "" {
        ct = "application/octet-stream"
    }
    let mutable params: string = ""
    (ct, params, err) = mediatype::parse(ct)
    if err == nil {
        err = mediatype::parse_params(params, nil)
    }
    when {
        ct == "application/x-www-form-urlencoded" => {
            let mutable reader: io::Reader = r.body
            let mutable max_form_size = ((1 << 63) - 1) as int64
            {
                let (_, ok) = try_as<&MaxBytesReader>(r.body)
                if not ok {
                    max_form_size = (10 << 20) as int64
                    reader = io::limit_reader(r.body, max_form_size + 1)
                }
            }
            let (b, mutable e) = io::read_all(reader)
            if e != nil {
                if err == nil {
                    err = e
                }
                break
            }
            if b.length() as int64 > max_form_size {
                err = errors::new("http: POST too large")
                return (vs, err)
            }
            (vs, e) = url::parse_query(b as string)
            if err == nil {
                err = e
            }
        }
        ct == "multipart/form-data" => {
        }
    }
    return (vs, err)
}

// Request.parse_form populates r.Form and r.PostForm.
// For all requests, ParseForm parses the raw query from the URL and updates
// r.Form.
// For POST, PUT, and PATCH requests, it also reads the request body, parses it
// as a form and puts the results into both r.PostForm and r.Form. Request body
// parameters take precedence over URL query string values in r.Form.
// If the request Body's size has not already been limited by `max_bytes_reader`,
// the size is capped at 10MB.
// For other HTTP methods, or when the Content-Type is not
// application/x-www-form-urlencoded, the request Body is not read, and
// r.PostForm is initialized to a non-nil, empty value.
// `Request.parse_multipart_form` calls ParseForm automatically.
// ParseForm is idempotent.
export function (mutable r: &Request).parse_form() -> Error {
    let mutable err: Error = nil
    if r.post_form == nil {
        if r.method == "POST" or r.method == "PUT" or r.method == "PATCH" {
            (r.post_form, err) = parse_post_form(r)
        }
        if r.post_form == nil {
            r.post_form = url::Values::new()
        }
    }
    if r.form == nil {
        if r.post_form.length() > 0 {
            r.form = url::Values::new()
            copy_values(r.form, r.post_form)
        }
        let mutable new_values: url::Values = nil
        if r.url != nil {
            let mutable e: Error = nil
            (new_values, e) = url::parse_query(r.url.raw_query)
            if err == nil {
                err = e
            }
        }
        if new_values == nil {
            new_values = url::Values::new()
        }
        if r.form == nil {
            r.form = new_values
        } else {
            copy_values(r.form, new_values)
        }
    }
    return err
}

// Request.parse_multipart_form parses a request body as multipart/form-data.
// The whole request body is parsed and up to a total of maxMemory bytes of
// its file parts are stored in memory, with the remainder stored on
// disk in temporary files.
// ParseMultipartForm calls `Request.parse_form` if necessary.
// If ParseForm returns an error, ParseMultipartForm returns it but also
// continues parsing the request body.
// After one call to ParseMultipartForm, subsequent calls have no effect.
export function (mutable r: &Request).parse_multipart_form(max_memory: int64) -> Error {
    if r.multipart_form == multipart_by_reader {
        return errors::new("http: multipart handled by MultipartReader")
    }
    let mutable parse_form_err: Error = nil
    if r.form == nil {
        parse_form_err = r.parse_form()
    }
    if r.multipart_form != nil {
        return nil
    }
    let (mutable mr, mutable err) = r.multipart_reader_inner(false)
    if err != nil {
        return err
    }
    let mutable f: &multipart::Form = nil
    (f, err) = mr.read_form(max_memory)
    if err != nil {
        return err
    }
    if r.post_form == nil {
        r.post_form = url::Values::new()
    }
    for (k, v) in f.value {
        r.form[k] = r.form[k].extend(v)
        r.post_form[k] = r.post_form[k].extend(v)
    }
    r.multipart_form = f
    return parse_form_err
}

// Request.form_value returns the first value for the named component of the query.
// The precedence order:
// 1. application/x-www-form-urlencoded form body (POST, PUT, PATCH only)
// 2. query parameters (always)
// 3. multipart/form-data form body (always)
// FormValue calls `Request.parse_multipart_form` and `Request.parse_form`
// if necessary and ignores any errors returned by these functions.
// If key is not present, FormValue returns the empty string.
// To access multiple values of the same key, call ParseForm and
// then inspect `Request.form` directly.
export function (mutable r: &Request).form_value(key: string) -> string {
    if r.form == nil {
        r.parse_multipart_form(DEFAULT_MAX_MEMORY)
    }
    {
        let vs = r.form[key]
        if vs.length() > 0 {
            return vs[0]
        }
    }
    return ""
}

// Request.post_form_value returns the first value for the named component of the POST,
// PUT, or PATCH request body. URL query parameters are ignored.
// PostFormValue calls `Request.parse_multipart_form` and `Request.parse_form` if necessary and ignores
// any errors returned by these functions.
// If key is not present, PostFormValue returns the empty string.
export function (mutable r: &Request).post_form_value(key: string) -> string {
    if r.post_form == nil {
        r.parse_multipart_form(DEFAULT_MAX_MEMORY)
    }
    {
        let vs = r.post_form[key]
        if vs.length() > 0 {
            return vs[0]
        }
    }
    return ""
}

// Request.form_file returns the first file for the provided form key.
// FormFile calls `Request.parse_multipart_form` and `Request.parse_form` if necessary.
export function (mutable r: &Request).form_file(key: string) -> (multipart::File, &multipart::FileHeader, Error) {
    if r.multipart_form == multipart_by_reader {
        return (nil, nil, errors::new("http: multipart handled by MultipartReader"))
    }
    if r.multipart_form == nil {
        let err = r.parse_multipart_form(DEFAULT_MAX_MEMORY)
        if err != nil {
            return (nil, nil, err)
        }
    }
    if r.multipart_form != nil and r.multipart_form.file != nil {
        {
            let mutable fhs = r.multipart_form.file[key]
            if fhs.length() > 0 {
                let (f, err) = fhs[0].open()
                return (f, fhs[0], err)
            }
        }
    }
    return (nil, nil, err_missing_file)
}

// Request.path_value returns the value for the named path wildcard in the `ServeMux` pattern
// that matched the request.
// It returns the empty string if the request was not matched against a pattern
// or there is no such wildcard in the pattern.
// The value is unescaped. For example, if the pattern "/b/{bucket}" matches
// the path "/b/a%2fb", PathValue("bucket") returns "a/b".
export function (mutable r: &Request).path_value(name: string) -> string {
    {
        let i = r.pat_index(name)
        if i >= 0 {
            return r.matches[i]
        }
    }
    return r.other_values[name]
}

// Request.set_path_value sets name to value, so that subsequent calls to r.PathValue(name)
// return value.
// It does not unescape value.
export function (mutable r: &Request).set_path_value(name: string, value: string) {
    {
        let i = r.pat_index(name)
        if i >= 0 {
            r.matches[i] = value
        } else {
            if r.other_values == nil {
                r.other_values = ({string: string})::new()
            }
            r.other_values[name] = value
        }
    }
}

// Request.pat_index returns the index of name in the list of named wildcards of the
// request's pattern, or -1 if there is no such name.
function (r: &Request).pat_index(name: string) -> integer {
    if r.pat == nil {
        return -1
    }
    let mutable i = 0
    for seg in r.pat.segments {
        if seg.wild and seg.s != "" {
            if name == seg.s {
                return i
            }
            i += 1
        }
    }
    return -1
}

function (r: &Request).expects_continue() -> boolean {
    return has_token(r.header.get_inner("Expect"), "100-continue")
}

function (r: &Request).wants_http10_keep_alive() -> boolean {
    if r.proto_major != 1 or r.proto_minor != 0 {
        return false
    }
    return has_token(r.header.get_inner("Connection"), "keep-alive")
}

function (r: &Request).wants_close() -> boolean {
    if r.close {
        return true
    }
    return has_token(r.header.get_inner("Connection"), "close")
}

function (r: &Request).close_body() -> Error {
    if r.body == nil {
        return nil
    }
    return r.body.close()
}

function (r: &Request).is_replayable() -> boolean {
    if r.body == nil or r.body == no_body or r.get_body != nil {
        when value_or_default(r.method, "GET") is {
            "GET" | "HEAD" | "OPTIONS" | "TRACE" => {
                return true
            }
        }
        if r.header.has("Idempotency-Key") or r.header.has("X-Idempotency-Key") {
            return true
        }
    }
    return false
}

// Request.outgoing_length reports the Content-Length of this outgoing (Client) request.
// It maps 0 into -1 (unknown) when the Body is non-nil.
function (r: &Request).outgoing_length() -> int64 {
    if r.body == nil or r.body == no_body {
        return 0
    }
    if r.content_length != 0 {
        return r.content_length
    }
    return -1
}

//go:linkname request_method_usually_lacks_body net/http.requestMethodUsuallyLacksBody
// request_method_usually_lacks_body reports whether the given request
// method is one that typically does not involve a request body.
// This is used by the Transport (via
// transferWriter.shouldSendChunkedRequestBody) to determine whether
// we try to test-read a byte from a non-nil Request.Body when
// Request.outgoingLength() returns -1. See the comments in
// shouldSendChunkedRequestBody.
function request_method_usually_lacks_body(method: string) -> boolean {
    when method is {
        "GET" | "HEAD" | "DELETE" | "OPTIONS" | "PROPFIND" | "SEARCH" => {
            return true
        }
    }
    return false
}

// Request.requires_http1 reports whether this request requires being sent on
// an HTTP/1 connection.
function (r: &Request).requires_http1() -> boolean {
    return has_token(r.header.get("Connection"), "upgrade") and ascii::equal_fold(r.header.get("Upgrade"), "websocket")
}
