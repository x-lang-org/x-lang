// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/vcweb/vcstest/vcstest_test.x
module vcstest_test

import cmd.go.internal.vcweb
import errors
import flag
import fmt
import io
import io.fs
import log
import net
import net.http
import net.http.httptest
import os
import os.exec
import path.filepath
import strings
import testing
import time

let dir = flag::string_val("dir", "../../../testdata/vcstest", "directory containing scripts to serve")

let host = flag::string_val("host", "localhost", "hostname on which to serve HTTP")

let port = flag::int_val("port", -1, "port on which to serve HTTP; if nonnegative, skips running tests")

export function test_main(mutable m: &testing::M) {
    flag::parse()
    if *port >= 0 {
        let err = serve_standalone(*host, *port)
        if err != nil {
            log::fatal(err)
        }
        os::exit(0)
    }
    m.run()
}

// serve_standalone serves the vcweb testdata in a standalone HTTP server.
function serve_standalone(host: string, port: integer) -> (mutable err: Error) {
    let (script_dir, _re_0_1) = filepath::abs(*dir)
    err = _re_0_1
    if err != nil {
        return err
    }
    let (work, _re_1_1) = os::mkdir_temp("", "vcweb")
    err = _re_1_1
    if err != nil {
        return err
    }
    defer function() {
        {
            let rm_err = os::remove_all(work)
            if err == nil {
                err = rm_err
            }
        }
    }()
    log::printf("running scripts in %s", work)
    let (v, _re_2_1) = vcweb::new_server(script_dir, work, log::default())
    err = _re_2_1
    if err != nil {
        return err
    }
    let (l, _re_3_1) = net::listen("tcp", fmt::sprintf("%s:%d", host, port))
    err = _re_3_1
    if err != nil {
        return err
    }
    log::printf("serving on http://%s:%d/", host, (assert_as<&net::TCPAddr>(l.addr())).port)
    return http::serve(l, v)
}

// test_scripts verifies that the VCS setup scripts in cmd/go/testdata/vcstest
// run successfully.
export function test_scripts(mutable t: &testing::T) {
    let (script_dir, mutable err) = filepath::abs(*dir)
    if err != nil {
        t.fatal(err)
    }
    let (mutable s, _re_4_1) = vcweb::new_server(script_dir, t.temp_dir(), log::default())
    err = _re_4_1
    if err != nil {
        t.fatal(err)
    }
    let mutable srv = httptest::new_server(s)
    t.run("overview", function(mutable t: &testing::T) {
        t.parallel()
        time::sleep(1 * time::MILLISECOND)
        let (resp, err) = http::get(srv.url)
        if err == nil {
            io::copy(io::discard, resp.body)
            resp.body.close()
        } else {
            t.error(err)
        }
    })
    t.cleanup(function() {
        let (resp, mutable err) = http::get(srv.url)
        if err == nil {
            let mutable body: [byte] = nil
            (body, err) = io::read_all(resp.body)
            if err == nil and testing::verbose() {
                t.logf("GET %s:\n%s", srv.url, body)
            }
            resp.body.close()
        }
        if err != nil {
            t.error(err)
        }
        srv.close()
    })
    err = filepath::walk_dir(script_dir, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil or d.is_dir() {
            return err
        }
        let (rel, _re_5_1) = filepath::rel(script_dir, path)
        err = _re_5_1
        if err != nil {
            return err
        }
        if rel == "README" {
            return nil
        }
        t.run(filepath::to_slash(rel), function(mutable t: &testing::T) {
            t.parallel()
            let mutable buf = &strings::Builder {}
            let logger = log::new(buf, "", log::LSTD_FLAGS)
            let err = s.handle_script(rel, logger, function(_: http::Handler) {
            })
            if buf.len() > 0 {
                t.log(buf)
            }
            if err != nil {
                {
                    let (_, ok) = errors::as_type<vcweb::ServerNotInstalledError>(err)
                    if ok or errors::is(err, exec::err_not_found) {
                        t.skip(err)
                    }
                }
                {
                    let (skip, ok) = errors::as_type<vcweb::SkipError>(err)
                    if ok {
                        if skip.msg == "" {
                            t.skip("SKIP")
                        } else {
                            t.skipf("SKIP: %v", skip.msg)
                        }
                    }
                }
                t.error(err)
            }
        })
        return nil
    })
    if err != nil {
        t.error(err)
    }
}
