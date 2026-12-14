// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/internal/syscall/windows/registry/value.go
module registry

import errors
import syscall
import unicode.utf16
import unsafe

// Registry value types.
export const NONE = 0

export const SZ = 1

export const EXPAND_SZ = 2

export const BINARY = 3

export const DWORD = 4

export const DWORD_BIG_ENDIAN = 5

export const LINK = 6

export const MULTI_SZ = 7

export const RESOURCE_LIST = 8

export const FULL_RESOURCE_DESCRIPTOR = 9

export const RESOURCE_REQUIREMENTS_LIST = 10

export const QWORD = 11

//go:linkname err_short_buffer internal/syscall/windows/registry.ErrShortBuffer
// err_short_buffer is returned when the buffer was too short for the operation.
export let err_short_buffer = syscall::ERROR_MORE_DATA

//go:linkname err_not_exist internal/syscall/windows/registry.ErrNotExist
// err_not_exist is returned when a registry key or value does not exist.
export let err_not_exist = syscall::ERROR_FILE_NOT_FOUND

//go:linkname err_unexpected_type internal/syscall/windows/registry.ErrUnexpectedType
// err_unexpected_type is returned by Get*Value when the value's type was unexpected.
export let err_unexpected_type = errors::new("unexpected key value type")

// Key.get_value retrieves the type and data for the specified value associated
// with an open key k. It fills up buffer buf and returns the retrieved
// byte count n. If buf is too small to fit the stored value it returns
// ErrShortBuffer error along with the required buffer size n.
// If no buffer is provided, it returns true and actual buffer size n.
// If no buffer is provided, GetValue returns the value's type only.
// If the value does not exist, the error returned is ErrNotExist.
// GetValue is a low level function. If value's type is known, use the appropriate
// Get*Value function instead.
export function (k: Key).get_value(name: string, mutable buf: [byte]) -> (integer, uint32, Error) {
    let mutable valtype: uint32 = 0
    let mutable err: Error = nil
    let mutable pname: &uint16 = nil
    (pname, err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return (0, 0, err)
    }
    let mutable pbuf: &byte = nil
    if buf.length() > 0 {
        pbuf = (&buf[0]) as unsafe::Pointer as &byte
    }
    let mutable l = buf.length() as uint32
    err = syscall::reg_query_value_ex(k as syscall::Handle, pname, nil, &valtype, pbuf, &l)
    if err != nil {
        return (l as integer, valtype, err)
    }
    return (l as integer, valtype, nil)
}

function (k: Key).get_value_inner(name: string, mutable buf: [byte]) -> ([byte], uint32, Error) {
    let mutable err: Error = nil
    let mutable p: &uint16 = nil
    (p, err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return (nil, 0, err)
    }
    let mutable t: uint32 = 0
    let mutable n = buf.length() as uint32
    loop {
        err = syscall::reg_query_value_ex(k as syscall::Handle, p, nil, &t, (&buf[0]) as unsafe::Pointer as &byte, &n)
        if err == nil {
            return (buf[..<n], t, nil)
        }
        if err != syscall::ERROR_MORE_DATA {
            return (nil, 0, err)
        }
        if n <= buf.length() as uint32 {
            return (nil, 0, err)
        }
        buf = ([byte])::with_length(n)
    }
}

// Key.get_string_value retrieves the string value for the specified
// value name associated with an open key k. It also returns the value's type.
// If value does not exist, GetStringValue returns ErrNotExist.
// If value is not SZ or EXPAND_SZ, it will return the correct value
// type and ErrUnexpectedType.
export function (k: Key).get_string_value(name: string) -> (string, uint32, Error) {
    let (mutable data, typ, err2) = k.get_value_inner(name, ([byte])::with_length(64))
    if err2 != nil {
        return ("", typ, err2)
    }
    when typ is {
        SZ | EXPAND_SZ => {
        }
        _ => {
            return ("", typ, err_unexpected_type)
        }
    }
    if data.length() == 0 {
        return ("", typ, nil)
    }
    let u = ((&data[0]) as unsafe::Pointer as &[uint16; 1 << 29])[..<data.length() / 2].clip()
    return (syscall::utf16_to_string(u), typ, nil)
}

