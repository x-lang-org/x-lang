// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/lp_windows.go
module exec

import errors
import io.fs
import os
import path.filepath
import strings

// err_not_found is the error resulting if a path search failed to find an executable file.
export let err_not_found = errors::new("executable file not found in %PATH%")

function chk_stat(file: string) -> Error {
    let (d, err) = os::stat(file)
    if err != nil {
        return err
    }
    if d.is_dir() {
        return fs::err_permission
    }
    return nil
}

function has_ext(file: string) -> boolean {
    let i = strings::last_index(file, ".")
    if i < 0 {
        return false
    }
    return strings::last_index_any(file, ":\\/") < i
}

function find_executable(file: string, exts: [string]) -> (string, Error) {
    if exts.length() == 0 {
        return (file, chk_stat(file))
    }
    if has_ext(file) {
        if chk_stat(file) == nil {
            return (file, nil)
        }
    }
    for e in exts {
        {
            let f = file + e
            if chk_stat(f) == nil {
                return (f, nil)
            }
        }
    }
    if has_ext(file) {
        return ("", fs::err_not_exist)
    }
    return ("", err_not_found)
}

function look_path_inner(file: string) -> (string, Error) {
    {
        let err = validate_look_path(file)
        if err != nil {
            return ("", &ErrorValue { name: file, err: err })
        }
    }
    return look_path_exts(file, path_ext())
}

// look_extensions finds windows executable by its dir and path.
// It uses LookPath to try appropriate extensions.
// lookExtensions does not search PATH, instead it converts `prog` into `.\prog`.
// If the path already has an extension found in PATHEXT,
// lookExtensions returns it directly without searching
// for additional extensions. For example,
// "C:\foo\example.com" would be returned as-is even if the
// program is actually "C:\foo\example.com.exe".
function look_extensions(mutable path: string, dir: string) -> (string, Error) {
    {
        let err = validate_look_path(path)
        if err != nil {
            return ("", &ErrorValue { name: path, err: err })
        }
    }
    if filepath::base(path) == path {
        path = "." + (filepath::SEPARATOR as string) + path
    }
    let exts = path_ext()
    {
        let ext = filepath::ext(path)
        if ext != "" {
            for e in exts {
                if strings::equal_fold(ext, e) {
                    return (path, nil)
                }
            }
        }
    }
    if dir == "" {
        return look_path_exts(path, exts)
    }
    if filepath::volume_name(path) != "" {
        return look_path_exts(path, exts)
    }
    if path.length() > 1 and os::is_path_separator(path[0]) {
        return look_path_exts(path, exts)
    }
    let dirandpath = filepath::join(dir, path)
    let (lp, err) = look_path_exts(dirandpath, exts)
    if err != nil {
        return ("", err)
    }
    let ext = strings::trim_prefix(lp, dirandpath)
    return (path + ext, nil)
}

function path_ext() -> [string] {
    let mutable exts: [string] = nil
    let x = os::getenv("PATHEXT")
    if x != "" {
        for e in strings::split_seq(strings::to_lower(x), ";") {
            if e == "" {
                continue
            }
            if e[0] != '.' {
                e = "." + e
            }
            exts = exts.appending(e)
        }
    } else {
        exts = [".com", ".exe", ".bat", ".cmd"]
    }
    return exts
}

// look_path_exts implements LookPath for the given PATHEXT list.
function look_path_exts(file: string, exts: [string]) -> (string, Error) {
    if strings::contains_any(file, ":\\/") {
        let (f, err) = find_executable(file, exts)
        if err == nil {
            return (f, nil)
        }
        return ("", &ErrorValue { name: file, err: err })
    }
    let mutable dotf: string = ""
    let mutable dot_err: Error = nil
    {
        let (_, found) = os::lookup_env("NoDefaultCurrentDirectoryInExePath")
        if not found {
            {
                let (f, err) = find_executable(filepath::join(".", file), exts)
                if err == nil {
                    if execerrdot.value() == "0" {
                        execerrdot.inc_non_default()
                        return (f, nil)
                    }
                    (dotf, dot_err) = (f, &ErrorValue { name: file, err: err_dot })
                }
            }
        }
    }
    let path = os::getenv("path")
    for dir in filepath::split_list(path) {
        if dir == "" {
            continue
        }
        {
            let (f, err) = find_executable(filepath::join(dir, file), exts)
            if err == nil {
                if dot_err != nil {
                    let (dotfi, dotfi_err) = os::lstat(dotf)
                    let (fi, fi_err) = os::lstat(f)
                    if dotfi_err != nil or fi_err != nil or not os::same_file(dotfi, fi) {
                        return (dotf, dot_err)
                    }
                }
                if not filepath::is_abs(f) {
                    if execerrdot.value() != "0" {
                        if dot_err == nil {
                            (dotf, dot_err) = (f, &ErrorValue { name: file, err: err_dot })
                        }
                        continue
                    }
                    execerrdot.inc_non_default()
                }
                return (f, nil)
            }
        }
    }
    if dot_err != nil {
        return (dotf, dot_err)
    }
    return ("", &ErrorValue { name: file, err: err_not_found })
}
