// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/getwd.go
module os

import runtime
import sync
import syscall
import unsafe as _

//go:linkname getwd_cache os.getwdCache
let mutable getwd_cache: struct { export mutex: sync::Mutex, dir: string }

//go:linkname getwd os.Getwd
// getwd returns an absolute path name corresponding to the
// current directory. If the current directory can be
// reached via multiple paths (due to symbolic links),
// Getwd may return any one of them.
// On Unix platforms, if the environment variable PWD
// provides an absolute name, and it is a name of the
// current directory, it is returned.
export function getwd() -> (string, Error) {
    let mutable dir: string = ""
    let mutable err: Error = nil
    if runtime::GOOS == "windows" or runtime::GOOS == "plan9" {
        (dir, err) = syscall::getwd()
        return (dir, new_syscall_error("getwd", err))
    }
    let mutable dot: FileInfo = nil
    dir = getenv("PWD")
    if dir.length() > 0 and dir[0] == '/' {
        (dot, err) = stat_nolog(".")
        if err != nil {
            return ("", err)
        }
        let (d, err) = stat_nolog(dir)
        if err == nil and same_file(dot, d) {
            return (dir, nil)
        }
    }
    if syscall::IMPLEMENTS_GETWD {
        (dir, err) = ignoring_eintr2(syscall::getwd)
        if err != syscall::ENAMETOOLONG and err != syscall::EINVAL and err != ERR_ERANGE and err != ERR_ENOMEM {
            return (dir, new_syscall_error("getwd", err))
        }
    }
    if dot == nil {
        (dot, err) = stat_nolog(".")
        if err != nil {
            return ("", err)
        }
    }
    getwd_cache.mutex.lock()
    dir = getwd_cache.dir
    getwd_cache.mutex.unlock()
    if dir.length() > 0 {
        let (d, err) = stat_nolog(dir)
        if err == nil and same_file(dot, d) {
            return (dir, nil)
        }
    }
    let mutable root: FileInfo = nil
    (root, err) = stat_nolog("/")
    if err != nil {
        return ("", err)
    }
    if same_file(root, dot) {
        return ("/", nil)
    }
    dir = ""
    {
        let mutable parent = ".."
        loop {
            if parent.length() >= 1024 {
                return ("", new_syscall_error("getwd", syscall::ENAMETOOLONG))
            }
            let (mutable fd, mutable err) = open_dir_nolog(parent)
            if err != nil {
                return ("", err)
            }
            loop {
                let (names, err) = fd.readdirnames(100)
                if err != nil {
                    fd.close()
                    if syscall::IMPLEMENTS_GETWD {
                        return ("", new_syscall_error("getwd", syscall::ENAMETOOLONG))
                    }
                    return ("", new_syscall_error("getwd", ERR_ENOSYS))
                }
                for name in names {
                    let (d, _) = lstat_nolog(parent + "/" + name)
                    if same_file(d, dot) {
                        dir = "/" + name + dir
                        jump 'found
                    }
                }
            }
            label 'found:
            let mutable pd: FileInfo = nil
            (pd, err) = fd.stat()
            fd.close()
            if err != nil {
                return ("", err)
            }
            if same_file(pd, root) {
                break
            }
            dot = pd
            parent = "../" + parent
        }
    }
    getwd_cache.mutex.lock()
    getwd_cache.dir = dir
    getwd_cache.mutex.unlock()
    return (dir, nil)
}
