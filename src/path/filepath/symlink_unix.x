// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows && !plan9

// X 0.0.1 — src/path/filepath/symlink_unix.x
module filepath

function eval_symlinks_inner(path: string) -> (string, Error) {
    return walk_symlinks(path)
}
