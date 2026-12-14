// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/cgo_test.go
module main

import bytes
import internal.testenv
import os
import path.filepath
import strconv
import testing

// Issues 43830, 46295
export function test_cgolto(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    testenv::must_have_go_build(t)
    t.parallel()
    let go_env = function(arg: string) -> string {
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "env", arg)
        cmd.stderr = &bytes::Buffer {}
        let (line, err) = cmd.output()
        if err != nil {
            t.common.fatalf("%v: %v\n%s", cmd, err, cmd.stderr)
        }
        let out = bytes::trim_space(line) as string
        t.common.logf("%v: %q", cmd, out)
        return out
    }
    let cc = go_env("CC")
    let cgo_cflags = go_env("CGO_CFLAGS")
    {
        let mutable test = 0
        while test < 2 {
            t.run(strconv::itoa(test), function(t: &testing::T) {
                test_cgolto_inner(t, cc, cgo_cflags, test)
            })
            test += 1
        }
    }
}

const TEST1_MAIN = "\npackage main\n\n/*\nextern int myadd(int, int);\nint c_add(int a, int b) {\n\treturn myadd(a, b);\n}\n*/\nimport \"C\"\n\nfunc main() {\n\tprintln(C.c_add(1, 2))\n}\n"

const TEST1_ADD = "\npackage main\n\nimport \"C\"\n\n/* test */\n\n//export myadd\nfunc myadd(a C.int, b C.int) C.int {\n\treturn a + b\n}\n"

const TEST2_MAIN = "\npackage main\n\nimport \"fmt\"\n\n/*\n#include <stdio.h>\n\nvoid hello(void) {\n  printf(\"hello\\n\");\n}\n*/\nimport \"C\"\n\nfunc main() {\n\thello := C.hello\n\tfmt.Printf(\"%v\\n\", hello)\n}\n"

function test_cgolto_inner(mutable t: &testing::T, cc: string, mutable cgo_cflags: string, test: integer) {
    t.parallel()
    let dir = t.common.temp_dir()
    let write_temp_file = function(name: string, contents: string) {
        {
            let err = os::write_file(filepath::join(dir, name), contents as [byte], 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    write_temp_file("go.mod", "module cgolto\n")
    when test is {
        0 => {
            write_temp_file("main.go", TEST1_MAIN)
            write_temp_file("add.go", TEST1_ADD)
        }
        1 => {
            write_temp_file("main.go", TEST2_MAIN)
        }
        _ => {
            t.common.fatalf("bad case %d", test)
        }
    }
    let mutable cmd = go_cmd(t, "build")
    cmd.dir = dir
    cgo_cflags += " -flto"
    cmd.env = cmd.env.appending("CGO_CFLAGS=" + cgo_cflags)
    t.common.logf("CGO_CFLAGS=%q %v", cgo_cflags, cmd)
    let (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    if err != nil {
        t.common.logf("go build failed: %v", err)
        let no_lto = [
            "unrecognized command line option \"-flto\"",
            "unable to pass LLVM bit-code files to linker",
            "file not recognized: File format not recognized", "LTO support has not been enabled",
            "linker command failed with exit code", "gcc: can't load library"
        ]
        for msg in no_lto {
            if bytes::contains(out, msg as [byte]) {
                t.common.skipf("C compiler %v does not support LTO", cc)
            }
        }
        t.common.error("failed")
    }
}
