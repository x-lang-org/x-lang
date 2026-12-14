// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/base/env.go
module base

import cmd.go.internal.cfg
import fmt
import os
import path.filepath
import runtime

// append_pwd returns the result of appending PWD=dir to the environment base.
// The resulting environment makes os.Getwd more efficient for a subprocess
// running in dir, and also improves the accuracy of paths relative to dir
// if one or more elements of dir is a symlink.
export function append_pwd(base: [string], dir: string) -> [string] {
    if not filepath::is_abs(dir) {
        panic(fmt::sprintf("AppendPWD with relative path %q", dir))
    }
    return base.appending("PWD=" + dir)
}

// append_path returns the result of appending PATH=$GOROOT/bin:$PATH
// (or the platform equivalent) to the environment base.
export function append_path(base: [string]) -> [string] {
    if cfg::goroo_tbin == "" {
        return base
    }
    let mutable path_var = "PATH"
    if runtime::GOOS == "plan9" {
        path_var = "path"
    }
    let path = os::getenv(path_var)
    if path == "" {
        return base.appending(path_var + "=" + cfg::goroo_tbin)
    }
    return base.appending(path_var + "=" + cfg::goroo_tbin + (os::PATH_LIST_SEPARATOR as string) + path)
}
