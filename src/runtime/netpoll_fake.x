// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fake network poller for js/wasm.
// Should never be used, because js/wasm network connections do not honor "SetNonblock".
//go:build js && wasm

// Translated from go1.27.5 src/runtime/netpoll_fake.go
module runtime

import unsafe as _

function netpollinit() {
}

//go:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return false
}

function netpollopen(fd: uintptr, pd: &PollDesc) -> int32 {
    return 0
}

function netpollclose(fd: uintptr) -> int32 {
    return 0
}

function netpollarm(pd: &PollDesc, mode: integer) {
}

//go:linkname netpoll_break runtime.netpollBreak
function netpoll_break() {
}

function netpoll(delay: int64) -> (GList, int32) {
    return (GList {}, 0)
}
