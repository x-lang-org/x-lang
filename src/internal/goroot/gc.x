// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gc

// Translated from go1.27.5 src/internal/goroot/gc.go
module goroot

import os
import os.exec
import path.filepath
import strings
import sync

// is_standard_package reports whether path is a standard package,
// given goroot and compiler. readDir accepts OS filesystem paths.
export function is_standard_package(read_dir: (string) -> ([os::DirEntry], Error), goroot: string, compiler: string, path: string) -> boolean {
    when compiler is {
        "gc" => {
            let dir = filepath::join(goroot, "src", path)
            let (dirents, err) = read_dir(dir)
            if err != nil {
                return false
            }
            for dirent in dirents {
                if strings::has_suffix(dirent.name(), ".go") {
                    return true
                }
            }
            return false
        }
        "gccgo" => {
            return gccgo_search.is_standard(path)
        }
        _ => {
            panic("unknown compiler " + compiler)
        }
    }
}

// GccgoDirs holds the gccgo search directories.
struct GccgoDirs {
    once: sync::Once,
    dirs: [string],
}

// gccgo_search is used to check whether a gccgo package exists in the
// standard library.
let mutable gccgo_search = GccgoDirs {}

// GccgoDirs.init finds the gccgo search directories. If this fails it leaves dirs == nil.
function (mutable gd: &GccgoDirs).init() {
    let mutable gccgo = os::getenv("GCCGO")
    if gccgo == "" {
        gccgo = "gccgo"
    }
    let (bin, mutable err) = exec::look_path(gccgo)
    if err != nil {
        return
    }
    let mutable all_dirs: [byte] = nil
    (all_dirs, err) = exec::command(bin, "-print-search-dirs").output()
    if err != nil {
        return
    }
    let mutable version_b: [byte] = nil
    (version_b, err) = exec::command(bin, "-dumpversion").output()
    if err != nil {
        return
    }
    let version = strings::trim_space(version_b as string)
    let mutable machine_b: [byte] = nil
    (machine_b, err) = exec::command(bin, "-dumpmachine").output()
    if err != nil {
        return
    }
    let machine = strings::trim_space(machine_b as string)
    let dirs_entries = strings::split(all_dirs as string, "\n")
    const PREFIX = "libraries: ="
    let mutable dirs: [string] = nil
    for dir_entry in dirs_entries {
        {
            let (after, ok) = strings::cut_prefix(dir_entry, PREFIX)
            if ok {
                dirs = filepath::split_list(after)
                break
            }
        }
    }
    if dirs.length() == 0 {
        return
    }
    let mutable last_dirs: [string] = nil
    for dir in dirs {
        let mutable go_dir = filepath::join(dir, "go", version)
        {
            let (mutable fi, mutable err) = os::stat(go_dir)
            if err == nil and fi.is_dir() {
                gd.dirs = gd.dirs.appending(go_dir)
                go_dir = filepath::join(go_dir, machine)
                {
                    (fi, err) = os::stat(go_dir)
                    if err == nil and fi.is_dir() {
                        gd.dirs = gd.dirs.appending(go_dir)
                    }
                }
            }
        }
        {
            let (fi, err) = os::stat(dir)
            if err == nil and fi.is_dir() {
                last_dirs = last_dirs.appending(dir)
            }
        }
    }
    gd.dirs = gd.dirs.extend(last_dirs)
}

// GccgoDirs.is_standard reports whether path is a standard library for gccgo.
function (mutable gd: &GccgoDirs).is_standard(path: string) -> boolean {
    let mutable i = strings::index(path, "/")
    if i < 0 {
        i = path.length()
    }
    if strings::contains(path[..<i], ".") {
        return false
    }
    if path == "unsafe" {
        return true
    }
    gd.once.do(gd.init)
    if gd.dirs == nil {
        return true
    }
    for dir in gd.dirs {
        let full = filepath::join(dir, path) + ".gox"
        {
            let (fi, err) = os::stat(full)
            if err == nil and not fi.is_dir() {
                return true
            }
        }
    }
    return false
}
