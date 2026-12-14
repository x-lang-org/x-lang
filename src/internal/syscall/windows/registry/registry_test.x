// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/internal/syscall/windows/registry/registry_test.go
module registry_test

import bytes
import crypto.rand
import os
import slices
import syscall
import testing
import unsafe
import internal.syscall.windows.registry

function rand_key_name(prefix: string) -> string {
    const NUMBERS = "0123456789"
    let mutable buf = ([byte])::with_length(10)
    rand::read(buf)
    for (i, b) in buf {
        buf[i] = NUMBERS[b % (NUMBERS.length() as byte)]
    }
    return prefix + (buf as string)
}

export function test_read_sub_key_names(mutable t: &testing::T) {
    let (k, mutable err) = registry::open_key(registry::CLASSES_ROOT, "TypeLib", registry::ENUMERATE_SUB_KEYS)
    if err != nil {
        t.common.fatal(err)
    }
    defer k.close()
    let mutable names: [string] = nil
    (names, err) = k.read_sub_key_names()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable found_std_ole: boolean = false
    for name in names {
        if name == "{00020430-0000-0000-C000-000000000046}" {
            found_std_ole = true
        }
    }
    if not found_std_ole {
        t.common.fatal("could not find stdole 2.0 OLE Automation")
    }
}

export function test_create_open_delete_key(mutable t: &testing::T) {
    let (k, mutable err) = registry::open_key(registry::CURRENT_USER, "Software", registry::QUERY_VALUE)
    if err != nil {
        t.common.fatal(err)
    }
    defer k.close()
    let test_k_name = rand_key_name("TestCreateOpenDeleteKey_")
    let mutable test_k: registry::Key = 0
    let mutable exist: boolean = false
    (test_k, exist, err) = registry::create_key(k, test_k_name, registry::CREATE_SUB_KEY)
    if err != nil {
        t.common.fatal(err)
    }
    defer test_k.close()
    if exist {
        t.common.fatalf("key %q already exists", test_k_name)
    }
    let mutable test_k_again: registry::Key = 0
    (test_k_again, exist, err) = registry::create_key(k, test_k_name, registry::CREATE_SUB_KEY)
    if err != nil {
        t.common.fatal(err)
    }
    defer test_k_again.close()
    if not exist {
        t.common.fatalf("key %q should already exist", test_k_name)
    }
    let mutable test_k_opened: registry::Key = 0
    (test_k_opened, err) = registry::open_key(k, test_k_name, registry::ENUMERATE_SUB_KEYS)
    if err != nil {
        t.common.fatal(err)
    }
    defer test_k_opened.close()
    err = registry::delete_key(k, test_k_name)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable test_k_opened_again: registry::Key = 0
    (test_k_opened_again, err) = registry::open_key(k, test_k_name, registry::ENUMERATE_SUB_KEYS)
    if err == nil {
        defer test_k_opened_again.close()
        t.common.fatalf("key %q should already been deleted", test_k_name)
    }
    if err != registry::err_not_exist {
        t.common.fatalf("unexpected error (\"not exist\" expected): %v", err)
    }
}

export struct ValueTest {
    export type: uint32,
    export name: string,
    export value: any,
    export will_fail: boolean,
}

