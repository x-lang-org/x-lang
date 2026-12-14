// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/user/user_test.go
module user

import os
import slices
import testing

let has_cgo = false

let has_user = os::getenv("USER") != ""

let has_home = os::getenv("HOME") != ""

function check_user(mutable t: &testing::T) {
    t.common.helper()
    if not user_implemented {
        t.common.skip("user: not implemented; skipping tests")
    }
}

export function test_current(mutable t: &testing::T) {
    let old = user_buffer
    defer function() {
        user_buffer = old
    }()
    user_buffer = 1
    let (u, err) = current()
    if err != nil {
        if has_cgo or (has_user and has_home) {
            t.common.fatalf("Current: %v (got %#v)", err, u)
        } else {
            t.common.skipf("skipping: %v", err)
        }
    }
    if u.home_dir == "" {
        t.common.errorf("didn't get a HomeDir")
    }
    if u.username == "" {
        t.common.errorf("didn't get a username")
    }
}

export function benchmark_current(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            current_inner()
            i += 1
        }
    }
}

function compare(mutable t: &testing::T, want: &User, got: &User) {
    if want.uid != got.uid {
        t.common.errorf("got Uid=%q; want %q", got.uid, want.uid)
    }
    if want.username != got.username {
        t.common.errorf("got Username=%q; want %q", got.username, want.username)
    }
    if want.name != got.name {
        t.common.errorf("got Name=%q; want %q", got.name, want.name)
    }
    if want.home_dir != got.home_dir {
        t.common.errorf("got HomeDir=%q; want %q", got.home_dir, want.home_dir)
    }
    if want.gid != got.gid {
        t.common.errorf("got Gid=%q; want %q", got.gid, want.gid)
    }
}

export function test_lookup(mutable t: &testing::T) {
    check_user(t)
    let (want, mutable err) = current()
    if err != nil {
        if has_cgo or (has_user and has_home) {
            t.common.fatalf("Current: %v", err)
        } else {
            t.common.skipf("skipping: %v", err)
        }
    }
    let mutable got: &User = nil
    (got, err) = lookup(want.username)
    if err != nil {
        t.common.fatalf("Lookup: %v", err)
    }
    compare(t, want, got)
}

export function test_lookup_id(mutable t: &testing::T) {
    check_user(t)
    let (want, mutable err) = current()
    if err != nil {
        if has_cgo or (has_user and has_home) {
            t.common.fatalf("Current: %v", err)
        } else {
            t.common.skipf("skipping: %v", err)
        }
    }
    let mutable got: &User = nil
    (got, err) = lookup_id(want.uid)
    if err != nil {
        t.common.fatalf("LookupId: %v", err)
    }
    compare(t, want, got)
}

function check_group(mutable t: &testing::T) {
    t.common.helper()
    if not group_implemented {
        t.common.skip("user: group not implemented; skipping test")
    }
}

export function test_lookup_group(mutable t: &testing::T) {
    let old = group_buffer
    defer function() {
        group_buffer = old
    }()
    group_buffer = 1
    check_group(t)
    let (user, mutable err) = current()
    if err != nil {
        if has_cgo or (has_user and has_home) {
            t.common.fatalf("Current: %v", err)
        } else {
            t.common.skipf("skipping: %v", err)
        }
    }
    let mutable g1: &Group = nil
    (g1, err) = lookup_group_id(user.gid)
    if err != nil {
        t.common.logf("LookupGroupId(%q): %v", user.gid, err)
        return
    }
    if g1.gid != user.gid {
        t.common.errorf("LookupGroupId(%q).Gid = %s; want %s", user.gid, g1.gid, user.gid)
    }
    let mutable g2: &Group = nil
    (g2, err) = lookup_group(g1.name)
    if err != nil {
        t.common.fatalf("LookupGroup(%q): %v", g1.name, err)
    }
    if g1.gid != g2.gid or g1.name != g2.name {
        t.common.errorf("LookupGroup(%q) = %+v; want %+v", g1.name, g2, g1)
    }
}

function check_group_list(mutable t: &testing::T) {
    t.common.helper()
    if not group_list_implemented {
        t.common.skip("user: group list not implemented; skipping test")
    }
}

export function test_group_ids(mutable t: &testing::T) {
    check_group_list(t)
    let (mutable user, mutable err) = current()
    if err != nil {
        if has_cgo or (has_user and has_home) {
            t.common.fatalf("Current: %v", err)
        } else {
            t.common.skipf("skipping: %v", err)
        }
    }
    let mutable gids: [string] = nil
    (gids, err) = user.group_ids()
    if err != nil {
        t.common.fatalf("%+v.GroupIds(): %v", user, err)
    }
    if not slices::contains(gids, user.gid) {
        t.common.errorf("%+v.GroupIds() = %v; does not contain user GID %s", user, gids, user.gid)
    }
}
