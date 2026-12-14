// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/dist/exec.go
module main

import os.exec
import strings
import unsafe as _

//go:linkname set_dir cmd/dist.setDir
// set_dir sets cmd.Dir to dir, and also adds PWD=dir to cmd's environment.
function set_dir(mutable cmd: &exec::Cmd, dir: string) {
    cmd.dir = dir
    if cmd.env != nil {
        set_env(cmd, "PWD", dir)
    }
}

//go:linkname set_env cmd/dist.setEnv
// set_env sets cmd.Env so that key = value.
function set_env(mutable cmd: &exec::Cmd, key: string, value: string) {
    cmd.env = cmd.environ().appending(key + "=" + value)
}

//go:linkname unset_env cmd/dist.unsetEnv
// unset_env sets cmd.Env so that key is not present in the environment.
function unset_env(mutable cmd: &exec::Cmd, key: string) {
    cmd.env = cmd.environ()
    let prefix = key + "="
    let mutable new_env: [string] = []
    for entry in cmd.env {
        if strings::has_prefix(entry, prefix) {
            continue
        }
        new_env = new_env.appending(entry)
    }
    cmd.env = new_env
}
