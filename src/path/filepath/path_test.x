// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/filepath/path_test.go
module filepath_test

import errors
import fmt
import internal.testenv
import io.fs
import os
import path.filepath
import reflect
import runtime
import slices
import strings
import syscall
import testing

export struct PathTest {
    path: string,
    result: string,
}

let cleantests: [PathTest] = [
    PathTest { path: "abc", result: "abc" }, PathTest { path: "abc/def", result: "abc/def" },
    PathTest { path: "a/b/c", result: "a/b/c" }, PathTest { path: ".", result: "." },
    PathTest { path: "..", result: ".." }, PathTest { path: "../..", result: "../.." },
    PathTest { path: "../../abc", result: "../../abc" },
    PathTest { path: "/abc", result: "/abc" }, PathTest { path: "/", result: "/" },
    PathTest { path: "", result: "." }, PathTest { path: "abc/", result: "abc" },
    PathTest { path: "abc/def/", result: "abc/def" },
    PathTest { path: "a/b/c/", result: "a/b/c" }, PathTest { path: "./", result: "." },
    PathTest { path: "../", result: ".." }, PathTest { path: "../../", result: "../.." },
    PathTest { path: "/abc/", result: "/abc" },
    PathTest { path: "abc//def//ghi", result: "abc/def/ghi" },
    PathTest { path: "abc//", result: "abc" },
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
    PathTest { path: "/../abc", result: "/abc" },
    PathTest { path: "a/../b:/../../c", result: "../c" },
    PathTest { path: "abc/./../def", result: "def" },
    PathTest { path: "abc//./../def", result: "def" },
    PathTest { path: "abc/../../././../def", result: "../../def" }
]

let nonwincleantests: [PathTest] = [PathTest { path: "//abc", result: "/abc" }, PathTest { path: "///abc", result: "/abc" }, PathTest { path: "//abc//", result: "/abc" }]

let wincleantests: [PathTest] = [
    PathTest { path: "c:", result: "c:." }, PathTest { path: "c:\\", result: "c:\\" },
    PathTest { path: "c:\\abc", result: "c:\\abc" },
    PathTest { path: "c:abc\\..\\..\\.\\.\\..\\def", result: "c:..\\..\\def" },
    PathTest { path: "c:\\abc\\def\\..\\..", result: "c:\\" },
    PathTest { path: "c:\\..\\abc", result: "c:\\abc" },
    PathTest { path: "c:..\\abc", result: "c:..\\abc" },
    PathTest { path: "c:\\b:\\..\\..\\..\\d", result: "c:\\d" },
    PathTest { path: "\\", result: "\\" }, PathTest { path: "/", result: "\\" },
    PathTest { path: "\\\\i\\..\\c$", result: "\\c$" },
    PathTest { path: "\\\\i\\..\\i\\c$", result: "\\i\\c$" },
    PathTest { path: "\\\\i\\..\\I\\c$", result: "\\I\\c$" },
    PathTest { path: "\\\\..\\..\\a", result: "\\a" },
    PathTest { path: "//../../a", result: "\\a" },
    PathTest { path: "\\\\host\\share\\foo\\..\\bar", result: "\\\\host\\share\\bar" },
    PathTest { path: "//host/share/foo/../baz", result: "\\\\host\\share\\baz" },
    PathTest { path: "\\\\host\\share\\foo\\..\\..\\..\\..\\bar", result: "\\\\host\\share\\bar" },
    PathTest { path: "\\\\?\\UNC\\host\\share\\foo\\..\\..\\..\\..\\bar", result: "\\\\?\\UNC\\host\\share\\bar" },
    PathTest { path: "\\??\\UNC\\host\\share\\foo\\..\\..\\..\\..\\bar", result: "\\??\\UNC\\host\\share\\bar" },
    PathTest { path: "\\\\.\\C:\\a\\..\\..\\..\\..\\bar", result: "\\\\.\\C:\\bar" },
    PathTest { path: "\\\\.\\C:\\\\\\\\a", result: "\\\\.\\C:\\a" },
    PathTest { path: "\\\\a\\b\\..\\c", result: "\\\\a\\b\\c" },
    PathTest { path: "\\\\a\\b", result: "\\\\a\\b" },
    PathTest { path: ".\\c:", result: ".\\c:" },
    PathTest { path: ".\\c:\\foo", result: ".\\c:\\foo" },
    PathTest { path: ".\\c:foo", result: ".\\c:foo" },
    PathTest { path: "//abc", result: "\\\\abc" },
    PathTest { path: "///abc", result: "\\\\\\abc" },
    PathTest { path: "//abc//", result: "\\\\abc\\\\" },
    PathTest { path: "\\\\?\\C:\\", result: "\\\\?\\C:\\" },
    PathTest { path: "\\\\?\\C:\\a", result: "\\\\?\\C:\\a" },
    PathTest { path: "a/../c:", result: ".\\c:" },
    PathTest { path: "a\\..\\c:", result: ".\\c:" },
    PathTest { path: "a/../c:/a", result: ".\\c:\\a" },
    PathTest { path: "a/../../c:", result: "..\\c:" },
    PathTest { path: "foo:bar", result: "foo:bar" },
    PathTest { path: "/a/../??/a", result: "\\.\\??\\a" }
]

export function test_clean(mutable t: &testing::T) {
    let mutable tests = cleantests
    if runtime::GOOS == "windows" {
        for i in 0..<tests.length() {
            tests[i].result = filepath::from_slash(tests[i].result)
        }
        tests = tests.extend(wincleantests)
    } else {
        tests = tests.extend(nonwincleantests)
    }
    for test in tests {
        {
            let s = filepath::clean(test.path)
            if s != test.result {
                t.common.errorf("Clean(%q) = %q, want %q", test.path, s, test.result)
            }
        }
        {
            let s = filepath::clean(test.result)
            if s != test.result {
                t.common.errorf("Clean(%q) = %q, want %q", test.result, s, test.result)
            }
        }
    }
    if testing::short() {
        t.common.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.log("skipping AllocsPerRun checks; GOMAXPROCS>1")
        return
    }
    for test in tests {
        let allocs = testing::allocs_per_run(100, function() {
            filepath::clean(test.result)
        })
        if allocs > 0 {
            t.common.errorf("Clean(%q): %v allocs, want zero", test.result, allocs)
        }
    }
}

export struct IsLocalTest {
    path: string,
    is_local: boolean,
}

let islocaltests: [IsLocalTest] = [
    IsLocalTest { path: "", is_local: false }, IsLocalTest { path: ".", is_local: true },
    IsLocalTest { path: "..", is_local: false }, IsLocalTest { path: "../a", is_local: false },
    IsLocalTest { path: "/", is_local: false }, IsLocalTest { path: "/a", is_local: false },
    IsLocalTest { path: "/a/../..", is_local: false },
    IsLocalTest { path: "a", is_local: true }, IsLocalTest { path: "a/../a", is_local: true },
    IsLocalTest { path: "a/", is_local: true }, IsLocalTest { path: "a/.", is_local: true },
    IsLocalTest { path: "a/./b/./c", is_local: true },
    IsLocalTest { path: "a/../b:/../../c", is_local: false }
]

let winislocaltests: [IsLocalTest] = [
    IsLocalTest { path: "NUL", is_local: false }, IsLocalTest { path: "nul", is_local: false },
    IsLocalTest { path: "nul ", is_local: false },
    IsLocalTest { path: "nul.", is_local: false },
    IsLocalTest { path: "a/nul:", is_local: false },
    IsLocalTest { path: "a/nul : a", is_local: false },
    IsLocalTest { path: "com0", is_local: true },
    IsLocalTest { path: "com1", is_local: false },
    IsLocalTest { path: "com2", is_local: false },
    IsLocalTest { path: "com3", is_local: false },
    IsLocalTest { path: "com4", is_local: false },
    IsLocalTest { path: "com5", is_local: false },
    IsLocalTest { path: "com6", is_local: false },
    IsLocalTest { path: "com7", is_local: false },
    IsLocalTest { path: "com8", is_local: false },
    IsLocalTest { path: "com9", is_local: false },
    IsLocalTest { path: "com¹", is_local: false },
    IsLocalTest { path: "com²", is_local: false },
    IsLocalTest { path: "com³", is_local: false },
    IsLocalTest { path: "com¹ : a", is_local: false },
    IsLocalTest { path: "cOm1", is_local: false },
    IsLocalTest { path: "lpt1", is_local: false },
    IsLocalTest { path: "LPT1", is_local: false },
    IsLocalTest { path: "lpt³", is_local: false },
    IsLocalTest { path: "./nul", is_local: false },
    IsLocalTest { path: "\\", is_local: false }, IsLocalTest { path: "\\a", is_local: false },
    IsLocalTest { path: "C:", is_local: false },
    IsLocalTest { path: "C:\\a", is_local: false },
    IsLocalTest { path: "..\\a", is_local: false },
    IsLocalTest { path: "a/../c:", is_local: false },
    IsLocalTest { path: "CONIN$", is_local: false },
    IsLocalTest { path: "conin$", is_local: false },
    IsLocalTest { path: "CONOUT$", is_local: false },
    IsLocalTest { path: "conout$", is_local: false },
    IsLocalTest { path: "dollar$", is_local: true }
]

