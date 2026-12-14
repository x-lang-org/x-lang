// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/internal/syscall/execenv/execenv_windows.go
module execenv

import internal.syscall.windows
import syscall
import unsafe

//go:linkname default internal/syscall/execenv.Default
// default will return the default environment
// variables based on the process attributes
// provided.
// If the process attributes contain a token, then
// the environment variables will be sourced from
// the defaults for that user token, otherwise they
// will be sourced from syscall.Environ().
export function default(sys: &syscall::SysProcAttr) -> ([string], Error) {
    let mutable env: [string] = nil
    let mutable err: Error = nil
    if sys == nil or sys.token == 0 {
        return (syscall::environ(), nil)
    }
    let mutable blockp: &uint16 = nil
    err = windows::create_environment_block(&blockp, sys.token, false)
    if err != nil {
        return (nil, err)
    }
    defer windows::destroy_environment_block(blockp)
    const SIZE = unsafe::sizeof(*blockp)
    while *blockp != 0 {
        let mutable end = unsafe::add(blockp as unsafe::Pointer, SIZE)
        while *(end as &uint16) != 0 {
            end = unsafe::add(end, SIZE)
        }
        let entry = unsafe::slice(blockp, ((end as uintptr) - (blockp as unsafe::Pointer as uintptr)) / 2)
        env = env.appending(syscall::utf16_to_string(entry))
        blockp = unsafe::add(end, SIZE) as &uint16
    }
    return (env, err)
}
