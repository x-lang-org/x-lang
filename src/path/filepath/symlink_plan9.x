// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/filepath/symlink_plan9.go
module filepath

import os
import strings
import syscall

function eval_symlinks_inner(path: string) -> (string, Error) {
    if path.length() > 0 {
        let (_, mutable err) = os::lstat(path)
        if err != nil {
            if strings::contains(err.error(), "not a directory") {
                err = syscall::enotdir
            }
            return ("", err)
        }
    }
    return (clean(path), nil)
}
