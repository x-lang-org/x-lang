// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/executable_dragonfly.go
module os

import unsafe as _

const CTL_KERN = 1

const KERN_PROC = 14

const KERN_PROC_PATHNAME = 9

//go:linkname executable_mib os.executableMIB
let mutable executable_mib = ([int32; 4]) { CTL_KERN, KERN_PROC, KERN_PROC_PATHNAME, -1 }
