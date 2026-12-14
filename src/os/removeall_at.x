// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || wasip1 || windows

// Translated from go1.27.5 src/os/removeall_at.go
module os

import io
import runtime
import syscall
import unsafe as _

//go:linkname remove_all_inner os.removeAll
function remove_all_inner(path: string) -> Error {
    if path == "" {
        return nil
    }
    if ends_with_dot(path) {
        return &PathError { op: "RemoveAll", path: path, err: syscall::EINVAL }
    }
    let mutable err = remove(path)
    if err == nil or is_not_exist(err) {
        return nil
    }
    let (parent_dir, base) = split_path(path)
    let mutable flag = O_RDONLY
    if runtime::GOOS == "windows" {
        flag = O_WRONLY | O_RDWR
    }
    let mutable parent: &File = nil
    (parent, err) = open_file(parent_dir, flag, 0)
    if is_not_exist(err) {
        return nil
    }
    if err != nil {
        return err
    }
    defer parent.close()
    {
        let mutable err = remove_all_from(parent.fd() as SysfdType, base)
        if err != nil {
            {
                let (mutable path_err, ok) = try_as<&PathError>(err)
                if ok {
                    path_err.path = parent_dir + (PATH_SEPARATOR as string) + path_err.path
                    err = path_err
                }
            }
            return err
        }
    }
    return nil
}

//go:linkname remove_all_from os.removeAllFrom
function remove_all_from(parent_fd: SysfdType, base: string) -> Error {
    let err = removefileat(parent_fd, base)
    if err == nil or is_not_exist(err) {
        return nil
    }
    if err != syscall::EISDIR and err != syscall::EPERM and err != syscall::EACCES {
        return &PathError { op: "unlinkat", path: base, err: err }
    }
    let u_err = err
    let mutable recurse_err: Error = nil
    loop {
        const REQ_SIZE = 1024
        let mutable resp_size: integer = 0
        let (mutable file, mutable err) = open_dir_at(parent_fd, base)
        if err != nil {
            if is_not_exist(err) {
                return nil
            }
            if err == syscall::ENOTDIR {
                return &PathError { op: "unlinkat", path: base, err: u_err }
            }
            {
                let (_, ok) = try_as<ErrSymlink>(err)
                if ok {
                    err = u_err
                }
            }
            recurse_err = &PathError { op: "openfdat", path: base, err: err }
            break
        }
        loop {
            let mutable num_err = 0
            let (names, read_err) = file.readdirnames(REQ_SIZE)
            if read_err != nil and read_err != io::eof {
                file.close()
                if is_not_exist(read_err) {
                    return nil
                }
                return &PathError { op: "readdirnames", path: base, err: read_err }
            }
            resp_size = names.length()
            for name in names {
                let err = remove_all_from(file.fd() as SysfdType, name)
                if err != nil {
                    {
                        let (mutable path_err, ok) = try_as<&PathError>(err)
                        if ok {
                            path_err.path = base + (PATH_SEPARATOR as string) + path_err.path
                        }
                    }
                    num_err += 1
                    if recurse_err == nil {
                        recurse_err = err
                    }
                }
            }
            if num_err != REQ_SIZE {
                break
            }
        }
        file.close()
        if resp_size < REQ_SIZE {
            break
        }
    }
    let unlink_error = removedirat(parent_fd, base)
    if unlink_error == nil or is_not_exist(unlink_error) {
        return nil
    }
    if recurse_err != nil {
        return recurse_err
    }
    return &PathError { op: "unlinkat", path: base, err: unlink_error }
}

//go:linkname open_dir_at os.openDirAt
// open_dir_at opens a directory name relative to the directory referred to by
// the file descriptor dirfd. If name is anything but a directory (this
// includes a symlink to one), it should return an error. Other than that this
// should act like openFileNolog.
// This acts like openFileNolog rather than OpenFile because
// we are going to (try to) remove the file.
// The contents of this file are not relevant for test caching.
function open_dir_at(dirfd: SysfdType, name: string) -> (&File, Error) {
    let (fd, err) = root_open_dir(dirfd, name)
    if err != nil {
        return (nil, err)
    }
    return new_dir_file(fd, name)
}
