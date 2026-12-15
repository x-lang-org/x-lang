// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !osusergo && darwin

// X 0.0.3 — src/os/user/getgrouplist_syscall.x
module user

import internal.syscall.unix

function get_group_list(name: &C_char, user_gid: C_gid_t, gids: &C_gid_t, n: &C_int) -> C_int {
    let err = unix::getgrouplist(name, user_gid, gids, n)
    if err != nil {
        return -1
    }
    return 0
}
