// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/x509/root_darwin.x
module x509

import crypto.x509.internal.macos
import errors
import fmt

// macOS has no default SSL_CERT_{FILE,DIR} paths.
let mutable cert_files: [string]

let mutable cert_directories: [string]

function (c: &Certificate).system_verify(opts: &VerifyOptions) -> ([[&Certificate]], Error) {
    let mutable err: Error = nil
    let certs = macos::cf_array_create_mutable()
    defer macos::release_cf_array(certs)
    let (leaf, _re_0_1) = macos::sec_certificate_create_with_data(c.raw)
    err = _re_0_1
    if err != nil {
        return (nil, errors::new("invalid leaf certificate"))
    }
    macos::cf_array_append_value(certs, leaf)
    if opts.intermediates != nil {
        for lc in opts.intermediates.lazy_certs {
            let (c, mutable err) = lc.get_cert()
            if err != nil {
                return (nil, err)
            }
            let (sc, _re_1_1) = macos::sec_certificate_create_with_data(c.raw)
            err = _re_1_1
            if err != nil {
                return (nil, err)
            }
            macos::cf_array_append_value(certs, sc)
        }
    }
    let policies = macos::cf_array_create_mutable()
    defer macos::release_cf_array(policies)
    let (ssl_policy, _re_2_1) = macos::sec_policy_create_ssl(opts.dns_name)
    err = _re_2_1
    if err != nil {
        return (nil, err)
    }
    macos::cf_array_append_value(policies, ssl_policy)
    let (trust_obj, _re_3_1) = macos::sec_trust_create_with_certificates(certs, policies)
    err = _re_3_1
    if err != nil {
        return (nil, err)
    }
    defer macos::cf_release(trust_obj)
    if not opts.current_time.is_zero() {
        let date_ref = macos::time_to_cf_date_ref(opts.current_time)
        defer macos::cf_release(date_ref)
        {
            let err = macos::sec_trust_set_verify_date(trust_obj, date_ref)
            if err != nil {
                return (nil, err)
            }
        }
    }
    {
        let (ret, err) = macos::sec_trust_evaluate_with_error(trust_obj)
        if err != nil {
            when ret is {
                macos::ERR_SEC_CERTIFICATE_EXPIRED => {
                    return (nil, CertificateInvalidError { cert: c, reason: EXPIRED, detail: err.error() })
                }
                macos::ERR_SEC_HOST_NAME_MISMATCH => {
                    return (nil, HostnameError { certificate: c, host: opts.dns_name })
                }
                macos::ERR_SEC_NOT_TRUSTED => {
                    return (nil, UnknownAuthorityError { cert: c })
                }
                _ => {
                    return (nil, fmt::errorf("x509: %s", err))
                }
            }
        }
    }
    let mutable chain: [[&Certificate]] = [([&Certificate])::with_length(0)]
    let (chain_ref, _re_4_1) = macos::sec_trust_copy_certificate_chain(trust_obj)
    err = _re_4_1
    if err != nil {
        return (nil, err)
    }
    defer macos::cf_release(chain_ref)
    {
        let mutable i = 0
        while i < macos::cf_array_get_count(chain_ref) {
            let cert_ref = macos::cf_array_get_value_at_index(chain_ref, i)
            let (cert, err) = export_certificate(cert_ref)
            if err != nil {
                return (nil, err)
            }
            chain[0] = chain[0].appending(cert)
            i += 1
        }
    }
    if chain[0].length() == 0 {
        return (nil, errors::new("x509: macos certificate verification internal error"))
    }
    if contains_distrusted_spki_hash(chain[0]) {
        return (nil, CertificateInvalidError { cert: c, reason: NO_VALID_CHAINS, detail: "" })
    }
    if opts.dns_name != "" {
        {
            let err = chain[0][0].verify_hostname(opts.dns_name)
            if err != nil {
                return (nil, err)
            }
        }
    }
    let mutable key_usages = opts.key_usages
    if key_usages.length() == 0 {
        key_usages = [EXT_KEY_USAGE_SERVER_AUTH]
    }
    for usage in key_usages {
        if usage == EXT_KEY_USAGE_ANY {
            return (chain, nil)
        }
    }
    if not check_chain_for_key_usage(chain[0], key_usages) {
        return (nil, CertificateInvalidError { cert: c, reason: INCOMPATIBLE_USAGE, detail: "" })
    }
    return (chain, nil)
}

// export_certificate returns a *Certificate for a SecCertificateRef.
function export_certificate(cert: macos::CFRef) -> (&Certificate, Error) {
    let (data, err) = macos::sec_certificate_copy_data(cert)
    if err != nil {
        return (nil, err)
    }
    return parse_certificate(data)
}
