// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (cgo || darwin) && !osusergo && unix && !android && !aix

// Translated from go1.27.5 src/os/user/cgo_listgroups_unix.go
module user

import fmt
import strconv
import unsafe

const MAX_GROUPS = 2048

function list_groups(u: &User) -> ([string], Error) {
    let (ug, err) = strconv::atoi(u.gid)
    if err != nil {
        return (nil, fmt::errorf("user: list groups for %s: invalid gid %q", u.username, u.gid))
    }
    let user_gid = ug as C_gid_t
    let mutable name_c = ([byte])::with_length(u.username.length() + 1)
    name_c.copy_from(u.username)
    let mutable n = 256 as C_int
    let mutable gids_c = ([C_gid_t])::with_length(n)
    let rv = get_group_list((&name_c[0]) as unsafe::Pointer as &C_char, user_gid, &gids_c[0], &n)
    if rv == -1 {
        {
            let err = group_retry(u.username, name_c, user_gid, &gids_c, &n)
            if err != nil {
                return (nil, err)
            }
        }
    }
    gids_c = gids_c[..<n]
    let mutable gids = ([string])::with_capacity(n)
    for g in gids_c[..<n] {
        gids = gids.appending(strconv::itoa(g as integer))
    }
    return (gids, nil)
}

// group_retry retries getGroupList with much larger size for n. The result is
// stored in gids.
function group_retry(username: string, mutable name: [byte], user_gid: C_gid_t, mutable gids: &[C_gid_t], n: &C_int) -> Error {
    if *n > MAX_GROUPS {
        return fmt::errorf("user: %q is a member of more than %d groups", username, MAX_GROUPS)
    }
    *gids = ([C_gid_t])::with_length(*n)
    let rv = get_group_list((&name[0]) as unsafe::Pointer as &C_char, user_gid, &(*gids)[0], n)
    if rv == -1 {
        return fmt::errorf("user: list groups for %s failed", username)
    }
    return nil
}
