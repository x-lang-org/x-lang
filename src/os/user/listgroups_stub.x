// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build android

// Translated from go1.27.5 src/os/user/listgroups_stub.go
module user

import errors

function init() {
    group_list_implemented = false
}

function list_groups(_: &User) -> ([string], Error) {
    return (nil, errors::new("user: list groups not implemented"))
}
