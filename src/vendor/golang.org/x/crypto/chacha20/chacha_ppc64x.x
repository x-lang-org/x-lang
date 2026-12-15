// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gc && !purego && (ppc64 || ppc64le)

// X 0.0.1 — src/vendor/golang.org/x/crypto/chacha20/chacha_ppc64x.x
module chacha20

import unsafe as _

const BUF_SIZE = 256

//x:linkname cha_cha20_ctr32_vsx vendor/golang.org/x/crypto/chacha20.chaCha20_ctr32_vsx
//x:noescape
extern function cha_cha20_ctr32_vsx(out: &byte, inp: &byte, len: integer, key: &[uint32; 8], counter: &uint32)

function (mutable c: &Cipher).xor_key_stream_blocks(mutable dst: [byte], mutable src: [byte]) {
    cha_cha20_ctr32_vsx(&dst[0], &src[0], src.length(), &c.key, &c.counter)
}
