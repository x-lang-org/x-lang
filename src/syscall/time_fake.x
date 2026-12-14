// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build faketime

// Translated from go1.27.5 src/syscall/time_fake.go
module syscall

import unsafe

const FAKETIME = true

//go:linkname runtime_write runtime.write
extern function runtime_write(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32

//go:linkname faketime_write syscall.faketimeWrite
function faketime_write(fd: integer, mutable p: [byte]) -> integer {
    let mutable pp: &byte = nil
    if p.length() > 0 {
        pp = &p[0]
    }
    return runtime_write(fd as uintptr, pp as unsafe::Pointer, p.length() as int32) as integer
}
