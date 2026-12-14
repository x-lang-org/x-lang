// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/removeall_test.go
module os_test

import bytes
import errors
import fmt
import internal.testenv
import os as .
import path.filepath
import runtime
import strconv
import strings
import testing
import unsafe as _

//go:linkname test_remove_all os.TestRemoveAll
export function test_remove_all(mutable t: &testing::T) {
    t.parallel()
    let tmp_dir = t.temp_dir()
    {
        let err = remove_all("")
        if err != nil {
            t.errorf("RemoveAll(\"\"): %v; want nil", err)
        }
    }
    let file = filepath::join(tmp_dir, "file")
    let path = filepath::join(tmp_dir, "_TestRemoveAll_")
    let fpath = filepath::join(path, "file")
    let dpath = filepath::join(path, "dir")
    let (mutable fd, mutable err) = create(file)
    if err != nil {
        t.fatalf("create %q: %s", file, err)
    }
    fd.close()
    {
        err = remove_all(file)
        if err != nil {
            t.fatalf("RemoveAll %q (first): %s", file, err)
        }
    }
    {
        (_, err) = lstat(file)
        if err == nil {
            t.fatalf("Lstat %q succeeded after RemoveAll (first)", file)
        }
    }
    {
        let err = mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll %q: %s", path, err)
        }
    }
    (fd, err) = create(fpath)
    if err != nil {
        t.fatalf("create %q: %s", fpath, err)
    }
    fd.close()
    {
        err = remove_all(path)
        if err != nil {
            t.fatalf("RemoveAll %q (second): %s", path, err)
        }
    }
    {
        (_, err) = lstat(path)
        if err == nil {
            t.fatalf("Lstat %q succeeded after RemoveAll (second)", path)
        }
    }
    {
        err = mkdir_all(dpath, 0o777)
        if err != nil {
            t.fatalf("MkdirAll %q: %s", dpath, err)
        }
    }
    (fd, err) = create(fpath)
    if err != nil {
        t.fatalf("create %q: %s", fpath, err)
    }
    fd.close()
    (fd, err) = create(dpath + "/file")
    if err != nil {
        t.fatalf("create %q: %s", fpath, err)
    }
    fd.close()
    {
        err = remove_all(path)
        if err != nil {
            t.fatalf("RemoveAll %q (third): %s", path, err)
        }
    }
    {
        let (_, err) = lstat(path)
        if err == nil {
            t.fatalf("Lstat %q succeeded after RemoveAll (third)", path)
        }
    }
    if runtime::GOOS != "windows" and runtime::GOOS != "wasip1" and getuid() != 0 {
        {
            err = mkdir_all(dpath, 0o777)
            if err != nil {
                t.fatalf("MkdirAll %q: %s", dpath, err)
            }
        }
        for s in [fpath, dpath + "/file1", path + "/zzz"] {
            (fd, err) = create(s)
            if err != nil {
                t.fatalf("create %q: %s", s, err)
            }
            fd.close()
        }
        {
            err = chmod(dpath, 0)
            if err != nil {
                t.fatalf("Chmod %q 0: %s", dpath, err)
            }
        }
        remove_all(path)
        chmod(dpath, 0o777)
        for s in [fpath, path + "/zzz"] {
            {
                (_, err) = lstat(s)
                if err == nil {
                    t.fatalf("Lstat %q succeeded after partial RemoveAll", s)
                }
            }
        }
    }
    {
        err = remove_all(path)
        if err != nil {
            t.fatalf("RemoveAll %q after partial RemoveAll: %s", path, err)
        }
    }
    {
        (_, err) = lstat(path)
        if err == nil {
            t.fatalf("Lstat %q succeeded after RemoveAll (final)", path)
        }
    }
}

