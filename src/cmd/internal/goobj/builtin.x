// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/goobj/builtin.go
module goobj

import internal.buildcfg

// n_builtin returns the number of listed builtin
// symbols.
export function n_builtin() -> integer {
    return builtins.length()
}

// builtin_name returns the name and ABI of the i-th
// builtin symbol.
export function builtin_name(i: integer) -> (string, integer) {
    return (builtins[i].name, builtins[i].abi)
}

// builtin_idx returns the index of the builtin with the
// given name and abi, or -1 if it is not a builtin.
export function builtin_idx(name: string, abi: integer) -> integer {
    let (i, ok) = builtin_map[name]
    if not ok {
        return -1
    }
    if buildcfg::experiment.flags.regabi_wrappers and builtins[i].abi != abi {
        return -1
    }
    return i
}

let mutable builtin_map: {string: integer} = nil

function init() {
    builtin_map = ({string: integer})::with_capacity(builtins.length())
    for (i, b) in builtins {
        builtin_map[b.name] = i
    }
}
