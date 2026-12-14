// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/root_solaris.go
module x509

// Possible certificate files; stop after finding one.
let cert_files = ["/etc/certs/ca-certificates.crt", "/etc/ssl/certs/ca-certificates.crt", "/etc/ssl/cacert.pem"]

// Possible directories with certificate files; all will be read.
let cert_directories = ["/etc/certs/CA"]
