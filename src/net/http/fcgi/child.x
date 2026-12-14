// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/fcgi/child.go
module fcgi

import context
import errors
import fmt
import io
import net
import net.http
import net.http.cgi
import os
import strings
import time

// Request holds the state for an in-progress request. As soon as it's complete,
// it's converted to an http.Request.
struct Request {
    pw: &io::PipeWriter,
    req_id: uint16,
    params: {string: string},
    buf: [byte; 1024],
    raw_params: [byte],
    keep_conn: boolean,
}

// EnvVarsContextKey uniquely identifies a mapping of CGI
// environment variables to their values in a request context
struct EnvVarsContextKey {}

function new_request(req_id: uint16, flags: uint8) -> &Request {
    let mutable r = &Request { req_id: req_id, params: ({string: string})::new(), keep_conn: flags & FLAG_KEEP_CONN != 0 }
    r.raw_params = r.buf[..<0]
    return r
}

// Request.parse_params reads an encoded [byte] into Params.
function (mutable r: &Request).parse_params() {
    let mutable text = r.raw_params
    r.raw_params = nil
    while text.length() > 0 {
        let (key_len, mutable n) = read_size(text)
        if n == 0 {
            return
        }
        text = text[n..]
        let mutable val_len: uint32 = 0
        (val_len, n) = read_size(text)
        if n == 0 {
            return
        }
        text = text[n..]
        if (key_len as integer) + (val_len as integer) > text.length() {
            return
        }
        let key = read_string(text, key_len)
        text = text[key_len..]
        let val = read_string(text, val_len)
        text = text[val_len..]
        r.params[key] = val
    }
}

// Response implements http.ResponseWriter.
struct Response {
    req: &Request,
    header_field: http::Header,
    code: integer,
    wrote_header: boolean,
    wrote_cgi_header: boolean,
    w: &BufWriter,
}

function new_response(c: &Child, req: &Request) -> &Response {
    return &Response { req: req, header_field: http::Header::new(), w: new_writer(c.conn, TYPE_STDOUT, req.req_id) }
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
    return r.w.writer.write(p)
}

export function (mutable r: &Response).write_header(code: integer) {
    if r.wrote_header {
        return
    }
    r.wrote_header = true
    r.code = code
    if code == http::STATUS_NOT_MODIFIED {
        r.header_field.del("Content-Type")
        r.header_field.del("Content-Length")
        r.header_field.del("Transfer-Encoding")
    }
    if r.header_field.get("Date") == "" {
        r.header_field.set("Date", time::now().utc().format(http::TIME_FORMAT))
    }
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
    fmt::fprintf(r.w, "Status: %d %s\r\n", r.code, http::status_text(r.code))
    {
        let (_, has_type) = r.header_field["Content-Type"]
        if r.code != http::STATUS_NOT_MODIFIED and not has_type {
            r.header_field.set("Content-Type", http::detect_content_type(p))
        }
    }
    r.header_field.write(r.w)
    r.w.writer.write_string("\r\n")
    r.w.writer.flush()
}

export function (mutable r: &Response).flush() {
    if not r.wrote_header {
        r.write_header(http::STATUS_OK)
    }
    r.w.writer.flush()
}

export function (mutable r: &Response).close() -> Error {
    r.flush()
    return r.w.close()
}

struct Child {
    conn: &Conn,
    handler: http::Handler,
    requests: {uint16: &Request},
}

function new_child(rwc: io::ReadWriteCloser, handler: http::Handler) -> &Child {
    return &Child { conn: new_conn(rwc), handler: handler, requests: ({uint16: &Request})::new() }
}

function (mutable c: &Child).serve() {
    defer c.conn.close()
    defer c.clean_up()
    let mutable rec = Record {}
    loop {
        {
            let err = rec.read(c.conn.rwc)
            if err != nil {
                return
            }
        }
        {
            let err = c.handle_record(&rec)
            if err != nil {
                return
            }
        }
    }
}

let err_close_conn = errors::new("fcgi: connection should be closed")

let empty_body = io::nop_closer(strings::new_reader(""))

// err_request_aborted is returned by Read when a handler attempts to read the
// body of a request that has been aborted by the web server.
export let err_request_aborted = errors::new("fcgi: request aborted by web server")

// err_conn_closed is returned by Read when a handler attempts to read the body of
// a request after the connection to the web server has been closed.
export let err_conn_closed = errors::new("fcgi: connection to web server closed")

