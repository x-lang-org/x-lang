// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sumdb implements the HTTP protocols for serving or accessing a module checksum database.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/mod/sumdb/server.go
module sumdb

import bytes
import context
import net.http
import os
import strings
import "golang.org/x/mod/internal/lazyregexp"
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/sumdb/tlog"

// A ServerOps provides the external operations
// (underlying database access and so on) needed by the `Server`.
export interface ServerOps {
    function signed(ctx: context::Context) -> ([byte], Error)
    function read_records(ctx: context::Context, id: int64, n: int64) -> ([[byte]], Error)
    function lookup(ctx: context::Context, m: module_val::Version) -> (int64, Error)
    function read_tile_data(ctx: context::Context, t: tlog::Tile) -> ([byte], Error)
}

// A Server is the checksum database HTTP server,
// which implements http.Handler and should be invoked
// to serve the paths listed in `server_paths`.
export struct Server {
    ops: ServerOps,
}

// new_server returns a new Server using the given operations.
export function new_server(ops: ServerOps) -> &Server {
    return &Server { ops: ops }
}

// server_paths are the URL paths the Server can (and should) serve.
// Typically a server will do:
// srv := sumdb.NewServer(ops)
// for _, path := range sumdb.ServerPaths {
// http.Handle(path, srv)
// }
export let server_paths = ["/lookup/", "/latest", "/tile/"]

let mutable mod_ver_re = lazyregexp::new("^[^@]+@v[0-9]+\\.[0-9]+\\.[0-9]+(-[^@]*)?(\\+incompatible)?$")

export function (s: &Server).serve_http(w: http::ResponseWriter, mutable r: &http::Request) {
    let ctx = r.context()
    when {
        strings::has_prefix(r.url.path, "/lookup/") => {
            let mod = strings::trim_prefix(r.url.path, "/lookup/")
            if not mod_ver_re.match_string(mod) {
                http::error_val(w, "invalid module@version syntax", http::STATUS_BAD_REQUEST)
                return
            }
            let (esc_path, esc_vers, _) = strings::cut(mod, "@")
            let (path, mutable err) = module_val::unescape_path(esc_path)
            if err != nil {
                report_error(w, err)
                return
            }
            let mutable vers: string = ""
            (vers, err) = module_val::unescape_version(esc_vers)
            if err != nil {
                report_error(w, err)
                return
            }
            let mutable id: int64 = 0
            (id, err) = s.ops.lookup(ctx, module_val::Version { path: path, version: vers })
            if err != nil {
                report_error(w, err)
                return
            }
            let mutable records: [[byte]] = nil
            (records, err) = s.ops.read_records(ctx, id, 1)
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            if records.length() != 1 {
                http::error_val(w, "invalid record count returned by ReadRecords", http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            let mutable msg: [byte] = nil
            (msg, err) = tlog::format_record(id, records[0])
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            let mutable signed: [byte] = nil
            (signed, err) = s.ops.signed(ctx)
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            w.header().set("Content-Type", "text/plain; charset=UTF-8")
            w.write(msg)
            w.write(signed)
        }
        r.url.path == "/latest" => {
            let (data, err) = s.ops.signed(ctx)
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            w.header().set("Content-Type", "text/plain; charset=UTF-8")
            w.write(data)
        }
        strings::has_prefix(r.url.path, "/tile/") => {
            let (t, mutable err) = tlog::parse_tile_path(r.url.path[1..])
            if err != nil {
                http::error_val(w, "invalid tile syntax", http::STATUS_BAD_REQUEST)
                return
            }
            if t.l == -1 {
                let start = t.n << (t.h as uint)
                let (records, err) = s.ops.read_records(ctx, start, t.w as int64)
                if err != nil {
                    report_error(w, err)
                    return
                }
                if records.length() != t.w {
                    http::error_val(w, "invalid record count returned by ReadRecords", http::STATUS_INTERNAL_SERVER_ERROR)
                    return
                }
                let mutable data: [byte] = nil
                for (i, text) in records {
                    let (mutable msg, err) = tlog::format_record(start + (i as int64), text)
                    if err != nil {
                        http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                        return
                    }
                    (_, msg, _) = bytes::cut(msg, ['\n'])
                    data = data.extend(msg)
                }
                w.header().set("Content-Type", "text/plain; charset=UTF-8")
                w.write(data)
                return
            }
            let mutable data: [byte] = nil
            (data, err) = s.ops.read_tile_data(ctx, t)
            if err != nil {
                report_error(w, err)
                return
            }
            w.header().set("Content-Type", "application/octet-stream")
            w.write(data)
        }
        _ => {
            http::not_found(w, r)
        }
    }
}

// report_error reports err to w.
// If it's a not-found, the reported error is 404.
// Otherwise it is an internal server error.
// The caller must only call reportError in contexts where
// a not-found err should be reported as 404.
function report_error(w: http::ResponseWriter, err: Error) {
    if os::is_not_exist(err) {
        http::error_val(w, err.error(), http::STATUS_NOT_FOUND)
        return
    }
    http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
}
