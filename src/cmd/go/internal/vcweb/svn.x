// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/svn.go
module vcweb

import io
import log
import net
import net.http
import os.exec
import strings
import sync

// An svnHandler serves requests for Subversion repos.
// Unlike the other vcweb handlers, svnHandler does not serve the Subversion
// protocol directly over the HTTP connection. Instead, it opens a separate port
// that serves the (non-HTTP) 'svn' protocol. The test binary can retrieve the
// URL for that port by sending an HTTP request with the query parameter
// "vcwebsvn=1".
// We take this approach because the 'svn' protocol is implemented by a
// lightweight 'svnserve' binary that is usually packaged along with the 'svn'
// client binary, whereas only known implementation of the Subversion HTTP
// protocol is the mod_dav_svn apache2 module. Apache2 has a lot of dependencies
// and also seems to rely on global configuration via well-known file paths, so
// implementing a hermetic test using apache2 would require the test to run in a
// complicated container environment, which wouldn't be nearly as
// straightforward for Go contributors to set up and test against on their local
// machine.
struct SvnHandler {
    svn_root: string,
    logger: &log::Logger,
    path_once: sync::Once,
    svnserve_path: string,
    svnserve_err: Error,
    listen_once: sync::Once,
    s: Channel<&SvnState>,
}

// An svnState describes the state of a port serving the 'svn://' protocol.
struct SvnState {
    listener: net::Listener,
    listen_err: Error,
    conns: {net::Conn: struct {}},
    closing: boolean,
    done: Channel<struct {}>,
}

export function (mutable h: &SvnHandler).available() -> boolean {
    h.path_once.do(function() {
        (h.svnserve_path, h.svnserve_err) = exec::look_path("svnserve")
    })
    return h.svnserve_err == nil
}

// SvnHandler.handler returns an http.Handler that checks for the "vcwebsvn" query
// parameter and then serves the 'svn://' URL for the repository at the
// requested path.
// The HTTP client is expected to read that URL and pass it to the 'svn' client.
export function (mutable h: &SvnHandler).handler(dir: string, env: [string], logger: &log::Logger) -> (http::Handler, Error) {
    if not h.available() {
        return (nil, ServerNotInstalledError { name: "svn" })
    }
    h.listen_once.do(function() {
        h.s = Channel<&SvnState>::new(1)
        let (l, err) = net::listen("tcp", "localhost:0")
        let done = Channel<struct {}>::new()
        h.s.send(&SvnState { listener: l, listen_err: err, conns: ({net::Conn: struct {}})::new(), done: done })
        if err != nil {
            done.close()
            return
        }
        h.logger.printf("serving svn on svn://%v", l.addr())
        concurrently { function() {
            loop {
                let (c, err) = l.accept()
                let mutable s = h.s.receive()
                if err != nil {
                    s.listen_err = err
                    if s.conns.length() == 0 {
                        s.done.close()
                    }
                    h.s.send(s)
                    return
                }
                if s.closing {
                    c.close()
                } else {
                    s.conns[c] = struct {}
                    concurrently { h.serve(c) }
                }
                h.s.send(s)
            }
        }() }
    })
    let s = h.s.receive()
    let mutable addr = ""
    if s.listener != nil {
        addr = s.listener.addr().string()
    }
    let err = s.listen_err
    h.s.send(s)
    if err != nil {
        return (nil, err)
    }
    let handler = function(w: http::ResponseWriter, mutable req: &http::Request) {
        if req.form_value("vcwebsvn") != "" {
            w.header().add("Content-Type", "text/plain; charset=UTF-8")
            io::write_string(w, "svn://" + addr + "\n")
            return
        }
        http::not_found(w, req)
    } as http::HandlerFunc
    return (handler, nil)
}

// SvnHandler.serve serves a single 'svn://' connection on c.
function (mutable h: &SvnHandler).serve(c: net::Conn) {
    defer function() {
        c.close()
        let s = h.s.receive()
        s.conns.remove(c)
        if s.conns.length() == 0 and s.listen_err != nil {
            s.done.close()
        }
        h.s.send(s)
    }()
    let mutable cmd = exec::command(h.svnserve_path, "--read-only", "--root=" + h.svn_root, "--inetd")
    cmd.stdin = c
    cmd.stdout = c
    let mutable stderr = &strings::Builder {}
    cmd.stderr = stderr
    let err = cmd.run()
    let mutable err_frag: any = "ok"
    if err != nil {
        err_frag = err
    }
    let mutable stderr_frag = ""
    if stderr.len() > 0 {
        stderr_frag = "\n" + stderr.string()
    }
    h.logger.printf("%v: %s%s", cmd, err_frag, stderr_frag)
}

// SvnHandler.close stops accepting new svn:// connections and terminates the existing
// ones, then waits for the 'svnserve' subprocesses to complete.
export function (mutable h: &SvnHandler).close() -> Error {
    h.listen_once.do(function() {
    })
    if h.s == nil {
        return nil
    }
    let mutable err: Error = nil
    let mutable s = h.s.receive()
    s.closing = true
    if s.listener == nil {
        err = s.listen_err
    } else {
        err = s.listener.close()
    }
    for c in s.conns.keys() {
        c.close()
    }
    let done = s.done
    h.s.send(s)
    done.receive()
    return err
}
