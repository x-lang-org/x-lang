// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/build/read_test.go
module build

import fmt
import go.token
import io
import strings
import testing

const QUOTE = "`"

struct ReadTest {
    in: string,
    err: string,
}

let read_go_info_tests: [ReadTest] = [
    ReadTest { in: "package p", err: "" }, ReadTest { in: "package p; import \"x\"", err: "" },
    ReadTest { in: "package p; import . \"x\"", err: "" },
    ReadTest { in: "package p; import \"x\";ℙvar x = 1", err: "" },
    ReadTest { in: "package p\n\n\t\t// comment\n\n\t\timport \"x\"\n\t\timport _ \"x\"\n\t\timport a \"x\"\n\n\t\t/* comment */\n\n\t\timport (\n\t\t\t\"x\" /* comment */\n\t\t\t_ \"x\"\n\t\t\ta \"x\" // comment\n\t\t\t" + QUOTE + "x" + QUOTE + "\n\t\t\t_ /*comment*/ " + QUOTE + "x" + QUOTE + "\n\t\t\ta " + QUOTE + "x" + QUOTE + "\n\t\t)\n\t\timport (\n\t\t)\n\t\timport ()\n\t\timport()import()import()\n\t\timport();import();import()\n\n\t\tℙvar x = 1\n\t\t", err: "" },
    ReadTest { in: "\ufeff𝔻" + "package p; import \"x\";ℙvar x = 1", err: "" }
]

let read_comments_tests: [ReadTest] = [
    ReadTest { in: "ℙpackage p", err: "" },
    ReadTest { in: "ℙpackage p; import \"x\"", err: "" },
    ReadTest { in: "ℙpackage p; import . \"x\"", err: "" },
    ReadTest { in: "\ufeff𝔻" + "ℙpackage p; import . \"x\"", err: "" },
    ReadTest { in: "// foo\n\n\t\t/* bar */\n\n\t\t/* quux */ // baz\n\n\t\t/*/ zot */\n\n\t\t// asdf\n\t\tℙHello, world", err: "" },
    ReadTest { in: "\ufeff𝔻" + "// foo\n\n\t\t/* bar */\n\n\t\t/* quux */ // baz\n\n\t\t/*/ zot */\n\n\t\t// asdf\n\t\tℙHello, world", err: "" }
]

function test_read(mutable t: &testing::T, tests: [ReadTest], read: (io::Reader) -> ([byte], Error)) {
    for (i, tt) in tests {
        let (before_p, after_p, _) = strings::cut(tt.in, "ℙ")
        let mutable in = before_p + after_p
        let mutable test_out = before_p
        {
            let (before_d, after_d, ok) = strings::cut(before_p, "𝔻")
            if ok {
                in = before_d + after_d + after_p
                test_out = after_d
            }
        }
        let r = strings::new_reader(in)
        let (buf, err) = read(r)
        if err != nil {
            if tt.err == "" {
                t.common.errorf("#%d: err=%q, expected success (%q)", i, err, buf as string)
            } else if not strings::contains(err.error(), tt.err) {
                t.common.errorf("#%d: err=%q, expected %q", i, err, tt.err)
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

export function test_read_go_info(t: &testing::T) {
    test_read(t, read_go_info_tests, function(r: io::Reader) -> ([byte], Error) {
        let mutable info = FileInfo {}
        let err = read_go_info(r, &info)
        return (info.header, err)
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
        let mutable info = FileInfo {}
        let err = read_go_info(r, &info)
        return (info.header, err)
    })
}

let read_embed_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "package p\n", out: "" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\nvar i int\n//go:embed x y z\nvar files embed.FS", out: "test:4:12:x\n\t\t test:4:14:y\n\t\t test:4:16:z" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\nvar i int\n//go:embed x \"\\x79\" `z`\nvar files embed.FS", out: "test:4:12:x\n\t\t test:4:14:y\n\t\t test:4:21:z" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\nvar i int\n//go:embed x y\n//go:embed z\nvar files embed.FS", out: "test:4:12:x\n\t\t test:4:14:y\n\t\t test:5:12:z" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\nvar i int\n\t //go:embed x y\n\t //go:embed z\n\t var files embed.FS", out: "test:4:14:x\n\t\t test:4:16:y\n\t\t test:5:14:z" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\n//go:embed x y z\nvar files embed.FS", out: "test:3:12:x\n\t\t test:3:14:y\n\t\t test:3:16:z" },
    struct { in: string, out: string } { in: "\ufeffpackage p\nimport \"embed\"\n//go:embed x y z\nvar files embed.FS", out: "test:3:12:x\n\t\t test:3:14:y\n\t\t test:3:16:z" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\nvar s = \"/*\"\n//go:embed x\nvar files embed.FS", out: "test:4:12:x" },
    struct { in: string, out: string } { in: "package p\n\t\t import \"embed\"\n\t\t var s = \"\\\"\\\\\\\\\"\n\t\t //go:embed x\n\t\t var files embed.FS", out: "test:4:15:x" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\nvar s = `/*`\n//go:embed x\nvar files embed.FS", out: "test:4:12:x" },
    struct { in: string, out: string } { in: "package p\nimport \"embed\"\nvar s = z/ *y\n//go:embed pointer\nvar pointer embed.FS", out: "test:4:12:pointer" },
    struct { in: string, out: string } { in: "package p\n//go:embed x y z\n", out: "" },
    struct { in: string, out: string } { in: "package p\n//go:embed x y z\nvar files embed.FS", out: "" },
    struct { in: string, out: string } { in: "\ufeffpackage p\n//go:embed x y z\nvar files embed.FS", out: "" }
]

export function test_read_embed(mutable t: &testing::T) {
    let fset = token::new_file_set()
    for (i, tt) in read_embed_tests {
        let mutable info = FileInfo { name: "test", fset: fset }
        let err = read_go_info(strings::new_reader(tt.in), &info)
        if err != nil {
            t.common.errorf("#%d: %v", i, err)
            continue
        }
        let mutable b = &strings::Builder {}
        let mutable sep = ""
        for emb in info.embeds {
            fmt::fprintf(b, "%s%v:%s", sep, emb.pos, emb.pattern)
            sep = "\n"
        }
        let got = b.string()
        let want = strings::join(strings::fields(tt.out), "\n")
        if got != want {
            t.common.errorf("#%d: embeds:\n%s\nwant:\n%s", i, got, want)
        }
    }
}
