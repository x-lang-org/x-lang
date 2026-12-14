// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httputil/persist.go
module httputil

import bufio
import errors
import io
import net
import net.http
import net.textproto
import sync

// Deprecated: No longer used.
export let err_persist_eof = &http::ProtocolError { error_string: "persistent connection closed" }

// Deprecated: No longer used.
export let err_closed = &http::ProtocolError { error_string: "connection closed by user" }

// Deprecated: No longer used.
export let err_pipeline = &http::ProtocolError { error_string: "pipeline error" }

// This is an API usage error - the local side is closed.
// ErrPersistEOF (above) reports that the remote side is closed.
let err_closed_inner = errors::new("i/o operation on closed connection")

// ServerConn is an artifact of Go's early HTTP implementation.
// It is low-level, old, and unused by Go's current HTTP stack.
// We should have deleted it before Go 1.
// Deprecated: Use the Server in package [net/http] instead.
export struct ServerConn {
    mu: sync::Mutex,
    c: net::Conn,
    r: &bufio::Reader,
    re: Error,
    we: Error,
    lastbody: io::ReadCloser,
    nread: integer,
    nwritten: integer,
    pipereq: {&http::Request: uint},
    pipe: textproto::Pipeline,
}

// new_server_conn is an artifact of Go's early HTTP implementation.
// It is low-level, old, and unused by Go's current HTTP stack.
// We should have deleted it before Go 1.
// Deprecated: Use the Server in package [net/http] instead.
export function new_server_conn(c: net::Conn, mutable r: &bufio::Reader) -> &ServerConn {
    if r == nil {
        r = bufio::new_reader(c)
    }
    return &ServerConn { c: c, r: r, pipereq: ({&http::Request: uint})::new() }
}

// ServerConn.hijack detaches the `ServerConn` and returns the underlying connection as well
// as the read-side bufio which may have some left over data. Hijack may be
// called before Read has signaled the end of the keep-alive logic. The user
// should not call Hijack while `ServerConn.read` or `ServerConn.write` is in progress.
export function (mutable sc: &ServerConn).hijack() -> (net::Conn, &bufio::Reader) {
    sc.mu.lock()
    defer sc.mu.unlock()
    let c = sc.c
    let r = sc.r
    sc.c = nil
    sc.r = nil
    return (c, r)
}

// ServerConn.close calls `ServerConn.hijack` and then also closes the underlying connection.
export function (mutable sc: &ServerConn).close() -> Error {
    let (c, _) = sc.hijack()
    if c != nil {
        return c.close()
    }
    return nil
}

// ServerConn.read returns the next request on the wire. An `err_persist_eof` is returned if
// it is gracefully determined that there are no more requests (e.g. after the
// first request on an HTTP/1.0 connection, or after a Connection:close on a
// HTTP/1.1 connection).
export function (mutable sc: &ServerConn).read() -> (&http::Request, Error) {
    let mutable req: &http::Request = nil
    let mutable err: Error = nil
    let id = sc.pipe.next()
    sc.pipe.start_request(id)
    defer function() {
        sc.pipe.end_request(id)
        if req == nil {
            sc.pipe.start_response(id)
            sc.pipe.end_response(id)
        } else {
            sc.mu.lock()
            sc.pipereq[req] = id
            sc.mu.unlock()
        }
    }()
    sc.mu.lock()
    if sc.we != nil {
        defer sc.mu.unlock()
        return (nil, sc.we)
    }
    if sc.re != nil {
        defer sc.mu.unlock()
        return (nil, sc.re)
    }
    if sc.r == nil {
        defer sc.mu.unlock()
        return (nil, err_closed_inner)
    }
    let r = sc.r
    let lastbody = sc.lastbody
    sc.lastbody = nil
    sc.mu.unlock()
    if lastbody != nil {
        err = lastbody.close()
        if err != nil {
            sc.mu.lock()
            defer sc.mu.unlock()
            sc.re = err
            return (nil, err)
        }
    }
    (req, err) = http::read_request(r)
    sc.mu.lock()
    defer sc.mu.unlock()
    if err != nil {
        if err == io::err_unexpected_eof {
            sc.re = err_persist_eof
            return (nil, sc.re)
        } else {
            sc.re = err
            return (req, err)
        }
    }
    sc.lastbody = req.body
    sc.nread += 1
    if req.close {
        sc.re = err_persist_eof
        return (req, sc.re)
    }
    return (req, err)
}

