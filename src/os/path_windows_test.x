// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/path_windows_test.go
module os_test

import fmt
import internal.syscall.windows
import internal.testenv
import os
import path.filepath
import strings
import syscall
import testing
import unsafe as _

//go:linkname test_add_extended_prefix os.TestAddExtendedPrefix
export function test_add_extended_prefix(mutable t: &testing::T) {
    let (mutable cwd, err) = os::getwd()
    if err != nil {
        t.fatal("cannot get cwd")
    }
    let drive = strings::to_lower(filepath::volume_name(cwd))
    cwd = strings::to_lower(cwd[drive.length() + 1..])
    let very_long = "l" + strings::repeat("o", 500) + "ng"
    for test in [
        struct { in: string, want: string } { in: "C:\\long\\foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:/long/foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:\\\\\\long///foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:\\long\\.\\foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:\\long\\..\\foo.txt", want: "\\\\?\\C:\\foo.txt" },
        struct { in: string, want: string } { in: "C:\\long\\..\\..\\foo.txt", want: "\\\\?\\C:\\foo.txt" },
        struct { in: string, want: string } { in: "C:long\\foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:long/foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:long///foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:long\\.\\foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "C:long\\..\\foo.txt", want: "\\\\?\\C:\\cwd\\foo.txt" },
        struct { in: string, want: string } { in: "\\long\\foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "/long/foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\long///foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\long\\.\\foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\long\\..\\foo.txt", want: "\\\\?\\C:\\foo.txt" },
        struct { in: string, want: string } { in: "long\\foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "long/foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "long///foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "long\\.\\foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "long\\..\\foo.txt", want: "\\\\?\\C:\\cwd\\foo.txt" },
        struct { in: string, want: string } { in: ".\\long\\foo.txt", want: "\\\\?\\C:\\cwd\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\\\srv\\share\\long", want: "\\\\?\\UNC\\srv\\share\\long" },
        struct { in: string, want: string } { in: "//srv/share/long", want: "\\\\?\\UNC\\srv\\share\\long" },
        struct { in: string, want: string } { in: "/\\srv/share/long", want: "\\\\?\\UNC\\srv\\share\\long" },
        struct { in: string, want: string } { in: "\\\\srv\\share\\long\\", want: "\\\\?\\UNC\\srv\\share\\long\\" },
        struct { in: string, want: string } { in: "\\\\srv\\share\\bar\\.\\long", want: "\\\\?\\UNC\\srv\\share\\bar\\long" },
        struct { in: string, want: string } { in: "\\\\srv\\share\\bar\\..\\long", want: "\\\\?\\UNC\\srv\\share\\long" },
        struct { in: string, want: string } { in: "\\\\srv\\share\\bar\\..\\..\\long", want: "\\\\?\\UNC\\srv\\share\\long" },
        struct { in: string, want: string } { in: "\\\\.\\C:\\long\\foo.txt", want: "\\\\.\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "//./C:/long/foo.txt", want: "\\\\.\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "/\\./C:/long/foo.txt", want: "\\\\.\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\\\.\\C:\\long///foo.txt", want: "\\\\.\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\\\.\\C:\\long\\.\\foo.txt", want: "\\\\.\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\\\.\\C:\\long\\..\\foo.txt", want: "\\\\.\\C:\\foo.txt" },
        struct { in: string, want: string } { in: "C:\\short.txt", want: "C:\\short.txt" },
        struct { in: string, want: string } { in: "C:\\", want: "C:\\" },
        struct { in: string, want: string } { in: "C:", want: "C:" },
        struct { in: string, want: string } { in: "\\\\srv\\path", want: "\\\\srv\\path" },
        struct { in: string, want: string } { in: "long.txt", want: "\\\\?\\C:\\cwd\\long.txt" },
        struct { in: string, want: string } { in: "C:long.txt", want: "\\\\?\\C:\\cwd\\long.txt" },
        struct { in: string, want: string } { in: "C:\\long\\.\\bar\\baz", want: "\\\\?\\C:\\long\\bar\\baz" },
        struct { in: string, want: string } { in: "C:long\\.\\bar\\baz", want: "\\\\?\\C:\\cwd\\long\\bar\\baz" },
        struct { in: string, want: string } { in: "C:\\long\\..\\bar\\baz", want: "\\\\?\\C:\\bar\\baz" },
        struct { in: string, want: string } { in: "C:long\\..\\bar\\baz", want: "\\\\?\\C:\\cwd\\bar\\baz" },
        struct { in: string, want: string } { in: "C:\\long\\foo\\\\bar\\.\\baz\\\\", want: "\\\\?\\C:\\long\\foo\\bar\\baz\\" },
        struct { in: string, want: string } { in: "C:\\long\\..", want: "\\\\?\\C:\\" },
        struct { in: string, want: string } { in: "C:\\.\\long\\..\\.", want: "\\\\?\\C:\\" },
        struct { in: string, want: string } { in: "\\\\?\\C:\\long\\foo.txt", want: "\\\\?\\C:\\long\\foo.txt" },
        struct { in: string, want: string } { in: "\\\\?\\C:\\long/foo.txt", want: "\\\\?\\C:\\long/foo.txt" }
    ] {
        let mutable in = strings::replace_all(test.in, "long", very_long)
        in = strings::to_lower(in)
        in = strings::replace_all(in, "c:", drive)
        let mutable want = strings::replace_all(test.want, "long", very_long)
        want = strings::to_lower(want)
        want = strings::replace_all(want, "c:", drive)
        want = strings::replace_all(want, "cwd", cwd)
        let mutable got = os::add_extended_prefix(in)
        got = strings::to_lower(got)
        if got != want {
            in = strings::replace_all(in, very_long, "long")
            got = strings::replace_all(got, very_long, "long")
            want = strings::replace_all(want, very_long, "long")
            t.errorf("addExtendedPrefix(%#q) = %#q; want %#q", in, got, want)
        }
    }
}

//go:linkname test_mkdir_all_long_path os.TestMkdirAllLongPath
export function test_mkdir_all_long_path(mutable t: &testing::T) {
    t.parallel()
    let tmp_dir = t.temp_dir()
    let mutable path = tmp_dir
    {
        let mutable i = 0
        while i < 100 {
            path += "\\another-path-component"
            i += 1
        }
    }
    {
        let err = os::mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll(%q) failed; %v", path, err)
        }
    }
    {
        let err = os::remove_all(tmp_dir)
        if err != nil {
            t.fatalf("RemoveAll(%q) failed; %v", tmp_dir, err)
        }
    }
}

//go:linkname test_mkdir_all_extended_length os.TestMkdirAllExtendedLength
export function test_mkdir_all_extended_length(mutable t: &testing::T) {
    t.parallel()
    let mutable tmp_dir = t.temp_dir()
    const PREFIX = "\\\\?\\"
    if tmp_dir.length() < 4 or tmp_dir[..<4] != PREFIX {
        let (full_path, err) = syscall::full_path(tmp_dir)
        if err != nil {
            t.fatalf("FullPath(%q) fails: %v", tmp_dir, err)
        }
        tmp_dir = PREFIX + full_path
    }
    let mutable path = tmp_dir + "\\dir\\"
    {
        let err = os::mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll(%q) failed: %v", path, err)
        }
    }
    path = path + ".\\dir2"
    {
        let err = os::mkdir_all(path, 0o777)
        if err == nil {
            t.fatalf("MkdirAll(%q) should have failed, but did not", path)
        }
    }
}

//go:linkname test_open_root_slash os.TestOpenRootSlash
export function test_open_root_slash(mutable t: &testing::T) {
    t.parallel()
    let tests = ["/", "\\"]
    for test in tests {
        let (mutable dir, err) = os::open(test)
        if err != nil {
            t.fatalf("Open(%q) failed: %v", test, err)
        }
        dir.close()
    }
}

//go:linkname test_mkdir_all_at_root os.testMkdirAllAtRoot
function test_mkdir_all_at_root(mutable t: &testing::T, root: string) {
    let base = fmt::sprintf("%s-%d", t.name(), os::getpid())
    let path = filepath::join(root, base)
    {
        let err = os::mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll(%q) failed: %v", path, err)
        }
    }
    {
        let err = os::remove_all(path)
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_mkdir_all_extended_length_at_root os.TestMkdirAllExtendedLengthAtRoot
export function test_mkdir_all_extended_length_at_root(mutable t: &testing::T) {
    if testenv::builder() == "" {
        t.skipf("skipping non-hermetic test outside of Go builders")
    }
    const PREFIX = "\\\\?\\"
    let mutable vol = filepath::volume_name(t.temp_dir()) + "\\"
    if vol.length() < 4 or vol[..<4] != PREFIX {
        vol = PREFIX + vol
    }
    test_mkdir_all_at_root(t, vol)
}

//go:linkname test_mkdir_all_volume_name_at_root os.TestMkdirAllVolumeNameAtRoot
export function test_mkdir_all_volume_name_at_root(mutable t: &testing::T) {
    if testenv::builder() == "" {
        t.skipf("skipping non-hermetic test outside of Go builders")
    }
    let (vol, mutable err) = syscall::utf16_ptr_from_string(filepath::volume_name(t.temp_dir()) + "\\")
    if err != nil {
        t.fatal(err)
    }
    const MAX_VOL_NAME_LEN = 50
    let mutable buf: [uint16; MAX_VOL_NAME_LEN] = ([uint16; 50])::zero()
    err = windows::get_volume_name_for_volume_mount_point(vol, &buf[0], MAX_VOL_NAME_LEN)
    if err != nil {
        t.fatal(err)
    }
    let vol_name = syscall::utf16_to_string(buf[..])
    test_mkdir_all_at_root(t, vol_name)
}

//go:linkname test_remove_all_long_path_relative os.TestRemoveAllLongPathRelative
export function test_remove_all_long_path_relative(mutable t: &testing::T) {
    let tmp = t.temp_dir()
    t.chdir(tmp)
    let dir = filepath::join(tmp, "foo", "bar", strings::repeat("a", 150), strings::repeat("b", 150))
    let mutable err = os::mkdir_all(dir, 0o755)
    if err != nil {
        t.fatal(err)
    }
    err = os::remove_all("foo")
    if err != nil {
        t.fatal(err)
    }
}

//go:linkname test_remove_all_fallback os.TestRemoveAllFallback
export function test_remove_all_fallback(mutable t: &testing::T) {
    windows::test_deleteat_fallback = true
    t.cleanup(function() {
        windows::test_deleteat_fallback = false
    })
    let dir = t.temp_dir()
    {
        let err = os::write_file(filepath::join(dir, "file1"), [], 0o700)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(dir, "file2"), [], 0o400)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = os::remove_all(dir)
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_long_path_abs_inner os.testLongPathAbs
function test_long_path_abs_inner(mutable t: &testing::T, target: string) {
    t.helper()
    let test_walk_fn = function(path: string, info: os::FileInfo, err: Error) -> Error {
        if err != nil {
            t.error(err)
        }
        return err
    }
    {
        let err = os::mkdir_all(target, 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    filepath::walk(target, test_walk_fn)
    {
        let err = os::remove_all(target)
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_long_path_abs os.TestLongPathAbs
export function test_long_path_abs(mutable t: &testing::T) {
    t.parallel()
    let target = t.temp_dir() + "\\" + strings::repeat("a\\", 300)
    test_long_path_abs_inner(t, target)
}

//go:linkname test_long_path_rel os.TestLongPathRel
export function test_long_path_rel(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let target = strings::repeat("b\\", 300)
    test_long_path_abs_inner(t, target)
}

//go:linkname benchmark_add_extended_prefix os.BenchmarkAddExtendedPrefix
export function benchmark_add_extended_prefix(mutable b: &testing::B) {
    let very_long = "C:\\l" + strings::repeat("o", 248) + "ng"
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            os::add_extended_prefix(very_long)
            i += 1
        }
    }
}
