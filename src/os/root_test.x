// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/root_test.go
module os_test

import bytes
import errors
import flag
import fmt
import internal.testenv
import io
import io.fs
import iter
import net
import os
import path
import path.filepath
import runtime
import slices
import strings
import testing
import time
import unsafe as _

//go:linkname test_maybe_rooted os.testMaybeRooted
// test_maybe_rooted calls f in two subtests,
// one with a Root and one with a nil r.
function test_maybe_rooted(mutable t: &testing::T, f: (&testing::T, &os::Root) -> unit) {
    t.run("NoRoot", function(mutable t: &testing::T) {
        t.chdir(t.temp_dir())
        f(t, nil)
    })
    t.run("InRoot", function(mutable t: &testing::T) {
        t.chdir(t.temp_dir())
        let (mutable r, err) = os::open_root(".")
        if err != nil {
            t.fatal(err)
        }
        defer r.close()
        f(t, r)
    })
}

// makefs creates a test filesystem layout and returns the path to its root.
// Each entry in the slice is a file, directory, or symbolic link to create:
// - "d/": directory d
// - "f": file f with contents f
// - "a => b": symlink a with target b
// The directory containing the filesystem is always named ROOT.
// $ABS is replaced with the absolute path of the directory containing the filesystem.
// Parent directories are automatically created as needed.
// makefs calls t.Skip if the layout contains features not supported by the current GOOS.
function makefs(mutable t: &testing::T, fs: [string]) -> string {
    let root = filepath::join(t.temp_dir(), "ROOT")
    {
        let err = os::mkdir(root, 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    for ent in fs {
        ent = strings::replace_all(ent, "$ABS", root)
        let (base, link, is_link) = strings::cut(ent, " => ")
        if is_link {
            if runtime::GOOS == "wasip1" and path::is_abs(link) {
                t.skip("absolute link targets not supported on " + runtime::GOOS)
            }
            if runtime::GOOS == "plan9" {
                t.skip("symlinks not supported on " + runtime::GOOS)
            }
            ent = base
        }
        {
            let err = os::mkdir_all(path::join(root, path::dir(base)), 0o777)
            if err != nil {
                t.fatal(err)
            }
        }
        if is_link {
            {
                let err = os::symlink(link, path::join(root, base))
                if err != nil {
                    t.fatal(err)
                }
            }
        } else if strings::has_suffix(ent, "/") {
            {
                let err = os::mkdir_all(path::join(root, ent), 0o777)
                if err != nil {
                    t.fatal(err)
                }
            }
        } else {
            {
                let err = os::write_file(path::join(root, ent), ent as [byte], 0o666)
                if err != nil {
                    t.fatal(err)
                }
            }
        }
    }
    return root
}

//go:linkname has_link os.hasLink
// has_link reports whether the test filesystem layout fs
// contains at least a single symlink.
function has_link(fs: [string]) -> boolean {
    for ent in fs {
        let is_link = strings::contains(ent, " => ")
        if is_link {
            return true
        }
    }
    return false
}

// A rootTest is a test case for os.Root.
struct RootTest {
    name: string,
    fs: [string],
    open: string,
    target: string,
    ltarget: string,
    want_error: boolean,
    always_fails: boolean,
}

// RootTest.run sets up the test filesystem layout, os.OpenDirs the root, and calls f.
function (test: &RootTest).run(mutable t: &testing::T, f: (&testing::T, string, &os::Root) -> unit) {
    t.run(test.name, function(mutable t: &testing::T) {
        if has_link(test.fs) {
            testenv::must_have_symlink(t)
        }
        let root = makefs(t, test.fs)
        let (mutable d, err) = os::open_root(root)
        if err != nil {
            t.fatal(err)
        }
        defer d.close()
        let mutable target = test.target
        if test.target != "" {
            target = filepath::join(root, test.target)
        }
        f(t, target, d)
    })
}

//go:linkname err_ends_test os.errEndsTest
// err_ends_test checks the error result of a test,
// verifying that it succeeded or failed as expected.
// It returns true if the test is done due to encountering an expected error.
// false if the test should continue.
function err_ends_test(mutable t: &testing::T, err: Error, want_error: boolean, format: string, args: [any]...) -> boolean {
    t.helper()
    if want_error {
        if err == nil {
            let op = fmt::sprintf(format, args...)
            t.fatalf("%v = nil; want error", op)
        }
        return true
    } else {
        if err != nil {
            let op = fmt::sprintf(format, args...)
            t.fatalf("%v = %v; want success", op, err)
        }
        return false
    }
}

//go:linkname root_test_cases os.rootTestCases
let root_test_cases: [RootTest] = [RootTest { name: "plain path", fs: [], open: "target", target: "target" }, RootTest { name: "path in directory", fs: ["a/b/c/"], open: "a/b/c/target", target: "a/b/c/target" }, RootTest { name: "symlink", fs: ["link => target"], open: "link", target: "target", ltarget: "link" }, RootTest { name: "symlink dotdot slash", fs: ["link => ../"], open: "link", ltarget: "link", want_error: true }, RootTest { name: "symlink ending in slash", fs: ["dir/", "link => dir/"], open: "link/target", target: "dir/target" }, RootTest {
    name: "slash after symlink to file",
    fs: ["link => ../ROOT/target"],
    open: "link/",
    target: "target",
    want_error: true,
}, RootTest {
    name: "slash after symlink to dir",
    fs: ["link => ../ROOT/target", "target/"],
    open: "link/",
    want_error: true,
}, RootTest {
    name: "symlink dotdot dotdot slash",
    fs: ["dir/link => ../../"],
    open: "dir/link",
    ltarget: "dir/link",
    want_error: true,
}, RootTest {
    name: "symlink chain",
    fs: ["link => a/b/c/target", "a/b => e", "a/e => ../f", "f => g/h/i", "g/h/i => ..", "g/c/"],
    open: "link",
    target: "g/c/target",
    ltarget: "link",
}, RootTest { name: "path with dot", fs: ["a/b/"], open: "./a/./b/./target", target: "a/b/target" }, RootTest { name: "path with dotdot", fs: ["a/b/"], open: "a/../a/b/../../a/b/../b/target", target: "a/b/target" }, RootTest { name: "path with dotdot slash", fs: [], open: "../", want_error: true }, RootTest { name: "path with dotdot dotdot slash", fs: ["a/"], open: "a/../../", want_error: true }, RootTest { name: "dotdot no symlink", fs: ["a/"], open: "a/../target", target: "target" }, RootTest {
    name: "dotdot after symlink",
    fs: ["a => b/c", "b/c/"],
    open: "a/../target",
    target: function() -> string {
        if runtime::GOOS == "windows" {
            return "target"
        }
        return "b/target"
    }(),
}, RootTest { name: "dotdot before symlink", fs: ["a => b/c", "b/c/"], open: "b/../a/target", target: "b/c/target" }, RootTest { name: "symlink ends in dot", fs: ["a => b/.", "b/"], open: "a/target", target: "b/target" }, RootTest { name: "directory does not exist", fs: [], open: "a/file", want_error: true, always_fails: true }, RootTest { name: "empty path", fs: [], open: "", want_error: true, always_fails: true }, RootTest { name: "symlink cycle", fs: ["a => a"], open: "a", ltarget: "a", want_error: true, always_fails: true }, RootTest { name: "path escapes", fs: [], open: "../ROOT/target", target: "target", want_error: true }, RootTest { name: "long path escapes", fs: ["a/"], open: "a/../../ROOT/target", target: "target", want_error: true }, RootTest {
    name: "absolute symlink",
    fs: ["link => $ABS/target"],
    open: "link",
    ltarget: "link",
    target: "target",
    want_error: true,
}, RootTest {
    name: "relative symlink",
    fs: ["link => ../ROOT/target"],
    open: "link",
    target: "target",
    ltarget: "link",
    want_error: true,
}, RootTest {
    name: "symlink chain escapes",
    fs: ["link => a/b/c/target", "a/b => e", "a/e => ../../ROOT", "c/"],
    open: "link",
    target: "c/target",
    ltarget: "link",
    want_error: true,
}]

//go:linkname test_root_open_file os.TestRootOpen_File
export function test_root_open_file(t: &testing::T) {
    let want = "target" as [byte]
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            if target != "" {
                {
                    let err = os::write_file(target, want, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let (mutable f, mutable err) = root.open(test.open)
            if err_ends_test(t, err, test.want_error, "root.Open(%q)", test.open) {
                return
            }
            defer f.close()
            let mutable got: [byte] = nil
            (got, err) = io::read_all(f)
            if err != nil or not bytes::equal(got, want) {
                t.errorf("Dir.Open(%q): read content %q, %v; want %q", test.open, got as string, err, want as string)
            }
        })
    }
}

//go:linkname test_root_open_directory os.TestRootOpen_Directory
export function test_root_open_directory(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            if target != "" {
                {
                    let err = os::mkdir(target, 0o777)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                {
                    let err = os::write_file(target + "/found", nil, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let (mutable f, mutable err) = root.open(test.open)
            if err_ends_test(t, err, test.want_error, "root.Open(%q)", test.open) {
                return
            }
            defer f.close()
            let mutable got: [string] = nil
            (got, err) = f.readdirnames(-1)
            if err != nil {
                t.errorf("Dir.Open(%q).Readdirnames: %v", test.open, err)
            }
            {
                let want = ["found"]
                if not slices::equal(got, want) {
                    t.errorf("Dir.Open(%q).Readdirnames: %q, want %q", test.open, got, want)
                }
            }
        })
    }
}

//go:linkname test_root_create os.TestRootCreate
export function test_root_create(t: &testing::T) {
    let want = "target" as [byte]
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            let (mutable f, mutable err) = root.create(test.open)
            if err_ends_test(t, err, test.want_error, "root.Create(%q)", test.open) {
                return
            }
            {
                let (_, err) = f.write(want)
                if err != nil {
                    t.fatal(err)
                }
            }
            f.close()
            let mutable got: [byte] = nil
            (got, err) = os::read_file(target)
            if err != nil {
                t.fatalf("reading file created with root.Create(%q): %v", test.open, err)
            }
            if not bytes::equal(got, want) {
                t.fatalf("reading file created with root.Create(%q): got %q; want %q", test.open, got, want)
            }
        })
    }
}

//go:linkname test_root_chmod os.TestRootChmod
export function test_root_chmod(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Chmod not supported on " + runtime::GOOS)
    }
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            if target != "" {
                {
                    let err = os::write_file(target, nil, 0o000)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            if runtime::GOOS == "windows" {
                let (fi, err) = root.lstat(test.open)
                if err == nil and not fi.mode().is_regular() {
                    t.skip("https://go.dev/issue/71492")
                }
            }
            let want = 0o666 as os::FileMode
            let mutable err = root.chmod(test.open, want)
            if err_ends_test(t, err, test.want_error, "root.Chmod(%q)", test.open) {
                return
            }
            let mutable st: os::FileInfo = nil
            (st, err) = os::stat(target)
            if err != nil {
                t.fatalf("os.Stat(%q) = %v", target, err)
            }
            {
                let got = st.mode()
                if got != want {
                    t.errorf("after root.Chmod(%q, %v): file mode = %v, want %v", test.open, want, got, want)
                }
            }
        })
    }
}

