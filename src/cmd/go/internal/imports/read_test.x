// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Copied from Go distribution src/go/build/read.go.

// Translated from go1.27.5 src/cmd/go/internal/imports/read_test.go
module imports

import io
import strings
import testing

const QUOTE = "`"

struct ReadTest {
    in: string,
    err: string,
}

let read_imports_tests: [ReadTest] = [
    ReadTest { in: "package p", err: "" }, ReadTest { in: "package p; import \"x\"", err: "" },
    ReadTest { in: "package p; import . \"x\"", err: "" },
    ReadTest { in: "package p; import \"x\";ℙvar x = 1", err: "" },
    ReadTest { in: "package p\n\t\t\n\t\t// comment\n\t\t\n\t\timport \"x\"\n\t\timport _ \"x\"\n\t\timport a \"x\"\n\t\t\n\t\t/* comment */\n\t\t\n\t\timport (\n\t\t\t\"x\" /* comment */\n\t\t\t_ \"x\"\n\t\t\ta \"x\" // comment\n\t\t\t" + QUOTE + "x" + QUOTE + "\n\t\t\t_ /*comment*/ " + QUOTE + "x" + QUOTE + "\n\t\t\ta " + QUOTE + "x" + QUOTE + "\n\t\t)\n\t\timport (\n\t\t)\n\t\timport ()\n\t\timport()import()import()\n\t\timport();import();import()\n\t\t\n\t\tℙvar x = 1\n\t\t", err: "" },
    ReadTest { in: "\ufeff𝔻" + "package p; import \"x\";ℙvar x = 1", err: "" }
]

let read_comments_tests: [ReadTest] = [
    ReadTest { in: "ℙpackage p", err: "" },
    ReadTest { in: "ℙpackage p; import \"x\"", err: "" },
    ReadTest { in: "ℙpackage p; import . \"x\"", err: "" },
    ReadTest { in: "\ufeff𝔻" + "ℙpackage p; import . \"x\"", err: "" },
    ReadTest { in: "// foo\n\n\t\t/* bar */\n\n\t\t/* quux */ // baz\n\t\t\n\t\t/*/ zot */\n\n\t\t// asdf\n\t\tℙHello, world", err: "" },
    ReadTest { in: "\ufeff𝔻" + "// foo\n\n\t\t/* bar */\n\n\t\t/* quux */ // baz\n\n\t\t/*/ zot */\n\n\t\t// asdf\n\t\tℙHello, world", err: "" }
]

function test_read(mutable t: &testing::T, tests: [ReadTest], read: (io::Reader) -> ([byte], Error)) {
    for (i, tt) in tests {
        let mutable in: string = ""
        let mutable test_out: string = ""
        let j = strings::index(tt.in, "ℙ")
        if j < 0 {
            in = tt.in
            test_out = tt.in
        } else {
            in = tt.in[..<j] + tt.in[j + "ℙ".length()..]
            test_out = tt.in[..<j]
        }
        let d = strings::index(tt.in, "𝔻")
        if d >= 0 {
            in = in[..<d] + in[d + "𝔻".length()..]
            test_out = test_out[d + "𝔻".length()..]
        }
        let r = strings::new_reader(in)
        let (buf, err) = read(r)
        if err != nil {
            if tt.err == "" {
                t.common.errorf("#%d: err=%q, expected success (%q)", i, err, buf as string)
                continue
            }
            if not strings::contains(err.error(), tt.err) {
                t.common.errorf("#%d: err=%q, expected %q", i, err, tt.err)
                continue
            }
            continue
        }
        if tt.err != "" {
            t.common.errorf("#%d: success, expected %q", i, tt.err)
            continue
        }
        let out = buf as string
        if out != test_out {
            t.common.errorf("#%d: wrong output:\nhave %q\nwant %q\n", i, out, test_out)
        }
    }
}

export function test_read_imports(t: &testing::T) {
    test_read(t, read_imports_tests, function(r: io::Reader) -> ([byte], Error) {
        return read_imports(r, true, nil)
    })
}

export function test_read_comments(t: &testing::T) {
    test_read(t, read_comments_tests, read_comments)
}

let read_failures_tests: [ReadTest] = [
    ReadTest { in: "package", err: "syntax error" },
    ReadTest { in: "package p\n\x00\nimport `math`\n", err: "unexpected NUL in input" },
    ReadTest { in: "package p; import", err: "syntax error" },
    ReadTest { in: "package p; import \"", err: "syntax error" },
    ReadTest { in: "package p; import ` \n\n", err: "syntax error" },
    ReadTest { in: "package p; import \"x", err: "syntax error" },
    ReadTest { in: "package p; import _", err: "syntax error" },
    ReadTest { in: "package p; import _ \"", err: "syntax error" },
    ReadTest { in: "package p; import _ \"x", err: "syntax error" },
    ReadTest { in: "package p; import .", err: "syntax error" },
    ReadTest { in: "package p; import . \"", err: "syntax error" },
    ReadTest { in: "package p; import . \"x", err: "syntax error" },
    ReadTest { in: "package p; import (", err: "syntax error" },
    ReadTest { in: "package p; import (\"", err: "syntax error" },
    ReadTest { in: "package p; import (\"x", err: "syntax error" },
    ReadTest { in: "package p; import (\"x\"", err: "syntax error" }
]

export function test_read_failures(t: &testing::T) {
    test_read(t, read_failures_tests, function(r: io::Reader) -> ([byte], Error) {
        return read_imports(r, true, nil)
    })
}

export function test_read_failures_ignored(t: &testing::T) {
    let mutable tests = ([ReadTest])::with_length(read_failures_tests.length())
    tests.copy_from(read_failures_tests)
    for i in 0..<tests.length() {
        let mutable tt = &tests[i]
        if not strings::contains(tt.err, "NUL") {
            tt.err = ""
        }
    }
    test_read(t, tests, function(r: io::Reader) -> ([byte], Error) {
        return read_imports(r, false, nil)
    })
}
