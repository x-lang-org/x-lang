// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!arm64 && !s390x && !ppc64 && !ppc64le) || !gc || purego

// Translated from go1.27.5 src/vendor/golang.org/x/crypto/chacha20/chacha_noasm.go
module chacha20

const BUF_SIZE = BLOCK_SIZE

function (mutable s: &Cipher).xor_key_stream_blocks(dst: [byte], src: [byte]) {
    s.xor_key_stream_blocks_generic(dst, src)
}
