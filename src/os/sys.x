// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/os/sys.x
module os

import unsafe as _

//x:linkname hostname os.Hostname
// hostname returns the host name reported by the kernel.
export function hostname() -> (string, Error) {
    return hostname_inner()
}