//go:linkname test_root_chtimes os.TestRootChtimes
export function test_root_chtimes(t: &testing::T) {
    let check_atimes = not has_noatime() and runtime::GOOS != "plan9"
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            if target != "" {
                {
                    let err = os::write_file(target, nil, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            for times in [struct { atime: time::Time, mtime: time::Time } { atime: time::now().add(-1 * time::MINUTE), mtime: time::now().add(-1 * time::MINUTE) }, struct { atime: time::Time, mtime: time::Time } { atime: time::now().add(1 * time::MINUTE), mtime: time::now().add(1 * time::MINUTE) }, struct { atime: time::Time, mtime: time::Time } { atime: time::Time {}, mtime: time::now() }, struct { atime: time::Time, mtime: time::Time } { atime: time::now(), mtime: time::Time {} }] {
                when runtime::GOOS is {
                    "js" | "plan9" => {
                        times.atime = times.atime.truncate(1 * time::SECOND)
                        times.mtime = times.mtime.truncate(1 * time::SECOND)
                    }
                    "illumos" => {
                        times.atime = times.atime.truncate(1 * time::MICROSECOND)
                        times.mtime = times.mtime.truncate(1 * time::MICROSECOND)
                    }
                }
                let mutable err = root.chtimes(test.open, times.atime, times.mtime)
                if err_ends_test(t, err, test.want_error, "root.Chtimes(%q)", test.open) {
                    return
                }
                let mutable st: os::FileInfo = nil
                (st, err) = os::stat(target)
                if err != nil {
                    t.fatalf("os.Stat(%q) = %v", target, err)
                }
                {
                    let got = st.mod_time()
                    if not times.mtime.is_zero() and not got.equal(times.mtime) {
                        t.errorf("after root.Chtimes(%q, %v, %v): got mtime=%v, want %v", test.open, times.atime, times.mtime, got, times.mtime)
                    }
                }
                if check_atimes {
                    {
                        let got = os::atime(st)
                        if not times.atime.is_zero() and not got.equal(times.atime) {
                            t.errorf("after root.Chtimes(%q, %v, %v): got atime=%v, want %v", test.open, times.atime, times.mtime, got, times.atime)
                        }
                    }
                }
            }
        })
    }
}

//go:linkname test_root_mkdir os.TestRootMkdir
export function test_root_mkdir(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = true
            }
            let mutable err = root.mkdir(test.open, 0o777)
            if err_ends_test(t, err, want_error, "root.Create(%q)", test.open) {
                return
            }
            let mutable fi: os::FileInfo = nil
            (fi, err) = os::lstat(target)
            if err != nil {
                t.fatalf("stat file created with Root.Mkdir(%q): %v", test.open, err)
            }
            if not fi.is_dir() {
                t.fatalf("stat file created with Root.Mkdir(%q): not a directory", test.open)
            }
            {
                let mode = fi.mode()
                if mode & 0o777 == 0 {
                    t.fatalf("stat file created with Root.Mkdir(%q): mode=%v, want non-zero", test.open, mode)
                }
            }
        })
    }
}

//go:linkname test_root_mkdir_all os.TestRootMkdirAll
export function test_root_mkdir_all(t: &testing::T) {
    for test in root_test_cases {
        if test.name == "directory does not exist" {
            continue
        }
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = true
            }
            let mutable err = root.mkdir_all(test.open, 0o777)
            if err_ends_test(t, err, want_error, "root.MkdirAll(%q)", test.open) {
                return
            }
            let mutable fi: os::FileInfo = nil
            (fi, err) = os::lstat(target)
            if err != nil {
                t.fatalf("stat file created with Root.MkdirAll(%q): %v", test.open, err)
            }
            if not fi.is_dir() {
                t.fatalf("stat file created with Root.MkdirAll(%q): not a directory", test.open)
            }
            {
                let mode = fi.mode()
                if mode & 0o777 == 0 {
                    t.fatalf("stat file created with Root.MkdirAll(%q): mode=%v, want non-zero", test.open, mode)
                }
            }
        })
    }
}

//go:linkname test_root_open_root os.TestRootOpenRoot
export function test_root_open_root(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            if target != "" {
                {
                    let err = os::mkdir(target, 0o777)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                {
                    let err = os::write_file(target + "/f", nil, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let (mutable rr, mutable err) = root.open_root(test.open)
            if err_ends_test(t, err, test.want_error, "root.OpenRoot(%q)", test.open) {
                return
            }
            defer rr.close()
            let mutable f: &os::File = nil
            (f, err) = rr.open("f")
            if err != nil {
                t.fatalf("root.OpenRoot(%q).Open(\"f\") = %v", test.open, err)
            }
            f.close()
        })
    }
}

//go:linkname test_root_remove_file os.TestRootRemoveFile
export function test_root_remove_file(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, mutable target: string, mutable root: &os::Root) {
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = false
                target = filepath::join(root.name(), test.ltarget)
            } else if target != "" {
                {
                    let err = os::write_file(target, nil, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let mutable err = root.remove(test.open)
            if err_ends_test(t, err, want_error, "root.Remove(%q)", test.open) {
                return
            }
            (_, err) = os::lstat(target)
            if not errors::is(err, os::err_not_exist) {
                t.fatalf("stat file removed with Root.Remove(%q): %v, want ErrNotExist", test.open, err)
            }
        })
    }
}

//go:linkname test_root_remove_directory os.TestRootRemoveDirectory
export function test_root_remove_directory(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, mutable target: string, mutable root: &os::Root) {
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = false
                target = filepath::join(root.name(), test.ltarget)
            } else if target != "" {
                {
                    let err = os::mkdir(target, 0o777)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let mutable err = root.remove(test.open)
            if err_ends_test(t, err, want_error, "root.Remove(%q)", test.open) {
                return
            }
            (_, err) = os::lstat(target)
            if not errors::is(err, os::err_not_exist) {
                t.fatalf("stat file removed with Root.Remove(%q): %v, want ErrNotExist", test.open, err)
            }
        })
    }
}

//go:linkname test_root_remove_all os.TestRootRemoveAll
export function test_root_remove_all(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, mutable target: string, mutable root: &os::Root) {
            if strings::has_suffix(test.open, "/") {
                let fullname = filepath::join(root.name(), test.open)
                {
                    let (st, err) = os::lstat(fullname)
                    if err == nil and st.mode().type() == fs::MODE_SYMLINK {
                        test.ltarget = test.open
                    }
                }
            }
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = false
                target = filepath::join(root.name(), test.ltarget)
            } else if target != "" {
                {
                    let err = os::mkdir(target, 0o777)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                {
                    let err = os::write_file(filepath::join(target, "file"), nil, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let mutable target_exists = true
            {
                let (_, err) = root.lstat(test.open)
                if errors::is(err, os::err_not_exist) {
                    target_exists = false
                    want_error = false
                }
            }
            let mutable err = root.remove_all(test.open)
            if err_ends_test(t, err, want_error, "root.RemoveAll(%q)", test.open) {
                return
            }
            if not target_exists {
                return
            }
            (_, err) = os::lstat(target)
            if not errors::is(err, os::err_not_exist) {
                t.fatalf("stat file removed with Root.Remove(%q): %v, want ErrNotExist", test.open, err)
            }
        })
    }
}

//go:linkname test_root_open_file_as_root os.TestRootOpenFileAsRoot
export function test_root_open_file_as_root(mutable t: &testing::T) {
    let dir = t.temp_dir()
    let target = filepath::join(dir, "target")
    {
        let err = os::write_file(target, nil, 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let (mutable r, mutable err) = os::open_root(target)
    if err == nil {
        r.close()
        t.fatal("os.OpenRoot(file) succeeded; want failure")
    }
    (r, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    let mutable rr: &os::Root = nil
    (rr, err) = r.open_root("target")
    if err == nil {
        rr.close()
        t.fatal("Root.OpenRoot(file) succeeded; want failure")
    }
}

//go:linkname test_root_stat os.TestRootStat
export function test_root_stat(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            const CONTENT = "content"
            if target != "" {
                {
                    let err = os::write_file(target, CONTENT as [byte], 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let (fi, err) = root.stat(test.open)
            if err_ends_test(t, err, test.want_error, "root.Stat(%q)", test.open) {
                return
            }
            {
                let got = fi.name()
                let want = filepath::base(test.open)
                if got != want {
                    t.errorf("root.Stat(%q).Name() = %q, want %q", test.open, got, want)
                }
            }
            {
                let got = fi.size()
                let want = CONTENT.length() as int64
                if got != want {
                    t.errorf("root.Stat(%q).Size() = %v, want %v", test.open, got, want)
                }
            }
        })
    }
}

//go:linkname test_root_lstat os.TestRootLstat
export function test_root_lstat(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            const CONTENT = "content"
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = false
            } else if target != "" {
                {
                    let err = os::write_file(target, CONTENT as [byte], 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let (fi, err) = root.lstat(test.open)
            if err_ends_test(t, err, want_error, "root.Stat(%q)", test.open) {
                return
            }
            {
                let got = fi.name()
                let want = filepath::base(test.open)
                if got != want {
                    t.errorf("root.Stat(%q).Name() = %q, want %q", test.open, got, want)
                }
            }
            if test.ltarget == "" {
                {
                    let got = fi.mode()
                    if got & os::MODE_SYMLINK != 0 {
                        t.errorf("root.Stat(%q).Mode() = %v, want non-symlink", test.open, got)
                    }
                }
                {
                    let got = fi.size()
                    let want = CONTENT.length() as int64
                    if got != want {
                        t.errorf("root.Stat(%q).Size() = %v, want %v", test.open, got, want)
                    }
                }
            } else {
                {
                    let got = fi.mode()
                    if got & os::MODE_SYMLINK == 0 {
                        t.errorf("root.Stat(%q).Mode() = %v, want symlink", test.open, got)
                    }
                }
            }
        })
    }
}

//go:linkname test_root_readlink os.TestRootReadlink
export function test_root_readlink(t: &testing::T) {
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            const CONTENT = "content"
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = false
            } else {
                want_error = true
            }
            let (got, mutable err) = root.readlink(test.open)
            if err_ends_test(t, err, want_error, "root.Readlink(%q)", test.open) {
                return
            }
            let mutable want: string = ""
            (want, err) = os::readlink(filepath::join(root.name(), test.ltarget))
            if err != nil {
                t.fatalf("os.Readlink(%q) = %v, want success", test.ltarget, err)
            }
            if got != want {
                t.errorf("root.Readlink(%q) = %q, want %q", test.open, got, want)
            }
        })
    }
}

//go:linkname test_root_rename_from os.TestRootRenameFrom
// test_root_rename_from tests renaming the test case target to a known-good path.
export function test_root_rename_from(t: &testing::T) {
    test_root_move_from(t, true)
}

//go:linkname test_root_link_from os.TestRootLinkFrom
// TestRootRenameFrom tests linking the test case target to a known-good path.
export function test_root_link_from(t: &testing::T) {
    testenv::must_have_link(t)
    test_root_move_from(t, false)
}

//go:linkname test_root_move_from os.testRootMoveFrom
function test_root_move_from(t: &testing::T, rename: boolean) {
    let want = "target" as [byte]
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            if target != "" {
                {
                    let err = os::write_file(target, want, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            let mutable want_error = test.want_error
            let mutable link_target: string = ""
            if test.ltarget != "" {
                want_error = false
                let mutable err: Error = nil
                (link_target, err) = root.readlink(test.ltarget)
                if err != nil {
                    t.fatalf("root.Readlink(%q) = %v, want success", test.ltarget, err)
                }
                if not rename and runtime::GOOS == "js" {
                    want_error = true
                }
                if not rename and runtime::GOOS == "windows" {
                    let (st, err) = os::stat(filepath::join(root.name(), test.ltarget))
                    if err == nil and st.is_dir() {
                        want_error = true
                    }
                }
            }
            const DST_PATH = "destination"
            if runtime::GOOS == "plan9" and strings::contains(test.open, "/") {
                want_error = true
            }
            let mutable op: string = ""
            let mutable err: Error = nil
            if rename {
                op = "Rename"
                err = root.rename(test.open, DST_PATH)
            } else {
                op = "Link"
                err = root.link(test.open, DST_PATH)
            }
            if err_ends_test(t, err, want_error, "root.%v(%q, %q)", op, test.open, DST_PATH) {
                return
            }
            let mutable orig_path = target
            if test.ltarget != "" {
                orig_path = filepath::join(root.name(), test.ltarget)
            }
            (_, err) = os::lstat(orig_path)
            if rename {
                if not errors::is(err, os::err_not_exist) {
                    t.errorf("after renaming file, Lstat(%q) = %v, want ErrNotExist", orig_path, err)
                }
            } else {
                if err != nil {
                    t.errorf("after linking file, error accessing original: %v", err)
                }
            }
            let dst_full_path = filepath::join(root.name(), DST_PATH)
            if test.ltarget != "" {
                let (got, err) = os::readlink(dst_full_path)
                if err != nil or got != link_target {
                    t.errorf("os.Readlink(%q) = %q, %v, want %q", dst_full_path, got, err, link_target)
                }
            } else {
                let (got, mutable err) = os::read_file(dst_full_path)
                if err != nil or not bytes::equal(got, want) {
                    t.errorf("os.ReadFile(%q): read content %q, %v; want %q", dst_full_path, got as string, err, want as string)
                }
                let mutable st: os::FileInfo = nil
                (st, err) = os::lstat(dst_full_path)
                if err != nil or st.mode() & fs::MODE_SYMLINK != 0 {
                    t.errorf("os.Lstat(%q) = %v, %v; want non-symlink", dst_full_path, st.mode(), err)
                }
            }
        })
    }
}

