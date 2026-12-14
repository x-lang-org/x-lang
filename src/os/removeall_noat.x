// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (js && wasm) || plan9

// Translated from go1.27.5 src/os/removeall_noat.go
module os

import io
import runtime
import syscall
import unsafe as _

//go:linkname remove_all_inner os.removeAll
function remove_all_inner(mutable path: string) -> Error {
    if path == "" {
        return nil
    }
    while path.length() > 1 and is_path_separator(path[path.length() - 1]) {
        path = path[..<path.length() - 1]
    }
    if ends_with_dot(path) {
        return &PathError { op: "RemoveAll", path: path, err: syscall::EINVAL }
    }
    let mutable err = remove(path)
    if err == nil or is_not_exist(err) {
        return nil
    }
    let (dir, serr) = lstat(path)
    if serr != nil {
        {
            let (serr, ok) = try_as<&PathError>(serr)
            if ok and (is_not_exist(serr.err) or serr.err == syscall::ENOTDIR) {
                return nil
            }
        }
        return serr
    }
    if not dir.is_dir() {
        return err
    }
    err = nil
    loop {
        let (mutable fd, mutable err) = open(path)
        if err != nil {
            if is_not_exist(err) {
                return nil
            }
            return err
        }
        const REQ_SIZE = 1024
        let mutable names: [string] = nil
        let mutable read_err: Error = nil
        loop {
            let mutable num_err = 0
            (names, read_err) = fd.readdirnames(REQ_SIZE)
            for name in names {
                let err1 = remove_all(path + (PATH_SEPARATOR as string) + name)
                if err == nil {
                    err = err1
                }
                if err1 != nil {
                    num_err += 1
                }
            }
            if num_err != REQ_SIZE {
                break
            }
        }
        fd.close()
        if read_err == io::eof {
            break
        }
        if err == nil {
            err = read_err
        }
        if names.length() == 0 {
            break
        }
        if names.length() < REQ_SIZE {
            let err1 = remove(path)
            if err1 == nil or is_not_exist(err1) {
                return nil
            }
            if err != nil {
                return err
            }
        }
    }
    let mutable err1 = remove(path)
    if err1 == nil or is_not_exist(err1) {
        return nil
    }
    if runtime::GOOS == "windows" and is_permission(err1) {
        {
            let (fs, mutable err) = stat(path)
            if err == nil {
                {
                    err = chmod(path, (0o200 | (fs.mode() as integer)) as FileMode)
                    if err == nil {
                        err1 = remove(path)
                    }
                }
            }
        }
    }
    if err == nil {
        err = err1
    }
    return err
}
