// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/stat_test.go
module os_test

import errors
import internal.testenv
import io.fs
import os
import path.filepath
import runtime
import testing
import unsafe as _

struct TestStatAndLstatParams {
    is_link: boolean,
    stat_check: (&testing::T, string, fs::FileInfo) -> unit,
    lstat_check: (&testing::T, string, fs::FileInfo) -> unit,
}

//go:linkname test_stat_and_lstat os.testStatAndLstat
// test_stat_and_lstat verifies that all os.Stat, os.Lstat os.File.Stat and os.Readdir work.
function test_stat_and_lstat(mutable t: &testing::T, path: string, params: TestStatAndLstatParams) {
    let (sfi, mutable err) = os::stat(path)
    if err != nil {
        t.error(err)
        return
    }
    params.stat_check(t, path, sfi)
    let mutable lsfi: os::FileInfo = nil
    (lsfi, err) = os::lstat(path)
    if err != nil {
        t.error(err)
        return
    }
    params.lstat_check(t, path, lsfi)
    if params.is_link {
        if os::same_file(sfi, lsfi) {
            t.errorf("stat and lstat of %q should not be the same", path)
        }
    } else {
        if not os::same_file(sfi, lsfi) {
            t.errorf("stat and lstat of %q should be the same", path)
        }
    }
    let mutable f: &os::File = nil
    (f, err) = os::open(path)
    if err != nil {
        t.error(err)
        return
    }
    defer f.close()
    let mutable sfi2: os::FileInfo = nil
    (sfi2, err) = f.stat()
    if err != nil {
        t.error(err)
        return
    }
    params.stat_check(t, path, sfi2)
    if not os::same_file(sfi, sfi2) {
        t.errorf("stat of open %q file and stat of %q should be the same", path, path)
    }
    if params.is_link {
        if os::same_file(sfi2, lsfi) {
            t.errorf("stat of opened %q file and lstat of %q should not be the same", path, path)
        }
    } else {
        if not os::same_file(sfi2, lsfi) {
            t.errorf("stat of opened %q file and lstat of %q should be the same", path, path)
        }
    }
    let (parentdir, base) = filepath::split(path)
    if parentdir == "" or base == "" {
        return
    }
    let mutable parent: &os::File = nil
    (parent, err) = os::open(parentdir)
    if err != nil {
        t.error(err)
        return
    }
    defer parent.close()
    let mutable fis: [os::FileInfo] = nil
    (fis, err) = parent.readdir(-1)
    if err != nil {
        t.error(err)
        return
    }
    let mutable lsfi2: fs::FileInfo = nil
    for fi2 in fis {
        if fi2.name() == base {
            lsfi2 = fi2
            break
        }
    }
    if lsfi2 == nil {
        t.errorf("failed to find %q in its parent", path)
        return
    }
    params.lstat_check(t, path, lsfi2)
    if not os::same_file(lsfi, lsfi2) {
        t.errorf("lstat of %q file in %q directory and %q should be the same", lsfi2.name(), parentdir, path)
    }
}

//go:linkname test_is_dir os.testIsDir
// test_is_dir verifies that fi refers to directory.
function test_is_dir(mutable t: &testing::T, path: string, fi: fs::FileInfo) {
    t.helper()
    if not fi.is_dir() {
        t.errorf("%q should be a directory", path)
    }
    if fi.mode() & fs::MODE_SYMLINK != 0 {
        t.errorf("%q should not be a symlink", path)
    }
}

//go:linkname test_is_symlink os.testIsSymlink
// test_is_symlink verifies that fi refers to symlink.
function test_is_symlink(mutable t: &testing::T, path: string, fi: fs::FileInfo) {
    t.helper()
    if fi.is_dir() {
        t.errorf("%q should not be a directory", path)
    }
    if fi.mode() & fs::MODE_SYMLINK == 0 {
        t.errorf("%q should be a symlink", path)
    }
}

//go:linkname test_is_file os.testIsFile
// test_is_file verifies that fi refers to file.
function test_is_file(mutable t: &testing::T, path: string, fi: fs::FileInfo) {
    t.helper()
    if fi.is_dir() {
        t.errorf("%q should not be a directory", path)
    }
    if fi.mode() & fs::MODE_SYMLINK != 0 {
        t.errorf("%q should not be a symlink", path)
    }
}

//go:linkname test_dir_stats os.testDirStats
function test_dir_stats(t: &testing::T, path: string) {
    let params = TestStatAndLstatParams { is_link: false, stat_check: test_is_dir, lstat_check: test_is_dir }
    test_stat_and_lstat(t, path, params)
}

//go:linkname test_file_stats os.testFileStats
function test_file_stats(t: &testing::T, path: string) {
    let params = TestStatAndLstatParams { is_link: false, stat_check: test_is_file, lstat_check: test_is_file }
    test_stat_and_lstat(t, path, params)
}

//go:linkname test_symlink_stats os.testSymlinkStats
function test_symlink_stats(t: &testing::T, path: string, isdir: boolean) {
    let mutable params = TestStatAndLstatParams { is_link: true, lstat_check: test_is_symlink }
    if isdir {
        params.stat_check = test_is_dir
    } else {
        params.stat_check = test_is_file
    }
    test_stat_and_lstat(t, path, params)
}

//go:linkname test_symlink_same_file os.testSymlinkSameFile
function test_symlink_same_file(mutable t: &testing::T, path: string, link: string) {
    let (pathfi, mutable err) = os::stat(path)
    if err != nil {
        t.error(err)
        return
    }
    let mutable linkfi: os::FileInfo = nil
    (linkfi, err) = os::stat(link)
    if err != nil {
        t.error(err)
        return
    }
    if not os::same_file(pathfi, linkfi) {
        t.errorf("os.Stat(%q) and os.Stat(%q) are not the same file", path, link)
    }
    (linkfi, err) = os::lstat(link)
    if err != nil {
        t.error(err)
        return
    }
    if os::same_file(pathfi, linkfi) {
        t.errorf("os.Stat(%q) and os.Lstat(%q) are the same file", path, link)
    }
}

