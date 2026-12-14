// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/sys_ios_arm64.x
module runtime

import internal.abi
import unsafe

//x:nosplit
function chdir(mutable path: &byte) -> int32 {
    let ret = libc_call(abi::func_pcabi0(chdir_trampoline) as unsafe::Pointer, (&path) as unsafe::Pointer)
    keep_alive(path)
    return ret
}

extern function chdir_trampoline()

//x:linkname cf_bundle_get_main_bundle runtime.cfBundleGetMainBundle
//x:nosplit
function cf_bundle_get_main_bundle() -> uintptr {
    let mutable bundle: uintptr = 0
    libc_call(abi::func_pcabi0(cf_bundle_get_main_bundle_trampoline) as unsafe::Pointer, (&bundle) as unsafe::Pointer)
    return bundle
}

//x:linkname cf_bundle_get_main_bundle_trampoline runtime.cfBundleGetMainBundle_trampoline
extern function cf_bundle_get_main_bundle_trampoline()

//x:linkname cf_bundle_copy_bundle_url runtime.cfBundleCopyBundleURL
//x:nosplit
function cf_bundle_copy_bundle_url(bundle: uintptr) -> uintptr {
    let mutable args = struct { bundle: uintptr, ret: uintptr } { bundle: bundle }
    libc_call(abi::func_pcabi0(cf_bundle_copy_bundle_url_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return args.ret
}

//x:linkname cf_bundle_copy_bundle_url_trampoline runtime.cfBundleCopyBundleURL_trampoline
extern function cf_bundle_copy_bundle_url_trampoline()

//x:linkname cf_bundle_copy_resource_url runtime.cfBundleCopyResourceURL
//x:nosplit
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

//x:linkname cf_bundle_copy_resource_url_trampoline runtime.cfBundleCopyResourceURL_trampoline
extern function cf_bundle_copy_resource_url_trampoline()

//x:linkname cf_url_get_file_system_representation runtime.cfURLGetFileSystemRepresentation
//x:nosplit
function cf_url_get_file_system_representation(url: uintptr, resolve_against_base: boolean, path: &byte, path_len: uintptr) -> boolean {
    let mutable args = struct { url: uintptr, resolve_against_base: uintptr, path: &byte, path_len: uintptr, ret: uintptr } { url: url, path: path, path_len: path_len }
    if resolve_against_base {
        args.resolve_against_base = 1
    }
    libc_call(abi::func_pcabi0(cf_url_get_file_system_representation_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    keep_alive(path)
    return args.ret != 0
}

//x:linkname cf_url_get_file_system_representation_trampoline runtime.cfURLGetFileSystemRepresentation_trampoline
extern function cf_url_get_file_system_representation_trampoline()

//x:linkname cf_string_create_with_c_string runtime.cfStringCreateWithCString
//x:nosplit
function cf_string_create_with_c_string(alloc: uintptr, str: &byte, encoding: uintptr) -> uintptr {
    let mutable args = struct { alloc: uintptr, str: &byte, encoding: uintptr, ret: uintptr } { alloc: alloc, str: str, encoding: encoding }
    libc_call(abi::func_pcabi0(cf_string_create_with_c_string_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    keep_alive(str)
    return args.ret
}

//x:linkname cf_string_create_with_c_string_trampoline runtime.cfStringCreateWithCString_trampoline
extern function cf_string_create_with_c_string_trampoline()

//x:linkname cf_bundle_get_value_for_info_dictionary_key runtime.cfBundleGetValueForInfoDictionaryKey
//x:nosplit
function cf_bundle_get_value_for_info_dictionary_key(bundle: uintptr, key: uintptr) -> uintptr {
    let mutable args = struct { bundle: uintptr, key: uintptr, ret: uintptr } { bundle: bundle, key: key }
    libc_call(abi::func_pcabi0(cf_bundle_get_value_for_info_dictionary_key_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return args.ret
}

//x:linkname cf_bundle_get_value_for_info_dictionary_key_trampoline runtime.cfBundleGetValueForInfoDictionaryKey_trampoline
extern function cf_bundle_get_value_for_info_dictionary_key_trampoline()

//x:linkname cf_string_get_c_string runtime.cfStringGetCString
//x:nosplit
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

//x:linkname cf_string_get_c_string_trampoline runtime.cfStringGetCString_trampoline
extern function cf_string_get_c_string_trampoline()

//x:linkname cf_release runtime.cfRelease
//x:nosplit
function cf_release(mutable ref: uintptr) {
    libc_call(abi::func_pcabi0(cf_release_trampoline) as unsafe::Pointer, (&ref) as unsafe::Pointer)
}

//x:linkname cf_release_trampoline runtime.cfRelease_trampoline
extern function cf_release_trampoline()

//x:cgo_ldflag "-framework"
//x:cgo_ldflag "CoreFoundation"
//x:cgo_import_dynamic libc_chdir chdir "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_CFBundleGetMainBundle CFBundleGetMainBundle "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//x:cgo_import_dynamic libc_CFBundleCopyBundleURL CFBundleCopyBundleURL "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//x:cgo_import_dynamic libc_CFBundleCopyResourceURL CFBundleCopyResourceURL "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//x:cgo_import_dynamic libc_CFURLGetFileSystemRepresentation CFURLGetFileSystemRepresentation "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//x:cgo_import_dynamic libc_CFStringCreateWithCString CFStringCreateWithCString "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//x:cgo_import_dynamic libc_CFBundleGetValueForInfoDictionaryKey CFBundleGetValueForInfoDictionaryKey "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//x:cgo_import_dynamic libc_CFStringGetCString CFStringGetCString "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
//x:cgo_import_dynamic libc_CFRelease CFRelease "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"
