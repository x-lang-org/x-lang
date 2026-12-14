// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build explicit

// Translated from go1.27.5 src/cmd/internal/bootstrap_test/experiment_toolid_test.go
module bootstrap_test

import bytes
import errors
import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import testing

// test_experiment_tool_id verifies that GOEXPERIMENT settings built
// into the toolchain influence tool ids in the Go command.
// This test requires bootstrapping the toolchain twice, so it's very expensive.
// It must be run explicitly with -tags=explicit.
// Verifies go.dev/issue/33091.
export function test_experiment_tool_id(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test that rebuilds the entire toolchain twice")
    }
    when runtime::GOOS is {
        "android" | "ios" | "js" | "wasip1" => {
            t.common.skipf("skipping because the toolchain does not have to bootstrap on GOOS=%s", runtime::GOOS)
        }
    }
    let real_goroot = testenv::goroot(t)
    let goroot = t.common.temp_dir()
    let goroot_src = filepath::join(goroot, "src")
    {
        let err = overlay_dir(goroot_src, filepath::join(real_goroot, "src"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    let goroot_lib = filepath::join(goroot, "lib")
    {
        let err = overlay_dir(goroot_lib, filepath::join(real_goroot, "lib"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(goroot, "VERSION"), "go1.999" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable env = os::environ().appending_all(["GOROOT=", "GOROOT_BOOTSTRAP=" + real_goroot])
    let gocache = t.common.temp_dir()
    env = env.appending("GOCACHE=" + gocache)
    let mutable make_script: string = ""
    when runtime::GOOS is {
        "windows" => {
            make_script = "make.bat"
        }
        "plan9" => {
            make_script = "make.rc"
        }
        _ => {
            make_script = "make.bash"
        }
    }
    let make_script_path = filepath::join(real_goroot, "src", make_script)
    run_cmd(t, goroot_src, env, make_script_path)
    let go_cmd_path = filepath::join(goroot, "bin", "go")
    let mutable got_version = bytes::trim_space(run_cmd(t, goroot_src, env, go_cmd_path, "tool", "compile", "-V=full"))
    let mutable want_version = "compile version go1.999" as [byte]
    if not bytes::equal(got_version, want_version) {
        t.common.errorf("compile version without experiment is unexpected:\ngot  %q\nwant %q", got_version, want_version)
    }
    run_cmd(t, goroot_src, env, go_cmd_path, "build", "-race", "archive/tar")
    env = env.appending("GOEXPERIMENT=fieldtrack")
    run_cmd(t, goroot_src, env, make_script_path)
    got_version = bytes::trim_space(run_cmd(t, goroot_src, env, go_cmd_path, "tool", "compile", "-V=full"))
    want_version = "compile version go1.999 X:fieldtrack" as [byte]
    if not bytes::equal(got_version, want_version) {
        t.common.errorf("compile version with experiment is unexpected:\ngot  %q\nwant %q", got_version, want_version)
    }
    run_cmd(t, goroot_src, env, go_cmd_path, "build", "-race", "archive/tar")
}

function run_cmd(mutable t: &testing::T, dir: string, env: [string], path: string, args: [string]...) -> [byte] {
    let mutable cmd = exec::command(path, args...)
    cmd.dir = dir
    cmd.env = env
    let (mutable out, err) = cmd.output()
    if err != nil {
        {
            let (ee, ok) = errors::as_type<&exec::ExitError>(err)
            if ok {
                out = out.extend(ee.stderr)
            }
        }
        t.common.fatalf("%s failed:\n%s\n%s", cmd, out, err)
    }
    return out
}
