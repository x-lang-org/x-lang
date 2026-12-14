// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (!amd64 && !loong64 && !ppc64le && !ppc64 && !s390x) || !gc || purego

// X 0.0.1 — src/vendor/golang.org/x/crypto/internal/poly1305/mac_noasm.x
module poly1305

struct Mac {
    mac_generic: MacGeneric,
}

export function (self_recv: &Mac).sum(out: &[byte; 16]) {
    self_recv.mac_generic.sum(out)
}

export function (self_recv: &Mac).write(p: [byte]) -> (integer, Error) {
    return self_recv.mac_generic.write(p)
}
