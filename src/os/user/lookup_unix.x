// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ((unix && !android) || (js && wasm) || wasip1) && ((!cgo && !darwin) || osusergo)

// Translated from go1.27.5 src/os/user/lookup_unix.go
module user

import bufio
import bytes
import errors
import io
import os
import strconv
import strings

// LineFunc returns a value, an error, or (nil, nil) to skip the row.
type LineFunc = ([byte]) -> (any, Error)

// read_colon_file parses r as an /etc/group or /etc/passwd style file, running
// fn for each row. readColonFile returns a value, an error, or (nil, nil) if
// the end of the file is reached without a match.
// readCols is the minimum number of colon-separated fields that will be passed
// to fn; in a long line additional fields may be silently discarded.
function read_colon_file(r: io::Reader, fn: LineFunc, read_cols: integer) -> (any, Error) {
    let mutable v: any = nil
    let mutable err: Error = nil
    let mutable rd = bufio::new_reader(r)
    loop {
        let mutable is_prefix: boolean = false
        let mutable whole_line: [byte] = nil
        loop {
            let mutable line: [byte] = nil
            (line, is_prefix, err) = rd.read_line()
            if err != nil {
                if err == io::eof {
                    err = nil
                }
                return (nil, err)
            }
            if not is_prefix and whole_line.length() == 0 {
                whole_line = line
                break
            }
            whole_line = whole_line.extend(line)
            if not is_prefix or bytes::count(whole_line, [':']) >= read_cols {
                break
            }
        }
        whole_line = bytes::trim_space(whole_line)
        if whole_line.length() == 0 or whole_line[0] == '#' {
            continue
        }
        (v, err) = fn(whole_line)
        if v != nil or err != nil {
            return (v, err)
        }
        while is_prefix {
            if err != nil {
                if err == io::eof {
                    err = nil
                }
                return (nil, err)
            }
            (_, is_prefix, err) = rd.read_line()
        }
    }
}

function match_group_index_value(value: string, idx: integer) -> LineFunc {
    let mutable lead_colon: string = ""
    if idx > 0 {
        lead_colon = ":"
    }
    let substr = (lead_colon + value + ":") as [byte]
    return function(line: [byte]) -> (any, Error) {
        let v: any = nil
        let err: Error = nil
        if not bytes::contains(line, substr) or bytes::count(line, colon) < 3 {
            return (v, err)
        }
        let parts = strings::split_n(line as string, ":", 4)
        if parts.length() < 4 or parts[0] == "" or parts[idx] != value or parts[0][0] == '+' or parts[0][0] == '-' {
            return (v, err)
        }
        {
            let (_, err) = strconv::atoi(parts[2])
            if err != nil {
                return (nil, nil)
            }
        }
        return (&Group { name: parts[0], gid: parts[2] }, nil)
    }
}

function find_group_id(id: string, r: io::Reader) -> (&Group, Error) {
    {
        let (v, err) = read_colon_file(r, match_group_index_value(id, 2), 3)
        if err != nil {
            return (nil, err)
        } else if v != nil {
            return (assert_as<&Group>(v), nil)
        }
    }
    return (nil, id as UnknownGroupIdError)
}

function find_group_name(name: string, r: io::Reader) -> (&Group, Error) {
    {
        let (v, err) = read_colon_file(r, match_group_index_value(name, 0), 3)
        if err != nil {
            return (nil, err)
        } else if v != nil {
            return (assert_as<&Group>(v), nil)
        }
    }
    return (nil, name as UnknownGroupError)
}

// returns a *User for a row if that row's has the given value at the
// given index.
function match_user_index_value(value: string, idx: integer) -> LineFunc {
    let mutable lead_colon: string = ""
    if idx > 0 {
        lead_colon = ":"
    }
    let substr = (lead_colon + value + ":") as [byte]
    return function(line: [byte]) -> (any, Error) {
        let v: any = nil
        let err: Error = nil
        if not bytes::contains(line, substr) or bytes::count(line, colon) < 6 {
            return (v, err)
        }
        let parts = strings::split_n(line as string, ":", 7)
        if parts.length() < 6 or parts[idx] != value or parts[0] == "" or parts[0][0] == '+' or parts[0][0] == '-' {
            return (v, err)
        }
        {
            let (_, err) = strconv::atoi(parts[2])
            if err != nil {
                return (nil, nil)
            }
        }
        {
            let (_, err) = strconv::atoi(parts[3])
            if err != nil {
                return (nil, nil)
            }
        }
        let mutable u = &User { username: parts[0], uid: parts[2], gid: parts[3], name: parts[4], home_dir: parts[5] }
        (u.name, _, _) = strings::cut(u.name, ",")
        return (u, nil)
    }
}

function find_user_id(uid: string, r: io::Reader) -> (&User, Error) {
    let (i, e) = strconv::atoi(uid)
    if e != nil {
        return (nil, errors::new("user: invalid userid " + uid))
    }
    {
        let (v, err) = read_colon_file(r, match_user_index_value(uid, 2), 6)
        if err != nil {
            return (nil, err)
        } else if v != nil {
            return (assert_as<&User>(v), nil)
        }
    }
    return (nil, i as UnknownUserIdError)
}

function find_username(name: string, r: io::Reader) -> (&User, Error) {
    {
        let (v, err) = read_colon_file(r, match_user_index_value(name, 0), 6)
        if err != nil {
            return (nil, err)
        } else if v != nil {
            return (assert_as<&User>(v), nil)
        }
    }
    return (nil, name as UnknownUserError)
}

function lookup_group_inner(groupname: string) -> (&Group, Error) {
    let (mutable f, err) = os::open(GROUP_FILE)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return find_group_name(groupname, f)
}

function lookup_group_id_inner(id: string) -> (&Group, Error) {
    let (mutable f, err) = os::open(GROUP_FILE)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return find_group_id(id, f)
}

function lookup_user(username: string) -> (&User, Error) {
    let (mutable f, err) = os::open(USER_FILE)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return find_username(username, f)
}

function lookup_user_id(uid: string) -> (&User, Error) {
    let (mutable f, err) = os::open(USER_FILE)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return find_user_id(uid, f)
}
