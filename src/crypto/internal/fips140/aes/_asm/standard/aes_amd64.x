// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/_asm/standard/aes_amd64.go
module main

import os
import strings
import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/ir"
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function main() {
    package("crypto/aes")
    constraint_expr("!purego")
    encrypt_block_asm()
    decrypt_block_asm()
    expand_key_asm()
    expand_key_128()
    expand_key_192a()
    expand_key_192b()
    expand_key_256a()
    expand_key_256b()
    generate()
    let internal_functions: [string] = [
        "·_expand_key_128<>", "·_expand_key_192a<>", "·_expand_key_192b<>",
        "·_expand_key_256a<>", "·_expand_key_256b<>"
    ]
    remove_pesky_unicode_dot(internal_functions, "../../asm_amd64.s")
}

function encrypt_block_asm() {
    implement("encryptBlockAsm")
    attributes(nosplit)
    alloc_local(0)
    load(param("nr"), rcx)
    load(param("xk"), rax)
    load(param("dst"), rdx)
    load(param("src"), rbx)
    movups(Mem { base: ax }.offset(0), x1)
    movups(Mem { base: bx }.offset(0), x0)
    addq(imm(16), rax)
    pxor(x1, x0)
    subq(imm(12), rcx)
    je(label_ref("Lenc192"))
    jb(label_ref("Lenc128"))
    label("Lenc256")
    movups(Mem { base: ax }.offset(0), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(16), x1)
    aesenc(x1, x0)
    addq(imm(32), rax)
    label("Lenc192")
    movups(Mem { base: ax }.offset(0), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(16), x1)
    aesenc(x1, x0)
    addq(imm(32), rax)
    label("Lenc128")
    movups(Mem { base: ax }.offset(0), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(16), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(32), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(48), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(64), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(80), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(96), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(112), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(128), x1)
    aesenc(x1, x0)
    movups(Mem { base: ax }.offset(144), x1)
    aesenclast(x1, x0)
    movups(x0, Mem { base: dx }.offset(0))
    ret()
}

function decrypt_block_asm() {
    implement("decryptBlockAsm")
    attributes(nosplit)
    alloc_local(0)
    load(param("nr"), rcx)
    load(param("xk"), rax)
    load(param("dst"), rdx)
    load(param("src"), rbx)
    movups(Mem { base: ax }.offset(0), x1)
    movups(Mem { base: bx }.offset(0), x0)
    addq(imm(16), rax)
    pxor(x1, x0)
    subq(imm(12), rcx)
    je(label_ref("Ldec192"))
    jb(label_ref("Ldec128"))
    label("Ldec256")
    movups(Mem { base: ax }.offset(0), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(16), x1)
    aesdec(x1, x0)
    addq(imm(32), rax)
    label("Ldec192")
    movups(Mem { base: ax }.offset(0), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(16), x1)
    aesdec(x1, x0)
    addq(imm(32), rax)
    label("Ldec128")
    movups(Mem { base: ax }.offset(0), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(16), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(32), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(48), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(64), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(80), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(96), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(112), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(128), x1)
    aesdec(x1, x0)
    movups(Mem { base: ax }.offset(144), x1)
    aesdeclast(x1, x0)
    movups(x0, Mem { base: dx }.offset(0))
    ret()
}

// Note that round keys are stored in uint128 format, not uint32
function expand_key_asm() {
    implement("expandKeyAsm")
    attributes(nosplit)
    alloc_local(0)
    load(param("nr"), rcx)
    load(param("key"), rax)
    load(param("enc"), rbx)
    load(param("dec"), rdx)
    movups(Mem { base: ax }, x0)
    comment("enc")
    movups(x0, Mem { base: bx })
    addq(imm(16), rbx)
    pxor(x4, x4)
    cmpl(ecx, imm(12))
    je(label_ref("Lexp_enc192"))
    jb(label_ref("Lexp_enc128"))
    lexp_enc256()
    lexp_enc192()
    lexp_enc128()
    lexp_dec()
    lexp_dec_loop()
}

export function lexp_enc256() {
    label("Lexp_enc256")
    movups(Mem { base: ax }.offset(16), x2)
    movups(x2, Mem { base: bx })
    addq(imm(16), rbx)
    let mutable rcon: uint64 = 1
    {
        let mutable i = 0
        while i < 6 {
            aeskeygenassist(imm(rcon), x2, x1)
            call(label_ref("_expand_key_256a<>(SB)"))
            aeskeygenassist(imm(rcon), x0, x1)
            call(label_ref("_expand_key_256b<>(SB)"))
            rcon <<= 1
            i += 1
        }
    }
    aeskeygenassist(imm(0x40), x2, x1)
    call(label_ref("_expand_key_256a<>(SB)"))
    jmp(label_ref("Lexp_dec"))
}

export function lexp_enc192() {
    label("Lexp_enc192")
    movq(Mem { base: ax }.offset(16), x2)
    let mutable rcon: uint64 = 1
    {
        let mutable i = 0
        while i < 8 {
            aeskeygenassist(imm(rcon), x2, x1)
            if i % 2 == 0 {
                call(label_ref("_expand_key_192a<>(SB)"))
            } else {
                call(label_ref("_expand_key_192b<>(SB)"))
            }
            rcon <<= 1
            i += 1
        }
    }
    jmp(label_ref("Lexp_dec"))
}

