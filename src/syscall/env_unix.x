// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || (js && wasm) || plan9 || wasip1
// Unix environment variables.

// X 0.0.1 — src/syscall/env_unix.x
module syscall

import runtime
import sync as sync_pkg
import unsafe as _

//x:linkname env_lock syscall.envLock
// env_lock guards env and envs.
let mutable env_lock: sync_pkg::RWMutex

// env maps from an environment variable to its first occurrence in envs.
let mutable env: {string: integer}

// envs is provided by the runtime. elements are expected to
// be of the form "key=value". An empty string means deleted
// (or a duplicate to be ignored).
let mutable envs: [string] = runtime_envs()

extern function runtime_envs() -> [string]

let copyenv = sync_pkg::once_func(function() {
    env = ({string: integer})::new()
    for (i, s) in envs {
        {
            let mutable j = 0
            while j < s.length() {
                if s[j] == '=' {
                    let key = s[..<j]
                    {
                        let (_, ok) = env[key]
                        if not ok {
                            env[key] = i
                        } else {
                            envs[i] = ""
                        }
                    }
                    break
                }
                j += 1
            }
        }
    }
})

//x:linkname unsetenv syscall.Unsetenv
export function unsetenv(key: string) -> Error {
    copyenv()
    env_lock.lock()
    defer env_lock.unlock()
    {
        let (i, ok) = env[key]
        if ok {
            envs[i] = ""
            env.remove(key)
        }
    }
    runtime_unsetenv(key)
    return nil
}

//x:linkname getenv syscall.Getenv
export function getenv(key: string) -> (string, boolean) {
    copyenv()
    if key.length() == 0 {
        return ("", false)
    }
    env_lock.r_lock()
    defer env_lock.r_unlock()
    let (i, ok) = env[key]
    if not ok {
        return ("", false)
    }
    let s = envs[i]
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == '=' {
                return (s[i + 1..], true)
            }
            i += 1
        }
    }
    return ("", false)
}

//x:linkname setenv syscall.Setenv
export function setenv(key: string, value: string) -> Error {
    copyenv()
    if key.length() == 0 {
        return EINVAL
    }
    {
        let mutable i = 0
        while i < key.length() {
            if key[i] == '=' or key[i] == 0 {
                return EINVAL
            }
            i += 1
        }
    }
    if runtime::GOOS != "plan9" {
        {
            let mutable i = 0
            while i < value.length() {
                if value[i] == 0 {
                    return EINVAL
                }
                i += 1
            }
        }
    }
    env_lock.lock()
    defer env_lock.unlock()
    let (mutable i, ok) = env[key]
    let kv = key + "=" + value
    if ok {
        envs[i] = kv
    } else {
        i = envs.length()
        envs = envs.appending(kv)
    }
    env[key] = i
    runtime_setenv(key, value)
    return nil
}

//x:linkname clearenv syscall.Clearenv
export function clearenv() {
    copyenv()
    env_lock.lock()
    defer env_lock.unlock()
    runtime_clearenv(env)
    env = ({string: integer})::new()
    envs = ([string])::with_length(0)
}

//x:linkname environ syscall.Environ
export function environ() -> [string] {
    copyenv()
    env_lock.r_lock()
    defer env_lock.r_unlock()
    let mutable a = ([string])::with_capacity(envs.length())
    for env in envs {
        if env != "" {
            a = a.appending(env)
        }
    }
    return a
}
