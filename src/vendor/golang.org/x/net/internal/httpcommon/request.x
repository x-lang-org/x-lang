// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/httpcommon/request.go
module httpcommon

import context
import errors
import fmt
import net.http.httptrace
import net.textproto
import net.url
import sort
import strconv
import strings
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/http2/hpack"

export let err_request_header_list_size = errors::new("request header list larger than peer's advertised limit")

// Request is a subset of http.Request.
// It'd be simpler to pass an *http.Request, of course, but we can't depend on net/http
// without creating a dependency cycle.
export struct Request {
    export url: &url::URL,
    export method: string,
    export host: string,
    export header: {string: [string]},
    export trailer: {string: [string]},
    export actual_content_length: int64,
}

// EncodeHeadersParam is parameters to EncodeHeaders.
export struct EncodeHeadersParam {
    export request: Request,
    export add_gzip_header: boolean,
    export peer_max_header_list_size: uint64,
    export default_user_agent: string,
}

// EncodeHeadersResult is the result of EncodeHeaders.
export struct EncodeHeadersResult {
    export has_body: boolean,
    export has_trailers: boolean,
}

// encode_headers constructs request headers common to HTTP/2 and HTTP/3.
// It validates a request and calls headerf with each pseudo-header and header
// for the request.
// The headerf function is called with the validated, canonicalized header name.
export function encode_headers(ctx: context::Context, param: EncodeHeadersParam, headerf: (string, string) -> unit) -> (EncodeHeadersResult, Error) {
    let mutable res = EncodeHeadersResult {}
    let mutable req = param.request
    {
        let err = check_conn_headers(req.header)
        if err != nil {
            return (res, err)
        }
    }
    if req.url == nil {
        return (res, errors::new("Request.URL is nil"))
    }
    let mutable host = req.host
    if host == "" {
        host = req.url.host
    }
    let mutable err: Error = nil
    (host, err) = httpguts::punycode_host_port(host)
    if err != nil {
        return (res, err)
    }
    if not httpguts::valid_host_header(host) {
        return (res, errors::new("invalid Host header"))
    }
    let mutable is_normal_connect = false
    let mutable protocol: string = ""
    {
        let vv = req.header[":protocol"]
        if vv.length() > 0 {
            protocol = vv[0]
        }
    }
    if req.method == "CONNECT" and protocol == "" {
        is_normal_connect = true
    } else if protocol != "" and req.method != "CONNECT" {
        return (res, errors::new("invalid :protocol header in non-CONNECT request"))
    }
    let mutable path: string = ""
    if not is_normal_connect {
        path = req.url.request_uri()
        if not valid_pseudo_path(path) {
            let orig = path
            path = strings::trim_prefix(path, req.url.scheme + "://" + host)
            if not valid_pseudo_path(path) {
                if req.url.opaque != "" {
                    return (res, fmt::errorf("invalid request :path %q from URL.Opaque = %q", orig, req.url.opaque))
                } else {
                    return (res, fmt::errorf("invalid request :path %q", orig))
                }
            }
        }
    }
    {
        let err = validate_headers(req.header)
        if err != "" {
            return (res, fmt::errorf("invalid HTTP header %s", err))
        }
    }
    {
        let err = validate_headers(req.trailer)
        if err != "" {
            return (res, fmt::errorf("invalid HTTP trailer %s", err))
        }
    }
    let mutable trailers: string = ""
    (trailers, err) = comma_separated_trailers(req.trailer)
    if err != nil {
        return (res, err)
    }
    let enumerate_headers = function(f: (string, string) -> unit) {
        f(":authority", host)
        let mutable m = req.method
        if m == "" {
            m = "GET"
        }
        f(":method", m)
        if not is_normal_connect {
            f(":path", path)
            f(":scheme", req.url.scheme)
        }
        if protocol != "" {
            f(":protocol", protocol)
        }
        if trailers != "" {
            f("trailer", trailers)
        }
        let mutable did_ua: boolean = false
        for (k, vv) in req.header {
            if ascii_equal_fold(k, "host") or ascii_equal_fold(k, "content-length") {
                continue
            } else if ascii_equal_fold(k, "connection") or ascii_equal_fold(k, "proxy-connection") or ascii_equal_fold(k, "transfer-encoding") or ascii_equal_fold(k, "upgrade") or ascii_equal_fold(k, "keep-alive") {
                continue
            } else if ascii_equal_fold(k, "user-agent") {
                did_ua = true
                if vv.length() < 1 {
                    continue
                }
                vv = vv[..<1]
                if vv[0] == "" {
                    continue
                }
            } else if ascii_equal_fold(k, "cookie") {
                for v in vv {
                    loop {
                        let mutable p = strings::index_byte(v, ';')
                        if p < 0 {
                            break
                        }
                        f("cookie", v[..<p])
                        p += 1
                        while p + 1 <= v.length() and v[p] == ' ' {
                            p += 1
                        }
                        v = v[p..]
                    }
                    if v.length() > 0 {
                        f("cookie", v)
                    }
                }
                continue
            } else if k == ":protocol" {
                continue
            }
            for v in vv {
                f(k, v)
            }
        }
        if should_send_req_content_length(req.method, req.actual_content_length) {
            f("content-length", strconv::format_int(req.actual_content_length, 10))
        }
        if param.add_gzip_header {
            f("accept-encoding", "gzip")
        }
        if not did_ua {
            f("user-agent", param.default_user_agent)
        }
    }
    if param.peer_max_header_list_size > 0 {
        let mutable hl_size = 0 as uint64
        enumerate_headers(function(name: string, value: string) {
            let hf = hpack::HeaderField { name: name, value: value }
            hl_size += hf.size() as uint64
        })
        if hl_size > param.peer_max_header_list_size {
            return (res, err_request_header_list_size)
        }
    }
    let trace = httptrace::context_client_trace(ctx)
    enumerate_headers(function(mutable name: string, value: string) {
        let mutable ascii: boolean = false
        (name, ascii) = lower_header(name)
        if not ascii {
            return
        }
        headerf(name, value)
        if trace != nil and trace.wrote_header_field != nil {
            trace.wrote_header_field(name, [value])
        }
    })
    res.has_body = req.actual_content_length != 0
    res.has_trailers = trailers != ""
    return (res, nil)
}

