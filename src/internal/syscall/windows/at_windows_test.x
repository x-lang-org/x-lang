// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/at_windows_test.go
module windows_test

import internal.syscall.windows
import os
import path.filepath
import syscall
import testing
import unsafe

//go:linkname test_open internal/syscall/windows.TestOpen
export function test_open(mutable t: &testing::T) {
    t.parallel()
    let dir = t.temp_dir()
    let file = filepath::join(dir, "a")
    let (mutable f, err) = os::create(file)
    if err != nil {
        t.fatal(err)
    }
    f.close()
    let tests: [struct { path: string, flag: integer, err: Error }] = [
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDONLY, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_CREAT, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDONLY | syscall::O_CREAT, err: nil },
        struct { path: string, flag: integer, err: Error } { path: file, flag: syscall::O_APPEND | syscall::O_WRONLY | os::O_CREATE, err: nil },
        struct { path: string, flag: integer, err: Error } { path: file, flag: syscall::O_APPEND | syscall::O_WRONLY | os::O_CREATE | os::O_TRUNC, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDONLY | syscall::O_TRUNC, err: syscall::ERROR_ACCESS_DENIED },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_WRONLY | syscall::O_RDWR, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_WRONLY, err: syscall::EISDIR },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDWR, err: syscall::EISDIR }
    ]
    for (i, tt) in tests {
        let dir = filepath::dir(tt.path)
        let (dirfd, mutable err) = syscall::open(dir, syscall::O_RDONLY, 0)
        if err != nil {
            t.error(err)
            continue
        }
        let base = filepath::base(tt.path)
        let mutable h: syscall::Handle = 0
        (h, err) = windows::openat(dirfd, base, tt.flag as uint64, 0o660)
        syscall::close_handle(dirfd)
        if err == nil {
            syscall::close_handle(h)
        }
        if err != tt.err {
            t.errorf("%d: Open got %q, want %q", i, err, tt.err)
        }
    }
}

//go:linkname test_delete_at internal/syscall/windows.TestDeleteAt
export function test_delete_at(mutable t: &testing::T) {
    let test_cases: [struct { name: string, modifier: (&testing::T, string) -> unit }] = [struct { name: string, modifier: (&testing::T, string) -> unit } { name: "DeleteAt removes normal file", modifier: function(t: &testing::T, name: string) {
    } }, struct { name: string, modifier: (&testing::T, string) -> unit } { name: "DeleteAt removes file with no read permission", modifier: make_file_not_readable }, struct { name: string, modifier: (&testing::T, string) -> unit } { name: "DeleteAt removes readonly file", modifier: make_file_readonly }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let dir = t.temp_dir()
            let file = filepath::join(dir, "a")
            let (mutable f, mutable err) = os::create(file)
            if err != nil {
                t.fatal(err)
            }
            f.close()
            tc.modifier(t, file)
            let mutable dirfd: syscall::Handle = 0
            (dirfd, err) = syscall::open(dir, syscall::O_RDONLY, 0)
            if err != nil {
                t.fatal(err)
            }
            let base = filepath::base(file)
            err = windows::deleteat(dirfd, base, 0)
            syscall::close_handle(dirfd)
            if err != nil {
                t.fatalf("Deleteat failed: %v", err)
            }
            {
                let (_, err) = os::stat(file)
                if not os::is_not_exist(err) {
                    t.fatalf("file still exists after DeleteAt")
                }
            }
        })
    }
}

//go:linkname make_file_readonly internal/syscall/windows.makeFileReadonly
function make_file_readonly(mutable t: &testing::T, name: string) {
    {
        let err = os::chmod(name, 0)
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname make_file_not_readable internal/syscall/windows.makeFileNotReadable
function make_file_not_readable(mutable t: &testing::T, name: string) {
    let (creator_owner_sid, mutable err) = syscall::string_to_sid("S-1-3-0")
    if err != nil {
        t.fatal(err)
    }
    let mutable creator_group_sid: &syscall::SID = nil
    (creator_group_sid, err) = syscall::string_to_sid("S-1-3-1")
    if err != nil {
        t.fatal(err)
    }
    let mutable everyone_sid: &syscall::SID = nil
    (everyone_sid, err) = syscall::string_to_sid("S-1-1-0")
    if err != nil {
        t.fatal(err)
    }
    let entry_for_sid = function(sid: &syscall::SID) -> windows::EXPLICIT_ACCESS {
        return windows::EXPLICIT_ACCESS {
            access_permissions: 0,
            access_mode: windows::GRANT_ACCESS,
            inheritance: windows::SUB_CONTAINERS_AND_OBJECTS_INHERIT,
            trustee: windows::TRUSTEE { trustee_form: windows::TRUSTEE_IS_SID, name: sid as unsafe::Pointer as uintptr },
        }
    }
    let mutable entries: [windows::EXPLICIT_ACCESS] = [entry_for_sid(creator_owner_sid), entry_for_sid(creator_group_sid), entry_for_sid(everyone_sid)]
    let old_acl: &windows::ACL = nil
    let mutable new_acl: &windows::ACL = nil
    {
        let err = windows::set_entries_in_acl(entries.length() as uint32, &entries[0], old_acl, &new_acl)
        if err != nil {
            t.fatal(err)
        }
    }
    defer syscall::local_free(new_acl as unsafe::Pointer as syscall::Handle)
    {
        let err = windows::set_named_security_info(name, windows::SE_FILE_OBJECT, windows::DACL_SECURITY_INFORMATION | windows::PROTECTED_DACL_SECURITY_INFORMATION, nil, nil, new_acl, nil)
        if err != nil {
            t.fatal(err)
        }
    }
}
