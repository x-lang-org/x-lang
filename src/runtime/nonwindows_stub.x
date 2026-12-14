// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/runtime/nonwindows_stub.go
module runtime

import unsafe as _

// OS_RELAX_MIN_NS is the number of nanoseconds of idleness to tolerate
// without performing an osRelax. Since osRelax may reduce the
// precision of timers, this should be enough larger than the relaxed
// timer precision to keep the timer error acceptable.
const OS_RELAX_MIN_NS = 0

let have_high_res_sleep = true

//go:linkname os_relax runtime.osRelax
// os_relax is called by the scheduler when transitioning to and from
// all Ps being idle.
function os_relax(relax: boolean) {
}

//go:linkname enable_wer runtime.enableWER
// enable_wer is called by setTraceback("wer").
// Windows Error Reporting (WER) is only supported on Windows.
function enable_wer() {
}

// Winlibcall is not implemented on non-Windows systems,
// but it is used in non-OS-specific parts of the runtime.
// Define it as an empty struct to avoid wasting stack space.
struct Winlibcall {}
