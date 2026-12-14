// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin
// Package macos provides cgo-less wrappers for Core Foundation and
// Security.framework, similarly to how package syscall provides access to
// libSystem.dylib.

// Translated from go1.27.5 src/crypto/x509/internal/macos/corefoundation.go
module macos

import bytes
import errors
import internal.abi
import runtime
import time
import unsafe

// CFRef is an opaque reference to a Core Foundation object. It is a pointer,
// but to memory not owned by Go, so not an unsafe.Pointer.
export type CFRef = uintptr

//go:linkname cf_data_to_slice crypto/x509/internal/macos.CFDataToSlice
// cf_data_to_slice returns a copy of the contents of data as a bytes slice.
export function cf_data_to_slice(data: CFRef) -> [byte] {
    let length = cf_data_get_length(data)
    let ptr = cf_data_get_byte_ptr(data)
    let src = unsafe::slice(ptr as unsafe::Pointer as &byte, length)
    return bytes::clone(src)
}

//go:linkname cf_string_to_string crypto/x509/internal/macos.CFStringToString
// cf_string_to_string returns a Go string representation of the passed
// in CFString, or an empty string if it's invalid.
export function cf_string_to_string(ref: CFRef) -> string {
    let (data, err) = cf_string_create_external_representation(ref)
    if err != nil {
        return ""
    }
    let b = cf_data_to_slice(data)
    cf_release(data)
    return b as string
}

//go:linkname time_to_cf_date_ref crypto/x509/internal/macos.TimeToCFDateRef
// time_to_cf_date_ref converts a time.Time into an apple CFDateRef.
export function time_to_cf_date_ref(t: time::Time) -> CFRef {
    let secs = t.sub(time::date(2001, 1, 1, 0, 0, 0, 0, time::utc)).seconds()
    let ref = cf_date_create(secs)
    return ref
}

export type CFString = CFRef

const K_CF_ALLOCATOR_DEFAULT = 0

const K_CF_STRING_ENCODING_UTF8 = 0x08000100

//go:linkname bytes_to_cf_data crypto/x509/internal/macos.BytesToCFData
export function bytes_to_cf_data(b: [byte]) -> CFRef {
    let p = unsafe::slice_data(b) as unsafe::Pointer
    let ret = syscall(abi::func_pcabi0(x509_cf_data_create_trampoline), K_CF_ALLOCATOR_DEFAULT, p as uintptr, b.length() as uintptr, 0, 0, 0)
    runtime::keep_alive(p)
    return ret as CFRef
}

//go:linkname x509_cf_data_create_trampoline crypto/x509/internal/macos.x509_CFDataCreate_trampoline
extern function x509_cf_data_create_trampoline()

//go:linkname string_to_cf_string crypto/x509/internal/macos.StringToCFString
// string_to_cf_string returns a copy of the UTF-8 contents of s as a new CFString.
export function string_to_cf_string(s: string) -> CFString {
    let p = unsafe::string_data(s) as unsafe::Pointer
    let ret = syscall(abi::func_pcabi0(x509_cf_string_create_with_bytes_trampoline), K_CF_ALLOCATOR_DEFAULT, p as uintptr, s.length() as uintptr, K_CF_STRING_ENCODING_UTF8 as uintptr, 0, 0)
    runtime::keep_alive(p)
    return ret as CFString
}

//go:linkname x509_cf_string_create_with_bytes_trampoline crypto/x509/internal/macos.x509_CFStringCreateWithBytes_trampoline
extern function x509_cf_string_create_with_bytes_trampoline()

//go:linkname cf_dictionary_get_value_if_present crypto/x509/internal/macos.CFDictionaryGetValueIfPresent
export function cf_dictionary_get_value_if_present(dict: CFRef, key: CFString) -> (CFRef, boolean) {
    let mutable value: CFRef = 0
    let ret = syscall(abi::func_pcabi0(x509_cf_dictionary_get_value_if_present_trampoline), dict as uintptr, key as uintptr, (&value) as unsafe::Pointer as uintptr, 0, 0, 0)
    if ret == 0 {
        return (0, false)
    }
    return (value, true)
}

//go:linkname x509_cf_dictionary_get_value_if_present_trampoline crypto/x509/internal/macos.x509_CFDictionaryGetValueIfPresent_trampoline
extern function x509_cf_dictionary_get_value_if_present_trampoline()

const K_CF_NUMBER_S_INT32_TYPE = 3

