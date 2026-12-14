// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore

// Translated from go1.27.5 src/net/http/triv.go
module main

import expvar
import flag
import fmt
import io
import log
import net.http
import os
import os.exec
import strconv
import strings
import sync

// hello world, the web server
let hello_requests = expvar::new_int("hello-requests")

export function hello_server(w: http::ResponseWriter, req: &http::Request) {
    hello_requests.add(1)
    io::write_string(w, "hello, world!\n")
}

// Simple counter server. POSTing to it will set the value.
export struct Counter {
    mu: sync::Mutex,
    n: integer,
}

// This makes Counter satisfy the `expvar::Var` interface, so we can export
// it directly.
export function (mutable ctr: &Counter).string() -> string {
    ctr.mu.lock()
    defer ctr.mu.unlock()
    return strconv::itoa(ctr.n)
}

export function (mutable ctr: &Counter).serve_http(w: http::ResponseWriter, req: &http::Request) {
    ctr.mu.lock()
    defer ctr.mu.unlock()
    when req.method is {
        "GET" => {
            ctr.n += 1
        }
        "POST" => {
            let mutable buf = strings::Builder {}
            io::copy(&buf, req.body)
            let body = buf.string()
            {
                let (n, err) = strconv::atoi(body)
                if err != nil {
                    fmt::fprintf(w, "bad POST: %v\nbody: [%v]\n", err, body)
                } else {
                    ctr.n = n
                    fmt::fprint(w, "counter reset\n")
                }
            }
        }
    }
    fmt::fprintf(w, "counter = %d\n", ctr.n)
}

// simple flag server
let booleanflag = flag::bool_val("boolean", true, "another flag for testing")

export function flag_server(w: http::ResponseWriter, req: &http::Request) {
    w.header().set("Content-Type", "text/plain; charset=utf-8")
    fmt::fprint(w, "Flags:\n")
    flag::visit_all(function(f: &flag::Flag) {
        if f.value.string() != f.def_value {
            fmt::fprintf(w, "%s = %s [default = %s]\n", f.name, f.value.string(), f.def_value)
        } else {
            fmt::fprintf(w, "%s = %s\n", f.name, f.value.string())
        }
    })
}

// simple argument server
export function arg_server(w: http::ResponseWriter, req: &http::Request) {
    for s in os::args {
        fmt::fprint(w, s, " ")
    }
}

// a channel (just for the fun of it)
export type Chan = Channel<integer>

export function chan_create() -> Chan {
    let c = Chan::new()
    concurrently { function(c: Chan) {
        {
            let mutable x = 0
            loop {
                c.send(x)
                x += 1
            }
        }
    }(c) }
    return c
}

export function (ch: Chan).serve_http(w: http::ResponseWriter, req: &http::Request) {
    io::write_string(w, fmt::sprintf("channel send #%d\n", ch.receive()))
}

// exec a program, redirecting output.
export function date_server(rw: http::ResponseWriter, req: &http::Request) {
    rw.header().set("Content-Type", "text/plain; charset=utf-8")
    let (date, err) = exec::command("/bin/date").output()
    if err != nil {
        http::error_val(rw, err.error(), http::status_internal_server_error)
        return
    }
    rw.write(date)
}

export function logger(w: http::ResponseWriter, req: &http::Request) {
    log::print(req.url)
    http::error_val(w, "oops", http::status_not_found)
}

let webroot = flag::string_val("root", "", "web root directory")

function main() {
    flag::parse()
    let ctr = &Counter {}
    expvar::publish("counter", ctr)
    http::handle("/counter", ctr)
    http::handle("/", http::handler_func(logger))
    if *webroot != "" {
        http::handle("/go/", http::strip_prefix("/go/", http::file_server(http::dir(*webroot))))
    }
    http::handle("/chan", chan_create())
    http::handle_func("/flags", flag_server)
    http::handle_func("/args", arg_server)
    http::handle_func("/go/hello", hello_server)
    http::handle_func("/date", date_server)
    log::fatal(http::listen_and_serve("localhost:12345", nil))
}
