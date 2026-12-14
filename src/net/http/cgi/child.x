// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements CGI from the perspective of a child
// process.

// Translated from go1.27.5 src/net/http/cgi/child.go
module cgi

import bufio
import crypto.tls
import errors
import fmt
import io
import net
import net.http
import net.url
import os
import strconv
import strings

// request returns the HTTP request as represented in the current
// environment. This assumes the current program is being run
// by a web server in a CGI environment.
// The returned Request's Body is populated, if applicable.
export function request() -> (&http::Request, Error) {
    let (mutable r, err) = request_from_map(env_map(os::environ()))
    if err != nil {
        return (nil, err)
    }
    if r.content_length > 0 {
        r.body = io::nop_closer(io::limit_reader(os::stdin, r.content_length))
    }
    return (r, nil)
}

function env_map(env: [string]) -> {string: string} {
    let mutable m = ({string: string})::new()
    for kv in env {
        {
            let (k, v, ok) = strings::cut(kv, "=")
            if ok {
                m[k] = v
            }
        }
    }
    return m
}

// request_from_map creates an `http::Request` from CGI variables.
// The returned Request's Body field is not populated.
export function request_from_map(params: {string: string}) -> (&http::Request, Error) {
    let mutable r = &http::Request {}
    r.method = params["REQUEST_METHOD"]
    if r.method == "" {
        return (nil, errors::new("cgi: no REQUEST_METHOD in environment"))
    }
    r.proto = params["SERVER_PROTOCOL"]
    let mutable ok: boolean = false
    if r.proto == "INCLUDED" {
        (r.proto_major, r.proto_minor) = (1, 0)
    } else {
        {
            (r.proto_major, r.proto_minor, ok) = http::parse_http_version(r.proto)
            if not ok {
                return (nil, errors::new("cgi: invalid SERVER_PROTOCOL version"))
            }
        }
    }
    r.close = true
    r.trailer = http::Header::new()
    r.header = http::Header::new()
    r.host = params["HTTP_HOST"]
    {
        let lenstr = params["CONTENT_LENGTH"]
        if lenstr != "" {
            let (clen, err) = strconv::parse_int(lenstr, 10, 64)
            if err != nil {
                return (nil, errors::new("cgi: bad CONTENT_LENGTH in environment: " + lenstr))
            }
            r.content_length = clen
        }
    }
    {
        let ct = params["CONTENT_TYPE"]
        if ct != "" {
            r.header.set("Content-Type", ct)
        }
    }
    for (k, v) in params {
        if k == "HTTP_HOST" {
            continue
        }
        {
            let (after, found) = strings::cut_prefix(k, "HTTP_")
            if found {
                r.header.add(strings::replace_all(after, "_", "-"), v)
            }
        }
    }
    let mutable uri_str = params["REQUEST_URI"]
    if uri_str == "" {
        uri_str = params["SCRIPT_NAME"] + params["PATH_INFO"]
        let s = params["QUERY_STRING"]
        if s != "" {
            uri_str += "?" + s
        }
    }
    {
        let s = params["HTTPS"]
        if s == "on" or s == "ON" or s == "1" {
            r.tls = &tls::ConnectionState { handshake_complete: true }
        }
    }
    if r.host != "" {
        let mutable rawurl = r.host + uri_str
        if r.tls == nil {
            rawurl = "http://" + rawurl
        } else {
            rawurl = "https://" + rawurl
        }
        let (url, err) = url::parse(rawurl)
        if err != nil {
            return (nil, errors::new("cgi: failed to parse host and REQUEST_URI into a URL: " + rawurl))
        }
        r.url = url
    }
    if r.url == nil {
        let (url, err) = url::parse(uri_str)
        if err != nil {
            return (nil, errors::new("cgi: failed to parse REQUEST_URI into a URL: " + uri_str))
        }
        r.url = url
    }
    let (remote_port, _) = strconv::atoi(params["REMOTE_PORT"])
    r.remote_addr = net::join_host_port(params["REMOTE_ADDR"], strconv::itoa(remote_port))
    return (r, nil)
}

// serve executes the provided `Handler` on the currently active CGI
// request, if any. If there's no current CGI environment
// an error is returned. The provided handler may be nil to use
// `http::default_serve_mux`.
export function serve(mutable handler: http::Handler) -> Error {
    let (mutable req, mutable err) = request()
    if err != nil {
        return err
    }
    if req.body == nil {
        req.body = http::no_body
    }
    if handler == nil {
        handler = http::default_serve_mux
    }
    let mutable rw = &Response { req: req, header_field: http::Header::new(), bufw: bufio::new_writer(os::stdout) }
    handler.serve_http(rw, req)
    rw.write(nil)
    {
        err = rw.bufw.flush()
        if err != nil {
            return err
        }
    }
    return nil
}

struct Response {
    req: &http::Request,
    header_field: http::Header,
    code: integer,
    wrote_header: boolean,
    wrote_cgi_header: boolean,
    bufw: &bufio::Writer,
}

export function (mutable r: &Response).flush() {
    r.bufw.flush()
}

export function (r: &Response).header() -> http::Header {
    return r.header_field
}

export function (mutable r: &Response).write(p: [byte]) -> (integer, Error) {
    if not r.wrote_header {
        r.write_header(http::STATUS_OK)
    }
    if not r.wrote_cgi_header {
        r.write_cgi_header(p)
    }
    return r.bufw.write(p)
}

export function (mutable r: &Response).write_header(code: integer) {
    if r.wrote_header {
        fmt::fprintf(os::stderr, "CGI attempted to write header twice on request for %s", r.req.url)
        return
    }
    r.wrote_header = true
    r.code = code
}

// Response.write_cgi_header finalizes the header sent to the client and writes it to the output.
// p is not written by writeHeader, but is the first chunk of the body
// that will be written. It is sniffed for a Content-Type if none is
// set explicitly.
function (mutable r: &Response).write_cgi_header(p: [byte]) {
    if r.wrote_cgi_header {
        return
    }
    r.wrote_cgi_header = true
    fmt::fprintf(r.bufw, "Status: %d %s\r\n", r.code, http::status_text(r.code))
    {
        let (_, has_type) = r.header_field["Content-Type"]
        if not has_type {
            r.header_field.set("Content-Type", http::detect_content_type(p))
        }
    }
    r.header_field.write(r.bufw)
    r.bufw.write_string("\r\n")
    r.bufw.flush()
}
