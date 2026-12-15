// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.staticlockranking

// X 0.0.3 — src/sync/runtime2_lockrank.x
module sync

import unsafe

// Approximation of notifyList in runtime/sema.go. Size and alignment must
// agree.
struct NotifyList {
    wait: uint32,
    notify: uint32,
    rank: int64,
    lock: uintptr,
    head: unsafe::Pointer,
    tail: unsafe::Pointer,
}
