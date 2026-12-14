// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/x509limbo_test.go
module x509

import crypto.internal.cryptotest
import crypto.internal.cryptotest.x509limbo
import encoding.json
import encoding.pem
import flag
import fmt
import internal.testenv
import os
import path.filepath
import slices
import strings
import testing
import time

let limbo_cases = flag::string("limbo_cases", "", "comma-separated limbo case ids to run; if empty, all cases run")

// Instances where we do **not** produce an error, but the test corpus says
// we should have. The map value justifies each allow.
let allowed_unexpected_verifications = {
    "rfc5280::san::noncritical-with-empty-subject": "TODO(#79741)",
    "webpki::san::san-critical-with-nonempty-subject": "TODO(#79741)",
    "rfc5280::nc::not-allowed-in-ee-noncritical": "TODO(#79742)",
    "rfc5280::nc::not-allowed-in-ee-critical": "TODO(#79742)",
    "rfc5280::eku::ee-eku-empty": "TODO(#79743)",
    "rfc5280::ca-empty-subject": "TODO(#79744)",
    "rfc5280::san::underscore-dns": "TODO(#75835)",
    "webpki::forbidden-dsa-leaf": "Go doesn't enforce CABF key strength policies",
    "webpki::forbidden-weak-rsa-key-in-root": "Go doesn't enforce CABF key strength policies",
    "webpki::forbidden-weak-rsa-in-leaf": "Go doesn't enforce CABF key strength policies",
    "webpki::forbidden-rsa-not-divisable-by-8-in-root": "Go doesn't enforce CABF key strength policies",
    "webpki::forbidden-rsa-key-not-divisable-by-8-in-leaf": "Go doesn't enforce CABF key strength policies",
    "webpki::san::public-suffix-wildcard-san": "Go doesn't include the PSL in its stdlib",
    "rfc5280::root-non-critical-basic-constraints": "Go only considers BC on intermediates",
    "rfc5280::root-inconsistent-ca-extensions": "Go ignores KU, only considers BC on intermediates",
    "rfc5280::leaf-ku-keycertsign": "Go ignores KU, only considers BC on intermediates",
    "webpki::ee-basicconstraints-ca": "Go ignores KU",
    "webpki::ca-as-leaf": "Go ignores KU",
    "rfc5280::nc::invalid-dnsname-leading-period": "Go accepts leading period",
    "rfc5280::aki::cross-signed-root-missing-aki": "Go only uses AKI for ordering hint, not a verification requirement",
    "rfc5280::aki::leaf-missing-aki": "Go only uses AKI for ordering hint, not a verification requirement",
    "webpki::aki::root-with-aki-missing-keyidentifier": "Go does not enforce CABF requirement that root AKI contain a keyIdentifier field",
    "webpki::aki::root-with-aki-authoritycertissuer": "Go does not enforce CABF prohibition on authorityCertIssuer in root AKI",
    "webpki::aki::root-with-aki-authoritycertserialnumber": "Go does not enforce CABF prohibition on authorityCertSerialNumber in root AKI",
    "webpki::aki::root-with-aki-all-fields": "Go does not enforce CABF restrictions on AKI field composition in roots",
    "webpki::aki::root-with-aki-ski-mismatch": "Go does not enforce CABF requirement that a self-signed root's AKI keyIdentifier match its SKI",
    "webpki::eku::ee-critical-eku": "Go doesn't reject this extension when marked critical",
    "rfc5280::nc::permitted-dns-match-noncritical": "Go doesn't require this extension to be critical",
    "rfc5280::pc::ica-noncritical-pc": "Go doesn't require this extension to be critical",
    "rfc5280::serial::too-long": "Causes significant breakage of real-world private PKIs",
    "rfc5280::serial::zero": "RFC 5280 says certificate users SHOULD gracefully handle zero",
    "rfc5280::ski::root-missing-ski": "would break various trusted Verisign roots",
    "rfc5280::ski::intermediate-missing-ski": "would break various trusted intermediates",
    "rfc5280::aki::intermediate-missing-aki": "would break real world certificates",
    "webpki::eku::ee-anyeku": "Go treats anyExtendedKeyUsage as overriding any other key usage.",
    "webpki::eku::ee-without-eku": "Go skips certs with no EKU when checking chain usage.",
    "webpki::eku::root-has-eku": "Go allows a root to have an EKU as a downward constraint",
    "pathological::nc-dos-1": "standards compliant; upstream rejects due to quadratic DoS limit",
    "pathological::nc-dos-2": "standards compliant; upstream rejects due to quadratic DoS limit",
    "webpki::cn::case-mismatch": "Go ignores legacy CN",
    "webpki::cn::ipv4-hex-mismatch": "Go ignores legacy CN",
    "webpki::cn::ipv4-leading-zeros-mismatch": "Go ignores legacy CN",
    "webpki::cn::ipv6-non-rfc5952-mismatch": "Go ignores legacy CN",
    "webpki::cn::ipv6-uncompressed-mismatch": "Go ignores legacy CN",
    "webpki::cn::ipv6-uppercase-mismatch": "Go ignores legacy CN",
    "webpki::cn::not-in-san": "Go ignores legacy CN",
    "webpki::cn::punycode-not-in-san": "Go ignores legacy CN",
    "webpki::cn::utf8-vs-punycode-mismatch": "Go ignores legacy CN",
}