export let value_tests: [ValueTest] = [
    ValueTest { type: registry::SZ, name: "String1", value: "" },
    ValueTest { type: registry::SZ, name: "String2", value: "\000", will_fail: true },
    ValueTest { type: registry::SZ, name: "String3", value: "Hello World" },
    ValueTest { type: registry::SZ, name: "String4", value: "Hello World\000", will_fail: true },
    ValueTest { type: registry::EXPAND_SZ, name: "ExpString1", value: "" },
    ValueTest { type: registry::EXPAND_SZ, name: "ExpString2", value: "\000", will_fail: true },
    ValueTest { type: registry::EXPAND_SZ, name: "ExpString3", value: "Hello World" },
    ValueTest { type: registry::EXPAND_SZ, name: "ExpString4", value: "Hello\000World", will_fail: true },
    ValueTest { type: registry::EXPAND_SZ, name: "ExpString5", value: "%PATH%" },
    ValueTest { type: registry::EXPAND_SZ, name: "ExpString6", value: "%NO_SUCH_VARIABLE%" },
    ValueTest { type: registry::EXPAND_SZ, name: "ExpString7", value: "%PATH%;." },
    ValueTest { type: registry::BINARY, name: "Binary1", value: [] },
    ValueTest { type: registry::BINARY, name: "Binary2", value: [1, 2, 3] },
    ValueTest { type: registry::BINARY, name: "Binary3", value: [3, 2, 1, 0, 1, 2, 3] },
    ValueTest { type: registry::DWORD, name: "Dword1", value: 0 as uint64 },
    ValueTest { type: registry::DWORD, name: "Dword2", value: 1 as uint64 },
    ValueTest { type: registry::DWORD, name: "Dword3", value: 0xff as uint64 },
    ValueTest { type: registry::DWORD, name: "Dword4", value: 0xffff as uint64 },
    ValueTest { type: registry::QWORD, name: "Qword1", value: 0 as uint64 },
    ValueTest { type: registry::QWORD, name: "Qword2", value: 1 as uint64 },
    ValueTest { type: registry::QWORD, name: "Qword3", value: 0xff as uint64 },
    ValueTest { type: registry::QWORD, name: "Qword4", value: 0xffff as uint64 },
    ValueTest { type: registry::QWORD, name: "Qword5", value: 0xffffff as uint64 },
    ValueTest { type: registry::QWORD, name: "Qword6", value: 0xffffffff as uint64 },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString1", value: ["a", "b", "c"] },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString2", value: ["abc", "", "cba"] },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString3", value: [""] },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString4", value: ["abcdef"] },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString5", value: ["\000"], will_fail: true },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString6", value: ["a\000b"], will_fail: true },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString7", value: ["ab", "\000", "cd"], will_fail: true },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString8", value: ["\000", "cd"], will_fail: true },
    ValueTest { type: registry::MULTI_SZ, name: "MultiString9", value: ["ab", "\000"], will_fail: true }
]

