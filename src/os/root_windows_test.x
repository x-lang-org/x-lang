// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/os/root_windows_test.go
module os_test

import errors
import fmt
import internal.strconv
import internal.syscall.windows
import internal.testenv
import os
import path.filepath
import syscall
import testing
import unsafe

function init() {
    create_junction = function(mutable t: &testing::T, link: string, mutable target: string) {
        if not filepath::is_abs(target) {
            target = filepath::dir(link) + "\\" + target
        }
        let mutable err: Error = nil
        (target, err) = syscall::full_path(target)
        if err != nil {
            t.fatal(err)
        }
        let mutable rd = ReparseData {}
        rd.add_substitute_name("\\??\\" + target)
        rd.add_print_name(target)
        {
            let err = create_mount_point(link, &rd)
            if err != nil {
                t.fatal(err)
            }
        }
    }
}

//go:linkname test_root_openat_fallback os.TestRootOpenatFallback
export function test_root_openat_fallback(mutable t: &testing::T) {
    windows::test_openat_fallback = true
    t.cleanup(function() {
        windows::test_openat_fallback = false
    })
    t.run("OpenFile", test_root_open_file)
    t.run("OpenDirectory", test_root_open_directory)
    t.run("Create", test_root_create)
    t.run("Stat", test_root_stat)
    t.run("Lstat", test_root_lstat)
    t.run("RemoveAll", test_root_remove_all)
    t.run("RemoveAllNoRoot", test_remove_all)
    t.run("DeleteOnClose", test_root_open_file_delete_on_close_inner)
    t.run("LegacyDelete", function(mutable t: &testing::T) {
        windows::test_deleteat_fallback = true
        t.cleanup(function() {
            windows::test_deleteat_fallback = false
        })
        t.run("RemoveAll", test_root_remove_all)
        t.run("RemoveAllNoRoot", test_remove_all)
    })
}

//go:linkname test_root_windows_device_names os.TestRootWindowsDeviceNames
// Verify that Root.Open rejects Windows reserved names.
export function test_root_windows_device_names(mutable t: &testing::T) {
    let (mutable r, err) = os::open_root(t.temp_dir())
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    {
        let (mutable f, err) = r.open("NUL")
        if err == nil {
            t.errorf("r.Open(\"NUL\") succeeded; want error\"")
            f.close()
        }
    }
}

