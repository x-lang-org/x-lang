// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/insecure.go
module vcweb

import log
import net.http

// InsecureHandler redirects requests to the same host and path but using the
// "http" scheme instead of "https".
struct InsecureHandler {}

export function (h: &InsecureHandler).available() -> boolean {
    return true
}

export function (h: &InsecureHandler).handler(dir: string, env: [string], logger: &log::Logger) -> (http::Handler, Error) {
    return (h, nil)
}

export function (h: &InsecureHandler).serve_http(w: http::ResponseWriter, req: &http::Request) {
    if req.host == "" and req.url.host == "" {
        http::error_val(w, "no Host provided in request", http::STATUS_BAD_REQUEST)
        return
    }
    let mutable u = *req.url
    u.scheme = "http"
    u.user = nil
    u.host = req.host
    http::redirect(w, req, u.string(), http::STATUS_FOUND)
}
