// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import fmt
import net
import net.http
import os
import path.filepath
import sync
import testing
import time

export function test_no_race_io_file(mutable t: &testing::T) {
    let mutable x = 0
    let mutable path = t.temp_dir()
    let mutable fname = filepath::join(path, "data")
    concurrently { function() {
            x = 42
            let (mutable f, _) = os::create(fname)
            f.write(("done" as [byte]))
            f.close()
        }() }
    loop {
        let (mutable f_1, mutable err) = os::open(fname)
        if err != nil {
            time::sleep(1e6)
            continue
        }
        let mutable buf = ([byte])::with_length(100)
        let (mutable count, _tmp) = f_1.read(buf)
        err = _tmp
        if count == 0 {
            time::sleep(1e6)
            continue
        }
        break
    }
    _ = x
}

let mutable reg_handler: sync::Once
let mutable handler_data: integer

export function test_no_race_io_http(mutable t: &testing::T) {
    reg_handler.do(function() {
        http::handle_func("/", function(mutable w: http::ResponseWriter, mutable r: &http::Request) {
            handler_data += 1
            fmt::fprintf(w, "test")
            handler_data += 1
        })
    })
    let (mutable ln, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.fatalf("net.Listen: %v", err)
    }
    defer ln.close()
    concurrently { http::serve(ln, nil) }
    handler_data += 1
    (_, err) = http::get("http://" + ln.addr().string())
    if err != nil {
        t.fatalf("http.Get: %v", err)
    }
    handler_data += 1
    (_, err) = http::get("http://" + ln.addr().string())
    if err != nil {
        t.fatalf("http.Get: %v", err)
    }
    handler_data += 1
}
