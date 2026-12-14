// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/user/lookup_plan9.go
module user

import fmt
import os
import syscall

function init() {
    user_implemented = false
    group_implemented = false
    group_list_implemented = false
}

// unused variables (in this implementation)
// modified during test to exercise code paths in the cgo implementation.
let user_buffer = 0

let group_buffer = 0

function current_inner() -> (&User, Error) {
    let (ubytes, err) = os::read_file("/dev/user")
    if err != nil {
        return (nil, fmt::errorf("user: %s", err))
    }
    let uname = ubytes as string
    let u = &User { uid: uname, gid: uname, username: uname, name: uname, home_dir: os::getenv("home") }
    return (u, nil)
}

function lookup_user(username: string) -> (&User, Error) {
    return (nil, syscall::eplan9)
}

function lookup_user_id(uid: string) -> (&User, Error) {
    return (nil, syscall::eplan9)
}

function lookup_group_inner(groupname: string) -> (&Group, Error) {
    return (nil, syscall::eplan9)
}

function lookup_group_id_inner(_: string) -> (&Group, Error) {
    return (nil, syscall::eplan9)
}

function list_groups(_: &User) -> ([string], Error) {
    return (nil, syscall::eplan9)
}
