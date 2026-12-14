// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/deadcode_test.go
module ld

import bytes
import internal.testenv
import path.filepath
import testing

export function test_deadcode(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let tests: [struct { src: string, pos: [string], neg: [string] }] = [
        struct { src: string, pos: [string], neg: [string] } { src: "reflectcall", pos: nil, neg: ["main.T.M"] },
        struct { src: string, pos: [string], neg: [string] } { src: "typedesc", pos: nil, neg: ["type:main.T"] },
        struct { src: string, pos: [string], neg: [string] } { src: "ifacemethod", pos: nil, neg: ["main.T.M"] },
        struct { src: string, pos: [string], neg: [string] } { src: "ifacemethod2", pos: ["main.T.M"], neg: nil },
        struct { src: string, pos: [string], neg: [string] } { src: "ifacemethod3", pos: ["main.S.M"], neg: nil },
        struct { src: string, pos: [string], neg: [string] } { src: "ifacemethod4", pos: nil, neg: ["main.T.M"] },
        struct { src: string, pos: [string], neg: [string] } { src: "ifacemethod5", pos: ["main.S.M"], neg: nil },
        struct { src: string, pos: [string], neg: [string] } { src: "ifacemethod6", pos: ["main.S.M"], neg: ["main.S.N"] },
        struct { src: string, pos: [string], neg: [string] } { src: "structof_funcof", pos: ["main.S.M"], neg: ["main.S.N"] },
        struct { src: string, pos: [string], neg: [string] } { src: "globalmap", pos: ["main.small", "main.effect"], neg: ["main.large"] }
    ]
    for test in tests {
        t.run(test.src, function(mutable t: &testing::T) {
            t.parallel()
            let src = filepath::join("testdata", "deadcode", test.src + ".go")
            let exe = filepath::join(tmpdir, test.src + ".exe")
            let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-ldflags=-dumpdep", "-o", exe, src)
            let (out, err) = cmd.combined_output()
            if err != nil {
                t.common.fatalf("%v: %v:\n%s", cmd.args, err, out)
            }
            for pos in test.pos {
                if not bytes::contains(out, (pos + "\n") as [byte]) {
                    t.common.errorf("%s should be reachable. Output:\n%s", pos, out)
                }
            }
            for neg in test.neg {
                if bytes::contains(out, (neg + "\n") as [byte]) {
                    t.common.errorf("%s should not be reachable. Output:\n%s", neg, out)
                }
            }
        })
    }
}