let plan9islocaltests: [IsLocalTest] = [IsLocalTest { path: "#a", is_local: false }]

export function test_is_local(mutable t: &testing::T) {
    let mutable tests = islocaltests
    if runtime::GOOS == "windows" {
        tests = tests.extend(winislocaltests)
    }
    if runtime::GOOS == "plan9" {
        tests = tests.extend(plan9islocaltests)
    }
    for test in tests {
        {
            let got = filepath::is_local(test.path)
            if got != test.is_local {
                t.common.errorf("IsLocal(%q) = %v, want %v", test.path, got, test.is_local)
            }
        }
    }
}

export struct LocalizeTest {
    path: string,
    want: string,
}

let localizetests: [LocalizeTest] = [
    LocalizeTest { path: "", want: "" }, LocalizeTest { path: ".", want: "." },
    LocalizeTest { path: "..", want: "" }, LocalizeTest { path: "a/..", want: "" },
    LocalizeTest { path: "/", want: "" }, LocalizeTest { path: "/a", want: "" },
    LocalizeTest { path: "a\xffb", want: "" }, LocalizeTest { path: "a/", want: "" },
    LocalizeTest { path: "a/./b", want: "" }, LocalizeTest { path: "\x00", want: "" },
    LocalizeTest { path: "a", want: "a" }, LocalizeTest { path: "a/b/c", want: "a/b/c" }
]

let plan9localizetests: [LocalizeTest] = [LocalizeTest { path: "#a", want: "" }, LocalizeTest { path: "a\\b:c", want: "a\\b:c" }]

let unixlocalizetests: [LocalizeTest] = [LocalizeTest { path: "#a", want: "#a" }, LocalizeTest { path: "a\\b:c", want: "a\\b:c" }]

let winlocalizetests: [LocalizeTest] = [
    LocalizeTest { path: "#a", want: "#a" }, LocalizeTest { path: "c:", want: "" },
    LocalizeTest { path: "a\\b", want: "" }, LocalizeTest { path: "a:b", want: "" },
    LocalizeTest { path: "a/b:c", want: "" }, LocalizeTest { path: "NUL", want: "" },
    LocalizeTest { path: "a/NUL", want: "" }, LocalizeTest { path: "./com1", want: "" },
    LocalizeTest { path: "a/nul/b", want: "" }
]

export function test_localize(mutable t: &testing::T) {
    let mutable tests = localizetests
    when runtime::GOOS is {
        "plan9" => {
            tests = tests.extend(plan9localizetests)
        }
        "windows" => {
            tests = tests.extend(winlocalizetests)
            for i in 0..<tests.length() {
                tests[i].want = filepath::from_slash(tests[i].want)
            }
        }
        _ => {
            tests = tests.extend(unixlocalizetests)
        }
    }
    for test in tests {
        let (got, err) = filepath::localize(test.path)
        let mutable want_err = "<nil>"
        if test.want == "" {
            want_err = "error"
        }
        if got != test.want or (err == nil) != (test.want != "") {
            t.common.errorf("IsLocal(%q) = %q, %v want %q, %v", test.path, got, err, test.want, want_err)
        }
    }
}

const SEP = filepath::SEPARATOR

let slashtests: [PathTest] = [PathTest { path: "", result: "" }, PathTest { path: "/", result: SEP as string }, PathTest { path: "/a/b", result: [SEP, 'a', SEP, 'b'] as string }, PathTest { path: "a//b", result: ['a', SEP, SEP, 'b'] as string }]

export function test_from_and_to_slash(mutable t: &testing::T) {
    for test in slashtests {
        {
            let s = filepath::from_slash(test.path)
            if s != test.result {
                t.common.errorf("FromSlash(%q) = %q, want %q", test.path, s, test.result)
            }
        }
        {
            let s = filepath::to_slash(test.result)
            if s != test.path {
                t.common.errorf("ToSlash(%q) = %q, want %q", test.result, s, test.path)
            }
        }
    }
}

export struct SplitListTest {
    list: string,
    result: [string],
}

const LSEP = filepath::LIST_SEPARATOR

let splitlisttests: [SplitListTest] = [SplitListTest { list: "", result: [] }, SplitListTest { list: ['a', LSEP, 'b'] as string, result: ["a", "b"] }, SplitListTest { list: [LSEP, 'a', LSEP, 'b'] as string, result: ["", "a", "b"] }]

let winsplitlisttests: [SplitListTest] = [
    SplitListTest { list: "\"a\"", result: ["a"] },
    SplitListTest { list: "\";\"", result: [";"] },
    SplitListTest { list: "\"a;b\"", result: ["a;b"] },
    SplitListTest { list: "\";\";", result: [";", ""] },
    SplitListTest { list: ";\";\"", result: ["", ";"] },
    SplitListTest { list: "a\";\"b", result: ["a;b"] },
    SplitListTest { list: "a; \"\"b", result: ["a", " b"] },
    SplitListTest { list: "\"a;b", result: ["a;b"] },
    SplitListTest { list: "\"\"a;b", result: ["a", "b"] },
    SplitListTest { list: "\"\"\"a;b", result: ["a;b"] },
    SplitListTest { list: "\"\"\"\"a;b", result: ["a", "b"] },
    SplitListTest { list: "a\";b", result: ["a;b"] },
    SplitListTest { list: "a;b\";c", result: ["a", "b;c"] },
    SplitListTest { list: "\"a\";b\";c", result: ["a", "b;c"] }
]

export function test_split_list(mutable t: &testing::T) {
    let mutable tests = splitlisttests
    if runtime::GOOS == "windows" {
        tests = tests.extend(winsplitlisttests)
    }
    for test in tests {
        {
            let l = filepath::split_list(test.list)
            if not slices::equal(l, test.result) {
                t.common.errorf("SplitList(%#q) = %#q, want %#q", test.list, l, test.result)
            }
        }
    }
}

export struct SplitTest {
    path: string,
    dir: string,
    file: string,
}

let unixsplittests: [SplitTest] = [
    SplitTest { path: "a/b", dir: "a/", file: "b" },
    SplitTest { path: "a/b/", dir: "a/b/", file: "" },
    SplitTest { path: "a/", dir: "a/", file: "" }, SplitTest { path: "a", dir: "", file: "a" },
    SplitTest { path: "/", dir: "/", file: "" }
]

let winsplittests: [SplitTest] = [
    SplitTest { path: "c:", dir: "c:", file: "" },
    SplitTest { path: "c:/", dir: "c:/", file: "" },
    SplitTest { path: "c:/foo", dir: "c:/", file: "foo" },
    SplitTest { path: "c:/foo/bar", dir: "c:/foo/", file: "bar" },
    SplitTest { path: "//host/share", dir: "//host/share", file: "" },
    SplitTest { path: "//host/share/", dir: "//host/share/", file: "" },
    SplitTest { path: "//host/share/foo", dir: "//host/share/", file: "foo" },
    SplitTest { path: "\\\\host\\share", dir: "\\\\host\\share", file: "" },
    SplitTest { path: "\\\\host\\share\\", dir: "\\\\host\\share\\", file: "" },
    SplitTest { path: "\\\\host\\share\\foo", dir: "\\\\host\\share\\", file: "foo" }
]

