// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !debuglog

// Translated from go1.27.5 src/runtime/debuglog_off.go
module runtime

const DLOG_ENABLED = false

alias Dlogger = DloggerFake

function dlog1() -> DloggerFake {
    return dlog_fake()
}

struct DlogPerM {}

function get_cached_dlogger() -> &DloggerImpl {
    return nil
}

function put_cached_dlogger(l: &DloggerImpl) -> boolean {
    return false
}
