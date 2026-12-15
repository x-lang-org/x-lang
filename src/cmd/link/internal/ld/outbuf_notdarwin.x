// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !darwin

// X 0.0.2 — src/cmd/link/internal/ld/outbuf_notdarwin.x
module ld

function (out: &OutBuf).purge_signature_cache() {
}
