// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/root_linux.go
module x509

import internal.goos

// Possible certificate files; stop after finding one.
let cert_files = [
    "/etc/ssl/certs/ca-certificates.crt", "/etc/pki/tls/certs/ca-bundle.crt",
    "/etc/ssl/ca-bundle.pem", "/etc/pki/tls/cacert.pem",
    "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem", "/etc/ssl/cert.pem"
]

// Possible directories with certificate files; all will be read.
let mutable cert_directories = ["/etc/ssl/certs", "/etc/pki/tls/certs"]

function init() {
    if goos::IS_ANDROID == 1 {
        cert_directories = cert_directories.appending_all(["/system/etc/security/cacerts", "/data/misc/keychain/certs-added"])
    }
}
