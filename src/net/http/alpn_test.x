// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/alpn_test.go
module http_test

import bufio
import bytes
import crypto.tls
import crypto.x509
import fmt
import io
import net.http as .
import net.http.httptest
import strings
import testing

export function test_next_proto_upgrade(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    let mutable ts = httptest::new_unstarted_server(function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "path=%s,proto=", r.url.path)
        if r.tls != nil {
            w.write(r.tls.negotiated_protocol as [byte])
        }
        if r.remote_addr == "" {
            t.common.error("request with no RemoteAddr")
        }
        if r.body == nil {
            t.common.errorf("request with nil Body")
        }
    } as HandlerFunc)
    ts.tls = &tls::Config { next_protos: ["unhandled-proto", "tls-0.9"] }
    ts.config.tls_next_proto = { "tls-0.9": handle_tls_protocol09 }
    ts.start_tls()
    defer ts.close()
    {
        let mutable c = ts.client()
        let (res, mutable err) = c.get(ts.url)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable body: [byte] = nil
        (body, err) = io::read_all(res.body)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let want = "path=/,proto="
            if body as string != want {
                t.common.errorf("plain request = %q; want %q", body, want)
            }
        }
    }
    {
        let mutable cert_pool = x509::new_cert_pool()
        cert_pool.add_cert(ts.certificate())
        let mutable tr = &Transport { tls_client_config: &tls::Config { root_c_as: cert_pool, next_protos: ["unhandled-proto"] } }
        defer tr.close_idle_connections()
        let mutable c = &Client { transport: tr }
        let (mutable res, err) = c.get(ts.url)
        if err == nil {
            defer res.body.close()
            let mutable buf = bytes::Buffer {}
            res.write(&buf)
            t.common.errorf("expected error on unhandled-proto request; got: %s", buf.bytes())
        }
    }
    {
        let c = ts.client()
        let mutable tls_config = (assert_as<&Transport>(c.transport)).tls_client_config
        tls_config.next_protos = ["tls-0.9"]
        let (mutable conn, mutable err) = tls::dial("tcp", ts.listener.addr().string(), tls_config)
        if err != nil {
            t.common.fatal(err)
        }
        conn.write("GET /foo\n" as [byte])
        let mutable body: [byte] = nil
        (body, err) = io::read_all(conn)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let want = "path=/foo,proto=tls-0.9"
            if body as string != want {
                t.common.errorf("plain request = %q; want %q", body, want)
            }
        }
    }
}

// handle_tls_protocol09 implements the HTTP/0.9 protocol over TLS, for the
// TestNextProtoUpgrade test.
function handle_tls_protocol09(srv: &Server, conn: &tls::Conn, h: Handler) {
    let mutable br = bufio::new_reader(conn)
    let (mutable line, err) = br.read_string('\n')
    if err != nil {
        return
    }
    line = strings::trim_space(line)
    let path = strings::trim_prefix(line, "GET ")
    if path == line {
        return
    }
    let (mutable req, _) = new_request("GET", path, nil)
    req.proto = "HTTP/0.9"
    req.proto_major = 0
    req.proto_minor = 9
    let rw = &Http09Writer { writer: conn, h: Header::new() }
    h.serve_http(rw, req)
}

struct Http09Writer {
    export writer: io::Writer,
    h: Header,
}

export function (self_recv: Http09Writer).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (w: Http09Writer).header() -> Header {
    return w.h
}

export function (w: Http09Writer).write_header(_: integer) {
}
