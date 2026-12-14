// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// HTTP Response reading and parsing.

// Translated from go1.27.5 src/net/http/response.go
module http

import bufio
import bytes
import crypto.tls
import errors
import fmt
import io
import math
import net.textproto
import net.url
import strconv
import strings
import "golang.org/x/net/http/httpguts"

let resp_exclude_header = { "Content-Length": true, "Transfer-Encoding": true, "Trailer": true }

// Response represents the response from an HTTP request.
// The `Client` and `Transport` return Responses from servers once
// the response headers have been received. The response body
// is streamed on demand as the Body field is read.
export struct Response {
    export status: string,
    export status_code: integer,
    export proto: string,
    export proto_major: integer,
    export proto_minor: integer,
    export header: Header,
    export body: io::ReadCloser,
    export content_length: int64,
    export transfer_encoding: [string],
    export close: boolean,
    export uncompressed: boolean,
    export trailer: Header,
    export request: &Request,
    export tls: &tls::ConnectionState,
}

// Response.cookies parses and returns the cookies set in the Set-Cookie headers.
export function (r: &Response).cookies() -> [&Cookie] {
    return read_set_cookies(r.header)
}

// err_no_location is returned by the `Response.location` method
// when no Location header is present.
export let err_no_location = errors::new("http: no Location header in response")

// Response.location returns the URL of the response's "Location" header,
// if present. Relative redirects are resolved relative to
// `Response.request`. `err_no_location` is returned if no
// Location header is present.
export function (mutable r: &Response).location() -> (&url::URL, Error) {
    let lv = r.header.get("Location")
    if lv == "" {
        return (nil, err_no_location)
    }
    if r.request != nil and r.request.url != nil {
        return r.request.url.parse(lv)
    }
    return url::parse(lv)
}

// read_response reads and returns an HTTP response from r.
// The req parameter optionally specifies the `Request` that corresponds
// to this `Response`. If nil, a GET request is assumed.
// Clients must call resp.Body.Close when finished reading resp.Body.
// After that call, clients can inspect resp.Trailer to find key/value
// pairs included in the response trailer.
export function read_response(r: &bufio::Reader, req: &Request) -> (&Response, Error) {
    let mutable tp = textproto::new_reader(r)
    let mutable resp = &Response { request: req }
    let (line, mutable err) = tp.read_line()
    if err != nil {
        if err == io::eof {
            err = io::err_unexpected_eof
        }
        return (nil, err)
    }
    let (proto, status, mutable ok) = strings::cut(line, " ")
    if not ok {
        return (nil, bad_string_error("malformed HTTP response", line))
    }
    resp.proto = proto
    resp.status = strings::trim_left(status, " ")
    let (status_code, _, _) = strings::cut(resp.status, " ")
    if status_code.length() != 3 {
        return (nil, bad_string_error("malformed HTTP status code", status_code))
    }
    (resp.status_code, err) = strconv::atoi(status_code)
    if err != nil or resp.status_code < 0 {
        return (nil, bad_string_error("malformed HTTP status code", status_code))
    }
    {
        (resp.proto_major, resp.proto_minor, ok) = parse_http_version(resp.proto)
        if not ok {
            return (nil, bad_string_error("malformed HTTP version", resp.proto))
        }
    }
    let mutable mime_header: textproto::MIMEHeader = nil
    (mime_header, err) = tp.read_mime_header()
    if err != nil {
        if err == io::eof {
            err = io::err_unexpected_eof
        }
        return (nil, err)
    }
    resp.header = mime_header as Header
    fix_pragma_cache_control(resp.header)
    err = read_transfer(resp, r, math::MAX_INT64)
    if err != nil {
        return (nil, err)
    }
    return (resp, nil)
}

// RFC 7234, section 5.4: Should treat
// Pragma: no-cache
// like
// Cache-Control: no-cache
function fix_pragma_cache_control(mutable header: Header) {
    {
        let (hp, ok) = header["Pragma"]
        if ok and hp.length() > 0 and hp[0] == "no-cache" {
            {
                let (_, presentcc) = header["Cache-Control"]
                if not presentcc {
                    header["Cache-Control"] = ["no-cache"]
                }
            }
        }
    }
}

