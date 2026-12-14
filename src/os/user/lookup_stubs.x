// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!cgo && !darwin && !windows && !plan9) || android || (osusergo && !windows && !plan9)

// Translated from go1.27.5 src/os/user/lookup_stubs.go
module user

import fmt
import os
import runtime
import strconv

// unused variables (in this implementation)
// modified during test to exercise code paths in the cgo implementation.
let user_buffer = 0

let group_buffer = 0

function current_inner() -> (&User, Error) {
    let uid = current_uid()
    let (mutable u, err) = lookup_user_id(uid)
    if err == nil {
        return (u, nil)
    }
    let (home_dir, _) = os::user_home_dir()
    u = &User { uid: uid, gid: current_gid(), username: os::getenv("USER"), name: "", home_dir: home_dir }
    when runtime::GOOS is {
        "android" => {
            if u.uid == "" {
                u.uid = "1"
            }
            if u.username == "" {
                u.username = "android"
            }
        }
    }
    if u.uid != "" and u.username != "" and u.home_dir != "" {
        return (u, nil)
    }
    let mutable missing: string = ""
    if u.username == "" {
        missing = "$USER"
    }
    if u.home_dir == "" {
        if missing != "" {
            missing += ", "
        }
        missing += "$HOME"
    }
    return (u, fmt::errorf("user: Current requires cgo or %s set in environment", missing))
}

function current_uid() -> string {
    {
        let id = os::getuid()
        if id >= 0 {
            return strconv::itoa(id)
        }
    }
    return ""
}

function current_gid() -> string {
    {
        let id = os::getgid()
        if id >= 0 {
            return strconv::itoa(id)
        }
    }
    return ""
}
