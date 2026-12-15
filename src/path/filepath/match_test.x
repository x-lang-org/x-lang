// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/path/filepath/match_test.x
module filepath_test

import fmt
import internal.testenv
import os
import path.filepath as .
import runtime
import slices
import strings
import testing

export struct MatchTest {
    pattern: string,
    s: string,
    match: boolean,
    err: Error,
}

let match_tests: [MatchTest] = [
    MatchTest { pattern: "abc", s: "abc", match: true, err: nil },
    MatchTest { pattern: "*", s: "abc", match: true, err: nil },
    MatchTest { pattern: "*c", s: "abc", match: true, err: nil },
    MatchTest { pattern: "a*", s: "a", match: true, err: nil },
    MatchTest { pattern: "a*", s: "abc", match: true, err: nil },
    MatchTest { pattern: "a*", s: "ab/c", match: false, err: nil },
    MatchTest { pattern: "a*/b", s: "abc/b", match: true, err: nil },
    MatchTest { pattern: "a*/b", s: "a/c/b", match: false, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxe/f", match: true, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxexxx/f", match: true, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxe/xxx/f", match: false, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxexxx/fff", match: false, err: nil },
    MatchTest { pattern: "a*b?c*x", s: "abxbbxdbxebxczzx", match: true, err: nil },
    MatchTest { pattern: "a*b?c*x", s: "abxbbxdbxebxczzy", match: false, err: nil },
    MatchTest { pattern: "ab[c]", s: "abc", match: true, err: nil },
    MatchTest { pattern: "ab[b-d]", s: "abc", match: true, err: nil },
    MatchTest { pattern: "ab[e-g]", s: "abc", match: false, err: nil },
    MatchTest { pattern: "ab[^c]", s: "abc", match: false, err: nil },
    MatchTest { pattern: "ab[^b-d]", s: "abc", match: false, err: nil },
    MatchTest { pattern: "ab[^e-g]", s: "abc", match: true, err: nil },
    MatchTest { pattern: "a\\*b", s: "a*b", match: true, err: nil },
    MatchTest { pattern: "a\\*b", s: "ab", match: false, err: nil },
    MatchTest { pattern: "a?b", s: "a☺b", match: true, err: nil },
    MatchTest { pattern: "a[^a]b", s: "a☺b", match: true, err: nil },
    MatchTest { pattern: "a???b", s: "a☺b", match: false, err: nil },
    MatchTest { pattern: "a[^a][^a][^a]b", s: "a☺b", match: false, err: nil },
    MatchTest { pattern: "[a-ζ]*", s: "α", match: true, err: nil },
    MatchTest { pattern: "*[a-ζ]", s: "A", match: false, err: nil },
    MatchTest { pattern: "a?b", s: "a/b", match: false, err: nil },
    MatchTest { pattern: "a*b", s: "a/b", match: false, err: nil },
    MatchTest { pattern: "[\\]a]", s: "]", match: true, err: nil },
    MatchTest { pattern: "[\\-]", s: "-", match: true, err: nil },
    MatchTest { pattern: "[x\\-]", s: "x", match: true, err: nil },
    MatchTest { pattern: "[x\\-]", s: "-", match: true, err: nil },
    MatchTest { pattern: "[x\\-]", s: "z", match: false, err: nil },
    MatchTest { pattern: "[\\-x]", s: "x", match: true, err: nil },
    MatchTest { pattern: "[\\-x]", s: "-", match: true, err: nil },
    MatchTest { pattern: "[\\-x]", s: "a", match: false, err: nil },
    MatchTest { pattern: "[]a]", s: "]", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-]", s: "-", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[x-]", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[x-]", s: "-", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[x-]", s: "z", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-x]", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-x]", s: "-", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-x]", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "\\", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[a-b-c]", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[^", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[^bc", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a[", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a[", s: "ab", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a[", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a/b[", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "*x", s: "xxx", match: true, err: nil }
]

function errp(e: Error) -> string {
    if e == nil {
        return "<nil>"
    }
    return e.error()
}

export function test_match(mutable t: &testing::T) {
    for tt in match_tests {
        let mutable pattern = tt.pattern
        let mutable s = tt.s
        if runtime::GOOS == "windows" {
            if strings::contains(pattern, "\\") {
                continue
            }
            pattern = clean(pattern)
            s = clean(s)
        }
        let (ok, err) = match(pattern, s)
        if ok != tt.match or err != tt.err {
            t.errorf("Match(%#q, %#q) = %v, %q want %v, %q", pattern, s, ok, errp(err), tt.match, errp(tt.err))
        }
    }
}

export function benchmark_match(mutable b: &testing::B) {
    for tt in match_tests {
        let name = fmt::sprintf("%q %q", tt.pattern, tt.s)
        b.run(name, function(mutable b: &testing::B) {
            b.report_allocs()
            for _ in 0..<b.n {
                (b_sink, err_sink) = match(tt.pattern, tt.s)
            }
        })
    }
}

let mutable b_sink: boolean

let mutable err_sink: Error

let glob_tests: [struct { pattern: string, result: string }] = [struct { pattern: string, result: string } { pattern: "match.go", result: "match.go" }, struct { pattern: string, result: string } { pattern: "mat?h.go", result: "match.go" }, struct { pattern: string, result: string } { pattern: "*", result: "match.go" }, struct { pattern: string, result: string } { pattern: "../*/match.go", result: "../filepath/match.go" }]

export function test_glob(mutable t: &testing::T) {
    for tt in glob_tests {
        let mutable pattern = tt.pattern
        let mutable result = tt.result
        if runtime::GOOS == "windows" {
            pattern = clean(pattern)
            result = clean(result)
        }
        let (matches, err) = glob(pattern)
        if err != nil {
            t.errorf("Glob error for %q: %s", pattern, err)
            continue
        }
        if not slices::contains(matches, result) {
            t.errorf("Glob(%#q) = %#v want %v", pattern, matches, result)
        }
    }
    for pattern in (([string]) { "no_match", "../*/no_match" }) {
        let (matches, err) = glob(pattern)
        if err != nil {
            t.errorf("Glob error for %q: %s", pattern, err)
            continue
        }
        if matches.length() != 0 {
            t.errorf("Glob(%#q) = %#v want []", pattern, matches)
        }
    }
}

export function test_cve202230632(mutable t: &testing::T) {
    let (_, err) = glob("/*" + strings::repeat("/", 10001))
    if err != err_bad_pattern {
        t.fatalf("Glob returned err=%v, want ErrBadPattern", err)
    }
}

export function test_glob_error(mutable t: &testing::T) {
    let bad = ["[]", "nonexist/[]"]
    for pattern in bad {
        {
            let (_, err) = glob(pattern)
            if err != err_bad_pattern {
                t.errorf("Glob(%#q) returned err=%v, want ErrBadPattern", pattern, err)
            }
        }
    }
}

export function test_glob_unc(t: &testing::T) {
    glob("\\\\?\\C:\\*")
}

let glob_symlink_tests: [struct { path: string, dest: string, broken_link: boolean }] = [struct { path: string, dest: string, broken_link: boolean } { path: "test1", dest: "link1", broken_link: false }, struct { path: string, dest: string, broken_link: boolean } { path: "test2", dest: "link2", broken_link: true }]

export function test_glob_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmp_dir = t.temp_dir()
    for tt in glob_symlink_tests {
        let path = join(tmp_dir, tt.path)
        let dest = join(tmp_dir, tt.dest)
        let (mutable f, mutable err) = os::create(path)
        if err != nil {
            t.fatal(err)
        }
        {
            let err = f.close()
            if err != nil {
                t.fatal(err)
            }
        }
        err = os::symlink(path, dest)
        if err != nil {
            t.fatal(err)
        }
        if tt.broken_link {
            os::remove(path)
        }
        let (matches, _re_0_1) = glob(dest)
        err = _re_0_1
        if err != nil {
            t.errorf("GlobSymlink error for %q: %s", dest, err)
        }
        if not slices::contains(matches, dest) {
            t.errorf("Glob(%#q) = %#v want %v", dest, matches, dest)
        }
    }
}