// Response.proto_at_least reports whether the HTTP protocol used
// in the response is at least major.minor.
export function (r: &Response).proto_at_least(major: integer, minor: integer) -> boolean {
    return r.proto_major > major or (r.proto_major == major and r.proto_minor >= minor)
}

// Response.write writes r to w in the HTTP/1.x server response format,
// including the status line, headers, body, and optional trailer.
// This method consults the following fields of the response r:
// StatusCode
// ProtoMajor
// ProtoMinor
// Request.Method
// TransferEncoding
// Trailer
// Body
// ContentLength
// Header, values for non-canonical keys will have unpredictable behavior
// The Response Body is closed after it is sent.
export function (r: &Response).write(w: io::Writer) -> Error {
    let mutable text = r.status
    if text == "" {
        text = status_text(r.status_code)
        if text == "" {
            text = "status code " + strconv::itoa(r.status_code)
        }
    } else {
        text = strings::trim_prefix(text, strconv::itoa(r.status_code) + " ")
    }
    {
        let (_, err) = fmt::fprintf(w, "HTTP/%d.%d %03d %s\r\n", r.proto_major, r.proto_minor, r.status_code, text)
        if err != nil {
            return err
        }
    }
    let mutable r1 = &Response {}
    *r1 = *r
    if r1.content_length == 0 and r1.body != nil {
        let buf: [byte; 1] = ([byte; 1])::zero()
        let (n, err) = r1.body.read(buf[..])
        if err != nil and err != io::eof {
            return err
        }
        if n == 0 {
            r1.body = no_body
        } else {
            r1.content_length = -1
            r1.body = Anon_response_0 { reader: io::multi_reader(bytes::new_reader(buf[..<1]), r.body), closer: r.body }
        }
    }
    if r1.content_length == -1 and not r1.close and r1.proto_at_least(1, 1) and not chunked(r1.transfer_encoding) and not r1.uncompressed {
        r1.close = true
    }
    let (mutable tw, mutable err) = new_transfer_writer(r1)
    if err != nil {
        return err
    }
    err = tw.write_header(w, nil)
    if err != nil {
        return err
    }
    err = r.header.write_subset(w, resp_exclude_header)
    if err != nil {
        return err
    }
    let content_length_already_sent = tw.should_send_content_length()
    if r1.content_length == 0 and not chunked(r1.transfer_encoding) and not content_length_already_sent and body_allowed_for_status(r.status_code) {
        {
            let (_, err) = io::write_string(w, "Content-Length: 0\r\n")
            if err != nil {
                return err
            }
        }
    }
    {
        let (_, err) = io::write_string(w, "\r\n")
        if err != nil {
            return err
        }
    }
    err = tw.write_body(w)
    if err != nil {
        return err
    }
    return nil
}

function (r: &Response).close_body() {
    if r.body != nil {
        r.body.close()
    }
}

// Response.body_is_writable reports whether the Body supports writing. The
// Transport returns Writable bodies for 101 Switching Protocols
// responses.
// The Transport uses this method to determine whether a persistent
// connection is done being managed from its perspective. Once we
// return a writable response body to a user, the net/http package is
// done managing that connection.
function (r: &Response).body_is_writable() -> boolean {
    let (_, ok) = try_as<io::Writer>(r.body)
    return ok
}

// Response.is_protocol_switch reports whether the response code and header
// indicate a successful protocol upgrade response.
function (r: &Response).is_protocol_switch() -> boolean {
    return is_protocol_switch_response(r.status_code, r.header)
}

// is_protocol_switch_response reports whether the response code and
// response header indicate a successful protocol upgrade response.
function is_protocol_switch_response(code: integer, h: Header) -> boolean {
    return code == STATUS_SWITCHING_PROTOCOLS and is_protocol_switch_header(h)
}

// is_protocol_switch_header reports whether the request or response header
// is for a protocol switch.
function is_protocol_switch_header(h: Header) -> boolean {
    return h.get("Upgrade") != "" and httpguts::header_values_contains_token(h["Connection"], "Upgrade")
}

struct Anon_response_0 {
    export reader: io::Reader,
    export closer: io::Closer,
}

export function (self_recv: Anon_response_0).close() -> Error {
    return self_recv.closer.close()
}

export function (self_recv: Anon_response_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
