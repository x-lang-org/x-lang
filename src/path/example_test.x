// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/example_test.go
module path_test

import fmt
import path

export function example_base() {
    fmt::println(path::base("/a/b"))
    fmt::println(path::base("/"))
    fmt::println(path::base(""))
}

export function example_clean() {
    let paths = [
        "a/c", "a//c", "a/c/.", "a/c/b/..", "../a/c", "../a/b/../././/c", "/../a/c",
        "/../a/b/../././/c", ""
    ]
    for p in paths {
        fmt::printf("Clean(%q) = %q\n", p, path::clean(p))
    }
}

export function example_dir() {
    fmt::println(path::dir("/a/b/c"))
    fmt::println(path::dir("a/b/c"))
    fmt::println(path::dir("/a/"))
    fmt::println(path::dir("a/"))
    fmt::println(path::dir("/"))
    fmt::println(path::dir(""))
}

export function example_ext() {
    fmt::println(path::ext("/a/b/c/bar.css"))
    fmt::println(path::ext("/"))
    fmt::println(path::ext(""))
}

export function example_is_abs() {
    fmt::println(path::is_abs("/dev/null"))
}

export function example_join() {
    fmt::println(path::join("a", "b", "c"))
    fmt::println(path::join("a", "b/c"))
    fmt::println(path::join("a/b", "c"))
    fmt::println(path::join("a/b", "../../../xyz"))
    fmt::println(path::join("", ""))
    fmt::println(path::join("a", ""))
    fmt::println(path::join("", "a"))
}

export function example_match() {
    fmt::println(path::match("abc", "abc"))
    fmt::println(path::match("a*", "abc"))
    fmt::println(path::match("a*/b", "a/c/b"))
}

export function example_split() {
    let split = function(s: string) {
        let (dir, file) = path::split(s)
        fmt::printf("path.Split(%q) = dir: %q, file: %q\n", s, dir, file)
    }
    split("static/myfile.css")
    split("myfile.css")
    split("")
}
