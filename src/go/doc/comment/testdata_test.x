// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/comment/testdata_test.go
module comment

import bytes
import encoding.json
import fmt
import internal.diff
import internal.txtar
import path.filepath
import strings
import testing

export function test_testdata(mutable t: &testing::T) {
    let (files, _) = filepath::glob("testdata/*.txt")
    if files.length() == 0 {
        t.fatalf("no testdata")
    }
    let mutable p = Parser {}
    p.words = { "italicword": "", "linkedword": "https://example.com/linkedword" }
    p.lookup_package = function(name: string) -> (string, boolean) {
        if name == "comment" {
            return ("go/doc/comment", true)
        }
        return default_lookup_package(name)
    }
    p.lookup_sym = function(recv: string, name: string) -> boolean {
        if (recv == "Parser" and name == "Parse") or (recv == "" and name == "Doc") or (recv == "" and name == "NoURL") {
            return true
        }
        return false
    }
    let strip_dollars = function(b: [byte]) -> [byte] {
        return bytes::replace_all(b, "$\n" as [byte], "\n" as [byte])
    }
    for file in files {
        t.run(filepath::base(file), function(mutable t: &testing::T) {
            let mutable pr = Printer {}
            let (a, err) = txtar::parse_file(file)
            if err != nil {
                t.fatal(err)
            }
            if a.comment.length() > 0 {
                let err = json::unmarshal(a.comment, &pr)
                if err != nil {
                    t.fatalf("unmarshaling top json: %v", err)
                }
            }
            if a.files.length() < 1 or a.files[0].name != "input" {
                t.fatalf("first file is not %q", "input")
            }
            let d = p.parse(strip_dollars(a.files[0].data) as string)
            for f in a.files[1..] {
                let mutable want = strip_dollars(f.data)
                while want.length() >= 2 and want[want.length() - 1] == '\n' and want[want.length() - 2] == '\n' {
                    want = want[..<want.length() - 1]
                }
                let mutable out: [byte] = nil
                when f.name is {
                    "dump" => {
                        out = dump(d)
                    }
                    "gofmt" => {
                        out = pr.comment(d)
                    }
                    "html" => {
                        out = pr.html(d)
                    }
                    "markdown" => {
                        out = pr.markdown(d)
                    }
                    "text" => {
                        out = pr.text(d)
                    }
                    _ => {
                        t.fatalf("unknown output file %q", f.name)
                    }
                }
                if out as string != want as string {
                    t.errorf("%s: %s", file, diff::diff(f.name, want, "have", out))
                }
            }
        })
    }
}

function dump(d: &Doc) -> [byte] {
    let mutable out = bytes::Buffer {}
    dump_to(&out, 0, d)
    return out.bytes()
}

function dump_to(out: &bytes::Buffer, indent: integer, x: any) {
    {
        let x = x
        when x is {
            _ => {
                fmt::fprintf(out, "?%T", x)
            }
            &Doc as x => {
                fmt::fprintf(out, "Doc")
                dump_to(out, indent + 1, x.content)
                if x.links.length() > 0 {
                    dump_nl(out, indent + 1)
                    fmt::fprintf(out, "Links")
                    dump_to(out, indent + 2, x.links)
                }
                fmt::fprintf(out, "\n")
            }
            [&LinkDef] as x => {
                for def in x {
                    dump_nl(out, indent)
                    dump_to(out, indent, def)
                }
            }
            &LinkDef as x => {
                fmt::fprintf(out, "LinkDef Used:%v Text:%q URL:%s", x.used, x.text, x.url)
            }
            [Block] as x => {
                for blk in x {
                    dump_nl(out, indent)
                    dump_to(out, indent, blk)
                }
            }
            &Heading as x => {
                fmt::fprintf(out, "Heading")
                dump_to(out, indent + 1, x.text)
            }
            &List as x => {
                fmt::fprintf(out, "List ForceBlankBefore=%v ForceBlankBetween=%v", x.force_blank_before, x.force_blank_between)
                dump_to(out, indent + 1, x.items)
            }
            [&ListItem] as x => {
                for item in x {
                    dump_nl(out, indent)
                    dump_to(out, indent, item)
                }
            }
            &ListItem as x => {
                fmt::fprintf(out, "Item Number=%q", x.number)
                dump_to(out, indent + 1, x.content)
            }
            &Paragraph as x => {
                fmt::fprintf(out, "Paragraph")
                dump_to(out, indent + 1, x.text)
            }
            &Code as x => {
                fmt::fprintf(out, "Code")
                dump_to(out, indent + 1, x.text)
            }
            [Text] as x => {
                for t in x {
                    dump_nl(out, indent)
                    dump_to(out, indent, t)
                }
            }
            Plain as x => {
                if not strings::contains(x as string, "\n") {
                    fmt::fprintf(out, "Plain %q", x as string)
                } else {
                    fmt::fprintf(out, "Plain")
                    dump_to(out, indent + 1, x as string)
                }
            }
            Italic as x => {
                if not strings::contains(x as string, "\n") {
                    fmt::fprintf(out, "Italic %q", x as string)
                } else {
                    fmt::fprintf(out, "Italic")
                    dump_to(out, indent + 1, x as string)
                }
            }
            string as x => {
                for line in strings::split_after(x, "\n") {
                    if line != "" {
                        dump_nl(out, indent)
                        fmt::fprintf(out, "%q", line)
                    }
                }
            }
            &Link as x => {
                fmt::fprintf(out, "Link %q", x.url)
                dump_to(out, indent + 1, x.text)
            }
            &DocLink as x => {
                fmt::fprintf(out, "DocLink pkg:%q, recv:%q, name:%q", x.import_path, x.recv, x.name)
                dump_to(out, indent + 1, x.text)
            }
        }
    }
}

function dump_nl(mutable out: &bytes::Buffer, n: integer) {
    out.write_byte('\n')
    {
        let mutable i = 0
        while i < n {
            out.write_byte('\t')
            i += 1
        }
    }
}
