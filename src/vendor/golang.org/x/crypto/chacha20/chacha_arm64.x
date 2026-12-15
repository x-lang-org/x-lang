// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gc && !purego

// X 0.0.3 — src/vendor/golang.org/x/crypto/chacha20/chacha_arm64.x
module chacha20

import unsafe as _

const BUF_SIZE = 256

//x:linkname xor_key_stream_vx vendor/golang.org/x/crypto/chacha20.xorKeyStreamVX
//x:noescape
extern function xor_key_stream_vx(dst: [byte], src: [byte], key: &[uint32; 8], nonce: &[uint32; 3], counter: &uint32)

function (mutable c: &Cipher).xor_key_stream_blocks(dst: [byte], src: [byte]) {
    xor_key_stream_vx(dst, src, &c.key, &c.nonce, &c.counter)
}
