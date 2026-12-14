// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || wasip1

// Translated from go1.27.5 src/internal/syscall/unix/fchmodat_test.go
module unix_test

import internal.syscall.unix
import os
import runtime
import testing
import unsafe as _

//go:linkname test_fchmodat_symlink_nofollow internal/syscall/unix.TestFchmodatSymlinkNofollow
// TestFchmodAtSymlinkNofollow verifies that Fchmodat honors the AT_SYMLINK_NOFOLLOW flag.
export function test_fchmodat_symlink_nofollow(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("wasip1 doesn't support chmod")
    }
    let dir = t.temp_dir()
    let filename = dir + "/file"
    let linkname = dir + "/symlink"
    {
        let err = os::write_file(filename, nil, 0o100)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = os::symlink(filename, linkname)
        if err != nil {
            t.fatal(err)
        }
    }
    let (mutable parent, err) = os::open(dir)
    if err != nil {
        t.fatal(err)
    }
    defer parent.close()
    let lstat_mode = function(path: string) -> os::FileMode {
        let (st, err) = os::lstat(path)
        if err != nil {
            t.fatal(err)
        }
        return st.mode()
    }
    // Fchmodat with no flags follows symlinks.
    const MODE1 = 0o200
    {
        let err = unix::fchmodat(parent.fd() as integer, "symlink", MODE1, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let got = lstat_mode(filename)
        let want = MODE1 as os::FileMode
        if got != want {
            t.errorf("after Fchmodat(parent, symlink, %v, 0); mode = %v, want %v", MODE1, got, want)
        }
    }
    // Fchmodat with AT_SYMLINK_NOFOLLOW does not follow symlinks.
    // The Fchmodat call may fail or chmod the symlink itself, depending on the kernel version.
    const MODE2 = 0o400
    unix::fchmodat(parent.fd() as integer, "symlink", MODE2, unix::AT_SYMLINK_NOFOLLOW)
    {
        let got = lstat_mode(filename)
        let want = MODE1 as os::FileMode
        if got != want {
            t.errorf("after Fchmodat(parent, symlink, %v, AT_SYMLINK_NOFOLLOW); mode = %v, want %v", MODE1, got, want)
        }
    }
}
