// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !osusergo && unix && !android && !aix && !darwin

// Translated from go1.27.5 src/os/user/getgrouplist_unix.go
module user

import "C" as c

function get_group_list(name: &C_char, user_gid: C_gid_t, gids: &C_gid_t, n: &C_int) -> C_int {
    return c::mygetgrouplist(name, user_gid, gids, n)
}
