// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/crypto/x509/internal/macos/security.go
module macos

import errors
import internal.abi
import strconv
import unsafe

// various macOS error codes that can be returned from
// SecTrustEvaluateWithError that we can map to Go cert
// verification error types.
export const ERR_SEC_CERTIFICATE_EXPIRED = -67818

export const ERR_SEC_HOST_NAME_MISMATCH = -67602

export const ERR_SEC_NOT_TRUSTED = -67843

export struct OSStatus {
    call: string,
    status: int32,
}

export function (s: OSStatus).error() -> string {
    return s.call + " error: " + strconv::itoa(s.status as integer)
}

//go:linkname sec_trust_create_with_certificates crypto/x509/internal/macos.SecTrustCreateWithCertificates
export function sec_trust_create_with_certificates(certs: CFRef, policies: CFRef) -> (CFRef, Error) {
    let mutable trust_obj: CFRef = 0
    let ret = syscall(abi::func_pcabi0(x509_sec_trust_create_with_certificates_trampoline), certs as uintptr, policies as uintptr, (&trust_obj) as unsafe::Pointer as uintptr, 0, 0, 0)
    if ret as int32 != 0 {
        return (0, OSStatus { call: "SecTrustCreateWithCertificates", status: ret as int32 })
    }
    return (trust_obj, nil)
}

//go:linkname x509_sec_trust_create_with_certificates_trampoline crypto/x509/internal/macos.x509_SecTrustCreateWithCertificates_trampoline
extern function x509_sec_trust_create_with_certificates_trampoline()

//go:linkname sec_certificate_create_with_data crypto/x509/internal/macos.SecCertificateCreateWithData
export function sec_certificate_create_with_data(b: [byte]) -> (CFRef, Error) {
    let data = bytes_to_cf_data(b)
    defer cf_release(data)
    let ret = syscall(abi::func_pcabi0(x509_sec_certificate_create_with_data_trampoline), K_CF_ALLOCATOR_DEFAULT, data as uintptr, 0, 0, 0, 0)
    if ret == 0 {
        return (0, errors::new("SecCertificateCreateWithData: invalid certificate"))
    }
    return (ret as CFRef, nil)
}

//go:linkname x509_sec_certificate_create_with_data_trampoline crypto/x509/internal/macos.x509_SecCertificateCreateWithData_trampoline
extern function x509_sec_certificate_create_with_data_trampoline()

//go:linkname sec_policy_create_ssl crypto/x509/internal/macos.SecPolicyCreateSSL
export function sec_policy_create_ssl(name: string) -> (CFRef, Error) {
    let mutable hostname: CFString = 0
    if name != "" {
        hostname = string_to_cf_string(name)
        defer cf_release(hostname as CFRef)
    }
    let ret = syscall(abi::func_pcabi0(x509_sec_policy_create_ssl_trampoline), 1, hostname as uintptr, 0, 0, 0, 0)
    if ret == 0 {
        return (0, OSStatus { call: "SecPolicyCreateSSL", status: ret as int32 })
    }
    return (ret as CFRef, nil)
}

//go:linkname x509_sec_policy_create_ssl_trampoline crypto/x509/internal/macos.x509_SecPolicyCreateSSL_trampoline
extern function x509_sec_policy_create_ssl_trampoline()

//go:linkname sec_trust_set_verify_date crypto/x509/internal/macos.SecTrustSetVerifyDate
export function sec_trust_set_verify_date(trust_obj: CFRef, date_ref: CFRef) -> Error {
    let ret = syscall(abi::func_pcabi0(x509_sec_trust_set_verify_date_trampoline), trust_obj as uintptr, date_ref as uintptr, 0, 0, 0, 0)
    if ret as int32 != 0 {
        return OSStatus { call: "SecTrustSetVerifyDate", status: ret as int32 }
    }
    return nil
}

//go:linkname x509_sec_trust_set_verify_date_trampoline crypto/x509/internal/macos.x509_SecTrustSetVerifyDate_trampoline
extern function x509_sec_trust_set_verify_date_trampoline()

//go:linkname sec_trust_evaluate crypto/x509/internal/macos.SecTrustEvaluate
export function sec_trust_evaluate(trust_obj: CFRef) -> (CFRef, Error) {
    let mutable result: CFRef = 0
    let ret = syscall(abi::func_pcabi0(x509_sec_trust_evaluate_trampoline), trust_obj as uintptr, (&result) as unsafe::Pointer as uintptr, 0, 0, 0, 0)
    if ret as int32 != 0 {
        return (0, OSStatus { call: "SecTrustEvaluate", status: ret as int32 })
    }
    return (result as CFRef, nil)
}