//go:linkname test_symlink_same_file_open os.testSymlinkSameFileOpen
function test_symlink_same_file_open(mutable t: &testing::T, link: string) {
    let (mutable f, mutable err) = os::open(link)
    if err != nil {
        t.error(err)
        return
    }
    defer f.close()
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        t.error(err)
        return
    }
    let mutable fi2: os::FileInfo = nil
    (fi2, err) = os::stat(link)
    if err != nil {
        t.error(err)
        return
    }
    if not os::same_file(fi, fi2) {
        t.errorf("os.Open(%q).Stat() and os.Stat(%q) are not the same file", link, link)
    }
}

//go:linkname test_dir_and_symlink_stats os.TestDirAndSymlinkStats
export function test_dir_and_symlink_stats(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let dir = filepath::join(tmpdir, "dir")
    {
        let err = os::mkdir(dir, 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    test_dir_stats(t, dir)
    let dirlink = filepath::join(tmpdir, "link")
    {
        let err = os::symlink(dir, dirlink)
        if err != nil {
            t.fatal(err)
        }
    }
    test_symlink_stats(t, dirlink, true)
    test_symlink_same_file(t, dir, dirlink)
    test_symlink_same_file_open(t, dirlink)
    let linklink = filepath::join(tmpdir, "linklink")
    {
        let err = os::symlink(dirlink, linklink)
        if err != nil {
            t.fatal(err)
        }
    }
    test_symlink_stats(t, linklink, true)
    test_symlink_same_file(t, dir, linklink)
    test_symlink_same_file_open(t, linklink)
}

//go:linkname test_file_and_symlink_stats os.TestFileAndSymlinkStats
export function test_file_and_symlink_stats(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let file = filepath::join(tmpdir, "file")
    {
        let err = os::write_file(file, "" as [byte], 0o644)
        if err != nil {
            t.fatal(err)
        }
    }
    test_file_stats(t, file)
    let filelink = filepath::join(tmpdir, "link")
    {
        let err = os::symlink(file, filelink)
        if err != nil {
            t.fatal(err)
        }
    }
    test_symlink_stats(t, filelink, false)
    test_symlink_same_file(t, file, filelink)
    test_symlink_same_file_open(t, filelink)
    let linklink = filepath::join(tmpdir, "linklink")
    {
        let err = os::symlink(filelink, linklink)
        if err != nil {
            t.fatal(err)
        }
    }
    test_symlink_stats(t, linklink, false)
    test_symlink_same_file(t, file, linklink)
    test_symlink_same_file_open(t, linklink)
}

//go:linkname test_symlink_with_trailing_slash os.TestSymlinkWithTrailingSlash
// see issue 27225 for details
export function test_symlink_with_trailing_slash(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let dir = filepath::join(tmpdir, "dir")
    {
        let err = os::mkdir(dir, 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    let dirlink = filepath::join(tmpdir, "link")
    {
        let err = os::symlink(dir, dirlink)
        if err != nil {
            t.fatal(err)
        }
    }
    let dirlink_with_slash = dirlink + (os::PATH_SEPARATOR as string)
    test_dir_stats(t, dirlink_with_slash)
    let (fi1, mutable err) = os::stat(dir)
    if err != nil {
        t.error(err)
        return
    }
    let mutable fi2: os::FileInfo = nil
    (fi2, err) = os::stat(dirlink_with_slash)
    if err != nil {
        t.error(err)
        return
    }
    if not os::same_file(fi1, fi2) {
        t.errorf("os.Stat(%q) and os.Stat(%q) are not the same file", dir, dirlink_with_slash)
    }
}

//go:linkname test_stat_console os.TestStatConsole
export function test_stat_console(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping on non-Windows")
    }
    t.parallel()
    let console_names = ["CONIN$", "CONOUT$", "CON"]
    for name in console_names {
        let params = TestStatAndLstatParams { is_link: false, stat_check: test_is_file, lstat_check: test_is_file }
        test_stat_and_lstat(t, name, params)
        test_stat_and_lstat(t, "\\\\.\\" + name, params)
    }
}

//go:linkname test_closed_stat os.TestClosedStat
export function test_closed_stat(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping on %s", runtime::GOOS)
        }
    }
    t.parallel()
    let (mutable f, mutable err) = os::open("testdata/hello")
    if err != nil {
        t.fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            t.fatal(err)
        }
    }
    (_, err) = f.stat()
    if err == nil {
        t.error("Stat succeeded on closed File")
    } else if not errors::is(err, os::err_closed) {
        t.errorf("error from Stat on closed file did not match ErrClosed: %q, type %T", err, err)
    }
}

//go:linkname test_stat_not_exist os.TestStatNotExist
export function test_stat_not_exist(mutable t: &testing::T) {
    t.parallel()
    let mutable name = filepath::join(t.temp_dir(), "notfound")
    let (_, mutable err) = os::stat(name)
    if not errors::is(err, fs::err_not_exist) {
        t.errorf("os.Stat(%q) = %v; want fs.ErrNotExist", name, err)
    }
    name = filepath::join(t.temp_dir(), "notfounddir", "notfound")
    (_, err) = os::stat(name)
    if not errors::is(err, fs::err_not_exist) {
        t.errorf("os.Stat(%q) = %v; want fs.ErrNotExist", name, err)
    }
}
