// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/hg.go
module vcweb

import bufio
import context
import errors
import io
import log
import net.http
import net.http.httputil
import net.url
import os
import os.exec
import slices
import strings
import sync
import time

struct HgHandler {
    once: sync::Once,
    hg_path: string,
    hg_path_err: Error,
    mu: sync::Mutex,
    wg: sync::WaitGroup,
    ctx: context::Context,
    cancel: () -> unit,
    cmds: [&exec::Cmd],
    url: {string: &url::URL},
}

export function (mutable h: &HgHandler).available() -> boolean {
    h.once.do(function() {
        (h.hg_path, h.hg_path_err) = exec::look_path("hg")
    })
    return h.hg_path_err == nil
}

export function (mutable h: &HgHandler).close() -> Error {
    h.mu.lock()
    defer h.mu.unlock()
    if h.cancel == nil {
        return nil
    }
    h.cancel()
    for cmd in h.cmds {
        h.wg.add(1)
        concurrently { function() {
            cmd.wait()
            h.wg.done()
        }() }
    }
    h.wg.wait()
    h.url = nil
    h.cmds = nil
    h.ctx = nil
    h.cancel = nil
    return nil
}

export function (mutable h: &HgHandler).handler(dir: string, env: [string], mutable logger: &log::Logger) -> (http::Handler, Error) {
    if not h.available() {
        return (nil, ServerNotInstalledError { name: "hg" })
    }
    let handler = function(w: http::ResponseWriter, req: &http::Request) {
        h.mu.lock()
        if h.ctx == nil {
            (h.ctx, h.cancel) = context::with_cancel(context::background())
        }
        let mutable u = h.url[dir]
        if u != nil {
            logger.printf("proxying hg request to %s", u)
            httputil::new_single_host_reverse_proxy(u).serve_http(w, req)
            h.mu.unlock()
            return
        }
        logger.printf("starting hg serve for %s", dir)
        let mutable cmd = exec::command_context(h.ctx, h.hg_path, "serve", "--port", "0", "--address", "localhost", "--accesslog", os::DEV_NULL, "--name", "vcweb", "--print-url")
        cmd.dir = dir
        cmd.env = slices::clip(env).appending("PWD=" + dir)
        cmd.cancel = function() -> Error {
            let mutable err = cmd.process.signal(os::interrupt)
            if err != nil and not errors::is(err, os::err_process_done) {
                err = cmd.process.kill()
            }
            return err
        }
        cmd.wait_delay = 10 * time::SECOND
        let stderr = &strings::Builder {}
        cmd.stderr = stderr
        let (stdout, mutable err) = cmd.stdout_pipe()
        if err != nil {
            h.mu.unlock()
            http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
        {
            let err = cmd.start()
            if err != nil {
                h.mu.unlock()
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
        }
        let mutable r = bufio::new_reader(stdout)
        let mutable line: string = ""
        (line, err) = r.read_string('\n')
        if err != nil {
            h.mu.unlock()
            http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
        h.wg.add(1)
        concurrently { function() {
            io::copy(io::discard, r)
            h.wg.done()
        }() }
        line = strings::replace_all(line, "//1.0.0.127.in-addr.arpa", "//127.0.0.1")
        line = strings::replace_all(line, "//1.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.ip6.arpa", "//[::1]")
        (u, err) = url::parse(strings::trim_space(line))
        if err != nil {
            h.mu.unlock()
            logger.printf("%v: %v", cmd, err)
            http::error_val(w, err.error(), http::STATUS_BAD_GATEWAY)
            return
        }
        if h.url == nil {
            h.url = ({string: &url::URL})::new()
        }
        h.url[dir] = u
        h.cmds = h.cmds.appending(cmd)
        defer h.mu.unlock()
        logger.printf("proxying hg request to %s", u)
        httputil::new_single_host_reverse_proxy(u).serve_http(w, req)
    } as http::HandlerFunc
    return (handler, nil)
}
