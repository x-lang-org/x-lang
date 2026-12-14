// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/stackcheck_test.go
module ld

import fmt
import internal.testenv
import os
import regexp
import strconv
import testing

export function test_stack_check_output(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", os::DEV_NULL, "./testdata/stackcheck")
    cmd.env = os::environ().appending_all(["GOARCH=amd64", "GOOS=linux"])
    let (out_b, err) = cmd.combined_output()
    if err == nil {
        t.common.fatalf("expected link to fail")
    }
    let mutable out = out_b as string
    t.common.logf("linker output:\n%s", out)
    let mutable limit_re = regexp::must_compile("nosplit stack over (\\d+) byte limit")
    let m = limit_re.find_string_submatch(out)
    if m == nil {
        t.common.fatalf("no overflow errors in output")
    }
    let (limit, _) = strconv::atoi(m[1])
    let want_map = {
        "main.startSelf": fmt::sprintf("main.startSelf<0>\n    grows 1008 bytes\n    %d bytes over limit\n", 1008 - limit),
        "main.startChain": fmt::sprintf("main.startChain<0>\n    grows 32 bytes, calls main.chain0<0>\n        grows 48 bytes, calls main.chainEnd<0>\n            grows 1008 bytes\n            %d bytes over limit\n    grows 32 bytes, calls main.chain2<0>\n        grows 80 bytes, calls main.chainEnd<0>\n            grows 1008 bytes\n            %d bytes over limit\n", 32 + 48 + 1008 - limit, 32 + 80 + 1008 - limit),
        "main.startRec": "main.startRec<0>\n    grows 8 bytes, calls main.startRec0<0>\n        grows 8 bytes, calls main.startRec<0>\n        infinite cycle\n",
    }
    let mutable stanza = regexp::must_compile("^(.*): nosplit stack over \\d+ byte limit\\n(.*\\n(?: .*\\n)*)")
    out = regexp::must_compile("(?m)^#.*\\n").replace_all_string(out, "")
    while out.length() > 0 {
        let m = stanza.find_string_submatch(out)
        if m == nil {
            t.common.fatalf("unexpected output:\n%s", out)
        }
        out = out[m[0].length()..]
        let fn = m[1]
        let got = m[2]
        let (want, ok) = want_map[fn]
        if not ok {
            t.common.errorf("unexpected function: %s", fn)
        } else if want != got {
            t.common.errorf("want:\n%sgot:\n%s", want, got)
        }
    }
}
