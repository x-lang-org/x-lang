// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (cgo || darwin) && !osusergo && unix && !android

// Translated from go1.27.5 src/os/user/cgo_lookup_unix.go
module user

import fmt
import runtime
import strconv
import strings
import syscall
import unsafe

function current_inner() -> (&User, Error) {
    return lookup_unix_uid(syscall::getuid())
}

function lookup_user(username: string) -> (&User, Error) {
    let mutable pwd = C_struct_passwd {}
    let mutable found: boolean = false
    let mutable name_c = ([byte])::with_length(username.length() + 1)
    name_c.copy_from(username)
    let err = retry_with_buffer(user_buffer, function(mutable buf: [byte]) -> syscall::Errno {
        let mutable errno: syscall::Errno = 0
        (pwd, found, errno) = c_getpwnam_r((&name_c[0]) as unsafe::Pointer as &C_char, (&buf[0]) as unsafe::Pointer as &C_char, buf.length() as C_size_t)
        return errno
    })
    if err == syscall::ENOENT or (err == nil and not found) {
        return (nil, username as UnknownUserError)
    }
    if err != nil {
        return (nil, fmt::errorf("user: lookup username %s: %v", username, err))
    }
    return (build_user(&pwd), nil)
}

function lookup_user_id(uid: string) -> (&User, Error) {
    let (i, e) = strconv::atoi(uid)
    if e != nil {
        return (nil, e)
    }
    return lookup_unix_uid(i)
}

function lookup_unix_uid(uid: integer) -> (&User, Error) {
    let mutable pwd = C_struct_passwd {}
    let mutable found: boolean = false
    let err = retry_with_buffer(user_buffer, function(mutable buf: [byte]) -> syscall::Errno {
        let mutable errno: syscall::Errno = 0
        (pwd, found, errno) = c_getpwuid_r(uid as C_uid_t, (&buf[0]) as unsafe::Pointer as &C_char, buf.length() as C_size_t)
        return errno
    })
    if err == syscall::ENOENT or (err == nil and not found) {
        return (nil, uid as UnknownUserIdError)
    }
    if err != nil {
        return (nil, fmt::errorf("user: lookup userid %d: %v", uid, err))
    }
    return (build_user(&pwd), nil)
}

function build_user(pwd: &C_struct_passwd) -> &User {
    let mutable u = &User {
        uid: strconv::format_uint(c_pw_uid(pwd) as uint64, 10),
        gid: strconv::format_uint(c_pw_gid(pwd) as uint64, 10),
        username: c_go_string(c_pw_name(pwd)),
        name: c_go_string(c_pw_gecos(pwd)),
        home_dir: c_go_string(c_pw_dir(pwd)),
    }
    (u.name, _, _) = strings::cut(u.name, ",")
    return u
}

function lookup_group_inner(groupname: string) -> (&Group, Error) {
    let mutable grp = C_struct_group {}
    let mutable found: boolean = false
    let mutable cname = ([byte])::with_length(groupname.length() + 1)
    cname.copy_from(groupname)
    let err = retry_with_buffer(group_buffer, function(mutable buf: [byte]) -> syscall::Errno {
        let mutable errno: syscall::Errno = 0
        (grp, found, errno) = c_getgrnam_r((&cname[0]) as unsafe::Pointer as &C_char, (&buf[0]) as unsafe::Pointer as &C_char, buf.length() as C_size_t)
        return errno
    })
    if err == syscall::ENOENT or (err == nil and not found) {
        return (nil, groupname as UnknownGroupError)
    }
    if err != nil {
        return (nil, fmt::errorf("user: lookup groupname %s: %v", groupname, err))
    }
    return (build_group(&grp), nil)
}

function lookup_group_id_inner(gid: string) -> (&Group, Error) {
    let (i, e) = strconv::atoi(gid)
    if e != nil {
        return (nil, e)
    }
    return lookup_unix_gid(i)
}

function lookup_unix_gid(gid: integer) -> (&Group, Error) {
    let mutable grp = C_struct_group {}
    let mutable found: boolean = false
    let err = retry_with_buffer(group_buffer, function(mutable buf: [byte]) -> syscall::Errno {
        let mutable errno: syscall::Errno = 0
        (grp, found, errno) = c_getgrgid_r(gid as C_gid_t, (&buf[0]) as unsafe::Pointer as &C_char, buf.length() as C_size_t)
        return errno as syscall::Errno
    })
    if err == syscall::ENOENT or (err == nil and not found) {
        return (nil, strconv::itoa(gid) as UnknownGroupIdError)
    }
    if err != nil {
        return (nil, fmt::errorf("user: lookup groupid %d: %v", gid, err))
    }
    return (build_group(&grp), nil)
}

function build_group(grp: &C_struct_group) -> &Group {
    let g = &Group { gid: strconv::itoa(c_gr_gid(grp) as integer), name: c_go_string(c_gr_name(grp)) }
    return g
}

type BufferKind = C_int

let user_buffer = C_SC_GETPW_R_SIZE_MAX as BufferKind

let group_buffer = C_SC_GETGR_R_SIZE_MAX as BufferKind

function (k: BufferKind).initial_size() -> C_size_t {
    let sz = c_sysconf(k as C_int)
    if sz == -1 {
        return 1024
    }
    if not is_size_reasonable(sz as int64) {
        return MAX_BUFFER_SIZE
    }
    return sz as C_size_t
}

// retry_with_buffer repeatedly calls f(), increasing the size of the
// buffer each time, until f succeeds, fails with a non-ERANGE error,
// or the buffer exceeds a reasonable limit.
function retry_with_buffer(kind: BufferKind, f: ([byte]) -> syscall::Errno) -> Error {
    let mutable buf = ([byte])::with_length(kind.initial_size())
    loop {
        let errno = f(buf)
        if errno == 0 {
            return nil
        } else if runtime::GOOS == "aix" and errno + 1 == 0 {
        } else if errno != syscall::ERANGE {
            return errno
        }
        let new_size = buf.length() * 2
        if not is_size_reasonable(new_size as int64) {
            return fmt::errorf("internal buffer exceeds %d bytes", MAX_BUFFER_SIZE)
        }
        buf = ([byte])::with_length(new_size)
    }
}

const MAX_BUFFER_SIZE = 1 << 20

function is_size_reasonable(sz: int64) -> boolean {
    return sz > 0 and sz <= MAX_BUFFER_SIZE
}

// Because we can't use cgo in tests:
function struct_passwd_for_negative_test() -> C_struct_passwd {
    let mutable sp = C_struct_passwd {}
    *c_pw_uidp(&sp) = (1 << 32) - 2
    *c_pw_gidp(&sp) = (1 << 32) - 3
    return sp
}
