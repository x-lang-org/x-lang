// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/pathcache/lookpath.go
module pathcache

import cmd.internal.par
import os.exec

let mutable look_path_cache = par::ErrCache<string, string> {}

// look_path wraps exec.LookPath and caches the result
// which can be called by multiple Goroutines at the same time.
export function look_path(file: string) -> (string, Error) {
    return look_path_cache.do(file, function() -> (string, Error) {
        return exec::look_path(file)
    })
}
