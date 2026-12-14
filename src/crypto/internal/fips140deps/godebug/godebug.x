// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140deps/godebug/godebug.go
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
