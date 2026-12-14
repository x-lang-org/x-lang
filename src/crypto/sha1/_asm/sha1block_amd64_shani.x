// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/sha1/_asm/sha1block_amd64_shani.go
module main

import fmt
import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function block_shani() {
    implement("blockSHANI")
    let digest = load(param("dig"), rdi)
    let data = load(param("p").base(), rsi)
    let len = load(param("p").len(), rdx)
    let abcd = xmm()
    let msg0 = xmm()
    let msg1 = xmm()
    let msg2 = xmm()
    let msg3 = xmm()
    let e0 = xmm()
    let e1 = xmm()
    let shuf_mask = xmm()
    cmpq(len, imm(0))
    jeq(label_ref("done"))
    addq(data, len)
    let stack_ptr = gp64()
    {
        comment("Allocate space on the stack for saving ABCD and E0, and align it to 16 bytes")
        let local = alloc_local(32 + 16)
        leaq(local.offset(15), stack_ptr)
        let tmp = gp64()
        movq(u64(15), tmp)
        notq(tmp)
        andq(tmp, stack_ptr)
    }
    let e0_save = Mem { base: stack_ptr }
    let abcd_save = Mem { base: stack_ptr }.offset(16)
    comment("Load initial hash state")
    pinsrd(imm(3), Mem { base: digest }.offset(16), e0)
    vmovdqu(Mem { base: digest }, abcd)
    pand(upper_mask(), e0)
    pshufd(imm(0x1b), abcd, abcd)
    vmovdqa(flip_mask(), shuf_mask)
    label("loop")
    comment("Save ABCD and E working values")
    vmovdqa(e0, e0_save)
    vmovdqa(abcd, abcd_save)
    comment("Rounds 0-3")
    vmovdqu(Mem { base: data }, msg0)
    pshufb(shuf_mask, msg0)
    paddd(msg0, e0)
    vmovdqa(abcd, e1)
    sha1_rnds4(imm(0), e0, abcd)
    comment("Rounds 4-7")
    vmovdqu(Mem { base: data }.offset(16), msg1)
    pshufb(shuf_mask, msg1)
    sha1_nexte(msg1, e1)
    vmovdqa(abcd, e0)
    sha1_rnds4(imm(0), e1, abcd)
    sha1_msg1(msg1, msg0)
    comment("Rounds 8-11")
    vmovdqu(Mem { base: data }.offset(16 * 2), msg2)
    pshufb(shuf_mask, msg2)
    sha1_nexte(msg2, e0)
    vmovdqa(abcd, e1)
    sha1_rnds4(imm(0), e0, abcd)
    sha1_msg1(msg2, msg1)
    pxor(msg2, msg0)
    let msgs: [VecVirtual] = [msg3, msg0, msg1, msg2]
    for i in 0..<14 {
        comment(fmt::sprintf("Rounds %d-%d", 12 + i * 4, 12 + i * 4 + 3))
        let mutable a = e1
        let mutable b = e0
        if i == 0 {
            vmovdqu(Mem { base: data }.offset(16 * 3), msg3)
            pshufb(shuf_mask, msg3)
        }
        if i % 2 == 1 {
            (a, b) = (e0, e1)
        }
        let imm = ((12 + i * 4) / 20) as uint64
        sha1_nexte(msgs[i % 4], a)
        vmovdqa(abcd, b)
        sha1_msg2(msgs[i % 4], msgs[(1 + i) % 4])
        sha1_rnds4(imm(imm), a, abcd)
        sha1_msg1(msgs[i % 4], msgs[(3 + i) % 4])
        pxor(msgs[i % 4], msgs[(2 + i) % 4])
    }
    comment("Rounds 68-71")
    sha1_nexte(msg1, e1)
    vmovdqa(abcd, e0)
    sha1_msg2(msg1, msg2)
    sha1_rnds4(imm(3), e1, abcd)
    pxor(msg1, msg3)
    comment("Rounds 72-75")
    sha1_nexte(msg2, e0)
    vmovdqa(abcd, e1)
    sha1_msg2(msg2, msg3)
    sha1_rnds4(imm(3), e0, abcd)
    comment("Rounds 76-79")
    sha1_nexte(msg3, e1)
    vmovdqa(abcd, e0)
    sha1_rnds4(imm(3), e1, abcd)
    comment("Add saved E and ABCD")
    sha1_nexte(e0_save, e0)
    paddd(abcd_save, abcd)
    comment("Check if we are done, if not return to the loop")
    addq(imm(64), data)
    cmpq(data, len)
    jne(label_ref("loop"))
    comment("Write the hash state back to digest")
    pshufd(imm(0x1b), abcd, abcd)
    vmovdqu(abcd, Mem { base: digest })
    pextrd(imm(3), e0, Mem { base: digest }.offset(16))
    label("done")
    ret()
}

function flip_mask() -> Mem {
    let mask = globl("shuffle_mask", rodata)
    data(0x00, u64(0x08090a0b0c0d0e0f))
    data(0x08, u64(0x0001020304050607))
    return mask
}

function upper_mask() -> Mem {
    let mask = globl("upper_mask", rodata)
    data(0x00, u64(0x0000000000000000))
    data(0x08, u64(0xFFFFFFFF00000000))
    return mask
}
