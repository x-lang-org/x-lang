// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sig holds “code signatures” that can be called
// and will result in certain code sequences being linked into
// the final binary. The functions themselves are no-ops.

// Translated from go1.27.5 src/crypto/internal/boring/sig/sig.go
module sig

// boring_crypto indicates that the BoringCrypto module is present.
export extern function boring_crypto()

// fips_only indicates that package crypto/tls/fipsonly is present.
export extern function fips_only()

// standard_crypto indicates that standard Go crypto is present.
export extern function standard_crypto()
