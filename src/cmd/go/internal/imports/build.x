// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Copied from Go distribution src/go/build/build.go, syslist.go.
// That package does not export the ability to process raw file data,
// although we could fake it with an appropriate build.Context
// and a lot of unwrapping.
// More importantly, that package does not implement the tags["*"]
// special case, in which both tag and !tag are considered to be true
// for essentially all tags (except "ignore").
//
// If we added this API to go/build directly, we wouldn't need this
// file anymore, but this API is not terribly general-purpose and we
// don't really want to commit to any public form of it, nor do we
// want to move the core parts of go/build into a top-level internal package.
// These details change very infrequently, so the copy is fine.

// Translated from go1.27.5 src/cmd/go/internal/imports/build.go
module imports

import bytes
import cmd.go.internal.cfg
import errors
import fmt
import go.build.constraint
import internal.syslist
import strings
import unicode

let b_slash_slash = "//" as [byte]

let b_star_slash = "*/" as [byte]

let b_slash_star = "/*" as [byte]

let b_plus_build = "+build" as [byte]

let go_build_comment = "//go:build" as [byte]

let err_multiple_go_build = errors::new("multiple //go:build comments")

function is_go_build_comment(mutable line: [byte]) -> boolean {
    if not bytes::has_prefix(line, go_build_comment) {
        return false
    }
    line = bytes::trim_space(line)
    let rest = line[go_build_comment.length()..]
    return rest.length() == 0 or bytes::trim_space(rest).length() < rest.length()
}

// should_build reports whether it is okay to use this file,
// The rule is that in the file's leading run of // comments
// and blank lines, which must be followed by a blank line
// (to avoid including a Go package clause doc comment),
// lines beginning with '// +build' are taken as build directives.
// The file is accepted only if each such line lists something
// matching the file. For example:
// // +build windows linux
// marks the file as applicable only on Windows and Linux.
// If tags["*"] is true, then ShouldBuild will consider every
// build tag except "ignore" to be both true and false for
// the purpose of satisfying build tags, in order to estimate
// (conservatively) whether a file could ever possibly be used
// in any build.
export function should_build(mutable content: [byte], tags: {string: boolean}) -> boolean {
    let mutable go_build: [byte] = nil
    let mutable err: Error = nil
    (content, go_build, _, err) = parse_file_header(content)
    if err != nil {
        return false
    }
    let mutable should_build: boolean = false
    when {
        go_build != nil => {
            let (x, err) = constraint::parse(go_build as string)
            if err != nil {
                return false
            }
            should_build = eval_inner(x, tags, true)
        }
        _ => {
            should_build = true
            let mutable p = content
            while p.length() > 0 {
                let mutable line = p
                {
                    let i = bytes::index_byte(line, '\n')
                    if i >= 0 {
                        (line, p) = (line[..<i], p[i + 1..])
                    } else {
                        p = p[p.length()..]
                    }
                }
                line = bytes::trim_space(line)
                if not bytes::has_prefix(line, b_slash_slash) or not bytes::contains(line, b_plus_build) {
                    continue
                }
                let text = line as string
                if not constraint::is_plus_build(text) {
                    continue
                }
                {
                    let (x, err) = constraint::parse(text)
                    if err == nil {
                        if not eval_inner(x, tags, true) {
                            should_build = false
                        }
                    }
                }
            }
        }
    }
    return should_build
}

function parse_file_header(content: [byte]) -> ([byte], [byte], boolean, Error) {
    let mutable go_build: [byte] = nil
    let saw_binary_only: boolean = false
    let mutable end = 0
    let mutable p = content
    let mutable ended = false
    let mutable in_slash_star = false
    label 'lines:
    while p.length() > 0 {
        let mutable line = p
        {
            let i = bytes::index_byte(line, '\n')
            if i >= 0 {
                (line, p) = (line[..<i], p[i + 1..])
            } else {
                p = p[p.length()..]
            }
        }
        line = bytes::trim_space(line)
        if line.length() == 0 and not ended {
            end = content.length() - p.length()
            continue 'lines
        }
        if not bytes::has_prefix(line, b_slash_slash) {
            ended = true
        }
        if not in_slash_star and is_go_build_comment(line) {
            if go_build != nil {
                return (nil, nil, false, err_multiple_go_build)
            }
            go_build = line
        }
        label 'comments:
        while line.length() > 0 {
            if in_slash_star {
                {
                    let i = bytes::index(line, b_star_slash)
                    if i >= 0 {
                        in_slash_star = false
                        line = bytes::trim_space(line[i + b_star_slash.length()..])
                        continue 'comments
                    }
                }
                continue 'lines
            }
            if bytes::has_prefix(line, b_slash_slash) {
                continue 'lines
            }
            if bytes::has_prefix(line, b_slash_star) {
                in_slash_star = true
                line = bytes::trim_space(line[b_slash_star.length()..])
                continue 'comments
            }
            break 'lines
        }
    }
    return (content[..<end], go_build, saw_binary_only, nil)
}

