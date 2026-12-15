// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package framepointer defines an Analyzer that reports assembly code
// that clobbers the frame pointer before saving it.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/framepointer/framepointer.x
module framepointer

import go.build
import regexp
import strings
import unicode
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/analysis/analyzerutil"

export const DOC = "report assembly that clobbers the frame pointer before saving it"

export let analyzer = &analysis::Analyzer {
    name: "framepointer",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/framepointer",
    run: run,
}

// Per-architecture checks for instructions.
// Assume comments, leading and trailing spaces are removed.
struct Arch {
    is_fp_write: (string) -> boolean,
    is_fp_read: (string) -> boolean,
    is_unconditional_branch: (string) -> boolean,
}

let re = regexp::must_compile

function has_any_prefix(s: string, prefixes: [string]...) -> boolean {
    for p in prefixes {
        if strings::has_prefix(s, p) {
            return true
        }
    }
    return false
}

let arches: {string: Arch} = { "amd64": Arch { is_fp_write: re(",\\s*BP$").match_string, is_fp_read: re("\\bBP\\b").match_string, is_unconditional_branch: function(s: string) -> boolean {
    return has_any_prefix(s, "JMP", "RET")
} }, "arm64": Arch { is_fp_write: function(s: string) -> boolean {
    {
        let i = strings::last_index(s, ",")
        if i > 0 and strings::has_suffix(s[i..], "R29") {
            return true
        }
    }
    if has_any_prefix(s, "LDP", "LDAXP", "LDXP", "CASP") {
        let lp = strings::last_index(s, "(")
        let rp = strings::last_index(s, ")")
        if lp > -1 and lp < rp {
            return strings::contains(s[lp..<rp], ",") and strings::contains(s[lp..<rp], "R29")
        }
    }
    return false
}, is_fp_read: re("\\bR29\\b").match_string, is_unconditional_branch: function(mutable s: string) -> boolean {
    {
        let i = strings::index_func(s, unicode::is_space)
        if i > 0 {
            s = s[..<i]
        }
    }
    return s == "B" or s == "JMP" or s == "RET"
} } }

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let (arch, ok) = arches[build::default.goarch]
    if not ok {
        return (nil, nil)
    }
    if build::default.goos != "linux" and build::default.goos != "darwin" {
        return (nil, nil)
    }
    let mutable sfiles: [string] = nil
    for fname in pass.other_files {
        if strings::has_suffix(fname, ".s") and pass.pkg.path() != "runtime" {
            sfiles = sfiles.appending(fname)
        }
    }
    for fname in sfiles {
        let (content, mutable tf, err) = analyzerutil::read_file(pass, fname)
        if err != nil {
            return (nil, err)
        }
        let lines = strings::split_after(content as string, "\n")
        let mutable active = false
        for (lineno, line) in lines {
            lineno += 1
            {
                let i = strings::index(line, "//")
                if i >= 0 {
                    line = line[..<i]
                }
            }
            line = strings::trim_space(line)
            if line == "" {
                continue
            }
            if strings::has_prefix(line, "TEXT") and strings::contains(line, "(SB)") and strings::contains(line, "$0") {
                active = true
                continue
            }
            if not active {
                continue
            }
            if arch.is_fp_write(line) {
                pass.reportf(tf.line_start(lineno), "frame pointer is clobbered before saving")
                active = false
                continue
            }
            if arch.is_fp_read(line) or arch.is_unconditional_branch(line) {
                active = false
                continue
            }
        }
    }
    return (nil, nil)
}
