// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/executable_netbsd.go
module os

import unsafe as _

const CTL_KERN = 1

const KERN_PROC_ARGS = 48

const KERN_PROC_PATHNAME = 5

//go:linkname executable_mib os.executableMIB
let mutable executable_mib = ([int32; 4]) { CTL_KERN, KERN_PROC_ARGS, -1, KERN_PROC_PATHNAME }
