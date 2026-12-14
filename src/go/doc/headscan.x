// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// The headscan command extracts comment headings from package files;
// it is used to detect false positives which may require an adjustment
// to the comment formatting heuristics in comment.go.
// 
// Usage: headscan [-root root_directory]
// 
// By default, the $GOROOT/src directory is scanned.
// 

// Translated from go1.27.5 src/go/doc/headscan.go
module main

import flag
import fmt
import go.doc
import go.parser
import go.token
import io.fs
import os
import path.filepath
import regexp
import runtime
import strings
import go.ast

let root = flag::string_val("root", filepath::join(runtime::goroot(), "src"), "root of filesystem tree to scan")

let verbose = flag::bool_val("v", false, "verbose mode")

// ToHTML in comment.go assigns a (possibly blank) ID to each heading
let html_h = regexp::must_compile("<h3 id=\"[^\"]*\">")

const HTML_ENDH = "</h3>\n"

function is_go_file(fi: fs::FileInfo) -> boolean {
    return strings::has_suffix(fi.name(), ".go") and not strings::has_suffix(fi.name(), "_test.go")
}

function append_headings(mutable list: [string], comment: string) -> [string] {
    let mutable buf = strings::Builder {}
    doc::to_html(&buf, comment, nil)
    {
        let mutable s = buf.string()
        while s != "" {
            let loc = html_h.find_string_index(s)
            if loc.length() == 0 {
                break
            }
            let mutable inner: string = ""
            (inner, s, _) = strings::cut(s[loc[1]..], HTML_ENDH)
            list = list.appending(inner)
        }
    }
    return list
}

function main() {
    flag::parse()
    let fset = token::new_file_set()
    let mutable nheadings = 0
    let err = filepath::walk_dir(*root, function(path: string, info: fs::DirEntry, mutable err: Error) -> Error {
        if not info.is_dir() {
            return nil
        }
        let mutable pkgs: {string: &ast::Package} = nil
        (pkgs, err) = parser::parse_dir(fset, path, is_go_file, parser::PARSE_COMMENTS)
        if err != nil {
            if *verbose {
                fmt::fprintln(os::stderr, err)
            }
            return nil
        }
        for pkg in pkgs.values() {
            let d = doc::new(pkg, path, doc::mode(0))
            let mutable list = append_headings(nil, d.doc)
            for (_, d) in d.consts {
                list = append_headings(list, d.doc)
            }
            for (_, d) in d.types {
                list = append_headings(list, d.doc)
            }
            for (_, d) in d.vars {
                list = append_headings(list, d.doc)
            }
            for (_, d) in d.funcs {
                list = append_headings(list, d.doc)
            }
            if list.length() > 0 {
                fmt::printf("%s (package %s)\n", path, pkg.name)
                for h in list {
                    fmt::printf("\t%s\n", h)
                }
                nheadings += list.length()
            }
        }
        return nil
    })
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    fmt::println(nheadings, "headings found")
}
