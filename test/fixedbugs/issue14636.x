// run
//x:build !nacl && !js && !wasip1 && !android && gc
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue14636.x
module main

import bytes
import log
import os.exec
import runtime
import strings

function main() {
    check_link_output("0", "-B argument must start with 0x")
    check_link_output("0x", "cannot open file nonexistent.o")
    check_link_output("0x0", "-B argument must have even number of digits")
    check_link_output("0x00", "cannot open file nonexistent.o")
    check_link_output("0xYZ", "-B argument contains invalid hex digit")
    let mutable max_len = 32
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        max_len = 16
    }
    check_link_output("0x" + strings::repeat("00", max_len), "cannot open file nonexistent.o")
    check_link_output("0x" + strings::repeat("00", max_len + 1), "-B option too long")
}

function check_link_output(buildid: string, message: string) {
    let mutable cmd = exec::command("go", "tool", "link", "-B", buildid, "nonexistent.o")
    let (out, err) = cmd.combined_output()
    if err == nil {
        log::fatalf("expected cmd/link to fail")
    }
    let first_line = bytes::split_n(out, "\n" as [byte], 2)[0] as string
    if strings::has_prefix(first_line, "panic") {
        log::fatalf("cmd/link panicked:\n%s", out)
    }
    if not strings::contains(first_line, message) {
        log::fatalf("%s: cmd/link output did not include expected message %q: %s", buildid, message, first_line)
    }
}