// Instances where we produce an error, but the test corpus says we
// shouldn't have. The map value justifies each allow.
let allowed_unexpected_failures = {
    "rfc5280::nc::permitted-self-issued": "TODO(#79746)",
    "pathlen::self-issued-certs-pathlen": "Go prefers a stricter pathen implementation",
    "rfc5280::nc::nc-forbids-othername-noop": "Go rejects critical NC with GeneralName types it doesn't implement",
    "rfc5280::validity::notafter-fractional": "Go uses instantaneous time comparisons",
}

let ext_key_usages_map = {
    x509limbo::KNOWN_EK_US_ANY_EXTENDED_KEY_USAGE: EXT_KEY_USAGE_ANY,
    x509limbo::KNOWN_EK_US_CLIENT_AUTH: EXT_KEY_USAGE_CLIENT_AUTH,
    x509limbo::KNOWN_EK_US_CODE_SIGNING: EXT_KEY_USAGE_CODE_SIGNING,
    x509limbo::KNOWN_EK_US_EMAIL_PROTECTION: EXT_KEY_USAGE_EMAIL_PROTECTION,
    x509limbo::KNOWN_EK_US_OCSP_SIGNING: EXT_KEY_USAGE_OCSP_SIGNING,
    x509limbo::KNOWN_EK_US_SERVER_AUTH: EXT_KEY_USAGE_SERVER_AUTH,
    x509limbo::KNOWN_EK_US_TIME_STAMPING: EXT_KEY_USAGE_TIME_STAMPING,
}

