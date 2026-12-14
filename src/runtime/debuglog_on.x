// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build debuglog

// Translated from go1.27.5 src/runtime/debuglog_on.go
module runtime

import unsafe as _

const DLOG_ENABLED = true

// Dlogger is the underlying implementation of the dlogger interface, selected
// at build time.
// We use a type alias instead of struct embedding so that the dlogger type is
// identical to the type returned by method chaining on the methods of this type.
alias Dlogger = &DloggerImpl

function dlog1() -> &DloggerImpl {
    return dlog_impl()
}

// DlogPerM is the per-M debug log data. This is embedded in the m
// struct.
struct DlogPerM {
    dlog_cache: &DloggerImpl,
}

//go:linkname get_cached_dlogger runtime.getCachedDlogger
// get_cached_dlogger returns a cached dlogger if it can do so
// efficiently, or nil otherwise. The returned dlogger will be owned.
function get_cached_dlogger() -> &DloggerImpl {
    let mutable mp = acquirem()
    let mutable l: &DloggerImpl = any::zero()
    if getg() != mp.gsignal {
        l = mp.dlog_cache
        mp.dlog_cache = nil
    }
    releasem(mp)
    return l
}

//go:linkname put_cached_dlogger runtime.putCachedDlogger
// put_cached_dlogger attempts to return l to the local cache. It
// returns false if this fails.
function put_cached_dlogger(l: &DloggerImpl) -> boolean {
    let mutable mp = acquirem()
    if getg() != mp.gsignal and mp.dlog_cache == nil {
        mp.dlog_cache = l
        releasem(mp)
        return true
    }
    releasem(mp)
    return false
}
