// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (((unix && !android) || (js && wasm) || wasip1) && ((!cgo && !darwin) || osusergo)) || aix

// Translated from go1.27.5 src/os/user/listgroups_unix.go
module user

import bufio
import bytes
import errors
import fmt
import io
import os
import strconv

function list_groups_from_reader(u: &User, r: io::Reader) -> ([string], Error) {
    if u.username == "" {
        return (nil, errors::new("user: list groups: empty username"))
    }
    let (primary_gid, err) = strconv::atoi(u.gid)
    if err != nil {
        return (nil, fmt::errorf("user: list groups for %s: invalid gid %q", u.username, u.gid))
    }
    let user_commas = ("," + u.username + ",") as [byte]
    let user_first = user_commas[1..]
    let user_last = user_commas[..<user_commas.length() - 1]
    let user_only = user_commas[1..<user_commas.length() - 1]
    let mutable groups = [u.gid]
    let mutable rd = bufio::new_reader(r)
    let mutable done = false
    while not done {
        let (mutable line, mutable err) = rd.read_bytes('\n')
        if err != nil {
            if err == io::eof {
                done = true
            } else {
                return (groups, err)
            }
        }
        line = bytes::trim_space(line)
        if line.length() == 0 or line[0] == '#' or line[0] == '+' or line[0] == '-' {
            continue
        }
        let list_idx = bytes::last_index_byte(line, ':')
        if list_idx == -1 or list_idx == line.length() - 1 {
            continue
        }
        if bytes::count(line[..<list_idx], colon) != 2 {
            continue
        }
        let list = line[list_idx + 1..]
        if not (bytes::equal(list, user_only) or bytes::has_prefix(list, user_first) or bytes::has_suffix(list, user_last) or bytes::contains(list, user_commas)) {
            continue
        }
        let parts = bytes::split(line[..<list_idx], colon)
        if parts.length() != 3 or parts[0].length() == 0 {
            continue
        }
        let gid = parts[2] as string
        let mutable num_gid: integer = 0
        (num_gid, err) = strconv::atoi(gid)
        if err != nil or num_gid == primary_gid {
            continue
        }
        groups = groups.appending(gid)
    }
    return (groups, nil)
}

function list_groups(u: &User) -> ([string], Error) {
    let (mutable f, err) = os::open(GROUP_FILE)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return list_groups_from_reader(u, f)
}