// match_tag reports whether the tag name is valid and tags[name] is true.
// As a special case, if tags["*"] is true and name is not empty or ignore,
// then matchTag will return prefer instead of the actual answer,
// which allows the caller to pretend in that case that most tags are
// both true and false.
function match_tag(name: string, tags: {string: boolean}, prefer: boolean) -> boolean {
    for c in name {
        if not unicode::is_letter(c) and not unicode::is_digit(c) and c != '_' and c != '.' {
            return false
        }
    }
    if tags["*"] and name != "" and name != "ignore" {
        return prefer
    }
    if tags[name] {
        return true
    }
    when name is {
        "linux" => {
            return tags["android"]
        }
        "solaris" => {
            return tags["illumos"]
        }
        "darwin" => {
            return tags["ios"]
        }
        "unix" => {
            return syslist::unix_os[cfg::build_context.goos]
        }
        _ => {
            return false
        }
    }
}

// eval_inner is like
// x.Eval(func(tag string) bool { return matchTag(tag, tags) })
// except that it implements the special case for tags["*"] meaning
// all tags are both true and false at the same time.
function eval_inner(x: constraint::Expr, tags: {string: boolean}, prefer: boolean) -> boolean {
    when x is {
        &constraint::TagExpr as x => {
            return match_tag(x.tag, tags, prefer)
        }
        &constraint::NotExpr as x => {
            return not eval_inner(x.x, tags, not prefer)
        }
        &constraint::AndExpr as x => {
            return eval_inner(x.x, tags, prefer) and eval_inner(x.y, tags, prefer)
        }
        &constraint::OrExpr as x => {
            return eval_inner(x.x, tags, prefer) or eval_inner(x.y, tags, prefer)
        }
    }
    panic(fmt::sprintf("unexpected constraint expression %T", x))
}

// eval is like
// x.Eval(func(tag string) bool { return matchTag(tag, tags) })
// except that it implements the special case for tags["*"] meaning
// all tags are both true and false at the same time.
export function eval(x: constraint::Expr, tags: {string: boolean}, prefer: boolean) -> boolean {
    return eval_inner(x, tags, prefer)
}

// match_file returns false if the name contains a $GOOS or $GOARCH
// suffix which does not match the current system.
// The recognized name formats are:
// name_$(GOOS).*
// name_$(GOARCH).*
// name_$(GOOS)_$(GOARCH).*
// name_$(GOOS)_test.*
// name_$(GOARCH)_test.*
// name_$(GOOS)_$(GOARCH)_test.*
// Exceptions:
// if GOOS=android, then files with GOOS=linux are also matched.
// if GOOS=illumos, then files with GOOS=solaris are also matched.
// if GOOS=ios, then files with GOOS=darwin are also matched.
// If tags["*"] is true, then MatchFile will consider all possible
// GOOS and GOARCH to be available and will consequently
// always return true.
export function match_file(mutable name: string, tags: {string: boolean}) -> boolean {
    if tags["*"] {
        return true
    }
    {
        let dot = strings::index(name, ".")
        if dot != -1 {
            name = name[..<dot]
        }
    }
    let i = strings::index(name, "_")
    if i < 0 {
        return true
    }
    name = name[i..]
    let mutable l = strings::split(name, "_")
    {
        let n = l.length()
        if n > 0 and l[n - 1] == "test" {
            l = l[..<n - 1]
        }
    }
    let n = l.length()
    if n >= 2 and syslist::known_os[l[n - 2]] and syslist::known_arch[l[n - 1]] {
        return match_tag(l[n - 2], tags, true) and match_tag(l[n - 1], tags, true)
    }
    if n >= 1 and syslist::known_os[l[n - 1]] {
        return match_tag(l[n - 1], tags, true)
    }
    if n >= 1 and syslist::known_arch[l[n - 1]] {
        return match_tag(l[n - 1], tags, true)
    }
    return true
}
