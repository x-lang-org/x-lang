// run
//x:build !js && !wasip1 && gc
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify the impact of line directives on error positions and position formatting.

// X 0.0.1 — test/fixedbugs/issue22662b.x
module main

import log
import os
import os.exec
import path.filepath
import strings

// Each of these tests is expected to fail (missing package clause)
// at the position determined by the preceding line directive.
let tests: [struct { src: string, pos: string }] = [
    struct { src: string, pos: string } { src: "//line :10\n", pos: ":10:" },
    struct { src: string, pos: string } { src: "//line :10:4\n", pos: "filename:10:4" },
    struct { src: string, pos: string } { src: "//line foo.go:10\n", pos: "foo.go:10:" },
    struct { src: string, pos: string } { src: "//line foo.go:10:4\n", pos: "foo.go:10:4:" },
    struct { src: string, pos: string } { src: "//line foo.go:10:4\n\n", pos: "foo.go:11:1:" },
    struct { src: string, pos: string } { src: "/*line :10*/", pos: ":10:" },
    struct { src: string, pos: string } { src: "/*line :10:4*/", pos: "filename:10:4" },
    struct { src: string, pos: string } { src: "/*line foo.go:10*/", pos: "foo.go:10:" },
    struct { src: string, pos: string } { src: "/*line foo.go:10:4*/", pos: "foo.go:10:4:" },
    struct { src: string, pos: string } { src: "/*line foo.go:10:4*/\n", pos: "foo.go:11:1:" }
]

function main() {
    let (mutable f, err) = os::create_temp("", "issue22662b.go")
    if err != nil {
        log::fatal(err)
    }
    f.close()
    defer os::remove(f.name())
    for test in tests {
        {
            let err = os::write_file(f.name(), test.src as [byte], 0o660)
            if err != nil {
                log::fatal(err)
            }
        }
        let (out, err) = exec::command("go", "tool", "compile", "-p=p", f.name()).combined_output()
        if err == nil {
            log::fatalf("expected compiling\n---\n%s\n---\nto fail", test.src)
        }
        let mutable errmsg = strings::replace(out as string, f.name(), "filename", -1)
        errmsg = strings::replace(errmsg, filepath::dir(f.name()) + (filepath::SEPARATOR as string), "", -1)
        if not strings::has_prefix(errmsg, test.pos) {
            log::fatalf("%q: got %q; want position %q", test.src, errmsg, test.pos)
        }
    }
}
