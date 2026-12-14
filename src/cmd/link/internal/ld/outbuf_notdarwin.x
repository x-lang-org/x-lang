// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !darwin

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_notdarwin.go
module ld

function (out: &OutBuf).purge_signature_cache() {
}