//go:linkname test_root_windows_case_insensitivity os.TestRootWindowsCaseInsensitivity
// Verify that Root.Open is case-insensitive.
// (The wrong options to NtOpenFile could make operations case-sensitive,
// so this is worth checking.)
export function test_root_windows_case_insensitivity(mutable t: &testing::T) {
    let dir = t.temp_dir()
    {
        let err = os::write_file(filepath::join(dir, "file"), nil, 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let (mutable r, mutable err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    let mutable f: &os::File = nil
    (f, err) = r.open("FILE")
    if err != nil {
        t.fatal(err)
    }
    f.close()
    {
        let err = r.remove("FILE")
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = os::stat(filepath::join(dir, "file"))
        if not errors::is(err, os::err_not_exist) {
            t.fatalf("os.Stat(file) after deletion: %v, want ErrNotFound", err)
        }
    }
}

//go:linkname test_root_symlink_relativity os.TestRootSymlinkRelativity
// test_root_symlink_relativity tests that symlinks created using Root.Symlink have the
// same SYMLINK_FLAG_RELATIVE value as ones creates using os.Symlink.
export function test_root_symlink_relativity(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let dir = t.temp_dir()
    let (mutable root, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    for (i, test) in [
        struct { name: string, target: string } { name: "relative", target: "foo" },
        struct { name: string, target: string } { name: "absolute", target: "C:\\foo" },
        struct { name: string, target: string } { name: "current working directory-relative", target: "C:foo" },
        struct { name: string, target: string } { name: "root-relative", target: "\\foo" },
        struct { name: string, target: string } { name: "question prefix", target: "\\\\?\\foo" },
        struct { name: string, target: string } { name: "relative with dot dot", target: "a\\..\\b" }
    ] {
        t.run(test.name, function(mutable t: &testing::T) {
            let name = fmt::sprintf("symlink_%v", i)
            {
                let err = os::symlink(test.target, filepath::join(dir, name))
                if err != nil {
                    t.fatal(err)
                }
            }
            {
                let err = root.symlink(test.target, name + "_at")
                if err != nil {
                    t.fatal(err)
                }
            }
            let (os_rdb, mutable err) = read_symlink_reparse_data(filepath::join(dir, name))
            if err != nil {
                t.fatal(err)
            }
            let mutable root_rdb: &windows::SymbolicLinkReparseBuffer = nil
            (root_rdb, err) = read_symlink_reparse_data(filepath::join(dir, name + "_at"))
            if err != nil {
                t.fatal(err)
            }
            if os_rdb.flags != root_rdb.flags {
                t.errorf("symlink target %q: Symlink flags = %x, Root.Symlink flags = %x", test.target, os_rdb.flags, root_rdb.flags)
            }
            let mutable os_target: string = ""
            (os_target, err) = os::readlink(filepath::join(dir, name))
            if err != nil {
                t.fatal(err)
            }
            let mutable root_target: string = ""
            (root_target, err) = os::readlink(filepath::join(dir, name + "_at"))
            if err != nil {
                t.fatal(err)
            }
            if os_target != root_target {
                t.errorf("symlink created with target %q: Symlink target = %q, Root.Symlink target = %q", test.target, os_target, root_target)
            }
        })
    }
}

//go:linkname read_symlink_reparse_data os.readSymlinkReparseData
function read_symlink_reparse_data(name: string) -> (&windows::SymbolicLinkReparseBuffer, Error) {
    let (mutable nameu16, mutable err) = syscall::utf16_from_string(name)
    if err != nil {
        return (nil, err)
    }
    let mutable h: syscall::Handle = 0
    (h, err) = syscall::create_file(&nameu16[0], syscall::GENERIC_READ, 0, nil, syscall::OPEN_EXISTING, syscall::FILE_FLAG_OPEN_REPARSE_POINT | syscall::FILE_FLAG_BACKUP_SEMANTICS, 0)
    if err != nil {
        return (nil, err)
    }
    defer syscall::close_handle(h)
    let mutable rdbbuf: [byte; syscall::MAXIMUM_REPARSE_DATA_BUFFER_SIZE] = ([byte; 16384])::zero()
    let mutable bytes_returned: uint32 = 0
    err = syscall::device_io_control(h, syscall::FSCTL_GET_REPARSE_POINT, nil, 0, &rdbbuf[0], rdbbuf.length() as uint32, &bytes_returned, nil)
    if err != nil {
        return (nil, err)
    }
    let rdb = (&rdbbuf[0]) as unsafe::Pointer as &windows::REPARSE_DATA_BUFFER
    if rdb.reparse_tag != syscall::IO_REPARSE_TAG_SYMLINK {
        return (nil, fmt::errorf("%q: not a symlink", name))
    }
    let bufoff = unsafe::offsetof(rdb.dummyunionname)
    let symlink_buf = (&rdbbuf[bufoff]) as unsafe::Pointer as &windows::SymbolicLinkReparseBuffer
    return (symlink_buf, nil)
}

//go:linkname test_root_symlink_to_directory os.TestRootSymlinkToDirectory
// test_root_symlink_to_directory tests that Root.Symlink creates directory links
// when the target is a directory contained within the root.
export function test_root_symlink_to_directory(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let dir = t.temp_dir()
    let (mutable root, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    {
        let err = os::mkdir(filepath::join(dir, "dir"), 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(dir, "file"), nil, 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let dir2 = t.temp_dir()
    for (i, test) in [struct { name: string, target: string, want_dir: boolean } { name: "directory outside root", target: dir2, want_dir: false }, struct { name: string, target: string, want_dir: boolean } { name: "directory inside root", target: "dir", want_dir: true }, struct { name: string, target: string, want_dir: boolean } { name: "file inside root", target: "file", want_dir: false }, struct { name: string, target: string, want_dir: boolean } { name: "nonexistent inside root", target: "nonexistent", want_dir: false }] {
        t.run(test.name, function(mutable t: &testing::T) {
            let name = fmt::sprintf("symlink_%v", i)
            {
                let err = root.symlink(test.target, name)
                if err != nil {
                    t.fatal(err)
                }
            }
            let (nameu16, mutable err) = syscall::utf16_ptr_from_string(filepath::join(dir, name))
            if err != nil {
                t.fatal(err)
            }
            let mutable h: syscall::Handle = 0
            (h, err) = syscall::create_file(nameu16, 0, 0, nil, syscall::OPEN_EXISTING, syscall::FILE_FLAG_OPEN_REPARSE_POINT | syscall::FILE_FLAG_BACKUP_SEMANTICS, 0)
            if err != nil {
                t.fatal(err)
            }
            defer syscall::close_handle(h)
            let mutable fi = syscall::ByHandleFileInformation {}
            {
                let err = syscall::get_file_information_by_handle(h, &fi)
                if err != nil {
                    t.fatal(err)
                }
            }
            let got_dir = fi.file_attributes & syscall::FILE_ATTRIBUTE_DIRECTORY != 0
            {
                let got = got_dir
                let want = test.want_dir
                if got != want {
                    t.errorf("link target %q: isDir = %v, want %v", test.target, got, want)
                }
            }
        })
    }
}

//go:linkname test_root_symlink_normalization os.TestRootSymlinkNormalization
export function test_root_symlink_normalization(mutable t: &testing::T) {
    if not testenv::has_symlink() {
        t.skip("skipping test; no symlink support")
    }
    const CONTENT = "dir/target"
    let dir = makefs(t, ["dir/target"])
    let (mutable root, mutable err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    {
        let err = root.symlink("dir/target", "link")
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable got: [byte] = nil
    (got, err) = os::read_file(dir + "/link")
    if err != nil {
        t.fatal(err)
    }
    if got as string != CONTENT {
        t.fatalf("read link contents %q, want %q", got, CONTENT)
    }
}

//go:linkname test_root_open_file_truncate_named_pipe os.TestRootOpenFileTruncateNamedPipe
export function test_root_open_file_truncate_named_pipe(mutable t: &testing::T) {
    t.parallel()
    let name = pipe_name()
    let mutable pipe = new_byte_pipe(t, name, false)
    defer pipe.close()
    let (mutable root, mutable err) = os::open_root(filepath::dir(name))
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    let mutable f: &os::File = nil
    (f, err) = root.open_file(filepath::base(name), os::O_TRUNC | os::O_RDWR | os::O_CREATE, 0o666)
    if err != nil {
        t.fatal(err)
    }
    f.close()
}

//go:linkname test_root_open_file_flags os.TestRootOpenFileFlags
export function test_root_open_file_flags(mutable t: &testing::T) {
    t.parallel()
    let dir = t.temp_dir()
    let (mutable root, err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    let tests: [struct { flag: uint32, want_mode: uint32 }] = [
        struct { flag: uint32, want_mode: uint32 } { flag: 0, want_mode: windows::FILE_SYNCHRONOUS_IO_NONALERT },
        struct { flag: uint32, want_mode: uint32 } { flag: windows::O_FILE_FLAG_OVERLAPPED, want_mode: 0 },
        struct { flag: uint32, want_mode: uint32 } { flag: windows::O_FILE_FLAG_NO_BUFFERING, want_mode: windows::FILE_NO_INTERMEDIATE_BUFFERING | windows::FILE_SYNCHRONOUS_IO_NONALERT },
        struct { flag: uint32, want_mode: uint32 } { flag: windows::O_FILE_FLAG_NO_BUFFERING | windows::O_FILE_FLAG_OVERLAPPED, want_mode: windows::FILE_NO_INTERMEDIATE_BUFFERING },
        struct { flag: uint32, want_mode: uint32 } { flag: windows::O_FILE_FLAG_SEQUENTIAL_SCAN, want_mode: windows::FILE_SEQUENTIAL_ONLY | windows::FILE_SYNCHRONOUS_IO_NONALERT },
        struct { flag: uint32, want_mode: uint32 } { flag: windows::O_FILE_FLAG_WRITE_THROUGH, want_mode: windows::FILE_WRITE_THROUGH | windows::FILE_SYNCHRONOUS_IO_NONALERT }
    ]
    for (i, tt) in tests {
        t.run(strconv::itoa(i), function(mutable t: &testing::T) {
            let (mutable f, err) = root.open_file(strconv::itoa(i) + ".txt", syscall::O_RDWR | syscall::O_CREAT | (tt.flag as integer), 0o666)
            if err != nil {
                t.fatal(err)
            }
            defer f.close()
            let mutable info = windows::FILE_MODE_INFORMATION {}
            {
                let err = windows::nt_query_information_file(f.fd() as syscall::Handle, &windows::IO_STATUS_BLOCK {}, (&info) as unsafe::Pointer, unsafe::sizeof(info) as uint32, windows::FILE_MODE_INFORMATION_inner)
                if err != nil {
                    t.fatal(err)
                }
            }
            if info.mode != tt.want_mode {
                t.errorf("file mode = 0x%x; want 0x%x", info.mode, tt.want_mode)
            }
        })
    }
}

//go:linkname test_root_open_file_delete_on_close os.TestRootOpenFileDeleteOnClose
export function test_root_open_file_delete_on_close(mutable t: &testing::T) {
    t.parallel()
    test_root_open_file_delete_on_close_inner(t)
}

//go:linkname test_root_open_file_delete_on_close_inner os.testRootOpenFileDeleteOnClose
function test_root_open_file_delete_on_close_inner(mutable t: &testing::T) {
    let dir = t.temp_dir()
    let (mutable root, mutable err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    const NAME = "test.txt"
    let mutable f: &os::File = nil
    (f, err) = root.open_file(NAME, syscall::O_RDWR | syscall::O_CREAT | windows::O_FILE_FLAG_DELETE_ON_CLOSE, 0o666)
    if err != nil {
        t.fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = os::stat(filepath::join(dir, NAME))
        if not errors::is(err, os::err_not_exist) {
            t.errorf("expected file to be deleted, got %v", err)
        }
    }
}

//go:linkname test_root_open_file_flag_invalid os.TestRootOpenFileFlagInvalid
export function test_root_open_file_flag_invalid(mutable t: &testing::T) {
    t.parallel()
    let dir = t.temp_dir()
    let (mutable root, mutable err) = os::open_root(dir)
    if err != nil {
        t.fatal(err)
    }
    defer root.close()
    // INVALID_FILE_FLAG is the only value in the file flag range that is not supported,
    // as it is not defined in the Windows API.
    const INVALID_FILE_FLAG = 0x00400000
    let mutable f: &os::File = nil
    (f, err) = root.open_file("test.txt", syscall::O_RDWR | syscall::O_CREAT | INVALID_FILE_FLAG, 0o666)
    if not errors::is(err, os::err_invalid) {
        t.fatalf("expected os.ErrInvalid, got %v", err)
    }
    f.close()
}
