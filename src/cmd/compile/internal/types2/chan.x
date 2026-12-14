// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/chan.go
module types2

// A Chan represents a channel type.
export struct Chan {
    dir_field: ChanDir,
    elem_field: Type,
}

// A ChanDir value indicates a channel direction.
export type ChanDir = integer

export const SEND_RECV: ChanDir = 0

export const SEND_ONLY: ChanDir = 1

export const RECV_ONLY: ChanDir = 2

// new_chan returns a new channel type for the given direction and element type.
export function new_chan(dir: ChanDir, elem: Type) -> &Chan {
    return &Chan { dir_field: dir, elem_field: elem }
}

// Chan.dir returns the direction of channel c.
export function (c: &Chan).dir() -> ChanDir {
    return c.dir_field
}

// Chan.elem returns the element type of channel c.
export function (c: &Chan).elem() -> Type {
    return c.elem_field
}

export function (c: &Chan).underlying() -> Type {
    return c
}

export function (c: &Chan).string() -> string {
    return type_string(c, nil)
}
