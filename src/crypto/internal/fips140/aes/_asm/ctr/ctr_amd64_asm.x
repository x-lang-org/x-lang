// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/_asm/ctr/ctr_amd64_asm.go
module main

import fmt
import sync
import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function main() {
    package("crypto/internal/fips140/aes")
    constraint_expr("!purego")
    ctr_blocks(1)
    ctr_blocks(2)
    ctr_blocks(4)
    ctr_blocks(8)
    generate()
}

function ctr_blocks(num_blocks: integer) {
    implement(fmt::sprintf("ctrBlocks%dAsm", num_blocks))
    let rounds = load(param("nr"), gp64())
    let xk = load(param("xk"), gp64())
    let dst = load(param("dst"), gp64())
    let src = load(param("src"), gp64())
    let ivlo = load(param("ivlo"), gp64())
    let ivhi = load(param("ivhi"), gp64())
    let bswap = xmm()
    movou(bswap_mask(), bswap)
    let mutable blocks = ([VecVirtual])::with_length(num_blocks)
    if num_blocks == 8 {
        for i in 0..<blocks.length() {
            blocks[i] = xmm()
        }
        let base = xmm()
        let tmp = gp64()
        let add_vec = xmm()
        movq(ivlo, blocks[0])
        pinsrq(imm(1), ivhi, blocks[0])
        movaps(blocks[0], base)
        pshufb(bswap, blocks[0])
        movq(ivlo, tmp)
        addq(imm((num_blocks - 1) as uint64), tmp)
        let slow_label = fmt::sprintf("ctr%d_slow", num_blocks)
        let done_label = fmt::sprintf("ctr%d_done", num_blocks)
        jc(label_ref(slow_label))
        xorq(tmp, tmp)
        incq(tmp)
        pxor(add_vec, add_vec)
        pinsrq(imm(0), tmp, add_vec)
        {
            let mutable i = 1
            while i < num_blocks {
                paddq(add_vec, base)
                movaps(base, blocks[i])
                i += 1
            }
        }
        jmp(label_ref(done_label))
        label(slow_label)
        addq(imm(1), ivlo)
        adcq(imm(0), ivhi)
        {
            let mutable i = 1
            while i < num_blocks {
                movq(ivlo, blocks[i])
                pinsrq(imm(1), ivhi, blocks[i])
                if i < num_blocks - 1 {
                    addq(imm(1), ivlo)
                    adcq(imm(0), ivhi)
                }
                i += 1
            }
        }
        label(done_label)
        {
            let mutable i = 1
            while i < num_blocks {
                pshufb(bswap, blocks[i])
                i += 1
            }
        }
    } else {
        {
            let mutable i = 0
            while i < num_blocks {
                let x = xmm()
                blocks[i] = x
                movq(ivlo, x)
                pinsrq(imm(1), ivhi, x)
                pshufb(bswap, x)
                if i < num_blocks - 1 {
                    addq(imm(1), ivlo)
                    adcq(imm(0), ivhi)
                }
                i += 1
            }
        }
    }
    aes_round_start(blocks, Mem { base: xk })
    addq(imm(16), xk)
    subq(imm(12), rounds)
    je(label_ref("enc192"))
    jb(label_ref("enc128"))
    aes_round(blocks, Mem { base: xk })
    aes_round(blocks, Mem { base: xk }.offset(16))
    addq(imm(32), xk)
    label("enc192")
    aes_round(blocks, Mem { base: xk })
    aes_round(blocks, Mem { base: xk }.offset(16))
    addq(imm(32), xk)
    label("enc128")
    {
        let mutable i = 0
        while i < 9 {
            aes_round(blocks, Mem { base: xk }.offset(16 * i))
            i += 1
        }
    }
    aes_round_last(blocks, Mem { base: xk }.offset(16 * 9))
    for (i, b) in blocks {
        let x = xmm()
        movups(Mem { base: src }.offset(16 * i), x)
        pxor(b, x)
        movups(x, Mem { base: dst }.offset(16 * i))
    }
    ret()
}

function aes_round_start(blocks: [VecVirtual], k: Mem) {
    let x = xmm()
    movups(k, x)
    for b in blocks {
        pxor(x, b)
    }
}

function aes_round(blocks: [VecVirtual], k: Mem) {
    let x = xmm()
    movups(k, x)
    for b in blocks {
        aesenc(x, b)
    }
}

function aes_round_last(blocks: [VecVirtual], k: Mem) {
    let x = xmm()
    movups(k, x)
    for b in blocks {
        aesenclast(x, b)
    }
}

let bswap_mask = sync::once_value(function() -> Mem {
    let bswap_mask = globl("bswapMask", noptr | rodata)
    data(0x00, u64(0x08090a0b0c0d0e0f))
    data(0x08, u64(0x0001020304050607))
    return bswap_mask
})
