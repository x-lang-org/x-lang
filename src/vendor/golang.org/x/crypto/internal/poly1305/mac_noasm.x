// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!amd64 && !loong64 && !ppc64le && !ppc64 && !s390x) || !gc || purego

// Translated from go1.27.5 src/vendor/golang.org/x/crypto/internal/poly1305/mac_noasm.go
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