//go:linkname test_remove_all_large os.TestRemoveAllLarge
// Test RemoveAll on a large directory.
export function test_remove_all_large(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    t.parallel()
    let tmp_dir = t.temp_dir()
    let path = filepath::join(tmp_dir, "_TestRemoveAllLarge_")
    {
        let err = mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll %q: %s", path, err)
        }
    }
    {
        let mutable i = 0
        while i < 1000 {
            let fpath = fmt::sprintf("%s/file%d", path, i)
            let (mutable fd, err) = create(fpath)
            if err != nil {
                t.fatalf("create %q: %s", fpath, err)
            }
            fd.close()
            i += 1
        }
    }
    {
        let err = remove_all(path)
        if err != nil {
            t.fatalf("RemoveAll %q: %s", path, err)
        }
    }
    {
        let (_, err) = lstat(path)
        if err == nil {
            t.fatalf("Lstat %q succeeded after RemoveAll", path)
        }
    }
}

//go:linkname test_remove_all_long_path os.TestRemoveAllLongPath
export function test_remove_all_long_path(mutable t: &testing::T) {
    when runtime::GOOS is {
        "aix" | "darwin" | "ios" | "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" | "illumos" | "solaris" => {
            break
        }
        _ => {
            t.skip("skipping for not implemented platforms")
        }
    }
    let start_path = t.temp_dir()
    t.chdir(start_path)
    let name = strings::repeat("a", 100)
    {
        let mutable i = 0
        while i < 41 {
            {
                let err = mkdir(name, 0o755)
                if err != nil {
                    t.fatalf("Could not mkdir %s: %s", name, err)
                }
            }
            {
                let err = chdir(name)
                if err != nil {
                    t.fatalf("Could not chdir %s: %s", name, err)
                }
            }
            i += 1
        }
    }
    let mutable err = chdir(filepath::join(start_path, ".."))
    if err != nil {
        t.fatalf("Could not chdir: %s", err)
    }
    err = remove_all(start_path)
    if err != nil {
        t.errorf("RemoveAll could not remove long file path %s: %s", start_path, err)
    }
}

//go:linkname test_remove_all_dot os.TestRemoveAllDot
export function test_remove_all_dot(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    {
        let err = remove_all(".")
        if err == nil {
            t.errorf("RemoveAll succeed to remove .")
        }
    }
}

