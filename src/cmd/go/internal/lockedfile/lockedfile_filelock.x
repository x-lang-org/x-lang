// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/lockedfile_filelock.go
module lockedfile

import io.fs
import os
import cmd.go.internal.lockedfile.internal.filelock

function open_file_inner(name: string, flag: integer, perm: fs::FileMode) -> (&os::File, Error) {
    let (mutable f, mutable err) = os::open_file(name, flag & ~os::O_TRUNC, perm)
    if err != nil {
        return (nil, err)
    }
    when flag & (os::O_RDONLY | os::O_WRONLY | os::O_RDWR) is {
        os::O_WRONLY | os::O_RDWR => {
            err = filelock::lock(f)
        }
        _ => {
            err = filelock::r_lock(f)
        }
    }
    if err != nil {
        f.close()
        return (nil, err)
    }
    if flag & os::O_TRUNC == os::O_TRUNC {
        {
            let err = f.truncate(0)
            if err != nil {
                {
                    let (fi, stat_err) = f.stat()
                    if stat_err != nil or fi.mode().is_regular() {
                        filelock::unlock(f)
                        f.close()
                        return (nil, err)
                    }
                }
            }
        }
    }
    return (f, nil)
}

function close_file(mutable f: &os::File) -> Error {
    let mutable err = filelock::unlock(f)
    {
        let close_err = f.close()
        if err == nil {
            err = close_err
        }
    }
    return err
}
