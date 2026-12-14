// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gc && !purego

// Translated from go1.27.5 src/vendor/golang.org/x/crypto/chacha20/chacha_s390x.go
module chacha20

import "golang.org/x/sys/cpu"
import unsafe as _

//go:linkname have_asm golang.org/x/crypto/chacha20.haveAsm
let have_asm = cpu::s390_x.has_vx

const BUF_SIZE = 256

//go:linkname xor_key_stream_vx golang.org/x/crypto/chacha20.xorKeyStreamVX
// xor_key_stream_vx is an assembly implementation of XORKeyStream. It must only
// be called when the vector facility is available. Implementation in asm_s390x.s.
//go:noescape
extern function xor_key_stream_vx(dst: [byte], src: [byte], key: &[uint32; 8], nonce: &[uint32; 3], counter: &uint32)

function (mutable c: &Cipher).xor_key_stream_blocks(dst: [byte], src: [byte]) {
    if cpu::s390_x.has_vx {
        xor_key_stream_vx(dst, src, &c.key, &c.nonce, &c.counter)
    } else {
        c.xor_key_stream_blocks_generic(dst, src)
    }
}
