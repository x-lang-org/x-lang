// run
//x:build !nacl && !js && !wasip1 && !gccgo
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we don't get an index out of bounds error
// while trying to print a map that is concurrently modified.
// The runtime might complain (throw) if it detects the modification,
// so we have to run the test as a subprocess.

// X 0.0.1 — test/fixedbugs/issue33275_run.x
module main

import os.exec
import strings

function main() {
    let (out, _) = exec::command("go", "run", "fixedbugs/issue33275.go").combined_output()
    if strings::contains(out as string, "index out of range") {
        panic("go run issue33275.go reported \"index out of range\"")
    }
}
