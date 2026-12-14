// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build android

// Translated from go1.27.5 src/os/user/lookup_android.go
module user

import errors

function lookup_user(_: string) -> (&User, Error) {
    return (nil, errors::new("user: Lookup not implemented on android"))
}

function lookup_user_id(_: string) -> (&User, Error) {
    return (nil, errors::new("user: LookupId not implemented on android"))
}

function lookup_group_inner(_: string) -> (&Group, Error) {
    return (nil, errors::new("user: LookupGroup not implemented on android"))
}

function lookup_group_id_inner(_: string) -> (&Group, Error) {
    return (nil, errors::new("user: LookupGroupId not implemented on android"))
}
