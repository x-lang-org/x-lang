// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/objabi/util.go
module objabi

import fmt
import strings
import internal.buildcfg

export const ELF_RELOC_OFFSET = 256

export const MACHO_RELOC_OFFSET = 2048

export const GLOBAL_DICT_PREFIX = ".dict"

// header_string returns the toolchain configuration string written in
// Go object headers. This string ensures we don't attempt to import
// or link object files that are incompatible with each other. This
// string always starts with "go object ".
export function header_string() -> string {
    let mutable arch_extra = ""
    {
        let (k, v) = buildcfg::gogoarch()
        if k != "" and v != "" {
            arch_extra = " " + k + "=" + v
        }
    }
    return fmt::sprintf("go object %s %s %s%s X:%s\n", buildcfg::goos, buildcfg::goarch, buildcfg::version, arch_extra, strings::join(buildcfg::experiment.enabled(), ","))
}
