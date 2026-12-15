// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build android

// X 0.0.3 — src/os/user/listgroups_stub.x
module user

import errors

function init() {
    group_list_implemented = false
}

function list_groups(_: &User) -> ([string], Error) {
    return (nil, errors::new("user: list groups not implemented"))
}