//go:linkname test_root_rename_to os.TestRootRenameTo
// test_root_rename_to tests renaming a known-good path to the test case target.
export function test_root_rename_to(t: &testing::T) {
    test_root_move_to(t, true)
}

//go:linkname test_root_link_to os.TestRootLinkTo
// test_root_link_to tests renaming a known-good path to the test case target.
export function test_root_link_to(t: &testing::T) {
    testenv::must_have_link(t)
    test_root_move_to(t, true)
}

//go:linkname test_root_move_to os.testRootMoveTo
function test_root_move_to(t: &testing::T, rename: boolean) {
    let want = "target" as [byte]
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, mutable target: string, mutable root: &os::Root) {
            const SRC_PATH = "source"
            {
                let err = os::write_file(filepath::join(root.name(), SRC_PATH), want, 0o666)
                if err != nil {
                    t.fatal(err)
                }
            }
            if runtime::GOOS == "windows" and strings::has_suffix(test.open, "/") {
                let p = strings::trim_suffix(test.open, "/")
                let (st, err) = root.lstat(p)
                if err == nil and st.mode().type() == fs::MODE_SYMLINK {
                    test.ltarget = p
                }
            }
            target = test.target
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                target = test.ltarget
                want_error = false
            }
            if runtime::GOOS == "plan9" and strings::contains(test.open, "/") {
                want_error = true
            }
            let mutable err: Error = nil
            let mutable op: string = ""
            if rename {
                op = "Rename"
                err = root.rename(SRC_PATH, test.open)
            } else {
                op = "Link"
                err = root.link(SRC_PATH, test.open)
            }
            if err_ends_test(t, err, want_error, "root.%v(%q, %q)", op, SRC_PATH, test.open) {
                return
            }
            (_, err) = os::lstat(filepath::join(root.name(), SRC_PATH))
            if rename {
                if not errors::is(err, os::err_not_exist) {
                    t.errorf("after renaming file, Lstat(%q) = %v, want ErrNotExist", SRC_PATH, err)
                }
            } else {
                if err != nil {
                    t.errorf("after linking file, error accessing original: %v", err)
                }
            }
            let mutable got: [byte] = nil
            (got, err) = os::read_file(filepath::join(root.name(), target))
            if err != nil or not bytes::equal(got, want) {
                t.errorf("os.ReadFile(%q): read content %q, %v; want %q", target, got as string, err, want as string)
            }
        })
    }
}

//go:linkname test_root_symlink os.TestRootSymlink
export function test_root_symlink(t: &testing::T) {
    testenv::must_have_symlink(t)
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            let mutable want_error = test.want_error
            if test.ltarget != "" {
                want_error = true
            }
            const WANT_TARGET = "linktarget"
            let mutable err = root.symlink(WANT_TARGET, test.open)
            if err_ends_test(t, err, want_error, "root.Symlink(%q)", test.open) {
                return
            }
            let mutable got: string = ""
            (got, err) = os::readlink(target)
            if err != nil or got != WANT_TARGET {
                t.fatalf("ReadLink(%q) = %q, %v; want %q, nil", target, got, err, WANT_TARGET)
            }
        })
    }
}

// A rootConsistencyTest is a test case comparing os.Root behavior with
// the corresponding non-Root function.
// These tests verify that, for example, Root.Open("file/./") and os.Open("file/./")
// have the same result, although the specific result may vary by platform.
struct RootConsistencyTest {
    name: string,
    fs: [string],
    fs_func: (&testing::T, string) -> string,
    open: string,
    detailed_error_mismatch: (&testing::T) -> boolean,
    check: (&testing::T) -> unit,
}

//go:linkname root_consistency_test_cases os.rootConsistencyTestCases
let root_consistency_test_cases: [RootConsistencyTest] = [RootConsistencyTest { name: "file", fs: ["target"], open: "target" }, RootConsistencyTest { name: "dir slash dot", fs: ["target/file"], open: "target/." }, RootConsistencyTest { name: "dot", fs: ["file"], open: "." }, RootConsistencyTest {
    name: "file slash dot",
    fs: ["target"],
    open: "target/.",
    detailed_error_mismatch: function(mutable t: &testing::T) -> boolean {
        return runtime::GOOS == "freebsd" and strings::has_prefix(t.name(), "TestRootConsistencyRemove")
    },
}, RootConsistencyTest { name: "dir slash", fs: ["target/file"], open: "target/" }, RootConsistencyTest { name: "dot slash", fs: ["file"], open: "./" }, RootConsistencyTest {
    name: "file slash",
    fs: ["target"],
    open: "target/",
    detailed_error_mismatch: function(t: &testing::T) -> boolean {
        return runtime::GOOS == "js"
    },
}, RootConsistencyTest { name: "file in path", fs: ["file"], open: "file/target" }, RootConsistencyTest { name: "directory in path missing", open: "dir/target" }, RootConsistencyTest { name: "target does not exist", open: "target" }, RootConsistencyTest {
    name: "symlink slash",
    fs: ["target/file", "link => target"],
    open: "link/",
    check: function(mutable t: &testing::T) {
        if runtime::GOOS == "linux" and strings::has_prefix(t.name(), "TestRootConsistencyRename/") {
            t.skip("known inconsistency on linux")
        }
        if strings::has_prefix(t.name(), "TestRootConsistencyRemoveAll/") {
            t.skip("known inconsistency in RemoveAll")
        }
    },
}, RootConsistencyTest { name: "symlink slash dot", fs: ["target/file", "link => target"], open: "link/." }, RootConsistencyTest { name: "unresolved symlink", fs: ["link => target"], open: "link" }, RootConsistencyTest { name: "resolved symlink", fs: ["link => target", "target"], open: "link" }, RootConsistencyTest { name: "dotdot in path after symlink", fs: ["a => b/c", "b/c/", "b/target"], open: "a/../target" }, RootConsistencyTest { name: "symlink to dir ends in slash", fs: ["dir/", "link => dir/"], open: "link" }, RootConsistencyTest { name: "symlink to file ends in slash", fs: ["file", "link => file/"], open: "link" }, RootConsistencyTest { name: "long file name", open: strings::repeat("a", 500) }, RootConsistencyTest {
    name: "unreadable directory",
    fs: ["dir/target"],
    fs_func: function(mutable t: &testing::T, dir: string) -> string {
        os::chmod(filepath::join(dir, "dir"), 0)
        t.cleanup(function() {
            os::chmod(filepath::join(dir, "dir"), 0o700)
        })
        return dir
    },
    open: "dir/target",
}, RootConsistencyTest { name: "unix domain socket target", fs_func: function(t: &testing::T, dir: string) -> string {
    return temp_dir_with_unix_socket(t, "a")
}, open: "a" }, RootConsistencyTest {
    name: "unix domain socket in path",
    fs_func: function(t: &testing::T, dir: string) -> string {
        return temp_dir_with_unix_socket(t, "a")
    },
    open: "a/b",
    detailed_error_mismatch: function(t: &testing::T) -> boolean {
        return runtime::GOOS == "windows"
    },
    check: function(mutable t: &testing::T) {
        if strings::has_prefix(t.name(), "TestRootConsistencyRemoveAll/") {
            when runtime::GOOS is {
                "windows" => {
                    t.skip("known inconsistency on windows")
                }
                "js" => {
                    t.skip("known inconsistency with GOOS=js")
                }
            }
        }
    },
}, RootConsistencyTest { name: "question mark", open: "?" }, RootConsistencyTest { name: "nul byte", open: "\x00" }]

//go:linkname temp_dir_with_unix_socket os.tempDirWithUnixSocket
function temp_dir_with_unix_socket(mutable t: &testing::T, name: string) -> string {
    let dir = t.temp_dir()
    let (addr, mutable err) = net::resolve_unix_addr("unix", filepath::join(dir, name))
    if err != nil {
        t.skipf("net.ResolveUnixAddr: %v", err)
    }
    let mutable conn: &net::UnixListener = nil
    (conn, err) = net::listen_unix("unix", addr)
    if err != nil {
        t.skipf("net.ListenUnix: %v", err)
    }
    t.cleanup(function() {
        conn.close()
    })
    return dir
}

function (test: RootConsistencyTest).run(mutable t: &testing::T, f: (&testing::T, string, &os::Root) -> (string, Error)) {
    if runtime::GOOS == "wasip1" {
        t.skip("#69509: inconsistent results on wasip1")
    }
    t.run(test.name, function(mutable t: &testing::T) {
        if test.check != nil {
            test.check(t)
        }
        if has_link(test.fs) {
            testenv::must_have_symlink(t)
        }
        let mutable dir1 = makefs(t, test.fs)
        let mutable dir2 = makefs(t, test.fs)
        if test.fs_func != nil {
            dir1 = test.fs_func(t, dir1)
            dir2 = test.fs_func(t, dir2)
        }
        let (mutable r, err) = os::open_root(dir1)
        if err != nil {
            t.fatal(err)
        }
        defer r.close()
        let (res1, err1) = f(t, test.open, r)
        let (res2, err2) = f(t, dir2 + "/" + test.open, nil)
        if res1 != res2 or (err1 == nil) != (err2 == nil) {
            t.errorf("with root:    res=%v", res1)
            t.errorf("              err=%v", err1)
            t.errorf("without root: res=%v", res2)
            t.errorf("              err=%v", err2)
            t.errorf("want consistent results, got mismatch")
        }
        if err1 != nil or err2 != nil {
            let underlying_error = function(how: string, err: Error) -> Error {
                when err1 is {
                    &os::PathError as e => {
                        return e.err
                    }
                    &os::LinkError as e => {
                        return e.err
                    }
                    _ => {
                        t.fatalf("%v, expected PathError or LinkError; got: %v", how, err)
                    }
                }
                return nil
            }
            let e1 = underlying_error("with root", err1)
            let e2 = underlying_error("without root", err1)
            let mutable detailed_error_mismatch = false
            {
                let f = test.detailed_error_mismatch
                if f != nil {
                    detailed_error_mismatch = f(t)
                }
            }
            if runtime::GOOS == "plan9" {
                detailed_error_mismatch = true
            }
            if not detailed_error_mismatch and e1 != e2 {
                t.errorf("with root:    err=%v", e1)
                t.errorf("without root: err=%v", e2)
                t.errorf("want consistent results, got mismatch")
            }
        }
    })
}

