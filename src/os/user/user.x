// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package user allows user account lookups by name or id.
// 
// For most Unix systems, this package has two internal implementations of
// resolving user and group ids to names, and listing supplementary group IDs.
// One is written in pure Go and parses /etc/passwd and /etc/group. The other
// is cgo-based and relies on the standard C library (libc) routines such as
// getpwuid_r, getgrnam_r, and getgrouplist.
// 
// When cgo is available, and the required routines are implemented in libc
// for a particular platform, cgo-based (libc-backed) code is used.
// This can be overridden by using osusergo build tag, which enforces
// the pure Go implementation.
// 

// Translated from go1.27.5 src/os/user/user.go
module user

import strconv

let user_implemented = true

let group_implemented = true

let group_list_implemented = true

// User represents a user account.
export struct User {
    export uid: string,
    export gid: string,
    export username: string,
    export name: string,
    export home_dir: string,
}

// Group represents a grouping of users.
// On POSIX systems Gid contains a decimal number representing the group ID.
export struct Group {
    export gid: string,
    export name: string,
}

// UnknownUserIdError is returned by `lookup_id` when a user cannot be found.
export type UnknownUserIdError = integer

export function (e: UnknownUserIdError).error() -> string {
    return "user: unknown userid " + strconv::itoa(e as integer)
}

// UnknownUserError is returned by `lookup` when
// a user cannot be found.
export type UnknownUserError = string

export function (e: UnknownUserError).error() -> string {
    return "user: unknown user " + (e as string)
}

// UnknownGroupIdError is returned by `lookup_group_id` when
// a group cannot be found.
export type UnknownGroupIdError = string

export function (e: UnknownGroupIdError).error() -> string {
    return "group: unknown groupid " + (e as string)
}

// UnknownGroupError is returned by `lookup_group` when
// a group cannot be found.
export type UnknownGroupError = string

export function (e: UnknownGroupError).error() -> string {
    return "group: unknown group " + (e as string)
}
