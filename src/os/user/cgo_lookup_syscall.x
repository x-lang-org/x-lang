// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !osusergo && darwin

// Translated from go1.27.5 src/os/user/cgo_lookup_syscall.go
module user

import internal.syscall.unix
import syscall

alias C_char = byte

alias C_int = int32

alias C_gid_t = uint32

alias C_uid_t = uint32

alias C_size_t = uintptr

alias C_struct_group = unix::Group

alias C_struct_passwd = unix::Passwd

alias C_long = int64

function c_pw_uid(p: &C_struct_passwd) -> C_uid_t {
    return p.uid
}

function c_pw_uidp(mutable p: &C_struct_passwd) -> &C_uid_t {
    return &p.uid
}

function c_pw_gid(p: &C_struct_passwd) -> C_gid_t {
    return p.gid
}

function c_pw_gidp(mutable p: &C_struct_passwd) -> &C_gid_t {
    return &p.gid
}

function c_pw_name(p: &C_struct_passwd) -> &C_char {
    return p.name
}

function c_pw_gecos(p: &C_struct_passwd) -> &C_char {
    return p.gecos
}

function c_pw_dir(p: &C_struct_passwd) -> &C_char {
    return p.dir
}

function c_gr_gid(g: &C_struct_group) -> C_gid_t {
    return g.gid
}

function c_gr_name(g: &C_struct_group) -> &C_char {
    return g.name
}

function c_go_string(p: &C_char) -> string {
    return unix::go_string(p)
}

function c_getpwnam_r(name: &C_char, buf: &C_char, size: C_size_t) -> (C_struct_passwd, boolean, syscall::Errno) {
    let mutable pwd = C_struct_passwd {}
    let mutable errno: syscall::Errno = 0
    let mutable result: &C_struct_passwd = nil
    errno = unix::getpwnam(name, &pwd, buf, size, &result)
    return (pwd, result != nil, errno)
}

function c_getpwuid_r(uid: C_uid_t, buf: &C_char, size: C_size_t) -> (C_struct_passwd, boolean, syscall::Errno) {
    let mutable pwd = C_struct_passwd {}
    let mutable errno: syscall::Errno = 0
    let mutable result: &C_struct_passwd = nil
    errno = unix::getpwuid(uid, &pwd, buf, size, &result)
    return (pwd, result != nil, errno)
}

function c_getgrnam_r(name: &C_char, buf: &C_char, size: C_size_t) -> (C_struct_group, boolean, syscall::Errno) {
    let mutable grp = C_struct_group {}
    let mutable errno: syscall::Errno = 0
    let mutable result: &C_struct_group = nil
    errno = unix::getgrnam(name, &grp, buf, size, &result)
    return (grp, result != nil, errno)
}

function c_getgrgid_r(gid: C_gid_t, buf: &C_char, size: C_size_t) -> (C_struct_group, boolean, syscall::Errno) {
    let mutable grp = C_struct_group {}
    let mutable errno: syscall::Errno = 0
    let mutable result: &C_struct_group = nil
    errno = unix::getgrgid(gid, &grp, buf, size, &result)
    return (grp, result != nil, errno)
}

const C_SC_GETPW_R_SIZE_MAX = unix::SC_GETPW_R_SIZE_MAX

const C_SC_GETGR_R_SIZE_MAX = unix::SC_GETGR_R_SIZE_MAX

function c_sysconf(key: C_int) -> C_long {
    return unix::sysconf(key)
}
