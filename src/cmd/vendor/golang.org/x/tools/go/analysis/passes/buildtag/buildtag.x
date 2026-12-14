// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package buildtag defines an Analyzer that checks build tags.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/buildtag/buildtag.go
module buildtag

import go.ast
import go.build.constraint
import go.parser
import go.token
import strings
import unicode
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/analysis/analyzerutil"

export const DOC = "check //go:build and // +build directives"

export let analyzer = &analysis::Analyzer {
    name: "buildtag",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/buildtag",
    run: run_build_tag,
}

function run_build_tag(pass: &analysis::Pass) -> (any, Error) {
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
            let (f, err) = parser::parse_file(pass.fset, name, nil, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
            if err != nil {
                return (nil, nil)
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

function check_go_file(pass: &analysis::Pass, f: &ast::File) {
    let mutable check = Checker {}
    check.init(pass)
    defer check.finish()
    for group in f.comments {
        if group.end() + 1 >= f.package {
            check.plus_build_ok = false
        }
        if group.pos() >= f.package {
            check.go_build_ok = false
        }
        for c in group.list {
            if not strings::has_prefix(c.text, "//") {
                check.plus_build_ok = false
            }
            check.comment(c.slash, c.text)
        }
    }
}

function check_other_file(pass: &analysis::Pass, filename: string) -> Error {
    let mutable check = Checker {}
    check.init(pass)
    defer check.finish()
    let (content, mutable tf, err) = analyzerutil::read_file(pass, filename)
    if err != nil {
        return err
    }
    check.file(tf.base() as token::Pos, content as string)
    return nil
}

struct Checker {
    pass: &analysis::Pass,
    plus_build_ok: boolean,
    go_build_ok: boolean,
    cross_check: boolean,
    in_star: boolean,
    go_build_pos: token::Pos,
    plus_build_pos: token::Pos,
    go_build: constraint::Expr,
    plus_build: constraint::Expr,
}

function (mutable check: &Checker).init(pass: &analysis::Pass) {
    check.pass = pass
    check.go_build_ok = true
    check.plus_build_ok = true
    check.cross_check = true
}

function (mutable check: &Checker).file(pos: token::Pos, mutable text: string) {
    let mutable plus_build_cutoff: integer = 0
    let full_text = text
    while text != "" {
        let mutable i = strings::index(text, "\n")
        if i < 0 {
            i = text.length()
        } else {
            i += 1
        }
        let offset = full_text.length() - text.length()
        let mutable line = text[..<i]
        text = text[i..]
        line = strings::trim_space(line)
        if not strings::has_prefix(line, "//") and line != "" {
            break
        }
        if line == "" {
            plus_build_cutoff = offset
        }
    }
    text = full_text
    check.in_star = false
    while text != "" {
        let mutable i = strings::index(text, "\n")
        if i < 0 {
            i = text.length()
        } else {
            i += 1
        }
        let offset = full_text.length() - text.length()
        let mutable line = text[..<i]
        text = text[i..]
        check.plus_build_ok = offset < plus_build_cutoff
        if strings::has_prefix(line, "//") {
            check.comment(pos + (offset as token::Pos), line)
            continue
        }
        loop {
            line = strings::trim_space(line)
            if check.in_star {
                let i = strings::index(line, "*/")
                if i < 0 {
                    line = ""
                    break
                }
                line = line[i + "*/".length()..]
                check.in_star = false
                continue
            }
            if strings::has_prefix(line, "/*") {
                check.in_star = true
                line = line["/*".length()..]
                continue
            }
            break
        }
        if line != "" {
            break
        }
    }
}

function (mutable check: &Checker).comment(mutable pos: token::Pos, mutable text: string) {
    if strings::has_prefix(text, "//") {
        if strings::contains(text, "+build") {
            check.plus_build_line(pos, text)
        }
        if strings::contains(text, "//go:build") {
            check.go_build_line(pos, text)
        }
    }
    if strings::has_prefix(text, "/*") {
        {
            let mutable i = strings::index(text, "\n")
            if i >= 0 {
                check.in_star = true
                i += 1
                pos += i as token::Pos
                text = text[i..]
                while text != "" {
                    let mutable i = strings::index(text, "\n")
                    if i < 0 {
                        i = text.length()
                    } else {
                        i += 1
                    }
                    let line = text[..<i]
                    if strings::has_prefix(line, "//") {
                        check.comment(pos, line)
                    }
                    pos += i as token::Pos
                    text = text[i..]
                }
                check.in_star = false
            }
        }
    }
}

function (mutable check: &Checker).go_build_line(pos: token::Pos, mutable line: string) {
    if not constraint::is_go_build(line) {
        if not strings::has_prefix(line, "//go:build") and constraint::is_go_build("//" + strings::trim_space(line["//".length()..])) {
            check.pass.reportf(pos, "malformed //go:build line (space between // and go:build)")
        }
        return
    }
    if not check.go_build_ok or check.in_star {
        check.pass.reportf(pos, "misplaced //go:build comment")
        check.cross_check = false
        return
    }
    if check.go_build_pos == token::NO_POS {
        check.go_build_pos = pos
    } else {
        check.pass.reportf(pos, "unexpected extra //go:build line")
        check.cross_check = false
    }
    {
        let i = strings::index(line, " // ERROR ")
        if i >= 0 {
            line = line[..<i]
        }
    }
    let (x, err) = constraint::parse(line)
    if err != nil {
        check.pass.reportf(pos, "%v", err)
        check.cross_check = false
        return
    }
    check.tags(pos, x)
    if check.go_build == nil {
        check.go_build = x
    }
}

function (mutable check: &Checker).plus_build_line(pos: token::Pos, mutable line: string) {
    line = strings::trim_space(line)
    if not constraint::is_plus_build(line) {
        if check.plus_build_ok and not strings::has_prefix(line, "// want") {
            check.pass.reportf(pos, "possible malformed +build comment")
        }
        return
    }
    if not check.plus_build_ok {
        check.pass.reportf(pos, "misplaced +build comment")
        check.cross_check = false
    }
    if check.plus_build_pos == token::NO_POS {
        check.plus_build_pos = pos
    }
    {
        let i = strings::index(line, " // ERROR ")
        if i >= 0 {
            line = line[..<i]
        }
    }
    let fields = strings::fields(line["//".length()..])
    for arg in fields[1..] {
        for elem in strings::split_seq(arg, ",") {
            if strings::has_prefix(elem, "!!") {
                check.pass.reportf(pos, "invalid double negative in build constraint: %s", arg)
                check.cross_check = false
                continue
            }
            elem = strings::trim_prefix(elem, "!")
            for c in elem {
                if not unicode::is_letter(c) and not unicode::is_digit(c) and c != '_' and c != '.' {
                    check.pass.reportf(pos, "invalid non-alphanumeric build constraint: %s", arg)
                    check.cross_check = false
                    break
                }
            }
        }
    }
    if check.cross_check {
        let (y, err) = constraint::parse(line)
        if err != nil {
            check.pass.reportf(pos, "%v", err)
            check.cross_check = false
            return
        }
        check.tags(pos, y)
        if check.plus_build == nil {
            check.plus_build = y
        } else {
            check.plus_build = &constraint::AndExpr { x: check.plus_build, y: y }
        }
    }
}

function (mutable check: &Checker).finish() {
    if not check.cross_check or check.plus_build_pos == token::NO_POS or check.go_build_pos == token::NO_POS {
        return
    }
    let mutable want: constraint::Expr = nil
    let (lines, err) = constraint::plus_build_lines(check.go_build)
    if err != nil {
        check.pass.reportf(check.go_build_pos, "%v", err)
        return
    }
    for line in lines {
        let (y, err) = constraint::parse(line)
        if err != nil {
            return
        }
        if want == nil {
            want = y
        } else {
            want = &constraint::AndExpr { x: want, y: y }
        }
    }
    if want.string() != check.plus_build.string() {
        check.pass.reportf(check.plus_build_pos, "+build lines do not match //go:build condition")
        return
    }
}

// Checker.tags reports issues in go versions in tags within the expression e.
function (mutable check: &Checker).tags(pos: token::Pos, e: constraint::Expr) {
    _ = e.eval(function(tag: string) -> boolean {
        if malformed_go_tag(tag) {
            check.pass.reportf(pos, "invalid go version %q in build constraint", tag)
        }
        return false
    })
}

// malformed_go_tag returns true if a tag is likely to be a malformed
// go version constraint.
function malformed_go_tag(tag: string) -> boolean {
    if not strings::has_prefix(tag, "go1") {
        for pre in ["go.", "g1.", "go"] {
            let suffix = strings::trim_prefix(tag, pre)
            if suffix != tag and valid_go_version("go1." + suffix) {
                return true
            }
        }
        return false
    }
    return not valid_go_version(tag)
}

// valid_go_version reports when a tag is a valid go version.
function valid_go_version(tag: string) -> boolean {
    return constraint::go_version(&constraint::TagExpr { tag: tag }) != ""
}
