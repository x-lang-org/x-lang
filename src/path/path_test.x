// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/path_test.go
module path_test

import path
import path as .
import runtime
import testing

export struct PathTest {
    path: string,
    result: string,
}

let cleantests: [PathTest] = [
    PathTest { path: "", result: "." }, PathTest { path: "abc", result: "abc" },
    PathTest { path: "abc/def", result: "abc/def" },
    PathTest { path: "a/b/c", result: "a/b/c" }, PathTest { path: ".", result: "." },
    PathTest { path: "..", result: ".." }, PathTest { path: "../..", result: "../.." },
    PathTest { path: "../../abc", result: "../../abc" },
    PathTest { path: "/abc", result: "/abc" }, PathTest { path: "/", result: "/" },
    PathTest { path: "abc/", result: "abc" }, PathTest { path: "abc/def/", result: "abc/def" },
    PathTest { path: "a/b/c/", result: "a/b/c" }, PathTest { path: "./", result: "." },
    PathTest { path: "../", result: ".." }, PathTest { path: "../../", result: "../.." },
    PathTest { path: "/abc/", result: "/abc" },
    PathTest { path: "abc//def//ghi", result: "abc/def/ghi" },
    PathTest { path: "//abc", result: "/abc" }, PathTest { path: "///abc", result: "/abc" },
    PathTest { path: "//abc//", result: "/abc" }, PathTest { path: "abc//", result: "abc" },
    PathTest { path: "abc/./def", result: "abc/def" },
    PathTest { path: "/./abc/def", result: "/abc/def" },
    PathTest { path: "abc/.", result: "abc" },
    PathTest { path: "abc/def/ghi/../jkl", result: "abc/def/jkl" },
    PathTest { path: "abc/def/../ghi/../jkl", result: "abc/jkl" },
    PathTest { path: "abc/def/..", result: "abc" },
    PathTest { path: "abc/def/../..", result: "." },
    PathTest { path: "/abc/def/../..", result: "/" },
    PathTest { path: "abc/def/../../..", result: ".." },
    PathTest { path: "/abc/def/../../..", result: "/" },
    PathTest { path: "abc/def/../../../ghi/jkl/../../../mno", result: "../../mno" },
    PathTest { path: "abc/./../def", result: "def" },
    PathTest { path: "abc//./../def", result: "def" },
    PathTest { path: "abc/../../././../def", result: "../../def" }
]

export function test_clean(mutable t: &testing::T) {
    for test in cleantests {
        {
            let s = clean(test.path)
            if s != test.result {
                t.common.errorf("Clean(%q) = %q, want %q", test.path, s, test.result)
            }
        }
        {
            let s = clean(test.result)
            if s != test.result {
                t.common.errorf("Clean(%q) = %q, want %q", test.result, s, test.result)
            }
        }
    }
}

export function test_clean_mallocs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.log("skipping AllocsPerRun checks; GOMAXPROCS>1")
        return
    }
    for test in cleantests {
        let allocs = testing::allocs_per_run(100, function() {
            clean(test.result)
        })
        if allocs > 0 {
            t.common.errorf("Clean(%q): %v allocs, want zero", test.result, allocs)
        }
    }
}

export struct SplitTest {
    path: string,
    dir: string,
    file: string,
}

let splittests: [SplitTest] = [
    SplitTest { path: "a/b", dir: "a/", file: "b" },
    SplitTest { path: "a/b/", dir: "a/b/", file: "" },
    SplitTest { path: "a/", dir: "a/", file: "" }, SplitTest { path: "a", dir: "", file: "a" },
    SplitTest { path: "/", dir: "/", file: "" }
]

export function test_split(mutable t: &testing::T) {
    for test in splittests {
        {
            let (d, f) = split(test.path)
            if d != test.dir or f != test.file {
                t.common.errorf("Split(%q) = %q, %q, want %q, %q", test.path, d, f, test.dir, test.file)
            }
        }
    }
}

export struct JoinTest {
    elem: [string],
    path: string,
}

