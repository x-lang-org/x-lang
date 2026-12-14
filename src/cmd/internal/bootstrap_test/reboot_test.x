// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bootstrap_test verifies that the current GOROOT can be used to bootstrap
// itself.

// Translated from go1.27.5 src/cmd/internal/bootstrap_test/reboot_test.go
module bootstrap_test

import fmt
import internal.goexperiment
import internal.platform
import internal.testenv
import io
import os
import os.exec
import path.filepath
import runtime
import strings
import testing
import time

export function test_repeat_bootstrap(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test that rebuilds the entire toolchain")
    }
    when runtime::GOOS is {
        "android" | "ios" | "js" | "wasip1" => {
            t.common.skipf("skipping because the toolchain does not have to bootstrap on GOOS=%s", runtime::GOOS)
        }
    }
    let real_goroot = testenv::goroot(t)
    let parent = t.common.temp_dir()
    let dot_git = filepath::join(parent, ".git")
    {
        let err = os::mkdir(dot_git, 0o00)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let overlay_start = time::now()
    let goroot = filepath::join(parent, "goroot")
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
    t.common.logf("GOROOT overlay set up in %s", time::since(overlay_start))
    {
        let err = os::write_file(filepath::join(goroot, "VERSION"), runtime::version() as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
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
    let mutable stdout = strings::Builder {}
    let mutable cmd = exec::command(filepath::join(goroot, "src", make_script))
    cmd.dir = goroot_src
    cmd.env = cmd.environ().appending_all(["GOROOT=", "GOROOT_BOOTSTRAP=" + real_goroot, "GOFIPS140=off"])
    cmd.stderr = os::stderr
    cmd.stdout = io::multi_writer(os::stdout, &stdout)
    {
        let err = cmd.run()
        if err != nil {
            t.common.fatal(err)
        }
    }
    t.run("GOFIPS140=latest", function(mutable t: &testing::T) {
        if not platform::fips140_supported(runtime::GOOS, runtime::GOARCH) {
            t.common.skipf("GOFIPS140 is not supported on %s/%s", runtime::GOOS, runtime::GOARCH)
        }
        if goexperiment::BORING_CRYPTO {
            t.common.skip("GOEXPERIMENT=boringcrypto is not compatible with GOFIPS140")
        }
        let mutable cmd = exec::command(filepath::join(goroot, "src", make_script))
        cmd.dir = goroot_src
        cmd.env = cmd.environ().appending_all(["GOROOT=", "GOROOT_BOOTSTRAP=" + real_goroot, "GOFIPS140=latest"])
        cmd.stderr = os::stderr
        cmd.stdout = os::stdout
        {
            let err = cmd.run()
            if err != nil {
                t.common.fatal(err)
            }
        }
        cmd = exec::command(filepath::join(goroot, "bin", "go"), "env", "GOFIPS140")
        cmd.env = cmd.environ().appending_all(["GOROOT=", "GOFIPS140="])
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("%s failed: %v\n%s", cmd, err, out)
        }
        {
            let got = strings::trim_space(out as string)
            if got != "latest" {
                t.common.errorf("default GOFIPS140 = %q, want latest", got)
            }
        }
        let main_go = filepath::join(t.common.temp_dir(), "main.go")
        const PROGRAM = "package main\n\nimport \"crypto/fips140\"\n\nfunc main() {\n\tif !fips140.Enabled() {\n\t\tpanic(\"FIPS 140-3 mode is not enabled\")\n\t}\n}\n"
        {
            let err = os::write_file(main_go, PROGRAM as [byte], 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        cmd = exec::command(filepath::join(goroot, "bin", "go"), "run", main_go)
        cmd.env = cmd.environ().appending_all(["GOROOT=", "GOFIPS140="])
        {
            let (out, err) = cmd.combined_output()
            if err != nil {
                t.common.fatalf("%s failed: %v\n%s", cmd, err, out)
            }
        }
    })
    t.run("PATH reminder", function(mutable t: &testing::T) {
        let mutable want: string = ""
        {
            let goroot_bin = filepath::join(goroot, "bin")
            when runtime::GOOS is {
                "plan9" => {
                    want = fmt::sprintf("*** You need to bind %s before /bin.", goroot_bin)
                }
                _ => {
                    want = fmt::sprintf("*** You need to add %s to your PATH.", goroot_bin)
                }
            }
        }
        {
            let got = stdout.string()
            if not strings::contains(got, want) {
                t.common.errorf("reminder %q is missing from %s stdout:\n%s", want, make_script, got)
            }
        }
    })
}