struct GlobTest {
    pattern: string,
    matches: [string],
}

function (test: &GlobTest).build_want(root: string) -> [string] {
    let mutable want = ([string])::with_length(0)
    for m in test.matches {
        want = want.appending(root + from_slash(m))
    }
    slices::sort(want)
    return want
}

function (mutable test: &GlobTest).glob_abs(root: string, root_pattern: string) -> Error {
    let p = from_slash(root_pattern + "\\" + test.pattern)
    let (have, err) = glob(p)
    if err != nil {
        return err
    }
    slices::sort(have)
    let want = test.build_want(root + "\\")
    if slices::equal(want, have) {
        return nil
    }
    return fmt::errorf("Glob(%q) returns %q, but %q expected", p, have, want)
}

function (mutable test: &GlobTest).glob_rel(root: string) -> Error {
    let p = root + from_slash(test.pattern)
    let (have, err) = glob(p)
    if err != nil {
        return err
    }
    slices::sort(have)
    let want = test.build_want(root)
    if slices::equal(want, have) {
        return nil
    }
    let want_with_no_root = test.build_want("")
    if slices::equal(want_with_no_root, have) {
        return nil
    }
    return fmt::errorf("Glob(%q) returns %q, but %q expected", p, have, want)
}

export function test_windows_glob(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skipf("skipping windows specific test")
    }
    let tmp_dir = temp_dir_canonical(t)
    if tmp_dir.length() < 3 {
        t.fatalf("tmpDir path %q is too short", tmp_dir)
    }
    if tmp_dir[1] != ':' {
        t.fatalf("tmpDir path %q must have drive letter in it", tmp_dir)
    }
    let dirs = ["a", "b", "dir/d/bin"]
    let files = ["dir/d/bin/git.exe"]
    for dir in dirs {
        let err = os::mkdir_all(join(tmp_dir, dir), 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    for file in files {
        let err = os::write_file(join(tmp_dir, file), nil, 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let tests: [GlobTest] = [
        GlobTest { pattern: "a", matches: ["a"] }, GlobTest { pattern: "b", matches: ["b"] },
        GlobTest { pattern: "c", matches: ([string])::with_length(0) },
        GlobTest { pattern: "*", matches: ["a", "b", "dir"] },
        GlobTest { pattern: "d*", matches: ["dir"] },
        GlobTest { pattern: "*i*", matches: ["dir"] },
        GlobTest { pattern: "*r", matches: ["dir"] },
        GlobTest { pattern: "?ir", matches: ["dir"] },
        GlobTest { pattern: "?r", matches: ([string])::with_length(0) },
        GlobTest { pattern: "d*/*/bin/git.exe", matches: ["dir/d/bin/git.exe"] }
    ]
    for test in tests {
        let mutable p: string = ""
        {
            let err = test.glob_abs(tmp_dir, tmp_dir)
            if err != nil {
                t.error(err)
            }
        }
        p = tmp_dir
        p = strings::replace(p, ":\\", ":\\*", 1)
        {
            let err = test.glob_abs(tmp_dir, p)
            if err != nil {
                t.error(err)
            }
        }
        p = tmp_dir
        p = strings::replace(p, ":\\", ":", 1)
        p = strings::replace(p, "\\", "*\\", 1)
        p = strings::replace(p, ":", ":\\", 1)
        {
            let err = test.glob_abs(tmp_dir, p)
            if err != nil {
                t.error(err)
            }
        }
    }
    t.chdir(tmp_dir)
    for test in tests {
        let mutable err = test.glob_rel("")
        if err != nil {
            t.error(err)
        }
        err = test.glob_rel(".\\")
        if err != nil {
            t.error(err)
        }
        err = test.glob_rel(tmp_dir[..<2])
        if err != nil {
            t.error(err)
        }
    }
}

export function test_non_windows_glob_escape(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skipf("skipping non-windows specific test")
    }
    let pattern = "\\match.go"
    let want = ["match.go"]
    let (matches, err) = glob(pattern)
    if err != nil {
        t.fatalf("Glob error for %q: %s", pattern, err)
    }
    if not slices::equal(matches, want) {
        t.fatalf("Glob(%#q) = %v want %v", pattern, matches, want)
    }
}
