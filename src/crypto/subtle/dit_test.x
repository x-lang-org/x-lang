// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/subtle/dit_test.go
module subtle

import internal.cpu
import internal.runtime.sys
import testing

export function test_with_data_independent_timing(mutable t: &testing::T) {
    if not cpu::arm64.has_dit {
        t.common.skip("CPU does not support DIT")
    }
    let dit_already_enabled = sys::dit_enabled()
    with_data_independent_timing(function() {
        if not sys::dit_enabled() {
            t.common.fatal("dit not enabled within WithDataIndependentTiming closure")
        }
        with_data_independent_timing(function() {
            if not sys::dit_enabled() {
                t.common.fatal("dit not enabled within nested WithDataIndependentTiming closure")
            }
        })
        if not sys::dit_enabled() {
            t.common.fatal("dit not enabled after return from nested WithDataIndependentTiming closure")
        }
    })
    if not dit_already_enabled and sys::dit_enabled() {
        t.common.fatal("dit not unset after returning from WithDataIndependentTiming closure")
    }
}

export function test_dit_panic(mutable t: &testing::T) {
    if not cpu::arm64.has_dit {
        t.common.skip("CPU does not support DIT")
    }
    let dit_already_enabled = sys::dit_enabled()
    defer function() {
        let e = recover()
        if e == nil {
            t.common.fatal("didn't panic")
        }
        if not dit_already_enabled and sys::dit_enabled() {
            t.common.error("DIT still enabled after panic inside of WithDataIndependentTiming closure")
        }
    }()
    with_data_independent_timing(function() {
        if not sys::dit_enabled() {
            t.common.fatal("dit not enabled within WithDataIndependentTiming closure")
        }
        panic("bad")
    })
}

export function test_dit_goroutine_inheritance(mutable t: &testing::T) {
    if not cpu::arm64.has_dit {
        t.common.skip("CPU does not support DIT")
    }
    let dit_already_enabled = sys::dit_enabled()
    with_data_independent_timing(function() {
        let done = Channel<struct {}>::new()
        concurrently { function() {
            if not sys::dit_enabled() {
                t.common.error("DIT not enabled in new goroutine")
            }
            done.close()
        }() }
        done.receive()
        if not dit_already_enabled and not sys::dit_enabled() {
            t.common.fatal("dit unset after returning from goroutine started in WithDataIndependentTiming closure")
        }
    })
}
