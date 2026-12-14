// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/load/path.go
module load

import path.filepath

// expand_path returns the symlink-expanded form of path.
function expand_path(p: string) -> string {
    let (x, err) = filepath::eval_symlinks(p)
    if err == nil {
        return x
    }
    return p
}