//go:linkname test_remove_all_dot_dot os.TestRemoveAllDotDot
export function test_remove_all_dot_dot(mutable t: &testing::T) {
    t.parallel()
    let temp_dir = t.temp_dir()
    let subdir = filepath::join(temp_dir, "x")
    let subsubdir = filepath::join(subdir, "y")
    {
        let err = mkdir_all(subsubdir, 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = remove_all(filepath::join(subsubdir, ".."))
        if err != nil {
            t.error(err)
        }
    }
    for dir in [subsubdir, subdir] {
        {
            let (_, err) = stat(dir)
            if err == nil {
                t.errorf("%s: exists after RemoveAll", dir)
            }
        }
    }
}

//go:linkname test_remove_read_only_dir os.TestRemoveReadOnlyDir
// Issue #29178.
export function test_remove_read_only_dir(mutable t: &testing::T) {
    t.parallel()
    let temp_dir = t.temp_dir()
    let subdir = filepath::join(temp_dir, "x")
    {
        let err = mkdir(subdir, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    defer chmod(subdir, 0o777)
    {
        let err = remove_all(subdir)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = stat(subdir)
        if err == nil {
            t.error("subdirectory was not removed")
        }
    }
}

//go:linkname test_remove_all_but_read_only_and_path_error os.TestRemoveAllButReadOnlyAndPathError
// Issue #29983.
export function test_remove_all_but_read_only_and_path_error(mutable t: &testing::T) {
    test_requires_permissions(t)
    t.parallel()
    let temp_dir = t.temp_dir()
    let dirs = ["a", "a/x", "a/x/1", "b", "b/y", "b/y/2", "c", "c/z", "c/z/3"]
    let readonly = ["b"]
    let in_readonly = function(d: string) -> boolean {
        for ro in readonly {
            if d == ro {
                return true
            }
            let (dd, _) = filepath::split(d)
            if filepath::clean(dd) == ro {
                return true
            }
        }
        return false
    }
    for dir in dirs {
        {
            let err = mkdir(filepath::join(temp_dir, dir), 0o777)
            if err != nil {
                t.fatal(err)
            }
        }
    }
    for dir in readonly {
        let d = filepath::join(temp_dir, dir)
        {
            let err = chmod(d, 0o555)
            if err != nil {
                t.fatal(err)
            }
        }
        defer chmod(d, 0o777)
    }
    let err = remove_all(temp_dir)
    if err == nil {
        t.fatal("RemoveAll succeeded unexpectedly")
    }
    {
        let (path_err, ok) = try_as<&PathError>(err)
        if ok {
            let want = filepath::join(temp_dir, "b", "y")
            if path_err.path != want {
                t.errorf("RemoveAll(%q): err.Path=%q, want %q", temp_dir, path_err.path, want)
            }
        } else {
            t.errorf("RemoveAll(%q): error has type %T, want *fs.PathError", temp_dir, err)
        }
    }
    for dir in dirs {
        let (_, err) = stat(filepath::join(temp_dir, dir))
        if in_readonly(dir) {
            if err != nil {
                t.errorf("file %q was deleted but should still exist", dir)
            }
        } else {
            if err == nil {
                t.errorf("file %q still exists but should have been deleted", dir)
            }
        }
    }
}

//go:linkname test_remove_unreadable_dir os.TestRemoveUnreadableDir
export function test_remove_unreadable_dir(mutable t: &testing::T) {
    when runtime::GOOS is {
        "js" => {
            t.skipf("skipping test on %s", runtime::GOOS)
        }
    }
    if getuid() == 0 {
        t.skip("skipping test when running as root")
    }
    t.parallel()
    let temp_dir = t.temp_dir()
    let target = filepath::join(temp_dir, "d0", "d1", "d2")
    {
        let err = mkdir_all(target, 0o755)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = chmod(target, 0o300)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = remove_all(filepath::join(temp_dir, "d0"))
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_remove_all_with_more_error_than_req_size os.TestRemoveAllWithMoreErrorThanReqSize
// Issue 29921
export function test_remove_all_with_more_error_than_req_size(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    t.parallel()
    let tmp_dir = t.temp_dir()
    let path = filepath::join(tmp_dir, "_TestRemoveAllWithMoreErrorThanReqSize_")
    {
        let err = mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll %q: %s", path, err)
        }
    }
    {
        let mutable i = 0
        while i < 1025 {
            let fpath = filepath::join(path, fmt::sprintf("file%d", i))
            let (mutable fd, err) = create(fpath)
            if err != nil {
                t.fatalf("create %q: %s", fpath, err)
            }
            fd.close()
            i += 1
        }
    }
    {
        let err = chmod(path, 0o555)
        if err != nil {
            t.fatal(err)
        }
    }
    defer chmod(path, 0o755)
    let mutable err = remove_all(path)
    if getuid() == 0 {
        return
    }
    if err == nil {
        if runtime::GOOS == "windows" or runtime::GOOS == "wasip1" {
            return
        }
        t.fatal("RemoveAll(<read-only directory>) = nil; want error")
    }
    let mutable dir: &os::File = nil
    (dir, err) = open(path)
    if err != nil {
        t.fatal(err)
    }
    defer dir.close()
    let (names, _) = dir.readdirnames(1025)
    if names.length() < 1025 {
        t.fatalf("RemoveAll(<read-only directory>) unexpectedly removed %d read-only files from that directory", 1025 - names.length())
    }
}

//go:linkname test_remove_all_no_fcntl os.TestRemoveAllNoFcntl
export function test_remove_all_no_fcntl(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    const ENV = "GO_TEST_REMOVE_ALL_NO_FCNTL"
    {
        let dir = getenv(ENV)
        if dir != "" {
            {
                let err = remove_all(dir)
                if err != nil {
                    t.fatal(err)
                }
            }
            return
        }
    }
    if runtime::GOOS != "linux" {
        t.skipf("skipping test on %s", runtime::GOOS)
    }
    {
        let (_, err) = stat("/bin/strace")
        if err != nil {
            t.skipf("skipping test because /bin/strace not found: %v", err)
        }
    }
    let (me, mutable err) = executable()
    if err != nil {
        t.skipf("skipping because Executable failed: %v", err)
    }
    let tmpdir = t.temp_dir()
    let subdir = filepath::join(tmpdir, "subdir")
    {
        let err = mkdir(subdir, 0o755)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let mutable i = 0
        while i < 100 {
            let subsubdir = filepath::join(subdir, strconv::itoa(i))
            {
                let err = mkdir(filepath::join(subdir, strconv::itoa(i)), 0o755)
                if err != nil {
                    t.fatal(err)
                }
            }
            {
                let err = write_file(filepath::join(subsubdir, "file"), nil, 0o644)
                if err != nil {
                    t.fatal(err)
                }
            }
            i += 1
        }
    }
    let mutable cmd = testenv::command(t, "/bin/strace", "-f", "-e", "fcntl", me, "-test.run=^TestRemoveAllNoFcntl$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending(ENV + "=" + subdir)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if out.length() > 0 {
        t.logf("%s", out)
    }
    if err != nil {
        t.fatal(err)
    }
    {
        let got = bytes::count(out, "fcntl" as [byte])
        if got >= 100 {
            t.errorf("found %d fcntl calls, want < 100", got)
        }
    }
}

//go:linkname test_remove_all_trailing_slash os.TestRemoveAllTrailingSlash
export function test_remove_all_trailing_slash(mutable t: &testing::T) {
    let mutable slashes = ["/"]
    if runtime::GOOS == "windows" {
        slashes = slashes.appending("\\")
    }
    for slash in slashes {
        let dir = makefs(t, ["dir/a/file1", "dir/a/file2", "dir/file3"])
        let path = dir + "/dir"
        {
            let err = remove_all(path + slash)
            if err != nil {
                t.fatal(err)
            }
        }
        {
            let (_, err) = stat(path)
            if not is_not_exist(err) {
                t.errorf("after RemoveAll(%q), directory still exists", path + slash)
            }
        }
    }
}

//go:linkname test_remove_all_symlink_removal_failure os.TestRemoveAllSymlinkRemovalFailure
export function test_remove_all_symlink_removal_failure(mutable t: &testing::T) {
    test_requires_permissions(t)
    let dir = makefs(t, ["parent/", "parent/link => target"])
    {
        let err = chmod(dir + "/parent", 0o555)
        if err != nil {
            t.fatal(err)
        }
    }
    defer function() {
        chmod(dir + "/parent", 0o755)
    }()
    let err = remove_all(dir + "/parent/link")
    if not errors::is(err, err_permission) {
        t.fatalf("RemoveAll = %v; want ErrPermission", err)
    }
    _ = err.error()
}

//go:linkname test_requires_permissions os.testRequiresPermissions
function test_requires_permissions(mutable t: &testing::T) {
    t.helper()
    when runtime::GOOS is {
        "js" | "wasip1" | "windows" => {
            t.skipf("skipping test: %s does not support chmod", runtime::GOOS)
        }
    }
    if getuid() == 0 {
        t.skip("skipping test: running as root (which ignores file permissions)")
    }
}

//go:linkname benchmark_remove_all os.BenchmarkRemoveAll
export function benchmark_remove_all(mutable b: &testing::B) {
    let tmp_dir = filepath::join(b.temp_dir(), "target")
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let err = copy_fs(tmp_dir, dir_fs("."))
            if err != nil {
                b.fatal(err)
            }
            b.start_timer()
            {
                let err = remove_all(tmp_dir)
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
}