//go:linkname cf_number_get_value crypto/x509/internal/macos.CFNumberGetValue
export function cf_number_get_value(num: CFRef) -> (int32, Error) {
    let mutable value: int32 = 0
    let ret = syscall(abi::func_pcabi0(x509_cf_number_get_value_trampoline), num as uintptr, K_CF_NUMBER_S_INT32_TYPE as uintptr, (&value) as unsafe::Pointer as uintptr, 0, 0, 0)
    if ret == 0 {
        return (0, errors::new("CFNumberGetValue call failed"))
    }
    return (value, nil)
}

//go:linkname x509_cf_number_get_value_trampoline crypto/x509/internal/macos.x509_CFNumberGetValue_trampoline
extern function x509_cf_number_get_value_trampoline()

//go:linkname cf_data_get_length crypto/x509/internal/macos.CFDataGetLength
export function cf_data_get_length(data: CFRef) -> integer {
    let ret = syscall(abi::func_pcabi0(x509_cf_data_get_length_trampoline), data as uintptr, 0, 0, 0, 0, 0)
    return ret as integer
}

//go:linkname x509_cf_data_get_length_trampoline crypto/x509/internal/macos.x509_CFDataGetLength_trampoline
extern function x509_cf_data_get_length_trampoline()

//go:linkname cf_data_get_byte_ptr crypto/x509/internal/macos.CFDataGetBytePtr
export function cf_data_get_byte_ptr(data: CFRef) -> uintptr {
    let ret = syscall(abi::func_pcabi0(x509_cf_data_get_byte_ptr_trampoline), data as uintptr, 0, 0, 0, 0, 0)
    return ret
}

//go:linkname x509_cf_data_get_byte_ptr_trampoline crypto/x509/internal/macos.x509_CFDataGetBytePtr_trampoline
extern function x509_cf_data_get_byte_ptr_trampoline()

//go:linkname cf_array_get_count crypto/x509/internal/macos.CFArrayGetCount
export function cf_array_get_count(array: CFRef) -> integer {
    let ret = syscall(abi::func_pcabi0(x509_cf_array_get_count_trampoline), array as uintptr, 0, 0, 0, 0, 0)
    return ret as integer
}

//go:linkname x509_cf_array_get_count_trampoline crypto/x509/internal/macos.x509_CFArrayGetCount_trampoline
extern function x509_cf_array_get_count_trampoline()

//go:linkname cf_array_get_value_at_index crypto/x509/internal/macos.CFArrayGetValueAtIndex
export function cf_array_get_value_at_index(array: CFRef, index: integer) -> CFRef {
    let ret = syscall(abi::func_pcabi0(x509_cf_array_get_value_at_index_trampoline), array as uintptr, index as uintptr, 0, 0, 0, 0)
    return ret as CFRef
}

//go:linkname x509_cf_array_get_value_at_index_trampoline crypto/x509/internal/macos.x509_CFArrayGetValueAtIndex_trampoline
extern function x509_cf_array_get_value_at_index_trampoline()

//go:linkname cf_equal crypto/x509/internal/macos.CFEqual
export function cf_equal(a: CFRef, b: CFRef) -> boolean {
    let ret = syscall(abi::func_pcabi0(x509_cf_equal_trampoline), a as uintptr, b as uintptr, 0, 0, 0, 0)
    return ret == 1
}

//go:linkname x509_cf_equal_trampoline crypto/x509/internal/macos.x509_CFEqual_trampoline
extern function x509_cf_equal_trampoline()

//go:linkname cf_release crypto/x509/internal/macos.CFRelease
export function cf_release(ref: CFRef) {
    syscall(abi::func_pcabi0(x509_cf_release_trampoline), ref as uintptr, 0, 0, 0, 0, 0)
}

//go:linkname x509_cf_release_trampoline crypto/x509/internal/macos.x509_CFRelease_trampoline
extern function x509_cf_release_trampoline()

//go:linkname cf_array_create_mutable crypto/x509/internal/macos.CFArrayCreateMutable
export function cf_array_create_mutable() -> CFRef {
    let ret = syscall(abi::func_pcabi0(x509_cf_array_create_mutable_trampoline), K_CF_ALLOCATOR_DEFAULT, 0, 0, 0, 0, 0)
    return ret as CFRef
}

//go:linkname x509_cf_array_create_mutable_trampoline crypto/x509/internal/macos.x509_CFArrayCreateMutable_trampoline
extern function x509_cf_array_create_mutable_trampoline()

