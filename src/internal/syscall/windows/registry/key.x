// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows
// Package registry provides access to the Windows registry.
//
// Here is a simple example, opening a registry key and reading a string value from it.
//
//	k, err := registry.OpenKey(registry.LOCAL_MACHINE, `SOFTWARE\Microsoft\Windows NT\CurrentVersion`, registry.QUERY_VALUE)
//	if err != nil {
//		log.Fatal(err)
//	}
//	defer k.Close()
//
//	s, _, err := k.GetStringValue("SystemRoot")
//	if err != nil {
//		log.Fatal(err)
//	}
//	fmt.Printf("Windows system root is %q\n", s)
//
// NOTE: This package is a copy of golang.org/x/sys/windows/registry
// with KeyInfo.ModTime removed to prevent dependency cycles.

// Translated from go1.27.5 src/internal/syscall/windows/registry/key.go
module registry

import runtime
import syscall
import unsafe as _

// Registry key security and access rights.
// See https://learn.microsoft.com/en-us/windows/win32/sysinfo/registry-key-security-and-access-rights
// for details.
export const ALL_ACCESS = 0xf003f

export const CREATE_LINK = 0x00020

export const CREATE_SUB_KEY = 0x00004

export const ENUMERATE_SUB_KEYS = 0x00008

export const EXECUTE = 0x20019

export const NOTIFY = 0x00010

export const QUERY_VALUE = 0x00001

export const READ = 0x20019

export const SET_VALUE = 0x00002

export const WOW64_32_KEY = 0x00200

export const WOW64_64_KEY = 0x00100

export const WRITE = 0x20006

// Key is a handle to an open Windows registry key.
// Keys can be obtained by calling OpenKey; there are
// also some predefined root keys such as CURRENT_USER.
// Keys can be used directly in the Windows API.
export type Key = syscall::Handle

// Windows defines some predefined root keys that are always open.
// An application can use these keys as entry points to the registry.
// Normally these keys are used in OpenKey to open new keys,
// but they can also be used anywhere a Key is required.
export const CLASSES_ROOT = syscall::HKEY_CLASSES_ROOT as Key

export const CURRENT_USER = syscall::HKEY_CURRENT_USER as Key

export const LOCAL_MACHINE = syscall::HKEY_LOCAL_MACHINE as Key

export const USERS = syscall::HKEY_USERS as Key

export const CURRENT_CONFIG = syscall::HKEY_CURRENT_CONFIG as Key

// Key.close closes open key k.
export function (k: Key).close() -> Error {
    return syscall::reg_close_key(k as syscall::Handle)
}

//go:linkname open_key internal/syscall/windows/registry.OpenKey
// open_key opens a new key with path name relative to key k.
// It accepts any open key, including CURRENT_USER and others,
// and returns the new key and an error.
// The access parameter specifies desired access rights to the
// key to be opened.
export function open_key(k: Key, path: string, access: uint32) -> (Key, Error) {
    let (p, mutable err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return (0, err)
    }
    let mutable subkey: syscall::Handle = 0
    err = syscall::reg_open_key_ex(k as syscall::Handle, p, 0, access, &subkey)
    if err != nil {
        return (0, err)
    }
    return (subkey as Key, nil)
}

// Key.read_sub_key_names returns the names of subkeys of key k.
export function (k: Key).read_sub_key_names() -> ([string], Error) {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    let mutable names = ([string])::with_length(0)
    let mutable buf = ([uint16])::with_length(256)
    label 'loop_items:
    let mutable i = 0 as uint32
    loop {
        let mutable l = buf.length() as uint32
        loop {
            let err = syscall::reg_enum_key_ex(k as syscall::Handle, i, &buf[0], &l, nil, nil, nil, nil)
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

//go:linkname create_key internal/syscall/windows/registry.CreateKey
// create_key creates a key named path under open key k.
// CreateKey returns the new key and a boolean flag that reports
// whether the key already existed.
// The access parameter specifies the access rights for the key
// to be created.
export function create_key(k: Key, path: string, access: uint32) -> (Key, boolean, Error) {
    let mutable err: Error = nil
    let mutable h: syscall::Handle = 0
    let mutable d: uint32 = 0
    let mutable pathp: &uint16 = nil
    (pathp, err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return (0, false, err)
    }
    err = reg_create_key_ex(k as syscall::Handle, pathp, 0, nil, REG_OPTION_NON_VOLATILE, access, nil, &h, &d)
    if err != nil {
        return (0, false, err)
    }
    return (h as Key, d == REG_OPENED_EXISTING_KEY, nil)
}

//go:linkname delete_key internal/syscall/windows/registry.DeleteKey
// delete_key deletes the subkey path of key k and its values.
export function delete_key(k: Key, path: string) -> Error {
    let (pathp, err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return err
    }
    return reg_delete_key(k as syscall::Handle, pathp)
}

// A KeyInfo describes the statistics of a key. It is returned by Stat.
export struct KeyInfo {
    export sub_key_count: uint32,
    export max_sub_key_len: uint32,
    export value_count: uint32,
    export max_value_name_len: uint32,
    export max_value_len: uint32,
    last_write_time: syscall::Filetime,
}

// Key.stat retrieves information about the open key k.
export function (k: Key).stat() -> (&KeyInfo, Error) {
    let mutable ki = KeyInfo {}
    let err = syscall::reg_query_info_key(k as syscall::Handle, nil, nil, nil, &ki.sub_key_count, &ki.max_sub_key_len, nil, &ki.value_count, &ki.max_value_name_len, &ki.max_value_len, nil, &ki.last_write_time)
    if err != nil {
        return (nil, err)
    }
    return (&ki, nil)
}
