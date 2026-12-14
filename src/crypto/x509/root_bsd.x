// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/crypto/x509/root_bsd.go
module x509

// Possible certificate files; stop after finding one.
let cert_files = ["/usr/local/etc/ssl/cert.pem", "/etc/ssl/cert.pem", "/usr/local/share/certs/ca-root-nss.crt", "/etc/openssl/certs/ca-certificates.crt"]

// Possible directories with certificate files; all will be read.
let cert_directories = ["/etc/ssl/certs", "/usr/local/share/certs", "/etc/openssl/certs"]
