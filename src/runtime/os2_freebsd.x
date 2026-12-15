// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/os2_freebsd.x
module runtime

const SS_DISABLE = 4

const NSIG = 33

const SI_USER = 0x10001

const SIG_BLOCK = 1

const SIG_UNBLOCK = 2

const SIG_SETMASK = 3
