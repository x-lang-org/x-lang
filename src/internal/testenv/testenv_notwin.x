// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/internal/testenv/testenv_notwin.go
module testenv

import fmt
import os
import path.filepath
import runtime
import sync

let has_symlink_inner = sync::once_values(function() -> (boolean, string) {
    when runtime::GOOS is {
        "plan9" => {
            return (false, "")
        }
        "android" | "wasip1" => {
            let (dir, err) = os::mkdir_temp("", "")
            if err != nil {
                return (false, "")
            }
            defer function() {
                _ = os::remove_all(dir)
            }()
            let fpath = filepath::join(dir, "testfile.txt")
            {
                let err = os::write_file(fpath, nil, 0o644)
                if err != nil {
                    return (false, "")
                }
            }
            {
                let err = os::symlink(fpath, filepath::join(dir, "testlink"))
                if err != nil {
                    if syscall_is_not_supported(err) {
                        return (false, fmt::sprintf("symlinks unsupported: %s", err.error()))
                    }
                    return (false, "")
                }
            }
        }
    }
    return (true, "")
})
