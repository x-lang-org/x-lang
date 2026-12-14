// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/user/lookup.go
module user

import sync

const USER_FILE = "/etc/passwd"

const GROUP_FILE = "/etc/group"

let colon: [byte] = [':']

// current returns the current user.
// The first call will cache the current user information.
// Subsequent calls will return the cached value and will not reflect
// changes to the current user.
export function current() -> (&User, Error) {
    cache.once.do(function() {
        (cache.u, cache.err) = current_inner()
    })
    if cache.err != nil {
        return (nil, cache.err)
    }
    let mutable u = *cache.u
    return (&u, nil)
}

// cache of the current user
let mutable cache = struct { export once: sync::Once, u: &User, err: Error } {}

// lookup looks up a user by username. If the user cannot be found, the
// returned error is of type `UnknownUserError`.
export function lookup(username: string) -> (&User, Error) {
    {
        let (u, err) = current()
        if err == nil and u.username == username {
            return (u, err)
        }
    }
    return lookup_user(username)
}

// lookup_id looks up a user by userid. If the user cannot be found, the
// returned error is of type `UnknownUserIdError`.
export function lookup_id(uid: string) -> (&User, Error) {
    {
        let (u, err) = current()
        if err == nil and u.uid == uid {
            return (u, err)
        }
    }
    return lookup_user_id(uid)
}

// lookup_group looks up a group by name. If the group cannot be found, the
// returned error is of type `UnknownGroupError`.
export function lookup_group(name: string) -> (&Group, Error) {
    return lookup_group_inner(name)
}

// lookup_group_id looks up a group by groupid. If the group cannot be found, the
// returned error is of type `UnknownGroupIdError`.
export function lookup_group_id(gid: string) -> (&Group, Error) {
    return lookup_group_id_inner(gid)
}

// User.group_ids returns the list of group IDs that the user is a member of.
export function (u: &User).group_ids() -> ([string], Error) {
    return list_groups(u)
}
