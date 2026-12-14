// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || dragonfly || freebsd || (js && wasm) || linux || netbsd || openbsd || solaris || wasip1

// Translated from go1.27.5 src/crypto/x509/root_unix.go
module x509

function (c: &Certificate).system_verify(opts: &VerifyOptions) -> ([[&Certificate]], Error) {
    return (nil, nil)
}
