// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/git.go
module vcweb

import log
import net.http
import net.http.cgi
import os.exec
import runtime
import slices
import sync

struct GitHandler {
    once: sync::Once,
    git_path: string,
    git_path_err: Error,
}

export function (mutable h: &GitHandler).available() -> boolean {
    if runtime::GOOS == "plan9" {
        return false
    }
    h.once.do(function() {
        (h.git_path, h.git_path_err) = exec::look_path("git")
    })
    return h.git_path_err == nil
}

export function (mutable h: &GitHandler).handler(dir: string, env: [string], logger: &log::Logger) -> (http::Handler, Error) {
    if not h.available() {
        return (nil, ServerNotInstalledError { name: "git" })
    }
    let base_env = slices::clip(env).appending_all(["GIT_PROJECT_ROOT=" + dir, "GIT_HTTP_EXPORT_ALL=1"])
    let handler = function(w: http::ResponseWriter, req: &http::Request) {
        let mutable env = slices::clip(base_env)
        {
            let p = req.header.get("Git-Protocol")
            if p != "" {
                env = env.appending("GIT_PROTOCOL=" + p)
            }
        }
        let mutable h = &cgi::Handler { path: h.git_path, logger: logger, args: ["http-backend"], dir: dir, env: env }
        h.serve_http(w, req)
    } as http::HandlerFunc
    return (handler, nil)
}
