// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/x86/ytab.go
module x86

// ARG_LIST_MAX specifies upper arg count limit expected to be carried by obj.Prog.
// Max obj.Prog.RestArgs.length() can be inferred from this to be 4.
const ARG_LIST_MAX: integer = 6

type ArgList = [uint8; ARG_LIST_MAX]

struct Ytab {
    zcase: uint8,
    zoffset: uint8,
    args: ArgList,
}

// Returns true if yt is compatible with args.
// Elements from args and yt.args are used
// to index ycover table like `ycover[args[i]+yt.args[i]]`.
// This means that args should contain values that already
// multiplied by Ymax.
function (yt: &Ytab).match(args: [integer]) -> boolean {
    if args.length() < yt.args.length() and yt.args[args.length()] != YXXX {
        return false
    }
    for i in 0..<args.length() {
        if ycover[args[i] + (yt.args[i] as integer)] == 0 {
            return false
        }
    }
    return true
}
