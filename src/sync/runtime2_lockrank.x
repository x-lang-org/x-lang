// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.staticlockranking

// Translated from go1.27.5 src/sync/runtime2_lockrank.go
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
