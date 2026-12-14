// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/syscall/fs_wasip1_test.go
module syscall_test

import syscall
import testing
import unsafe

//go:linkname join_path_tests syscall.joinPathTests
let join_path_tests = ([struct { dir: string, file: string, path: string }; 38]) { struct { dir: string, file: string, path: string } { dir: ".", file: ".", path: "." }, struct { dir: string, file: string, path: string } { dir: "./", file: "./", path: "./" }, struct { dir: string, file: string, path: string } { dir: "././././", file: ".", path: "." }, struct { dir: string, file: string, path: string } { dir: ".", file: "./././", path: "./" }, struct { dir: string, file: string, path: string } { dir: ".", file: "a", path: "a" }, struct { dir: string, file: string, path: string } { dir: ".", file: "a/b", path: "a/b" }, struct { dir: string, file: string, path: string } { dir: ".", file: "..", path: ".." }, struct { dir: string, file: string, path: string } { dir: ".", file: "../", path: "../" }, struct { dir: string, file: string, path: string } { dir: ".", file: "../../", path: "../../" }, struct { dir: string, file: string, path: string } { dir: ".", file: "../..", path: "../.." }, struct { dir: string, file: string, path: string } { dir: ".", file: "../..//..///", path: "../../../" }, struct { dir: string, file: string, path: string } { dir: "/", file: "/", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/", file: "a", path: "/a" }, struct { dir: string, file: string, path: string } { dir: "/", file: "a/b", path: "/a/b" }, struct { dir: string, file: string, path: string } { dir: "/a", file: "b", path: "/a/b" }, struct { dir: string, file: string, path: string } { dir: "/", file: ".", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/", file: "..", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/", file: "../../", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/", file: "/../a/b/c", path: "/a/b/c" }, struct { dir: string, file: string, path: string } { dir: "/", file: "/../a/b/c", path: "/a/b/c" }, struct { dir: string, file: string, path: string } { dir: "/", file: "./hello/world", path: "/hello/world" }, struct { dir: string, file: string, path: string } { dir: "/a", file: "../", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/a/b/c", file: "..", path: "/a/b" }, struct { dir: string, file: string, path: string } { dir: "/a/b/c", file: "..///..///", path: "/a/" }, struct { dir: string, file: string, path: string } { dir: "/a/b/c", file: "..///..///..", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/a/b/c", file: "..///..///..///..", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/a/b/c", file: "..///..///..///..///..", path: "/" }, struct { dir: string, file: string, path: string } { dir: "/a/b/c/", file: "/d/e/f/", path: "/a/b/c/d/e/f/" }, struct { dir: string, file: string, path: string } { dir: "a/b/c/", file: ".", path: "a/b/c" }, struct { dir: string, file: string, path: string } { dir: "a/b/c/", file: "./d", path: "a/b/c/d" }, struct { dir: string, file: string, path: string } { dir: "a/b/c/", file: "./d/", path: "a/b/c/d/" }, struct { dir: string, file: string, path: string } { dir: "a/b/", file: "./c/d/", path: "a/b/c/d/" }, struct { dir: string, file: string, path: string } { dir: "../", file: "..", path: "../.." }, struct { dir: string, file: string, path: string } { dir: "a/b/c/d", file: "e/../..", path: "a/b/c" }, struct { dir: string, file: string, path: string } { dir: "a/b/c/d", file: "./e/../..", path: "a/b/c" }, struct { dir: string, file: string, path: string } { dir: "a/b/c/d", file: "./e/..//../../f/g//", path: "a/b/f/g/" }, struct { dir: string, file: string, path: string } { dir: "../../../", file: "a/../../b/c", path: "../../b/c" }, struct { dir: string, file: string, path: string } { dir: "/a/b/c", file: "/.././/hey!", path: "/a/b/hey!" } }

//go:linkname test_join_path syscall.TestJoinPath
export function test_join_path(mutable t: &testing::T) {
    for test in join_path_tests {
        t.run("", function(mutable t: &testing::T) {
            let path = syscall::join_path(test.dir, test.file)
            if path != test.path {
                t.errorf("join(%q,%q): want=%q got=%q", test.dir, test.file, test.path, path)
            }
        })
    }
}

//go:linkname benchmark_join_path syscall.BenchmarkJoinPath
export function benchmark_join_path(mutable b: &testing::B) {
    for test in join_path_tests {
        b.run("", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    syscall::join_path(test.dir, test.file)
                    i += 1
                }
            }
        })
    }
}

//go:linkname test_random_get_overflow syscall.TestRandomGetOverflow
export function test_random_get_overflow(mutable t: &testing::T) {
    let mutable dummy: byte = 0
    let b = unsafe::slice(&dummy, (1 << 32) as integer)
    {
        let err = syscall::random_get(b)
        if err != syscall::EINVAL {
            t.errorf("syscall.RandomGet succeeds given a slice that is larger than what random_get supports, want %v", syscall::EINVAL)
        }
    }
}
