// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto
// Package fipsonly restricts all TLS configuration to FIPS-approved settings.
//
// The effect is triggered by importing the package anywhere in a program, as in:
//
//	import _ "crypto/tls/fipsonly"
//
// This package only exists when using Go compiled with GOEXPERIMENT=boringcrypto.

// Translated from go1.27.5 src/crypto/tls/fipsonly/fipsonly.go
module fipsonly

import crypto.internal.boring.sig
import crypto.tls.internal.fips140tls

function init() {
    fips140tls::force()
    sig::fips_only()
}
