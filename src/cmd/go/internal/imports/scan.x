// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/imports/scan.go
module imports

import fmt
import io.fs
import path.filepath
import sort
import strconv
import strings
import cmd.go.internal.fsys

export function scan_dir(path: string, tags: {string: boolean}) -> ([string], [string], Error) {
    let (dirs, err) = fsys::read_dir(path)
    if err != nil {
        return (nil, nil, err)
    }
    let mutable files: [string] = nil
    for dir in dirs {
        let name = dir.name()
        if dir.type() & fs::MODE_SYMLINK != 0 {
            let (info, err) = fsys::stat(filepath::join(path, name))
            if err != nil {
                continue
            }
            dir = fs::file_info_to_dir_entry(info)
        }
        if dir.type().is_regular() and not strings::has_prefix(name, "_") and not strings::has_prefix(name, ".") and (strings::has_suffix(name, ".go") or strings::has_suffix(name, ".x")) and match_file(name, tags) {
            files = files.appending(filepath::join(path, name))
        }
    }
    return scan_files_inner(files, tags, false)
}

export function scan_files(files: [string], tags: {string: boolean}) -> ([string], [string], Error) {
    return scan_files_inner(files, tags, true)
}

function scan_files_inner(files: [string], tags: {string: boolean}, explicit_files: boolean) -> ([string], [string], Error) {
    let imports = ({string: boolean})::new()
    let test_imports = ({string: boolean})::new()
    let mutable num_files = 0
    label 'files:
    for name in files {
        let (mutable r, mutable err) = fsys::open(name)
        if err != nil {
            return (nil, nil, err)
        }
        let mutable list: [string] = nil
        let mutable data: [byte] = nil
        (data, err) = read_imports(r, false, &list)
        r.close()
        if err != nil {
            return (nil, nil, fmt::errorf("reading %s: %v", name, err))
        }
        for path in list {
            if path == "\"C\"" and not tags["cgo"] and not tags["*"] {
                continue 'files
            }
        }
        if not explicit_files and not should_build(data, tags) {
            continue
        }
        num_files += 1
        let mutable m = imports
        if strings::has_suffix(name, "_test.go") or strings::has_suffix(name, "_test.x") {
            m = test_imports
        }
        for p in list {
            let (q, err) = strconv::unquote(p)
            if err != nil {
                continue
            }
            m[q] = true
        }
    }
    if num_files == 0 {
        return (nil, nil, err_no_go)
    }
    return (keys(imports), keys(test_imports), nil)
}

export let err_no_go = fmt::errorf("no Go source files")

function keys(m: {string: boolean}) -> [string] {
    let mutable list = ([string])::with_capacity(m.length())
    for k in m.keys() {
        list = list.appending(k)
    }
    sort::strings(list)
    return list
}
