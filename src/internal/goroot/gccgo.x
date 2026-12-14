// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gccgo

// Translated from go1.27.5 src/internal/goroot/gccgo.go
module goroot

import os
import path.filepath
import strings

// is_standard_package reports whether path is a standard package,
// given goroot and compiler.
export function is_standard_package(goroot: string, compiler: string, path: string) -> boolean {
    when compiler is {
        "gc" => {
            let dir = filepath::join(goroot, "src", path)
            let (dirents, err) = os::read_dir(dir)
            if err != nil {
                return false
            }
            for dirent in dirents {
                if strings::has_suffix(dirent.name(), ".go") {
                    return true
                }
            }
            return false
        }
        "gccgo" => {
            return stdpkg[path]
        }
        _ => {
            panic("unknown compiler " + compiler)
        }
    }
}