// is_request_gzip reports whether we should add an Accept-Encoding: gzip header
// for a request.
export function is_request_gzip(method: string, header: {string: [string]}, disable_compression: boolean) -> boolean {
    if not disable_compression and header["Accept-Encoding"].length() == 0 and header["Range"].length() == 0 and method != "HEAD" {
        return true
    }
    return false
}

// check_conn_headers checks whether req has any invalid connection-level headers.
// https://www.rfc-editor.org/rfc/rfc9114.html#section-4.2-3
// https://www.rfc-editor.org/rfc/rfc9113.html#section-8.2.2-1
// Certain headers are special-cased as okay but not transmitted later.
// For example, we allow "Transfer-Encoding: chunked", but drop the header when encoding.
function check_conn_headers(h: {string: [string]}) -> Error {
    {
        let vv = h["Upgrade"]
        if vv.length() > 0 and vv[0] != "" and vv[0] != "chunked" {
            return fmt::errorf("invalid Upgrade request header: %q", vv)
        }
    }
    {
        let vv = h["Transfer-Encoding"]
        if vv.length() > 0 and (vv.length() > 1 or (vv[0] != "" and vv[0] != "chunked")) {
            return fmt::errorf("invalid Transfer-Encoding request header: %q", vv)
        }
    }
    {
        let vv = h["Connection"]
        if vv.length() > 0 and (vv.length() > 1 or (vv[0] != "" and not ascii_equal_fold(vv[0], "close") and not ascii_equal_fold(vv[0], "keep-alive"))) {
            return fmt::errorf("invalid Connection request header: %q", vv)
        }
    }
    return nil
}

function comma_separated_trailers(trailer: {string: [string]}) -> (string, Error) {
    let mutable keys = ([string])::with_capacity(trailer.length())
    for k in trailer.keys() {
        k = canonical_header(k)
        when k is {
            "Transfer-Encoding" | "Trailer" | "Content-Length" => {
                return ("", fmt::errorf("invalid Trailer key %q", k))
            }
        }
        keys = keys.appending(k)
    }
    if keys.length() > 0 {
        sort::strings(keys)
        return (strings::join(keys, ","), nil)
    }
    return ("", nil)
}

