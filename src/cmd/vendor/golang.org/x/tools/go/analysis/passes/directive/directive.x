// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package directive defines an Analyzer that checks known Go toolchain directives.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/directive/directive.go
module directive

import go.ast
import go.parser
import go.token
import strings
import unicode
import unicode.utf8
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/analysis/analyzerutil"

export const DOC = "check Go toolchain directives such as //go:debug\n\nThis analyzer checks for problems with known Go toolchain directives\nin all Go source files in a package directory, even those excluded by\n//go:build constraints, and all non-Go source files too.\n\nFor //go:debug (see https://go.dev/doc/godebug), the analyzer checks\nthat the directives are placed only in Go source files, only above the\npackage comment, and only in package main or *_test.go files.\n\nSupport for other known directives may be added in the future.\n\nThis analyzer does not check //go:build, which is handled by the\nbuildtag analyzer.\n"

export let analyzer = &analysis::Analyzer {
    name: "directive",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/directive",
    run: run_directive,
}

function run_directive(pass: &analysis::Pass) -> (any, Error) {
    for f in pass.files {
        check_go_file(pass, f)
    }
    for name in pass.other_files {
        {
            let err = check_other_file(pass, name)
            if err != nil {
                return (nil, err)
            }
        }
    }
    for name in pass.ignored_files {
        if strings::has_suffix(name, ".go") {
            let (f, err) = parser::parse_file(pass.fset, name, nil, parser::PARSE_COMMENTS)
            if err != nil {
                continue
            }
            check_go_file(pass, f)
        } else {
            {
                let err = check_other_file(pass, name)
                if err != nil {
                    return (nil, err)
                }
            }
        }
    }
    return (nil, nil)
}

function check_go_file(mutable pass: &analysis::Pass, f: &ast::File) {
    let mutable check = new_checker(pass, pass.fset.file(f.package).name(), f)
    for group in f.comments {
        if group.pos() >= f.package {
            check.in_header = false
        }
        for c in group.list {
            check.comment(c.slash, c.text)
        }
    }
}

function check_other_file(pass: &analysis::Pass, filename: string) -> Error {
    let (content, mutable tf, err) = analyzerutil::read_file(pass, filename)
    if err != nil {
        return err
    }
    let mutable check = new_checker(pass, filename, nil)
    check.non_go_file(tf.base() as token::Pos, content as string)
    return nil
}

struct Checker {
    pass: &analysis::Pass,
    filename: string,
    file: &ast::File,
    in_header: boolean,
}

function new_checker(pass: &analysis::Pass, filename: string, file: &ast::File) -> &Checker {
    return &Checker { pass: pass, filename: filename, file: file, in_header: true }
}

function (mutable check: &Checker).non_go_file(pos: token::Pos, full_text: string) {
    let mutable text = full_text
    let mutable in_star = false
    while text != "" {
        let offset = full_text.length() - text.length()
        let mutable line: string = ""
        (line, text, _) = strings::cut(text, "\n")
        if not in_star and strings::has_prefix(line, "//") {
            check.comment(pos + (offset as token::Pos), line)
            continue
        }
        loop {
            line = strings::trim_space(line)
            if in_star {
                let mutable ok: boolean = false
                (_, line, ok) = strings::cut(line, "*/")
                if not ok {
                    break
                }
                in_star = false
                continue
            }
            (line, in_star) = strings_cut_prefix(line, "/*")
            if not in_star {
                break
            }
        }
        if line != "" {
            break
        }
    }
}

function (mutable check: &Checker).comment(pos: token::Pos, mutable line: string) {
    if not strings::has_prefix(line, "//go:") {
        return
    }
    {
        let i = strings::index(line, " // ERROR ")
        if i >= 0 {
            line = line[..<i]
        }
    }
    let mutable verb = line
    {
        let i = strings::index_func(verb, unicode::is_space)
        if i >= 0 {
            verb = verb[..<i]
            if line[i] != ' ' and line[i] != '\t' and line[i] != '\n' {
                let (r, _) = utf8::decode_rune_in_string(line[i..])
                check.pass.reportf(pos, "invalid space %#q in %s directive", r, verb)
            }
        }
    }
    when verb is {
        "//go:build" => {
        }
        "//go:debug" => {
            if check.file == nil {
                check.pass.reportf(pos, "//go:debug directive only valid in Go source files")
            } else if check.file.name.name != "main" and not strings::has_suffix(check.filename, "_test.go") {
                check.pass.reportf(pos, "//go:debug directive only valid in package main or test")
            } else if not check.in_header {
                check.pass.reportf(pos, "//go:debug directive only valid before package declaration")
            }
        }
        _ => {
        }
    }
}

// Go 1.20 strings.CutPrefix.
function strings_cut_prefix(s: string, prefix: string) -> (string, boolean) {
    if not strings::has_prefix(s, prefix) {
        return (s, false)
    }
    return (s[prefix.length()..], true)
}
