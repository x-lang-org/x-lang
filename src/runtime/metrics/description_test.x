// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/metrics/description_test.go
module metrics_test

import bytes
import flag
import fmt
import go.ast
import go.doc
import go.doc.comment
import go.format
import go.parser
import go.token
import internal.diff
import os
import regexp
import runtime.metrics
import slices
import strings
import testing
import unsafe as _

// Implemented in the runtime.
//go:linkname runtime_read_metric_names runtime/metrics.runtime_readMetricNames
extern function runtime_read_metric_names() -> [string]

//go:linkname test_names runtime/metrics.TestNames
export function test_names(mutable t: &testing::T) {
    let mutable r = regexp::must_compile("^(?P<name>/[^:]+):(?P<unit>[^:*/]+(?:[*/][^:*/]+)*)$")
    let all = metrics::all()
    for (i, d) in all {
        if not r.match_string(d.name) {
            t.errorf("name %q does not match regexp %#q", d.name, r)
        }
        if i > 0 and all[i - 1].name >= all[i].name {
            t.fatalf("allDesc not sorted: %s ≥ %s", all[i - 1].name, all[i].name)
        }
    }
    let names = runtime_read_metric_names()
    slices::sort(names)
    let mutable samples = ([metrics::Sample])::with_length(names.length())
    for (i, name) in names {
        samples[i].name = name
    }
    metrics::read(samples)
    for d in all {
        while samples.length() > 0 and samples[0].name < d.name {
            t.errorf("%s: reported by runtime but not listed in All", samples[0].name)
            samples = samples[1..]
        }
        if samples.length() == 0 or d.name < samples[0].name {
            t.errorf("%s: listed in All but not reported by runtime", d.name)
            continue
        }
        if samples[0].value.kind() != d.kind {
            t.errorf("%s: runtime reports %v but All reports %v", d.name, samples[0].value.kind(), d.kind)
        }
        samples = samples[1..]
    }
}

function wrap(prefix: string, text: string, width: integer) -> string {
    let doc = &comment::Doc { content: [&comment::Paragraph { text: [text as comment::Plain] }] }
    let mutable pr = &comment::Printer { text_prefix: prefix, text_width: width }
    return pr.text(doc) as string
}

//go:linkname format_desc runtime/metrics.formatDesc
function format_desc(t: &testing::T) -> string {
    let mutable b = strings::Builder {}
    for (i, d) in metrics::all() {
        if i > 0 {
            fmt::fprintf(&b, "\n")
        }
        fmt::fprintf(&b, "%s\n", d.name)
        fmt::fprintf(&b, "%s", wrap("\t", d.description, 80 - 2 * 8))
    }
    return b.string()
}

let generate = flag::bool_val("generate", false, "update doc.go for go generate")

//go:linkname test_docs runtime/metrics.TestDocs
export function test_docs(mutable t: &testing::T) {
    let want = format_desc(t)
    let (src, mutable err) = os::read_file("doc.go")
    if err != nil {
        t.fatal(err)
    }
    let fset = token::new_file_set()
    let mutable f: &ast::File = nil
    (f, err) = parser::parse_file(fset, "doc.go", src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.fatal(err)
    }
    let mutable fdoc = f.doc
    if fdoc == nil {
        t.fatal("no doc comment in doc.go")
    }
    let mutable pkg: &doc::Package = nil
    (pkg, err) = doc::new_from_files(fset, [f], "runtime/metrics")
    if err != nil {
        t.fatal(err)
    }
    if pkg.doc == "" {
        t.fatal("doc.NewFromFiles lost doc comment")
    }
    let doc = (&comment::Parser {}).parse(pkg.doc)
    let mutable expect_code = false
    let mutable found_code = false
    let mutable updated = false
    for block in doc.content {
        when block is {
            &comment::Heading as b => {
                expect_code = false
                if b.text[0] == "Supported metrics" as comment::Plain {
                    expect_code = true
                }
            }
            &comment::Code as b => {
                if expect_code {
                    found_code = true
                    if b.text != want {
                        if not (*generate) {
                            t.fatalf("doc comment out of date; use go generate to rebuild\n%s", diff::diff("old", b.text as [byte], "want", want as [byte]))
                        }
                        b.text = want
                        updated = true
                    }
                }
            }
        }
    }
    if not found_code {
        t.fatalf("did not find Supported metrics list in doc.go")
    }
    if updated {
        fmt::fprintf(os::stderr, "go test -generate: writing new doc.go\n")
        let mutable buf = bytes::Buffer {}
        buf.write(src[..<fdoc.pos() - f.file_start])
        buf.write_string("/*\n")
        buf.write((&comment::Printer {}).comment(doc))
        buf.write_string("*/")
        buf.write(src[fdoc.end() - f.file_start..])
        let (src, err) = format::source(buf.bytes())
        if err != nil {
            t.fatal(err)
        }
        {
            let err = os::write_file("doc.go", src, 0o666)
            if err != nil {
                t.fatal(err)
            }
        }
    } else if *generate {
        fmt::fprintf(os::stderr, "go test -generate: doc.go already up-to-date\n")
    }
}

//go:linkname test_read_empty_slice runtime/metrics.TestReadEmptySlice
export function test_read_empty_slice(t: &testing::T) {
    metrics::read(nil)
    metrics::read([])
}