//go:linkname test_root_consistency_open os.TestRootConsistencyOpen
export function test_root_consistency_open(t: &testing::T) {
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable f: &os::File = nil
            let mutable err: Error = nil
            if r == nil {
                (f, err) = os::open(path)
            } else {
                (f, err) = r.open(path)
            }
            if err != nil {
                return ("", err)
            }
            defer f.close()
            let mutable fi: os::FileInfo = nil
            (fi, err) = f.stat()
            if err == nil and not fi.is_dir() {
                let (b, err) = io::read_all(f)
                return (b as string, err)
            } else {
                let (names, err) = f.readdirnames(-1)
                slices::sort(names)
                return (fmt::sprintf("%q", names), err)
            }
        })
    }
}

//go:linkname test_root_consistency_create os.TestRootConsistencyCreate
export function test_root_consistency_create(t: &testing::T) {
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable f: &os::File = nil
            let mutable err: Error = nil
            if r == nil {
                (f, err) = os::create(path)
            } else {
                (f, err) = r.create(path)
            }
            if err == nil {
                f.write("file contents" as [byte])
                f.close()
            }
            return ("", err)
        })
    }
}

//go:linkname test_root_consistency_chmod os.TestRootConsistencyChmod
export function test_root_consistency_chmod(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Chmod not supported on " + runtime::GOOS)
    }
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, r: &os::Root) -> (string, Error) {
            let mutable chmod = os::chmod
            let mutable lstat = os::lstat
            if r != nil {
                chmod = r.chmod
                lstat = r.lstat
            }
            let mutable m1: os::FileMode = 0
            let mutable m2: os::FileMode = 0
            {
                let err = chmod(path, 0o555)
                if err != nil {
                    return ("chmod 0o555", err)
                }
            }
            let (mutable fi, mutable err) = lstat(path)
            if err == nil {
                m1 = fi.mode()
            }
            {
                err = chmod(path, 0o777)
                if err != nil {
                    return ("chmod 0o777", err)
                }
            }
            (fi, err) = lstat(path)
            if err == nil {
                m2 = fi.mode()
            }
            return (fmt::sprintf("%v %v", m1, m2), err)
        })
    }
}

//go:linkname test_root_consistency_mkdir os.TestRootConsistencyMkdir
export function test_root_consistency_mkdir(t: &testing::T) {
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable err: Error = nil
            if r == nil {
                err = os::mkdir(path, 0o777)
            } else {
                err = r.mkdir(path, 0o777)
            }
            return ("", err)
        })
    }
}

//go:linkname test_root_consistency_mkdir_all os.TestRootConsistencyMkdirAll
export function test_root_consistency_mkdir_all(t: &testing::T) {
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable err: Error = nil
            if r == nil {
                err = os::mkdir_all(path, 0o777)
            } else {
                err = r.mkdir_all(path, 0o777)
            }
            return ("", err)
        })
    }
}

//go:linkname test_root_consistency_remove os.TestRootConsistencyRemove
export function test_root_consistency_remove(t: &testing::T) {
    for test in root_consistency_test_cases {
        if test.open == "." or test.open == "./" {
            continue
        }
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable err: Error = nil
            if r == nil {
                err = os::remove(path)
            } else {
                err = r.remove(path)
            }
            return ("", err)
        })
    }
}

//go:linkname test_root_consistency_remove_all os.TestRootConsistencyRemoveAll
export function test_root_consistency_remove_all(t: &testing::T) {
    for test in root_consistency_test_cases {
        if test.open == "." or test.open == "./" {
            continue
        }
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable err: Error = nil
            if r == nil {
                err = os::remove_all(path)
            } else {
                err = r.remove_all(path)
            }
            return ("", err)
        })
    }
}

//go:linkname test_root_consistency_stat os.TestRootConsistencyStat
export function test_root_consistency_stat(t: &testing::T) {
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable fi: os::FileInfo = nil
            let mutable err: Error = nil
            if r == nil {
                (fi, err) = os::stat(path)
            } else {
                (fi, err) = r.stat(path)
            }
            if err != nil {
                return ("", err)
            }
            return (fmt::sprintf("name:%q size:%v mode:%v isdir:%v", fi.name(), fi.size(), fi.mode(), fi.is_dir()), nil)
        })
    }
}

//go:linkname test_root_consistency_lstat os.TestRootConsistencyLstat
export function test_root_consistency_lstat(t: &testing::T) {
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            let mutable fi: os::FileInfo = nil
            let mutable err: Error = nil
            if r == nil {
                (fi, err) = os::lstat(path)
            } else {
                (fi, err) = r.lstat(path)
            }
            if err != nil {
                return ("", err)
            }
            return (fmt::sprintf("name:%q size:%v mode:%v isdir:%v", fi.name(), fi.size(), fi.mode(), fi.is_dir()), nil)
        })
    }
}

//go:linkname test_root_consistency_readlink os.TestRootConsistencyReadlink
export function test_root_consistency_readlink(t: &testing::T) {
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            if r == nil {
                return os::readlink(path)
            } else {
                return r.readlink(path)
            }
        })
    }
}

//go:linkname test_root_consistency_rename os.TestRootConsistencyRename
export function test_root_consistency_rename(t: &testing::T) {
    test_root_consistency_move(t, true)
}

//go:linkname test_root_consistency_link os.TestRootConsistencyLink
export function test_root_consistency_link(t: &testing::T) {
    testenv::must_have_link(t)
    test_root_consistency_move(t, false)
}

//go:linkname test_root_consistency_move os.testRootConsistencyMove
function test_root_consistency_move(mutable t: &testing::T, rename: boolean) {
    if runtime::GOOS == "plan9" {
        t.skip("Plan 9 does not support cross-directory renames")
    }
    for name in ["from", "to"] {
        t.run(name, function(t: &testing::T) {
            for test in root_consistency_test_cases {
                if runtime::GOOS == "windows" {
                    if test.open == "." or test.open == "./" {
                        continue
                    }
                }
                test.run(t, function(mutable t: &testing::T, path: string, r: &os::Root) -> (string, Error) {
                    let mutable move: (string, string) -> Error = nil
                    when {
                        rename and r == nil => {
                            move = os::rename
                        }
                        rename and r != nil => {
                            move = r.rename
                        }
                        not rename and r == nil => {
                            move = os::link
                        }
                        not rename and r != nil => {
                            move = r.link
                        }
                    }
                    let mutable lstat = os::lstat
                    if r != nil {
                        lstat = r.lstat
                    }
                    let mutable other_path = "other"
                    if r == nil {
                        other_path = filepath::join(t.temp_dir(), other_path)
                    }
                    let mutable src_path: string = ""
                    let mutable dst_path: string = ""
                    if name == "from" {
                        src_path = path
                        dst_path = other_path
                    } else {
                        src_path = other_path
                        dst_path = path
                    }
                    if not rename {
                        let (fi, err) = lstat(src_path)
                        if err == nil and fi.mode() & os::MODE_SYMLINK != 0 {
                            return ("", nil)
                        }
                    }
                    {
                        let err = move(src_path, dst_path)
                        if err != nil {
                            return ("", err)
                        }
                    }
                    let (fi, err) = lstat(dst_path)
                    if err != nil {
                        t.errorf("stat(%q) after successful copy: %v", dst_path, err)
                        return ("stat error", err)
                    }
                    return (fmt::sprintf("name:%q size:%v mode:%v isdir:%v", fi.name(), fi.size(), fi.mode(), fi.is_dir()), nil)
                })
            }
        })
    }
}

//go:linkname test_root_consistency_symlink os.TestRootConsistencySymlink
export function test_root_consistency_symlink(t: &testing::T) {
    testenv::must_have_symlink(t)
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, mutable r: &os::Root) -> (string, Error) {
            const TARGET = "linktarget"
            let mutable err: Error = nil
            let mutable got: string = ""
            if r == nil {
                err = os::symlink(TARGET, path)
                (got, _) = os::readlink(TARGET)
            } else {
                err = r.symlink(TARGET, path)
                (got, _) = r.readlink(TARGET)
            }
            return (got, err)
        })
    }
}

