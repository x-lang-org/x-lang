// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/http/httputil/dump.x
module httputil

import bufio
import bytes
import errors
import fmt
import io
import net
import net.http
import net.url
import strings
import time

// drain_body reads all of b to memory and then returns two equivalent
// ReadClosers yielding the same bytes.
// It returns an error if the initial slurp of all bytes fails. It does not attempt
// to make the returned ReadClosers have identical error-matching behavior.
function drain_body(b: io::ReadCloser) -> (io::ReadCloser, io::ReadCloser, Error) {
    let mutable err: Error = nil
    if b == nil or b == http::no_body {
        return (http::no_body, http::no_body, nil)
    }
    let mutable buf = bytes::Buffer {}
    {
        (_, err) = buf.read_from(b)
        if err != nil {
            return (nil, b, err)
        }
    }
    {
        err = b.close()
        if err != nil {
            return (nil, b, err)
        }
    }
    return (io::nop_closer(&buf), io::nop_closer(bytes::new_reader(buf.bytes())), nil)
}

// DumpConn is a net.Conn which writes to Writer and reads from Reader
struct DumpConn {
    export writer: io::Writer,
    export reader: io::Reader,
}

export function (self_recv: DumpConn).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: DumpConn).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (c: &DumpConn).close() -> Error {
    return nil
}

export function (c: &DumpConn).local_addr() -> net::Addr {
    return nil
}

export function (c: &DumpConn).remote_addr() -> net::Addr {
    return nil
}

export function (c: &DumpConn).set_deadline(t: time::Time) -> Error {
    return nil
}

export function (c: &DumpConn).set_read_deadline(t: time::Time) -> Error {
    return nil
}

export function (c: &DumpConn).set_write_deadline(t: time::Time) -> Error {
    return nil
}

type NeverEnding = byte

export function (b: NeverEnding).read(mutable p: [byte]) -> (integer, Error) {
    for i in 0..<p.length() {
        p[i] = b as byte
    }
    return (p.length(), nil)
}

// outgoing_length is a copy of the unexported
// (*http.Request).outgoingLength method.
function outgoing_length(req: &http::Request) -> int64 {
    if req.body == nil or req.body == http::no_body {
        return 0
    }
    if req.content_length != 0 {
        return req.content_length
    }
    return -1
}

