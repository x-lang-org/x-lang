// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/fips140deps/godebug/godebug.x
module godebug

import internal.godebug

export type Setting = godebug::Setting

export function new(name: string) -> &Setting {
    return godebug::new(name) as &Setting
}

export function (s: &Setting).value() -> string {
    return (s as &godebug::Setting).value()
}

export function value(name: string) -> string {
    return godebug::new(name).value()
}
