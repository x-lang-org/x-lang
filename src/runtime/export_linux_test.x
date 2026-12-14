// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// Translated from go1.27.5 src/runtime/export_linux_test.go
module runtime

export const SIGINFO_MAX_SIZE = SI_MAX_SIZE

export const SIGEVENT_MAX_SIZE = SIGEV_MAX_SIZE

export let new_os_proc0 = newosproc0

export let mincore = mincore_inner

export let parse_release = parse_release_inner

export type Siginfo = Siginfo_inner

export type Sigevent = Sigevent_inner
