// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/example_test.go
module http_test

import context
import fmt
import io
import log
import net.http
import os
import os.signal
import time

export function example_hijacker() {
    http::handle_func("/hijack", function(w: http::ResponseWriter, r: &http::Request) {
        let (hj, ok) = try_as<http::Hijacker>(w)
        if not ok {
            http::error_val(w, "webserver doesn't support hijacking", http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
        let (conn, mutable bufrw, mutable err) = hj.hijack()
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
        defer conn.close()
        bufrw.writer.write_string("Now we're speaking raw TCP. Say hi: ")
        bufrw.writer.flush()
        let mutable s: string = ""
        (s, err) = bufrw.reader.read_string('\n')
        if err != nil {
            log::printf("error reading string: %v", err)
            return
        }
        fmt::fprintf(bufrw, "You said: %q\nBye.\n", s)
        bufrw.writer.flush()
    })
}

export function example_get() {
    let (res, mutable err) = http::get("http://www.google.com/robots.txt")
    if err != nil {
        log::fatal(err)
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    res.body.close()
    if res.status_code > 299 {
        log::fatalf("Response failed with status code: %d and\nbody: %s\n", res.status_code, body)
    }
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", body)
}

export function example_file_server() {
    log::fatal(http::listen_and_serve(":8080", http::file_server("/usr/share/doc" as http::Dir)))
}

export function example_file_server_strip_prefix() {
    http::handle("/tmpfiles/", http::strip_prefix("/tmpfiles/", http::file_server("/tmp" as http::Dir)))
}

export function example_strip_prefix() {
    http::handle("/tmpfiles/", http::strip_prefix("/tmpfiles/", http::file_server("/tmp" as http::Dir)))
}

struct ApiHandler {}

export function (ApiHandler).serve_http(_: http::ResponseWriter, _: &http::Request) {
}

export function example_serve_mux_handle() {
    let mutable mux = http::new_serve_mux()
    mux.handle("/api/", ApiHandler {})
    mux.handle_func("/", function(w: http::ResponseWriter, req: &http::Request) {
        if req.url.path != "/" {
            http::not_found(w, req)
            return
        }
        fmt::fprintf(w, "Welcome to the home page!")
    })
}

// HTTP Trailers are a set of key/value pairs like headers that come
// after the HTTP response, instead of before.
export function example_response_writer_trailers() {
    let mutable mux = http::new_serve_mux()
    mux.handle_func("/sendstrailers", function(w: http::ResponseWriter, req: &http::Request) {
        w.header().set("Trailer", "AtEnd1, AtEnd2")
        w.header().add("Trailer", "AtEnd3")
        w.header().set("Content-Type", "text/plain; charset=utf-8")
        w.write_header(http::STATUS_OK)
        w.header().set("AtEnd1", "value 1")
        io::write_string(w, "This HTTP response has both headers before this text and trailers at the end.\n")
        w.header().set("AtEnd2", "value 2")
        w.header().set("AtEnd3", "value 3")
    })
}

export function example_server_shutdown() {
    let mutable srv = http::Server {}
    let idle_conns_closed = Channel<struct {}>::new()
    concurrently { function() {
        let sigint = Channel<os::Signal>::new(1)
        signal::notify(sigint, os::interrupt)
        sigint.receive()
        {
            let err = srv.shutdown(context::background())
            if err != nil {
                log::printf("HTTP server Shutdown: %v", err)
            }
        }
        idle_conns_closed.close()
    }() }
    {
        let err = srv.listen_and_serve()
        if err != http::err_server_closed {
            log::fatalf("HTTP server ListenAndServe: %v", err)
        }
    }
    idle_conns_closed.receive()
}

export function example_listen_and_serve_tls() {
    http::handle_func("/", function(w: http::ResponseWriter, req: &http::Request) {
        io::write_string(w, "Hello, TLS!\n")
    })
    log::printf("About to listen on 8443. Go to https://127.0.0.1:8443/")
    let err = http::listen_and_serve_tls(":8443", "cert.pem", "key.pem", nil)
    log::fatal(err)
}

export function example_listen_and_serve() {
    let hello_handler = function(w: http::ResponseWriter, req: &http::Request) {
        io::write_string(w, "Hello, world!\n")
    }
    http::handle_func("/hello", hello_handler)
    log::fatal(http::listen_and_serve(":8080", nil))
}

export function example_handle_func() {
    let h1 = function(w: http::ResponseWriter, _: &http::Request) {
        io::write_string(w, "Hello from a HandleFunc #1!\n")
    }
    let h2 = function(w: http::ResponseWriter, _: &http::Request) {
        io::write_string(w, "Hello from a HandleFunc #2!\n")
    }
    http::handle_func("/", h1)
    http::handle_func("/endpoint", h2)
    log::fatal(http::listen_and_serve(":8080", nil))
}

function new_people_handler() -> http::Handler {
    return function(w: http::ResponseWriter, r: &http::Request) {
        fmt::fprintln(w, "This is the people handler.")
    } as http::HandlerFunc
}

export function example_not_found_handler() {
    let mutable mux = http::new_serve_mux()
    mux.handle("/resources", http::not_found_handler())
    mux.handle("/resources/people/", new_people_handler())
    log::fatal(http::listen_and_serve(":8080", mux))
}

export function example_protocols_http1() {
    let mutable srv = http::Server { addr: ":8443" }
    srv.protocols = &http::Protocols {}
    srv.protocols.set_http1(true)
    log::fatal(srv.listen_and_serve_tls("cert.pem", "key.pem"))
}

export function example_protocols_http1or2() {
    let mutable t = (assert_as<&http::Transport>(http::default_transport)).clone()
    t.protocols = &http::Protocols {}
    t.protocols.set_http1(true)
    t.protocols.set_http2(true)
    let mutable cli = &http::Client { transport: t }
    let (res, err) = cli.get("http://www.google.com/robots.txt")
    if err != nil {
        log::fatal(err)
    }
    res.body.close()
}

export function example_cross_origin_protection() {
    let mutable mux = http::new_serve_mux()
    mux.handle_func("/hello", function(w: http::ResponseWriter, req: &http::Request) {
        io::write_string(w, "request allowed\n")
    })
    let mutable srv = http::Server {
        addr: ":8080",
        read_timeout: 15 * time::SECOND,
        write_timeout: 15 * time::SECOND,
        handler: http::new_cross_origin_protection().handler(mux),
    }
    log::fatal(srv.listen_and_serve())
}
