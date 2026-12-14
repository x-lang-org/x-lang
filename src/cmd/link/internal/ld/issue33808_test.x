// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/issue33808_test.go
module ld

import internal.testenv
import runtime
import strings
import testing

const PROG = "\npackage main\n\nimport \"log\"\n\nfunc main() {\n\tlog.Fatalf(\"HERE\")\n}\n"

export function test_issue33808(mutable t: &testing::T) {
    if runtime::GOOS != "darwin" {
        return
    }
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, PROG, "-ldflags=-linkmode=external")
    f.file.close()
    let (syms, err) = f.file.symbols()
    if err != nil {
        t.common.fatalf("Error reading symbols: %v", err)
    }
    let name = "log.Fatalf"
    for sym in syms {
        if strings::contains(sym.name, name) {
            return
        }
    }
    t.common.fatalf("Didn't find %v", name)
}
