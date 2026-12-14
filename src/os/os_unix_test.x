// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/os/os_unix_test.go
module os_test

import internal.testenv
import io
import os as .
import path.filepath
import runtime
import strings
import syscall
import testing
import time
import unsafe as _

function init() {
    is_readonly_error = function(err: Error) -> boolean {
        return err == syscall::EROFS
    }
}

// For TestRawConnReadWrite.
alias SyscallDescriptor = integer

//go:linkname check_uid_gid os.checkUidGid
function check_uid_gid(mutable t: &testing::T, path: string, uid: integer, gid: integer) {
    let (dir, err) = lstat(path)
    if err != nil {
        t.fatalf("Lstat %q (looking for uid/gid %d/%d): %s", path, uid, gid, err)
    }
    let sys = assert_as<&syscall::Stat_t>(dir.sys())
    if sys.uid as integer != uid {
        t.errorf("Lstat %q: uid %d want %d", path, sys.uid, uid)
    }
    if sys.gid as integer != gid {
        t.errorf("Lstat %q: gid %d want %d", path, sys.gid, gid)
    }
}

//go:linkname test_chown os.TestChown
export function test_chown(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("file ownership not supported on " + runtime::GOOS)
    }
    t.parallel()
    let mutable f = new_file_local(t)
    let (dir, mutable err) = f.stat()
    if err != nil {
        t.fatalf("stat %s: %s", f.name(), err)
    }
    let gid = getgid()
    t.log("gid:", gid)
    {
        err = chown(f.name(), -1, gid)
        if err != nil {
            t.fatalf("chown %s -1 %d: %s", f.name(), gid, err)
        }
    }
    let sys = assert_as<&syscall::Stat_t>(dir.sys())
    check_uid_gid(t, f.name(), sys.uid as integer, gid)
    let mutable groups: [integer] = nil
    (groups, err) = getgroups()
    if err != nil {
        t.fatal(err)
    }
    t.log("groups: ", groups)
    for g in groups {
        {
            err = chown(f.name(), -1, g)
            if err != nil {
                if testenv::syscall_is_not_supported(err) {
                    t.logf("chown %s -1 %d: %s (error ignored)", f.name(), g, err)
                    check_uid_gid(t, f.name(), sys.uid as integer, gid)
                    continue
                }
                t.fatalf("chown %s -1 %d: %s", f.name(), g, err)
            }
        }
        check_uid_gid(t, f.name(), sys.uid as integer, g)
        {
            err = f.chown(-1, gid)
            if err != nil {
                t.fatalf("fchown %s -1 %d: %s", f.name(), gid, err)
            }
        }
        check_uid_gid(t, f.name(), sys.uid as integer, gid)
    }
}

//go:linkname test_file_chown os.TestFileChown
export function test_file_chown(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("file ownership not supported on " + runtime::GOOS)
    }
    t.parallel()
    let mutable f = new_file_local(t)
    let (dir, mutable err) = f.stat()
    if err != nil {
        t.fatalf("stat %s: %s", f.name(), err)
    }
    let gid = getgid()
    t.log("gid:", gid)
    {
        err = f.chown(-1, gid)
        if err != nil {
            t.fatalf("fchown %s -1 %d: %s", f.name(), gid, err)
        }
    }
    let sys = assert_as<&syscall::Stat_t>(dir.sys())
    check_uid_gid(t, f.name(), sys.uid as integer, gid)
    let mutable groups: [integer] = nil
    (groups, err) = getgroups()
    if err != nil {
        t.fatal(err)
    }
    t.log("groups: ", groups)
    for g in groups {
        {
            err = f.chown(-1, g)
            if err != nil {
                if testenv::syscall_is_not_supported(err) {
                    t.logf("chown %s -1 %d: %s (error ignored)", f.name(), g, err)
                    check_uid_gid(t, f.name(), sys.uid as integer, gid)
                    continue
                }
                t.fatalf("fchown %s -1 %d: %s", f.name(), g, err)
            }
        }
        check_uid_gid(t, f.name(), sys.uid as integer, g)
        {
            err = f.chown(-1, gid)
            if err != nil {
                t.fatalf("fchown %s -1 %d: %s", f.name(), gid, err)
            }
        }
        check_uid_gid(t, f.name(), sys.uid as integer, gid)
    }
}

