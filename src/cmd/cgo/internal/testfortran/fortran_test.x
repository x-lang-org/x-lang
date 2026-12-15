// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/cgo/internal/testfortran/fortran_test.x
module fortran

import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import strings
import testing

export function test_fortran(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    testenv::must_have_cgo(t)
    let mutable fc = os::getenv("FC")
    if fc == "" {
        (fc, _) = exec::look_path("gfortran")
    }
    if fc == "" {
        t.skip("fortran compiler not found (try setting $FC)")
    }
    let mutable fc_extra: [string] = nil
    if strings::contains(fc, "gfortran") {
        if runtime::GOARCH == "386" {
            fc_extra = fc_extra.appending("-m32")
        }
        let mutable lib_ext = "so"
        when runtime::GOOS is {
            "darwin" => {
                lib_ext = "dylib"
            }
            "aix" | "openbsd" | "windows" => {
                lib_ext = "a"
            }
        }
        let lib_name = "libgfortran." + lib_ext
        let (b, err) = exec::command(fc, ([string]) { "-print-file-name=" + lib_name }.extend(fc_extra)...).combined_output()
        if err != nil {
            t.fatalf("error invoking %s: %s", fc, err)
        }
        let lib_path = strings::trim_space(b as string)
        if lib_path == lib_name {
            t.fatalf("Failed to get full library path for %q", lib_name)
        }
        let lib_dir = filepath::dir(lib_path)
        let mutable cgo_ld_flags = os::getenv("CGO_LDFLAGS")
        cgo_ld_flags += " -L " + lib_dir
        if runtime::GOOS != "aix" {
            cgo_ld_flags += " -Wl,-rpath," + lib_dir
        }
        t.logf("CGO_LDFLAGS=%s", cgo_ld_flags)
        os::setenv("CGO_LDFLAGS", cgo_ld_flags)
    }
    let fc_args = ([string]) { "testdata/helloworld/helloworld.f90", "-o", "/dev/null" }.extend(fc_extra)
    t.logf("%s %s", fc, fc_args)
    {
        let err = exec::command(fc, fc_args...).run()
        if err != nil {
            t.skipf("skipping Fortran test: could not build helloworld.f90 with %s: %s", fc, err)
        }
    }
    t.log("go", "run", "./testdata/testprog")
    let mutable stdout = strings::Builder {}
    let mutable stderr = strings::Builder {}
    let mutable cmd = exec::command(testenv::go_tool_path(t), "run", "./testdata/testprog")
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    let err = cmd.run()
    t.logf("%v", cmd)
    if stderr.len() != 0 {
        t.logf("stderr:\n%s", stderr.string())
    }
    if err != nil {
        t.errorf("%v\n%s", err, stdout.string())
    } else if stdout.string() != "ok\n" {
        t.errorf("stdout:\n%s\nwant \"ok\"", stdout.string())
    }
}
