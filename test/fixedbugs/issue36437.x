// run
//x:build !nacl && !js && !wasip1 && gc
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests that when non-existent files are passed to the
// compiler, such as in:
//    go tool compile foo
// we don't print the beginning position:
//    foo:0: open foo: no such file or directory
// but instead omit it and print out:
//    open foo: no such file or directory

// X 0.0.1 — test/fixedbugs/issue36437.x
module main

import fmt
import io.ioutil
import os
import os.exec
import regexp

function main() {
    let (tmp_dir, mutable err) = ioutil::temp_dir("", "issue36437")
    if err != nil {
        panic(err)
    }
    defer os::remove_all(tmp_dir)
    let msg_or_err = function(msg: [byte], err: Error) -> string {
        if msg.length() == 0 and err != nil {
            return err.error()
        }
        return msg as string
    }
    let filename = "non-existent.go"
    let mutable output: [byte] = nil
    (output, err) = exec::command("go", "tool", "compile", filename).combined_output()
    let got = msg_or_err(output, err)
    let mutable reg_filename_pos = regexp::must_compile(filename + ":\\d+")
    if reg_filename_pos.match_string(got) {
        fmt::printf("Error message must not contain filename:pos, but got:\n%q\n", got)
    }
}
