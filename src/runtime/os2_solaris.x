// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os2_solaris.go
module runtime

const SS_DISABLE = 2

const SIG_UNBLOCK = 2

const SIG_SETMASK = 3

const NSIG = 73

const SI_USER = 0
