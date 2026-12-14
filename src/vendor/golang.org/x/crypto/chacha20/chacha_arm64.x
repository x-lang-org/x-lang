// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gc && !purego

// Translated from go1.27.5 src/vendor/golang.org/x/crypto/chacha20/chacha_arm64.go
module chacha20

import unsafe as _

const BUF_SIZE = 256

//go:linkname xor_key_stream_vx golang.org/x/crypto/chacha20.xorKeyStreamVX
//go:noescape
extern function xor_key_stream_vx(dst: [byte], src: [byte], key: &[uint32; 8], nonce: &[uint32; 3], counter: &uint32)

function (mutable c: &Cipher).xor_key_stream_blocks(dst: [byte], src: [byte]) {
    xor_key_stream_vx(dst, src, &c.key, &c.nonce, &c.counter)
}