// Key.get_mui_string_value retrieves the localized string value for
// the specified value name associated with an open key k.
// If the value name doesn't exist or the localized string value
// can't be resolved, GetMUIStringValue returns ErrNotExist.
export function (k: Key).get_mui_string_value(name: string) -> (string, Error) {
    let (pname, mutable err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return ("", err)
    }
    let mutable buf = ([uint16])::with_length(1024)
    let mutable buflen: uint32 = 0
    let mutable pdir: &uint16 = nil
    err = reg_load_mui_string(k as syscall::Handle, pname, &buf[0], buf.length() as uint32, &buflen, 0, pdir)
    if err == syscall::ERROR_FILE_NOT_FOUND {
        let mutable s: string = ""
        (s, err) = expand_string("%SystemRoot%\\system32\\")
        if err != nil {
            return ("", err)
        }
        (pdir, err) = syscall::utf16_ptr_from_string(s)
        if err != nil {
            return ("", err)
        }
        err = reg_load_mui_string(k as syscall::Handle, pname, &buf[0], buf.length() as uint32, &buflen, 0, pdir)
    }
    while err == syscall::ERROR_MORE_DATA {
        if buflen <= buf.length() as uint32 {
            break
        }
        buf = ([uint16])::with_length(buflen)
        err = reg_load_mui_string(k as syscall::Handle, pname, &buf[0], buf.length() as uint32, &buflen, 0, pdir)
    }
    if err != nil {
        return ("", err)
    }
    return (syscall::utf16_to_string(buf), nil)
}

//go:linkname expand_string internal/syscall/windows/registry.ExpandString
// expand_string expands environment-variable strings and replaces
// them with the values defined for the current user.
// Use ExpandString to expand EXPAND_SZ strings.
export function expand_string(value: string) -> (string, Error) {
    if value == "" {
        return ("", nil)
    }
    let (p, err) = syscall::utf16_ptr_from_string(value)
    if err != nil {
        return ("", err)
    }
    let mutable r = ([uint16])::with_length(100)
    loop {
        let (n, err) = expand_environment_strings(p, &r[0], r.length() as uint32)
        if err != nil {
            return ("", err)
        }
        if n <= r.length() as uint32 {
            return (syscall::utf16_to_string(r[..<n]), nil)
        }
        r = ([uint16])::with_length(n)
    }
}

// Key.get_strings_value retrieves the []string value for the specified
// value name associated with an open key k. It also returns the value's type.
// If value does not exist, GetStringsValue returns ErrNotExist.
// If value is not MULTI_SZ, it will return the correct value
// type and ErrUnexpectedType.
export function (k: Key).get_strings_value(name: string) -> ([string], uint32, Error) {
    let mutable val: [string] = nil
    let (mutable data, typ, err2) = k.get_value_inner(name, ([byte])::with_length(64))
    if err2 != nil {
        return (nil, typ, err2)
    }
    if typ != MULTI_SZ {
        return (nil, typ, err_unexpected_type)
    }
    if data.length() == 0 {
        return (nil, typ, nil)
    }
    let mutable p = ((&data[0]) as unsafe::Pointer as &[uint16; 1 << 29])[..<data.length() / 2].clip()
    if p.length() == 0 {
        return (nil, typ, nil)
    }
    if p[p.length() - 1] == 0 {
        p = p[..<p.length() - 1]
    }
    val = ([string])::with_capacity(5)
    let mutable from = 0
    for (i, c) in p {
        if c == 0 {
            val = val.appending(syscall::utf16_to_string(p[from..<i]))
            from = i + 1
        }
    }
    return (val, typ, nil)
}

// Key.get_integer_value retrieves the integer value for the specified
// value name associated with an open key k. It also returns the value's type.
// If value does not exist, GetIntegerValue returns ErrNotExist.
// If value is not DWORD or QWORD, it will return the correct value
// type and ErrUnexpectedType.
export function (k: Key).get_integer_value(name: string) -> (uint64, uint32, Error) {
    let (mutable data, typ, err2) = k.get_value_inner(name, ([byte])::with_length(8))
    if err2 != nil {
        return (0, typ, err2)
    }
    when typ is {
        DWORD => {
            if data.length() != 4 {
                return (0, typ, errors::new("DWORD value is not 4 bytes long"))
            }
            return ((*((&data[0]) as unsafe::Pointer as &uint32)) as uint64, DWORD, nil)
        }
        QWORD => {
            if data.length() != 8 {
                return (0, typ, errors::new("QWORD value is not 8 bytes long"))
            }
            return (*((&data[0]) as unsafe::Pointer as &uint64), QWORD, nil)
        }
        _ => {
            return (0, typ, err_unexpected_type)
        }
    }
}

