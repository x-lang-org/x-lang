// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// Translated from go1.27.5 src/runtime/export_linux_test.go
module runtime

import unsafe as _

export const SIGINFO_MAX_SIZE = SI_MAX_SIZE

export const SIGEVENT_MAX_SIZE = SIGEV_MAX_SIZE

//go:linkname new_os_proc0 runtime.NewOSProc0
export let new_os_proc0 = newosproc0

//go:linkname mincore runtime.Mincore
export let mincore = mincore_inner

//go:linkname parse_release runtime.ParseRelease
export let parse_release = parse_release_inner

export type Siginfo = Siginfo_inner

export type Sigevent = Sigevent_inner
