// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// General environment variables.

// Translated from go1.27.5 src/os/env.go
module os

import internal.testlog
import syscall
import unsafe as _

//go:linkname expand os.Expand
// expand replaces ${var} or $var in the string based on the mapping function.
// For example, [os.ExpandEnv](s) is equivalent to [os.Expand](s, [os.Getenv]).
export function expand(s: string, mapping: (string) -> string) -> string {
    let mutable buf: [byte] = nil
    let mutable i = 0
    {
        let mutable j = 0
        while j < s.length() {
            if s[j] == '$' and j + 1 < s.length() {
                if buf == nil {
                    buf = ([byte])::with_capacity(2 * s.length())
                }
                buf = buf.extend(s[i..<j])
                let (name, w) = get_shell_name(s[j + 1..])
                if name == "" and w > 0 {
                } else if name == "" {
                    buf = buf.appending(s[j])
                } else {
                    buf = buf.extend(mapping(name))
                }
                j += w
                i = j + 1
            }
            j += 1
        }
    }
    if buf == nil {
        return s
    }
    return (buf as string) + s[i..]
}

//go:linkname expand_env os.ExpandEnv
// expand_env replaces ${var} or $var in the string according to the values
// of the current environment variables. References to undefined
// variables are replaced by the empty string.
export function expand_env(s: string) -> string {
    return expand(s, getenv)
}

//go:linkname is_shell_special_var os.isShellSpecialVar
// is_shell_special_var reports whether the character identifies a special
// shell variable such as $*.
function is_shell_special_var(c: uint8) -> boolean {
    when c is {
        '*' | '#' | '$' | '@' | '!' | '?' | '-' | '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
            return true
        }
    }
    return false
}

//go:linkname is_alpha_num os.isAlphaNum
// is_alpha_num reports whether the byte is an ASCII letter, number, or underscore.
function is_alpha_num(c: uint8) -> boolean {
    return c == '_' or ('0' <= c and c <= '9') or ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z')
}

//go:linkname get_shell_name os.getShellName
// get_shell_name returns the name that begins the string and the number of bytes
// consumed to extract it. If the name is enclosed in {}, it's part of a ${}
// expansion and two more bytes are needed than the length of the name.
function get_shell_name(s: string) -> (string, integer) {
    when {
        s[0] == '{' => {
            if s.length() > 2 and is_shell_special_var(s[1]) and s[2] == '}' {
                return (s[1..<2], 3)
            }
            {
                let mutable i = 1
                while i < s.length() {
                    if s[i] == '}' {
                        if i == 1 {
                            return ("", 2)
                        }
                        return (s[1..<i], i + 1)
                    }
                    i += 1
                }
            }
            return ("", 1)
        }
        is_shell_special_var(s[0]) => {
            return (s[0..<1], 1)
        }
    }
    let mutable i: integer = 0
    {
        i = 0
        while i < s.length() and is_alpha_num(s[i]) {
            i += 1
        }
    }
    return (s[..<i], i)
}

//go:linkname getenv os.Getenv
// getenv retrieves the value of the environment variable named by the key.
// It returns the value, which will be empty if the variable is not present.
// To distinguish between an empty value and an unset value, use `lookup_env`.
export function getenv(key: string) -> string {
    testlog::getenv(key)
    let (v, _) = syscall::getenv(key)
    return v
}

//go:linkname lookup_env os.LookupEnv
// lookup_env retrieves the value of the environment variable named
// by the key. If the variable is present in the environment the
// value (which may be empty) is returned and the boolean is true.
// Otherwise the returned value will be empty and the boolean will
// be false.
export function lookup_env(key: string) -> (string, boolean) {
    testlog::getenv(key)
    return syscall::getenv(key)
}

//go:linkname setenv os.Setenv
// setenv sets the value of the environment variable named by the key.
// It returns an error, if any.
export function setenv(key: string, value: string) -> Error {
    let err = syscall::setenv(key, value)
    if err != nil {
        return new_syscall_error("setenv", err)
    }
    return nil
}

//go:linkname unsetenv os.Unsetenv
// unsetenv unsets a single environment variable.
export function unsetenv(key: string) -> Error {
    return syscall::unsetenv(key)
}

//go:linkname clearenv os.Clearenv
// clearenv deletes all environment variables.
export function clearenv() {
    syscall::clearenv()
}

//go:linkname environ os.Environ
// environ returns a copy of strings representing the environment,
// in the form "key=value".
export function environ() -> [string] {
    return syscall::environ()
}
