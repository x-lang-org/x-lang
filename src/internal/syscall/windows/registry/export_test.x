// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.2 — src/internal/syscall/windows/registry/export_test.x
module registry

export function (k: Key).set_value(name: string, valtype: uint32, data: [byte]) -> Error {
    return k.set_value_inner(name, valtype, data)
}
