// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !osusergo && unix && !android && !darwin

// Translated from go1.27.5 src/os/user/cgo_lookup_cgo.go
module user

import syscall
import "C" as c

alias C_char = c::Char

alias C_int = c::Int

alias C_gid_t = c::Gid_t

alias C_uid_t = c::Uid_t

alias C_size_t = c::Size_t

alias C_struct_group = c::Struct_group

alias C_struct_passwd = c::Struct_passwd

alias C_long = c::Long

function c_pw_uid(p: &C_struct_passwd) -> C_uid_t {
    return p.pw_uid
}

function c_pw_uidp(mutable p: &C_struct_passwd) -> &C_uid_t {
    return &p.pw_uid
}

function c_pw_gid(p: &C_struct_passwd) -> C_gid_t {
    return p.pw_gid
}

function c_pw_gidp(mutable p: &C_struct_passwd) -> &C_gid_t {
    return &p.pw_gid
}

function c_pw_name(p: &C_struct_passwd) -> &C_char {
    return p.pw_name
}

function c_pw_gecos(p: &C_struct_passwd) -> &C_char {
    return p.pw_gecos
}

function c_pw_dir(p: &C_struct_passwd) -> &C_char {
    return p.pw_dir
}

function c_gr_gid(g: &C_struct_group) -> C_gid_t {
    return g.gr_gid
}

function c_gr_name(g: &C_struct_group) -> &C_char {
    return g.gr_name
}

function c_go_string(p: &C_char) -> string {
    return c::go_string(p)
}

function c_getpwnam_r(name: &C_char, buf: &C_char, size: C_size_t) -> (C_struct_passwd, boolean, syscall::Errno) {
    let mutable pwd: C_struct_passwd = C_struct_passwd::zero()
    let mutable f: C_int = C_int::zero()
    let mutable e: C_int = C_int::zero()
    pwd = c::mygetpwnam_r(name, buf, size, &f, &e)
    return (pwd, f != 0, e as syscall::Errno)
}

function c_getpwuid_r(uid: C_uid_t, buf: &C_char, size: C_size_t) -> (C_struct_passwd, boolean, syscall::Errno) {
    let mutable pwd: C_struct_passwd = C_struct_passwd::zero()
    let mutable f: C_int = C_int::zero()
    let mutable e: C_int = C_int::zero()
    pwd = c::mygetpwuid_r(uid as C_int, buf, size, &f, &e)
    return (pwd, f != 0, e as syscall::Errno)
}

function c_getgrnam_r(name: &C_char, buf: &C_char, size: C_size_t) -> (C_struct_group, boolean, syscall::Errno) {
    let mutable grp: C_struct_group = C_struct_group::zero()
    let mutable f: C_int = C_int::zero()
    let mutable e: C_int = C_int::zero()
    grp = c::mygetgrnam_r(name, buf, size, &f, &e)
    return (grp, f != 0, e as syscall::Errno)
}

function c_getgrgid_r(gid: C_gid_t, buf: &C_char, size: C_size_t) -> (C_struct_group, boolean, syscall::Errno) {
    let mutable grp: C_struct_group = C_struct_group::zero()
    let mutable f: C_int = C_int::zero()
    let mutable e: C_int = C_int::zero()
    grp = c::mygetgrgid_r(gid as C_int, buf, size, &f, &e)
    return (grp, f != 0, e as syscall::Errno)
}

const C_SC_GETPW_R_SIZE_MAX = c::sc_getpw_r_size_max

const C_SC_GETGR_R_SIZE_MAX = c::sc_getgr_r_size_max

function c_sysconf(key: C_int) -> C_long {
    return c::sysconf(key)
}
