// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/auth/netrc.go
module auth

import os
import path.filepath
import runtime
import strings
import sync

struct NetrcLine {
    machine: string,
    login: string,
    password: string,
}

function parse_netrc(data: string) -> [NetrcLine] {
    let mutable nrc: [NetrcLine] = nil
    let mutable l = NetrcLine {}
    let mutable in_macro = false
    for line in strings::split_seq(data, "\n") {
        if in_macro {
            if line == "" {
                in_macro = false
            }
            continue
        }
        let f = strings::fields(line)
        let mutable i = 0
        while i < f.length() - 1 {
            when f[i] is {
                "machine" => {
                    l = NetrcLine { machine: f[i + 1] }
                }
                "default" => {
                    break
                }
                "login" => {
                    l.login = f[i + 1]
                }
                "password" => {
                    l.password = f[i + 1]
                }
                "macdef" => {
                    in_macro = true
                }
            }
            if l.machine != "" and l.login != "" and l.password != "" {
                nrc = nrc.appending(l)
                l = NetrcLine {}
            }
            i += 2
        }
        if i < f.length() and f[i] == "default" {
            break
        }
    }
    return nrc
}

function netrc_path() -> (string, Error) {
    {
        let env = os::getenv("NETRC")
        if env != "" {
            return (env, nil)
        }
    }
    let (dir, err) = os::user_home_dir()
    if err != nil {
        return ("", err)
    }
    if runtime::GOOS == "windows" {
        let legacy_path = filepath::join(dir, "_netrc")
        let (_, err) = os::stat(legacy_path)
        if err == nil {
            return (legacy_path, nil)
        }
        if not os::is_not_exist(err) {
            return ("", err)
        }
    }
    return (filepath::join(dir, ".netrc"), nil)
}

let read_netrc = sync::once_values(function() -> ([NetrcLine], Error) {
    let (path, mutable err) = netrc_path()
    if err != nil {
        return (nil, err)
    }
    let mutable data: [byte] = nil
    (data, err) = os::read_file(path)
    if err != nil {
        if os::is_not_exist(err) {
            err = nil
        }
        return (nil, err)
    }
    return (parse_netrc(data as string), nil)
})
