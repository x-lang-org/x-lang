// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || arm || mips || mipsle || (gccgo && (ppc || s390))

// Translated from go1.27.5 src/runtime/tagptr_32bit.go
module runtime

import unsafe

// The number of bits stored in the numeric tag of a taggedPointer
const TAGGED_POINTER_BITS = 32

// The number of bits allowed in a tag.
const TAG_BITS = 32

//go:linkname tagged_pointer_pack runtime.taggedPointerPack
// tagged_pointer_pack created a taggedPointer from a pointer and a tag.
// Tag bits that don't fit in the result are discarded.
function tagged_pointer_pack(ptr: unsafe::Pointer, tag: uintptr) -> TaggedPointer {
    return ((ptr as uintptr as TaggedPointer) << 32) | (tag as TaggedPointer)
}

// Pointer returns the pointer from a taggedPointer.
function (tp: TaggedPointer).pointer() -> unsafe::Pointer {
    return (tp >> 32) as uintptr as unsafe::Pointer
}

// Tag returns the tag from a taggedPointer.
function (tp: TaggedPointer).tag() -> uintptr {
    return tp as uintptr
}