//go:linkname x509_sec_trust_evaluate_trampoline crypto/x509/internal/macos.x509_SecTrustEvaluate_trampoline
extern function x509_sec_trust_evaluate_trampoline()

//go:linkname sec_trust_evaluate_with_error crypto/x509/internal/macos.SecTrustEvaluateWithError
export function sec_trust_evaluate_with_error(trust_obj: CFRef) -> (integer, Error) {
    let mutable err_ref: CFRef = 0
    let ret = syscall(abi::func_pcabi0(x509_sec_trust_evaluate_with_error_trampoline), trust_obj as uintptr, (&err_ref) as unsafe::Pointer as uintptr, 0, 0, 0, 0)
    if ret as int32 != 1 {
        let err_str = cf_error_copy_description(err_ref)
        let err = errors::new(cf_string_to_string(err_str))
        let err_code = cf_error_get_code(err_ref)
        cf_release(err_ref)
        cf_release(err_str)
        return (err_code, err)
    }
    return (0, nil)
}

//go:linkname x509_sec_trust_evaluate_with_error_trampoline crypto/x509/internal/macos.x509_SecTrustEvaluateWithError_trampoline
extern function x509_sec_trust_evaluate_with_error_trampoline()

//go:linkname sec_certificate_copy_data crypto/x509/internal/macos.SecCertificateCopyData
export function sec_certificate_copy_data(cert: CFRef) -> ([byte], Error) {
    let ret = syscall(abi::func_pcabi0(x509_sec_certificate_copy_data_trampoline), cert as uintptr, 0, 0, 0, 0, 0)
    if ret == 0 {
        return (nil, errors::new("x509: invalid certificate object"))
    }
    let b = cf_data_to_slice(ret as CFRef)
    cf_release(ret as CFRef)
    return (b, nil)
}

//go:linkname x509_sec_certificate_copy_data_trampoline crypto/x509/internal/macos.x509_SecCertificateCopyData_trampoline
extern function x509_sec_certificate_copy_data_trampoline()

//go:linkname sec_trust_copy_certificate_chain crypto/x509/internal/macos.SecTrustCopyCertificateChain
export function sec_trust_copy_certificate_chain(trust_obj: CFRef) -> (CFRef, Error) {
    let ret = syscall(abi::func_pcabi0(x509_sec_trust_copy_certificate_chain_trampoline), trust_obj as uintptr, 0, 0, 0, 0, 0)
    if ret == 0 {
        return (0, OSStatus { call: "SecTrustCopyCertificateChain", status: ret as int32 })
    }
    return (ret as CFRef, nil)
}

//go:linkname x509_sec_trust_copy_certificate_chain_trampoline crypto/x509/internal/macos.x509_SecTrustCopyCertificateChain_trampoline
extern function x509_sec_trust_copy_certificate_chain_trampoline()

//go:cgo_ldflag "-framework"
//go:cgo_ldflag "Security"
//go:cgo_import_dynamic x509_SecTrustCreateWithCertificates SecTrustCreateWithCertificates "/System/Library/Frameworks/Security.framework/Versions/A/Security"
//go:cgo_import_dynamic x509_SecCertificateCreateWithData SecCertificateCreateWithData "/System/Library/Frameworks/Security.framework/Versions/A/Security"
//go:cgo_import_dynamic x509_SecPolicyCreateSSL SecPolicyCreateSSL "/System/Library/Frameworks/Security.framework/Versions/A/Security"
//go:cgo_import_dynamic x509_SecTrustSetVerifyDate SecTrustSetVerifyDate "/System/Library/Frameworks/Security.framework/Versions/A/Security"
//go:cgo_import_dynamic x509_SecTrustEvaluate SecTrustEvaluate "/System/Library/Frameworks/Security.framework/Versions/A/Security"
//go:cgo_import_dynamic x509_SecTrustEvaluateWithError SecTrustEvaluateWithError "/System/Library/Frameworks/Security.framework/Versions/A/Security"
//go:cgo_import_dynamic x509_SecCertificateCopyData SecCertificateCopyData "/System/Library/Frameworks/Security.framework/Versions/A/Security"
//go:cgo_import_dynamic x509_SecTrustCopyCertificateChain SecTrustCopyCertificateChain "/System/Library/Frameworks/Security.framework/Versions/A/Security"
