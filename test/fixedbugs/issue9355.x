// run
//x:build !js && !wasip1 && gc
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9355.x
module main

import fmt
import io.ioutil
import os
import os.exec
import path.filepath
import regexp

function main() {
    let mutable err = os::chdir(filepath::join("fixedbugs", "issue9355.dir"))
    check(err)
    let mutable f: &os::File = nil
    (f, err) = ioutil::temp_file("", "issue9355-*.o")
    if err != nil {
        fmt::println(err)
        os::exit(1)
    }
    f.close()
    let out = run("go", "tool", "compile", "-p=p", "-o", f.name(), "-S", "a.go")
    os::remove(f.name())
    let patterns = ["rel 0\\+\\d t=R_ADDR p\\.x\\+8\\r?\\n", "rel 0\\+\\d t=R_ADDR p\\.x\\+(28|1c)\\r?\\n", "rel 0\\+\\d t=R_ADDR p\\.b\\+5\\r?\\n", "rel 0\\+\\d t=R_ADDR p\\.x\\+(88|58)\\r?\\n"]
    for p in patterns {
        {
            let (ok, err) = regexp::match(p, out)
            if not ok or err != nil {
                println(out as string)
                panic("can't find pattern " + p)
            }
        }
    }
}

function run(cmd: string, args: [string]...) -> [byte] {
    let (out, err) = exec::command(cmd, args...).combined_output()
    if err != nil {
        fmt::println(out as string)
        fmt::println(err)
        os::exit(1)
    }
    return out
}

function check(err: Error) {
    if err != nil {
        fmt::println("BUG:", err)
        os::exit(1)
    }
}
