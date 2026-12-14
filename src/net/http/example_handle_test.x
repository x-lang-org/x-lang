// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/example_handle_test.go
module http_test

import fmt
import log
import net.http
import sync

struct CountHandler {
    mu: sync::Mutex,
    n: integer,
}

export function (mutable h: &CountHandler).serve_http(w: http::ResponseWriter, r: &http::Request) {
    h.mu.lock()
    defer h.mu.unlock()
    h.n += 1
    fmt::fprintf(w, "count is %d\n", h.n)
}

export function example_handle() {
    http::handle("/count", &CountHandler {})
    log::fatal(http::listen_and_serve(":8080", nil))
}