// Key.get_binary_value retrieves the binary value for the specified
// value name associated with an open key k. It also returns the value's type.
// If value does not exist, GetBinaryValue returns ErrNotExist.
// If value is not BINARY, it will return the correct value
// type and ErrUnexpectedType.
export function (k: Key).get_binary_value(name: string) -> ([byte], uint32, Error) {
    let (data, typ, err2) = k.get_value_inner(name, ([byte])::with_length(64))
    if err2 != nil {
        return (nil, typ, err2)
    }
    if typ != BINARY {
        return (nil, typ, err_unexpected_type)
    }
    return (data, typ, nil)
}

function (k: Key).set_value(name: string, valtype: uint32, mutable data: [byte]) -> Error {
    let (p, err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return err
    }
    if data.length() == 0 {
        return reg_set_value_ex(k as syscall::Handle, p, 0, valtype, nil, 0)
    }
    return reg_set_value_ex(k as syscall::Handle, p, 0, valtype, &data[0], data.length() as uint32)
}

// Key.set_d_word_value sets the data and type of a name value
// under key k to value and DWORD.
export function (k: Key).set_d_word_value(name: string, mutable value: uint32) -> Error {
    return k.set_value(name, DWORD, ((&value) as unsafe::Pointer as &[byte; 4])[..])
}

// Key.set_q_word_value sets the data and type of a name value
// under key k to value and QWORD.
export function (k: Key).set_q_word_value(name: string, mutable value: uint64) -> Error {
    return k.set_value(name, QWORD, ((&value) as unsafe::Pointer as &[byte; 8])[..])
}

function (k: Key).set_string_value_inner(name: string, valtype: uint32, value: string) -> Error {
    let (mutable v, err) = syscall::utf16_from_string(value)
    if err != nil {
        return err
    }
    let buf = ((&v[0]) as unsafe::Pointer as &[byte; 1 << 29])[..<v.length() * 2].clip()
    return k.set_value(name, valtype, buf)
}

// Key.set_string_value sets the data and type of a name value
// under key k to value and SZ. The value must not contain a zero byte.
export function (k: Key).set_string_value(name: string, value: string) -> Error {
    return k.set_string_value_inner(name, SZ, value)
}

// Key.set_expand_string_value sets the data and type of a name value
// under key k to value and EXPAND_SZ. The value must not contain a zero byte.
export function (k: Key).set_expand_string_value(name: string, value: string) -> Error {
    return k.set_string_value_inner(name, EXPAND_SZ, value)
}

// Key.set_strings_value sets the data and type of a name value
// under key k to value and MULTI_SZ. The value strings
// must not contain a zero byte.
export function (k: Key).set_strings_value(name: string, value: [string]) -> Error {
    let mutable ss = ""
    for s in value {
        {
            let mutable i = 0
            while i < s.length() {
                if s[i] == 0 {
                    return errors::new("string cannot have 0 inside")
                }
                i += 1
            }
        }
        ss += s + "\x00"
    }
    let mutable v = utf16::encode((ss + "\x00") as [character])
    let buf = ((&v[0]) as unsafe::Pointer as &[byte; 1 << 29])[..<v.length() * 2].clip()
    return k.set_value(name, MULTI_SZ, buf)
}

// Key.set_binary_value sets the data and type of a name value
// under key k to value and BINARY.
export function (k: Key).set_binary_value(name: string, value: [byte]) -> Error {
    return k.set_value(name, BINARY, value)
}

// Key.delete_value removes a named value from the key k.
export function (k: Key).delete_value(name: string) -> Error {
    let (namep, err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return err
    }
    return reg_delete_value(k as syscall::Handle, namep)
}

// Key.read_value_names returns the value names of key k.
export function (k: Key).read_value_names() -> ([string], Error) {
    let (ki, err) = k.stat()
    if err != nil {
        return (nil, err)
    }
    let mutable names = ([string])::with_capacity(ki.value_count)
    let mutable buf = ([uint16])::with_length(ki.max_value_name_len + 1)
    label 'loop_items:
    let mutable i = 0 as uint32
    loop {
        let mutable l = buf.length() as uint32
        loop {
            let err = reg_enum_value(k as syscall::Handle, i, &buf[0], &l, nil, nil, nil, nil)
            if err == nil {
                break
            }
            if err == syscall::ERROR_MORE_DATA {
                l = (2 * buf.length()) as uint32
                buf = ([uint16])::with_length(l)
                continue
            }
            if err == ERROR_NO_MORE_ITEMS {
                break 'loop_items
            }
            return (names, err)
        }
        names = names.appending(syscall::utf16_to_string(buf[..<l]))
        i += 1
    }
    return (names, nil)
}