// dump_request_out is like `dump_request` but for outgoing client requests. It
// includes any headers that the standard `http::Transport` adds, such as
// User-Agent.
export function dump_request_out(mutable req: &http::Request, body: boolean) -> ([byte], Error) {
    let mutable save = req.body
    let mutable dummy_body = false
    if not body {
        let content_length = outgoing_length(req)
        if content_length != 0 {
            req.body = io::nop_closer(io::limit_reader('x' as NeverEnding, content_length))
            dummy_body = true
        }
    } else {
        let mutable err: Error = nil
        (save, req.body, err) = drain_body(req.body)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable req_send = req
    if req.url.scheme == "https" {
        req_send = &http::Request {}
        *req_send = *req
        req_send.url = &url::URL {}
        *req_send.url = *req.url
        req_send.url.scheme = "http"
    }
    let mutable buf = bytes::Buffer {}
    let (mutable pr, mutable pw) = io::pipe()
    defer pr.close()
    defer pw.close()
    let mutable dr = &DelegateReader { c: Channel<io::Reader>::new() }
    let mutable t = &http::Transport { dial: function(net: string, addr: string) -> (net::Conn, Error) {
        return (&DumpConn { writer: io::multi_writer(&buf, pw), reader: dr }, nil)
    } }
    defer t.close_idle_connections()
    let quit_read_ch = Channel<struct {}>::new()
    concurrently { function() {
        let (req, err) = http::read_request(bufio::new_reader(pr))
        if err == nil {
            io::copy(io::discard, req.body)
            req.body.close()
        }
        wait race {
            dr.c.send(strings::new_reader("HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n")) => {
            }
            quit_read_ch.receive() => {
                dr.c.close()
            }
        }
    }() }
    let (_, err) = t.round_trip(req_send)
    req.body = save
    if err != nil {
        dr.err = err
        quit_read_ch.close()
        return (nil, err)
    }
    let mutable dump = buf.bytes()
    if dummy_body {
        {
            let i = bytes::index(dump, "\r\n\r\n" as [byte])
            if i >= 0 {
                dump = dump[..<i + 4]
            }
        }
    }
    return (dump, nil)
}

// DelegateReader is a reader that delegates to another reader,
// once it arrives on a channel.
struct DelegateReader {
    c: Channel<io::Reader>,
    err: Error,
    r: io::Reader,
}

export function (mutable r: &DelegateReader).read(p: [byte]) -> (integer, Error) {
    if r.r == nil {
        let mutable ok: boolean = false
        {
            (r.r, ok) = r.c.receive()
            if not ok {
                return (0, r.err)
            }
        }
    }
    return r.r.read(p)
}

// Return value if nonempty, def otherwise.
function value_or_default(value: string, def: string) -> string {
    if value != "" {
        return value
    }
    return def
}

let req_write_exclude_header_dump: {string: boolean} = { "Host": true, "Transfer-Encoding": true, "Trailer": true }

// dump_request returns the given request in its HTTP/1.x wire
// representation. It should only be used by servers to debug client
// requests. The returned representation is an approximation only;
// some details of the initial request are lost while parsing it into
// an `http::Request`. In particular, the order and case of header field
// names are lost. The order of values in multi-valued headers is kept
// intact. HTTP/2 requests are dumped in HTTP/1.x form, not in their
// original binary representations.
// If body is true, DumpRequest also returns the body. To do so, it
// consumes req.Body and then replaces it with a new `io::ReadCloser`
// that yields the same bytes. If DumpRequest returns an error,
// the state of req is undefined.
// The documentation for [http.Request.Write] details which fields
// of req are included in the dump.
export function dump_request(mutable req: &http::Request, body: boolean) -> ([byte], Error) {
    let mutable err: Error = nil
    let mutable save = req.body
    if not body or req.body == nil {
        req.body = nil
    } else {
        (save, req.body, err) = drain_body(req.body)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable b = bytes::Buffer {}
    let mutable req_uri = req.request_uri
    if req_uri == "" {
        req_uri = req.url.request_uri()
    }
    fmt::fprintf(&b, "%s %s HTTP/%d.%d\r\n", value_or_default(req.method, "GET"), req_uri, req.proto_major, req.proto_minor)
    let abs_request_uri = strings::has_prefix(req.request_uri, "http://") or strings::has_prefix(req.request_uri, "https://")
    if not abs_request_uri {
        let mutable host = req.host
        if host == "" and req.url != nil {
            host = req.url.host
        }
        if host != "" {
            fmt::fprintf(&b, "Host: %s\r\n", host)
        }
    }
    let chunked = req.transfer_encoding.length() > 0 and req.transfer_encoding[0] == "chunked"
    if req.transfer_encoding.length() > 0 {
        fmt::fprintf(&b, "Transfer-Encoding: %s\r\n", strings::join(req.transfer_encoding, ","))
    }
    err = req.header.write_subset(&b, req_write_exclude_header_dump)
    if err != nil {
        return (nil, err)
    }
    io::write_string(&b, "\r\n")
    if req.body != nil {
        let mutable dest: io::Writer = &b
        if chunked {
            dest = new_chunked_writer(dest)
        }
        (_, err) = io::copy(dest, req.body)
        if chunked {
            (assert_as<io::Closer>(dest)).close()
            io::write_string(&b, "\r\n")
        }
    }
    req.body = save
    if err != nil {
        return (nil, err)
    }
    return (b.bytes(), nil)
}

// err_no_body is a sentinel error value used by failureToReadBody so we
// can detect that the lack of body was intentional.
let err_no_body = errors::new("sentinel error value")

// FailureToReadBody is an io.ReadCloser that just returns errNoBody on
// Read. It's swapped in when we don't actually want to consume
// the body, but need a non-nil one, and want to distinguish the
// error from reading the dummy body.
struct FailureToReadBody {}

export function (FailureToReadBody).read(_: [byte]) -> (integer, Error) {
    return (0, err_no_body)
}

export function (FailureToReadBody).close() -> Error {
    return nil
}

// empty_body is an instance of empty reader.
let empty_body = io::nop_closer(strings::new_reader(""))

// dump_response is like DumpRequest but dumps a response.
export function dump_response(mutable resp: &http::Response, body: boolean) -> ([byte], Error) {
    let mutable b = bytes::Buffer {}
    let mutable err: Error = nil
    let mutable save = resp.body
    let savecl = resp.content_length
    if not body {
        if resp.content_length == 0 {
            resp.body = empty_body
        } else {
            resp.body = FailureToReadBody {}
        }
    } else if resp.body == nil {
        resp.body = empty_body
    } else {
        (save, resp.body, err) = drain_body(resp.body)
        if err != nil {
            return (nil, err)
        }
    }
    err = resp.write(&b)
    if err == err_no_body {
        err = nil
    }
    resp.body = save
    resp.content_length = savecl
    if err != nil {
        return (nil, err)
    }
    return (b.bytes(), nil)
}
