// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/exec/lp_unix.go
module exec

import errors
import internal.syscall.unix
import io.fs
import os
import path.filepath
import strings
import syscall

// err_not_found is the error resulting if a path search failed to find an executable file.
export let err_not_found = errors::new("executable file not found in $PATH")

function find_executable(file: string) -> Error {
    let (d, mutable err) = os::stat(file)
    if err != nil {
        return err
    }
    let m = d.mode()
    if m.is_dir() {
        return syscall::EISDIR
    }
    err = unix::eaccess(file, unix::X_OK)
    if err == nil or (err != syscall::ENOSYS and err != syscall::EPERM) {
        return err
    }
    if m & 0o111 != 0 {
        return nil
    }
    return fs::err_permission
}

function look_path_inner(file: string) -> (string, Error) {
    {
        let err = validate_look_path(file)
        if err != nil {
            return ("", &ErrorValue { name: file, err: err })
        }
    }
    if strings::contains(file, "/") {
        let err = find_executable(file)
        if err == nil {
            return (file, nil)
        }
        return ("", &ErrorValue { name: file, err: err })
    }
    let path = os::getenv("PATH")
    for dir in filepath::split_list(path) {
        if dir == "" {
            dir = "."
        }
        let path = filepath::join(dir, file)
        {
            let err = find_executable(path)
            if err == nil {
                if not filepath::is_abs(path) {
                    if execerrdot.value() != "0" {
                        return (path, &ErrorValue { name: file, err: err_dot })
                    }
                    execerrdot.inc_non_default()
                }
                return (path, nil)
            }
        }
    }
    return ("", &ErrorValue { name: file, err: err_not_found })
}

// look_extensions is a no-op on non-Windows platforms, since
// they do not restrict executables to specific extensions.
function look_extensions(path: string, dir: string) -> (string, Error) {
    return (path, nil)
}