//go:linkname test_root_rename_after_open os.TestRootRenameAfterOpen
export function test_root_rename_after_open(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" => {
            t.skip("renaming open files not supported on " + runtime::GOOS)
        }
        "js" | "plan9" => {
            t.skip("openat not supported on " + runtime::GOOS)
        }
        "wasip1" => {
            if os::getenv("GOWASIRUNTIME") == "wazero" {
                t.skip("wazero does not track renamed directories")
            }
        }
    }
    let dir = t.temp_dir()
    {
        let err = os::mkdir(filepath::join(dir, "a"), 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    let (mutable dirf, mutable err) = os::open_root(filepath::join(dir, "a"))
    if err != nil {
        t.fatal(err)
    }
    defer dirf.close()
    {
        let err = os::rename(filepath::join(dir, "a"), filepath::join(dir, "b"))
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(dir, "b/f"), "hello" as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable f: &os::File = nil
    (f, err) = dirf.open_file("f", os::O_RDONLY, 0)
    if err != nil {
        t.fatalf("reading file after renaming parent: %v", err)
    }
    defer f.close()
    let mutable b: [byte] = nil
    (b, err) = io::read_all(f)
    if err != nil {
        t.fatal(err)
    }
    {
        let got = b as string
        let want = "hello"
        if got != want {
            t.fatalf("file contents: %q, want %q", got, want)
        }
    }
    {
        let got = f.name()
        let want = dirf.name() + (os::PATH_SEPARATOR as string) + "f"
        if got != want {
            t.errorf("f.Name() = %q, want %q", got, want)
        }
    }
}

//go:linkname test_root_non_permission_mode os.TestRootNonPermissionMode
export function test_root_non_permission_mode(mutable t: &testing::T) {
    let (mutable r, err) = os::open_root(t.temp_dir())
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    {
        let (_, err) = r.open_file("file", os::O_RDWR | os::O_CREATE, 0o1777)
        if err == nil {
            t.errorf("r.OpenFile(file, O_RDWR|O_CREATE, 0o1777) succeeded; want error")
        }
    }
    {
        let err = r.mkdir("file", 0o1777)
        if err == nil {
            t.errorf("r.Mkdir(file, 0o1777) succeeded; want error")
        }
    }
}

//go:linkname test_root_use_after_close os.TestRootUseAfterClose
export function test_root_use_after_close(mutable t: &testing::T) {
    let (mutable r, err) = os::open_root(t.temp_dir())
    if err != nil {
        t.fatal(err)
    }
    r.close()
    for test in [struct { name: string, f: (&os::Root, string) -> Error } { name: "Open", f: function(mutable r: &os::Root, filename: string) -> Error {
        let (_, err) = r.open(filename)
        return err
    } }, struct { name: string, f: (&os::Root, string) -> Error } { name: "Create", f: function(mutable r: &os::Root, filename: string) -> Error {
        let (_, err) = r.create(filename)
        return err
    } }, struct { name: string, f: (&os::Root, string) -> Error } { name: "OpenFile", f: function(mutable r: &os::Root, filename: string) -> Error {
        let (_, err) = r.open_file(filename, os::O_RDWR, 0o666)
        return err
    } }, struct { name: string, f: (&os::Root, string) -> Error } { name: "OpenRoot", f: function(mutable r: &os::Root, filename: string) -> Error {
        let (_, err) = r.open_root(filename)
        return err
    } }, struct { name: string, f: (&os::Root, string) -> Error } { name: "Mkdir", f: function(mutable r: &os::Root, filename: string) -> Error {
        return r.mkdir(filename, 0o777)
    } }] {
        let err = test.f(r, "target")
        let (pe, ok) = try_as<&os::PathError>(err)
        if not ok or pe.path != "target" or pe.err != os::err_closed {
            t.errorf("r.%v = %v; want &PathError{Path: \"target\", Err: ErrClosed}", test.name, err)
        }
    }
}

//go:linkname test_root_concurrent_close os.TestRootConcurrentClose
export function test_root_concurrent_close(mutable t: &testing::T) {
    let (mutable r, err) = os::open_root(t.temp_dir())
    if err != nil {
        t.fatal(err)
    }
    let ch = Channel<Error>::new(1)
    concurrently { function() {
        defer ch.close()
        let mutable first = true
        loop {
            let (mutable f, err) = r.open_file("file", os::O_RDWR | os::O_CREATE, 0o666)
            if err != nil {
                ch.send(err)
                return
            }
            if first {
                ch.send(nil)
                first = false
            }
            f.close()
            if runtime::GOARCH == "wasm" {
                runtime::gosched()
            }
        }
    }() }
    {
        let err = ch.receive()
        if err != nil {
            t.errorf("OpenFile: %v, want success", err)
        }
    }
    r.close()
    {
        let err = ch.receive()
        if not errors::is(err, os::err_closed) {
            t.errorf("OpenFile: %v, want ErrClosed", err)
        }
    }
}

//go:linkname test_root_race_rename_dir os.TestRootRaceRenameDir
// test_root_race_rename_dir attempts to escape a Root by renaming a path component mid-parse.
// We create a deeply nested directory:
// base/a/a/a/a/ [...] /a
// And a path that descends into the tree, then returns to the top using ..:
// base/a/a/a/a/ [...] /a/../../../ [..] /../a/f
// While opening this file, we rename base/a/a to base/b.
// A naive lookup operation will resolve the path to base/f.
export function test_root_race_rename_dir(mutable t: &testing::T) {
    let dir = t.temp_dir()
    let (mutable r, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    const DEPTH = 4
    os::mkdir_all(dir + "/base/" + strings::repeat("/a", DEPTH), 0o777)
    let path = "base/" + strings::repeat("a/", DEPTH) + strings::repeat("../", DEPTH) + "a/f"
    os::write_file(dir + "/f", "secret" as [byte], 0o666)
    os::write_file(dir + "/base/a/f", "public" as [byte], 0o666)
    // Compute how long it takes to open the path in the common case.
    const TRIES = 10
    let mutable total: time::Duration = 0
    for _ in 0..<TRIES {
        let start = time::now()
        let (mutable f, mutable err) = r.open(path)
        if err != nil {
            t.fatal(err)
        }
        let mutable b: [byte] = nil
        (b, err) = io::read_all(f)
        if err != nil {
            t.fatal(err)
        }
        if b as string != "public" {
            t.fatalf("read %q, want %q", b, "public")
        }
        f.close()
        total += time::since(start)
    }
    let avg = total / TRIES
    for _ in 0..<100 {
        let gotc = Channel<[byte]>::new()
        concurrently { function() {
            let (mutable f, err) = r.open(path)
            if err != nil {
                gotc.send(nil)
            }
            defer f.close()
            let (b, _) = io::read_all(f)
            gotc.send(b)
        }() }
        time::sleep(avg / 4)
        {
            let err = os::rename(dir + "/base/a", dir + "/b")
            if err != nil {
                when runtime::GOOS is {
                    "windows" | "plan9" => {
                    }
                    _ => {
                        t.fatal(err)
                    }
                }
            }
        }
        let got = gotc.receive()
        os::rename(dir + "/b", dir + "/base/a")
        if got.length() > 0 and got as string != "public" {
            t.errorf("read file: %q; want error or 'public'", got)
        }
    }
}

//go:linkname test_root_symlink_to_root os.TestRootSymlinkToRoot
export function test_root_symlink_to_root(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let dir = makefs(t, ["d/d => .."])
    let (mutable root, mutable err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    {
        let err = root.mkdir("d/d/new", 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable f: &os::File = nil
    (f, err) = root.open("d/d")
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let mutable names: [string] = nil
    (names, err) = f.readdirnames(-1)
    if err != nil {
        t.fatal(err)
    }
    slices::sort(names)
    {
        let got = names
        let want = ["d", "new"]
        if not slices::equal(got, want) {
            t.errorf("root contains: %q, want %q", got, want)
        }
    }
}

//go:linkname test_open_in_root os.TestOpenInRoot
export function test_open_in_root(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let dir = makefs(t, ["file", "link => ../ROOT/file"])
    let (mutable f, err) = os::open_in_root(dir, "file")
    if err != nil {
        t.fatalf("OpenInRoot(`file`) = %v, want success", err)
    }
    f.close()
    for name in ["link", "../ROOT/file", dir + "/file"] {
        let (mutable f, err) = os::open_in_root(dir, name)
        if err == nil {
            f.close()
            t.fatalf("OpenInRoot(%q) = nil, want error", name)
        }
    }
}

//go:linkname test_root_remove_dot os.TestRootRemoveDot
export function test_root_remove_dot(mutable t: &testing::T) {
    let dir = t.temp_dir()
    let (mutable root, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    {
        let err = root.remove(".")
        if err == nil {
            t.errorf("root.Remove(\".\") = %v, want error", err)
        }
    }
    {
        let err = root.remove_all(".")
        if err == nil {
            t.errorf("root.RemoveAll(\".\") = %v, want error", err)
        }
    }
    {
        let (_, err) = os::stat(dir)
        if err != nil {
            t.error("root.Remove(All)?(\".\") removed the root")
        }
    }
}

//go:linkname test_root_write_read_file os.TestRootWriteReadFile
export function test_root_write_read_file(mutable t: &testing::T) {
    let dir = t.temp_dir()
    let (mutable root, mutable err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    let name = "filename"
    let want = "file contents" as [byte]
    {
        let err = root.write_file(name, want, 0o666)
        if err != nil {
            t.fatalf("root.WriteFile(%q, %q, 0o666) = %v; want nil", name, want, err)
        }
    }
    let mutable got: [byte] = nil
    (got, err) = root.read_file(name)
    if err != nil {
        t.fatalf("root.ReadFile(%q) = %q, %v; want %q, nil", name, got, err, want)
    }
}

//go:linkname test_root_name os.TestRootName
export function test_root_name(mutable t: &testing::T) {
    let dir = t.temp_dir()
    let (mutable root, mutable err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    {
        let got = root.name()
        let want = dir
        if got != want {
            t.errorf("root.Name() = %q, want %q", got, want)
        }
    }
    let mutable f: &os::File = nil
    (f, err) = root.create("file")
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    {
        let got = f.name()
        let want = filepath::join(dir, "file")
        if got != want {
            t.errorf("root.Create(\"file\").Name() = %q, want %q", got, want)
        }
    }
    {
        let err = root.mkdir("dir", 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable subroot: &os::Root = nil
    (subroot, err) = root.open_root("dir")
    if err != nil {
        t.fatal(err)
    }
    defer subroot.close()
    {
        let got = subroot.name()
        let want = filepath::join(dir, "dir")
        if got != want {
            t.errorf("root.OpenRoot(\"dir\").Name() = %q, want %q", got, want)
        }
    }
}

//go:linkname test_root_no_lstat os.TestRootNoLstat
// test_root_no_lstat verifies that we do not use lstat (possibly escaping the root)
// when reading directories in a Root.
export function test_root_no_lstat(mutable t: &testing::T) {
    if runtime::GOARCH == "wasm" {
        t.skip("wasm lacks fstatat")
    }
    let dir = makefs(t, ["subdir/"])
    const SIZE = 42
    let contents = strings::repeat("x", SIZE)
    {
        let err = os::write_file(dir + "/subdir/file", contents as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let (mutable root, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    let test = function(name: string, fn: (&testing::T, &os::File) -> unit) {
        t.run(name, function(mutable t: &testing::T) {
            os::set_stat_hook(t, function(f: &os::File, name: string) -> (os::FileInfo, Error) {
                if f == nil {
                    t.errorf("unexpected Lstat(%q)", name)
                }
                return (nil, nil)
            })
            let (mutable f, err) = root.open("subdir")
            if err != nil {
                t.fatal(err)
            }
            defer f.close()
            fn(t, f)
        })
    }
    let check_file_info = function(mutable t: &testing::T, fi: fs::FileInfo) {
        t.helper()
        {
            let got = fi.name()
            let want = "file"
            if got != want {
                t.errorf("FileInfo.Name() = %q, want %q", got, want)
            }
        }
        {
            let got = fi.size()
            let want = SIZE as int64
            if got != want {
                t.errorf("FileInfo.Size() = %v, want %v", got, want)
            }
        }
    }
    let check_dir_entry = function(mutable t: &testing::T, d: fs::DirEntry) {
        t.helper()
        {
            let got = d.name()
            let want = "file"
            if got != want {
                t.errorf("DirEntry.Name() = %q, want %q", got, want)
            }
        }
        {
            let got = d.is_dir()
            let want = false
            if got != want {
                t.errorf("DirEntry.IsDir() = %v, want %v", got, want)
            }
        }
        let (fi, err) = d.info()
        if err != nil {
            t.fatalf("DirEntry.Info() = _, %v", err)
        }
        check_file_info(t, fi)
    }
    test("Stat", function(mutable t: &testing::T, mutable subdir: &os::File) {
        let (fi, err) = subdir.stat()
        if err != nil {
            t.fatal(err)
        }
        if not fi.is_dir() {
            t.fatalf("Open(\"subdir\").Stat().IsDir() = false, want true")
        }
    })
    test("ReadDirEntry", function(mutable t: &testing::T, mutable subdir: &os::File) {
        let (dirents, err) = subdir.read_dir(-1)
        if err != nil {
            t.fatal(err)
        }
        if dirents.length() != 1 {
            t.fatalf("Open(\"subdir\").ReadDir(-1) = {%v}, want {file}", dirents)
        }
        check_dir_entry(t, dirents[0])
    })
    test("ReadFileInfo", function(mutable t: &testing::T, mutable subdir: &os::File) {
        let (fileinfos, err) = subdir.readdir(-1)
        if err != nil {
            t.fatal(err)
        }
        if fileinfos.length() != 1 {
            t.fatalf("Open(\"subdir\").Readdir(-1) = {%v}, want {file}", fileinfos)
        }
        check_file_info(t, fileinfos[0])
    })
    test("Readdirnames", function(mutable t: &testing::T, mutable subdir: &os::File) {
        let (names, err) = subdir.readdirnames(-1)
        if err != nil {
            t.fatal(err)
        }
        {
            let got = names
            let want = ["file"]
            if not slices::equal(got, want) {
                t.fatalf("Open(\"subdir\").Readdirnames(-1) = %q, want %q", got, want)
            }
        }
    })
}

// A rootMultiTest is state for testing an os.Root operation in one configuration among many.
// Each execution of a rootMultiTest varies in several ways:
// - With or without an *os.Root, to check consistency between root/non-root operations.
// - With a target that may be a file, directory, symlink, or entirely absent.
// - With various paths referencing the target: "target", "DIR/../target", etc.
// - When the target is a symlink, with various link target paths.
// For example, a single test execution might be:
// In an *os.Root, copy "source" to "DIR/../target".
// "source" is a file, and "target" is a symlink to "../ROOT/s_target". "s_target" is a directory.
// (In this case, we expect the test to fail due to the path escape in the symlink.)
struct RootMultiTest {
    dir: string,
    root: &os::Root,
    source: TestFileDesc,
    target: TestFileDesc,
    source_path: string,
    target_path: string,
    source_info: os::FileInfo,
    target_info: os::FileInfo,
    op: string,
}

//go:linkname test_verbose os.testVerbose
let test_verbose = flag::bool_val("verbose", false, "verbose")

//go:linkname err_skip_root_consistency_check os.errSkipRootConsistencyCheck
// A rootMultiTest function may return this error to disable
// the check that in-root and out-of-root functions have the same outcome.
let err_skip_root_consistency_check = errors::new("skip root consistency check")

//go:linkname run_root_multi_test os.runRootMultiTest
// run_root_multi_test runs f in a variety of configurations.
// See above.
function run_root_multi_test(mutable t: &testing::T, f: (&testing::T, &RootMultiTest) -> (string, Error)) {
    for target in all_test_file_descs() {
        t.run(target.string(), function(t: &testing::T) {
            let source = TestFileDesc {}
            run_root_multi_test_descs(t, source, target, f)
        })
    }
}

//go:linkname run_root_multi_test2 os.runRootMultiTest2
// run_root_multi_test2 runs f in a variety of configurations,
// with both source and target files.
// See above.
function run_root_multi_test2(mutable t: &testing::T, f: (&testing::T, &RootMultiTest) -> (string, Error)) {
    let is_simple = function(desc: TestFileDesc) -> boolean {
        if desc.ref.template != "BASE" {
            return false
        }
        if desc.kind.is_link() and desc.target.ref.template != "BASE" {
            return false
        }
        return true
    }
    for source in all_test_file_descs() {
        for target in all_test_file_descs() {
            if not (*root_comprehensive) and not is_simple(source) and not is_simple(target) {
                continue
            }
            let name = fmt::sprintf("%s_to_%s", source, target)
            t.run(name, function(t: &testing::T) {
                run_root_multi_test_descs(t, source, target, f)
            })
        }
    }
}

// RootMultiTest.set_op sets the operation performed by the test (logged in errors).
// This currently assumes the operation will be a method of os.Root and a function in os
// (e.g., root.Open/os.Open).
function (mutable test: &RootMultiTest).set_op(format: string, a: [any]...) {
    if test.root != nil {
        test.op = "root."
    } else {
        test.op = "os."
    }
    test.op += fmt::sprintf(format, a...)
}

//go:linkname err_any os.errAny
let err_any = errors::new("any error")

function (test: &RootMultiTest).errorf(mutable t: &testing::T, format: string, args: [any]...) {
    t.errorf("%v:", test.op)
    t.fatalf("  " + format, args...)
}

// RootMultiTest.want_error tests whether got matches want.
// If want is errAny, got may be any non-nil error.
function (test: &RootMultiTest).want_error(mutable t: &testing::T, got: Error, want: Error) {
    t.helper()
    if errors::is(got, want) or (got != nil and want == err_any) {
        return
    }
    t.fatalf("%v:\ngot error:  %v\nwant error: %v", test.op, got, want)
}

//go:linkname run_root_multi_test_descs os.runRootMultiTestDescs
function run_root_multi_test_descs(mutable t: &testing::T, source: TestFileDesc, target: TestFileDesc, f: (&testing::T, &RootMultiTest) -> (string, Error)) {
    let root_test = new_root_test(t, source, target, true)
    let os_test = new_root_test(t, source, target, false)
    let initial_content = dir_tree_contents(t, root_test.dir)
    t.cleanup(function() {
        if t.failed() {
            t.log("Initial directory contents:")
            for line in initial_content {
                t.logf("  %v", line)
            }
        }
    })
    let (root_result, root_err) = f(t, root_test)
    if runtime::GOOS == "darwin" {
        if root_test.source.any_slash_suffix() or root_test.target.any_slash_suffix() {
            return
        }
    }
    if runtime::GOOS == "wasip1" or runtime::GOOS == "js" {
        if root_test.source.any_slash_suffix() or root_test.target.any_slash_suffix() {
            return
        }
    }
    let (os_result, os_err) = f(t, os_test)
    t.cleanup(function() {
        if t.failed() or not (*test_verbose) {
            return
        }
        let root_content = dir_tree_contents(t, root_test.dir)
        let os_content = dir_tree_contents(t, os_test.dir)
        t.log("Initial directory contents:")
        for line in initial_content {
            t.logf("  %v", line)
        }
        t.logf("%v:", root_test.op)
        t.logf("  result: %v", root_result)
        t.logf("  error: %v", root_err)
        for line in root_content {
            t.logf("  %v", line)
        }
        t.logf("%v:", os_test.op)
        t.logf("  result: %v", os_result)
        t.logf("  error: %v", os_err)
        for line in os_content {
            t.logf("  %v", line)
        }
    })
    if errors::is(root_err, os::err_path_escapes) {
        return
    }
    if root_err == err_skip_root_consistency_check or os_err == err_skip_root_consistency_check {
        return
    }
    if root_result != os_result {
        t.errorf("inconsistent results in/out of root")
        t.errorf("%v:", root_test.op)
        t.errorf("  result: %v", root_result)
        t.errorf("%v:", os_test.op)
        t.errorf("  result: %v", os_result)
    }
    if (root_err == nil) != (os_err == nil) {
        t.errorf("inconsistent errors in/out of root")
        t.errorf("%v:", root_test.op)
        t.errorf("  error: %v", root_err)
        t.errorf("%v:", os_test.op)
        t.errorf("  error: %v", os_err)
    }
    let root_content = dir_tree_contents(t, root_test.dir)
    let os_content = dir_tree_contents(t, os_test.dir)
    if not slices::equal(root_content, os_content) {
        t.errorf("inconsistent filesystem after running in/out of root")
        t.errorf("%v:", root_test.op)
        for line in root_content {
            t.errorf("  %v", line)
        }
        t.errorf("%v:", os_test.op)
        for line in os_content {
            t.errorf("  %v", line)
        }
    }
}

//go:linkname new_root_test os.newRootTest
function new_root_test(mutable t: &testing::T, source: TestFileDesc, target: TestFileDesc, in_root: boolean) -> &RootMultiTest {
    let dir = makefs(t, ["DIR/"])
    let mutable root: &os::Root = nil
    if in_root {
        let mutable err: Error = nil
        (root, err) = os::open_root(dir)
        if err != nil {
            t.fatal(err)
        }
        t.cleanup(function() {
            root.close()
        })
    }
    let mutable test = &RootMultiTest { dir: dir, root: root, source: source, target: target }
    let create_file = function(name: string, desc: TestFileDesc) -> (string, os::FileInfo) {
        let mutable path: string = ""
        let mutable fi: os::FileInfo = nil
        if desc.kind == TEST_FILE_UNUSED {
            return ("", nil)
        }
        fi = desc.create(t, dir, name, name)
        path = desc.ref.path(dir, name)
        if not in_root and not filepath::is_abs(path) {
            path = dir + "/" + path
        }
        return (path, fi)
    }
    (test.source_path, test.source_info) = create_file("source", source)
    (test.target_path, test.target_info) = create_file("target", target)
    return test
}

// TestFileKind is a kind of file.
type TestFileKind = integer

const TEST_FILE_UNUSED = 0

const TEST_FILE_ABSENT = 1

const TEST_FILE_FILE = 2

const TEST_FILE_DIR = 3

const TEST_FILE_SYMLINK = 4

const TEST_FILE_JUNCTION = 5

const TEST_FILE_MAX = 6

// TEST_FILE_ERROR represents a path which fails during resolution,
// such as "a/b" where "a" does not exist.
const TEST_FILE_ERROR = 7

export function (kind: TestFileKind).string() -> string {
    when kind is {
        TEST_FILE_UNUSED => {
            return "unused"
        }
        TEST_FILE_ABSENT => {
            return "absent"
        }
        TEST_FILE_FILE => {
            return "file"
        }
        TEST_FILE_DIR => {
            return "dir"
        }
        TEST_FILE_SYMLINK => {
            return "symlink"
        }
        TEST_FILE_JUNCTION => {
            return "junction"
        }
        TEST_FILE_ERROR => {
            return "error"
        }
        _ => {
            return fmt::sprintf("testFileKind(%d)", kind)
        }
    }
}

function (kind: TestFileKind).is_link() -> boolean {
    return kind == TEST_FILE_SYMLINK or kind == TEST_FILE_JUNCTION
}

// TestFileRef is a kind of reference to a file.
// Many path names can refer to the same file: f, ./f, /abs/path/to/f, somedir/../f, etc.
// A testFileRef describes some form of reference.
struct TestFileRef {
    name: string,
    template: string,
    escapes: boolean,
}

//go:linkname test_file_refs os.testFileRefs
let test_file_refs: [TestFileRef] = [
    TestFileRef { escapes: false, name: "b", template: "BASE" },
    TestFileRef { escapes: false, name: "bs", template: "BASE/" },
    TestFileRef { escapes: false, name: "dpb", template: "DIR/../BASE" },
    TestFileRef { escapes: false, name: "dpbs", template: "DIR/../BASE/" },
    TestFileRef { escapes: true, name: "prb", template: "../ROOT/BASE" },
    TestFileRef { escapes: true, name: "prbs", template: "../ROOT/BASE/" },
    TestFileRef { escapes: true, name: "srb", template: "/ROOT/BASE" },
    TestFileRef { escapes: true, name: "srbs", template: "/ROOT/BASE/" }
]

//go:linkname test_file_limited_refs os.testFileLimitedRefs
// test_file_limited_refs is a smaller set of references which do not exercise path escapes
// (see allTestFileDescs).
let test_file_limited_refs = test_file_refs[0..<2]

// TestFileRef.path creates a path using the template.
// dir is the absolute path to the root directory (which must be named "ROOT").
// base is the name of the target file within the root directory.
function (ref: TestFileRef).path(dir: string, base: string) -> string {
    let mutable p = ref.template
    p = strings::replace_all(p, "BASE", base)
    {
        let (trim, ok) = strings::cut_prefix(p, "/ROOT")
        if ok {
            p = dir + trim
        }
    }
    return p
}

// TestFileRef.has_slash_suffix reports whether the file reference ends in a /.
function (ref: TestFileRef).has_slash_suffix() -> boolean {
    return strings::has_suffix(ref.template, "/")
}

// TestFileDesc is a description of a type of file, combining the kind and reference type.
// Some sample testFileDescs:
// - "name", a plain file.
// - "DIR/../name", a directory
// - "name/", where name is a symlink to "DIR/../target/", where target is a plain file.
struct TestFileDesc {
    kind: TestFileKind,
    ref: TestFileRef,
    target: &TestFileDesc,
}

//go:linkname root_comprehensive os.rootComprehensive
let root_comprehensive = flag::bool_val("root_comprehensive", false, "run many more os.Root test variations (slow, uncertain value)")

//go:linkname create_junction os.createJunction
let mutable create_junction: (&testing::T, string, string) -> unit

//go:linkname all_test_file_descs os.allTestFileDescs
// all_test_file_descs returns an iterator over all the testFileDescs we use in tests.
function all_test_file_descs() -> iter::Seq<TestFileDesc> {
    return function(yield: (TestFileDesc) -> boolean) {
        for ref in test_file_refs {
            {
                let mutable kind: TestFileKind = 0
                while kind < TEST_FILE_MAX {
                    if kind == TEST_FILE_UNUSED or kind.is_link() {
                        kind += 1
                        continue
                    }
                    let desc = TestFileDesc { kind: kind, ref: ref }
                    if not yield(desc) {
                        return
                    }
                    kind += 1
                }
            }
        }
        let mutable refs = test_file_refs
        if not (*root_comprehensive) {
            refs = test_file_limited_refs
        }
        for kind in [TEST_FILE_SYMLINK, TEST_FILE_JUNCTION] {
            if kind == TEST_FILE_JUNCTION and runtime::GOOS != "windows" {
                continue
            }
            for ref in refs {
                {
                    let mutable link_kind: TestFileKind = 0
                    while link_kind < TEST_FILE_MAX {
                        if link_kind == TEST_FILE_UNUSED or link_kind.is_link() {
                            link_kind += 1
                            continue
                        }
                        let mutable link_refs = test_file_refs
                        if not (*root_comprehensive) and link_kind != TEST_FILE_FILE and link_kind != TEST_FILE_DIR {
                            link_refs = test_file_limited_refs
                        }
                        for link_ref in link_refs {
                            let desc = TestFileDesc { kind: kind, ref: ref, target: &TestFileDesc { kind: link_kind, ref: link_ref } }
                            if not yield(desc) {
                                return
                            }
                        }
                        link_kind += 1
                    }
                }
            }
        }
    }
}

// TestFileDesc.string returns the target name.
// These are somewhat cryptic to keep test names short.
// For example, "bsSdpbD" is:
// bs  - "BASE/"
// S   - symlink
// dpb - "DIR/../BASE"
// D   - directory
// So, open "file1/", where file1 is a symlink to "DIR/../file2", where file2 is a directory.
export function (desc: TestFileDesc).string() -> string {
    let mutable s = desc.ref.name + strings::to_upper(desc.kind.string()[..<1])
    if desc.kind.is_link() {
        s += desc.target.string()
    }
    return s
}

// TestFileDesc.escapes reports whether accessing this file escapes the root,
// either because the file name escapes or because some element of a symlink chain escapes.
function (desc: TestFileDesc).escapes() -> boolean {
    if desc.ref.escapes {
        return true
    }
    if desc.kind == TEST_FILE_SYMLINK {
        return desc.target.escapes()
    }
    if desc.kind == TEST_FILE_JUNCTION {
        return true
    }
    return false
}

function (desc: TestFileDesc).lescapes() -> boolean {
    if desc.ref.escapes {
        return true
    }
    if runtime::GOOS == "windows" {
        return false
    }
    if desc.ref.has_slash_suffix() and desc.kind.is_link() {
        return desc.target.escapes()
    }
    return false
}

// TestFileDesc.final_kind reports the kind of the file after following all symlinks.
function (desc: TestFileDesc).final_kind() -> TestFileKind {
    if desc.kind.is_link() {
        return desc.target.final_kind()
    }
    return desc.kind
}

function (desc: TestFileDesc).lfinal_kind() -> TestFileKind {
    when runtime::GOOS is {
        "windows" => {
            if desc.ref.has_slash_suffix() and desc.kind.is_link() and desc.target.kind != TEST_FILE_DIR {
                return TEST_FILE_ERROR
            }
        }
        _ => {
            if desc.ref.has_slash_suffix() and desc.kind.is_link() {
                return desc.target.final_kind()
            }
        }
    }
    return desc.kind
}

function (desc: TestFileDesc).is_error() -> boolean {
    if runtime::GOOS == "js" {
        return false
    }
    let mutable is_error: (TestFileDesc, boolean) -> boolean = nil
    is_error = function(desc: TestFileDesc, mutable has_suffix: boolean) -> boolean {
        if desc.ref.escapes {
            return false
        }
        if desc.ref.has_slash_suffix() {
            has_suffix = true
        }
        when desc.kind is {
            TEST_FILE_DIR => {
                return false
            }
            TEST_FILE_SYMLINK => {
                if runtime::GOOS == "windows" and has_suffix and desc.target.kind != TEST_FILE_DIR {
                    return true
                }
                return is_error(*desc.target, has_suffix)
            }
            TEST_FILE_JUNCTION => {
                if desc.target.kind == TEST_FILE_FILE or (has_suffix and desc.target.kind != TEST_FILE_DIR) {
                    return true
                }
                return is_error(*desc.target, has_suffix)
            }
            _ => {
                return has_suffix
            }
        }
    }
    return is_error(desc, false)
}

function (desc: TestFileDesc).is_symlink_to_dir() -> boolean {
    if not desc.kind.is_link() {
        return false
    }
    if desc.ref.escapes {
        return false
    }
    if desc.kind == TEST_FILE_JUNCTION {
        return true
    }
    if desc.final_kind() == TEST_FILE_DIR {
        return true
    }
    return false
}

// TestFileDesc.any_slash_suffix reports whether any of the names in the file
// (either the initial name, or a symlink target)
// include a trailing /.
function (desc: TestFileDesc).any_slash_suffix() -> boolean {
    let name = desc.ref.template
    if name.length() > 0 and os::is_path_separator(name[name.length() - 1]) {
        return true
    }
    if desc.kind.is_link() {
        return desc.target.any_slash_suffix()
    }
    return false
}

// anySlashSuffix reports whether the name of the file includes a trailing /.
function (desc: TestFileDesc).slash_suffix() -> boolean {
    let name = desc.ref.template
    if name.length() > 0 and os::is_path_separator(name[name.length() - 1]) {
        return true
    }
    return false
}

// TestFileDesc.create creates the file(s) for this descriptor.
// dir is the test root directory.
// base is the base name of the file we will open within the root.
// (If there are symlinks, base is the start of the symlink chain.)
// Tests may create, delete, or move files, which makes it useful to have a way to identify
// and track the files that existed at the start of the test. The token parameter identifies
// which file we're creating. When symlinks are involved, the token is used in creating the
// final, non-symlink file.
function (desc: TestFileDesc).create(mutable t: &testing::T, dir: string, base: string, token: string) -> os::FileInfo {
    let mutable fi: os::FileInfo = nil
    let path = filepath::join(dir, base)
    when desc.kind is {
        TEST_FILE_ABSENT => {
        }
        TEST_FILE_FILE => {
            {
                let err = os::write_file(path, token as [byte], 0o666)
                if err != nil {
                    t.fatal(err)
                }
            }
        }
        TEST_FILE_DIR => {
            {
                let err = os::mkdir(path, 0o777)
                if err != nil {
                    t.fatal(err)
                }
            }
        }
        TEST_FILE_SYMLINK => {
            if runtime::GOOS == "plan9" {
                t.skip("symlinks not supported on " + runtime::GOOS)
            }
            let linktarget = desc.target.ref.path(dir, "s_" + base)
            if runtime::GOOS == "wasip1" and filepath::is_abs(linktarget) {
                t.skip("absolute link targets not supported on " + runtime::GOOS)
            }
            fi = desc.target.create(t, dir, "s_" + base, token)
            {
                let err = os::symlink(linktarget, path)
                if err != nil {
                    t.fatal(err)
                }
            }
        }
        TEST_FILE_JUNCTION => {
            if runtime::GOOS != "windows" {
                t.skip("junctions not supported on " + runtime::GOOS)
            }
            let linktarget = desc.target.ref.path(dir, "s_" + base)
            fi = desc.target.create(t, dir, "s_" + base, token)
            create_junction(t, path, linktarget)
        }
        _ => {
            t.fatalf("can't create file of kind: %v", desc.kind)
        }
    }
    if desc.kind == TEST_FILE_FILE or desc.kind == TEST_FILE_DIR {
        let mutable err: Error = nil
        (fi, err) = os::lstat(path)
        if err != nil {
            t.fatal(err)
        }
    }
    return fi
}

// testRootDescribeFile returns a string identifying a file.
// It returns "" if f is nil.
// It returns "source" or "target" if f is the source or target file in the test.
// Otherwise, it returns "unknown file".
function (test: &RootMultiTest).describe_file(mutable t: &testing::T, mutable f: &os::File) -> string {
    if f == nil {
        return ""
    }
    let (fi, err) = f.stat()
    if err != nil {
        t.fatal(err)
    }
    when {
        os::same_file(fi, test.source_info) => {
            return "source"
        }
        os::same_file(fi, test.target_info) => {
            return "target"
        }
        _ => {
            return "unknown file"
        }
    }
}

//go:linkname dir_tree_contents os.dirTreeContents
// dir_tree_contents returns a description of the contents of directory.
// For example:
// drwxrwxrwx dir/
// -rw-rw-rw- dir/file "file contents"
// Lrw-rw-rw- symlink => dir/file
function dir_tree_contents(mutable t: &testing::T, dir: string) -> [string] {
    let mutable contents: [string] = nil
    let (mutable root, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    fs::walk_dir(root.fs(), ".", function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if path == "." {
            return nil
        }
        let mutable info: fs::FileInfo = nil
        (info, err) = d.info()
        if err != nil {
            t.fatal(err)
        }
        let mutable ent = info.mode().string() + " " + path
        when d.type() is {
            fs::MODE_DIR => {
                ent += "/"
            }
            fs::MODE_SYMLINK | fs::MODE_IRREGULAR => {
                let (mutable target, err) = root.readlink(path)
                if err != nil {
                    t.fatal(err)
                }
                if filepath::is_abs(target) {
                    let (rel_path, err) = filepath::rel(dir, target)
                    if err == nil and filepath::is_local(rel_path) {
                        target = "/.../" + rel_path
                    }
                }
                ent += " => " + target
            }
            _ => {
                let (f, err) = root.open(path)
                if err != nil {
                    ent += " (unreadable)"
                } else {
                    let (content, err) = io::read_all(f)
                    if err != nil {
                        t.fatal(err)
                    }
                    ent += fmt::sprintf(" %q", content)
                }
            }
        }
        contents = contents.appending(ent)
        return nil
    })
    return contents
}

//go:linkname test_root_multi_open os.TestRootMultiOpen
// test_root_multi_open tests os.Root.Open.
// This also serves as a prototypical example of using rootMultiTest
// (see also the doc comment on rootMultiTest above).
export function test_root_multi_open(t: &testing::T) {
    run_root_multi_test(t, function(mutable t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable open = os::open
        if test.root != nil {
            open = test.root.open
        }
        test.set_op("Open(%q)", test.target_path)
        let (mutable f, got_err) = open(test.target_path)
        if got_err == nil {
            defer f.close()
        }
        let got = test.describe_file(t, f)
        when {
            test.target.is_error() => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.escapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.final_kind() == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
                {
                    let want = "target"
                    if got != want {
                        t.fatalf("opened file %q, want %q", got, want)
                    }
                }
            }
        }
        return (got, got_err)
    })
}

//go:linkname test_root_multi_chmod os.TestRootMultiChmod
export function test_root_multi_chmod(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Chmod not supported on " + runtime::GOOS)
    }
    run_root_multi_test(t, function(mutable t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable chmod = os::chmod
        let mutable stat = os::stat
        let mutable lstat = os::lstat
        if test.root != nil {
            chmod = test.root.chmod
            stat = test.root.stat
            lstat = test.root.lstat
        }
        let mutable want_mode = 0o500 as os::FileMode
        if runtime::GOOS == "windows" {
            want_mode = 0o444
        }
        t.cleanup(function() {
            chmod(test.target_path, 0o700)
        })
        test.set_op("Chmod(%q, %o)", test.target_path, want_mode)
        let got_err = chmod(test.target_path, want_mode)
        let mutable escapes = test.target.escapes()
        let mutable target_kind = test.target.final_kind()
        if runtime::GOOS == "windows" {
            stat = lstat
            escapes = test.target.ref.escapes
            target_kind = test.target.kind
        }
        let mutable got_mode: fs::FileMode = 0
        when {
            test.root != nil and escapes => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            target_kind == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
                let (fi, err) = stat(test.target_path)
                if err != nil {
                    t.fatalf("could not stat target: %v", err)
                }
                if runtime::GOOS == "windows" and not fi.mode().is_regular() {
                    break
                }
                got_mode = fi.mode() & fs::MODE_PERM
                if got_mode != want_mode {
                    t.fatalf("file %q:\ngot mode:  %v\nwant mode: %v", test.target_path, got_mode, want_mode)
                }
            }
        }
        if runtime::GOOS == "windows" and test.root == nil and got_err != nil {
            return ("", err_skip_root_consistency_check)
        }
        return (got_mode.string(), got_err)
    })
}

//go:linkname test_root_multi_create os.TestRootMultiCreate
export function test_root_multi_create(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable create = os::create
        if test.root != nil {
            create = test.root.create
        }
        test.set_op("Create(%q)", test.target_path)
        let (mutable f, got_err) = create(test.target_path)
        if got_err == nil {
            defer f.close()
        }
        when {
            test.target.is_error() => {
                test.want_error(t, got_err, err_any)
            }
            runtime::GOOS == "windows" and test.target.is_symlink_to_dir() => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.escapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            _ => {
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_link os.TestRootMultiLink
export function test_root_multi_link(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        when os::getenv("GOWASIRUNTIME") is {
            "" | "wasmtime" => {
                t.skip("test seems to tickle a wasmtime bug")
            }
        }
    }
    testenv::must_have_link(t)
    run_root_multi_test2(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable rename = os::link
        if test.root != nil {
            rename = test.root.link
        }
        test.set_op("Link(%q, %q)", test.source_path, test.target_path)
        let got_err = rename(test.source_path, test.target_path)
        when {
            test.root != nil and test.source.lescapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.source.lfinal_kind() == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.source.kind.is_link() => {
                return ("", err_skip_root_consistency_check)
            }
            test.source.slash_suffix() and test.source.lfinal_kind() != TEST_FILE_DIR => {
                test.want_error(t, got_err, err_any)
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_lstat os.TestRootMultiLstat
export function test_root_multi_lstat(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable lstat = os::lstat
        if test.root != nil {
            lstat = test.root.lstat
        }
        test.set_op("Lstat(%q)", test.target_path)
        let (got_stat, got_err) = lstat(test.target_path)
        let mutable result = ""
        if got_stat != nil {
            result = got_stat.mode().string()
        }
        let mutable escapes = test.target.lescapes()
        let mutable final_kind = test.target.lfinal_kind()
        if runtime::GOOS == "windows" and test.target.ref.has_slash_suffix() {
            escapes = test.target.escapes()
            final_kind = test.target.final_kind()
        }
        when {
            test.root != nil and escapes => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.kind == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            final_kind == TEST_FILE_SYMLINK => {
                test.want_error(t, got_err, nil)
                {
                    let got = got_stat.mode().type()
                    let want = fs::MODE_SYMLINK
                    if got != want {
                        test.errorf(t, "got mode %v, want %v", got, want)
                    }
                }
            }
            final_kind == TEST_FILE_JUNCTION => {
                test.want_error(t, got_err, nil)
                {
                    let got = got_stat.mode().type()
                    let want = fs::MODE_IRREGULAR
                    if got != want {
                        test.errorf(t, "got mode %v, want %v", got, want)
                    }
                }
            }
            got_err != nil => {
            }
            _ => {
                if not os::same_file(got_stat, test.target_info) {
                    test.errorf(t, "stat result is not for target file; want it to be")
                }
            }
        }
        return (result, got_err)
    })
}

//go:linkname test_root_multi_mkdir os.TestRootMultiMkdir
export function test_root_multi_mkdir(t: &testing::T) {
    run_root_multi_test(t, function(mutable t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable mkdir = os::mkdir
        let mutable stat = os::stat
        if test.root != nil {
            mkdir = test.root.mkdir
            stat = test.root.stat
        }
        test.set_op("Mkdir(%q, 0o777)", test.target_path)
        let got_err = mkdir(test.target_path, 0o777)
        when {
            test.root != nil and test.target.ref.escapes => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.slash_suffix() and test.target.kind.is_link() => {
                if test.root != nil and test.target.escapes() {
                    test.want_error(t, got_err, err_any)
                }
                if runtime::GOOS == "openbsd" {
                    return ("", err_skip_root_consistency_check)
                }
            }
            test.target.kind != TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            _ => {
                test.want_error(t, got_err, nil)
                let (fi, err) = stat(test.target_path)
                if err != nil {
                    t.fatalf("could not stat target: %v", err)
                }
                if not fi.is_dir() {
                    t.fatalf("%q: not a directory, expected it to be", test.target_path)
                }
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_mkdir_all_shallow os.TestRootMultiMkdirAllShallow
export function test_root_multi_mkdir_all_shallow(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, test: &RootMultiTest) -> (string, Error) {
        return test_root_multi_mkdir_all(t, test, test.target_path)
    })
}

//go:linkname test_root_multi_mkdir_all_deep os.TestRootMultiMkdirAllDeep
export function test_root_multi_mkdir_all_deep(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, test: &RootMultiTest) -> (string, Error) {
        let mutable target_path = test.target_path
        if target_path.length() > 0 and os::is_path_separator(target_path[target_path.length() - 1]) {
            target_path += "a/b/"
        } else {
            target_path += "/a/b"
        }
        return test_root_multi_mkdir_all(t, test, target_path)
    })
}

//go:linkname test_root_multi_mkdir_all os.testRootMultiMkdirAll
function test_root_multi_mkdir_all(t: &testing::T, mutable test: &RootMultiTest, target_path: string) -> (string, Error) {
    let mutable mkdir_all = os::mkdir_all
    if test.root != nil {
        mkdir_all = test.root.mkdir_all
    }
    test.set_op("MkdirAll(%q, 0o777)", target_path)
    let got_err = mkdir_all(target_path, 0o777)
    when {
        test.root != nil and test.target.lescapes() => {
            test.want_error(t, got_err, os::err_path_escapes)
        }
        test.root != nil and test.target.escapes() => {
            test.want_error(t, got_err, err_any)
            return ("", err_skip_root_consistency_check)
        }
        test.root != nil and test.target.kind.is_link() and test.target.target.kind == TEST_FILE_ABSENT and target_path != test.target_path => {
            return ("", err_skip_root_consistency_check)
        }
        _ => {
        }
    }
    return ("", got_err)
}

//go:linkname test_root_multi_rename os.TestRootMultiRename
export function test_root_multi_rename(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        when os::getenv("GOWASIRUNTIME") is {
            "" | "wasmtime" => {
                t.skip("test seems to tickle a wasmtime bug")
            }
        }
    }
    run_root_multi_test2(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable rename = os::rename
        if test.root != nil {
            rename = test.root.rename
        }
        test.set_op("Rename(%q, %q)", test.source_path, test.target_path)
        let got_err = rename(test.source_path, test.target_path)
        if runtime::GOOS == "windows" and (test.source.final_kind() != test.target.final_kind() or test.source.kind.is_link() or test.target.kind.is_link()) {
            return ("", err_skip_root_consistency_check)
        }
        when {
            test.root != nil and test.source.lescapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.source.lfinal_kind() == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.source.slash_suffix() and test.source.lfinal_kind() != TEST_FILE_DIR and runtime::GOOS != "js" => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.lescapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            runtime::GOOS == "plan9" => {
            }
            test.target.lfinal_kind() == TEST_FILE_DIR => {
                test.want_error(t, got_err, err_any)
            }
            test.source.lfinal_kind() == TEST_FILE_DIR and test.target.lfinal_kind() != TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.source.any_slash_suffix() or test.target.any_slash_suffix() => {
                if runtime::GOOS == "openbsd" {
                    return ("", err_skip_root_consistency_check)
                }
            }
            _ => {
                test.want_error(t, got_err, nil)
            }
        }
        if runtime::GOOS == "linux" and (test.source.slash_suffix() or test.target.slash_suffix()) {
            return ("", err_skip_root_consistency_check)
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_read_file os.TestRootMultiReadFile
export function test_root_multi_read_file(t: &testing::T) {
    run_root_multi_test(t, function(mutable t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable read_file = os::read_file
        if test.root != nil {
            read_file = test.root.read_file
        }
        test.set_op("ReadFile(%q)", test.target_path)
        let (data, got_err) = read_file(test.target_path)
        let mutable got: string = ""
        if got_err == nil {
            got = data as string
        }
        when {
            test.target.is_error() => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.escapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.final_kind() == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            runtime::GOOS == "plan9" => {
            }
            runtime::GOOS == "netbsd" => {
                return ("", got_err)
            }
            test.target.final_kind() == TEST_FILE_DIR => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
                {
                    let want = "target"
                    if got != want {
                        t.fatalf("read file content %q, want %q", got, want)
                    }
                }
            }
        }
        return (got, got_err)
    })
}

//go:linkname test_root_multi_stat os.TestRootMultiStat
export function test_root_multi_stat(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable stat = os::stat
        if test.root != nil {
            stat = test.root.stat
        }
        test.set_op("Stat(%q)", test.target_path)
        let (got_stat, got_err) = stat(test.target_path)
        when {
            test.target.is_error() => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.escapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.final_kind() == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
                if not os::same_file(got_stat, test.target_info) {
                    test.errorf(t, "stat result is not for target file; want it to be")
                }
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_remove os.TestRootMultiRemove
export function test_root_multi_remove(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable remove = os::remove
        if test.root != nil {
            remove = test.root.remove
        }
        test.set_op("Remove(%q)", test.target_path)
        let got_err = remove(test.target_path)
        when {
            test.root != nil and test.target.lescapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.kind == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
                if runtime::GOOS == "linux" {
                    return ("", err_skip_root_consistency_check)
                }
            }
            _ => {
                test.want_error(t, got_err, nil)
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_remove_all os.TestRootMultiRemoveAll
export function test_root_multi_remove_all(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable remove_all = os::remove_all
        if test.root != nil {
            remove_all = test.root.remove_all
        }
        test.set_op("RemoveAll(%q)", test.target_path)
        let got_err = remove_all(test.target_path)
        when {
            test.root != nil and test.target.ref.escapes => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.any_slash_suffix() => {
                return ("", err_skip_root_consistency_check)
            }
            _ => {
                test.want_error(t, got_err, nil)
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_chtimes os.TestRootMultiChtimes
export function test_root_multi_chtimes(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable chtimes = os::chtimes
        if test.root != nil {
            chtimes = test.root.chtimes
        }
        let now = time::now()
        test.set_op("Chtimes(%q, %v, %v)", test.target_path, now, now)
        let got_err = chtimes(test.target_path, now, now)
        when {
            test.target.is_error() => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.escapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.final_kind() == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_readlink os.TestRootMultiReadlink
export function test_root_multi_readlink(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable readlink = os::readlink
        if test.root != nil {
            readlink = test.root.readlink
        }
        test.set_op("Readlink(%q)", test.target_path)
        let (mutable got, got_err) = readlink(test.target_path)
        {
            let (suffix, ok) = strings::cut_prefix(got, test.dir)
            if ok {
                got = "/..." + suffix
            }
        }
        when {
            test.root != nil and test.target.lescapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            not test.target.kind.is_link() => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
            }
        }
        return (got, got_err)
    })
}

//go:linkname test_root_multi_write_file os.TestRootMultiWriteFile
export function test_root_multi_write_file(t: &testing::T) {
    run_root_multi_test(t, function(t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable write_file = os::write_file
        if test.root != nil {
            write_file = test.root.write_file
        }
        test.set_op("WriteFile(%q, ...)", test.target_path)
        let got_err = write_file(test.target_path, "data" as [byte], 0o666)
        when {
            test.target.is_error() => {
                test.want_error(t, got_err, err_any)
            }
            runtime::GOOS == "windows" and test.target.is_symlink_to_dir() => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.escapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.final_kind() == TEST_FILE_DIR => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
            }
        }
        return ("", got_err)
    })
}

//go:linkname test_root_multi_open_file os.TestRootMultiOpenFile
export function test_root_multi_open_file(t: &testing::T) {
    run_root_multi_test(t, function(mutable t: &testing::T, mutable test: &RootMultiTest) -> (string, Error) {
        let mutable open_file = os::open_file
        if test.root != nil {
            open_file = test.root.open_file
        }
        test.set_op("OpenFile(%q, O_RDONLY, 0)", test.target_path)
        let (mutable f, got_err) = open_file(test.target_path, os::O_RDONLY, 0)
        if got_err == nil {
            defer f.close()
        }
        let got = test.describe_file(t, f)
        when {
            test.target.is_error() => {
                test.want_error(t, got_err, err_any)
            }
            test.root != nil and test.target.escapes() => {
                test.want_error(t, got_err, os::err_path_escapes)
            }
            test.target.final_kind() == TEST_FILE_ABSENT => {
                test.want_error(t, got_err, err_any)
            }
            test.target.any_slash_suffix() => {
            }
            _ => {
                test.want_error(t, got_err, nil)
                {
                    let want = "target"
                    if got != want {
                        t.fatalf("opened file %q, want %q", got, want)
                    }
                }
            }
        }
        return (got, got_err)
    })
}