//go:linkname test_lchown os.TestLchown
export function test_lchown(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let mutable f = new_file_local(t)
    let (dir, mutable err) = f.stat()
    if err != nil {
        t.fatalf("stat %s: %s", f.name(), err)
    }
    let linkname = f.name() + "2"
    {
        let err = symlink(f.name(), linkname)
        if err != nil {
            if runtime::GOOS == "android" and is_permission(err) {
                t.skip("skipping test on Android; permission error creating symlink")
            }
            t.fatalf("link %s -> %s: %v", f.name(), linkname, err)
        }
    }
    defer remove(linkname)
    let gid = getgid()
    t.log("gid:", gid)
    {
        err = lchown(linkname, -1, gid)
        if err != nil {
            {
                let (err, ok) = try_as<&PathError>(err)
                if ok and err.err == syscall::ENOSYS {
                    t.skip("lchown is unavailable")
                }
            }
            t.fatalf("lchown %s -1 %d: %s", linkname, gid, err)
        }
    }
    let sys = assert_as<&syscall::Stat_t>(dir.sys())
    check_uid_gid(t, linkname, sys.uid as integer, gid)
    let mutable groups: [integer] = nil
    (groups, err) = getgroups()
    if err != nil {
        t.fatal(err)
    }
    t.log("groups: ", groups)
    for g in groups {
        {
            err = lchown(linkname, -1, g)
            if err != nil {
                if testenv::syscall_is_not_supported(err) {
                    t.logf("lchown %s -1 %d: %s (error ignored)", f.name(), g, err)
                    check_uid_gid(t, f.name(), sys.uid as integer, gid)
                    continue
                }
                t.fatalf("lchown %s -1 %d: %s", linkname, g, err)
            }
        }
        check_uid_gid(t, linkname, sys.uid as integer, g)
        check_uid_gid(t, f.name(), sys.uid as integer, sys.gid as integer)
        {
            err = lchown(linkname, -1, gid)
            if err != nil {
                t.fatalf("lchown %s -1 %d: %s", f.name(), gid, err)
            }
        }
    }
}

//go:linkname test_readdir_remove_race os.TestReaddirRemoveRace
// Issue 16919: Readdir must return a non-empty slice or an error.
export function test_readdir_remove_race(mutable t: &testing::T) {
    set_stat_hook(t, function(f: &File, name: string) -> (FileInfo, Error) {
        if strings::has_suffix(name, "some-file") {
            return (nil, err_not_exist)
        }
        return (nil, nil)
    })
    let dir = t.temp_dir()
    {
        let err = write_file(filepath::join(dir, "some-file"), "hello" as [byte], 0o644)
        if err != nil {
            t.fatal(err)
        }
    }
    let (mutable d, mutable err) = open(dir)
    if err != nil {
        t.fatal(err)
    }
    defer d.close()
    let mutable fis: [os::FileInfo] = nil
    (fis, err) = d.readdir(2)
    if fis.length() == 0 and err == nil {
        t.fatal("Readdir = empty slice & err == nil")
    }
    if fis.length() != 0 or err != io::eof {
        t.errorf("Readdir = %d entries: %v; want 0, io.EOF", fis.length(), err)
        for (i, fi) in fis {
            t.errorf("  entry[%d]: %q, %v", i, fi.name(), fi.mode())
        }
        t.fail_now()
    }
}

//go:linkname test_mkdir_sticky_umask os.TestMkdirStickyUmask
// Issue 23120: respect umask when doing Mkdir with the sticky bit
export function test_mkdir_sticky_umask(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("file permissions not supported on " + runtime::GOOS)
    }
    const UMASK = 0o077
    let dir = t.temp_dir()
    let old_umask = syscall::umask(UMASK)
    defer syscall::umask(old_umask)
    let control = filepath::join(dir, "control")
    {
        let err = mkdir(control, 0o755)
        if err != nil {
            t.fatal(err)
        }
    }
    let (cfi, mutable err) = stat(control)
    if err != nil {
        t.fatal(err)
    }
    let p = filepath::join(dir, "dir1")
    {
        let err = mkdir(p, MODE_STICKY | 0o755)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = stat(p)
    if err != nil {
        t.fatal(err)
    }
    let got = fi.mode()
    let want = cfi.mode() | MODE_STICKY
    if got != want {
        t.errorf("Mkdir(_, ModeSticky|0755) created dir with mode %v; want %v", got, want)
    }
}

