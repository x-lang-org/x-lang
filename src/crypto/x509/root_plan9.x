// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/crypto/x509/root_plan9.go
module x509

// Possible certificate files; stop after finding one.
let cert_files = ["/sys/lib/tls/ca.pem"]

let cert_directories: [string] = []

function (c: &Certificate).system_verify(opts: &VerifyOptions) -> ([[&Certificate]], Error) {
    return (nil, nil)
}
