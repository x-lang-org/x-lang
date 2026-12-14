// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/implementations.go
module cryptotest

import crypto.internal.boring
import crypto.internal.impl
import internal.goarch
import internal.goos
import internal.testenv
import strings
import testing

// test_all_implementations runs the provided test function with each available
// implementation of the package registered with crypto/internal/impl. If there
// are no alternative implementations for pkg, f is invoked directly once.
export function test_all_implementations(mutable t: &testing::T, pkg: string, f: (&testing::T) -> unit) {
    if boring::ENABLED {
        f(t)
        return
    }
    let impls = impl::list(pkg)
    if impls.length() == 0 {
        f(t)
        return
    }
    t.common.cleanup(function() {
        impl::reset(pkg)
    })
    for name in impls {
        {
            let available = impl::select(pkg, name)
            if available {
                t.run(name, f)
            } else {
                t.run(name, function(mutable t: &testing::T) {
                    if flagship_builder() {
                        t.common.error("builder doesn't support CPU features needed to test this implementation")
                    } else {
                        t.common.skip("implementation not supported")
                    }
                })
            }
        }
    }
    impl::select(pkg, "")
    t.run("Base", f)
}

function flagship_builder() -> boolean {
    let builder = testenv::builder()
    if builder == "" {
        return false
    }
    when goarch::GOARCH is {
        "amd64" => {
            return strings::contains(builder, "_avx512")
        }
        "arm64" => {
            return goos::GOOS == "darwin"
        }
        _ => {
            return goos::GOOS == "linux"
        }
    }
}
