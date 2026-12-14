// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/cgotest/overlaydir.go
module cgotest

import io
import os
import path.filepath
import strings

// overlay_dir makes a minimal-overhead copy of srcRoot in which new files may be added.
export function overlay_dir(mutable dst_root: string, mutable src_root: string) -> Error {
    dst_root = filepath::clean(dst_root)
    {
        let err = os::mkdir_all(dst_root, 0o777)
        if err != nil {
            return err
        }
    }
    let mutable err: Error = nil
    (src_root, err) = filepath::abs(src_root)
    if err != nil {
        return err
    }
    return filepath::walk(src_root, function(src_path: string, mutable info: os::FileInfo, mutable err: Error) -> Error {
        if err != nil or src_path == src_root {
            return err
        }
        let mutable suffix = strings::trim_prefix(src_path, src_root)
        while suffix.length() > 0 and suffix[0] == filepath::SEPARATOR {
            suffix = suffix[1..]
        }
        let dst_path = filepath::join(dst_root, suffix)
        let mutable perm = info.mode() & os::MODE_PERM
        if info.mode() & os::MODE_SYMLINK != 0 {
            (info, err) = os::stat(src_path)
            if err != nil {
                return err
            }
            perm = info.mode() & os::MODE_PERM
        }
        if info.is_dir() {
            return os::mkdir_all(dst_path, perm | 0o200)
        }
        {
            let err = os::symlink(src_path, dst_path)
            if err == nil {
                return nil
            }
        }
        let mutable src: &os::File = nil
        (src, err) = os::open(src_path)
        if err != nil {
            return err
        }
        defer src.close()
        let mutable dst: &os::File = nil
        (dst, err) = os::open_file(dst_path, os::O_WRONLY | os::O_CREATE | os::O_EXCL, perm)
        if err != nil {
            return err
        }
        (_, err) = io::copy(dst, src)
        {
            let close_err = dst.close()
            if err == nil {
                err = close_err
            }
        }
        return err
    })
}
