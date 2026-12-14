// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_workdir_ios_arm64.go
module runtime

import unsafe

const MAX_PATH_LEN = 1024

const K_CF_STRING_ENCODING_UTF8 = 0x08000100

//go:linkname init_working_dir runtime.initWorkingDir
// init_working_dir sets the current working directory to the app root on iOS.
// By default ios/arm64 processes start in "/".
function init_working_dir() {
    let bundle = cf_bundle_get_main_bundle()
    if bundle == 0 {
        write_err_str("runtime/cgo: no main bundle\n")
        return
    }
    if not bundle_has_info_plist(bundle) {
        return
    }
    let url = cf_bundle_copy_bundle_url(bundle)
    if url == 0 {
        return
    }
    let mutable buf: [byte; MAX_PATH_LEN] = ([byte; 1024])::zero()
    let path = &buf[0]
    let ok = cf_url_get_file_system_representation(url, true, path, buf.length() as uintptr)
    cf_release(url)
    if not ok {
        write_err_str("runtime/cgo: cannot get bundle URL path\n")
        return
    }
    if chdir(path) != 0 {
        write_err_str("runtime/cgo: chdir(")
        write_err_data(path, findnull(path) as int32)
        write_err_str(") failed\n")
    }
    const GO_EXEC_WRAPPER_WORKING_DIRECTORY_KEY = "GoExecWrapperWorkingDirectory\x00"
    let key = cf_string_create_with_c_string(0, unsafe::string_data(GO_EXEC_WRAPPER_WORKING_DIRECTORY_KEY), K_CF_STRING_ENCODING_UTF8)
    if key == 0 {
        write_err_str("runtime/cgo: cannot create GoExecWrapperWorkingDirectory string\n")
        return
    }
    let wd = cf_bundle_get_value_for_info_dictionary_key(bundle, key)
    cf_release(key)
    if wd == 0 {
        return
    }
    if not cf_string_get_c_string(wd, path, buf.length() as uintptr, K_CF_STRING_ENCODING_UTF8) {
        write_err_str("runtime/cgo: cannot get GoExecWrapperWorkingDirectory string\n")
        return
    }
    if chdir(path) != 0 {
        write_err_str("runtime/cgo: chdir(")
        write_err_data(path, findnull(path) as int32)
        write_err_str(") failed\n")
    }
}

//go:linkname bundle_has_info_plist runtime.bundleHasInfoPlist
// bundle_has_info_plist reports whether bundle contains an Info.plist. The main
// bundle of an executable that is not inside an app bundle is the directory
// holding the executable, which has no Info.plist. It can also happen on
// Corellium virtual devices.
function bundle_has_info_plist(bundle: uintptr) -> boolean {
    const INFO_NAME = "Info\x00"
    const INFO_TYPE = "plist\x00"
    let name = cf_string_create_with_c_string(0, unsafe::string_data(INFO_NAME), K_CF_STRING_ENCODING_UTF8)
    if name == 0 {
        write_err_str("runtime/cgo: cannot create Info.plist strings\n")
        return false
    }
    let typ = cf_string_create_with_c_string(0, unsafe::string_data(INFO_TYPE), K_CF_STRING_ENCODING_UTF8)
    if typ == 0 {
        cf_release(name)
        write_err_str("runtime/cgo: cannot create Info.plist strings\n")
        return false
    }
    let url = cf_bundle_copy_resource_url(bundle, name, typ, 0)
    cf_release(name)
    cf_release(typ)
    if url == 0 {
        return false
    }
    cf_release(url)
    return true
}
