// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || openbsd

// Translated from go1.27.5 src/os/executable_path.go
module os

import unsafe as _

//go:linkname init_wd os.initWd
// We query the working directory at init, to use it later to search for the
// executable file
// errWd will be checked later, if we need to use initWd
let mutable init_wd

//go:linkname err_wd os.errWd
let mutable err_wd

//go:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    let mutable exe_path: string = ""
    if args.length() == 0 or args[0] == "" {
        return ("", err_not_exist)
    }
    if is_path_separator(args[0][0]) {
        exe_path = args[0]
    } else {
        {
            let mutable i = 1
            while i < args[0].length() {
                if is_path_separator(args[0][i]) {
                    if err_wd != nil {
                        return ("", err_wd)
                    }
                    exe_path = init_wd + (PATH_SEPARATOR as string) + args[0]
                    break
                }
                i += 1
            }
        }
    }
    if exe_path != "" {
        {
            let err = is_executable(exe_path)
            if err != nil {
                return ("", err)
            }
        }
        return (exe_path, nil)
    }
    for dir in split_path_list(getenv("PATH")) {
        if dir.length() == 0 {
            dir = "."
        }
        if not is_path_separator(dir[0]) {
            if err_wd != nil {
                return ("", err_wd)
            }
            dir = init_wd + (PATH_SEPARATOR as string) + dir
        }
        exe_path = dir + (PATH_SEPARATOR as string) + args[0]
        when is_executable(exe_path) is {
            nil => {
                return (exe_path, nil)
            }
            err_permission => {
                return ("", err_permission)
            }
        }
    }
    return ("", err_not_exist)
}

//go:linkname is_executable os.isExecutable
// is_executable returns an error if a given file is not an executable.
function is_executable(path: string) -> Error {
    let (stat_1, err) = stat(path)
    if err != nil {
        return err
    }
    let mode = stat_1.mode()
    if not mode.is_regular() {
        return err_permission
    }
    if mode & 0o111 == 0 {
        return err_permission
    }
    return nil
}

//go:linkname split_path_list os.splitPathList
// split_path_list splits a path list.
// This is based on genSplit from strings/strings.go
function split_path_list(path_list: string) -> [string] {
    if path_list == "" {
        return nil
    }
    let mutable n = 1
    {
        let mutable i = 0
        while i < path_list.length() {
            if path_list[i] == PATH_LIST_SEPARATOR {
                n += 1
            }
            i += 1
        }
    }
    let mutable start = 0
    let mutable a = ([string])::with_length(n)
    let mutable na = 0
    {
        let mutable i = 0
        while i + 1 <= path_list.length() and na + 1 < n {
            if path_list[i] == PATH_LIST_SEPARATOR {
                a[na] = path_list[start..<i]
                na += 1
                start = i + 1
            }
            i += 1
        }
    }
    a[na] = path_list[start..]
    return a[..<na + 1]
}