// valid_pseudo_path reports whether v is a valid :path pseudo-header
// value. It must be either:
// - a non-empty string starting with '/'
// - the string '*', for OPTIONS requests.
// For now this is only used a quick check for deciding when to clean
// up Opaque URLs before sending requests from the Transport.
// See golang.org/issue/16847
// We used to enforce that the path also didn't start with "//", but
// Google's GFE accepts such paths and Chrome sends them, so ignore
// that part of the spec. See golang.org/issue/19103.
function valid_pseudo_path(v: string) -> boolean {
    return (v.length() > 0 and v[0] == '/') or v == "*"
}

function validate_headers(hdrs: {string: [string]}) -> string {
    for (k, vv) in hdrs {
        if not httpguts::valid_header_field_name(k) and k != ":protocol" {
            return fmt::sprintf("name %q", k)
        }
        for v in vv {
            if not httpguts::valid_header_field_value(v) {
                return fmt::sprintf("value for header %q", k)
            }
        }
    }
    return ""
}

// should_send_req_content_length reports whether we should send
// a "content-length" request header. This logic is basically a copy of the net/http
// transferWriter.shouldSendContentLength.
// The contentLength is the corrected contentLength (so 0 means actually 0, not unknown).
// -1 means unknown.
function should_send_req_content_length(method: string, content_length: int64) -> boolean {
    if content_length > 0 {
        return true
    }
    if content_length < 0 {
        return false
    }
    when method is {
        "POST" | "PUT" | "PATCH" => {
            return true
        }
        _ => {
            return false
        }
    }
}

// ServerRequestParam is parameters to NewServerRequest.
export struct ServerRequestParam {
    export method: string,
    export scheme: string,
    export authority: string,
    export path: string,
    export protocol: string,
    export header: {string: [string]},
}

// ServerRequestResult is the result of NewServerRequest.
export struct ServerRequestResult {
    export url: &url::URL,
    export request_uri: string,
    export trailer: {string: [string]},
    export needs_continue: boolean,
    export invalid_reason: string,
}

export function new_server_request(mutable rp: ServerRequestParam) -> ServerRequestResult {
    let needs_continue = httpguts::header_values_contains_token(rp.header["Expect"], "100-continue")
    if needs_continue {
        rp.header.remove("Expect")
    }
    {
        let cookies = rp.header["Cookie"]
        if cookies.length() > 1 {
            rp.header["Cookie"] = [strings::join(cookies, "; ")]
        }
    }
    let mutable trailer: {string: [string]} = nil
    for v in rp.header["Trailer"] {
        for key in strings::split(v, ",") {
            key = textproto::canonical_mime_header_key(textproto::trim_string(key))
            when key is {
                "Transfer-Encoding" | "Trailer" | "Content-Length" => {
                }
                _ => {
                    if trailer == nil {
                        trailer = ({string: [string]})::new()
                    }
                    trailer[key] = nil
                }
            }
        }
    }
    rp.header.remove("Trailer")
    if strings::index_byte(rp.authority, '@') != -1 and (rp.scheme == "http" or rp.scheme == "https") {
        return ServerRequestResult { invalid_reason: "userinfo_in_authority" }
    }
    let mutable url_: &url::URL = nil
    let mutable request_uri: string = ""
    if rp.method == "CONNECT" and rp.protocol == "" {
        url_ = &url::URL { host: rp.authority }
        request_uri = rp.authority
    } else {
        if rp.path == "" or (rp.path[0] != '/' and rp.path != "*") {
            return ServerRequestResult { invalid_reason: "bad_path" }
        }
        let mutable err: Error = nil
        (url_, err) = url::parse_request_uri(rp.path)
        if err != nil {
            return ServerRequestResult { invalid_reason: "bad_path" }
        }
        request_uri = rp.path
    }
    return ServerRequestResult { url: url_, needs_continue: needs_continue, request_uri: request_uri, trailer: trailer }
}
