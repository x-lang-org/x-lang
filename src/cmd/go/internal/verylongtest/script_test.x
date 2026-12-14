// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/verylongtest/script_test.go
module verylongtest

import cmd.internal.script
import cmd.internal.script.scripttest
import fmt
import internal.testenv
import io.fs
import net
import net.http
import os
import os.exec
import path.filepath
import runtime
import testing

export function test_script(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip()
    }
    testenv::must_have_go_build(t)
    testenv::skip_if_short_and_slow(t)
    let (mutable engine, mutable env) = scripttest::new_engine(t, nil)
    let modcache = filepath::join(t.common.temp_dir(), "modcache")
    env = env.appending("GOMODCACHE=" + modcache)
    t.common.cleanup(function() {
        filepath::walk_dir(modcache, function(path: string, info: fs::DirEntry, err: Error) -> Error {
            os::chmod(path, 0o777)
            return nil
        })
    })
    env = env.appending("GOROOT=" + runtime::goroot())
    let go404proxy_addr = start404_proxy(t)
    env = env.appending("TESTGO_404_PROXY_ADDR=" + go404proxy_addr)
    engine.conds["net"] = script::prefix_condition("can connect to external network host <suffix>", has_net)
    engine.conds["git"] = script::once_condition("the 'git' executable exists and provides the standard CLI", has_working_git)
    scripttest::run_tests(t, t.common.context(), engine, env, "testdata/script/*.txt")
}

function start404_proxy(mutable t: &testing::T) -> string {
    let addr = "localhost:0"
    let (l, err) = net::listen("tcp", addr)
    if err != nil {
        t.common.fatal(err)
    }
    t.common.cleanup(function() {
        {
            let err = l.close()
            if err != nil {
                t.common.fatal(err)
            }
        }
    })
    let proxy_addr = l.addr().string()
    let proxy_url = "http://" + proxy_addr + "/mod"
    fmt::fprintf(os::stderr, "404 test proxy running at %s\n", proxy_url)
    concurrently { http::serve(l, function(rw: http::ResponseWriter, rew: &http::Request) {
        rw.write_header(http::STATUS_NOT_FOUND)
    } as http::HandlerFunc) }
    return proxy_url
}

function has_net(_: &script::State, _: string) -> (boolean, Error) {
    return (testenv::has_external_network(), nil)
}

function has_working_git() -> (boolean, Error) {
    if runtime::GOOS == "plan9" {
        return (false, nil)
    }
    let (_, err) = exec::look_path("git")
    return (err == nil, nil)
}
