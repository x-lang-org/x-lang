// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package synctest provides support for testing concurrent code.
//
// See the testing/synctest package for function documentation.

// X 0.0.1 — src/internal/synctest/synctest.x
module synctest

import internal.abi
import unsafe

//x:linkname run internal/synctest.Run
export extern function run(f: () -> unit)

//x:linkname wait internal/synctest.Wait
export extern function wait()

// is_in_bubble reports whether the current task is in a bubble.
//x:linkname is_in_bubble internal/synctest.IsInBubble
export extern function is_in_bubble() -> boolean

// Association is the state of a pointer's bubble association.
export type Association = integer

export const UNBUBBLED: Association = 0

export const CURRENT_BUBBLE: Association = 1

export const OTHER_BUBBLE: Association = 2

// associate attempts to associate p with the current bubble.
// It returns the new association status of p.
export function associate<T>(p: &T) -> Association {
    let escaped_p = abi::escape(p)
    return associate_inner(escaped_p as unsafe::Pointer) as Association
}

//x:linkname associate_inner internal/synctest.associate
extern function associate_inner(p: unsafe::Pointer) -> integer

// disassociate disassociates p from any bubble.
export function disassociate<T>(p: &T) {
    disassociate_inner(p as unsafe::Pointer)
}

//x:linkname disassociate_inner internal/synctest.disassociate
extern function disassociate_inner(b: unsafe::Pointer)

// is_associated reports whether p is associated with the current bubble.
export function is_associated<T>(p: &T) -> boolean {
    return is_associated_inner(p as unsafe::Pointer)
}

//x:linkname is_associated_inner internal/synctest.isAssociated
extern function is_associated_inner(p: unsafe::Pointer) -> boolean

//x:linkname acquire_inner internal/synctest.acquire
extern function acquire_inner() -> any

//x:linkname release internal/synctest.release
extern function release(_: any)

//x:linkname in_bubble internal/synctest.inBubble
extern function in_bubble(_: any, _: () -> unit)

// A Bubble is a synctest bubble.
// Not a public API. Used by syscall/js to propagate bubble membership through syscalls.
export struct Bubble {
    b: any,
}

//x:linkname acquire internal/synctest.Acquire
// acquire returns a reference to the current task's bubble.
// The bubble will not become idle until Release is called.
export function acquire() -> &Bubble {
    {
        let b = acquire_inner()
        if b != nil {
            return &Bubble { b: b }
        }
    }
    return nil
}

// Bubble.release releases the reference to the bubble,
// allowing it to become idle again.
export function (mutable b: &Bubble).release() {
    if b == nil {
        return
    }
    release(b.b)
    b.b = nil
}

// Bubble.run executes f in the bubble.
// The current task must not be part of a bubble.
export function (b: &Bubble).run(f: () -> unit) {
    if b == nil {
        f()
    } else {
        in_bubble(b.b, f)
    }
}
