// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/sys_ios_arm64.go
module runtime

import internal.abi
import unsafe

//go:nosplit
function chdir(mutable path: &byte) -> int32 {
    let ret = libc_call(abi::func_pcabi0(chdir_trampoline) as unsafe::Pointer, (&path) as unsafe::Pointer)
    keep_alive(path)
    return ret
}

extern function chdir_trampoline()

//go:linkname cf_bundle_get_main_bundle runtime.cfBundleGetMainBundle
//go:nosplit
function cf_bundle_get_main_bundle() -> uintptr {
    let mutable bundle: uintptr = 0
    libc_call(abi::func_pcabi0(cf_bundle_get_main_bundle_trampoline) as unsafe::Pointer, (&bundle) as unsafe::Pointer)
    return bundle
}

//go:linkname cf_bundle_get_main_bundle_trampoline runtime.cfBundleGetMainBundle_trampoline
extern function cf_bundle_get_main_bundle_trampoline()

//go:linkname cf_bundle_copy_bundle_url runtime.cfBundleCopyBundleURL
//go:nosplit
function cf_bundle_copy_bundle_url(bundle: uintptr) -> uintptr {
    let mutable args = struct { bundle: uintptr, ret: uintptr } { bundle: bundle }
    libc_call(abi::func_pcabi0(cf_bundle_copy_bundle_url_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return args.ret
}

//go:linkname cf_bundle_copy_bundle_url_trampoline runtime.cfBundleCopyBundleURL_trampoline
extern function cf_bundle_copy_bundle_url_trampoline()

//go:linkname cf_bundle_copy_resource_url runtime.cfBundleCopyResourceURL
//go:nosplit
function cf_bundle_copy_resource_url(bundle: uintptr, resource_name: uintptr, resource_type: uintptr, sub_dir_name: uintptr) -> uintptr {
    let mutable args = struct { bundle: uintptr, resource_name: uintptr, resource_type: uintptr, sub_dir_name: uintptr, ret: uintptr } {
        bundle: bundle,
        resource_name: resource_name,
        resource_type: resource_type,
        sub_dir_name: sub_dir_name,
    }
    libc_call(abi::func_pcabi0(cf_bundle_copy_resource_url_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return args.ret
}

//go:linkname cf_bundle_copy_resource_url_trampoline runtime.cfBundleCopyResourceURL_trampoline
extern function cf_bundle_copy_resource_url_trampoline()

//go:linkname cf_url_get_file_system_representation runtime.cfURLGetFileSystemRepresentation
//go:nosplit
function cf_url_get_file_system_representation(url: uintptr, resolve_against_base: boolean, path: &byte, path_len: uintptr) -> boolean {
    let mutable args = struct { url: uintptr, resolve_against_base: uintptr, path: &byte, path_len: uintptr, ret: uintptr } { url: url, path: path, path_len: path_len }
    if resolve_against_base {
        args.resolve_against_base = 1
    }
    libc_call(abi::func_pcabi0(cf_url_get_file_system_representation_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    keep_alive(path)
    return args.ret != 0
}

//go:linkname cf_url_get_file_system_representation_trampoline runtime.cfURLGetFileSystemRepresentation_trampoline
extern function cf_url_get_file_system_representation_trampoline()

//go:linkname cf_string_create_with_c_string runtime.cfStringCreateWithCString
//go:nosplit
function cf_string_create_with_c_string(alloc: uintptr, str: &byte, encoding: uintptr) -> uintptr {
    let mutable args = struct { alloc: uintptr, str: &byte, encoding: uintptr, ret: uintptr } { alloc: alloc, str: str, encoding: encoding }
    libc_call(abi::func_pcabi0(cf_string_create_with_c_string_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    keep_alive(str)
    return args.ret
}

//go:linkname cf_string_create_with_c_string_trampoline runtime.cfStringCreateWithCString_trampoline
extern function cf_string_create_with_c_string_trampoline()

//go:linkname cf_bundle_get_value_for_info_dictionary_key runtime.cfBundleGetValueForInfoDictionaryKey
//go:nosplit
function cf_bundle_get_value_for_info_dictionary_key(bundle: uintptr, key: uintptr) -> uintptr {
    let mutable args = struct { bundle: uintptr, key: uintptr, ret: uintptr } { bundle: bundle, key: key }
    libc_call(abi::func_pcabi0(cf_bundle_get_value_for_info_dictionary_key_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return args.ret
}

//go:linkname cf_bundle_get_value_for_info_dictionary_key_trampoline runtime.cfBundleGetValueForInfoDictionaryKey_trampoline
extern function cf_bundle_get_value_for_info_dictionary_key_trampoline()

//go:linkname cf_string_get_c_string runtime.cfStringGetCString
//go:nosplit
function cf_string_get_c_string(str: uintptr, buf: &byte, buf_len: uintptr, encoding: uintptr) -> boolean {
    let mutable args = struct { str: uintptr, buf: &byte, buf_len: uintptr, encoding: uintptr, ret: uintptr } {
        str: str,
        buf: buf,
        buf_len: buf_len,
        encoding: encoding,
    }
    libc_call(abi::func_pcabi0(cf_string_get_c_string_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    keep_alive(buf)
    return args.ret != 0
}

//go:linkname cf_string_get_c_string_trampoline runtime.cfStringGetCString_trampoline
extern function cf_string_get_c_string_trampoline()

//go:linkname cf_release runtime.cfRelease
//go:nosplit
function cf_release(mutable ref: uintptr) {
    libc_call(abi::func_pcabi0(cf_release_trampoline) as unsafe::Pointer, (&ref) as unsafe::Pointer)
}

//go:linkname cf_release_trampoline runtime.cfRelease_trampoline
extern function cf_release_trampoline()

//go:cgo_ldflag "-framework"
//go:cgo_ldflag "CoreFoundation"
//go:cgo_import_dynamic libc_chdir chdir "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_CFBundleGetMainBundle CFBundleGetMainBundle "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic libc_CFBundleCopyBundleURL CFBundleCopyBundleURL "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic libc_CFBundleCopyResourceURL CFBundleCopyResourceURL "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic libc_CFURLGetFileSystemRepresentation CFURLGetFileSystemRepresentation "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic libc_CFStringCreateWithCString CFStringCreateWithCString "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic libc_CFBundleGetValueForInfoDictionaryKey CFBundleGetValueForInfoDictionaryKey "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic libc_CFStringGetCString CFStringGetCString "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//go:cgo_import_dynamic libc_CFRelease CFRelease "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