// ServerConn.pending returns the number of unanswered requests
// that have been received on the connection.
export function (mutable sc: &ServerConn).pending() -> integer {
    sc.mu.lock()
    defer sc.mu.unlock()
    return sc.nread - sc.nwritten
}

// ServerConn.write writes resp in response to req. To close the connection gracefully, set the
// Response.Close field to true. Write should be considered operational until
// it returns an error, regardless of any errors returned on the `ServerConn.read` side.
export function (mutable sc: &ServerConn).write(req: &http::Request, mutable resp: &http::Response) -> Error {
    sc.mu.lock()
    let (id, ok) = sc.pipereq[req]
    sc.pipereq.remove(req)
    if not ok {
        sc.mu.unlock()
        return err_pipeline
    }
    sc.mu.unlock()
    sc.pipe.start_response(id)
    defer sc.pipe.end_response(id)
    sc.mu.lock()
    if sc.we != nil {
        defer sc.mu.unlock()
        return sc.we
    }
    if sc.c == nil {
        defer sc.mu.unlock()
        return err_closed
    }
    let c = sc.c
    if sc.nread <= sc.nwritten {
        defer sc.mu.unlock()
        return errors::new("persist server pipe count")
    }
    if resp.close {
        sc.re = err_persist_eof
    }
    sc.mu.unlock()
    let err = resp.write(c)
    sc.mu.lock()
    defer sc.mu.unlock()
    if err != nil {
        sc.we = err
        return err
    }
    sc.nwritten += 1
    return nil
}

// ClientConn is an artifact of Go's early HTTP implementation.
// It is low-level, old, and unused by Go's current HTTP stack.
// We should have deleted it before Go 1.
// Deprecated: Use Client or Transport in package [net/http] instead.
export struct ClientConn {
    mu: sync::Mutex,
    c: net::Conn,
    r: &bufio::Reader,
    re: Error,
    we: Error,
    lastbody: io::ReadCloser,
    nread: integer,
    nwritten: integer,
    pipereq: {&http::Request: uint},
    pipe: textproto::Pipeline,
    write_req: (&http::Request, io::Writer) -> Error,
}

// new_client_conn is an artifact of Go's early HTTP implementation.
// It is low-level, old, and unused by Go's current HTTP stack.
// We should have deleted it before Go 1.
// Deprecated: Use the Client or Transport in package [net/http] instead.
export function new_client_conn(c: net::Conn, mutable r: &bufio::Reader) -> &ClientConn {
    if r == nil {
        r = bufio::new_reader(c)
    }
    return &ClientConn { c: c, r: r, pipereq: ({&http::Request: uint})::new(), write_req: (&http::Request)::write }
}

// new_proxy_client_conn is an artifact of Go's early HTTP implementation.
// It is low-level, old, and unused by Go's current HTTP stack.
// We should have deleted it before Go 1.
// Deprecated: Use the Client or Transport in package [net/http] instead.
export function new_proxy_client_conn(c: net::Conn, r: &bufio::Reader) -> &ClientConn {
    let mutable cc = new_client_conn(c, r)
    cc.write_req = (&http::Request)::write_proxy
    return cc
}

// ClientConn.hijack detaches the `ClientConn` and returns the underlying connection as well
// as the read-side bufio which may have some left over data. Hijack may be
// called before the user or Read have signaled the end of the keep-alive
// logic. The user should not call Hijack while `ClientConn.read` or ClientConn.Write is in progress.
export function (mutable cc: &ClientConn).hijack() -> (net::Conn, &bufio::Reader) {
    let mutable c: net::Conn = nil
    let mutable r: &bufio::Reader = nil
    cc.mu.lock()
    defer cc.mu.unlock()
    c = cc.c
    r = cc.r
    cc.c = nil
    cc.r = nil
    return (c, r)
}

