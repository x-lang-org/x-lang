// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/sym/symbol.go
module sym

import cmd.internal.obj
import internal.buildcfg

export const SYM_VER_ABI0 = 0

export const SYM_VER_ABI_INTERNAL = 1

export const SYM_VER_ABI_COUNT = 2

export const SYM_VER_STATIC = 10

export function abi_to_version(abi: obj::ABI) -> integer {
    when abi is {
        obj::ABI0 => {
            return SYM_VER_ABI0
        }
        obj::ABI_INTERNAL => {
            if not buildcfg::experiment.flags.regabi_wrappers {
                return SYM_VER_ABI0
            }
            return SYM_VER_ABI_INTERNAL
        }
    }
    return -1
}

export function version_to_abi(v: integer) -> (obj::ABI, boolean) {
    when v is {
        SYM_VER_ABI0 => {
            return (obj::ABI0, true)
        }
        SYM_VER_ABI_INTERNAL => {
            return (obj::ABI_INTERNAL, true)
        }
    }
    return (~(0 as obj::ABI), false)
}
