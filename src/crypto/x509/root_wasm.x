// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasm

// X 0.0.2 — src/crypto/x509/root_wasm.x
module x509

// Possible certificate files; stop after finding one.
let cert_files = ([string])::with_length(0)

// Possible directories with certificate files; all will be read.
let cert_directories = ([string])::with_length(0)
