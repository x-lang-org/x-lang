// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !plan9

// Translated from go1.27.5 src/path/filepath/example_unix_test.go
module filepath_test

import fmt
import path.filepath

export function example_split_list() {
    fmt::println("On Unix:", filepath::split_list("/a/b/c:/usr/bin"))
}

export function example_rel() {
    let paths = ["/a/b/c", "/b/c", "./b/c"]
    let base = "/a"
    fmt::println("On Unix:")
    for p in paths {
        let (rel, err) = filepath::rel(base, p)
        fmt::printf("%q: %q %v\n", p, rel, err)
    }
}

export function example_split() {
    let paths = ["/home/arnie/amelia.jpg", "/mnt/photos/", "rabbit.jpg", "/usr/local//go"]
    fmt::println("On Unix:")
    for p in paths {
        let (dir, file) = filepath::split(p)
        fmt::printf("input: %q\n\tdir: %q\n\tfile: %q\n", p, dir, file)
    }
}

export function example_join() {
    fmt::println("On Unix:")
    fmt::println(filepath::join("a", "b", "c"))
    fmt::println(filepath::join("a", "b/c"))
    fmt::println(filepath::join("a/b", "c"))
    fmt::println(filepath::join("a/b", "/c"))
    fmt::println(filepath::join("a/b", "../../../xyz"))
}

export function example_match() {
    fmt::println("On Unix:")
    fmt::println(filepath::match("/home/catch/*", "/home/catch/foo"))
    fmt::println(filepath::match("/home/catch/*", "/home/catch/foo/bar"))
    fmt::println(filepath::match("/home/?opher", "/home/gopher"))
    fmt::println(filepath::match("/home/\\*", "/home/*"))
}

export function example_base() {
    fmt::println("On Unix:")
    fmt::println(filepath::base("/foo/bar/baz.js"))
    fmt::println(filepath::base("/foo/bar/baz"))
    fmt::println(filepath::base("/foo/bar/baz/"))
    fmt::println(filepath::base("dev.txt"))
    fmt::println(filepath::base("../todo.txt"))
    fmt::println(filepath::base(".."))
    fmt::println(filepath::base("."))
    fmt::println(filepath::base("/"))
    fmt::println(filepath::base(""))
}

export function example_dir() {
    fmt::println("On Unix:")
    fmt::println(filepath::dir("/foo/bar/baz.js"))
    fmt::println(filepath::dir("/foo/bar/baz"))
    fmt::println(filepath::dir("/foo/bar/baz/"))
    fmt::println(filepath::dir("/dirty//path///"))
    fmt::println(filepath::dir("dev.txt"))
    fmt::println(filepath::dir("../todo.txt"))
    fmt::println(filepath::dir(".."))
    fmt::println(filepath::dir("."))
    fmt::println(filepath::dir("/"))
    fmt::println(filepath::dir(""))
}

export function example_is_abs() {
    fmt::println("On Unix:")
    fmt::println(filepath::is_abs("/home/gopher"))
    fmt::println(filepath::is_abs(".bashrc"))
    fmt::println(filepath::is_abs(".."))
    fmt::println(filepath::is_abs("."))
    fmt::println(filepath::is_abs("/"))
    fmt::println(filepath::is_abs(""))
}
