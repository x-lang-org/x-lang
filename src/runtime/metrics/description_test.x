// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/metrics/description_test.x
module metrics_test

import flag
import fmt
import go.doc.comment
import os
import regexp
import runtime.metrics
import slices
import strings
import testing
import unsafe as _

// Implemented in the runtime.
//x:linkname runtime_read_metric_names runtime/metrics_test.runtime_readMetricNames
extern function runtime_read_metric_names() -> [string]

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

let generate = flag::bool_val("generate", false, "update doc.x for go generate")

function normalize_doc(lines: [string]) -> string {
    let mutable out = ([string])::with_length(0)
    for line in lines {
        out = out.appending(strings::trim_left(line, "\t"))
    }
    return strings::trim(strings::join(out, "\n"), "\n")
}

export function test_docs(mutable t: &testing::T) {
    let want = normalize_doc(strings::split(format_desc(t), "\n"))
    let (src, mutable err) = os::read_file("doc.x")
    if err != nil {
        t.fatal(err)
    }
    let lines = strings::split(src as string, "\n")
    let prose = "// Below is the full list of supported metrics, ordered lexicographically."
    let mutable prose_idx = -1
    let mutable banner = -1
    for (i, line) in lines {
        if line == prose {
            prose_idx = i
        }
        if strings::has_prefix(line, "// X 0.0.1") {
            banner = i
        }
    }
    if prose_idx < 0 or banner < 0 {
        t.fatal("did not find Supported metrics list in doc.x")
    }
    let mutable code_start = prose_idx + 1
    while code_start < banner and (lines[code_start] == "// " or lines[code_start] == "//") {
        code_start += 1
    }
    let mutable code_lines = ([string])::with_length(0)
    {
        let mutable i = code_start
        while i < banner {
            let line = lines[i]
            if line == "" {
                break
            }
            if strings::has_prefix(line, "// ") {
                code_lines = code_lines.appending(line[3..])
            } else if line == "//" {
                code_lines = code_lines.appending("")
            } else if strings::has_prefix(line, "//") {
                code_lines = code_lines.appending(line[2..])
            } else {
                break
            }
            i += 1
        }
    }
    let got = normalize_doc(code_lines)
    if got != want {
        if not (*generate) {
            t.fatalf("doc comment out of date; use go generate to rebuild")
        }
        let mutable b = strings::Builder {}
        let mut_lines_before = prose_idx + 1
        let mutable i = 0
        while i < mut_lines_before {
            b.write_string(lines[i])
            b.write_string("\n")
            i += 1
        }
        b.write_string("// \n")
        for line in strings::split(format_desc(t), "\n") {
            b.write_string("// ")
            b.write_string(strings::trim_left(line, "\t"))
            b.write_string("\n")
        }
        b.write_string("// \n\n")
        i = banner
        while i < lines.length() {
            b.write_string(lines[i])
            if i + 1 < lines.length() {
                b.write_string("\n")
            }
            i += 1
        }
        err = os::write_file("doc.x", b.string() as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
        fmt::fprintf(os::stderr, "go test -generate: updated doc.x\n")
    }
}

export function test_read_empty_slice(t: &testing::T) {
    metrics::read(nil)
    metrics::read(([metrics::Sample])::with_length(0))
}
