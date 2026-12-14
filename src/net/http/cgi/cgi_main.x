// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/cgi/cgi_main.go
module cgi

import fmt
import io
import maps
import net.http
import os
import path
import slices
import strings
import time

function cgi_main() {
    when path::join(os::getenv("SCRIPT_NAME"), os::getenv("PATH_INFO")) is {
        "/bar" | "/test.cgi" | "/myscript/bar" | "/test.cgi/extrapath" => {
            test_cgi()
            return
        }
    }
    child_cgi_process()
}

// test_cgi is a CGI program translated from a Perl program to complete host_test.
// test cases in host_test should be provided by testCGI.
function test_cgi() {
    let (mutable req, mutable err) = request()
    if err != nil {
        panic(err)
    }
    err = req.parse_form()
    if err != nil {
        panic(err)
    }
    let params = req.form
    if params.get("loc") != "" {
        fmt::printf("Location: %s\r\n\r\n", params.get("loc"))
        return
    }
    fmt::printf("Content-Type: text/html\r\n")
    fmt::printf("X-CGI-Pid: %d\r\n", os::getpid())
    fmt::printf("X-Test-Header: X-Test-Value\r\n")
    fmt::printf("\r\n")
    if params.get("writestderr") != "" {
        fmt::fprintf(os::stderr, "Hello, stderr!\n")
    }
    if params.get("bigresponse") != "" {
        let line = strings::repeat("A", 1024)
        {
            let mutable i = 0
            while i < 17 * 1024 {
                fmt::printf("%s\r\n", line)
                i += 1
            }
        }
        return
    }
    fmt::printf("test=Hello CGI\r\n")
    for key in slices::sorted(maps::keys(params)) {
        fmt::printf("param-%s=%s\r\n", key, params.get(key))
    }
    let envs = env_map(os::environ())
    for key in slices::sorted(maps::keys(envs)) {
        fmt::printf("env-%s=%s\r\n", key, envs[key])
    }
    let (cwd, _) = os::getwd()
    fmt::printf("cwd=%s\r\n", cwd)
}

type NeverEnding = byte

export function (b: NeverEnding).read(mutable p: [byte]) -> (integer, Error) {
    for i in 0..<p.length() {
        p[i] = b as byte
    }
    return (p.length(), nil)
}

// child_cgi_process is used by integration_test to complete unit tests.
function child_cgi_process() {
    if os::getenv("REQUEST_METHOD") == "" {
        return
    }
    when os::getenv("REQUEST_URI") is {
        "/immediate-disconnect" => {
            os::exit(0)
        }
        "/no-content-type" => {
            fmt::printf("Content-Length: 6\n\nHello\n")
            os::exit(0)
        }
        "/empty-headers" => {
            fmt::printf("\nHello")
            os::exit(0)
        }
    }
    serve(function(rw: http::ResponseWriter, mutable req: &http::Request) {
        if req.form_value("nil-request-body") == "1" {
            fmt::fprintf(rw, "nil-request-body=%v\n", req.body == nil)
            return
        }
        rw.header().set("X-Test-Header", "X-Test-Value")
        req.parse_form()
        if req.form_value("no-body") == "1" {
            return
        }
        {
            let (eb, ok) = req.form["exact-body"]
            if ok {
                io::write_string(rw, eb[0])
                return
            }
        }
        if req.form_value("write-forever") == "1" {
            io::copy(rw, 'a' as NeverEnding)
            loop {
                time::sleep(5 * time::SECOND)
            }
        }
        fmt::fprintf(rw, "test=Hello CGI-in-CGI\n")
        for (k, vv) in req.form {
            for v in vv {
                fmt::fprintf(rw, "param-%s=%s\n", k, v)
            }
        }
        for kv in os::environ() {
            fmt::fprintf(rw, "env-%s\n", kv)
        }
    } as http::HandlerFunc)
    os::exit(0)
}
