// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fake network poller for js/wasm.
// Should never be used, because js/wasm network connections do not honor "SetNonblock".
//x:build js && wasm

// X 0.0.2 — src/runtime/netpoll_fake.x
module runtime

import unsafe as _

function netpollinit() {
}

//x:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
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

//x:linkname netpoll_break_inner runtime.netpollBreak
function netpoll_break_inner() {
}

//x:linkname netpoll_inner runtime.netpoll
function netpoll_inner(delay: int64) -> (GList, int32) {
    return (GList {}, 0)
}
