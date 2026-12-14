// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue37513.dir/main.x
module main

import bytes
import fmt
import os
import os.exec

function main() {
    if os::args.length() > 1 {
        sigill()
        return
    }
    let (out, _) = exec::command(os::args[0], "foo").combined_output()
    let want = "instruction bytes: 0xf 0xb 0xc3"
    if not bytes::contains(out, want as [byte]) {
        fmt::printf("got:\n%s\nwant:\n%s\n", out as string, want)
    }
}

extern function sigill()
