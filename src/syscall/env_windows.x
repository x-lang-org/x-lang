// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Windows environment variables.

// Translated from go1.27.5 src/syscall/env_windows.go
module syscall

import unsafe

//go:linkname getenv syscall.Getenv
export function getenv(key: string) -> (string, boolean) {
    let (keyp, mutable err) = utf16_ptr_from_string(key)
    if err != nil {
        return ("", false)
    }
    let mutable n = 100 as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        (n, err) = get_environment_variable(keyp, &b[0], b.length() as uint32)
        if n == 0 and err == ERROR_ENVVAR_NOT_FOUND {
            return ("", false)
        }
        if n <= b.length() as uint32 {
            return (utf16_to_string(b[..<n]), true)
        }
    }
}

//go:linkname setenv syscall.Setenv
export function setenv(key: string, value: string) -> Error {
    let (v, mutable err) = utf16_ptr_from_string(value)
    if err != nil {
        return err
    }
    let mutable keyp: &uint16 = nil
    (keyp, err) = utf16_ptr_from_string(key)
    if err != nil {
        return err
    }
    let e = set_environment_variable(keyp, v)
    if e != nil {
        return e
    }
    runtime_setenv(key, value)
    return nil
}

//go:linkname unsetenv syscall.Unsetenv
export function unsetenv(key: string) -> Error {
    let (keyp, err) = utf16_ptr_from_string(key)
    if err != nil {
        return err
    }
    let e = set_environment_variable(keyp, nil)
    if e != nil {
        return e
    }
    runtime_unsetenv(key)
    return nil
}

//go:linkname clearenv syscall.Clearenv
export function clearenv() {
    for s in environ() {
        {
            let mutable j = 1
            while j < s.length() {
                if s[j] == '=' {
                    unsetenv(s[0..<j])
                    break
                }
                j += 1
            }
        }
    }
}

//go:linkname environ syscall.Environ
export function environ() -> [string] {
    let (mutable envp, e) = get_environment_strings()
    if e != nil {
        return nil
    }
    defer free_environment_strings(envp)
    let mutable r = ([string])::with_capacity(50)
    const SIZE = unsafe::sizeof(*envp)
    while *envp != 0 {
        let mutable end = envp as unsafe::Pointer
        while *(end as &uint16) != 0 {
            end = unsafe::add(end, SIZE)
        }
        let entry = unsafe::slice(envp, ((end as uintptr) - (envp as unsafe::Pointer as uintptr)) / SIZE)
        r = r.appending(utf16_to_string(entry))
        envp = unsafe::add(end, SIZE) as &uint16
    }
    return r
}
