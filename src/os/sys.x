// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/sys.go
module os

import unsafe as _

//go:linkname hostname os.Hostname
// hostname returns the host name reported by the kernel.
export function hostname() -> (string, Error) {
    return hostname_inner()
}