//go:linkname new_file_test os.newFileTest
// See also issues: 22939, 24331
function new_file_test(mutable t: &testing::T, blocking: boolean) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.skipf("syscall.Pipe is not available on %s.", runtime::GOOS)
    }
    let p = ([integer])::with_length(2)
    {
        let err = syscall::pipe(p)
        if err != nil {
            t.fatalf("pipe: %v", err)
        }
    }
    defer syscall::close(p[1])
    if not blocking {
        {
            let err = syscall::set_nonblock(p[0], true)
            if err != nil {
                syscall::close(p[0])
                t.fatalf("SetNonblock: %v", err)
            }
        }
    }
    let mutable file = new_file(p[0] as uintptr, "notapipe")
    if file == nil {
        syscall::close(p[0])
        t.fatalf("failed to convert fd to file!")
    }
    defer file.close()
    let mutable time_to_write = 100 * time::MILLISECOND
    let time_to_deadline = 1 * time::MILLISECOND
    if not blocking {
        time_to_write = 1 * time::SECOND
    }
    let b = ([byte])::with_length(1)
    let mutable timer = time::after_func(time_to_write, function() {
        syscall::write(p[1], "a" as [byte])
    })
    defer timer.stop()
    file.set_read_deadline(time::now().add(time_to_deadline))
    let (_, err) = file.read(b)
    if not blocking {
        if not is_deadline_exceeded(err) {
            t.fatalf("No timeout reading from file: %v", err)
        }
    } else {
        if err != nil {
            t.fatalf("Error reading from file: %v", err)
        }
    }
}

//go:linkname test_new_file_block os.TestNewFileBlock
export function test_new_file_block(mutable t: &testing::T) {
    t.parallel()
    new_file_test(t, true)
}

//go:linkname test_new_file_non_block os.TestNewFileNonBlock
export function test_new_file_non_block(mutable t: &testing::T) {
    t.parallel()
    new_file_test(t, false)
}

//go:linkname test_new_file_invalid os.TestNewFileInvalid
export function test_new_file_invalid(mutable t: &testing::T) {
    t.parallel()
    const NEG_ONE = ~(0 as uintptr)
    {
        let f = new_file(NEG_ONE, "invalid")
        if f != nil {
            t.errorf("NewFile(-1) got %v want nil", f)
        }
    }
}

//go:linkname test_split_path os.TestSplitPath
export function test_split_path(mutable t: &testing::T) {
    t.parallel()
    for tt in [
        struct { path: string, want_dir: string, want_base: string } { path: "a", want_dir: ".", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "a/", want_dir: ".", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "a//", want_dir: ".", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "a/b", want_dir: "a", want_base: "b" },
        struct { path: string, want_dir: string, want_base: string } { path: "a/b/", want_dir: "a", want_base: "b" },
        struct { path: string, want_dir: string, want_base: string } { path: "a/b/c", want_dir: "a/b", want_base: "c" },
        struct { path: string, want_dir: string, want_base: string } { path: "/a", want_dir: "/", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "/a/", want_dir: "/", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "/a/b", want_dir: "/a", want_base: "b" },
        struct { path: string, want_dir: string, want_base: string } { path: "/a/b/", want_dir: "/a", want_base: "b" },
        struct { path: string, want_dir: string, want_base: string } { path: "/a/b/c", want_dir: "/a/b", want_base: "c" },
        struct { path: string, want_dir: string, want_base: string } { path: "//a", want_dir: "/", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "//a/", want_dir: "/", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "///a", want_dir: "/", want_base: "a" },
        struct { path: string, want_dir: string, want_base: string } { path: "///a/", want_dir: "/", want_base: "a" }
    ] {
        {
            let (dir, base) = split_path(tt.path)
            if dir != tt.want_dir or base != tt.want_base {
                t.errorf("splitPath(%q) = %q, %q, want %q, %q", tt.path, dir, base, tt.want_dir, tt.want_base)
            }
        }
    }
}

//go:linkname test_issue60181 os.TestIssue60181
// Test that copying to files opened with O_APPEND works and
// the copy_file_range syscall isn't used on Linux.
// Regression test for go.dev/issue/60181
export function test_issue60181(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let want = "hello gopher"
    let (mutable a, mutable err) = create_temp(".", "a")
    if err != nil {
        t.fatal(err)
    }
    a.write_string(want[..<5])
    a.close()
    let mutable b: &os::File = nil
    (b, err) = create_temp(".", "b")
    if err != nil {
        t.fatal(err)
    }
    b.write_string(want[5..])
    b.close()
    let mutable afd: integer = 0
    (afd, err) = syscall::open(a.name(), syscall::O_RDWR | syscall::O_APPEND, 0)
    if err != nil {
        t.fatal(err)
    }
    let mutable bfd: integer = 0
    (bfd, err) = syscall::open(b.name(), syscall::O_RDONLY, 0)
    if err != nil {
        t.fatal(err)
    }
    let mutable aa = new_file(afd as uintptr, a.name())
    defer aa.close()
    let mutable bb = new_file(bfd as uintptr, b.name())
    defer bb.close()
    (_, err) = io::copy(aa, bb)
    if err != nil {
        t.fatal(err)
    }
    let mutable buf: [byte] = nil
    (buf, err) = read_file(aa.name())
    if err != nil {
        t.fatal(err)
    }
    {
        let got = buf as string
        if got != want {
            t.errorf("files not concatenated: got %q, want %q", got, want)
        }
    }
}
