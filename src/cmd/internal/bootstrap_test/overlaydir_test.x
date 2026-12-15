// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/internal/bootstrap_test/overlaydir_test.x
module bootstrap_test

import io
import io.fs
import os
import path.filepath
import strings

// overlay_dir makes a minimal-overhead copy of srcRoot in which new files may be added.
// TODO: Once we no longer need to support the misc module in GOPATH mode,
// factor this function out into a package to reduce duplication.
function overlay_dir(mutable dst_root: string, mutable src_root: string) -> Error {
    dst_root = filepath::clean(dst_root)
    {
        let err = os::mkdir_all(dst_root, 0o777)
        if err != nil {
            return err
        }
    }
    let (_re_0_0, err) = filepath::abs(src_root)
    src_root = _re_0_0
    if err != nil {
        return err
    }
    return filepath::walk_dir(src_root, function(src_path: string, entry: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil or src_path == src_root {
            return err
        }
        if filepath::base(src_path) == "testdata" {
            return fs::skip_dir
        }
        let mutable suffix = strings::trim_prefix(src_path, src_root)
        while suffix.length() > 0 and suffix[0] == filepath::SEPARATOR {
            suffix = suffix[1..]
        }
        let dst_path = filepath::join(dst_root, suffix)
        let (mutable info, _re_1_1) = entry.info()
        err = _re_1_1
        if err != nil {
            return err
        }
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
            let err = os::link(src_path, dst_path)
            if err == nil {
                return nil
            }
        }
        let (mutable src, _re_2_1) = os::open(src_path)
        err = _re_2_1
        if err != nil {
            return err
        }
        defer src.close()
        let (mutable dst, _re_3_1) = os::open_file(dst_path, os::O_WRONLY | os::O_CREATE | os::O_EXCL, perm)
        err = _re_3_1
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