// Tests the x509 package using the test vectors from https://x509-limbo.com/
export function test_x509_limbo(mutable t: &testing::T) {
    testenv::skip_if_short_and_slow(t)
    let limbo_dir = cryptotest::fetch_module(t, x509limbo::X509_LIMBO_MODULE, x509limbo::X509_LIMBO_VERSION)
    let (limbo_json, err) = os::read_file(filepath::join(limbo_dir, "limbo.json"))
    if err != nil {
        t.common.fatalf("error reading limbo.json: %v", err)
    }
    let mutable limbo = x509limbo::Limbo {}
    {
        let err = json::unmarshal(limbo_json, &limbo)
        if err != nil {
            t.common.fatalf("failed to unmarshal limbo.json: %v", err)
        }
    }
    for tc in limbo.testcases {
        t.run(tc.id, function(mutable t: &testing::T) {
            t.parallel()
            if *limbo_cases != "" and not slices::contains(strings::split(*limbo_cases, ","), tc.id) {
                t.common.skip("filtered out by -limbo_cases")
            }
            if slices::contains(tc.features, x509limbo::FEATURE_HAS_CRL) {
                t.common.skipf("CRL revocation checking not supported")
            }
            if slices::contains(tc.features, x509limbo::FEATURE_MAX_CHAIN_DEPTH) {
                t.common.skipf("customizable max chain depth not supported")
            }
            if slices::contains(tc.features, x509limbo::FEATURE_NAME_CONSTRAINT_DN) {
                t.common.skipf("name constraints for DirectoryNames are not supported")
            }
            if tc.signature_algorithms.length() != 0 {
                t.common.skipf("signature algorithms are not customizable through the x509 interface")
            }
            if tc.key_usage.length() != 0 and not slices::contains(tc.key_usage, x509limbo::KEY_USAGE_DIGITAL_SIGNATURE) {
                t.common.skipf("key usage checks other than Digital Signature are not supported")
            }
            let mutable verify_dns_name: string = ""
            if tc.expected_peer_name != nil and tc.validation_kind == x509limbo::VALIDATION_KIND_SERVER {
                when tc.expected_peer_name.kind is {
                    x509limbo::PEER_KIND_DNS => {
                        verify_dns_name = tc.expected_peer_name.value
                    }
                    x509limbo::PEER_KIND_IP => {
                        verify_dns_name = fmt::sprintf("[%s]", tc.expected_peer_name.value)
                    }
                    _ => {
                        t.common.skipf("unsupported peer name kind: %v", tc.expected_peer_name.kind)
                    }
                }
            }
            let mutable roots = new_cert_pool()
            let mutable intermediates = new_cert_pool()
            for root_pem in tc.trusted_certs {
                roots.append_certs_from_pem(root_pem as [byte])
            }
            for intermediate_pem in tc.untrusted_intermediates {
                intermediates.append_certs_from_pem(intermediate_pem as [byte])
            }
            let (block, rest) = pem::decode(tc.peer_certificate as [byte])
            if block == nil {
                t.common.fatalf("unable to PEM decode peer certificate")
            } else if block.type != "CERTIFICATE" {
                t.common.fatalf("unexpected data, expected cert: %+#v", *block)
            } else if rest.length() > 0 {
                t.common.fatalf("peer certificate has %d trailing bytes", rest.length())
            }
            let (mutable peer, parse_err) = parse_certificate(block.bytes)
            if parse_err != nil {
                if tc.expected_result == x509limbo::EXPECTED_RESULT_FAILURE {
                    return
                }
                print_chain_details(t, tc, parse_err)
                t.common.errorf("expected success, parsing peer certificate failed: %v", parse_err)
                return
            }
            let mutable validation_time = time::now()
            if tc.validation_time != nil {
                let (vt_str, ok) = try_as<string>(tc.validation_time)
                if not ok {
                    t.common.fatalf("validation time is not a string: %T %v", tc.validation_time, tc.validation_time)
                }
                let (parsed, err) = time::parse(time::RFC3339, vt_str)
                if err != nil {
                    t.common.fatalf("invalid validation time %q: %v", vt_str, err)
                }
                validation_time = parsed
            }
            let mutable ekus: [ExtKeyUsage] = nil
            for elem in tc.extended_key_usage {
                let (eku, ok) = ext_key_usages_map[elem]
                if not ok {
                    t.common.skipf("unsupported extended key usage: %v", elem)
                }
                ekus = ekus.appending(eku)
            }
            let (_, mutable err) = peer.verify(VerifyOptions {
                dns_name: verify_dns_name,
                intermediates: intermediates,
                roots: roots,
                current_time: validation_time,
                key_usages: ekus,
            })
            if err == nil and tc.expected_result == x509limbo::EXPECTED_RESULT_FAILURE {
                {
                    let (_, allowed) = allowed_unexpected_verifications[tc.id]
                    if not allowed {
                        print_chain_details(t, tc, nil)
                        t.common.errorf("expected failure, built chain without error")
                    }
                }
            } else if err != nil and tc.expected_result == x509limbo::EXPECTED_RESULT_SUCCESS {
                {
                    let (_, allowed) = allowed_unexpected_failures[tc.id]
                    if not allowed {
                        print_chain_details(t, tc, err)
                        t.common.errorf("expected success, built chain with error: %v", err)
                    }
                }
            }
            if tc.validation_kind == x509limbo::VALIDATION_KIND_CLIENT {
                for name in tc.expected_peer_names {
                    if name.kind != x509limbo::PEER_KIND_IP and name.kind != x509limbo::PEER_KIND_DNS {
                        t.common.skipf("unsupported peer name kind: %v", name.kind)
                    }
                    err = peer.verify_hostname(name.value)
                    if err == nil and tc.expected_result == x509limbo::EXPECTED_RESULT_FAILURE {
                        print_chain_details(t, tc, nil)
                        t.common.errorf("expected failure, built chain without error")
                    } else if err != nil and tc.expected_result == x509limbo::EXPECTED_RESULT_SUCCESS {
                        print_chain_details(t, tc, err)
                        t.common.errorf("expected success, built chain with error: %v", err)
                    }
                }
            }
        })
    }
}

function print_chain_details(mutable t: &testing::T, tc: x509limbo::Testcase, actual_result: Error) {
    t.common.log("----")
    t.common.logf("testcase: %q expected result: %v actual result: %v", tc.id, tc.expected_result, actual_result)
    t.common.log("trust anchor PEM:")
    for root in tc.trusted_certs {
        t.common.log(root)
    }
    t.common.log("intermediates PEM:")
    for intermediate in tc.untrusted_intermediates {
        t.common.log(intermediate)
    }
    t.common.log("end entity PEM:")
    t.common.log(tc.peer_certificate)
    t.common.log("----")
}