function (mutable c: &Child).handle_record(mutable rec: &Record) -> Error {
    let (mutable req, ok) = c.requests[rec.h.id]
    if not ok and rec.h.type != TYPE_BEGIN_REQUEST and rec.h.type != TYPE_GET_VALUES {
        return nil
    }
    when rec.h.type is {
        TYPE_BEGIN_REQUEST => {
            if req != nil {
                return errors::new("fcgi: received ID that is already in-flight")
            }
            let mutable br = BeginRequest {}
            {
                let err = br.read(rec.content())
                if err != nil {
                    return err
                }
            }
            if br.role != ROLE_RESPONDER {
                c.conn.write_end_request(rec.h.id, 0, STATUS_UNKNOWN_ROLE)
                return nil
            }
            req = new_request(rec.h.id, br.flags)
            c.requests[rec.h.id] = req
            return nil
        }
        TYPE_PARAMS => {
            if rec.content().length() > 0 {
                req.raw_params = req.raw_params.extend(rec.content())
                return nil
            }
            req.parse_params()
            return nil
        }
        TYPE_STDIN => {
            let content = rec.content()
            if req.pw == nil {
                let mutable body: io::ReadCloser = nil
                if content.length() > 0 {
                    (body, req.pw) = io::pipe()
                } else {
                    body = empty_body
                }
                concurrently { c.serve_request(req, body) }
            }
            if content.length() > 0 {
                req.pw.write(content)
            } else {
                c.requests.remove(req.req_id)
                if req.pw != nil {
                    req.pw.close()
                }
            }
            return nil
        }
        TYPE_GET_VALUES => {
            let values = { "FCGI_MPXS_CONNS": "1" }
            c.conn.write_pairs(TYPE_GET_VALUES_RESULT, 0, values)
            return nil
        }
        TYPE_DATA => {
            return nil
        }
        TYPE_ABORT_REQUEST => {
            c.requests.remove(rec.h.id)
            c.conn.write_end_request(rec.h.id, 0, STATUS_REQUEST_COMPLETE)
            if req.pw != nil {
                req.pw.close_with_error(err_request_aborted)
            }
            if not req.keep_conn {
                return err_close_conn
            }
            return nil
        }
        _ => {
            let mutable b = ([byte])::with_length(8)
            b[0] = rec.h.type as byte
            c.conn.write_record(TYPE_UNKNOWN_TYPE, 0, b)
            return nil
        }
    }
}

// filter_out_used_env_vars returns a new map of env vars without the
// variables in the given envVars map that are read for creating each http.Request
function filter_out_used_env_vars(env_vars: {string: string}) -> {string: string} {
    let mutable without_used_env_vars = ({string: string})::new()
    for (k, v) in env_vars {
        if add_fast_cgi_env_to_context(k) {
            without_used_env_vars[k] = v
        }
    }
    return without_used_env_vars
}

function (mutable c: &Child).serve_request(req: &Request, body: io::ReadCloser) {
    let mutable r = new_response(c, req)
    let (mutable http_req, err) = cgi::request_from_map(req.params)
    if err != nil {
        r.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
        c.conn.write_record(TYPE_STDERR, req.req_id, err.error() as [byte])
    } else {
        http_req.body = body
        let without_used_env_vars = filter_out_used_env_vars(req.params)
        let env_var_ctx = context::with_value(http_req.context(), EnvVarsContextKey {}, without_used_env_vars)
        http_req = http_req.with_context(env_var_ctx)
        c.handler.serve_http(r, http_req)
    }
    r.write(nil)
    r.close()
    c.conn.write_end_request(req.req_id, 0, STATUS_REQUEST_COMPLETE)
    io::copy_n(io::discard, body, 100 << 20)
    body.close()
    if not req.keep_conn {
        c.conn.close()
    }
}

function (c: &Child).clean_up() {
    for req in c.requests.values() {
        if req.pw != nil {
            req.pw.close_with_error(err_conn_closed)
        }
    }
}

// serve accepts incoming FastCGI connections on the listener l, creating a new
// task for each. The task reads requests and then calls handler
// to reply to them.
// If l is nil, Serve accepts connections from os.Stdin.
// If handler is nil, `http::default_serve_mux` is used.
export function serve(mutable l: net::Listener, mutable handler: http::Handler) -> Error {
    if l == nil {
        let mutable err: Error = nil
        (l, err) = net::file_listener(os::stdin)
        if err != nil {
            return err
        }
        defer l.close()
    }
    if handler == nil {
        handler = http::default_serve_mux
    }
    loop {
        let (rw, err) = l.accept()
        if err != nil {
            return err
        }
        let mutable c = new_child(rw, handler)
        concurrently { c.serve() }
    }
}

// process_env returns FastCGI environment variables associated with the request r
// for which no effort was made to be included in the request itself - the data
// is hidden in the request's context. As an example, if REMOTE_USER is set for a
// request, it will not be found anywhere in r, but it will be included in
// ProcessEnv's response (via r's context).
export function process_env(mutable r: &http::Request) -> {string: string} {
    let (env, _) = try_as<{string: string}>(r.context().value(EnvVarsContextKey {}))
    return env
}

// add_fast_cgi_env_to_context reports whether to include the FastCGI environment variable s
// in the http.Request.Context, accessible via ProcessEnv.
function add_fast_cgi_env_to_context(s: string) -> boolean {
    when s is {
        "CONTENT_LENGTH" | "CONTENT_TYPE" | "HTTPS" | "PATH_INFO" | "QUERY_STRING" | "REMOTE_ADDR" | "REMOTE_HOST" | "REMOTE_PORT" | "REQUEST_METHOD" | "REQUEST_URI" | "SCRIPT_NAME" | "SERVER_PROTOCOL" => {
            return false
        }
    }
    if strings::has_prefix(s, "HTTP_") {
        return false
    }
    when s is {
        "REMOTE_USER" => {
            return true
        }
    }
    return true
}
