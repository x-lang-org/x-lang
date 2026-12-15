// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// X 0.0.3 — src/runtime/export_linux_test.x
module runtime

import unsafe as _

export const SIGINFO_MAX_SIZE = SI_MAX_SIZE

export const SIGEVENT_MAX_SIZE = SIGEV_MAX_SIZE

//x:linkname new_os_proc0 runtime.NewOSProc0
export let new_os_proc0 = newosproc0

//x:linkname mincore runtime.Mincore
export let mincore = mincore_inner

//x:linkname parse_release runtime.ParseRelease
export let parse_release = parse_release_inner

export type Siginfo = Siginfo_inner

export type Sigevent = Sigevent_inner
