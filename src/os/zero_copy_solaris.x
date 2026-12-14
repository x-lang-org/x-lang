// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/zero_copy_solaris.go
module os

import internal.poll
import io
import runtime
import syscall

function (f: &File).write_to_inner(w: io::Writer) -> (int64, boolean, Error) {
    return (0, false, nil)
}

// File.read_from_inner is basically a refactor of net.sendFile, but adapted to work for the target of *File.
function (mutable f: &File).read_from_inner(mutable r: io::Reader) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    let mutable remain: int64 = 0
    let (mutable lr, ok) = try_as<&io::LimitedReader>(r)
    if ok {
        (remain, r) = (lr.n, lr.r)
        if remain <= 0 {
            return (0, true, nil)
        }
    }
    let mutable src: &File = nil
    when r is {
        &File as v => {
            src = v
        }
        FileWithoutWriteTo as v => {
            src = v.file
        }
        _ => {
            return (0, false, nil)
        }
    }
    if src.check_valid("ReadFrom") != nil {
        return (0, false, nil)
    }
    if f.file.pfd.sysfd == src.file.pfd.sysfd {
        return (0, false, nil)
    }
    if runtime::GOOS == "illumos" {
        let (fi, err) = f.stat()
        if err != nil {
            return (0, false, nil)
        }
        let (st, ok) = try_as<&syscall::Stat_t>(fi.sys())
        if not ok {
            return (0, false, nil)
        }
        {
            let typ = st.mode & syscall::S_IFMT
            if typ != syscall::S_IFREG {
                return (0, false, nil)
            }
        }
    }
    let mutable sc: syscall::RawConn = nil
    (sc, err) = src.syscall_conn()
    if err != nil {
        return (written, handled, err)
    }
    let rerr = sc.read(function(fd: uintptr) -> boolean {
        (written, err, handled) = poll::send_file(&f.file.pfd, fd, remain)
        return true
    })
    if lr != nil {
        lr.n = remain - written
    }
    if err == nil {
        err = rerr
    }
    return (written, handled, wrap_syscall_error("sendfile", err))
}
