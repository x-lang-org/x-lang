// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/fossil.go
module vcweb

import fmt
import log
import net.http
import net.http.cgi
import os
import os.exec
import path.filepath
import sync

struct FossilHandler {
    once: sync::Once,
    fossil_path: string,
    fossil_path_err: Error,
}

export function (mutable h: &FossilHandler).available() -> boolean {
    h.once.do(function() {
        (h.fossil_path, h.fossil_path_err) = exec::look_path("fossil")
    })
    return h.fossil_path_err == nil
}

export function (mutable h: &FossilHandler).handler(dir: string, env: [string], logger: &log::Logger) -> (http::Handler, Error) {
    if not h.available() {
        return (nil, ServerNotInstalledError { name: "fossil" })
    }
    let name = filepath::base(dir)
    let db = filepath::join(dir, name + ".fossil")
    let cgi_path = db + ".cgi"
    let cgi_script = fmt::sprintf("#!%s\nrepository: %s\n", h.fossil_path, db)
    {
        let err = os::write_file(cgi_path, cgi_script as [byte], 0o755)
        if err != nil {
            return (nil, err)
        }
    }
    let handler = function(w: http::ResponseWriter, req: &http::Request) {
        {
            let (_, err) = os::stat(db)
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
        }
        let mutable ch = &cgi::Handler { env: env, logger: logger, path: h.fossil_path, args: [cgi_path], dir: dir }
        ch.serve_http(w, req)
    } as http::HandlerFunc
    return (handler, nil)
}