export function test_split(mutable t: &testing::T) {
    let mutable splittests: [SplitTest] = nil
    splittests = unixsplittests
    if runtime::GOOS == "windows" {
        splittests = splittests.extend(winsplittests)
    }
    for test in splittests {
        {
            let (d, f) = filepath::split(test.path)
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

let mutable jointests: [JoinTest] = [
    JoinTest { elem: [], path: "" }, JoinTest { elem: [""], path: "" },
    JoinTest { elem: ["/"], path: "/" }, JoinTest { elem: ["a"], path: "a" },
    JoinTest { elem: ["a", "b"], path: "a/b" }, JoinTest { elem: ["a", ""], path: "a" },
    JoinTest { elem: ["", "b"], path: "b" }, JoinTest { elem: ["/", "a"], path: "/a" },
    JoinTest { elem: ["/", "a/b"], path: "/a/b" }, JoinTest { elem: ["/", ""], path: "/" },
    JoinTest { elem: ["/a", "b"], path: "/a/b" }, JoinTest { elem: ["a", "/b"], path: "a/b" },
    JoinTest { elem: ["/a", "/b"], path: "/a/b" }, JoinTest { elem: ["a/", "b"], path: "a/b" },
    JoinTest { elem: ["a/", ""], path: "a" }, JoinTest { elem: ["", ""], path: "" },
    JoinTest { elem: ["/", "a", "b"], path: "/a/b" }
]

let nonwinjointests: [JoinTest] = [JoinTest { elem: ["//", "a"], path: "/a" }]

let winjointests: [JoinTest] = [
    JoinTest { elem: ["directory", "file"], path: "directory\\file" },
    JoinTest { elem: ["C:\\Windows\\", "System32"], path: "C:\\Windows\\System32" },
    JoinTest { elem: ["C:\\Windows\\", ""], path: "C:\\Windows" },
    JoinTest { elem: ["C:\\", "Windows"], path: "C:\\Windows" },
    JoinTest { elem: ["C:", "a"], path: "C:a" },
    JoinTest { elem: ["C:", "a\\b"], path: "C:a\\b" },
    JoinTest { elem: ["C:", "a", "b"], path: "C:a\\b" },
    JoinTest { elem: ["C:", "", "b"], path: "C:b" },
    JoinTest { elem: ["C:", "", "", "b"], path: "C:b" },
    JoinTest { elem: ["C:", ""], path: "C:." }, JoinTest { elem: ["C:", "", ""], path: "C:." },
    JoinTest { elem: ["C:", "\\a"], path: "C:\\a" },
    JoinTest { elem: ["C:", "", "\\a"], path: "C:\\a" },
    JoinTest { elem: ["C:.", "a"], path: "C:a" },
    JoinTest { elem: ["C:a", "b"], path: "C:a\\b" },
    JoinTest { elem: ["C:a", "b", "d"], path: "C:a\\b\\d" },
    JoinTest { elem: ["\\\\host\\share", "foo"], path: "\\\\host\\share\\foo" },
    JoinTest { elem: ["\\\\host\\share\\foo"], path: "\\\\host\\share\\foo" },
    JoinTest { elem: ["//host/share", "foo/bar"], path: "\\\\host\\share\\foo\\bar" },
    JoinTest { elem: ["\\"], path: "\\" }, JoinTest { elem: ["\\", ""], path: "\\" },
    JoinTest { elem: ["\\", "a"], path: "\\a" },
    JoinTest { elem: ["\\\\", "a"], path: "\\\\a" },
    JoinTest { elem: ["\\", "a", "b"], path: "\\a\\b" },
    JoinTest { elem: ["\\\\", "a", "b"], path: "\\\\a\\b" },
    JoinTest { elem: ["\\", "\\\\a\\b", "c"], path: "\\a\\b\\c" },
    JoinTest { elem: ["\\\\a", "b", "c"], path: "\\\\a\\b\\c" },
    JoinTest { elem: ["\\\\a\\", "b", "c"], path: "\\\\a\\b\\c" },
    JoinTest { elem: ["//", "a"], path: "\\\\a" },
    JoinTest { elem: ["a:\\b\\c", "x\\..\\y:\\..\\..\\z"], path: "a:\\b\\z" },
    JoinTest { elem: ["\\", "??\\a"], path: "\\.\\??\\a" }
]

export function test_join(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        jointests = jointests.extend(winjointests)
    } else {
        jointests = jointests.extend(nonwinjointests)
    }
    for test in jointests {
        let expected = filepath::from_slash(test.path)
        {
            let p = filepath::join(test.elem...)
            if p != expected {
                t.common.errorf("join(%q) = %q, want %q", test.elem, p, expected)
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
            let x = filepath::ext(test.path)
            if x != test.ext {
                t.common.errorf("Ext(%q) = %q, want %q", test.path, x, test.ext)
            }
        }
    }
}

export struct Node {
    name: string,
    entries: [&Node],
    mark: integer,
}

let mutable tree = &Node { name: "testdata", entries: [&Node { "a", nil, 0 }, &Node { "b", [], 0 }, &Node { "c", nil, 0 }, &Node { "d", [&Node { "x", nil, 0 }, &Node { "y", [], 0 }, &Node { "z", [&Node { "u", nil, 0 }, &Node { "v", nil, 0 }], 0 }], 0 }], mark: 0 }

function walk_tree(n: &Node, path: string, f: (string, &Node) -> unit) {
    f(path, n)
    for e in n.entries {
        walk_tree(e, filepath::join(path, e.name), f)
    }
}

function make_tree(mutable t: &testing::T) {
    walk_tree(tree, tree.name, function(path: string, n: &Node) {
        if n.entries == nil {
            let (mutable fd, err) = os::create(path)
            if err != nil {
                t.common.errorf("makeTree: %v", err)
                return
            }
            fd.close()
        } else {
            os::mkdir(path, 0o770)
        }
    })
}

function mark_tree(n: &Node) {
    walk_tree(n, "", function(path: string, mutable n: &Node) {
        n.mark += 1
    })
}

function check_marks(mutable t: &testing::T, report: boolean) {
    walk_tree(tree, tree.name, function(path: string, mutable n: &Node) {
        if n.mark != 1 and report {
            t.common.errorf("node %s mark = %d; expected 1", path, n.mark)
        }
        n.mark = 0
    })
}

// Assumes that each node name is unique. Good enough for a test.
// If clear is true, any incoming error is cleared before return. The errors
// are always accumulated, though.
function mark(d: fs::DirEntry, err: Error, mutable errors: &[Error], clear: boolean) -> Error {
    let name = d.name()
    walk_tree(tree, tree.name, function(path: string, mutable n: &Node) {
        if n.name == name {
            n.mark += 1
        }
    })
    if err != nil {
        *errors = (*errors).appending(err)
        if clear {
            return nil
        }
        return err
    }
    return nil
}

// temp_dir_canonical returns a temporary directory for the test to use, ensuring
// that the returned path does not contain symlinks.
function temp_dir_canonical(mutable t: &testing::T) -> string {
    let dir = t.common.temp_dir()
    let (cdir, err) = filepath::eval_symlinks(dir)
    if err != nil {
        t.common.errorf("tempDirCanonical: %v", err)
    }
    return cdir
}

export function test_walk(t: &testing::T) {
    let walk = function(root: string, fn: fs::WalkDirFunc) -> Error {
        return filepath::walk(root, function(path: string, info: fs::FileInfo, err: Error) -> Error {
            return fn(path, fs::file_info_to_dir_entry(info), err)
        })
    }
    test_walk_inner(t, walk, 1)
}

export function test_walk_dir(t: &testing::T) {
    test_walk_inner(t, filepath::walk_dir, 2)
}

function test_walk_inner(mutable t: &testing::T, walk: (string, fs::WalkDirFunc) -> Error, err_visit: integer) {
    t.chdir(t.common.temp_dir())
    make_tree(t)
    let mutable errors = ([Error])::with_capacity(10)
    let mutable clear = true
    let mark_fn = function(path: string, d: fs::DirEntry, err: Error) -> Error {
        return mark(d, err, &errors, clear)
    }
    let err = walk(tree.name, mark_fn)
    if err != nil {
        t.common.fatalf("no error expected, found: %s", err)
    }
    if errors.length() != 0 {
        t.common.fatalf("unexpected errors: %s", errors)
    }
    check_marks(t, true)
    errors = errors[0..<0]
    t.run("PermErr", function(mutable t: &testing::T) {
        if runtime::GOOS == "windows" or runtime::GOOS == "wasip1" {
            t.common.skip("skipping on " + runtime::GOOS)
        }
        if os::getuid() == 0 {
            t.common.skip("skipping as root")
        }
        if testing::short() {
            t.common.skip("skipping in short mode")
        }
        os::chmod(filepath::join(tree.name, tree.entries[1].name), 0)
        os::chmod(filepath::join(tree.name, tree.entries[3].name), 0)
        mark_tree(tree.entries[1])
        mark_tree(tree.entries[3])
        tree.entries[1].mark -= err_visit
        tree.entries[3].mark -= err_visit
        let mutable err = walk(tree.name, mark_fn)
        if err != nil {
            t.common.fatalf("expected no error return from Walk, got %s", err)
        }
        if errors.length() != 2 {
            t.common.errorf("expected 2 errors, got %d: %s", errors.length(), errors)
        }
        check_marks(t, true)
        errors = errors[0..<0]
        mark_tree(tree.entries[1])
        mark_tree(tree.entries[3])
        tree.entries[1].mark -= err_visit
        tree.entries[3].mark -= err_visit
        clear = false
        err = walk(tree.name, mark_fn)
        if err == nil {
            t.common.fatalf("expected error return from Walk")
        }
        if errors.length() != 1 {
            t.common.errorf("expected 1 error, got %d: %s", errors.length(), errors)
        }
        check_marks(t, false)
        errors = errors[0..<0]
        os::chmod(filepath::join(tree.name, tree.entries[1].name), 0o770)
        os::chmod(filepath::join(tree.name, tree.entries[3].name), 0o770)
    })
}

function touch(mutable t: &testing::T, name: string) {
    let (mutable f, err) = os::create(name)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_walk_skip_dir_on_file(mutable t: &testing::T) {
    let td = t.common.temp_dir()
    {
        let err = os::mkdir_all(filepath::join(td, "dir"), 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    touch(t, filepath::join(td, "dir/foo1"))
    touch(t, filepath::join(td, "dir/foo2"))
    let mutable saw_foo2 = false
    let walker = function(path: string) -> Error {
        if strings::has_suffix(path, "foo2") {
            saw_foo2 = true
        }
        if strings::has_suffix(path, "foo1") {
            return filepath::skip_dir
        }
        return nil
    }
    let walk_fn = function(path: string, _: fs::FileInfo, _: Error) -> Error {
        return walker(path)
    }
    let walk_dir_fn = function(path: string, _: fs::DirEntry, _: Error) -> Error {
        return walker(path)
    }
    let check = function(mutable t: &testing::T, walk: (string) -> Error, root: string) {
        t.common.helper()
        saw_foo2 = false
        let err = walk(root)
        if err != nil {
            t.common.fatal(err)
        }
        if saw_foo2 {
            t.common.errorf("SkipDir on file foo1 did not block processing of foo2")
        }
    }
    t.run("Walk", function(t: &testing::T) {
        let walk = function(root: string) -> Error {
            return filepath::walk(td, walk_fn)
        }
        check(t, walk, td)
        check(t, walk, filepath::join(td, "dir"))
    })
    t.run("WalkDir", function(t: &testing::T) {
        let walk_dir = function(root: string) -> Error {
            return filepath::walk_dir(td, walk_dir_fn)
        }
        check(t, walk_dir, td)
        check(t, walk_dir, filepath::join(td, "dir"))
    })
}

export function test_walk_skip_all_on_file(mutable t: &testing::T) {
    let td = t.common.temp_dir()
    {
        let err = os::mkdir_all(filepath::join(td, "dir", "subdir"), 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::mkdir_all(filepath::join(td, "dir2"), 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    touch(t, filepath::join(td, "dir", "foo1"))
    touch(t, filepath::join(td, "dir", "foo2"))
    touch(t, filepath::join(td, "dir", "subdir", "foo3"))
    touch(t, filepath::join(td, "dir", "foo4"))
    touch(t, filepath::join(td, "dir2", "bar"))
    touch(t, filepath::join(td, "last"))
    let mutable remaining_were_skipped = true
    let walker = function(path: string) -> Error {
        if strings::has_suffix(path, "foo2") {
            return filepath::skip_all
        }
        if strings::has_suffix(path, "foo3") or strings::has_suffix(path, "foo4") or strings::has_suffix(path, "bar") or strings::has_suffix(path, "last") {
            remaining_were_skipped = false
        }
        return nil
    }
    let walk_fn = function(path: string, _: fs::FileInfo, _: Error) -> Error {
        return walker(path)
    }
    let walk_dir_fn = function(path: string, _: fs::DirEntry, _: Error) -> Error {
        return walker(path)
    }
    let check = function(mutable t: &testing::T, walk: (string) -> Error, root: string) {
        t.common.helper()
        remaining_were_skipped = true
        {
            let err = walk(root)
            if err != nil {
                t.common.fatal(err)
            }
        }
        if not remaining_were_skipped {
            t.common.errorf("SkipAll on file foo2 did not block processing of remaining files and directories")
        }
    }
    t.run("Walk", function(t: &testing::T) {
        let walk = function(_: string) -> Error {
            return filepath::walk(td, walk_fn)
        }
        check(t, walk, td)
        check(t, walk, filepath::join(td, "dir"))
    })
    t.run("WalkDir", function(t: &testing::T) {
        let walk_dir = function(_: string) -> Error {
            return filepath::walk_dir(td, walk_dir_fn)
        }
        check(t, walk_dir, td)
        check(t, walk_dir, filepath::join(td, "dir"))
    })
}

export function test_walk_file_error(mutable t: &testing::T) {
    let td = t.common.temp_dir()
    touch(t, filepath::join(td, "foo"))
    touch(t, filepath::join(td, "bar"))
    let dir = filepath::join(td, "dir")
    {
        let err = os::mkdir_all(filepath::join(td, "dir"), 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    touch(t, filepath::join(dir, "baz"))
    touch(t, filepath::join(dir, "stat-error"))
    defer function() {
        *filepath::lstat_p = os::lstat
    }()
    let stat_err = errors::new("some stat error")
    *filepath::lstat_p = function(path: string) -> (fs::FileInfo, Error) {
        if strings::has_suffix(path, "stat-error") {
            return (nil, stat_err)
        }
        return os::lstat(path)
    }
    let mutable got = ({string: Error})::new()
    let err = filepath::walk(td, function(path: string, fi: fs::FileInfo, err: Error) -> Error {
        let (rel, _) = filepath::rel(td, path)
        got[filepath::to_slash(rel)] = err
        return nil
    })
    if err != nil {
        t.common.errorf("Walk error: %v", err)
    }
    let want = { ".": nil, "foo": nil, "bar": nil, "dir": nil, "dir/baz": nil, "dir/stat-error": stat_err }
    if not reflect::deep_equal(got, want) {
        t.common.errorf("Walked %#v; want %#v", got, want)
    }
}

export function test_walk_symlink_root(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let td = t.common.temp_dir()
    let dir = filepath::join(td, "dir")
    {
        let err = os::mkdir_all(filepath::join(td, "dir"), 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    touch(t, filepath::join(dir, "foo"))
    let link = filepath::join(td, "link")
    {
        let err = os::symlink("dir", link)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let abslink = filepath::join(td, "abslink")
    {
        let err = os::symlink(dir, abslink)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let linklink = filepath::join(td, "linklink")
    {
        let err = os::symlink("link", linklink)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for tt in [struct { desc: string, root: string, want: [string], buggy_goos: [string] } { desc: "no slash", root: link, want: [link] }, struct { desc: string, root: string, want: [string], buggy_goos: [string] } { desc: "slash", root: link + (filepath::SEPARATOR as string), want: [link, filepath::join(link, "foo")] }, struct { desc: string, root: string, want: [string], buggy_goos: [string] } { desc: "abs no slash", root: abslink, want: [abslink] }, struct { desc: string, root: string, want: [string], buggy_goos: [string] } { desc: "abs with slash", root: abslink + (filepath::SEPARATOR as string), want: [abslink, filepath::join(abslink, "foo")] }, struct { desc: string, root: string, want: [string], buggy_goos: [string] } { desc: "double link no slash", root: linklink, want: [linklink] }, struct { desc: string, root: string, want: [string], buggy_goos: [string] } {
        desc: "double link with slash",
        root: linklink + (filepath::SEPARATOR as string),
        want: [linklink, filepath::join(linklink, "foo")],
        buggy_goos: ["darwin", "ios"],
    }] {
        t.run(tt.desc, function(mutable t: &testing::T) {
            let mutable walked: [string] = nil
            let err = filepath::walk(tt.root, function(path: string, info: fs::FileInfo, err: Error) -> Error {
                if err != nil {
                    return err
                }
                t.common.logf("%#q: %v", path, info.mode())
                walked = walked.appending(filepath::clean(path))
                return nil
            })
            if err != nil {
                t.common.fatal(err)
            }
            if not slices::equal(walked, tt.want) {
                t.common.logf("Walk(%#q) visited %#q; want %#q", tt.root, walked, tt.want)
                if slices::contains(tt.buggy_goos, runtime::GOOS) {
                    t.common.logf("(ignoring known bug on %v)", runtime::GOOS)
                } else {
                    t.common.fail()
                }
            }
        })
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

let winbasetests: [PathTest] = [
    PathTest { path: "c:\\", result: "\\" }, PathTest { path: "c:.", result: "." },
    PathTest { path: "c:\\a\\b", result: "b" }, PathTest { path: "c:a\\b", result: "b" },
    PathTest { path: "c:a\\b\\c", result: "c" },
    PathTest { path: "\\\\host\\share\\", result: "\\" },
    PathTest { path: "\\\\host\\share\\a", result: "a" },
    PathTest { path: "\\\\host\\share\\a\\b", result: "b" }
]

export function test_base(mutable t: &testing::T) {
    let mutable tests = basetests
    if runtime::GOOS == "windows" {
        for i in 0..<tests.length() {
            tests[i].result = filepath::clean(tests[i].result)
        }
        tests = tests.extend(winbasetests)
    }
    for test in tests {
        {
            let s = filepath::base(test.path)
            if s != test.result {
                t.common.errorf("Base(%q) = %q, want %q", test.path, s, test.result)
            }
        }
    }
}

let dirtests: [PathTest] = [
    PathTest { path: "", result: "." }, PathTest { path: ".", result: "." },
    PathTest { path: "/.", result: "/" }, PathTest { path: "/", result: "/" },
    PathTest { path: "/foo", result: "/" }, PathTest { path: "x/", result: "x" },
    PathTest { path: "abc", result: "." }, PathTest { path: "abc/def", result: "abc" },
    PathTest { path: "a/b/.x", result: "a/b" }, PathTest { path: "a/b/c.", result: "a/b" },
    PathTest { path: "a/b/c.x", result: "a/b" }
]

let nonwindirtests: [PathTest] = [PathTest { path: "////", result: "/" }]

let windirtests: [PathTest] = [
    PathTest { path: "c:\\", result: "c:\\" }, PathTest { path: "c:.", result: "c:." },
    PathTest { path: "c:\\a\\b", result: "c:\\a" }, PathTest { path: "c:a\\b", result: "c:a" },
    PathTest { path: "c:a\\b\\c", result: "c:a\\b" },
    PathTest { path: "\\\\host\\share", result: "\\\\host\\share" },
    PathTest { path: "\\\\host\\share\\", result: "\\\\host\\share\\" },
    PathTest { path: "\\\\host\\share\\a", result: "\\\\host\\share\\" },
    PathTest { path: "\\\\host\\share\\a\\b", result: "\\\\host\\share\\a" },
    PathTest { path: "\\\\\\\\", result: "\\\\\\\\" }
]

export function test_dir(mutable t: &testing::T) {
    let mutable tests = dirtests
    if runtime::GOOS == "windows" {
        for i in 0..<tests.length() {
            tests[i].result = filepath::clean(tests[i].result)
        }
        tests = tests.extend(windirtests)
    } else {
        tests = tests.extend(nonwindirtests)
    }
    for test in tests {
        {
            let s = filepath::dir(test.path)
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

let isabstests: [IsAbsTest] = [
    IsAbsTest { path: "", is_abs: false }, IsAbsTest { path: "/", is_abs: true },
    IsAbsTest { path: "/usr/bin/gcc", is_abs: true }, IsAbsTest { path: "..", is_abs: false },
    IsAbsTest { path: "/a/../bb", is_abs: true }, IsAbsTest { path: ".", is_abs: false },
    IsAbsTest { path: "./", is_abs: false }, IsAbsTest { path: "lala", is_abs: false }
]

let winisabstests: [IsAbsTest] = [
    IsAbsTest { path: "C:\\", is_abs: true }, IsAbsTest { path: "c\\", is_abs: false },
    IsAbsTest { path: "c::", is_abs: false }, IsAbsTest { path: "c:", is_abs: false },
    IsAbsTest { path: "/", is_abs: false }, IsAbsTest { path: "\\", is_abs: false },
    IsAbsTest { path: "\\Windows", is_abs: false },
    IsAbsTest { path: "c:a\\b", is_abs: false }, IsAbsTest { path: "c:\\a\\b", is_abs: true },
    IsAbsTest { path: "c:/a/b", is_abs: true },
    IsAbsTest { path: "\\\\host\\share", is_abs: true },
    IsAbsTest { path: "\\\\host\\share\\", is_abs: true },
    IsAbsTest { path: "\\\\host\\share\\foo", is_abs: true },
    IsAbsTest { path: "//host/share/foo/bar", is_abs: true },
    IsAbsTest { path: "\\\\..\\..\\a", is_abs: false },
    IsAbsTest { path: "//../../a", is_abs: false },
    IsAbsTest { path: "\\\\i\\..\\c$", is_abs: false },
    IsAbsTest { path: "//?/../x", is_abs: false },
    IsAbsTest { path: "//./../x", is_abs: false },
    IsAbsTest { path: "\\\\?\\a\\b\\c", is_abs: true },
    IsAbsTest { path: "\\??\\a\\b\\c", is_abs: true }
]

export function test_is_abs(mutable t: &testing::T) {
    let mutable tests: [IsAbsTest] = nil
    if runtime::GOOS == "windows" {
        tests = tests.extend(winisabstests)
        for test in isabstests {
            tests = tests.appending(IsAbsTest { path: test.path, is_abs: false })
        }
        for test in isabstests {
            tests = tests.appending(IsAbsTest { path: "c:" + test.path, is_abs: test.is_abs })
        }
    } else {
        tests = isabstests
    }
    for test in tests {
        {
            let r = filepath::is_abs(test.path)
            if r != test.is_abs {
                t.common.errorf("IsAbs(%q) = %v, want %v", test.path, r, test.is_abs)
            }
        }
    }
}

export struct EvalSymlinksTest {
    path: string,
    dest: string,
}

export let eval_symlinks_test_dirs: [EvalSymlinksTest] = [
    EvalSymlinksTest { path: "test", dest: "" },
    EvalSymlinksTest { path: "test/dir", dest: "" },
    EvalSymlinksTest { path: "test/dir/link3", dest: "../../" },
    EvalSymlinksTest { path: "test/link1", dest: "../test" },
    EvalSymlinksTest { path: "test/link2", dest: "dir" },
    EvalSymlinksTest { path: "test/linkabs", dest: "/" },
    EvalSymlinksTest { path: "test/link4", dest: "../test2" },
    EvalSymlinksTest { path: "test2", dest: "test/dir" },
    EvalSymlinksTest { path: "src", dest: "" },
    EvalSymlinksTest { path: "src/pool", dest: "" },
    EvalSymlinksTest { path: "src/pool/test", dest: "" },
    EvalSymlinksTest { path: "src/versions", dest: "" },
    EvalSymlinksTest { path: "src/versions/current", dest: "../../version" },
    EvalSymlinksTest { path: "src/versions/v1", dest: "" },
    EvalSymlinksTest { path: "src/versions/v1/modules", dest: "" },
    EvalSymlinksTest { path: "src/versions/v1/modules/test", dest: "../../../pool/test" },
    EvalSymlinksTest { path: "version", dest: "src/versions/v1" }
]

export let eval_symlinks_tests: [EvalSymlinksTest] = [
    EvalSymlinksTest { path: "test", dest: "test" },
    EvalSymlinksTest { path: "test/dir", dest: "test/dir" },
    EvalSymlinksTest { path: "test/dir/../..", dest: "." },
    EvalSymlinksTest { path: "test/link1", dest: "test" },
    EvalSymlinksTest { path: "test/link2", dest: "test/dir" },
    EvalSymlinksTest { path: "test/link1/dir", dest: "test/dir" },
    EvalSymlinksTest { path: "test/link2/..", dest: "test" },
    EvalSymlinksTest { path: "test/dir/link3", dest: "." },
    EvalSymlinksTest { path: "test/link2/link3/test", dest: "test" },
    EvalSymlinksTest { path: "test/linkabs", dest: "/" },
    EvalSymlinksTest { path: "test/link4/..", dest: "test" },
    EvalSymlinksTest { path: "src/versions/current/modules/test", dest: "src/pool/test" }
]

// simple_join builds a file name from the directory and path.
// It does not use Join because we don't want ".." to be evaluated.
function simple_join(dir: string, path: string) -> string {
    return dir + (filepath::SEPARATOR as string) + path
}

function test_eval_symlinks_inner(mutable t: &testing::T, path: string, want: string) {
    let (have, err) = filepath::eval_symlinks(path)
    if err != nil {
        t.common.errorf("EvalSymlinks(%q) error: %v", path, err)
        return
    }
    if filepath::clean(have) != filepath::clean(want) {
        t.common.errorf("EvalSymlinks(%q) returns %q, want %q", path, have, want)
    }
}

function test_eval_symlinks_after_chdir(mutable t: &testing::T, wd: string, path: string, want: string) {
    t.chdir(wd)
    let (have, err) = filepath::eval_symlinks(path)
    if err != nil {
        t.common.errorf("EvalSymlinks(%q) in %q directory error: %v", path, wd, err)
        return
    }
    if filepath::clean(have) != filepath::clean(want) {
        t.common.errorf("EvalSymlinks(%q) in %q directory returns %q, want %q", path, wd, have, want)
    }
}

export function test_eval_symlinks(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let mutable tmp_dir = t.common.temp_dir()
    let mutable err: Error = nil
    (tmp_dir, err) = filepath::eval_symlinks(tmp_dir)
    if err != nil {
        t.common.fatal("eval symlink for tmp dir:", err)
    }
    for d in eval_symlinks_test_dirs {
        let mutable err: Error = nil
        let path = simple_join(tmp_dir, d.path)
        if d.dest == "" {
            err = os::mkdir(path, 0o755)
        } else {
            err = os::symlink(d.dest, path)
        }
        if err != nil {
            t.common.fatal(err)
        }
    }
    for test in eval_symlinks_tests {
        let path = simple_join(tmp_dir, test.path)
        let mutable dest = simple_join(tmp_dir, test.dest)
        if filepath::is_abs(test.dest) or os::is_path_separator(test.dest[0]) {
            dest = test.dest
        }
        test_eval_symlinks_inner(t, path, dest)
        test_eval_symlinks_after_chdir(t, path, ".", ".")
        if runtime::GOOS == "windows" {
            let vol_dot = filepath::volume_name(tmp_dir) + "."
            test_eval_symlinks_after_chdir(t, path, vol_dot, vol_dot)
        }
        let mutable dotdot_path = simple_join("..", test.dest)
        if filepath::is_abs(test.dest) or os::is_path_separator(test.dest[0]) {
            dotdot_path = test.dest
        }
        test_eval_symlinks_after_chdir(t, simple_join(tmp_dir, "test"), simple_join("..", test.path), dotdot_path)
        test_eval_symlinks_after_chdir(t, tmp_dir, test.path, test.dest)
    }
}

export function test_eval_symlinks_is_not_exist(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.chdir(t.common.temp_dir())
    let (_, mutable err) = filepath::eval_symlinks("notexist")
    if not os::is_not_exist(err) {
        t.common.errorf("expected the file is not found, got %v\n", err)
    }
    err = os::symlink("notexist", "link")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove("link")
    (_, err) = filepath::eval_symlinks("link")
    if not os::is_not_exist(err) {
        t.common.errorf("expected the file is not found, got %v\n", err)
    }
}

export function test_issue13582(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmp_dir = t.common.temp_dir()
    let dir = filepath::join(tmp_dir, "dir")
    let mutable err = os::mkdir(dir, 0o755)
    if err != nil {
        t.common.fatal(err)
    }
    let link_to_dir = filepath::join(tmp_dir, "link_to_dir")
    err = os::symlink(dir, link_to_dir)
    if err != nil {
        t.common.fatal(err)
    }
    let file = filepath::join(link_to_dir, "file")
    err = os::write_file(file, nil, 0o644)
    if err != nil {
        t.common.fatal(err)
    }
    let link1 = filepath::join(link_to_dir, "link1")
    err = os::symlink(file, link1)
    if err != nil {
        t.common.fatal(err)
    }
    let link2 = filepath::join(link_to_dir, "link2")
    err = os::symlink(link1, link2)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable real_tmp_dir: string = ""
    (real_tmp_dir, err) = filepath::eval_symlinks(tmp_dir)
    if err != nil {
        t.common.fatal(err)
    }
    let real_dir = filepath::join(real_tmp_dir, "dir")
    let real_file = filepath::join(real_dir, "file")
    let tests: [struct { path: string, want: string }] = [
        struct { path: string, want: string } { path: dir, want: real_dir },
        struct { path: string, want: string } { path: link_to_dir, want: real_dir },
        struct { path: string, want: string } { path: file, want: real_file },
        struct { path: string, want: string } { path: link1, want: real_file },
        struct { path: string, want: string } { path: link2, want: real_file }
    ]
    for (i, test) in tests {
        let (have, err) = filepath::eval_symlinks(test.path)
        if err != nil {
            t.common.fatal(err)
        }
        if have != test.want {
            t.common.errorf("test#%d: EvalSymlinks(%q) returns %q, want %q", i, test.path, have, test.want)
        }
    }
}

// Issue 57905.
export function test_relative_symlink_to_absolute(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmp_dir = t.common.temp_dir()
    t.chdir(tmp_dir)
    {
        let err = os::symlink(tmp_dir, "link")
        if err != nil {
            t.common.fatal(err)
        }
    }
    t.common.logf("os.Symlink(%q, \"link\")", tmp_dir)
    let (p, mutable err) = filepath::eval_symlinks("link")
    if err != nil {
        t.common.fatalf("EvalSymlinks(\"link\"): %v", err)
    }
    let mutable want: string = ""
    (want, err) = filepath::eval_symlinks(tmp_dir)
    if err != nil {
        t.common.fatalf("EvalSymlinks(%q): %v", tmp_dir, err)
    }
    if p != want {
        t.common.errorf("EvalSymlinks(\"link\") = %q; want %q", p, want)
    }
    t.common.logf("EvalSymlinks(\"link\") = %q", p)
}

// Test directories relative to temporary directory.
// The tests are run in absTestDirs[0].
let abs_test_dirs = ["a", "a/b", "a/b/c"]

// Test paths relative to temporary directory. $ expands to the directory.
// The tests are run in absTestDirs[0].
// We create absTestDirs first.
let abs_tests = [
    ".", "b", "b/", "../a", "../a/b", "../a/b/./c/../../.././a", "../a/b/./c/../../.././a/",
    "$", "$/.", "$/a/../a/b", "$/a/b/c/../../.././a", "$/a/b/c/../../.././a/"
]

export function test_abs(mutable t: &testing::T) {
    let root = t.common.temp_dir()
    t.chdir(root)
    for dir in abs_test_dirs {
        let err = os::mkdir(dir, 0o777)
        if err != nil {
            t.common.fatal("Mkdir failed: ", err)
        }
    }
    let mutable tests = abs_tests
    if runtime::GOOS == "windows" {
        let vol = filepath::volume_name(root)
        let mutable extra: [string] = nil
        for path in abs_tests {
            if strings::contains(path, "$") {
                continue
            }
            path = vol + path
            extra = extra.appending(path)
        }
        tests = slices::clip(tests).extend(extra)
    }
    let err = os::chdir(abs_test_dirs[0])
    if err != nil {
        t.common.fatal("chdir failed: ", err)
    }
    for path in tests {
        path = strings::replace_all(path, "$", root)
        let (info, mutable err) = os::stat(path)
        if err != nil {
            t.common.errorf("%s: %s", path, err)
            continue
        }
        let mutable abspath: string = ""
        (abspath, err) = filepath::abs(path)
        if err != nil {
            t.common.errorf("Abs(%q) error: %v", path, err)
            continue
        }
        let mutable absinfo: os::FileInfo = nil
        (absinfo, err) = os::stat(abspath)
        if err != nil or not os::same_file(absinfo, info) {
            t.common.errorf("Abs(%q)=%q, not the same file", path, abspath)
        }
        if not filepath::is_abs(abspath) {
            t.common.errorf("Abs(%q)=%q, not an absolute path", path, abspath)
        }
        if filepath::is_abs(abspath) and abspath != filepath::clean(abspath) {
            t.common.errorf("Abs(%q)=%q, isn't clean", path, abspath)
        }
    }
}

// Empty path needs to be special-cased on Windows. See golang.org/issue/24441.
// We test it separately from all other absTests because the empty string is not
// a valid path, so it can't be used with os.Stat.
export function test_abs_empty_string(mutable t: &testing::T) {
    let root = t.common.temp_dir()
    t.chdir(root)
    let (info, mutable err) = os::stat(root)
    if err != nil {
        t.common.fatalf("%s: %s", root, err)
    }
    let mutable abspath: string = ""
    (abspath, err) = filepath::abs("")
    if err != nil {
        t.common.fatalf("Abs(\"\") error: %v", err)
    }
    let mutable absinfo: os::FileInfo = nil
    (absinfo, err) = os::stat(abspath)
    if err != nil or not os::same_file(absinfo, info) {
        t.common.errorf("Abs(\"\")=%q, not the same file", abspath)
    }
    if not filepath::is_abs(abspath) {
        t.common.errorf("Abs(\"\")=%q, not an absolute path", abspath)
    }
    if filepath::is_abs(abspath) and abspath != filepath::clean(abspath) {
        t.common.errorf("Abs(\"\")=%q, isn't clean", abspath)
    }
}

export struct RelTests {
    root: string,
    path: string,
    want: string,
}

let reltests: [RelTests] = [
    RelTests { root: "a/b", path: "a/b", want: "." },
    RelTests { root: "a/b/.", path: "a/b", want: "." },
    RelTests { root: "a/b", path: "a/b/.", want: "." },
    RelTests { root: "./a/b", path: "a/b", want: "." },
    RelTests { root: "a/b", path: "./a/b", want: "." },
    RelTests { root: "ab/cd", path: "ab/cde", want: "../cde" },
    RelTests { root: "ab/cd", path: "ab/c", want: "../c" },
    RelTests { root: "a/b", path: "a/b/c/d", want: "c/d" },
    RelTests { root: "a/b", path: "a/b/../c", want: "../c" },
    RelTests { root: "a/b/../c", path: "a/b", want: "../b" },
    RelTests { root: "a/b/c", path: "a/c/d", want: "../../c/d" },
    RelTests { root: "a/b", path: "c/d", want: "../../c/d" },
    RelTests { root: "a/b/c/d", path: "a/b", want: "../.." },
    RelTests { root: "a/b/c/d", path: "a/b/", want: "../.." },
    RelTests { root: "a/b/c/d/", path: "a/b", want: "../.." },
    RelTests { root: "a/b/c/d/", path: "a/b/", want: "../.." },
    RelTests { root: "../../a/b", path: "../../a/b/c/d", want: "c/d" },
    RelTests { root: "/a/b", path: "/a/b", want: "." },
    RelTests { root: "/a/b/.", path: "/a/b", want: "." },
    RelTests { root: "/a/b", path: "/a/b/.", want: "." },
    RelTests { root: "/ab/cd", path: "/ab/cde", want: "../cde" },
    RelTests { root: "/ab/cd", path: "/ab/c", want: "../c" },
    RelTests { root: "/a/b", path: "/a/b/c/d", want: "c/d" },
    RelTests { root: "/a/b", path: "/a/b/../c", want: "../c" },
    RelTests { root: "/a/b/../c", path: "/a/b", want: "../b" },
    RelTests { root: "/a/b/c", path: "/a/c/d", want: "../../c/d" },
    RelTests { root: "/a/b", path: "/c/d", want: "../../c/d" },
    RelTests { root: "/a/b/c/d", path: "/a/b", want: "../.." },
    RelTests { root: "/a/b/c/d", path: "/a/b/", want: "../.." },
    RelTests { root: "/a/b/c/d/", path: "/a/b", want: "../.." },
    RelTests { root: "/a/b/c/d/", path: "/a/b/", want: "../.." },
    RelTests { root: "/../../a/b", path: "/../../a/b/c/d", want: "c/d" },
    RelTests { root: ".", path: "a/b", want: "a/b" },
    RelTests { root: ".", path: "..", want: ".." },
    RelTests { root: "", path: "../../.", want: "../.." },
    RelTests { root: "..", path: ".", want: "err" },
    RelTests { root: "..", path: "a", want: "err" },
    RelTests { root: "../..", path: "..", want: "err" },
    RelTests { root: "a", path: "/a", want: "err" },
    RelTests { root: "/a", path: "a", want: "err" }
]

let winreltests: [RelTests] = [
    RelTests { root: "C:a\\b\\c", path: "C:a/b/d", want: "..\\d" },
    RelTests { root: "C:\\", path: "D:\\", want: "err" },
    RelTests { root: "C:", path: "D:", want: "err" },
    RelTests { root: "C:\\Projects", path: "c:\\projects\\src", want: "src" },
    RelTests { root: "C:\\Projects", path: "c:\\projects", want: "." },
    RelTests { root: "C:\\Projects\\a\\..", path: "c:\\projects", want: "." },
    RelTests { root: "\\\\host\\share", path: "\\\\host\\share\\file.txt", want: "file.txt" }
]

export function test_rel(mutable t: &testing::T) {
    let mutable tests = ([RelTests])::with_length(0).extend(reltests)
    if runtime::GOOS == "windows" {
        for i in 0..<tests.length() {
            tests[i].want = filepath::from_slash(tests[i].want)
        }
        tests = tests.extend(winreltests)
    }
    for test in tests {
        let (got, err) = filepath::rel(test.root, test.path)
        if test.want == "err" {
            if err == nil {
                t.common.errorf("Rel(%q, %q)=%q, want error", test.root, test.path, got)
            }
            continue
        }
        if err != nil {
            t.common.errorf("Rel(%q, %q): want %q, got error: %s", test.root, test.path, test.want, err)
        }
        if got != test.want {
            t.common.errorf("Rel(%q, %q)=%q, want %q", test.root, test.path, got, test.want)
        }
    }
}

export struct VolumeNameTest {
    path: string,
    vol: string,
}

let volumenametests: [VolumeNameTest] = [
    VolumeNameTest { path: "c:/foo/bar", vol: "c:" }, VolumeNameTest { path: "c:", vol: "c:" },
    VolumeNameTest { path: "c:\\", vol: "c:" }, VolumeNameTest { path: "2:", vol: "2:" },
    VolumeNameTest { path: "", vol: "" },
    VolumeNameTest { path: "\\\\\\host", vol: "\\\\\\host" },
    VolumeNameTest { path: "\\\\\\host\\", vol: "\\\\\\host" },
    VolumeNameTest { path: "\\\\\\host\\share", vol: "\\\\\\host" },
    VolumeNameTest { path: "\\\\\\host\\\\share", vol: "\\\\\\host" },
    VolumeNameTest { path: "\\\\host", vol: "\\\\host" },
    VolumeNameTest { path: "//host", vol: "\\\\host" },
    VolumeNameTest { path: "\\\\host\\", vol: "\\\\host\\" },
    VolumeNameTest { path: "//host/", vol: "\\\\host\\" },
    VolumeNameTest { path: "\\\\host\\share", vol: "\\\\host\\share" },
    VolumeNameTest { path: "//host/share", vol: "\\\\host\\share" },
    VolumeNameTest { path: "\\\\host\\share\\", vol: "\\\\host\\share" },
    VolumeNameTest { path: "//host/share/", vol: "\\\\host\\share" },
    VolumeNameTest { path: "\\\\host\\share\\foo", vol: "\\\\host\\share" },
    VolumeNameTest { path: "//host/share/foo", vol: "\\\\host\\share" },
    VolumeNameTest { path: "\\\\host\\share\\\\foo\\\\\\bar\\\\\\\\baz", vol: "\\\\host\\share" },
    VolumeNameTest { path: "//host/share//foo///bar////baz", vol: "\\\\host\\share" },
    VolumeNameTest { path: "\\\\host\\share\\foo\\..\\bar", vol: "\\\\host\\share" },
    VolumeNameTest { path: "//host/share/foo/../bar", vol: "\\\\host\\share" },
    VolumeNameTest { path: "\\\\..\\..\\a", vol: "" },
    VolumeNameTest { path: "//../../a", vol: "" },
    VolumeNameTest { path: "\\\\i\\..\\c$", vol: "" },
    VolumeNameTest { path: "//./UNC/../share", vol: "" },
    VolumeNameTest { path: "//?/../x", vol: "" }, VolumeNameTest { path: "//./../x", vol: "" },
    VolumeNameTest { path: "//.../share", vol: "\\\\...\\share" },
    VolumeNameTest { path: "//host/...", vol: "\\\\host\\..." },
    VolumeNameTest { path: "//?/..x", vol: "\\\\?\\..x" },
    VolumeNameTest { path: "//.", vol: "\\\\." },
    VolumeNameTest { path: "//./", vol: "\\\\.\\" },
    VolumeNameTest { path: "//./NUL", vol: "\\\\.\\NUL" },
    VolumeNameTest { path: "//?", vol: "\\\\?" },
    VolumeNameTest { path: "//?/", vol: "\\\\?\\" },
    VolumeNameTest { path: "//?/NUL", vol: "\\\\?\\NUL" },
    VolumeNameTest { path: "/??", vol: "\\??" },
    VolumeNameTest { path: "/??/", vol: "\\??\\" },
    VolumeNameTest { path: "/??/NUL", vol: "\\??\\NUL" },
    VolumeNameTest { path: "//./a/b", vol: "\\\\.\\a" },
    VolumeNameTest { path: "//./C:", vol: "\\\\.\\C:" },
    VolumeNameTest { path: "//./C:/", vol: "\\\\.\\C:" },
    VolumeNameTest { path: "//./C:/a/b/c", vol: "\\\\.\\C:" },
    VolumeNameTest { path: "//./UNC/host/share/a/b/c", vol: "\\\\.\\UNC\\host\\share" },
    VolumeNameTest { path: "//?/UNC/host/share/a/b/c", vol: "\\\\?\\UNC\\host\\share" },
    VolumeNameTest { path: "/??/UNC/host/share/a/b/c", vol: "\\??\\UNC\\host\\share" },
    VolumeNameTest { path: "//./UNC/host", vol: "\\\\.\\UNC\\host" },
    VolumeNameTest { path: "//./UNC/host\\", vol: "\\\\.\\UNC\\host\\" },
    VolumeNameTest { path: "//./UNC", vol: "\\\\.\\UNC" },
    VolumeNameTest { path: "//./UNC/", vol: "\\\\.\\UNC\\" },
    VolumeNameTest { path: "\\\\?\\x", vol: "\\\\?\\x" },
    VolumeNameTest { path: "\\??\\x", vol: "\\??\\x" }
]

export function test_volume_name(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        return
    }
    for v in volumenametests {
        {
            let vol = filepath::volume_name(v.path)
            if vol != v.vol {
                t.common.errorf("VolumeName(%q)=%q, want %q", v.path, vol, v.vol)
            }
        }
    }
}

export function test_drive_letter_in_eval_symlinks(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        return
    }
    let (wd, _) = os::getwd()
    if wd.length() < 3 {
        t.common.errorf("Current directory path %q is too short", wd)
    }
    let lp = strings::to_lower(wd)
    let up = strings::to_upper(wd)
    let (flp, mutable err) = filepath::eval_symlinks(lp)
    if err != nil {
        t.common.fatalf("EvalSymlinks(%q) failed: %q", lp, err)
    }
    let mutable fup: string = ""
    (fup, err) = filepath::eval_symlinks(up)
    if err != nil {
        t.common.fatalf("EvalSymlinks(%q) failed: %q", up, err)
    }
    if flp != fup {
        t.common.errorf("Results of EvalSymlinks do not match: %q and %q", flp, fup)
    }
}

export function test_bug3486(mutable t: &testing::T) {
    if runtime::GOOS == "ios" {
        t.common.skipf("skipping on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    let root = filepath::join(testenv::goroot(t), "src", "unicode")
    let utf16 = filepath::join(root, "utf16")
    let utf8 = filepath::join(root, "utf8")
    let mutable seen_utf16 = false
    let mutable seen_utf8 = false
    let err = filepath::walk(root, function(pth: string, info: fs::FileInfo, err: Error) -> Error {
        if err != nil {
            t.common.fatal(err)
        }
        when pth is {
            utf16 => {
                seen_utf16 = true
                return filepath::skip_dir
            }
            utf8 => {
                if not seen_utf16 {
                    t.common.fatal("filepath.Walk out of order - utf8 before utf16")
                }
                seen_utf8 = true
            }
        }
        return nil
    })
    if err != nil {
        t.common.fatal(err)
    }
    if not seen_utf8 {
        t.common.fatalf("%q not seen", utf8)
    }
}

function test_walk_symlink_inner(mutable t: &testing::T, mklink: (string, string) -> Error) {
    let tmpdir = t.common.temp_dir()
    t.chdir(tmpdir)
    let mutable err = mklink(tmpdir, "link")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable visited: [string] = nil
    err = filepath::walk(tmpdir, function(path: string, info: fs::FileInfo, mutable err: Error) -> Error {
        if err != nil {
            t.common.fatal(err)
        }
        let mutable rel: string = ""
        (rel, err) = filepath::rel(tmpdir, path)
        if err != nil {
            t.common.fatal(err)
        }
        visited = visited.appending(rel)
        return nil
    })
    if err != nil {
        t.common.fatal(err)
    }
    slices::sort(visited)
    let want = [".", "link"]
    if fmt::sprintf("%q", visited) != fmt::sprintf("%q", want) {
        t.common.errorf("unexpected paths visited %q, want %q", visited, want)
    }
}

export function test_walk_symlink(t: &testing::T) {
    testenv::must_have_symlink(t)
    test_walk_symlink_inner(t, os::symlink)
}

export function test_issue29372(mutable t: &testing::T) {
    let tmp_dir = t.common.temp_dir()
    let path = filepath::join(tmp_dir, "file.txt")
    let mutable err = os::write_file(path, nil, 0o644)
    if err != nil {
        t.common.fatal(err)
    }
    let path_separator = filepath::SEPARATOR as string
    let tests = [
        path + strings::repeat(path_separator, 1), path + strings::repeat(path_separator, 2),
        path + strings::repeat(path_separator, 1) + ".",
        path + strings::repeat(path_separator, 2) + ".",
        path + strings::repeat(path_separator, 1) + "..",
        path + strings::repeat(path_separator, 2) + ".."
    ]
    for (i, test) in tests {
        (_, err) = filepath::eval_symlinks(test)
        if err != syscall::ENOTDIR {
            t.common.fatalf("test#%d: want %q, got %q", i, syscall::ENOTDIR, err)
        }
    }
}

// Issue 30520 part 1.
export function test_eval_symlinks_above_root(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let tmp_dir = t.common.temp_dir()
    let (eval_tmp_dir, err) = filepath::eval_symlinks(tmp_dir)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = os::mkdir(filepath::join(eval_tmp_dir, "a"), 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::symlink(filepath::join(eval_tmp_dir, "a"), filepath::join(eval_tmp_dir, "b"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(eval_tmp_dir, "a", "file"), nil, 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let vol = filepath::volume_name(eval_tmp_dir)
    let c = strings::count(eval_tmp_dir[vol.length()..], os::PATH_SEPARATOR as string)
    let mutable dd: [string] = nil
    {
        let mutable i = 0
        while i < c + 2 {
            dd = dd.appending("..")
            i += 1
        }
    }
    let want_suffix = strings::join(["a", "file"], os::PATH_SEPARATOR as string)
    for i in [c, c + 1, c + 2] {
        let check = strings::join([
            eval_tmp_dir, strings::join(dd[..<i], os::PATH_SEPARATOR as string),
            eval_tmp_dir[vol.length() + 1..], "b", "file"
        ], os::PATH_SEPARATOR as string)
        let (resolved, err) = filepath::eval_symlinks(check)
        when {
            runtime::GOOS == "darwin" and errors::is(err, fs::err_not_exist) => {
                testenv::skip_flaky(t, 37910)
            }
            err != nil => {
                t.common.errorf("EvalSymlinks(%q) failed: %v", check, err)
            }
            not strings::has_suffix(resolved, want_suffix) => {
                t.common.errorf("EvalSymlinks(%q) = %q does not end with %q", check, resolved, want_suffix)
            }
            _ => {
                t.common.logf("EvalSymlinks(%q) = %q", check, resolved)
            }
        }
    }
}

// Issue 30520 part 2.
export function test_eval_symlinks_above_root_chdir(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.chdir(t.common.temp_dir())
    let mutable subdir = filepath::join("a", "b")
    {
        let err = os::mkdir_all(subdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::symlink(subdir, "c")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(subdir, "file"), nil, 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    subdir = filepath::join("d", "e", "f")
    {
        let err = os::mkdir_all(subdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::chdir(subdir)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let check = filepath::join("..", "..", "..", "c", "file")
    let want_suffix = filepath::join("a", "b", "file")
    {
        let (resolved, err) = filepath::eval_symlinks(check)
        if err != nil {
            t.common.errorf("EvalSymlinks(%q) failed: %v", check, err)
        } else if not strings::has_suffix(resolved, want_suffix) {
            t.common.errorf("EvalSymlinks(%q) = %q does not end with %q", check, resolved, want_suffix)
        } else {
            t.common.logf("EvalSymlinks(%q) = %q", check, resolved)
        }
    }
}

export function test_issue51617(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    for sub in ["a", filepath::join("a", "bad"), filepath::join("a", "next")] {
        {
            let err = os::mkdir(filepath::join(dir, sub), 0o755)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let bad = filepath::join(dir, "a", "bad")
    {
        let err = os::chmod(bad, 0)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer os::chmod(bad, 0o700)
    let mutable saw: [string] = nil
    let err = filepath::walk_dir(dir, function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if err != nil {
            return filepath::skip_dir
        }
        if d.is_dir() {
            let (rel, err) = filepath::rel(dir, path)
            if err != nil {
                t.common.fatal(err)
            }
            saw = saw.appending(rel)
        }
        return nil
    })
    if err != nil {
        t.common.fatal(err)
    }
    let want = [".", "a", filepath::join("a", "bad"), filepath::join("a", "next")]
    if not slices::equal(saw, want) {
        t.common.errorf("got directories %v, want %v", saw, want)
    }
}

export function test_escaping(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    t.chdir(t.common.temp_dir())
    for p in [filepath::join(dir, "x")] {
        if not filepath::is_local(p) {
            continue
        }
        let (mutable f, mutable err) = os::create(p)
        if err != nil {
            f.close()
        }
        let mutable ents: [os::DirEntry] = nil
        (ents, err) = os::read_dir(dir)
        if err != nil {
            t.common.fatal(err)
        }
        for e in ents {
            t.common.fatalf("found: %v", e.name())
        }
    }
}

export function test_eval_symlinks_too_many_links(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let dir = filepath::join(t.common.temp_dir(), "dir")
    let mutable err = os::symlink(dir, dir)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = filepath::eval_symlinks(dir)
    if err == nil {
        t.common.fatal("expected error, got nil")
    }
}

export function benchmark_is_local(mutable b: &testing::B) {
    let mutable tests = islocaltests
    if runtime::GOOS == "windows" {
        tests = tests.extend(winislocaltests)
    }
    if runtime::GOOS == "plan9" {
        tests = tests.extend(plan9islocaltests)
    }
    while b.loop() {
        for test in tests {
            filepath::is_local(test.path)
        }
    }
}
