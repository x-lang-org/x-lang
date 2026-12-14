// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/root_windows.go
module x509

import bytes
import errors
import slices
import strings
import syscall
import unsafe

// Windows has no default SSL_CERT_{FILE,DIR} paths.
let mutable cert_files: [string] = nil

let mutable cert_directories: [string] = nil

// Creates a new *syscall.CertContext representing the leaf certificate in an in-memory
// certificate store containing itself and all of the intermediate certificates specified
// in the opts.Intermediates CertPool.
// A pointer to the in-memory store is available in the returned CertContext's Store field.
// The store is automatically freed when the CertContext is freed using
// syscall.CertFreeCertificateContext.
function create_store_context(mutable leaf: &Certificate, mutable opts: &VerifyOptions) -> (&syscall::CertContext, Error) {
    let mutable store_ctx: &syscall::CertContext = nil
    let (leaf_ctx, mutable err) = syscall::cert_create_certificate_context(syscall::X509_ASN_ENCODING | syscall::PKCS_7_ASN_ENCODING, &leaf.raw[0], leaf.raw.length() as uint32)
    if err != nil {
        return (nil, err)
    }
    defer syscall::cert_free_certificate_context(leaf_ctx)
    let mutable handle: syscall::Handle = 0
    (handle, err) = syscall::cert_open_store(syscall::CERT_STORE_PROV_MEMORY, 0, 0, syscall::CERT_STORE_DEFER_CLOSE_UNTIL_LAST_FREE_FLAG, 0)
    if err != nil {
        return (nil, err)
    }
    defer syscall::cert_close_store(handle, 0)
    err = syscall::cert_add_certificate_context_to_store(handle, leaf_ctx, syscall::CERT_STORE_ADD_ALWAYS, &store_ctx)
    if err != nil {
        return (nil, err)
    }
    if opts.intermediates != nil {
        {
            let mutable i = 0
            while i < opts.intermediates.len() {
                let (mutable intermediate, _, mutable err) = opts.intermediates.cert(i)
                if err != nil {
                    return (nil, err)
                }
                let mutable ctx: &syscall::CertContext = nil
                (ctx, err) = syscall::cert_create_certificate_context(syscall::X509_ASN_ENCODING | syscall::PKCS_7_ASN_ENCODING, &intermediate.raw[0], intermediate.raw.length() as uint32)
                if err != nil {
                    return (nil, err)
                }
                err = syscall::cert_add_certificate_context_to_store(handle, ctx, syscall::CERT_STORE_ADD_ALWAYS, nil)
                syscall::cert_free_certificate_context(ctx)
                if err != nil {
                    return (nil, err)
                }
                i += 1
            }
        }
    }
    return (store_ctx, nil)
}

// extract_simple_chain extracts the final certificate chain from a CertSimpleChain.
function extract_simple_chain(simple_chain: &&syscall::CertSimpleChain, count: integer) -> ([&Certificate], Error) {
    let mutable chain: [&Certificate] = nil
    if simple_chain == nil or count == 0 {
        return (nil, errors::new("x509: invalid simple chain"))
    }
    let simple_chains = unsafe::slice(simple_chain, count)
    let last_chain = simple_chains[count - 1]
    let elements = unsafe::slice(last_chain.elements, last_chain.num_elements)
    {
        let mutable i = 0
        while i < last_chain.num_elements as integer {
            let cert = elements[i].cert_context
            let encoded_cert = unsafe::slice(cert.encoded_cert, cert.length)
            let buf = bytes::clone(encoded_cert)
            let (parsed_cert, err) = parse_certificate(buf)
            if err != nil {
                return (nil, err)
            }
            chain = chain.appending(parsed_cert)
            i += 1
        }
    }
    return (chain, nil)
}

// check_chain_trust_status checks the trust status of the certificate chain, translating
// any errors it finds into Go errors in the process.
function check_chain_trust_status(c: &Certificate, chain_ctx: &syscall::CertChainContext) -> Error {
    if chain_ctx.trust_status.error_status != syscall::CERT_TRUST_NO_ERROR {
        let status = chain_ctx.trust_status.error_status
        when status is {
            syscall::CERT_TRUST_IS_NOT_TIME_VALID => {
                return CertificateInvalidError { cert: c, reason: EXPIRED, detail: "" }
            }
            syscall::CERT_TRUST_IS_NOT_VALID_FOR_USAGE => {
                return CertificateInvalidError { cert: c, reason: INCOMPATIBLE_USAGE, detail: "" }
            }
            _ => {
                return UnknownAuthorityError { cert: c, hint_err: nil, hint_cert: nil }
            }
        }
    }
    return nil
}

// check_chain_ssl_server_policy checks that the certificate chain in chainCtx is valid for
// use as a certificate chain for a SSL/TLS server.
function check_chain_ssl_server_policy(c: &Certificate, chain_ctx: &syscall::CertChainContext, opts: &VerifyOptions) -> Error {
    let (servernamep, mutable err) = syscall::utf16_ptr_from_string(strings::trim_suffix(opts.dns_name, "."))
    if err != nil {
        return err
    }
    let mutable ssl_para = &syscall::SSLExtraCertChainPolicyPara { auth_type: syscall::AUTHTYPE_SERVER, server_name: servernamep }
    ssl_para.size = unsafe::sizeof(*ssl_para) as uint32
    let mutable para = &syscall::CertChainPolicyPara { extra_policy_para: ssl_para as unsafe::Pointer as syscall::Pointer }
    para.size = unsafe::sizeof(*para) as uint32
    let mutable status = syscall::CertChainPolicyStatus {}
    err = syscall::cert_verify_certificate_chain_policy(syscall::CERT_CHAIN_POLICY_SSL, chain_ctx, para, &status)
    if err != nil {
        return err
    }
    if status.error != 0 {
        when status.error is {
            syscall::CERT_E_EXPIRED => {
                return CertificateInvalidError { cert: c, reason: EXPIRED, detail: "" }
            }
            syscall::CERT_E_CN_NO_MATCH => {
                return HostnameError { certificate: c, host: opts.dns_name }
            }
            syscall::CERT_E_UNTRUSTEDROOT => {
                return UnknownAuthorityError { cert: c, hint_err: nil, hint_cert: nil }
            }
            _ => {
                return UnknownAuthorityError { cert: c, hint_err: nil, hint_cert: nil }
            }
        }
    }
    return nil
}