function set_values(mutable t: &testing::T, k: registry::Key) {
    for test in value_tests {
        let mutable err: Error = nil
        when test.type is {
            registry::SZ => {
                err = k.set_string_value(test.name, assert_as<string>(test.value))
            }
            registry::EXPAND_SZ => {
                err = k.set_expand_string_value(test.name, assert_as<string>(test.value))
            }
            registry::MULTI_SZ => {
                err = k.set_strings_value(test.name, assert_as<[string]>(test.value))
            }
            registry::BINARY => {
                err = k.set_binary_value(test.name, assert_as<[byte]>(test.value))
            }
            registry::DWORD => {
                err = k.set_d_word_value(test.name, assert_as<uint64>(test.value) as uint32)
            }
            registry::QWORD => {
                err = k.set_q_word_value(test.name, assert_as<uint64>(test.value))
            }
            _ => {
                t.common.fatalf("unsupported type %d for %s value", test.type, test.name)
            }
        }
        if test.will_fail {
            if err == nil {
                t.common.fatalf("setting %s value %q should fail, but succeeded", test.name, test.value)
            }
        } else {
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}

function enumerate_values(mutable t: &testing::T, k: registry::Key) {
    let (names, err) = k.read_value_names()
    if err != nil {
        t.common.error(err)
        return
    }
    let mutable have_names = ({string: boolean})::new()
    for n in names {
        have_names[n] = false
    }
    for test in value_tests {
        let want_found = not test.will_fail
        let (_, have_found) = have_names[test.name]
        if want_found and not have_found {
            t.common.errorf("value %s is not found while enumerating", test.name)
        }
        if have_found and not want_found {
            t.common.errorf("value %s is found while enumerating, but expected to fail", test.name)
        }
        if have_found {
            have_names.remove(test.name)
        }
    }
    for (n, v) in have_names {
        t.common.errorf("value %s (%v) is found while enumerating, but has not been created", n, v)
    }
}

function test_err_not_exist(mutable t: &testing::T, name: string, err: Error) {
    if err == nil {
        t.common.errorf("%s value should not exist", name)
        return
    }
    if err != registry::err_not_exist {
        t.common.errorf("reading %s value should return 'not exist' error, but got: %s", name, err)
        return
    }
}

function test_err_unexpected_type(mutable t: &testing::T, test: ValueTest, gottype: uint32, err: Error) {
    if err == nil {
        t.common.errorf("GetXValue(%q) should not succeed", test.name)
        return
    }
    if err != registry::err_unexpected_type {
        t.common.errorf("reading %s value should return 'unexpected key value type' error, but got: %s", test.name, err)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
}

function test_get_string_value(mutable t: &testing::T, k: registry::Key, test: ValueTest) {
    let (got, gottype, mutable err) = k.get_string_value(test.name)
    if err != nil {
        t.common.errorf("GetStringValue(%s) failed: %v", test.name, err)
        return
    }
    if got != test.value {
        t.common.errorf("want %s value %q, got %q", test.name, test.value, got)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
    if gottype == registry::EXPAND_SZ {
        (_, err) = registry::expand_string(got)
        if err != nil {
            t.common.errorf("ExpandString(%s) failed: %v", got, err)
            return
        }
    }
}

function test_get_integer_value(mutable t: &testing::T, k: registry::Key, test: ValueTest) {
    let (got, gottype, err) = k.get_integer_value(test.name)
    if err != nil {
        t.common.errorf("GetIntegerValue(%s) failed: %v", test.name, err)
        return
    }
    if got != assert_as<uint64>(test.value) {
        t.common.errorf("want %s value %v, got %v", test.name, test.value, got)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
}

function test_get_binary_value(mutable t: &testing::T, k: registry::Key, test: ValueTest) {
    let (got, gottype, err) = k.get_binary_value(test.name)
    if err != nil {
        t.common.errorf("GetBinaryValue(%s) failed: %v", test.name, err)
        return
    }
    if not bytes::equal(got, assert_as<[byte]>(test.value)) {
        t.common.errorf("want %s value %v, got %v", test.name, test.value, got)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
}

function test_get_strings_value(mutable t: &testing::T, k: registry::Key, test: ValueTest) {
    let (got, gottype, err) = k.get_strings_value(test.name)
    if err != nil {
        t.common.errorf("GetStringsValue(%s) failed: %v", test.name, err)
        return
    }
    if not slices::equal(got, assert_as<[string]>(test.value)) {
        t.common.errorf("want %s value %#v, got %#v", test.name, test.value, got)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
}

function test_get_value(mutable t: &testing::T, k: registry::Key, test: ValueTest, size: integer) {
    if size <= 0 {
        return
    }
    let (mutable gotsize, mutable gottype, mutable err) = k.get_value(test.name, nil)
    if err != nil {
        t.common.errorf("GetValue(%s, [%d]byte) failed: %v", test.name, size, err)
        return
    }
    if gotsize != size {
        t.common.errorf("want %s value size of %d, got %v", test.name, size, gotsize)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
    (gotsize, gottype, err) = k.get_value(test.name, ([byte])::with_length(size - 1))
    if err == nil {
        t.common.errorf("GetValue(%s, [%d]byte) should fail, but succeeded", test.name, size - 1)
        return
    }
    if err != registry::err_short_buffer {
        t.common.errorf("reading %s value should return 'short buffer' error, but got: %s", test.name, err)
        return
    }
    if gotsize != size {
        t.common.errorf("want %s value size of %d, got %v", test.name, size, gotsize)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
    (gotsize, gottype, err) = k.get_value(test.name, ([byte])::with_length(size))
    if err != nil {
        t.common.errorf("GetValue(%s, [%d]byte) failed: %v", test.name, size, err)
        return
    }
    if gotsize != size {
        t.common.errorf("want %s value size of %d, got %v", test.name, size, gotsize)
        return
    }
    if gottype != test.type {
        t.common.errorf("want %s value type %v, got %v", test.name, test.type, gottype)
        return
    }
    (_, _, err) = k.get_value(test.name + "_not_there", ([byte])::with_length(size))
    if err == nil {
        t.common.errorf("GetValue(%q) should not succeed", test.name)
        return
    }
    if err != registry::err_not_exist {
        t.common.errorf("GetValue(%q) should return 'not exist' error, but got: %s", test.name, err)
        return
    }
}

function test_values_inner(mutable t: &testing::T, k: registry::Key) {
    for test in value_tests {
        when test.type is {
            registry::SZ | registry::EXPAND_SZ => {
                if test.will_fail {
                    let (_, _, err) = k.get_string_value(test.name)
                    test_err_not_exist(t, test.name, err)
                } else {
                    test_get_string_value(t, k, test)
                    let (_, gottype, err) = k.get_integer_value(test.name)
                    test_err_unexpected_type(t, test, gottype, err)
                    test_get_value(t, k, test, ((assert_as<string>(test.value)).length() + 1) * 2)
                }
                let (_, _, err) = k.get_string_value(test.name + "_string_not_created")
                test_err_not_exist(t, test.name + "_string_not_created", err)
            }
            registry::DWORD | registry::QWORD => {
                test_get_integer_value(t, k, test)
                let (_, gottype, mutable err) = k.get_binary_value(test.name)
                test_err_unexpected_type(t, test, gottype, err)
                (_, _, err) = k.get_integer_value(test.name + "_int_not_created")
                test_err_not_exist(t, test.name + "_int_not_created", err)
                let mutable size = 8
                if test.type == registry::DWORD {
                    size = 4
                }
                test_get_value(t, k, test, size)
            }
            registry::BINARY => {
                test_get_binary_value(t, k, test)
                let (_, gottype, mutable err) = k.get_strings_value(test.name)
                test_err_unexpected_type(t, test, gottype, err)
                (_, _, err) = k.get_binary_value(test.name + "_byte_not_created")
                test_err_not_exist(t, test.name + "_byte_not_created", err)
                test_get_value(t, k, test, (assert_as<[byte]>(test.value)).length())
            }
            registry::MULTI_SZ => {
                if test.will_fail {
                    let (_, _, err) = k.get_strings_value(test.name)
                    test_err_not_exist(t, test.name, err)
                } else {
                    test_get_strings_value(t, k, test)
                    let (_, gottype, err) = k.get_string_value(test.name)
                    test_err_unexpected_type(t, test, gottype, err)
                    let mutable size = 0
                    for s in assert_as<[string]>(test.value) {
                        size += s.length() + 1
                    }
                    size += 1
                    size *= 2
                    test_get_value(t, k, test, size)
                }
                let (_, _, err) = k.get_strings_value(test.name + "_strings_not_created")
                test_err_not_exist(t, test.name + "_strings_not_created", err)
            }
            _ => {
                t.common.errorf("unsupported type %d for %s value", test.type, test.name)
                continue
            }
        }
    }
}

function test_stat(mutable t: &testing::T, k: registry::Key) {
    let (subk, _, mutable err) = registry::create_key(k, "subkey", registry::CREATE_SUB_KEY)
    if err != nil {
        t.common.error(err)
        return
    }
    defer subk.close()
    defer registry::delete_key(k, "subkey")
    let mutable ki: &registry::KeyInfo = nil
    (ki, err) = k.stat()
    if err != nil {
        t.common.error(err)
        return
    }
    if ki.sub_key_count != 1 {
        t.common.error("key must have 1 subkey")
    }
    if ki.max_sub_key_len != 6 {
        t.common.error("key max subkey name length must be 6")
    }
    if ki.value_count != 24 {
        t.common.errorf("key must have 24 values, but is %d", ki.value_count)
    }
    if ki.max_value_name_len != 12 {
        t.common.errorf("key max value name length must be 10, but is %d", ki.max_value_name_len)
    }
    if ki.max_value_len != 38 {
        t.common.errorf("key max value length must be 38, but is %d", ki.max_value_len)
    }
}

function delete_values(mutable t: &testing::T, k: registry::Key) {
    for test in value_tests {
        if test.will_fail {
            continue
        }
        let err = k.delete_value(test.name)
        if err != nil {
            t.common.error(err)
            continue
        }
    }
    let (names, err) = k.read_value_names()
    if err != nil {
        t.common.error(err)
        return
    }
    if names.length() != 0 {
        t.common.errorf("some values remain after deletion: %v", names)
    }
}

export function test_values(mutable t: &testing::T) {
    let (software_k, mutable err) = registry::open_key(registry::CURRENT_USER, "Software", registry::QUERY_VALUE)
    if err != nil {
        t.common.fatal(err)
    }
    defer software_k.close()
    let test_k_name = rand_key_name("TestValues_")
    let mutable k: registry::Key = 0
    let mutable exist: boolean = false
    (k, exist, err) = registry::create_key(software_k, test_k_name, registry::CREATE_SUB_KEY | registry::QUERY_VALUE | registry::SET_VALUE)
    if err != nil {
        t.common.fatal(err)
    }
    defer k.close()
    if exist {
        t.common.fatalf("key %q already exists", test_k_name)
    }
    defer registry::delete_key(software_k, test_k_name)
    set_values(t, k)
    enumerate_values(t, k)
    test_values_inner(t, k)
    test_stat(t, k)
    delete_values(t, k)
}

export function test_expand_string(mutable t: &testing::T) {
    let (got, err) = registry::expand_string("%PATH%")
    if err != nil {
        t.common.fatal(err)
    }
    let want = os::getenv("PATH")
    if got != want {
        t.common.errorf("want %q string expanded, got %q", want, got)
    }
}

export function test_invalid_values(mutable t: &testing::T) {
    let (software_k, mutable err) = registry::open_key(registry::CURRENT_USER, "Software", registry::QUERY_VALUE)
    if err != nil {
        t.common.fatal(err)
    }
    defer software_k.close()
    let test_k_name = rand_key_name("TestInvalidValues_")
    let mutable k: registry::Key = 0
    let mutable exist: boolean = false
    (k, exist, err) = registry::create_key(software_k, test_k_name, registry::CREATE_SUB_KEY | registry::QUERY_VALUE | registry::SET_VALUE)
    if err != nil {
        t.common.fatal(err)
    }
    defer k.close()
    if exist {
        t.common.fatalf("key %q already exists", test_k_name)
    }
    defer registry::delete_key(software_k, test_k_name)
    let tests: [struct { export type: uint32, export name: string, export data: [byte] }] = [
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::DWORD, name: "Dword1", data: nil },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::DWORD, name: "Dword2", data: [1, 2, 3] },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::QWORD, name: "Qword1", data: nil },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::QWORD, name: "Qword2", data: [1, 2, 3] },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::QWORD, name: "Qword3", data: [1, 2, 3, 4, 5, 6, 7] },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::MULTI_SZ, name: "MultiString1", data: nil },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::MULTI_SZ, name: "MultiString2", data: [0] },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::MULTI_SZ, name: "MultiString3", data: ['a', 'b', 0] },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::MULTI_SZ, name: "MultiString4", data: ['a', 0, 0, 'b', 0] },
        struct { export type: uint32, export name: string, export data: [byte] } { type: registry::MULTI_SZ, name: "MultiString5", data: ['a', 0, 0] }
    ]
    for test in tests {
        let err = k.set_value(test.name, test.type, test.data)
        if err != nil {
            t.common.fatalf("SetValue for %q failed: %v", test.name, err)
        }
    }
    for test in tests {
        when test.type is {
            registry::DWORD | registry::QWORD => {
                let (value, val_type, err) = k.get_integer_value(test.name)
                if err == nil {
                    t.common.errorf("GetIntegerValue(%q) succeeded. Returns type=%d value=%v", test.name, val_type, value)
                }
            }
            registry::MULTI_SZ => {
                let (value, val_type, err) = k.get_strings_value(test.name)
                if err == nil {
                    if value.length() != 0 {
                        t.common.errorf("GetStringsValue(%q) succeeded. Returns type=%d value=%v", test.name, val_type, value)
                    }
                }
            }
            _ => {
                t.common.errorf("unsupported type %d for %s value", test.type, test.name)
            }
        }
    }
}