let jointests: [JoinTest] = [
    JoinTest { elem: [], path: "" }, JoinTest { elem: [""], path: "" },
    JoinTest { elem: ["a"], path: "a" }, JoinTest { elem: ["a", "b"], path: "a/b" },
    JoinTest { elem: ["a", ""], path: "a" }, JoinTest { elem: ["", "b"], path: "b" },
    JoinTest { elem: ["/", "a"], path: "/a" }, JoinTest { elem: ["/", ""], path: "/" },
    JoinTest { elem: ["a/", "b"], path: "a/b" }, JoinTest { elem: ["a/", ""], path: "a" },
    JoinTest { elem: ["", ""], path: "" }
]

export function test_join(mutable t: &testing::T) {
    for test in jointests {
        {
            let p = join(test.elem...)
            if p != test.path {
                t.common.errorf("Join(%q) = %q, want %q", test.elem, p, test.path)
            }
        }
    }
}

export struct ExtTest {
    path: string,
    ext: string,
}

let exttests: [ExtTest] = [
    ExtTest { path: "path.go", ext: ".go" }, ExtTest { path: "path.pb.go", ext: ".go" },
    ExtTest { path: "a.dir/b", ext: "" }, ExtTest { path: "a.dir/b.go", ext: ".go" },
    ExtTest { path: "a.dir/", ext: "" }
]

export function test_ext(mutable t: &testing::T) {
    for test in exttests {
        {
            let x = ext(test.path)
            if x != test.ext {
                t.common.errorf("Ext(%q) = %q, want %q", test.path, x, test.ext)
            }
        }
    }
}

let basetests: [PathTest] = [
    PathTest { path: "", result: "." }, PathTest { path: ".", result: "." },
    PathTest { path: "/.", result: "." }, PathTest { path: "/", result: "/" },
    PathTest { path: "////", result: "/" }, PathTest { path: "x/", result: "x" },
    PathTest { path: "abc", result: "abc" }, PathTest { path: "abc/def", result: "def" },
    PathTest { path: "a/b/.x", result: ".x" }, PathTest { path: "a/b/c.", result: "c." },
    PathTest { path: "a/b/c.x", result: "c.x" }
]

export function test_base(mutable t: &testing::T) {
    for test in basetests {
        {
            let s = base(test.path)
            if s != test.result {
                t.common.errorf("Base(%q) = %q, want %q", test.path, s, test.result)
            }
        }
    }
}

let dirtests: [PathTest] = [
    PathTest { path: "", result: "." }, PathTest { path: ".", result: "." },
    PathTest { path: "/.", result: "/" }, PathTest { path: "/", result: "/" },
    PathTest { path: "////", result: "/" }, PathTest { path: "/foo", result: "/" },
    PathTest { path: "x/", result: "x" }, PathTest { path: "abc", result: "." },
    PathTest { path: "abc/def", result: "abc" },
    PathTest { path: "abc////def", result: "abc" }, PathTest { path: "a/b/.x", result: "a/b" },
    PathTest { path: "a/b/c.", result: "a/b" }, PathTest { path: "a/b/c.x", result: "a/b" }
]

export function test_dir(mutable t: &testing::T) {
    for test in dirtests {
        {
            let s = dir(test.path)
            if s != test.result {
                t.common.errorf("Dir(%q) = %q, want %q", test.path, s, test.result)
            }
        }
    }
}

export struct IsAbsTest {
    path: string,
    is_abs: boolean,
}

let is_abs_tests: [IsAbsTest] = [
    IsAbsTest { path: "", is_abs: false }, IsAbsTest { path: "/", is_abs: true },
    IsAbsTest { path: "/usr/bin/gcc", is_abs: true }, IsAbsTest { path: "..", is_abs: false },
    IsAbsTest { path: "/a/../bb", is_abs: true }, IsAbsTest { path: ".", is_abs: false },
    IsAbsTest { path: "./", is_abs: false }, IsAbsTest { path: "lala", is_abs: false }
]

export function test_is_abs(mutable t: &testing::T) {
    for test in is_abs_tests {
        {
            let r = is_abs(test.path)
            if r != test.is_abs {
                t.common.errorf("IsAbs(%q) = %v, want %v", test.path, r, test.is_abs)
            }
        }
    }
}

export function benchmark_join(mutable b: &testing::B) {
    b.report_allocs()
    let mutable parts = ["one", "two", "three", "four"]
    let mutable s = parts[0]
    while b.loop() {
        parts[0] = s
        s = path::join(parts...)
        s = s[..<3]
    }
}
