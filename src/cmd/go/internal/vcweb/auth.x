// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/auth.go
module vcweb

import encoding.json
import fmt
import io
import log
import net.http
import os
import path
import strings

// AuthHandler serves requests only if the Basic Auth data sent with the request
// matches the contents of a ".access" file in the requested directory.
// For each request, the handler looks for a file named ".access" and parses it
// as a JSON-serialized accessToken. If the credentials from the request match
// the accessToken, the file is served normally; otherwise, it is rejected with
// the StatusCode and Message provided by the token.
struct AuthHandler {}

struct AccessToken {
    export username: string,
    export password: string,
    export status_code: integer,
    export message: string,
}

export function (h: &AuthHandler).available() -> boolean {
    return true
}

export function (h: &AuthHandler).handler(dir: string, env: [string], mutable logger: &log::Logger) -> (http::Handler, Error) {
    let fs = dir as http::Dir
    let handler = function(w: http::ResponseWriter, mutable req: &http::Request) {
        let url_path = req.url.path
        if url_path != "" and strings::has_prefix(path::base(url_path), ".") {
            http::error_val(w, "filename contains leading dot", http::STATUS_BAD_REQUEST)
            return
        }
        let (f, mutable err) = fs.open(url_path)
        if err != nil {
            if os::is_not_exist(err) {
                http::not_found(w, req)
            } else {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
            }
            return
        }
        let mutable access_dir = url_path
        {
            let (fi, err) = f.stat()
            if err == nil and not fi.is_dir() {
                access_dir = path::dir(url_path)
            }
        }
        f.close()
        let mutable access_file: http::File = nil
        loop {
            let mutable err: Error = nil
            (access_file, err) = fs.open(path::join(access_dir, ".access"))
            if err == nil {
                defer access_file.close()
                break
            }
            if not os::is_not_exist(err) {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            if access_dir == "." {
                http::error_val(w, "failed to locate access file", http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            access_dir = path::dir(access_dir)
        }
        let mutable data: [byte] = nil
        (data, err) = io::read_all(access_file)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
        let mutable token = AccessToken {}
        {
            let err = json::unmarshal(data, &token)
            if err != nil {
                logger.print(err)
                http::error_val(w, "malformed access file", http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
        }
        {
            let (username, password, ok) = req.basic_auth()
            if not ok or username != token.username or password != token.password {
                let mutable code = token.status_code
                if code == 0 {
                    code = http::STATUS_UNAUTHORIZED
                }
                if code == http::STATUS_UNAUTHORIZED {
                    w.header().add("WWW-Authenticate", fmt::sprintf("basic realm=%s", access_dir))
                }
                http::error_val(w, token.message, code)
                return
            }
        }
        http::file_server(fs).serve_http(w, req)
    } as http::HandlerFunc
    return (handler, nil)
}
