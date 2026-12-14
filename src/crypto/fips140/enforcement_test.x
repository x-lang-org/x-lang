// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/fips140/enforcement_test.go
module fips140_test

import crypto.des
import crypto.fips140
import crypto.internal.cryptotest
import testing

function expect_allowed(mutable t: &testing::T, why: string, expected: boolean) {
    t.common.helper()
    let result = is_allowed()
    if result != expected {
        t.common.fatalf("%v: expected: %v, got: %v", why, expected, result)
    }
}

function is_allowed() -> boolean {
    let (_, err) = des::new_cipher(([byte])::with_length(8))
    return err == nil
}

export function test_without_enforcement(mutable t: &testing::T) {
    if not fips140::enforced() {
        cryptotest::rerun_with_fips140_enforced(t)
        return
    }
    t.run("Disabled", function(t: &testing::T) {
        expect_allowed(t, "before enforcement disabled", false)
        fips140::without_enforcement(function() {
            expect_allowed(t, "inside WithoutEnforcement", true)
        })
        expect_allowed(t, "after WithoutEnforcement", false)
    })
    t.run("Nested", function(t: &testing::T) {
        expect_allowed(t, "before enforcement bypass", false)
        fips140::without_enforcement(function() {
            fips140::without_enforcement(function() {
                expect_allowed(t, "inside nested WithoutEnforcement", true)
            })
            expect_allowed(t, "inside nested WithoutEnforcement", true)
        })
        expect_allowed(t, "after enforcement bypass", false)
    })
    t.run("GoroutineInherit", function(mutable t: &testing::T) {
        let ch = Channel<boolean>::new(2)
        expect_allowed(t, "before enforcement bypass", false)
        fips140::without_enforcement(function() {
            concurrently { function() {
                ch.send(is_allowed())
            }() }
        })
        let mutable allowed = ch.receive()
        if not allowed {
            t.common.fatal("goroutine didn't inherit enforcement bypass")
        }
        concurrently { function() {
            ch.send(is_allowed())
        }() }
        allowed = ch.receive()
        if allowed {
            t.common.fatal("goroutine inherited bypass after WithoutEnforcement return")
        }
    })
}