// ClientConn.close calls `ClientConn.hijack` and then also closes the underlying connection.
export function (mutable cc: &ClientConn).close() -> Error {
    let (c, _) = cc.hijack()
    if c != nil {
        return c.close()
    }
    return nil
}

// ClientConn.write writes a request. An `err_persist_eof` error is returned if the connection
// has been closed in an HTTP keep-alive sense. If req.Close equals true, the
// keep-alive connection is logically closed after this request and the opposing
// server is informed. An ErrUnexpectedEOF indicates the remote closed the
// underlying TCP connection, which is usually considered as graceful close.
export function (mutable cc: &ClientConn).write(req: &http::Request) -> Error {
    let mutable err: Error = nil
    let id = cc.pipe.next()
    cc.pipe.start_request(id)
    defer function() {
        cc.pipe.end_request(id)
        if err != nil {
            cc.pipe.start_response(id)
            cc.pipe.end_response(id)
        } else {
            cc.mu.lock()
            cc.pipereq[req] = id
            cc.mu.unlock()
        }
    }()
    cc.mu.lock()
    if cc.re != nil {
        defer cc.mu.unlock()
        return cc.re
    }
    if cc.we != nil {
        defer cc.mu.unlock()
        return cc.we
    }
    if cc.c == nil {
        defer cc.mu.unlock()
        return err_closed_inner
    }
    let c = cc.c
    if req.close {
        cc.we = err_persist_eof
    }
    cc.mu.unlock()
    err = cc.write_req(req, c)
    cc.mu.lock()
    defer cc.mu.unlock()
    if err != nil {
        cc.we = err
        return err
    }
    cc.nwritten += 1
    return nil
}

// ClientConn.pending returns the number of unanswered requests
// that have been sent on the connection.
export function (mutable cc: &ClientConn).pending() -> integer {
    cc.mu.lock()
    defer cc.mu.unlock()
    return cc.nwritten - cc.nread
}

// ClientConn.read reads the next response from the wire. A valid response might be
// returned together with an `err_persist_eof`, which means that the remote
// requested that this be the last request serviced. Read can be called
// concurrently with `ClientConn.write`, but not with another Read.
export function (mutable cc: &ClientConn).read(req: &http::Request) -> (&http::Response, Error) {
    let mutable resp: &http::Response = nil
    let mutable err: Error = nil
    cc.mu.lock()
    let (id, ok) = cc.pipereq[req]
    cc.pipereq.remove(req)
    if not ok {
        cc.mu.unlock()
        return (nil, err_pipeline)
    }
    cc.mu.unlock()
    cc.pipe.start_response(id)
    defer cc.pipe.end_response(id)
    cc.mu.lock()
    if cc.re != nil {
        defer cc.mu.unlock()
        return (nil, cc.re)
    }
    if cc.r == nil {
        defer cc.mu.unlock()
        return (nil, err_closed_inner)
    }
    let r = cc.r
    let lastbody = cc.lastbody
    cc.lastbody = nil
    cc.mu.unlock()
    if lastbody != nil {
        err = lastbody.close()
        if err != nil {
            cc.mu.lock()
            defer cc.mu.unlock()
            cc.re = err
            return (nil, err)
        }
    }
    (resp, err) = http::read_response(r, req)
    cc.mu.lock()
    defer cc.mu.unlock()
    if err != nil {
        cc.re = err
        return (resp, err)
    }
    cc.lastbody = resp.body
    cc.nread += 1
    if resp.close {
        cc.re = err_persist_eof
        return (resp, cc.re)
    }
    return (resp, err)
}

// ClientConn.do is convenience method that writes a request and reads a response.
export function (mutable cc: &ClientConn).do(req: &http::Request) -> (&http::Response, Error) {
    let err = cc.write(req)
    if err != nil {
        return (nil, err)
    }
    return cc.read(req)
}