// windows_ext_key_usage_oi_ds are the C NUL-terminated string representations of the
// OIDs for use with the Windows API.
let mutable windows_ext_key_usage_oi_ds = ({ExtKeyUsage: [byte]})::with_capacity(ext_key_usage_oi_ds.length())

function init() {
    for eku in ext_key_usage_oi_ds {
        windows_ext_key_usage_oi_ds[eku.ext_key_usage] = (eku.oid.string() + "\x00") as [byte]
    }
}

function verify_chain(c: &Certificate, chain_ctx: &syscall::CertChainContext, opts: &VerifyOptions) -> ([&Certificate], Error) {
    let mutable chain: [&Certificate] = nil
    let mutable err: Error = nil
    err = check_chain_trust_status(c, chain_ctx)
    if err != nil {
        return (nil, err)
    }
    if opts != nil and opts.dns_name.length() > 0 {
        err = check_chain_ssl_server_policy(c, chain_ctx, opts)
        if err != nil {
            return (nil, err)
        }
    }
    (chain, err) = extract_simple_chain(chain_ctx.chains, chain_ctx.chain_count as integer)
    if err != nil {
        return (nil, err)
    }
    if chain.length() == 0 {
        return (nil, errors::new("x509: internal error: system verifier returned an empty chain"))
    }
    for (i, parent) in chain[1..] {
        if parent.public_key_algorithm != ECDSA {
            continue
        }
        {
            let err = parent.check_signature(chain[i].signature_algorithm, chain[i].raw_tbs_certificate, chain[i].signature)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (chain, nil)
}

// Certificate.system_verify is like Verify, except that it uses CryptoAPI calls
// to build certificate chains and verify them.
function (c: &Certificate).system_verify(opts: &VerifyOptions) -> ([[&Certificate]], Error) {
    let mutable chains: [[&Certificate]] = nil
    let mutable err: Error = nil
    let mutable store_ctx: &syscall::CertContext = nil
    (store_ctx, err) = create_store_context(c, opts)
    if err != nil {
        return (nil, err)
    }
    defer syscall::cert_free_certificate_context(store_ctx)
    let mutable para = &syscall::CertChainPara {}
    para.size = unsafe::sizeof(*para) as uint32
    let mutable key_usages = opts.key_usages
    if key_usages.length() == 0 {
        key_usages = [EXT_KEY_USAGE_SERVER_AUTH]
    }
    let mutable oids = ([&byte])::with_capacity(key_usages.length())
    for eku in key_usages {
        if eku == EXT_KEY_USAGE_ANY {
            oids = nil
            break
        }
        {
            let (mutable oid, ok) = windows_ext_key_usage_oi_ds[eku]
            if ok {
                oids = oids.appending(&oid[0])
            }
        }
    }
    if oids != nil {
        para.requested_usage.type = syscall::USAGE_MATCH_TYPE_OR
        para.requested_usage.usage.length = oids.length() as uint32
        para.requested_usage.usage.usage_identifiers = &oids[0]
    } else {
        para.requested_usage.type = syscall::USAGE_MATCH_TYPE_AND
        para.requested_usage.usage.length = 0
        para.requested_usage.usage.usage_identifiers = nil
    }
    let mutable verify_time: &syscall::Filetime = nil
    if opts != nil and not opts.current_time.is_zero() {
        let mutable ft = syscall::nsec_to_filetime(opts.current_time.unix_nano())
        verify_time = &ft
    }
    // The default is to return only the highest quality chain,
    // setting this flag will add additional lower quality contexts.
    // These are returned in the LowerQualityChains field.
    const CERT_CHAIN_RETURN_LOWER_QUALITY_CONTEXTS = 0x00000080
    let mutable top_ctx: &syscall::CertChainContext = nil
    err = syscall::cert_get_certificate_chain(0 as syscall::Handle, store_ctx, verify_time, store_ctx.store, para, CERT_CHAIN_RETURN_LOWER_QUALITY_CONTEXTS, 0, &top_ctx)
    if err != nil {
        return (nil, err)
    }
    defer syscall::cert_free_certificate_chain(top_ctx)
    let (chain, top_err) = verify_chain(c, top_ctx, opts)
    if top_err == nil {
        chains = chains.appending(chain)
    }
    {
        let lq_ctx_count = top_ctx.lower_quality_chain_count
        if lq_ctx_count > 0 {
            let lq_ctxs = unsafe::slice(top_ctx.lower_quality_chains, lq_ctx_count)
            for ctx in lq_ctxs {
                let (chain, err) = verify_chain(c, ctx, opts)
                if err == nil {
                    chains = chains.appending(chain)
                }
            }
        }
    }
    chains = slices::delete_func(chains, contains_distrusted_spki_hash)
    if chains.length() == 0 {
        if top_err == nil {
            return (nil, CertificateInvalidError { cert: c, reason: NO_VALID_CHAINS, detail: "" })
        }
        return (nil, top_err)
    }
    return (chains, nil)
}