export function lexp_enc128() {
    label("Lexp_enc128")
    let mutable rcon: uint64 = 1
    {
        let mutable i = 0
        while i < 8 {
            aeskeygenassist(imm(rcon), x0, x1)
            call(label_ref("_expand_key_128<>(SB)"))
            rcon <<= 1
            i += 1
        }
    }
    aeskeygenassist(imm(0x1b), x0, x1)
    call(label_ref("_expand_key_128<>(SB)"))
    aeskeygenassist(imm(0x36), x0, x1)
    call(label_ref("_expand_key_128<>(SB)"))
}

export function lexp_dec() {
    label("Lexp_dec")
    comment("dec")
    subq(imm(16), rbx)
    movups(Mem { base: bx }, x1)
    movups(x1, Mem { base: dx })
    decq(rcx)
}

export function lexp_dec_loop() {
    label("Lexp_dec_loop")
    movups(Mem { base: bx }.offset(-16), x1)
    aesimc(x1, x0)
    movups(x0, Mem { base: dx }.offset(16))
    subq(imm(16), rbx)
    addq(imm(16), rdx)
    decq(rcx)
    jnz(label_ref("Lexp_dec_loop"))
    movups(Mem { base: bx }.offset(-16), x0)
    movups(x0, Mem { base: dx }.offset(16))
    ret()
}

function expand_key_128() {
    func_val("_expand_key_128<>")
    attributes(nosplit)
    alloc_local(0)
    pshufd(imm(0xff), x1, x1)
    shufps(imm(0x10), x0, x4)
    pxor(x4, x0)
    shufps(imm(0x8c), x0, x4)
    pxor(x4, x0)
    pxor(x1, x0)
    movups(x0, Mem { base: bx })
    addq(imm(16), rbx)
    ret()
}

function expand_key_192a() {
    func_val("_expand_key_192a<>")
    attributes(nosplit)
    alloc_local(0)
    pshufd(imm(0x55), x1, x1)
    shufps(imm(0x10), x0, x4)
    pxor(x4, x0)
    shufps(imm(0x8c), x0, x4)
    pxor(x4, x0)
    pxor(x1, x0)
    movaps(x2, x5)
    movaps(x2, x6)
    pslldq(imm(0x4), x5)
    pshufd(imm(0xff), x0, x3)
    pxor(x3, x2)
    pxor(x5, x2)
    movaps(x0, x1)
    shufps(imm(0x44), x0, x6)
    movups(x6, Mem { base: bx })
    shufps(imm(0x4e), x2, x1)
    movups(x1, Mem { base: bx }.offset(16))
    addq(imm(32), rbx)
    ret()
}

function expand_key_192b() {
    func_val("_expand_key_192b<>")
    attributes(nosplit)
    alloc_local(0)
    pshufd(imm(0x55), x1, x1)
    shufps(imm(0x10), x0, x4)
    pxor(x4, x0)
    shufps(imm(0x8c), x0, x4)
    pxor(x4, x0)
    pxor(x1, x0)
    movaps(x2, x5)
    pslldq(imm(0x4), x5)
    pshufd(imm(0xff), x0, x3)
    pxor(x3, x2)
    pxor(x5, x2)
    movups(x0, Mem { base: bx })
    addq(imm(16), rbx)
    ret()
}

function expand_key_256a() {
    func_val("_expand_key_256a<>")
    attributes(nosplit)
    alloc_local(0)
    instruction(&ir::Instruction { opcode: "JMP", operands: [label_ref("_expand_key_128<>(SB)")] })
}

function expand_key_256b() {
    func_val("_expand_key_256b<>")
    attributes(nosplit)
    alloc_local(0)
    pshufd(imm(0xaa), x1, x1)
    shufps(imm(0x10), x2, x4)
    pxor(x4, x2)
    shufps(imm(0x8c), x2, x4)
    pxor(x4, x2)
    pxor(x1, x2)
    movups(x2, Mem { base: bx })
    addq(imm(16), rbx)
    ret()
}

export const THAT_PESKY_UNICODE_DOT = "\u00b7"

// remove_pesky_unicode_dot strips the dot from the relevant TEXT directives such that they
// can exist as internal assembly functions
// Avo v0.6.0 does not support the generation of internal assembly functions. Go's unicode
// dot tells the compiler to link a TEXT symbol to a function in the current Go package
// (or another package if specified). Avo unconditionally prepends the unicode dot to all
// TEXT symbols, making it impossible to emit an internal function without this hack.
// There is a pending PR to add internal functions to Avo:
// https://github.com/mmcloughlin/avo/pull/443
// If merged it should allow the usage of InternalFunction("NAME") for the specified functions
function remove_pesky_unicode_dot(internal_functions: [string], target: string) {
    let (bytes, mutable err) = os::read_file(target)
    if err != nil {
        panic(err)
    }
    let mutable content = bytes as string
    for from in internal_functions {
        let to = strings::replace_all(from, THAT_PESKY_UNICODE_DOT, "")
        content = strings::replace_all(content, from, to)
    }
    err = os::write_file(target, content as [byte], 0o644)
    if err != nil {
        panic(err)
    }
}
