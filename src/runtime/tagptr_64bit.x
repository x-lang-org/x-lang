// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x || wasm

// Translated from go1.27.5 src/runtime/tagptr_64bit.go
module runtime

import internal.goarch
import internal.goos
import unsafe

// addrBits is the number of bits needed to represent a virtual address.
// See heapAddrBits for a table of address space sizes on
// various architectures. 48 bits is enough for all
// arch/os combos except s390x, aix, and riscv64.
// On AMD64, virtual addresses are 48-bit (or 57-bit) sign-extended.
// Other archs are 48-bit zero-extended.
// We use one extra bit to placate systems which simulate amd64 binaries on
// an arm64 host. Allocated arm64 addresses could be as high as 1<<48-1,
// which would be invalid if we assumed 48-bit sign-extended addresses.
// See issue 69255.
// (Note that this does not help the other way around, simluating arm64
// on amd64, but we don't have that problem at the moment.)
// On s390x, virtual addresses are 64-bit. There's not much we
// can do about this, so we just hope that the kernel doesn't
// get to really high addresses and panic if it does.
const DEFAULT_ADDR_BITS = 48 + 1

// On AIX, 64-bit addresses are split into 36-bit segment number and 28-bit
// offset in segment.  Segment numbers in the range 0x0A0000000-0x0AFFFFFFF(LSA)
// are available for mmap.
// We assume all tagged addresses are from memory allocated with mmap.
// We use one bit to distinguish between the two ranges.
const AIX_ADDR_BITS = 57

// Later versions of FreeBSD enable amd64's la57 by default.
const FREEBSD_AMD64_ADDR_BITS = 57

// riscv64 SV57 mode gives 56 bits of userspace VA.
// tagged pointer code supports it,
// but broader support for SV57 mode is incomplete,
// and there may be other issues (see #54104).
const RISCV64_ADDR_BITS = 56

const ADDR_BITS = goos::IS_AIX * AIX_ADDR_BITS + goarch::IS_RISCV64 * RISCV64_ADDR_BITS + goos::IS_FREEBSD * goarch::IS_AMD64 * FREEBSD_AMD64_ADDR_BITS + (1 - goos::IS_AIX) * (1 - goarch::IS_RISCV64) * (1 - goos::IS_FREEBSD * goarch::IS_AMD64) * DEFAULT_ADDR_BITS

// In addition to the 16 bits (or other, depending on arch/os) taken from the top,
// we can take 9 from the bottom, because we require pointers to be well-aligned
// (see tagptr.go:tagAlignBits). That gives us a total of 25 bits for the tag.
const TAG_BITS = 64 - ADDR_BITS + TAG_ALIGN_BITS

//go:linkname tagged_pointer_pack runtime.taggedPointerPack
// tagged_pointer_pack created a taggedPointer from a pointer and a tag.
// Tag bits that don't fit in the result are discarded.
function tagged_pointer_pack(ptr: unsafe::Pointer, tag: uintptr) -> TaggedPointer {
    let t = (((ptr as uintptr as uint64) << (TAG_BITS - TAG_ALIGN_BITS)) | ((tag & ((1 << TAG_BITS) - 1)) as uint64)) as TaggedPointer
    if t.pointer() != ptr or t.tag() != tag {
        print("runtime: taggedPointerPack invalid packing: ptr=", ptr, " tag=", tag as Hex, " packed=", t as Hex, " -> ptr=", t.pointer(), " tag=", t.tag() as Hex, "\n")
        throw("taggedPointerPack")
    }
    return t
}

// Pointer returns the pointer from a taggedPointer.
function (tp: TaggedPointer).pointer() -> unsafe::Pointer {
    if GOARCH == "amd64" {
        return (((tp as int64) >> TAG_BITS) << TAG_ALIGN_BITS) as uintptr as unsafe::Pointer
    }
    if GOOS == "aix" {
        return (((tp >> TAG_BITS) << TAG_ALIGN_BITS) | (0xa << 56)) as uintptr as unsafe::Pointer
    }
    return ((tp >> TAG_BITS) << TAG_ALIGN_BITS) as uintptr as unsafe::Pointer
}

// Tag returns the tag from a taggedPointer.
function (tp: TaggedPointer).tag() -> uintptr {
    return (tp & ((1 << TAG_BITS) - 1)) as uintptr
}
