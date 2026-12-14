// run
//x:build !nacl && !js && !wasip1 && gc
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for compile or link error.

// X 0.0.1 — test/fixedbugs/issue9862_run.x
module main

import os.exec
import strings

function main() {
    let (out, err) = exec::command("go", "run", "fixedbugs/issue9862.go").combined_output()
    let outstr = out as string
    if err == nil {
        println("go run issue9862.go succeeded, should have failed\n", outstr)
        return
    }
    if not strings::contains(outstr, "symbol too large") {
        println("go run issue9862.go gave unexpected error; want symbol too large:\n", outstr)
    }
}