export function test_get_mui_string_value(mutable t: &testing::T) {
    let mutable dtzi = DynamicTimezoneinformation {}
    {
        let (_, err) = get_dynamic_time_zone_information(&dtzi)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let tz_key_name = syscall::utf16_to_string(dtzi.time_zone_key_name[..])
    let (timezone_k, err) = registry::open_key(registry::LOCAL_MACHINE, "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\Time Zones\\" + tz_key_name, registry::READ)
    if err != nil {
        t.common.fatal(err)
    }
    defer timezone_k.close()
    struct TestType {
        name: string,
        want: string,
    }
    let mutable tests: [TestType] = [TestType { name: "MUI_Std", want: syscall::utf16_to_string(dtzi.standard_name[..]) }]
    if dtzi.dynamic_daylight_time_disabled == 0 {
        tests = tests.appending(TestType { name: "MUI_Dlt", want: syscall::utf16_to_string(dtzi.daylight_name[..]) })
    }
    for test in tests {
        let (got, err) = timezone_k.get_mui_string_value(test.name)
        if err != nil {
            t.common.error("GetMUIStringValue:", err)
        }
        if got != test.want {
            t.common.errorf("GetMUIStringValue: %s: Got %q, want %q", test.name, got, test.want)
        }
    }
}

export struct DynamicTimezoneinformation {
    export bias: int32,
    export standard_name: [uint16; 32],
    export standard_date: syscall::Systemtime,
    export standard_bias: int32,
    export daylight_name: [uint16; 32],
    export daylight_date: syscall::Systemtime,
    export daylight_bias: int32,
    export time_zone_key_name: [uint16; 128],
    export dynamic_daylight_time_disabled: uint8,
}

let mutable modkernel32 = syscall::new_lazy_dll("kernel32.dll")

let mutable proc_get_dynamic_time_zone_information = modkernel32.new_proc("GetDynamicTimeZoneInformation")

export function get_dynamic_time_zone_information(dtzi: &DynamicTimezoneinformation) -> (uint32, Error) {
    let mutable rc: uint32 = 0
    let mutable err: Error = nil
    let (r0, _, e1) = syscall::syscall(proc_get_dynamic_time_zone_information.addr(), 1, dtzi as unsafe::Pointer as uintptr, 0, 0)
    rc = r0 as uint32
    if rc == 0xffffffff {
        if e1 != 0 {
            err = e1 as Error
        } else {
            err = syscall::EINVAL
        }
    }
    return (rc, err)
}
