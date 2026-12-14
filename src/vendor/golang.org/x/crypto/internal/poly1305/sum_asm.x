// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gc && !purego && (amd64 || loong64 || ppc64 || ppc64le)

// Translated from go1.27.5 src/vendor/golang.org/x/crypto/internal/poly1305/sum_asm.go
module poly1305

//go:noescape
extern function update(state: &MacState, msg: [byte])

// Mac is a wrapper for macGeneric that redirects calls that would have gone to
// updateGeneric to update.
// Its Write and Sum methods are otherwise identical to the macGeneric ones, but
// using function pointers would carry a major performance cost.
struct Mac {
    mac_generic: MacGeneric,
}

export function (mutable h: &Mac).write(mutable p: [byte]) -> (integer, Error) {
    let nn = p.length()
    if h.mac_generic.offset > 0 {
        let n = h.mac_generic.buffer[h.mac_generic.offset..].copy_from(p)
        if h.mac_generic.offset + n < TAG_SIZE {
            h.mac_generic.offset += n
            return (nn, nil)
        }
        p = p[n..]
        h.mac_generic.offset = 0
        update(&h.mac_generic.mac_state, h.mac_generic.buffer[..])
    }
    {
        let n = p.length() - p.length() % TAG_SIZE
        if n > 0 {
            update(&h.mac_generic.mac_state, p[..<n])
            p = p[n..]
        }
    }
    if p.length() > 0 {
        h.mac_generic.offset += h.mac_generic.buffer[h.mac_generic.offset..].copy_from(p)
    }
    return (nn, nil)
}

export function (h: &Mac).sum(out: &[byte; 16]) {
    let mutable state = h.mac_generic.mac_state
    if h.mac_generic.offset > 0 {
        update(&state, h.mac_generic.buffer[..<h.mac_generic.offset])
    }
    finalize(out, &state.h, &state.s)
}