//go:linkname cf_array_append_value crypto/x509/internal/macos.CFArrayAppendValue
export function cf_array_append_value(array: CFRef, val: CFRef) {
    syscall(abi::func_pcabi0(x509_cf_array_append_value_trampoline), array as uintptr, val as uintptr, 0, 0, 0, 0)
}

//go:linkname x509_cf_array_append_value_trampoline crypto/x509/internal/macos.x509_CFArrayAppendValue_trampoline
extern function x509_cf_array_append_value_trampoline()

//go:linkname cf_date_create crypto/x509/internal/macos.CFDateCreate
export function cf_date_create(seconds: float) -> CFRef {
    let ret = syscall(abi::func_pcabi0(x509_cf_date_create_trampoline), K_CF_ALLOCATOR_DEFAULT, 0, 0, 0, 0, seconds)
    return ret as CFRef
}

//go:linkname x509_cf_date_create_trampoline crypto/x509/internal/macos.x509_CFDateCreate_trampoline
extern function x509_cf_date_create_trampoline()

//go:linkname cf_error_copy_description crypto/x509/internal/macos.CFErrorCopyDescription
export function cf_error_copy_description(err_ref: CFRef) -> CFRef {
    let ret = syscall(abi::func_pcabi0(x509_cf_error_copy_description_trampoline), err_ref as uintptr, 0, 0, 0, 0, 0)
    return ret as CFRef
}

//go:linkname x509_cf_error_copy_description_trampoline crypto/x509/internal/macos.x509_CFErrorCopyDescription_trampoline
extern function x509_cf_error_copy_description_trampoline()

//go:linkname cf_error_get_code crypto/x509/internal/macos.CFErrorGetCode
export function cf_error_get_code(err_ref: CFRef) -> integer {
    return syscall(abi::func_pcabi0(x509_cf_error_get_code_trampoline), err_ref as uintptr, 0, 0, 0, 0, 0) as integer
}

//go:linkname x509_cf_error_get_code_trampoline crypto/x509/internal/macos.x509_CFErrorGetCode_trampoline
extern function x509_cf_error_get_code_trampoline()

//go:linkname cf_string_create_external_representation crypto/x509/internal/macos.CFStringCreateExternalRepresentation
export function cf_string_create_external_representation(str_ref: CFRef) -> (CFRef, Error) {
    let ret = syscall(abi::func_pcabi0(x509_cf_string_create_external_representation_trampoline), K_CF_ALLOCATOR_DEFAULT, str_ref as uintptr, K_CF_STRING_ENCODING_UTF8, 0, 0, 0)
    if ret == 0 {
        return (0, errors::new("string can't be represented as UTF-8"))
    }
    return (ret as CFRef, nil)
}

//go:linkname x509_cf_string_create_external_representation_trampoline crypto/x509/internal/macos.x509_CFStringCreateExternalRepresentation_trampoline
extern function x509_cf_string_create_external_representation_trampoline()

// syscall is implemented in the runtime package (runtime/sys_darwin.go)
extern function syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, f1: float) -> uintptr

//go:linkname release_cf_array crypto/x509/internal/macos.ReleaseCFArray
// release_cf_array iterates through an array, releasing its contents, and then
// releases the array itself. This is necessary because we cannot, easily, set the
// CFArrayCallBacks argument when creating CFArrays.
export function release_cf_array(array: CFRef) {
    {
        let mutable i = 0
        while i < cf_array_get_count(array) {
            let ref = cf_array_get_value_at_index(array, i)
            cf_release(ref)
            i += 1
        }
    }
    cf_release(array)
}

//go:cgo_ldflag "-framework"
//go:cgo_ldflag "CoreFoundation"
//go:cgo_import_dynamic x509_CFDataCreate CFDataCreate "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFStringCreateWithBytes CFStringCreateWithBytes "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFDictionaryGetValueIfPresent CFDictionaryGetValueIfPresent "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFNumberGetValue CFNumberGetValue "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFDataGetLength CFDataGetLength "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFDataGetBytePtr CFDataGetBytePtr "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFArrayGetCount CFArrayGetCount "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFArrayGetValueAtIndex CFArrayGetValueAtIndex "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFEqual CFEqual "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFRelease CFRelease "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFArrayCreateMutable CFArrayCreateMutable "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFArrayAppendValue CFArrayAppendValue "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFDateCreate CFDateCreate "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFErrorCopyDescription CFErrorCopyDescription "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFErrorGetCode CFErrorGetCode "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic x509_CFStringCreateExternalRepresentation CFStringCreateExternalRepresentation "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
