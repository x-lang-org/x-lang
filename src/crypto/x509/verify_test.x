// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/verify_test.go
module x509

import crypto
import crypto.dsa
import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import crypto.rsa
import crypto.x509.pkix
import encoding.asn1
import encoding.pem
import errors
import fmt
import internal.testenv
import log
import math.big
import net
import os
import os.exec
import runtime
import slices
import strconv
import strings
import testing
import time

struct VerifyTest {
    name: string,
    leaf: string,
    intermediates: [string],
    roots: [string],
    current_time: int64,
    dns_name: string,
    system_skip: boolean,
    system_lax: boolean,
    key_usages: [ExtKeyUsage],
    error_callback: (&testing::T, Error) -> unit,
    expected_chains: [[string]],
}

let verify_tests: [VerifyTest] = [VerifyTest {
    name: "Valid",
    leaf: GOOGLE_LEAF,
    intermediates: [GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "www.google.com",
    expected_chains: [["www.google.com", "GTS CA 1C3", "GTS Root R1"]],
}, VerifyTest {
    name: "Valid (fqdn)",
    leaf: GOOGLE_LEAF,
    intermediates: [GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "www.google.com.",
    expected_chains: [["www.google.com", "GTS CA 1C3", "GTS Root R1"]],
}, VerifyTest {
    name: "MixedCase",
    leaf: GOOGLE_LEAF,
    intermediates: [GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "WwW.GooGLE.coM",
    expected_chains: [["www.google.com", "GTS CA 1C3", "GTS Root R1"]],
}, VerifyTest {
    name: "HostnameMismatch",
    leaf: GOOGLE_LEAF,
    intermediates: [GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "www.example.com",
    error_callback: expect_hostname_error("certificate is valid for"),
}, VerifyTest {
    name: "TooManyDNS",
    leaf: generate_pem_cert_with_repeat_san(1677615892, 200, "fake.dns"),
    roots: [generate_pem_cert_with_repeat_san(1677615892, 200, "fake.dns")],
    current_time: 1677615892,
    dns_name: "www.example.com",
    system_skip: true,
    error_callback: expect_hostname_error("certificate is valid for 200 names, but none matched"),
}, VerifyTest {
    name: "TooManyIPs",
    leaf: generate_pem_cert_with_repeat_san(1677615892, 150, "4.3.2.1"),
    roots: [generate_pem_cert_with_repeat_san(1677615892, 150, "4.3.2.1")],
    current_time: 1677615892,
    dns_name: "1.2.3.4",
    system_skip: true,
    error_callback: expect_hostname_error("certificate is valid for 150 IP SANs, but none matched"),
}, VerifyTest {
    name: "IPMissing",
    leaf: GOOGLE_LEAF,
    intermediates: [GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "1.2.3.4",
    error_callback: expect_hostname_error("doesn't contain any IP SANs"),
}, VerifyTest {
    name: "Expired",
    leaf: GOOGLE_LEAF,
    intermediates: [GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1,
    dns_name: "www.example.com",
    error_callback: expect_expired,
}, VerifyTest {
    name: "MissingIntermediate",
    leaf: GOOGLE_LEAF,
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "www.google.com",
    system_skip: true,
    error_callback: expect_authority_unknown,
}, VerifyTest {
    name: "RootInIntermediates",
    leaf: GOOGLE_LEAF,
    intermediates: [GTS_ROOT, GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "www.google.com",
    expected_chains: [["www.google.com", "GTS CA 1C3", "GTS Root R1"]],
    system_lax: true,
}, VerifyTest {
    name: "InvalidHash",
    leaf: GOOGLE_LEAF_WITH_INVALID_HASH,
    intermediates: [GTS_INTERMEDIATE],
    roots: [GTS_ROOT],
    current_time: 1677615892,
    dns_name: "www.google.com",
    system_lax: true,
    error_callback: expect_hash_error,
}, VerifyTest {
    name: "EKULeaf",
    leaf: SMIME_LEAF,
    intermediates: [SMIME_INTERMEDIATE],
    roots: [SMIME_ROOT],
    current_time: 1594673418,
    error_callback: expect_usage_error,
}, VerifyTest {
    name: "EKULeafExplicit",
    leaf: SMIME_LEAF,
    intermediates: [SMIME_INTERMEDIATE],
    roots: [SMIME_ROOT],
    current_time: 1594673418,
    key_usages: [EXT_KEY_USAGE_SERVER_AUTH],
    error_callback: expect_usage_error,
}, VerifyTest {
    name: "EKULeafValid",
    leaf: SMIME_LEAF,
    intermediates: [SMIME_INTERMEDIATE],
    roots: [SMIME_ROOT],
    current_time: 1594673418,
    key_usages: [EXT_KEY_USAGE_EMAIL_PROTECTION],
    expected_chains: [["CORPORATIVO FICTICIO ACTIVO", "EAEko Herri Administrazioen CA - CA AAPP Vascas (2)", "IZENPE S.A."]],
}, VerifyTest {
    name: "MultipleConstraints",
    leaf: name_constraints_leaf,
    intermediates: [name_constraints_intermediate1, name_constraints_intermediate2],
    roots: [global_sign_root],
    current_time: 1524771953,
    dns_name: "udctest.ads.vt.edu",
    expected_chains: [["udctest.ads.vt.edu", "Virginia Tech Global Qualified Server CA", "Trusted Root CA SHA256 G2", "GlobalSign"]],
}, VerifyTest {
    name: "SHA-384",
    leaf: TRUST_ASIA_LEAF,
    intermediates: [TRUST_ASIA_SHA384_INTERMEDIATE],
    roots: [DIGICERT_ROOT],
    current_time: 1558051200,
    dns_name: "tm.cn",
    system_lax: true,
    expected_chains: [["tm.cn", "TrustAsia ECC OV TLS Pro CA", "DigiCert Global Root CA"]],
}, VerifyTest {
    name: "LeafInRoots",
    leaf: SELF_SIGNED,
    roots: [SELF_SIGNED],
    current_time: 1471624472,
    dns_name: "foo.example",
    system_skip: true,
    expected_chains: [["Acme Co"]],
}, VerifyTest {
    name: "LeafInRootsInvalid",
    leaf: SELF_SIGNED,
    roots: [SELF_SIGNED],
    current_time: 1471624472,
    dns_name: "notfoo.example",
    system_skip: true,
    error_callback: expect_hostname_error("certificate is valid for"),
}, VerifyTest {
    name: "X509v1Intermediate",
    leaf: X509V1_TEST_LEAF,
    intermediates: [X509V1_TEST_INTERMEDIATE],
    roots: [X509V1_TEST_ROOT],
    current_time: 1481753183,
    system_skip: true,
    error_callback: expect_not_authorized_error,
}, VerifyTest {
    name: "IgnoreCNWithSANs",
    leaf: IGNORE_CN_WITH_SAN_LEAF,
    dns_name: "foo.example.com",
    roots: [IGNORE_CN_WITH_SAN_ROOT],
    current_time: 1486684488,
    system_skip: true,
    error_callback: expect_hostname_error("certificate is not valid for any names"),
}, VerifyTest {
    name: "ExcludedNames",
    leaf: EXCLUDED_NAMES_LEAF,
    dns_name: "bender.local",
    intermediates: [EXCLUDED_NAMES_INTERMEDIATE],
    roots: [EXCLUDED_NAMES_ROOT],
    current_time: 1486684488,
    system_skip: true,
    error_callback: expect_name_constraints_error,
}, VerifyTest {
    name: "CriticalExtLeaf",
    leaf: CRITICAL_EXT_LEAF_WITH_EXT,
    intermediates: [CRITICAL_EXT_INTERMEDIATE],
    roots: [CRITICAL_EXT_ROOT],
    current_time: 1486684488,
    system_skip: true,
    error_callback: expect_unhandled_critical_extension,
}, VerifyTest {
    name: "CriticalExtIntermediate",
    leaf: CRITICAL_EXT_LEAF,
    intermediates: [CRITICAL_EXT_INTERMEDIATE_WITH_EXT],
    roots: [CRITICAL_EXT_ROOT],
    current_time: 1486684488,
    system_skip: true,
    error_callback: expect_unhandled_critical_extension,
}, VerifyTest {
    name: "ValidCN",
    leaf: VALID_CN_WITHOUT_SAN,
    dns_name: "foo.example.com",
    roots: [INVALID_CN_ROOT],
    current_time: 1540000000,
    system_skip: true,
    error_callback: expect_hostname_error("certificate relies on legacy Common Name field"),
}, VerifyTest {
    name: "AKIDNoSKID",
    leaf: LEAF_WITH_AKID,
    roots: [ROOT_WITHOUT_SKID],
    current_time: 1550000000,
    dns_name: "example",
    system_skip: true,
    expected_chains: [["Acme LLC", "Acme Co"]],
}, VerifyTest {
    leaf: LEAF_MATCHING_AKID_MATCHING_ISSUER,
    roots: [ROOT_MATCHING_SKID_MISMATCHING_SUBJECT, ROOT_MISMATCHING_SKID_MATCHING_SUBJECT],
    current_time: 1550000000,
    dns_name: "example",
    system_skip: true,
    expected_chains: [["Leaf", "Root B"]],
}]

function expect_hostname_error(msg: string) -> (&testing::T, Error) -> unit {
    return function(mutable t: &testing::T, err: Error) {
        {
            let (_, ok) = try_as<HostnameError>(err)
            if not ok {
                t.common.fatalf("error was not a HostnameError: %v", err)
            }
        }
        if not strings::contains(err.error(), msg) {
            t.common.fatalf("HostnameError did not contain %q: %v", msg, err)
        }
    }
}

function expect_expired(mutable t: &testing::T, err: Error) {
    {
        let (inval, ok) = try_as<CertificateInvalidError>(err)
        if not ok or inval.reason != EXPIRED {
            t.common.fatalf("error was not Expired: %v", err)
        }
    }
}

function expect_usage_error(mutable t: &testing::T, err: Error) {
    {
        let (inval, ok) = try_as<CertificateInvalidError>(err)
        if not ok or inval.reason != INCOMPATIBLE_USAGE {
            t.common.fatalf("error was not IncompatibleUsage: %v", err)
        }
    }
}

function expect_authority_unknown(mutable t: &testing::T, err: Error) {
    let (e, ok) = try_as<UnknownAuthorityError>(err)
    if not ok {
        t.common.fatalf("error was not UnknownAuthorityError: %v", err)
    }
    if e.cert == nil {
        t.common.fatalf("error was UnknownAuthorityError, but missing Cert: %v", err)
    }
}

function expect_hash_error(mutable t: &testing::T, err: Error) {
    if err == nil {
        t.common.fatalf("no error resulted from invalid hash")
    }
    {
        let expected = "algorithm unimplemented"
        if not strings::contains(err.error(), expected) {
            t.common.fatalf("error resulting from invalid hash didn't contain '%s', rather it was: %v", expected, err)
        }
    }
}

function expect_name_constraints_error(mutable t: &testing::T, err: Error) {
    {
        let (inval, ok) = try_as<CertificateInvalidError>(err)
        if not ok or inval.reason != CA_NOT_AUTHORIZED_FOR_THIS_NAME {
            t.common.fatalf("error was not a CANotAuthorizedForThisName: %v", err)
        }
    }
}

function expect_not_authorized_error(mutable t: &testing::T, err: Error) {
    {
        let (inval, ok) = try_as<CertificateInvalidError>(err)
        if not ok or inval.reason != NOT_AUTHORIZED_TO_SIGN {
            t.common.fatalf("error was not a NotAuthorizedToSign: %v", err)
        }
    }
}

function expect_unhandled_critical_extension(mutable t: &testing::T, err: Error) {
    {
        let (_, ok) = try_as<UnhandledCriticalExtension>(err)
        if not ok {
            t.common.fatalf("error was not an UnhandledCriticalExtension: %v", err)
        }
    }
}

function certificate_from_pem(pem_bytes: string) -> (&Certificate, Error) {
    let (block, _) = pem::decode(pem_bytes as [byte])
    if block == nil {
        return (nil, errors::new("failed to decode PEM"))
    }
    return parse_certificate(block.bytes)
}

function test_verify(mutable t: &testing::T, test: VerifyTest, use_system_roots: boolean) {
    let mutable opts = VerifyOptions {
        intermediates: new_cert_pool(),
        dns_name: test.dns_name,
        current_time: time::unix(test.current_time, 0),
        key_usages: test.key_usages,
    }
    if not use_system_roots {
        opts.roots = new_cert_pool()
        for (j, root) in test.roots {
            let ok = opts.roots.append_certs_from_pem(root as [byte])
            if not ok {
                t.common.fatalf("failed to parse root #%d", j)
            }
        }
    }
    for (j, intermediate) in test.intermediates {
        let ok = opts.intermediates.append_certs_from_pem(intermediate as [byte])
        if not ok {
            t.common.fatalf("failed to parse intermediate #%d", j)
        }
    }
    let (mutable leaf, mutable err) = certificate_from_pem(test.leaf)
    if err != nil {
        t.common.fatalf("failed to parse leaf: %v", err)
    }
    let mutable chains: [[&Certificate]] = nil
    (chains, err) = leaf.verify(opts)
    if test.error_callback == nil and err != nil {
        if runtime::GOOS == "windows" and strings::has_suffix(testenv::builder(), "-2008") and err.error() == "x509: certificate signed by unknown authority" {
            testenv::skip_flaky(t, 19564)
        }
        t.common.fatalf("unexpected error: %v", err)
    }
    if test.error_callback != nil {
        if use_system_roots and test.system_lax {
            if err == nil {
                t.common.fatalf("expected error")
            }
        } else {
            test.error_callback(t, err)
        }
    }
    let does_match = function(expected_chain: [string], chain: [&Certificate]) -> boolean {
        if chain.length() != expected_chain.length() {
            return false
        }
        for (k, cert) in chain {
            if not strings::contains(name_to_key(&cert.subject), expected_chain[k]) {
                return false
            }
        }
        return true
    }
    for expected_chain in test.expected_chains {
        let mutable match: boolean = false
        for chain in chains {
            if does_match(expected_chain, chain) {
                match = true
                break
            }
        }
        if not match {
            t.common.errorf("No match found for %v", expected_chain)
        }
    }
    for chain in chains {
        let mutable n_matched = 0
        for expected_chain in test.expected_chains {
            if does_match(expected_chain, chain) {
                n_matched += 1
            }
        }
        if (n_matched == 0 and test.system_lax == false) or n_matched > 1 {
            t.common.errorf("Got %v matches for chain %v", n_matched, chain_to_debug_string(chain))
            for expected_chain in test.expected_chains {
                if does_match(expected_chain, chain) {
                    t.common.errorf("\t matched %v", expected_chain)
                }
            }
        }
    }
}

export function test_go_verify(mutable t: &testing::T) {
    for test in verify_tests {
        t.run(test.name, function(t: &testing::T) {
            test_verify(t, test, false)
        })
    }
}

export function test_system_verify(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.common.skipf("skipping verify test using system APIs on %q", runtime::GOOS)
    }
    for test in verify_tests {
        t.run(test.name, function(mutable t: &testing::T) {
            if test.system_skip {
                t.common.skip_now()
            }
            test_verify(t, test, true)
        })
    }
}

function chain_to_debug_string(chain: [&Certificate]) -> string {
    let mutable chain_str: string = ""
    for cert in chain {
        if chain_str.length() > 0 {
            chain_str += " -> "
        }
        chain_str += name_to_key(&cert.subject)
    }
    return chain_str
}

function name_to_key(name: &pkix::Name) -> string {
    return strings::join(name.country, ",") + "/" + strings::join(name.organization, ",") + "/" + strings::join(name.organizational_unit, ",") + "/" + name.common_name
}

function generate_pem_cert_with_repeat_san(current_time: int64, count: integer, san: string) -> string {
    let mutable cert = Certificate { not_before: time::unix(current_time, 0), not_after: time::unix(current_time, 0) }
    {
        let ip = net::parse_ip(san)
        if ip != nil {
            cert.ip_addresses = slices::repeat([ip], count)
        } else {
            cert.dns_names = slices::repeat([san], count)
        }
    }
    let (mutable priv_key, mutable err) = rsa::generate_key(rand::reader, 4096)
    if err != nil {
        log::fatal(err)
    }
    let mutable cert_bytes: [byte] = nil
    (cert_bytes, err) = create_certificate(rand::reader, &cert, &cert, &priv_key.public_key, priv_key)
    if err != nil {
        log::fatal(err)
    }
    return pem::encode_to_memory(&pem::Block { type: "CERTIFICATE", bytes: cert_bytes }) as string
}

const GTS_INTERMEDIATE = "-----BEGIN CERTIFICATE-----\nMIIFljCCA36gAwIBAgINAgO8U1lrNMcY9QFQZjANBgkqhkiG9w0BAQsFADBHMQsw\nCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEU\nMBIGA1UEAxMLR1RTIFJvb3QgUjEwHhcNMjAwODEzMDAwMDQyWhcNMjcwOTMwMDAw\nMDQyWjBGMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZp\nY2VzIExMQzETMBEGA1UEAxMKR1RTIENBIDFDMzCCASIwDQYJKoZIhvcNAQEBBQAD\nggEPADCCAQoCggEBAPWI3+dijB43+DdCkH9sh9D7ZYIl/ejLa6T/belaI+KZ9hzp\nkgOZE3wJCor6QtZeViSqejOEH9Hpabu5dOxXTGZok3c3VVP+ORBNtzS7XyV3NzsX\nlOo85Z3VvMO0Q+sup0fvsEQRY9i0QYXdQTBIkxu/t/bgRQIh4JZCF8/ZK2VWNAcm\nBA2o/X3KLu/qSHw3TT8An4Pf73WELnlXXPxXbhqW//yMmqaZviXZf5YsBvcRKgKA\ngOtjGDxQSYflispfGStZloEAoPtR28p3CwvJlk/vcEnHXG0g/Zm0tOLKLnf9LdwL\ntmsTDIwZKxeWmLnwi/agJ7u2441Rj72ux5uxiZ0CAwEAAaOCAYAwggF8MA4GA1Ud\nDwEB/wQEAwIBhjAdBgNVHSUEFjAUBggrBgEFBQcDAQYIKwYBBQUHAwIwEgYDVR0T\nAQH/BAgwBgEB/wIBADAdBgNVHQ4EFgQUinR/r4XN7pXNPZzQ4kYU83E1HScwHwYD\nVR0jBBgwFoAU5K8rJnEaK0gnhS9SZizv8IkTcT4waAYIKwYBBQUHAQEEXDBaMCYG\nCCsGAQUFBzABhhpodHRwOi8vb2NzcC5wa2kuZ29vZy9ndHNyMTAwBggrBgEFBQcw\nAoYkaHR0cDovL3BraS5nb29nL3JlcG8vY2VydHMvZ3RzcjEuZGVyMDQGA1UdHwQt\nMCswKaAnoCWGI2h0dHA6Ly9jcmwucGtpLmdvb2cvZ3RzcjEvZ3RzcjEuY3JsMFcG\nA1UdIARQME4wOAYKKwYBBAHWeQIFAzAqMCgGCCsGAQUFBwIBFhxodHRwczovL3Br\naS5nb29nL3JlcG9zaXRvcnkvMAgGBmeBDAECATAIBgZngQwBAgIwDQYJKoZIhvcN\nAQELBQADggIBAIl9rCBcDDy+mqhXlRu0rvqrpXJxtDaV/d9AEQNMwkYUuxQkq/BQ\ncSLbrcRuf8/xam/IgxvYzolfh2yHuKkMo5uhYpSTld9brmYZCwKWnvy15xBpPnrL\nRklfRuFBsdeYTWU0AIAaP0+fbH9JAIFTQaSSIYKCGvGjRFsqUBITTcFTNvNCCK9U\n+o53UxtkOCcXCb1YyRt8OS1b887U7ZfbFAO/CVMkH8IMBHmYJvJh8VNS/UKMG2Yr\nPxWhu//2m+OBmgEGcYk1KCTd4b3rGS3hSMs9WYNRtHTGnXzGsYZbr8w0xNPM1IER\nlQCh9BIiAfq0g3GvjLeMcySsN1PCAJA/Ef5c7TaUEDu9Ka7ixzpiO2xj2YC/WXGs\nYye5TBeg2vZzFb8q3o/zpWwygTMD0IZRcZk0upONXbVRWPeyk+gB9lm+cZv9TSjO\nz23HFtz30dZGm6fKa+l3D/2gthsjgx0QGtkJAITgRNOidSOzNIb2ILCkXhAd4FJG\nAJ2xDx8hcFH1mt0G/FX0Kw4zd8NLQsLxdxP8c4CU6x+7Nz/OAipmsHMdMqUybDKw\njuDEI/9bfU1lcKwrmz3O2+BtjjKAvpafkmO8l7tdufThcV4q5O8DIrGKZTqPwJNl\n1IXNDw9bg1kWRxYtnCQ6yICmJhSFm/Y3m6xv+cXDBlHz4n/FsRC6UfTd\n-----END CERTIFICATE-----"

const GTS_ROOT = "-----BEGIN CERTIFICATE-----\nMIIFVzCCAz+gAwIBAgINAgPlk28xsBNJiGuiFzANBgkqhkiG9w0BAQwFADBHMQsw\nCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEU\nMBIGA1UEAxMLR1RTIFJvb3QgUjEwHhcNMTYwNjIyMDAwMDAwWhcNMzYwNjIyMDAw\nMDAwWjBHMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZp\nY2VzIExMQzEUMBIGA1UEAxMLR1RTIFJvb3QgUjEwggIiMA0GCSqGSIb3DQEBAQUA\nA4ICDwAwggIKAoICAQC2EQKLHuOhd5s73L+UPreVp0A8of2C+X0yBoJx9vaMf/vo\n27xqLpeXo4xL+Sv2sfnOhB2x+cWX3u+58qPpvBKJXqeqUqv4IyfLpLGcY9vXmX7w\nCl7raKb0xlpHDU0QM+NOsROjyBhsS+z8CZDfnWQpJSMHobTSPS5g4M/SCYe7zUjw\nTcLCeoiKu7rPWRnWr4+wB7CeMfGCwcDfLqZtbBkOtdh+JhpFAz2weaSUKK0Pfybl\nqAj+lug8aJRT7oM6iCsVlgmy4HqMLnXWnOunVmSPlk9orj2XwoSPwLxAwAtcvfaH\nszVsrBhQf4TgTM2S0yDpM7xSma8ytSmzJSq0SPly4cpk9+aCEI3oncKKiPo4Zor8\nY/kB+Xj9e1x3+naH+uzfsQ55lVe0vSbv1gHR6xYKu44LtcXFilWr06zqkUspzBmk\nMiVOKvFlRNACzqrOSbTqn3yDsEB750Orp2yjj32JgfpMpf/VjsPOS+C12LOORc92\nwO1AK/1TD7Cn1TsNsYqiA94xrcx36m97PtbfkSIS5r762DL8EGMUUXLeXdYWk70p\naDPvOmbsB4om3xPXV2V4J95eSRQAogB/mqghtqmxlbCluQ0WEdrHbEg8QOB+DVrN\nVjzRlwW5y0vtOUucxD/SVRNuJLDWcfr0wbrM7Rv1/oFB2ACYPTrIrnqYNxgFlQID\nAQABo0IwQDAOBgNVHQ8BAf8EBAMCAYYwDwYDVR0TAQH/BAUwAwEB/zAdBgNVHQ4E\nFgQU5K8rJnEaK0gnhS9SZizv8IkTcT4wDQYJKoZIhvcNAQEMBQADggIBAJ+qQibb\nC5u+/x6Wki4+omVKapi6Ist9wTrYggoGxval3sBOh2Z5ofmmWJyq+bXmYOfg6LEe\nQkEzCzc9zolwFcq1JKjPa7XSQCGYzyI0zzvFIoTgxQ6KfF2I5DUkzps+GlQebtuy\nh6f88/qBVRRiClmpIgUxPoLW7ttXNLwzldMXG+gnoot7TiYaelpkttGsN/H9oPM4\n7HLwEXWdyzRSjeZ2axfG34arJ45JK3VmgRAhpuo+9K4l/3wV3s6MJT/KYnAK9y8J\nZgfIPxz88NtFMN9iiMG1D53Dn0reWVlHxYciNuaCp+0KueIHoI17eko8cdLiA6Ef\nMgfdG+RCzgwARWGAtQsgWSl4vflVy2PFPEz0tv/bal8xa5meLMFrUKTX5hgUvYU/\nZ6tGn6D/Qqc6f1zLXbBwHSs09dR2CQzreExZBfMzQsNhFRAbd03OIozUhfJFfbdT\n6u9AWpQKXCBfTkBdYiJ23//OYb2MI3jSNwLgjt7RETeJ9r/tSQdirpLsQBqvFAnZ\n0E6yove+7u7Y/9waLd64NnHi/Hm3lCXRSHNboTXns5lndcEZOitHTtNCjv0xyBZm\n2tIMPNuzjsmhDYAPexZ3FL//2wmUspO8IFgV6dtxQ/PeEMMA3KgqlbbC1j+Qa3bb\nbP6MvPJwNQzcmRk13NfIRmPVNnGuV/u3gm3c\n-----END CERTIFICATE-----"

const GOOGLE_LEAF = "-----BEGIN CERTIFICATE-----\nMIIFUjCCBDqgAwIBAgIQERmRWTzVoz0SMeozw2RM3DANBgkqhkiG9w0BAQsFADBG\nMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExM\nQzETMBEGA1UEAxMKR1RTIENBIDFDMzAeFw0yMzAxMDIwODE5MTlaFw0yMzAzMjcw\nODE5MThaMBkxFzAVBgNVBAMTDnd3dy5nb29nbGUuY29tMIIBIjANBgkqhkiG9w0B\nAQEFAAOCAQ8AMIIBCgKCAQEAq30odrKMT54TJikMKL8S+lwoCMT5geP0u9pWjk6a\nwdB6i3kO+UE4ijCAmhbcZKeKaLnGJ38weZNwB1ayabCYyX7hDiC/nRcZU49LX5+o\n55kDVaNn14YKkg2kCeX25HDxSwaOsNAIXKPTqiQL5LPvc4Twhl8HY51hhNWQrTEr\nN775eYbixEULvyVLq5BLbCOpPo8n0/MTjQ32ku1jQq3GIYMJC/Rf2VW5doF6t9zs\nKleflAN8OdKp0ME9OHg0T1P3yyb67T7n0SpisHbeG06AmQcKJF9g/9VPJtRf4l1Q\nWRPDC+6JUqzXCxAGmIRGZ7TNMxPMBW/7DRX6w8oLKVNb0wIDAQABo4ICZzCCAmMw\nDgYDVR0PAQH/BAQDAgWgMBMGA1UdJQQMMAoGCCsGAQUFBwMBMAwGA1UdEwEB/wQC\nMAAwHQYDVR0OBBYEFBnboj3lf9+Xat4oEgo6ZtIMr8ZuMB8GA1UdIwQYMBaAFIp0\nf6+Fze6VzT2c0OJGFPNxNR0nMGoGCCsGAQUFBwEBBF4wXDAnBggrBgEFBQcwAYYb\naHR0cDovL29jc3AucGtpLmdvb2cvZ3RzMWMzMDEGCCsGAQUFBzAChiVodHRwOi8v\ncGtpLmdvb2cvcmVwby9jZXJ0cy9ndHMxYzMuZGVyMBkGA1UdEQQSMBCCDnd3dy5n\nb29nbGUuY29tMCEGA1UdIAQaMBgwCAYGZ4EMAQIBMAwGCisGAQQB1nkCBQMwPAYD\nVR0fBDUwMzAxoC+gLYYraHR0cDovL2NybHMucGtpLmdvb2cvZ3RzMWMzL1FPdkow\nTjFzVDJBLmNybDCCAQQGCisGAQQB1nkCBAIEgfUEgfIA8AB2AHoyjFTYty22IOo4\n4FIe6YQWcDIThU070ivBOlejUutSAAABhXHHOiUAAAQDAEcwRQIgBUkikUIXdo+S\n3T8PP0/cvokhUlumRE3GRWGL4WRMLpcCIQDY+bwK384mZxyXGZ5lwNRTAPNzT8Fx\n1+//nbaGK3BQMAB2AOg+0No+9QY1MudXKLyJa8kD08vREWvs62nhd31tBr1uAAAB\nhXHHOfQAAAQDAEcwRQIgLoVydNfMFKV9IoZR+M0UuJ2zOqbxIRum7Sn9RMPOBGMC\nIQD1/BgzCSDTvYvco6kpB6ifKSbg5gcb5KTnYxQYwRW14TANBgkqhkiG9w0BAQsF\nAAOCAQEA2bQQu30e3OFu0bmvQHmcqYvXBu6tF6e5b5b+hj4O+Rn7BXTTmaYX3M6p\nMsfRH4YVJJMB/dc3PROR2VtnKFC6gAZX+RKM6nXnZhIlOdmQnonS1ecOL19PliUd\nVXbwKjXqAO0Ljd9y9oXaXnyPyHmUJNI5YXAcxE+XXiOZhcZuMYyWmoEKJQ/XlSga\nzWfTn1IcKhA3IC7A1n/5bkkWD1Xi1mdWFQ6DQDMp//667zz7pKOgFMlB93aPDjvI\nc78zEqNswn6xGKXpWF5xVwdFcsx9HKhJ6UAi2bQ/KQ1yb7LPUOR6wXXWrG1cLnNP\ni8eNLnKL9PXQ+5SwJFCzfEhcIZuhzg==\n-----END CERTIFICATE-----"

// GOOGLE_LEAF_WITH_INVALID_HASH is the same as googleLeaf, but the signature
// algorithm in the certificate contains a nonsense OID.
const GOOGLE_LEAF_WITH_INVALID_HASH = "-----BEGIN CERTIFICATE-----\nMIIFUjCCBDqgAwIBAgIQERmRWTzVoz0SMeozw2RM3DANBgkqhkiG9w0BAQ4FADBG\nMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExM\nQzETMBEGA1UEAxMKR1RTIENBIDFDMzAeFw0yMzAxMDIwODE5MTlaFw0yMzAzMjcw\nODE5MThaMBkxFzAVBgNVBAMTDnd3dy5nb29nbGUuY29tMIIBIjANBgkqhkiG9w0B\nAQEFAAOCAQ8AMIIBCgKCAQEAq30odrKMT54TJikMKL8S+lwoCMT5geP0u9pWjk6a\nwdB6i3kO+UE4ijCAmhbcZKeKaLnGJ38weZNwB1ayabCYyX7hDiC/nRcZU49LX5+o\n55kDVaNn14YKkg2kCeX25HDxSwaOsNAIXKPTqiQL5LPvc4Twhl8HY51hhNWQrTEr\nN775eYbixEULvyVLq5BLbCOpPo8n0/MTjQ32ku1jQq3GIYMJC/Rf2VW5doF6t9zs\nKleflAN8OdKp0ME9OHg0T1P3yyb67T7n0SpisHbeG06AmQcKJF9g/9VPJtRf4l1Q\nWRPDC+6JUqzXCxAGmIRGZ7TNMxPMBW/7DRX6w8oLKVNb0wIDAQABo4ICZzCCAmMw\nDgYDVR0PAQH/BAQDAgWgMBMGA1UdJQQMMAoGCCsGAQUFBwMBMAwGA1UdEwEB/wQC\nMAAwHQYDVR0OBBYEFBnboj3lf9+Xat4oEgo6ZtIMr8ZuMB8GA1UdIwQYMBaAFIp0\nf6+Fze6VzT2c0OJGFPNxNR0nMGoGCCsGAQUFBwEBBF4wXDAnBggrBgEFBQcwAYYb\naHR0cDovL29jc3AucGtpLmdvb2cvZ3RzMWMzMDEGCCsGAQUFBzAChiVodHRwOi8v\ncGtpLmdvb2cvcmVwby9jZXJ0cy9ndHMxYzMuZGVyMBkGA1UdEQQSMBCCDnd3dy5n\nb29nbGUuY29tMCEGA1UdIAQaMBgwCAYGZ4EMAQIBMAwGCisGAQQB1nkCBQMwPAYD\nVR0fBDUwMzAxoC+gLYYraHR0cDovL2NybHMucGtpLmdvb2cvZ3RzMWMzL1FPdkow\nTjFzVDJBLmNybDCCAQQGCisGAQQB1nkCBAIEgfUEgfIA8AB2AHoyjFTYty22IOo4\n4FIe6YQWcDIThU070ivBOlejUutSAAABhXHHOiUAAAQDAEcwRQIgBUkikUIXdo+S\n3T8PP0/cvokhUlumRE3GRWGL4WRMLpcCIQDY+bwK384mZxyXGZ5lwNRTAPNzT8Fx\n1+//nbaGK3BQMAB2AOg+0No+9QY1MudXKLyJa8kD08vREWvs62nhd31tBr1uAAAB\nhXHHOfQAAAQDAEcwRQIgLoVydNfMFKV9IoZR+M0UuJ2zOqbxIRum7Sn9RMPOBGMC\nIQD1/BgzCSDTvYvco6kpB6ifKSbg5gcb5KTnYxQYwRW14TANBgkqhkiG9w0BAQ4F\nAAOCAQEA2bQQu30e3OFu0bmvQHmcqYvXBu6tF6e5b5b+hj4O+Rn7BXTTmaYX3M6p\nMsfRH4YVJJMB/dc3PROR2VtnKFC6gAZX+RKM6nXnZhIlOdmQnonS1ecOL19PliUd\nVXbwKjXqAO0Ljd9y9oXaXnyPyHmUJNI5YXAcxE+XXiOZhcZuMYyWmoEKJQ/XlSga\nzWfTn1IcKhA3IC7A1n/5bkkWD1Xi1mdWFQ6DQDMp//667zz7pKOgFMlB93aPDjvI\nc78zEqNswn6xGKXpWF5xVwdFcsx9HKhJ6UAi2bQ/KQ1yb7LPUOR6wXXWrG1cLnNP\ni8eNLnKL9PXQ+5SwJFCzfEhcIZuhzg==\n-----END CERTIFICATE-----"

const SMIME_LEAF = "-----BEGIN CERTIFICATE-----\nMIIIPDCCBiSgAwIBAgIQaMDxFS0pOMxZZeOBxoTJtjANBgkqhkiG9w0BAQsFADCB\nnTELMAkGA1UEBhMCRVMxFDASBgNVBAoMC0laRU5QRSBTLkEuMTowOAYDVQQLDDFB\nWlogWml1cnRhZ2lyaSBwdWJsaWtvYSAtIENlcnRpZmljYWRvIHB1YmxpY28gU0NB\nMTwwOgYDVQQDDDNFQUVrbyBIZXJyaSBBZG1pbmlzdHJhemlvZW4gQ0EgLSBDQSBB\nQVBQIFZhc2NhcyAoMikwHhcNMTcwNzEyMDg1MzIxWhcNMjEwNzEyMDg1MzIxWjCC\nAQwxDzANBgNVBAoMBklaRU5QRTE4MDYGA1UECwwvWml1cnRhZ2lyaSBrb3Jwb3Jh\ndGlib2EtQ2VydGlmaWNhZG8gY29ycG9yYXRpdm8xQzBBBgNVBAsMOkNvbmRpY2lv\nbmVzIGRlIHVzbyBlbiB3d3cuaXplbnBlLmNvbSBub2xhIGVyYWJpbGkgamFraXRl\na28xFzAVBgNVBC4TDi1kbmkgOTk5OTk5ODlaMSQwIgYDVQQDDBtDT1JQT1JBVElW\nTyBGSUNUSUNJTyBBQ1RJVk8xFDASBgNVBCoMC0NPUlBPUkFUSVZPMREwDwYDVQQE\nDAhGSUNUSUNJTzESMBAGA1UEBRMJOTk5OTk5ODlaMIIBIjANBgkqhkiG9w0BAQEF\nAAOCAQ8AMIIBCgKCAQEAwVOMwUDfBtsH0XuxYnb+v/L774jMH8valX7RPH8cl2Lb\nSiqSo0RchW2RGA2d1yuYHlpChC9jGmt0X/g66/E/+q2hUJlfJtqVDJFwtFYV4u2S\nyzA3J36V4PRkPQrKxAsbzZriFXAF10XgiHQz9aVeMMJ9GBhmh9+DK8Tm4cMF6i8l\n+AuC35KdngPF1x0ealTYrYZplpEJFO7CiW42aLi6vQkDR2R7nmZA4AT69teqBWsK\n0DZ93/f0G/3+vnWwNTBF0lB6dIXoaz8OMSyHLqGnmmAtMrzbjAr/O/WWgbB/BqhR\nqjJQ7Ui16cuDldXaWQ/rkMzsxmsAox0UF+zdQNvXUQIDAQABo4IDBDCCAwAwgccG\nA1UdEgSBvzCBvIYVaHR0cDovL3d3dy5pemVucGUuY29tgQ9pbmZvQGl6ZW5wZS5j\nb22kgZEwgY4xRzBFBgNVBAoMPklaRU5QRSBTLkEuIC0gQ0lGIEEwMTMzNzI2MC1S\nTWVyYy5WaXRvcmlhLUdhc3RlaXogVDEwNTUgRjYyIFM4MUMwQQYDVQQJDDpBdmRh\nIGRlbCBNZWRpdGVycmFuZW8gRXRvcmJpZGVhIDE0IC0gMDEwMTAgVml0b3JpYS1H\nYXN0ZWl6MB4GA1UdEQQXMBWBE2ZpY3RpY2lvQGl6ZW5wZS5ldXMwDgYDVR0PAQH/\nBAQDAgXgMCkGA1UdJQQiMCAGCCsGAQUFBwMCBggrBgEFBQcDBAYKKwYBBAGCNxQC\nAjAdBgNVHQ4EFgQUyeoOD4cgcljKY0JvrNuX2waFQLAwHwYDVR0jBBgwFoAUwKlK\n90clh/+8taaJzoLSRqiJ66MwggEnBgNVHSAEggEeMIIBGjCCARYGCisGAQQB8zkB\nAQEwggEGMDMGCCsGAQUFBwIBFidodHRwOi8vd3d3Lml6ZW5wZS5jb20vcnBhc2Nh\nY29ycG9yYXRpdm8wgc4GCCsGAQUFBwICMIHBGoG+Wml1cnRhZ2lyaWEgRXVza2Fs\nIEF1dG9ub21pYSBFcmtpZGVnb2tvIHNla3RvcmUgcHVibGlrb2tvIGVyYWt1bmRl\nZW4gYmFybmUtc2FyZWV0YW4gYmFrYXJyaWsgZXJhYmlsIGRhaXRla2UuIFVzbyBy\nZXN0cmluZ2lkbyBhbCBhbWJpdG8gZGUgcmVkZXMgaW50ZXJuYXMgZGUgRW50aWRh\nZGVzIGRlbCBTZWN0b3IgUHVibGljbyBWYXNjbzAyBggrBgEFBQcBAQQmMCQwIgYI\nKwYBBQUHMAGGFmh0dHA6Ly9vY3NwLml6ZW5wZS5jb20wOgYDVR0fBDMwMTAvoC2g\nK4YpaHR0cDovL2NybC5pemVucGUuY29tL2NnaS1iaW4vY3JsaW50ZXJuYTIwDQYJ\nKoZIhvcNAQELBQADggIBAIy5PQ+UZlCRq6ig43vpHwlwuD9daAYeejV0Q+ZbgWAE\nGtO0kT/ytw95ZEJMNiMw3fYfPRlh27ThqiT0VDXZJDlzmn7JZd6QFcdXkCsiuv4+\nZoXAg/QwnA3SGUUO9aVaXyuOIIuvOfb9MzoGp9xk23SMV3eiLAaLMLqwB5DTfBdt\nBGI7L1MnGJBv8RfP/TL67aJ5bgq2ri4S8vGHtXSjcZ0+rCEOLJtmDNMnTZxancg3\n/H5edeNd+n6Z48LO+JHRxQufbC4mVNxVLMIP9EkGUejlq4E4w6zb5NwCQczJbSWL\ni31rk2orsNsDlyaLGsWZp3JSNX6RmodU4KAUPor4jUJuUhrrm3Spb73gKlV/gcIw\nbCE7mML1Kss3x1ySaXsis6SZtLpGWKkW2iguPWPs0ydV6RPhmsCxieMwPPIJ87vS\n5IejfgyBae7RSuAIHyNFy4uI5xwvwUFf6OZ7az8qtW7ImFOgng3Ds+W9k1S2CNTx\nd0cnKTfA6IpjGo8EeHcxnIXT8NPImWaRj0qqonvYady7ci6U4m3lkNSdXNn1afgw\nmYust+gxVtOZs1gk2MUCgJ1V1X+g7r/Cg7viIn6TLkLrpS1kS1hvMqkl9M+7XqPo\nQd95nJKOkusQpy99X4dF/lfbYAQnnjnqh3DLD2gvYObXFaAYFaiBKTiMTV2X72F+\n-----END CERTIFICATE-----"

const SMIME_INTERMEDIATE = "-----BEGIN CERTIFICATE-----\nMIIHNzCCBSGgAwIBAgIQJMXIqlZvjuhMvqcFXOFkpDALBgkqhkiG9w0BAQswODEL\nMAkGA1UEBhMCRVMxFDASBgNVBAoMC0laRU5QRSBTLkEuMRMwEQYDVQQDDApJemVu\ncGUuY29tMB4XDTEwMTAyMDA4MjMzM1oXDTM3MTIxMjIzMDAwMFowgZ0xCzAJBgNV\nBAYTAkVTMRQwEgYDVQQKDAtJWkVOUEUgUy5BLjE6MDgGA1UECwwxQVpaIFppdXJ0\nYWdpcmkgcHVibGlrb2EgLSBDZXJ0aWZpY2FkbyBwdWJsaWNvIFNDQTE8MDoGA1UE\nAwwzRUFFa28gSGVycmkgQWRtaW5pc3RyYXppb2VuIENBIC0gQ0EgQUFQUCBWYXNj\nYXMgKDIpMIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAoIM7nEdI0N1h\nrR5T4xuV/usKDoMIasaiKvfLhbwxaNtTt+a7W/6wV5bv3svQFIy3sUXjjdzV1nG2\nTo2wo/YSPQiOt8exWvOapvL21ogiof+kelWnXFjWaKJI/vThHYLgIYEMj/y4HdtU\nojI646rZwqsb4YGAopwgmkDfUh5jOhV2IcYE3TgJAYWVkj6jku9PLaIsHiarAHjD\nPY8dig8a4SRv0gm5Yk7FXLmW1d14oxQBDeHZ7zOEXfpafxdEDO2SNaRJjpkh8XRr\nPGqkg2y1Q3gT6b4537jz+StyDIJ3omylmlJsGCwqT7p8mEqjGJ5kC5I2VnjXKuNn\nsoShc72khWZVUJiJo5SGuAkNE2ZXqltBVm5Jv6QweQKsX6bkcMc4IZok4a+hx8FM\n8IBpGf/I94pU6HzGXqCyc1d46drJgDY9mXa+6YDAJFl3xeXOOW2iGCfwXqhiCrKL\nMYvyMZzqF3QH5q4nb3ZnehYvraeMFXJXDn+Utqp8vd2r7ShfQJz01KtM4hgKdgSg\njtW+shkVVN5ng/fPN85ovfAH2BHXFfHmQn4zKsYnLitpwYM/7S1HxlT61cdQ7Nnk\n3LZTYEgAoOmEmdheklT40WAYakksXGM5VrzG7x9S7s1Tm+Vb5LSThdHC8bxxwyTb\nKsDRDNJ84N9fPDO6qHnzaL2upQ43PycCAwEAAaOCAdkwggHVMIHHBgNVHREEgb8w\ngbyGFWh0dHA6Ly93d3cuaXplbnBlLmNvbYEPaW5mb0BpemVucGUuY29tpIGRMIGO\nMUcwRQYDVQQKDD5JWkVOUEUgUy5BLiAtIENJRiBBMDEzMzcyNjAtUk1lcmMuVml0\nb3JpYS1HYXN0ZWl6IFQxMDU1IEY2MiBTODFDMEEGA1UECQw6QXZkYSBkZWwgTWVk\naXRlcnJhbmVvIEV0b3JiaWRlYSAxNCAtIDAxMDEwIFZpdG9yaWEtR2FzdGVpejAP\nBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIBBjAdBgNVHQ4EFgQUwKlK90cl\nh/+8taaJzoLSRqiJ66MwHwYDVR0jBBgwFoAUHRxlDqjyJXu0kc/ksbHmvVV0bAUw\nOgYDVR0gBDMwMTAvBgRVHSAAMCcwJQYIKwYBBQUHAgEWGWh0dHA6Ly93d3cuaXpl\nbnBlLmNvbS9jcHMwNwYIKwYBBQUHAQEEKzApMCcGCCsGAQUFBzABhhtodHRwOi8v\nb2NzcC5pemVucGUuY29tOjgwOTQwMwYDVR0fBCwwKjAooCagJIYiaHR0cDovL2Ny\nbC5pemVucGUuY29tL2NnaS1iaW4vYXJsMjALBgkqhkiG9w0BAQsDggIBAMbjc3HM\n3DG9ubWPkzsF0QsktukpujbTTcGk4h20G7SPRy1DiiTxrRzdAMWGjZioOP3/fKCS\nM539qH0M+gsySNie+iKlbSZJUyE635T1tKw+G7bDUapjlH1xyv55NC5I6wCXGC6E\n3TEP5B/E7dZD0s9E4lS511ubVZivFgOzMYo1DO96diny/N/V1enaTCpRl1qH1OyL\nxUYTijV4ph2gL6exwuG7pxfRcVNHYlrRaXWfTz3F6NBKyULxrI3P/y6JAtN1GqT4\nVF/+vMygx22n0DufGepBwTQz6/rr1ulSZ+eMnuJiTXgh/BzQnkUsXTb8mHII25iR\n0oYF2qAsk6ecWbLiDpkHKIDHmML21MZE13MS8NSvTHoqJO4LyAmDe6SaeNHtrPlK\nb6mzE1BN2ug+ZaX8wLA5IMPFaf0jKhb/Cxu8INsxjt00brsErCc9ip1VNaH0M4bi\n1tGxfiew2436FaeyUxW7Pl6G5GgkNbuUc7QIoRy06DdU/U38BxW3uyJMY60zwHvS\nFlKAn0OvYp4niKhAJwaBVN3kowmJuOU5Rid+TUnfyxbJ9cttSgzaF3hP/N4zgMEM\n5tikXUskeckt8LUK96EH0QyssavAMECUEb/xrupyRdYWwjQGvNLq6T5+fViDGyOw\nk+lzD44wofy8paAy9uC9Owae0zMEzhcsyRm7\n-----END CERTIFICATE-----"

const SMIME_ROOT = "-----BEGIN CERTIFICATE-----\nMIIF8TCCA9mgAwIBAgIQALC3WhZIX7/hy/WL1xnmfTANBgkqhkiG9w0BAQsFADA4\nMQswCQYDVQQGEwJFUzEUMBIGA1UECgwLSVpFTlBFIFMuQS4xEzARBgNVBAMMCkl6\nZW5wZS5jb20wHhcNMDcxMjEzMTMwODI4WhcNMzcxMjEzMDgyNzI1WjA4MQswCQYD\nVQQGEwJFUzEUMBIGA1UECgwLSVpFTlBFIFMuQS4xEzARBgNVBAMMCkl6ZW5wZS5j\nb20wggIiMA0GCSqGSIb3DQEBAQUAA4ICDwAwggIKAoICAQDJ03rKDx6sp4boFmVq\nscIbRTJxldn+EFvMr+eleQGPicPK8lVx93e+d5TzcqQsRNiekpsUOqHnJJAKClaO\nxdgmlOHZSOEtPtoKct2jmRXagaKH9HtuJneJWK3W6wyyQXpzbm3benhB6QiIEn6H\nLmYRY2xU+zydcsC8Lv/Ct90NduM61/e0aL6i9eOBbsFGb12N4E3GVFWJGjMxCrFX\nuaOKmMPsOzTFlUFpfnXCPCDFYbpRR6AgkJOhkEvzTnyFRVSa0QUmQbC1TR0zvsQD\nyCV8wXDbO/QJLVQnSKwv4cSsPsjLkkxTOTcj7NMB+eAJRE1NZMDhDVqHIrytG6P+\nJrUV86f8hBnp7KGItERphIPzidF0BqnMC9bC3ieFUCbKF7jJeodWLBoBHmy+E60Q\nrLUk9TiRodZL2vG70t5HtfG8gfZZa88ZU+mNFctKy6lvROUbQc/hhqfK0GqfvEyN\nBjNaooXlkDWgYlwWTvDjovoDGrQscbNYLN57C9saD+veIR8GdwYDsMnvmfzAuU8L\nhij+0rnq49qlw0dpEuDb8PYZi+17cNcC1u2HGCgsBCRMd+RIihrGO5rUD8r6ddIB\nQFqNeb+Lz0vPqhbBleStTIo+F5HUsWLlguWABKQDfo2/2n+iD5dPDNMN+9fR5XJ+\nHMh3/1uaD7euBUbl8agW7EekFwIDAQABo4H2MIHzMIGwBgNVHREEgagwgaWBD2lu\nZm9AaXplbnBlLmNvbaSBkTCBjjFHMEUGA1UECgw+SVpFTlBFIFMuQS4gLSBDSUYg\nQTAxMzM3MjYwLVJNZXJjLlZpdG9yaWEtR2FzdGVpeiBUMTA1NSBGNjIgUzgxQzBB\nBgNVBAkMOkF2ZGEgZGVsIE1lZGl0ZXJyYW5lbyBFdG9yYmlkZWEgMTQgLSAwMTAx\nMCBWaXRvcmlhLUdhc3RlaXowDwYDVR0TAQH/BAUwAwEB/zAOBgNVHQ8BAf8EBAMC\nAQYwHQYDVR0OBBYEFB0cZQ6o8iV7tJHP5LGx5r1VdGwFMA0GCSqGSIb3DQEBCwUA\nA4ICAQB4pgwWSp9MiDrAyw6lFn2fuUhfGI8NYjb2zRlrrKvV9pF9rnHzP7MOeIWb\nlaQnIUdCSnxIOvVFfLMMjlF4rJUT3sb9fbgakEyrkgPH7UIBzg/YsfqikuFgba56\nawmqxinuaElnMIAkejEWOVt+8Rwu3WwJrfIxwYJOubv5vr8qhT/AQKM6WfxZSzwo\nJNu0FXWuDYi6LnPAvViH5ULy617uHjAimcs30cQhbIHsvm0m5hzkQiCeR7Csg1lw\nLDXWrzY0tM07+DKo7+N4ifuNRSzanLh+QBxh5z6ikixL8s36mLYp//Pye6kfLqCT\nVyvehQP5aTfLnnhqBbTFMXiJ7HqnheG5ezzevh55hM6fcA5ZwjUukCox2eRFekGk\nLhObNA5me0mrZJfQRsN5nXJQY6aYWwa9SG3YOYNw6DXwBdGqvOPbyALqfP2C2sJb\nUjWumDqtujWTI6cfSN01RpiyEGjkpTHCClguGYEQyVB1/OpaFs4R1+7vUIgtYf8/\nQnMFlEPVjjxOAToZpR9GTnfQXeWBIiGH/pR9hNiTrdZoQ0iy2+tzJOeRf1SktoA+\nnaM8THLCV8Sg1Mw4J87VBp6iSNnpn86CcDaTmjvfliHjWbcM2pE38P1ZWrOZyGls\nQyYBNWNgVYkDOnXYukrZVP/u3oDYLdE41V4tC5h9Pmzb/CaIxw==\n-----END CERTIFICATE-----"

let name_constraints_leaf = "-----BEGIN CERTIFICATE-----\nMIIG+jCCBOKgAwIBAgIQWj9gbtPPkZs65N6TKyutRjANBgkqhkiG9w0BAQsFADCB\nyzELMAkGA1UEBhMCVVMxETAPBgNVBAgTCFZpcmdpbmlhMRMwEQYDVQQHEwpCbGFj\na3NidXJnMSMwIQYDVQQLExpHbG9iYWwgUXVhbGlmaWVkIFNlcnZlciBDQTE8MDoG\nA1UEChMzVmlyZ2luaWEgUG9seXRlY2huaWMgSW5zdGl0dXRlIGFuZCBTdGF0ZSBV\nbml2ZXJzaXR5MTEwLwYDVQQDEyhWaXJnaW5pYSBUZWNoIEdsb2JhbCBRdWFsaWZp\nZWQgU2VydmVyIENBMB4XDTE4MDQyNjE5NDU1M1oXDTE5MTIxMDAwMDAwMFowgZAx\nCzAJBgNVBAYTAlVTMREwDwYDVQQIEwhWaXJnaW5pYTETMBEGA1UEBxMKQmxhY2tz\nYnVyZzE8MDoGA1UEChMzVmlyZ2luaWEgUG9seXRlY2huaWMgSW5zdGl0dXRlIGFu\nZCBTdGF0ZSBVbml2ZXJzaXR5MRswGQYDVQQDExJ1ZGN0ZXN0LmFkcy52dC5lZHUw\nggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQCcoVBeV3AzdSGMzRWH0tuM\nVluEj+sq4r9PuLDBAdgjjHi4ED8npT2/fgOalswInXspRvFS+pkEwTrmeZ7HPzRJ\nHUE5YlX5Nc6WI8ZXPVg5E6GyoMy6gNlALwqsIvDCvqxBMc39oG6yOuGmQXdF6s0N\nBJMrXc4aPz60s4QMWNO2OHL0pmnZqE1TxYRBHUY/dk3cfsIepIDDuSxRsNE/P/MI\npxm/uVOyiLEnPmOMsL430SZ7nC8PxUMqya9ok6Zaf7k54g7JJXDjE96VMCjMszIv\nUd9qe1PbokTOxlG/4QW7Qm0dPbiJhTUuoBzVAxzlOOkSFdXqSYKjC9tFcbr8y+pT\nAgMBAAGjggIRMIICDTCBtgYIKwYBBQUHAQEEgakwgaYwXwYIKwYBBQUHMAKGU2h0\ndHA6Ly93d3cucGtpLnZ0LmVkdS9nbG9iYWxxdWFsaWZpZWRzZXJ2ZXIvY2FjZXJ0\nL2dsb2JhbHF1YWxpZmllZHNlcnZlcl9zaGEyNTYuY3J0MEMGCCsGAQUFBzABhjdo\ndHRwOi8vdnRjYS5wa2kudnQuZWR1OjgwODAvZWpiY2EvcHVibGljd2ViL3N0YXR1\ncy9vY3NwMB0GA1UdDgQWBBSzDLXee0wbgXpVQxvBQCophQDZbTAMBgNVHRMBAf8E\nAjAAMB8GA1UdIwQYMBaAFLxiYCfV4zVIF+lLq0Vq0Miod3GMMGoGA1UdIARjMGEw\nDgYMKwYBBAG0aAUCAgIBMA4GDCsGAQQBtGgFAgIBATA/BgwrBgEEAbRoBQICAwEw\nLzAtBggrBgEFBQcCARYhaHR0cDovL3d3dy5wa2kudnQuZWR1L2dsb2JhbC9jcHMv\nMEoGA1UdHwRDMEEwP6A9oDuGOWh0dHA6Ly93d3cucGtpLnZ0LmVkdS9nbG9iYWxx\ndWFsaWZpZWRzZXJ2ZXIvY3JsL2NhY3JsLmNybDAOBgNVHQ8BAf8EBAMCBeAwHQYD\nVR0lBBYwFAYIKwYBBQUHAwIGCCsGAQUFBwMBMB0GA1UdEQQWMBSCEnVkY3Rlc3Qu\nYWRzLnZ0LmVkdTANBgkqhkiG9w0BAQsFAAOCAgEAD79kuyZbwQJCSBOVq9lA0lj4\njuHM7RMBfp2GuWvhk5F90OMKQCNdITva3oq4uQzt013TtwposYXq/d0Jobk6RHxj\nOJzRZVvEPsXLvKm8oLhz7/qgI8gcVeJFR9WgdNhjN1upn++EnABHUdDR77fgixuH\nFFwNC0WSZ6G0+WgYV7MKD4jYWh1DXEaJtQCN763IaWGxgvQaLUwS423xgwsx+8rw\nhCRYns5u8myTbUlEu2b+GYimiogtDFMT01A7y88vKl9g+3bx42dJHQNNmSzmYPfs\nIljtQbVwJIyNL/rwjoz7BTk8e9WY0qUK7ZYh+oGK8kla8yfPKtkvOJV29KdFKzTm\n42kNm6cH+U5gGwEEg+Xj66Q2yFH5J9kAoBazTepgQ/13wwTY0mU9PtKVBtMH5Y/u\nMoNVZz6p7vWWRrY5qSXIaW9qyF3bZnmPEHHYTplWsyAyh8blGlqPnpayDflPiQF/\n9y37kax5yhT0zPZW1ZwIZ5hDTO7pu5i83bYh3pzhvJNHtv74Nn/SX1dTZrWBi/HG\nOSWK3CLz8qAEBe72XGoBjBzuk9VQxg6k52qjxCyYf7CBSQpTZhsNMf0gzu+JNATc\nb+XaOqJT6uI/RfqAJVe16ZeXZIFZgQlzIwRS9vobq9fqTIpH/QxqgXROGqAlbBVp\n/ByH6FEe6+oH1UCklhg=\n-----END CERTIFICATE-----"

let name_constraints_intermediate1 = "-----BEGIN CERTIFICATE-----\nMIIHVTCCBj2gAwIBAgINAecHzcaPEeFvu7X4TTANBgkqhkiG9w0BAQsFADBjMQsw\nCQYDVQQGEwJCRTEVMBMGA1UECxMMVHJ1c3RlZCBSb290MRkwFwYDVQQKExBHbG9i\nYWxTaWduIG52LXNhMSIwIAYDVQQDExlUcnVzdGVkIFJvb3QgQ0EgU0hBMjU2IEcy\nMB4XDTE3MTIwNjAwMDAwMFoXDTIyMTIwNjAwMDAwMFowgcsxCzAJBgNVBAYTAlVT\nMREwDwYDVQQIEwhWaXJnaW5pYTETMBEGA1UEBxMKQmxhY2tzYnVyZzEjMCEGA1UE\nCxMaR2xvYmFsIFF1YWxpZmllZCBTZXJ2ZXIgQ0ExPDA6BgNVBAoTM1Zpcmdpbmlh\nIFBvbHl0ZWNobmljIEluc3RpdHV0ZSBhbmQgU3RhdGUgVW5pdmVyc2l0eTExMC8G\nA1UEAxMoVmlyZ2luaWEgVGVjaCBHbG9iYWwgUXVhbGlmaWVkIFNlcnZlciBDQTCC\nAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBALgIZhEaptBWADBqdJ45ueFG\nzMXaGHnzNxoxR1fQIaaRQNdCg4cw3A4dWKMeEgYLtsp65ai3Xfw62Qaus0+KJ3Rh\ngV+rihqK81NUzkls78fJlADVDI4fCTlothsrE1CTOMiy97jKHai5mVTiWxmcxpmj\nv7fm5Nhc+uHgh2hIz6npryq495mD51ZrUTIaqAQN6Pw/VHfAmR524vgriTOjtp1t\n4lA9pXGWjF/vkhAKFFheOQSQ00rngo2wHgCqMla64UTN0oz70AsCYNZ3jDLx0kOP\n0YmMR3Ih91VA63kLqPXA0R6yxmmhhxLZ5bcyAy1SLjr1N302MIxLM/pSy6aquEnb\nELhzqyp9yGgRyGJay96QH7c4RJY6gtcoPDbldDcHI9nXngdAL4DrZkJ9OkDkJLyq\nG66WZTF5q4EIs6yMdrywz0x7QP+OXPJrjYpbeFs6tGZCFnWPFfmHCRJF8/unofYr\nheq+9J7Jx3U55S/k57NXbAM1RAJOuMTlfn9Etf9Dpoac9poI4Liav6rBoUQk3N3J\nWqnVHNx/NdCyJ1/6UbKMJUZsStAVglsi6lVPo289HHOE4f7iwl3SyekizVOp01wU\nin3ycnbZB/rXmZbwapSxTTSBf0EIOr9i4EGfnnhCAVA9U5uLrI5OEB69IY8PNX00\n71s3Z2a2fio5c8m3JkdrAgMBAAGjggKdMIICmTAOBgNVHQ8BAf8EBAMCAQYwHQYD\nVR0lBBYwFAYIKwYBBQUHAwEGCCsGAQUFBwMCMBIGA1UdEwEB/wQIMAYBAf8CAQAw\nHQYDVR0OBBYEFLxiYCfV4zVIF+lLq0Vq0Miod3GMMB8GA1UdIwQYMBaAFMhjmwhp\nVMKYyNnN4zO3UF74yQGbMIGNBggrBgEFBQcBAQSBgDB+MDcGCCsGAQUFBzABhito\ndHRwOi8vb2NzcDIuZ2xvYmFsc2lnbi5jb20vdHJ1c3Ryb290c2hhMmcyMEMGCCsG\nAQUFBzAChjdodHRwOi8vc2VjdXJlLmdsb2JhbHNpZ24uY29tL2NhY2VydC90cnVz\ndHJvb3RzaGEyZzIuY3J0MIHyBgNVHR4EgeowgeeggbIwCIEGdnQuZWR1MAmCB2Jl\ndi5uZXQwCoIIdmNvbS5lZHUwCIIGdnQuZWR1MAyCCnZ0Y2dpdC5jb20wd6R1MHMx\nCzAJBgNVBAYTAlVTMREwDwYDVQQIEwhWaXJnaW5pYTETMBEGA1UEBxMKQmxhY2tz\nYnVyZzE8MDoGA1UEChMzVmlyZ2luaWEgUG9seXRlY2huaWMgSW5zdGl0dXRlIGFu\nZCBTdGF0ZSBVbml2ZXJzaXR5oTAwCocIAAAAAAAAAAAwIocgAAAAAAAAAAAAAAAA\nAAAAAAAAAAAAAAAAAAAAAAAAAAAwQQYDVR0fBDowODA2oDSgMoYwaHR0cDovL2Ny\nbC5nbG9iYWxzaWduLmNvbS9ncy90cnVzdHJvb3RzaGEyZzIuY3JsMEwGA1UdIARF\nMEMwQQYJKwYBBAGgMgE8MDQwMgYIKwYBBQUHAgEWJmh0dHBzOi8vd3d3Lmdsb2Jh\nbHNpZ24uY29tL3JlcG9zaXRvcnkvMA0GCSqGSIb3DQEBCwUAA4IBAQArHocpEKTv\nDW1Hw0USj60KN96aLJXTLm05s0LbjloeTePtDFtuisrbE85A0IhCwxdIl/VsQMZB\n7mQZBEmLzR+NK1/Luvs7C6WTmkqrE8H7D73dSOab5fMZIXS91V/aEtEQGpJMhwi1\nsvd9TiiQrVkagrraeRWmTTz9BtUA3CeujuW2tShxF1ew4Q4prYw97EsE4HnKDJtu\nRtyTqKsuh/rRvKMmgUdEPZbVI23yzUKhi/mTbyml/35x/f6f5p7OYIKcQ/34sts8\nxoW9dfkWBQKAXCstXat3WJVilGXBFub6GoVZdnxTDipyMZhUT/vzXq2bPphjcdR5\nYGbmwyYmChfa\n-----END CERTIFICATE-----"

let name_constraints_intermediate2 = "-----BEGIN CERTIFICATE-----\nMIIEXDCCA0SgAwIBAgILBAAAAAABNumCOV0wDQYJKoZIhvcNAQELBQAwTDEgMB4G\nA1UECxMXR2xvYmFsU2lnbiBSb290IENBIC0gUjMxEzARBgNVBAoTCkdsb2JhbFNp\nZ24xEzARBgNVBAMTCkdsb2JhbFNpZ24wHhcNMTIwNDI1MTEwMDAwWhcNMjcwNDI1\nMTEwMDAwWjBjMQswCQYDVQQGEwJCRTEVMBMGA1UECxMMVHJ1c3RlZCBSb290MRkw\nFwYDVQQKExBHbG9iYWxTaWduIG52LXNhMSIwIAYDVQQDExlUcnVzdGVkIFJvb3Qg\nQ0EgU0hBMjU2IEcyMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAz80+\n/Q2PAhLuYwe04YTLBLGKr1/JScHtDvAY5E94GjGxCbSR1/1VhL880UPJyN85tddO\noxZPgtIyZixDvvK+CgpT5webyBBbqK/ap7aoByghAJ7X520XZMRwKA6cEWa6tjCL\nWH1zscxQxGzgtV50rn2ux2SapoCPxMpM4+tpEVwWJf3KP3NT+jd9GRaXWgNei5JK\nQuo9l+cZkSeuoWijvaer5hcLCufPywMMQd0r6XXIM/l7g9DjMaE24d+fa2bWxQXC\n8WT/PZ+D1KUEkdtn/ixADqsoiIibGn7M84EE9/NLjbzPrwROlBUJFz6cuw+II0rZ\n8OFFeZ/OkHHYZq2h9wIDAQABo4IBJjCCASIwDgYDVR0PAQH/BAQDAgEGMA8GA1Ud\nEwEB/wQFMAMBAf8wRwYDVR0gBEAwPjA8BgRVHSAAMDQwMgYIKwYBBQUHAgEWJmh0\ndHBzOi8vd3d3Lmdsb2JhbHNpZ24uY29tL3JlcG9zaXRvcnkvMB0GA1UdDgQWBBTI\nY5sIaVTCmMjZzeMzt1Be+MkBmzA2BgNVHR8ELzAtMCugKaAnhiVodHRwOi8vY3Js\nLmdsb2JhbHNpZ24ubmV0L3Jvb3QtcjMuY3JsMD4GCCsGAQUFBwEBBDIwMDAuBggr\nBgEFBQcwAYYiaHR0cDovL29jc3AyLmdsb2JhbHNpZ24uY29tL3Jvb3RyMzAfBgNV\nHSMEGDAWgBSP8Et/qC5FJK5NUPpjmove4t0bvDANBgkqhkiG9w0BAQsFAAOCAQEA\nXzbLwBjJiY6j3WEcxD3eVnsIY4pY3bl6660tgpxCuLVx4o1xyiVkS/BcQFD7GIoX\nFBRrf5HibO1uSEOw0QZoRwlsio1VPg1PRaccG5C1sB51l/TL1XH5zldZBCnRYrrF\nqCPorxi0xoRogj8kqkS2xyzYLElhx9X7jIzfZ8dC4mgOeoCtVvwM9xvmef3n6Vyb\n7/hl3w/zWwKxWyKJNaF7tScD5nvtLUzyBpr++aztiyJ1WliWcS6W+V2gKg9rxEC/\nrc2yJS70DvfkPiEnBJ2x2AHZV3yKTALUqurkV705JledqUT9I5frAwYNXZ8pNzde\nn+DIcSIo7yKy6MX9czbFWQ==\n-----END CERTIFICATE-----"

let global_sign_root = "-----BEGIN CERTIFICATE-----\nMIIDXzCCAkegAwIBAgILBAAAAAABIVhTCKIwDQYJKoZIhvcNAQELBQAwTDEgMB4G\nA1UECxMXR2xvYmFsU2lnbiBSb290IENBIC0gUjMxEzARBgNVBAoTCkdsb2JhbFNp\nZ24xEzARBgNVBAMTCkdsb2JhbFNpZ24wHhcNMDkwMzE4MTAwMDAwWhcNMjkwMzE4\nMTAwMDAwWjBMMSAwHgYDVQQLExdHbG9iYWxTaWduIFJvb3QgQ0EgLSBSMzETMBEG\nA1UEChMKR2xvYmFsU2lnbjETMBEGA1UEAxMKR2xvYmFsU2lnbjCCASIwDQYJKoZI\nhvcNAQEBBQADggEPADCCAQoCggEBAMwldpB5BngiFvXAg7aEyiie/QV2EcWtiHL8\nRgJDx7KKnQRfJMsuS+FggkbhUqsMgUdwbN1k0ev1LKMPgj0MK66X17YUhhB5uzsT\ngHeMCOFJ0mpiLx9e+pZo34knlTifBtc+ycsmWQ1z3rDI6SYOgxXG71uL0gRgykmm\nKPZpO/bLyCiR5Z2KYVc3rHQU3HTgOu5yLy6c+9C7v/U9AOEGM+iCK65TpjoWc4zd\nQQ4gOsC0p6Hpsk+QLjJg6VfLuQSSaGjlOCZgdbKfd/+RFO+uIEn8rUAVSNECMWEZ\nXriX7613t2Saer9fwRPvm2L7DWzgVGkWqQPabumDk3F2xmmFghcCAwEAAaNCMEAw\nDgYDVR0PAQH/BAQDAgEGMA8GA1UdEwEB/wQFMAMBAf8wHQYDVR0OBBYEFI/wS3+o\nLkUkrk1Q+mOai97i3Ru8MA0GCSqGSIb3DQEBCwUAA4IBAQBLQNvAUKr+yAzv95ZU\nRUm7lgAJQayzE4aGKAczymvmdLm6AC2upArT9fHxD4q/c2dKg8dEe3jgr25sbwMp\njjM5RcOO5LlXbKr8EpbsU8Yt5CRsuZRj+9xTaGdWPoO4zzUhw8lo/s7awlOqzJCK\n6fBdRoyV3XpYKBovHd7NADdBj+1EbddTKJd+82cEHhXXipa0095MJ6RMG3NzdvQX\nmcIfeg7jLQitChws/zyrVQ4PkX4268NXSb7hLi18YIvDQVETI53O9zJrlAGomecs\nMx86OyXShkDOOyyGeMlhLxS67ttVb9+E7gUJTb0o2HLO02JQZR7rkpeDMdmztcpH\nWD9f\n-----END CERTIFICATE-----"

const DIGICERT_ROOT = "-----BEGIN CERTIFICATE-----\nMIIDrzCCApegAwIBAgIQCDvgVpBCRrGhdWrJWZHHSjANBgkqhkiG9w0BAQUFADBh\nMQswCQYDVQQGEwJVUzEVMBMGA1UEChMMRGlnaUNlcnQgSW5jMRkwFwYDVQQLExB3\nd3cuZGlnaWNlcnQuY29tMSAwHgYDVQQDExdEaWdpQ2VydCBHbG9iYWwgUm9vdCBD\nQTAeFw0wNjExMTAwMDAwMDBaFw0zMTExMTAwMDAwMDBaMGExCzAJBgNVBAYTAlVT\nMRUwEwYDVQQKEwxEaWdpQ2VydCBJbmMxGTAXBgNVBAsTEHd3dy5kaWdpY2VydC5j\nb20xIDAeBgNVBAMTF0RpZ2lDZXJ0IEdsb2JhbCBSb290IENBMIIBIjANBgkqhkiG\n9w0BAQEFAAOCAQ8AMIIBCgKCAQEA4jvhEXLeqKTTo1eqUKKPC3eQyaKl7hLOllsB\nCSDMAZOnTjC3U/dDxGkAV53ijSLdhwZAAIEJzs4bg7/fzTtxRuLWZscFs3YnFo97\nnh6Vfe63SKMI2tavegw5BmV/Sl0fvBf4q77uKNd0f3p4mVmFaG5cIzJLv07A6Fpt\n43C/dxC//AH2hdmoRBBYMql1GNXRor5H4idq9Joz+EkIYIvUX7Q6hL+hqkpMfT7P\nT19sdl6gSzeRntwi5m3OFBqOasv+zbMUZBfHWymeMr/y7vrTC0LUq7dBMtoM1O/4\ngdW7jVg/tRvoSSiicNoxBN33shbyTApOB6jtSj1etX+jkMOvJwIDAQABo2MwYTAO\nBgNVHQ8BAf8EBAMCAYYwDwYDVR0TAQH/BAUwAwEB/zAdBgNVHQ4EFgQUA95QNVbR\nTLtm8KPiGxvDl7I90VUwHwYDVR0jBBgwFoAUA95QNVbRTLtm8KPiGxvDl7I90VUw\nDQYJKoZIhvcNAQEFBQADggEBAMucN6pIExIK+t1EnE9SsPTfrgT1eXkIoyQY/Esr\nhMAtudXH/vTBH1jLuG2cenTnmCmrEbXjcKChzUyImZOMkXDiqw8cvpOp/2PV5Adg\n06O/nVsJ8dWO41P0jmP6P6fbtGbfYmbW0W5BjfIttep3Sp+dWOIrWcBAI+0tKIJF\nPnlUkiaY4IBIqDfv8NZ5YBberOgOzW6sRBc4L0na4UU+Krk2U886UAb3LujEV0ls\nYSEY1QSteDwsOoBrp+uvFRTp2InBuThs4pFsiv9kuXclVzDAGySj4dzp30d8tbQk\nCAUw7C29C79Fv1C5qfPrmAESrciIxpg0X40KPMbp1ZWVbd4=\n-----END CERTIFICATE-----"

const TRUST_ASIA_SHA384_INTERMEDIATE = "-----BEGIN CERTIFICATE-----\nMIID9zCCAt+gAwIBAgIQC965p4OR4AKrGlsyW0XrDzANBgkqhkiG9w0BAQwFADBh\nMQswCQYDVQQGEwJVUzEVMBMGA1UEChMMRGlnaUNlcnQgSW5jMRkwFwYDVQQLExB3\nd3cuZGlnaWNlcnQuY29tMSAwHgYDVQQDExdEaWdpQ2VydCBHbG9iYWwgUm9vdCBD\nQTAeFw0xODA0MjcxMjQyNTlaFw0yODA0MjcxMjQyNTlaMFoxCzAJBgNVBAYTAkNO\nMSUwIwYDVQQKExxUcnVzdEFzaWEgVGVjaG5vbG9naWVzLCBJbmMuMSQwIgYDVQQD\nExtUcnVzdEFzaWEgRUNDIE9WIFRMUyBQcm8gQ0EwdjAQBgcqhkjOPQIBBgUrgQQA\nIgNiAAQPIUn75M5BCQLKoPsSU2KTr3mDMh13usnAQ38XfKOzjXiyQ+W0inA7meYR\nxS+XMQgvnbCigEsKj3ErPIzO68uC9V/KdqMaXWBJp85Ws9A4KL92NB4Okbn5dp6v\nQzy08PajggFeMIIBWjAdBgNVHQ4EFgQULdRyBx6HyIH/+LOvuexyH5p/3PwwHwYD\nVR0jBBgwFoAUA95QNVbRTLtm8KPiGxvDl7I90VUwDgYDVR0PAQH/BAQDAgGGMB0G\nA1UdJQQWMBQGCCsGAQUFBwMBBggrBgEFBQcDAjASBgNVHRMBAf8ECDAGAQH/AgEA\nMDcGCCsGAQUFBwEBBCswKTAnBggrBgEFBQcwAYYbaHR0cDovL29jc3AuZGlnaWNl\ncnQtY24uY29tMEQGA1UdHwQ9MDswOaA3oDWGM2h0dHA6Ly9jcmwuZGlnaWNlcnQt\nY24uY29tL0RpZ2lDZXJ0R2xvYmFsUm9vdENBLmNybDBWBgNVHSAETzBNMDcGCWCG\nSAGG/WwBATAqMCgGCCsGAQUFBwIBFhxodHRwczovL3d3dy5kaWdpY2VydC5jb20v\nQ1BTMAgGBmeBDAECAjAIBgZngQwBAgMwDQYJKoZIhvcNAQEMBQADggEBACVRufYd\nj81xUqngFCO+Pk8EYXie0pxHKsBZnOPygAyXKx+awUasKBAnHjmhoFPXaDGAP2oV\nOeZTWgwnURVr6wUCuTkz2/8Tgl1egC7OrVcHSa0fIIhaVo9/zRA/hr31xMG7LFBk\nGNd7jd06Up4f/UOGbcJsqJexc5QRcUeSwe1MiUDcTNiyCjZk74QCPdcfdFYM4xsa\nSlUpboB5vyT7jFePZ2v95CKjcr0EhiQ0gwxpdgoipZdfYTiMFGxCLsk6v8pUv7Tq\nPT/qadOGyC+PfLuZh1PtLp20mF06K+MzheCiv+w1NT5ofhmcObvukc68wvbvRFL6\nrRzZxAYN36q1SX8=\n-----END CERTIFICATE-----"

const TRUST_ASIA_LEAF = "-----BEGIN CERTIFICATE-----\nMIIEwTCCBEegAwIBAgIQBOjomZfHfhgz2bVYZVuf2DAKBggqhkjOPQQDAzBaMQsw\nCQYDVQQGEwJDTjElMCMGA1UEChMcVHJ1c3RBc2lhIFRlY2hub2xvZ2llcywgSW5j\nLjEkMCIGA1UEAxMbVHJ1c3RBc2lhIEVDQyBPViBUTFMgUHJvIENBMB4XDTE5MDUx\nNzAwMDAwMFoXDTIwMDcyODEyMDAwMFowgY0xCzAJBgNVBAYTAkNOMRIwEAYDVQQI\nDAnnpo/lu7rnnIExEjAQBgNVBAcMCeWOpumXqOW4gjEqMCgGA1UECgwh5Y6m6Zeo\n5Y+B546W5Y+B56eR5oqA5pyJ6ZmQ5YWs5Y+4MRgwFgYDVQQLDA/nn6Xor4bkuqfm\nnYPpg6gxEDAOBgNVBAMMByoudG0uY24wWTATBgcqhkjOPQIBBggqhkjOPQMBBwNC\nAARx/MDQ0oGnCLagQIzjIz57iqFYFmz4/W6gaU6N+GHBkzyvQU8aX02QkdlTTNYL\nTCoGFJxHB0XlZVSxrqoIPlNKo4ICuTCCArUwHwYDVR0jBBgwFoAULdRyBx6HyIH/\n+LOvuexyH5p/3PwwHQYDVR0OBBYEFGTyf5adc5smW8NvDZyummJwZRLEMBkGA1Ud\nEQQSMBCCByoudG0uY26CBXRtLmNuMA4GA1UdDwEB/wQEAwIHgDAdBgNVHSUEFjAU\nBggrBgEFBQcDAQYIKwYBBQUHAwIwRgYDVR0fBD8wPTA7oDmgN4Y1aHR0cDovL2Ny\nbC5kaWdpY2VydC1jbi5jb20vVHJ1c3RBc2lhRUNDT1ZUTFNQcm9DQS5jcmwwTAYD\nVR0gBEUwQzA3BglghkgBhv1sAQEwKjAoBggrBgEFBQcCARYcaHR0cHM6Ly93d3cu\nZGlnaWNlcnQuY29tL0NQUzAIBgZngQwBAgIwfgYIKwYBBQUHAQEEcjBwMCcGCCsG\nAQUFBzABhhtodHRwOi8vb2NzcC5kaWdpY2VydC1jbi5jb20wRQYIKwYBBQUHMAKG\nOWh0dHA6Ly9jYWNlcnRzLmRpZ2ljZXJ0LWNuLmNvbS9UcnVzdEFzaWFFQ0NPVlRM\nU1Byb0NBLmNydDAMBgNVHRMBAf8EAjAAMIIBAwYKKwYBBAHWeQIEAgSB9ASB8QDv\nAHUA7ku9t3XOYLrhQmkfq+GeZqMPfl+wctiDAMR7iXqo/csAAAFqxGMTnwAABAMA\nRjBEAiAz13zKEoyqd4e/96SK/fxfjl7uR+xhfoDZeyA1BvtfOwIgTY+8nJMGekv8\nleIVdW6AGh7oqH31CIGTAbNJJWzaSFYAdgCHdb/nWXz4jEOZX73zbv9WjUdWNv9K\ntWDBtOr/XqCDDwAAAWrEYxTCAAAEAwBHMEUCIQDlWm7+limbRiurcqUwXav3NSmx\nx/aMnolLbh6+f+b1XAIgQfinHwLw6pDr4R9UkndUsX8QFF4GXS3/IwRR8HCp+pIw\nCgYIKoZIzj0EAwMDaAAwZQIwHg8JmjRtcq+OgV0vVmdVBPqehi1sQJ9PZ+51CG+Z\n0GOu+2HwS/fyLRViwSc/MZoVAjEA7NgbgpPN4OIsZn2XjMGxemtVxGFS6ZR+1364\nEEeHB9vhZAEjQSePAfjR9aAGhXRa\n-----END CERTIFICATE-----"

const SELF_SIGNED = "-----BEGIN CERTIFICATE-----\nMIIC/DCCAeSgAwIBAgIRAK0SWRVmi67xU3z0gkgY+PkwDQYJKoZIhvcNAQELBQAw\nEjEQMA4GA1UEChMHQWNtZSBDbzAeFw0xNjA4MTkxNjMzNDdaFw0xNzA4MTkxNjMz\nNDdaMBIxEDAOBgNVBAoTB0FjbWUgQ28wggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAw\nggEKAoIBAQDWkm1kdCwxyKEt6OTmZitkmLGH8cQu9z7rUdrhW8lWNm4kh2SuaUWP\npscBjda5iqg51aoKuWJR2rw6ElDne+X5eit2FT8zJgAU8v39lMFjbaVZfS9TFOYF\nw0Tk0Luo/PyKJpZnwhsP++iiGQiteJbndy8aLKmJ2MpLfpDGIgxEIyNb5dgoDi0D\nWReDCpE6K9WDYqvKVGnQ2Jvqqra6Gfx0tFkuqJxQuqA8aUOlPHcCH4KBZdNEoXdY\nYL3E4dCAh0YiDs80wNZx4cHqEM3L8gTEFqW2Tn1TSuPZO6gjJ9QPsuUZVjaMZuuO\nNVxqLGujZkDzARhC3fBpptMuaAfi20+BAgMBAAGjTTBLMA4GA1UdDwEB/wQEAwIF\noDATBgNVHSUEDDAKBggrBgEFBQcDATAMBgNVHRMBAf8EAjAAMBYGA1UdEQQPMA2C\nC2Zvby5leGFtcGxlMA0GCSqGSIb3DQEBCwUAA4IBAQBPvvfnDhsHWt+/cfwdAVim\n4EDn+hYOMkTQwU0pouYIvY8QXYkZ8MBxpBtBMK4JhFU+ewSWoBAEH2dCCvx/BDxN\nUGTSJHMbsvJHcFvdmsvvRxOqQ/cJz7behx0cfoeHMwcs0/vWv8ms5wHesb5Ek7L0\npl01FCBGTcncVqr6RK1r4fTpeCCfRIERD+YRJz8TtPH6ydesfLL8jIV40H8NiDfG\nvRAvOtNiKtPzFeQVdbRPOskC4rcHyPeiDAMAMixeLi63+CFty4da3r5lRezeedCE\ncw3ESZzThBwWqvPOtJdpXdm+r57pDW8qD+/0lY8wfImMNkQAyCUCLg/1Lxt/hrBj\n-----END CERTIFICATE-----"

const ISSUER_SUBJECT_MATCH_ROOT = "-----BEGIN CERTIFICATE-----\nMIICIDCCAYmgAwIBAgIIAj5CwoHlWuYwDQYJKoZIhvcNAQELBQAwIzEPMA0GA1UE\nChMGR29sYW5nMRAwDgYDVQQDEwdSb290IGNhMB4XDTE1MDEwMTAwMDAwMFoXDTI1\nMDEwMTAwMDAwMFowIzEPMA0GA1UEChMGR29sYW5nMRAwDgYDVQQDEwdSb290IGNh\nMIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDpDn8RDOZa5oaDcPZRBy4CeBH1\nsiSSOO4mYgLHlPE+oXdqwI/VImi2XeJM2uCFETXCknJJjYG0iJdrt/yyRFvZTQZw\n+QzGj+mz36NqhGxDWb6dstB2m8PX+plZw7jl81MDvUnWs8yiQ/6twgu5AbhWKZQD\nJKcNKCEpqa6UW0r5nwIDAQABo10wWzAOBgNVHQ8BAf8EBAMCAgQwHQYDVR0lBBYw\nFAYIKwYBBQUHAwEGCCsGAQUFBwMCMA8GA1UdEwEB/wQFMAMBAf8wGQYDVR0OBBIE\nEEA31wH7QC+4HH5UBCeMWQEwDQYJKoZIhvcNAQELBQADgYEAb4TfSeCZ1HFmHTKG\nVsvqWmsOAGrRWm4fBiMH/8vRGnTkJEMLqiqgc3Ulgry/P6n4SIis7TqUOw3TiMhn\nRGEz33Fsxa/tFoy/gvlJu+MqB1M2NyV33pGkdwl/b7KRWMQFieqO+uE7Ge/49pS3\neyfm5ITdK/WT9TzYhsU4AVZcn20=\n-----END CERTIFICATE-----"

const ISSUER_SUBJECT_MATCH_LEAF = "-----BEGIN CERTIFICATE-----\nMIICODCCAaGgAwIBAgIJAOjwnT/iW+qmMA0GCSqGSIb3DQEBCwUAMCMxDzANBgNV\nBAoTBkdvbGFuZzEQMA4GA1UEAxMHUm9vdCBDQTAeFw0xNTAxMDEwMDAwMDBaFw0y\nNTAxMDEwMDAwMDBaMCAxDzANBgNVBAoTBkdvbGFuZzENMAsGA1UEAxMETGVhZjCB\nnzANBgkqhkiG9w0BAQEFAAOBjQAwgYkCgYEA20Z9ky4SJwZIvAYoIat+xLaiXf4e\nUkWIejZHpQgNkkJbwoHAvpd5mED7T20U/SsTi8KlLmfY1Ame1iI4t0oLdHMrwjTx\n0ZPlltl0e/NYn2xhPMCwQdTZKyskI3dbHDu9dV3OIFTPoWOHHR4kxPMdGlCLqrYU\nQ+2Xp3Vi9BTIUtcCAwEAAaN3MHUwDgYDVR0PAQH/BAQDAgWgMB0GA1UdJQQWMBQG\nCCsGAQUFBwMBBggrBgEFBQcDAjAMBgNVHRMBAf8EAjAAMBkGA1UdDgQSBBCfkRYf\nQ0M+SabebbaA159gMBsGA1UdIwQUMBKAEEA31wH7QC+4HH5UBCeMWQEwDQYJKoZI\nhvcNAQELBQADgYEAjYYF2on1HcUWFEG5NIcrXDiZ49laW3pb3gtcCEUJbxydMV8I\nynqjmdqDCyK+TwI1kU5dXDe/iSJYfTB20i/QoO53nnfA1hnr7KBjNWqAm4AagN5k\nvEA4PCJprUYmoj3q9MKSSRYDlq5kIbl87mSRR4GqtAwJKxIasvOvULOxziQ=\n-----END CERTIFICATE-----"

const X509V1_TEST_ROOT = "-----BEGIN CERTIFICATE-----\nMIICIDCCAYmgAwIBAgIIAj5CwoHlWuYwDQYJKoZIhvcNAQELBQAwIzEPMA0GA1UE\nChMGR29sYW5nMRAwDgYDVQQDEwdSb290IENBMB4XDTE1MDEwMTAwMDAwMFoXDTI1\nMDEwMTAwMDAwMFowIzEPMA0GA1UEChMGR29sYW5nMRAwDgYDVQQDEwdSb290IENB\nMIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDpDn8RDOZa5oaDcPZRBy4CeBH1\nsiSSOO4mYgLHlPE+oXdqwI/VImi2XeJM2uCFETXCknJJjYG0iJdrt/yyRFvZTQZw\n+QzGj+mz36NqhGxDWb6dstB2m8PX+plZw7jl81MDvUnWs8yiQ/6twgu5AbhWKZQD\nJKcNKCEpqa6UW0r5nwIDAQABo10wWzAOBgNVHQ8BAf8EBAMCAgQwHQYDVR0lBBYw\nFAYIKwYBBQUHAwEGCCsGAQUFBwMCMA8GA1UdEwEB/wQFMAMBAf8wGQYDVR0OBBIE\nEEA31wH7QC+4HH5UBCeMWQEwDQYJKoZIhvcNAQELBQADgYEAcIwqeNUpQr9cOcYm\nYjpGpYkQ6b248xijCK7zI+lOeWN89zfSXn1AvfsC9pSdTMeDklWktbF/Ad0IN8Md\nh2NtN34ard0hEfHc8qW8mkXdsysVmq6cPvFYaHz+dBtkHuHDoy8YQnC0zdN/WyYB\n/1JmacUUofl+HusHuLkDxmadogI=\n-----END CERTIFICATE-----"

const X509V1_TEST_INTERMEDIATE = "-----BEGIN CERTIFICATE-----\nMIIByjCCATMCCQCCdEMsT8ykqTANBgkqhkiG9w0BAQsFADAjMQ8wDQYDVQQKEwZH\nb2xhbmcxEDAOBgNVBAMTB1Jvb3QgQ0EwHhcNMTUwMTAxMDAwMDAwWhcNMjUwMTAx\nMDAwMDAwWjAwMQ8wDQYDVQQKEwZHb2xhbmcxHTAbBgNVBAMTFFguNTA5djEgaW50\nZXJtZWRpYXRlMIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDJ2QyniAOT+5YL\njeinEBJr3NsC/Q2QJ/VKmgvp+xRxuKTHJiVmxVijmp0vWg8AWfkmuE4p3hXQbbqM\nk5yxrk1n60ONhim2L4VXriEvCE7X2OXhTmBls5Ufr7aqIgPMikwjScCXwz8E8qI8\nUxyAhnjeJwMYBU8TuwBImSd4LBHoQQIDAQABMA0GCSqGSIb3DQEBCwUAA4GBAIab\nDRG6FbF9kL9jb/TDHkbVBk+sl/Pxi4/XjuFyIALlARgAkeZcPmL5tNW1ImHkwsHR\nzWE77kJDibzd141u21ZbLsKvEdUJXjla43bdyMmEqf5VGpC3D4sFt3QVH7lGeRur\nx5Wlq1u3YDL/j6s1nU2dQ3ySB/oP7J+vQ9V4QeM+\n-----END CERTIFICATE-----"

const X509V1_TEST_LEAF = "-----BEGIN CERTIFICATE-----\nMIICMzCCAZygAwIBAgIJAPo99mqJJrpJMA0GCSqGSIb3DQEBCwUAMDAxDzANBgNV\nBAoTBkdvbGFuZzEdMBsGA1UEAxMUWC41MDl2MSBpbnRlcm1lZGlhdGUwHhcNMTUw\nMTAxMDAwMDAwWhcNMjUwMTAxMDAwMDAwWjArMQ8wDQYDVQQKEwZHb2xhbmcxGDAW\nBgNVBAMTD2Zvby5leGFtcGxlLmNvbTCBnzANBgkqhkiG9w0BAQEFAAOBjQAwgYkC\ngYEApUh60Z+a5/oKJxG//Dn8CihSo2CJHNIIO3zEJZ1EeNSMZCynaIR6D3IPZEIR\n+RG2oGt+f5EEukAPYxwasp6VeZEezoQWJ+97nPCT6DpwLlWp3i2MF8piK2R9vxkG\nZ5n0+HzYk1VM8epIrZFUXSMGTX8w1y041PX/yYLxbdEifdcCAwEAAaNaMFgwDgYD\nVR0PAQH/BAQDAgWgMB0GA1UdJQQWMBQGCCsGAQUFBwMBBggrBgEFBQcDAjAMBgNV\nHRMBAf8EAjAAMBkGA1UdDgQSBBBFozXe0SnzAmjy+1U6M/cvMA0GCSqGSIb3DQEB\nCwUAA4GBADYzYUvaToO/ucBskPdqXV16AaakIhhSENswYVSl97/sODaxsjishKq9\n5R7siu+JnIFotA7IbBe633p75xEnLN88X626N/XRFG9iScLzpj0o0PWXBUiB+fxL\n/jt8qszOXCv2vYdUTPNuPqufXLWMoirpuXrr1liJDmedCcAHepY/\n-----END CERTIFICATE-----"

const IGNORE_CN_WITH_SAN_ROOT = "-----BEGIN CERTIFICATE-----\nMIIDPzCCAiegAwIBAgIIJkzCwkNrPHMwDQYJKoZIhvcNAQELBQAwMDEQMA4GA1UE\nChMHVEVTVElORzEcMBoGA1UEAxMTKipUZXN0aW5nKiogUm9vdCBDQTAeFw0xNTAx\nMDEwMDAwMDBaFw0yNTAxMDEwMDAwMDBaMDAxEDAOBgNVBAoTB1RFU1RJTkcxHDAa\nBgNVBAMTEyoqVGVzdGluZyoqIFJvb3QgQ0EwggEiMA0GCSqGSIb3DQEBAQUAA4IB\nDwAwggEKAoIBAQC4YAf5YqlXGcikvbMWtVrNICt+V/NNWljwfvSKdg4Inm7k6BwW\nP6y4Y+n4qSYIWNU4iRkdpajufzctxQCO6ty13iw3qVktzcC5XBIiS6ymiRhhDgnY\nVQqyakVGw9MxrPwdRZVlssUv3Hmy6tU+v5Ok31SLY5z3wKgYWvSyYs0b8bKNU8kf\n2FmSHnBN16lxGdjhe3ji58F/zFMr0ds+HakrLIvVdFcQFAnQopM8FTHpoWNNzGU3\nKaiO0jBbMFkd6uVjVnuRJ+xjuiqi/NWwiwQA+CEr9HKzGkxOF8nAsHamdmO1wW+w\nOsCrC0qWQ/f5NTOVATTJe0vj88OMTvo3071VAgMBAAGjXTBbMA4GA1UdDwEB/wQE\nAwICpDAdBgNVHSUEFjAUBggrBgEFBQcDAQYIKwYBBQUHAwIwDwYDVR0TAQH/BAUw\nAwEB/zAZBgNVHQ4EEgQQQDfXAftAL7gcflQEJ4xZATANBgkqhkiG9w0BAQsFAAOC\nAQEAGOn3XjxHyHbXLKrRmpwV447B7iNBXR5VlhwOgt1kWaHDL2+8f/9/h0HMkB6j\nfC+/yyuYVqYuOeavqMGVrh33D2ODuTQcFlOx5lXukP46j3j+Lm0jjZ1qNX7vlP8I\nVlUXERhbelkw8O4oikakwIY9GE8syuSgYf+VeBW/lvuAZQrdnPfabxe05Tre6RXy\nnJHMB1q07YHpbwIkcV/lfCE9pig2nPXTLwYZz9cl46Ul5RCpPUi+IKURo3x8y0FU\naSLjI/Ya0zwUARMmyZ3RRGCyhIarPb20mKSaMf1/Nb23pS3k1QgmZhk5pAnXYsWu\nBJ6bvwEAasFiLGP6Zbdmxb2hIA==\n-----END CERTIFICATE-----"

const IGNORE_CN_WITH_SAN_LEAF = "-----BEGIN CERTIFICATE-----\nMIIDaTCCAlGgAwIBAgIJAONakvRTxgJhMA0GCSqGSIb3DQEBCwUAMDAxEDAOBgNV\nBAoTB1RFU1RJTkcxHDAaBgNVBAMTEyoqVGVzdGluZyoqIFJvb3QgQ0EwHhcNMTUw\nMTAxMDAwMDAwWhcNMjUwMTAxMDAwMDAwWjAsMRAwDgYDVQQKEwdURVNUSU5HMRgw\nFgYDVQQDEw9mb28uZXhhbXBsZS5jb20wggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAw\nggEKAoIBAQDBqskp89V/JMIBBqcauKSOVLcMyIE/t0jgSWVrsI4sksBTabLsfMdS\nui2n+dHQ1dRBuw3o4g4fPrWwS3nMnV3pZUHEn2TPi5N1xkjTaxObXgKIY2GKmFP3\nrJ9vYqHT6mT4K93kCHoRcmJWWySc7S3JAOhTcdB4G+tIdQJN63E+XRYQQfNrn5HZ\nhxQoOzaguHFx+ZGSD4Ntk6BSZz5NfjqCYqYxe+iCpTpEEYhIpi8joSPSmkTMTxBW\nS1W2gXbYNQ9KjNkGM6FnQsUJrSPMrWs4v3UB/U88N5LkZeF41SqD9ySFGwbGajFV\nnyzj12+4K4D8BLhlOc0Eo/F/8GwOwvmxAgMBAAGjgYkwgYYwDgYDVR0PAQH/BAQD\nAgWgMB0GA1UdJQQWMBQGCCsGAQUFBwMBBggrBgEFBQcDAjAMBgNVHRMBAf8EAjAA\nMBkGA1UdDgQSBBCjeab27q+5pV43jBGANOJ1MBsGA1UdIwQUMBKAEEA31wH7QC+4\nHH5UBCeMWQEwDwYDVR0RBAgwBocEfwAAATANBgkqhkiG9w0BAQsFAAOCAQEAGZfZ\nErTVxxpIg64s22mQpXSk/72THVQsfsKHzlXmztM0CJzH8ccoN67ZqKxJCfdiE/FI\nEmb6BVV4cGPeIKpcxaM2dwX/Y+Y0JaxpQJvqLxs+EByRL0gPP3shgg86WWCjYLxv\nAgOn862d/JXGDrC9vIlQ/DDQcyL5g0JV5UjG2G9TUigbnrXxBw7BoWK6wmoSaHnR\nsZKEHSs3RUJvm7qqpA9Yfzm9jg+i9j32zh1xFacghAOmFRFXa9eCVeigZ/KK2mEY\nj2kBQyvnyKsXHLAKUoUOpd6t/1PHrfXnGj+HmzZNloJ/BZ1kiWb4eLvMljoLGkZn\nxZbqP3Krgjj4XNaXjg==\n-----END CERTIFICATE-----"

const EXCLUDED_NAMES_LEAF = "-----BEGIN CERTIFICATE-----\nMIID4DCCAsigAwIBAgIHDUSFtJknhzANBgkqhkiG9w0BAQsFADCBnjELMAkGA1UE\nBhMCVVMxEzARBgNVBAgMCkNhbGlmb3JuaWExEjAQBgNVBAcMCUxvcyBHYXRvczEU\nMBIGA1UECgwLTmV0ZmxpeCBJbmMxLTArBgNVBAsMJFBsYXRmb3JtIFNlY3VyaXR5\nICgzNzM0NTE1NTYyODA2Mzk3KTEhMB8GA1UEAwwYSW50ZXJtZWRpYXRlIENBIGZv\nciAzMzkyMB4XDTE3MDIwODIxMTUwNFoXDTE4MDIwODIwMjQ1OFowgZAxCzAJBgNV\nBAYTAlVTMRMwEQYDVQQIDApDYWxpZm9ybmlhMRIwEAYDVQQHDAlMb3MgR2F0b3Mx\nFDASBgNVBAoMC05ldGZsaXggSW5jMS0wKwYDVQQLDCRQbGF0Zm9ybSBTZWN1cml0\neSAoMzczNDUxNTc0ODUwMjY5NikxEzARBgNVBAMMCjE3Mi4xNi4wLjEwggEiMA0G\nCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQCZ0oP1bMv6bOeqcKbzinnGpNOpenhA\nzdFFsgea62znWsH3Wg4+1Md8uPCqlaQIsaJQKZHc50eKD3bg0Io7c6kxHkBQr1b8\nQ7cGeK3CjdqG3NwS/aizzrLKOwL693hFwwy7JY7GGCvogbhyQRKn6iV0U9zMm7bu\n/9pQVV/wx8u01u2uAlLttjyQ5LJkxo5t8cATFVqxdN5J9eY//VSDiTwXnlpQITBP\n/Ow+zYuZ3kFlzH3CtCOhOEvNG3Ar1NvP3Icq35PlHV+Eki4otnKfixwByoiGpqCB\nUEIY04VrZJjwBxk08y/3jY2B3VLYGgi+rryyCxIqkB7UpSNPMMWSG4UpAgMBAAGj\nLzAtMAwGA1UdEwEB/wQCMAAwHQYDVR0RBBYwFIIMYmVuZGVyLmxvY2FshwSsEAAB\nMA0GCSqGSIb3DQEBCwUAA4IBAQCLW3JO8L7LKByjzj2RciPjCGH5XF87Wd20gYLq\nsNKcFwCIeyZhnQy5aZ164a5G9AIk2HLvH6HevBFPhA9Ivmyv/wYEfnPd1VcFkpgP\nhDt8MCFJ8eSjCyKdtZh1MPMLrLVymmJV+Rc9JUUYM9TIeERkpl0rskcO1YGewkYt\nqKlWE+0S16+pzsWvKn831uylqwIb8ANBPsCX4aM4muFBHavSWAHgRO+P+yXVw8Q+\nVQDnMHUe5PbZd1/+1KKVs1K/CkBCtoHNHp1d/JT+2zUQJphwja9CcgfFdVhSnHL4\noEEOFtqVMIuQfR2isi08qW/JGOHc4sFoLYB8hvdaxKWSE19A\n-----END CERTIFICATE-----"

const EXCLUDED_NAMES_INTERMEDIATE = "-----BEGIN CERTIFICATE-----\nMIIDzTCCArWgAwIBAgIHDUSFqYeczDANBgkqhkiG9w0BAQsFADCBmTELMAkGA1UE\nBhMCVVMxEzARBgNVBAgMCkNhbGlmb3JuaWExEjAQBgNVBAcMCUxvcyBHYXRvczEU\nMBIGA1UECgwLTmV0ZmxpeCBJbmMxLTArBgNVBAsMJFBsYXRmb3JtIFNlY3VyaXR5\nICgzNzM0NTE1NDc5MDY0NjAyKTEcMBoGA1UEAwwTTG9jYWwgUm9vdCBmb3IgMzM5\nMjAeFw0xNzAyMDgyMTE1MDRaFw0xODAyMDgyMDI0NThaMIGeMQswCQYDVQQGEwJV\nUzETMBEGA1UECAwKQ2FsaWZvcm5pYTESMBAGA1UEBwwJTG9zIEdhdG9zMRQwEgYD\nVQQKDAtOZXRmbGl4IEluYzEtMCsGA1UECwwkUGxhdGZvcm0gU2VjdXJpdHkgKDM3\nMzQ1MTU1NjI4MDYzOTcpMSEwHwYDVQQDDBhJbnRlcm1lZGlhdGUgQ0EgZm9yIDMz\nOTIwggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQCOyEs6tJ/t9emQTvlx\n3FS7uJSou5rKkuqVxZdIuYQ+B2ZviBYUnMRT9bXDB0nsVdKZdp0hdchdiwNXDG/I\nCiWu48jkcv/BdynVyayOT+0pOJSYLaPYpzBx1Pb9M5651ct9GSbj6Tz0ChVonoIE\n1AIZ0kkebucZRRFHd0xbAKVRKyUzPN6HJ7WfgyauUp7RmlC35wTmrmARrFohQLlL\n7oICy+hIQePMy9x1LSFTbPxZ5AUUXVC3eUACU3vLClF/Xs8XGHebZpUXCdMQjOGS\nnq1eFguFHR1poSB8uSmmLqm4vqUH9CDhEgiBAC8yekJ8//kZQ7lUEqZj3YxVbk+Y\nE4H5AgMBAAGjEzARMA8GA1UdEwEB/wQFMAMBAf8wDQYJKoZIhvcNAQELBQADggEB\nADxrnmNX5gWChgX9K5fYwhFDj5ofxZXAKVQk+WjmkwMcmCx3dtWSm++Wdksj/ZlA\nV1cLW3ohWv1/OAZuOlw7sLf98aJpX+UUmIYYQxDubq+4/q7VA7HzEf2k/i/oN1NI\nJgtrhpPcZ/LMO6k7DYx0qlfYq8pTSfd6MI4LnWKgLc+JSPJJjmvspgio2ZFcnYr7\nA264BwLo6v1Mos1o1JUvFFcp4GANlw0XFiWh7JXYRl8WmS5DoouUC+aNJ3lmyF6z\nLbIjZCSfgZnk/LK1KU1j91FI2bc2ULYZvAC1PAg8/zvIgxn6YM2Q7ZsdEgWw0FpS\nzMBX1/lk4wkFckeUIlkD55Y=\n-----END CERTIFICATE-----"

const EXCLUDED_NAMES_ROOT = "-----BEGIN CERTIFICATE-----\nMIIEGTCCAwGgAwIBAgIHDUSFpInn/zANBgkqhkiG9w0BAQsFADCBozELMAkGA1UE\nBhMCVVMxEzARBgNVBAgMCkNhbGlmb3JuaWExEjAQBgNVBAcMCUxvcyBHYXRvczEU\nMBIGA1UECgwLTmV0ZmxpeCBJbmMxLTArBgNVBAsMJFBsYXRmb3JtIFNlY3VyaXR5\nICgzNzMxNTA5NDM3NDYyNDg1KTEmMCQGA1UEAwwdTmFtZSBDb25zdHJhaW50cyBU\nZXN0IFJvb3QgQ0EwHhcNMTcwMjA4MjExNTA0WhcNMTgwMjA4MjAyNDU4WjCBmTEL\nMAkGA1UEBhMCVVMxEzARBgNVBAgMCkNhbGlmb3JuaWExEjAQBgNVBAcMCUxvcyBH\nYXRvczEUMBIGA1UECgwLTmV0ZmxpeCBJbmMxLTArBgNVBAsMJFBsYXRmb3JtIFNl\nY3VyaXR5ICgzNzM0NTE1NDc5MDY0NjAyKTEcMBoGA1UEAwwTTG9jYWwgUm9vdCBm\nb3IgMzM5MjCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAJymcnX29ekc\n7+MLyr8QuAzoHWznmGdDd2sITwWRjM89/21cdlHCGKSpULUNdFp9HDLWvYECtxt+\n8TuzKiQz7qAerzGUT1zI5McIjHy0e/i4xIkfiBiNeTCuB/N9QRbZlcfM80ErkaA4\ngCAFK8qZAcWkHIl6e+KaQFMPLKk9kckgAnVDHEJe8oLNCogCJ15558b65g05p9eb\n5Lg+E98hoPRTQaDwlz3CZPfTTA2EiEZInSi8qzodFCbTpJUVTbiVUH/JtVjlibbb\nsmdcx5PORK+8ZJkhLEh54AjaWOX4tB/7Tkk8stg2VBmrIARt/j4UVj7cTrIWU3bV\nm8TwHJG+YgsCAwEAAaNaMFgwDwYDVR0TAQH/BAUwAwEB/zBFBgNVHR4EPjA8oBww\nCocICgEAAP//AAAwDoIMYmVuZGVyLmxvY2FsoRwwCocICgEAAP//AAAwDoIMYmVu\nZGVyLmxvY2FsMA0GCSqGSIb3DQEBCwUAA4IBAQAMjbheffPxtSKSv9NySW+8qmHs\nn7Mb5GGyCFu+cMZSoSaabstbml+zHEFJvWz6/1E95K4F8jKhAcu/CwDf4IZrSD2+\nHee0DolVSQhZpnHgPyj7ZATz48e3aJaQPUlhCEOh0wwF4Y0N4FV0t7R6woLylYRZ\nyU1yRHUqUYpN0DWFpsPbBqgM6uUAVO2ayBFhPgWUaqkmSbZ/Nq7isGvknaTmcIwT\n6mOAFN0qFb4RGzfGJW7x6z7KCULS7qVDp6fU3tRoScHFEgRubks6jzQ1W5ooSm4o\n+NQCZDd5eFeU8PpNX7rgaYE4GPq+EEmLVCBYmdctr8QVdqJ//8Xu3+1phjDy\n-----END CERTIFICATE-----"

const INVALID_CN_ROOT = "-----BEGIN CERTIFICATE-----\nMIIBFjCBvgIJAIsu4r+jb70UMAoGCCqGSM49BAMCMBQxEjAQBgNVBAsMCVRlc3Qg\ncm9vdDAeFw0xODA3MTExODMyMzVaFw0yODA3MDgxODMyMzVaMBQxEjAQBgNVBAsM\nCVRlc3Qgcm9vdDBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABF6oDgMg0LV6YhPj\nQXaPXYCc2cIyCdqp0ROUksRz0pOLTc5iY2nraUheRUD1vRRneq7GeXOVNn7uXONg\noCGMjNwwCgYIKoZIzj0EAwIDRwAwRAIgDSiwgIn8g1lpruYH0QD1GYeoWVunfmrI\nXzZZl0eW/ugCICgOfXeZ2GGy3wIC0352BaC3a8r5AAb2XSGNe+e9wNN6\n-----END CERTIFICATE-----"

const VALID_CN_WITHOUT_SAN = "-----BEGIN CERTIFICATE-----\nMIIBJzCBzwIUB7q8t9mrDAL+UB1OFaMN5BEWFKQwCgYIKoZIzj0EAwIwFDESMBAG\nA1UECwwJVGVzdCByb290MB4XDTE4MDcxMTE4NDcyNFoXDTI4MDcwODE4NDcyNFow\nGjEYMBYGA1UEAwwPZm9vLmV4YW1wbGUuY29tMFkwEwYHKoZIzj0CAQYIKoZIzj0D\nAQcDQgAEp6Z8IjOnR38Iky1fYTUu2kVndvKXcxiwARJKGtW3b0E8uwVp9AZd/+sr\np4ULTPdFToFAeqnGHbu62bkms8pQkDAKBggqhkjOPQQDAgNHADBEAiBTbNe3WWFR\ncqUYo0sNUuoV+tCTMDJUS+0PWIW4qBqCOwIgFHdLDn5PCk9kJpfc0O2qZx03hdq0\nh7olHCpY9yMRiz0=\n-----END CERTIFICATE-----"

const ROOT_WITHOUT_SKID = "-----BEGIN CERTIFICATE-----\nMIIBbzCCARSgAwIBAgIQeCkq3C8SOX/JM5PqYTl9cDAKBggqhkjOPQQDAjASMRAw\nDgYDVQQKEwdBY21lIENvMB4XDTE5MDIwNDIyNTYzNFoXDTI5MDIwMTIyNTYzNFow\nEjEQMA4GA1UEChMHQWNtZSBDbzBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABISm\njGlTr4dLOWT+BCTm2PzWRjk1DpLcSAh+Al8eB1Nc2eBWxYIH9qPirfatvqBOA4c5\nZwycRpFoaw6O+EmXnVujTDBKMA4GA1UdDwEB/wQEAwICpDATBgNVHSUEDDAKBggr\nBgEFBQcDATAPBgNVHRMBAf8EBTADAQH/MBIGA1UdEQQLMAmCB2V4YW1wbGUwCgYI\nKoZIzj0EAwIDSQAwRgIhAMaBYWFCjTfn0MNyQ0QXvYT/iIFompkIqzw6wB7qjLrA\nAiEA3sn65V7G4tsjZEOpN0Jykn9uiTjqniqn/S/qmv8gIec=\n-----END CERTIFICATE-----"

const LEAF_WITH_AKID = "-----BEGIN CERTIFICATE-----\nMIIBjTCCATSgAwIBAgIRAPCKYvADhKLPaWOtcTu2XYwwCgYIKoZIzj0EAwIwEjEQ\nMA4GA1UEChMHQWNtZSBDbzAeFw0xOTAyMDQyMzA2NTJaFw0yOTAyMDEyMzA2NTJa\nMBMxETAPBgNVBAoTCEFjbWUgTExDMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE\nWk5N+/8X97YT6ClFNIE5/4yc2YwKn921l0wrIJEcT2u+Uydm7EqtCJNtZjYMAnBd\nAcp/wynpTwC6tBTsxcM0s6NqMGgwDgYDVR0PAQH/BAQDAgWgMBMGA1UdJQQMMAoG\nCCsGAQUFBwMBMAwGA1UdEwEB/wQCMAAwHwYDVR0jBBgwFoAUwitfkXg0JglCjW9R\nssWvTAveakIwEgYDVR0RBAswCYIHZXhhbXBsZTAKBggqhkjOPQQDAgNHADBEAiBk\n4LpWiWPOIl5PIhX9PDVkmjpre5oyoH/3aYwG8ABYuAIgCeSfbYueOOG2AdXuMqSU\nZZMqeJS7JldLx91sPUArY5A=\n-----END CERTIFICATE-----"

const ROOT_MATCHING_SKID_MISMATCHING_SUBJECT = "-----BEGIN CERTIFICATE-----\nMIIBQjCB6aADAgECAgEAMAoGCCqGSM49BAMCMBExDzANBgNVBAMTBlJvb3QgQTAe\nFw0wOTExMTAyMzAwMDBaFw0xOTExMDgyMzAwMDBaMBExDzANBgNVBAMTBlJvb3Qg\nQTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABPK4p1uXq2aAeDtKDHIokg2rTcPM\n2gq3N9Y96wiW6/7puBK1+INEW//cO9x6FpzkcsHw/TriAqy4sck/iDAvf9WjMjAw\nMA8GA1UdJQQIMAYGBFUdJQAwDwYDVR0TAQH/BAUwAwEB/zAMBgNVHQ4EBQQDAQID\nMAoGCCqGSM49BAMCA0gAMEUCIQDgtAp7iVHxMnKxZPaLQPC+Tv2r7+DJc88k2SKH\nMPs/wQIgFjjNvBoQEl7vSHTcRGCCcFMdlN4l0Dqc9YwGa9fyrQs=\n-----END CERTIFICATE-----"

const ROOT_MISMATCHING_SKID_MATCHING_SUBJECT = "-----BEGIN CERTIFICATE-----\nMIIBNDCB26ADAgECAgEAMAoGCCqGSM49BAMCMBExDzANBgNVBAMTBlJvb3QgQjAe\nFw0wOTExMTAyMzAwMDBaFw0xOTExMDgyMzAwMDBaMBExDzANBgNVBAMTBlJvb3Qg\nQjBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABI1YRFcIlkWzm9BdEVrIsEQJ2dT6\nqiW8/WV9GoIhmDtX9SEDHospc0Cgm+TeD2QYW2iMrS5mvNe4GSw0Jezg/bOjJDAi\nMA8GA1UdJQQIMAYGBFUdJQAwDwYDVR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAgNI\nADBFAiEAukWOiuellx8bugRiwCS5XQ6IOJ1SZcjuZxj76WojwxkCIHqa71qNw8FM\nDtA5yoL9M2pDFF6ovFWnaCe+KlzSwAW/\n-----END CERTIFICATE-----"

const LEAF_MATCHING_AKID_MATCHING_ISSUER = "-----BEGIN CERTIFICATE-----\nMIIBNTCB26ADAgECAgEAMAoGCCqGSM49BAMCMBExDzANBgNVBAMTBlJvb3QgQjAe\nFw0wOTExMTAyMzAwMDBaFw0xOTExMDgyMzAwMDBaMA8xDTALBgNVBAMTBExlYWYw\nWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAASNWERXCJZFs5vQXRFayLBECdnU+qol\nvP1lfRqCIZg7V/UhAx6LKXNAoJvk3g9kGFtojK0uZrzXuBksNCXs4P2zoyYwJDAO\nBgNVHSMEBzAFgAMBAgMwEgYDVR0RBAswCYIHZXhhbXBsZTAKBggqhkjOPQQDAgNJ\nADBGAiEAnV9XV7a4h0nfJB8pWv+pBUXRlRFA2uZz3mXEpee8NYACIQCWa+wL70GL\nePBQCV1F9sE2q4ZrnsT9TZoNrSe/bMDjzA==\n-----END CERTIFICATE-----"

let unknown_authority_error_tests: [struct { name: string, cert: string, expected: string }] = [struct { name: string, cert: string, expected: string } { name: "self-signed, cn", cert: SELF_SIGNED_WITH_COMMON_NAME, expected: "x509: certificate signed by unknown authority (possibly because of \"empty\" while trying to verify candidate authority certificate \"test\")" }, struct { name: string, cert: string, expected: string } { name: "self-signed, no cn, org", cert: SELF_SIGNED_NO_COMMON_NAME_WITH_ORG_NAME, expected: "x509: certificate signed by unknown authority (possibly because of \"empty\" while trying to verify candidate authority certificate \"ca\")" }, struct { name: string, cert: string, expected: string } { name: "self-signed, no cn, no org", cert: SELF_SIGNED_NO_COMMON_NAME_NO_ORG_NAME, expected: "x509: certificate signed by unknown authority (possibly because of \"empty\" while trying to verify candidate authority certificate \"serial:0\")" }]

export function test_unknown_authority_error(mutable t: &testing::T) {
    for (i, tt) in unknown_authority_error_tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (der, _) = pem::decode(tt.cert as [byte])
            if der == nil {
                t.common.fatalf("#%d: Unable to decode PEM block", i)
            }
            let (c, err) = parse_certificate(der.bytes)
            if err != nil {
                t.common.fatalf("#%d: Unable to parse certificate -> %v", i, err)
            }
            let uae = &UnknownAuthorityError { cert: c, hint_err: fmt::errorf("empty"), hint_cert: c }
            let actual = uae.error()
            if actual != tt.expected {
                t.common.errorf("#%d: UnknownAuthorityError.Error() response invalid actual: %s expected: %s", i, actual, tt.expected)
            }
        })
    }
}

const SELF_SIGNED_WITH_COMMON_NAME = "-----BEGIN CERTIFICATE-----\nMIIDCjCCAfKgAwIBAgIBADANBgkqhkiG9w0BAQsFADAaMQswCQYDVQQKEwJjYTEL\nMAkGA1UEAxMCY2EwHhcNMTYwODI4MTcwOTE4WhcNMjEwODI3MTcwOTE4WjAcMQsw\nCQYDVQQKEwJjYTENMAsGA1UEAxMEdGVzdDCCASIwDQYJKoZIhvcNAQEBBQADggEP\nADCCAQoCggEBAOH55PfRsbvmcabfLLko1w/yuapY/hk13Cgmc3WE/Z1ZStxGiVxY\ngQVH9n4W/TbUsrep/TmcC4MV7xEm5252ArcgaH6BeQ4QOTFj/6Jx0RT7U/ix+79x\n8RRysf7OlzNpGIctwZEM7i/G+0ZfqX9ULxL/EW9tppSxMX1jlXZQarnU7BERL5cH\n+G2jcbU9H28FXYishqpVYE9L7xrXMm61BAwvGKB0jcVW6JdhoAOSfQbbgp7JjIlq\nczXqUsv1UdORO/horIoJptynTvuARjZzyWatya6as7wyOgEBllE6BjPK9zpn+lp3\ntQ8dwKVqm/qBPhIrVqYG/Ec7pIv8mJfYabMCAwEAAaNZMFcwDgYDVR0PAQH/BAQD\nAgOoMB0GA1UdJQQWMBQGCCsGAQUFBwMCBggrBgEFBQcDATAMBgNVHRMBAf8EAjAA\nMAoGA1UdDgQDBAEAMAwGA1UdIwQFMAOAAQAwDQYJKoZIhvcNAQELBQADggEBAAAM\nXMFphzq4S5FBcRdB2fRrmcoz+jEROBWvIH/1QUJeBEBz3ZqBaJYfBtQTvqCA5Rjw\ndxyIwVd1W3q3aSulM0tO62UCU6L6YeeY/eq8FmpD7nMJo7kCrXUUAMjxbYvS3zkT\nv/NErK6SgWnkQiPJBZNX1Q9+aSbLT/sbaCTdbWqcGNRuLGJkmqfIyoxRt0Hhpqsx\njP5cBaVl50t4qoCuVIE9cOucnxYXnI7X5HpXWvu8Pfxo4SwVjb1az8Fk5s8ZnxGe\nfPB6Q3L/pKBe0SEe5GywpwtokPLB3lAygcuHbxp/1FlQ1NQZqq+vgXRIla26bNJf\nIuYkJwt6w+LH/9HZgf8=\n-----END CERTIFICATE-----"

const SELF_SIGNED_NO_COMMON_NAME_WITH_ORG_NAME = "-----BEGIN CERTIFICATE-----\nMIIC+zCCAeOgAwIBAgIBADANBgkqhkiG9w0BAQsFADAaMQswCQYDVQQKEwJjYTEL\nMAkGA1UEAxMCY2EwHhcNMTYwODI4MTgxMzQ4WhcNMjEwODI3MTgxMzQ4WjANMQsw\nCQYDVQQKEwJjYTCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAL5EjrUa\n7EtOMxWiIgTzp2FlQvncPsG329O3l3uNGnbigb8TmNMw2M8UhoDjd84pnU5RAfqd\n8t5TJyw/ybnIKBN131Q2xX+gPQ0dFyMvcO+i1CUgCxmYZomKVA2MXO1RD1hLTYGS\ngOVjc3no3MBwd8uVQp0NStqJ1QvLtNG4Uy+B28qe+ZFGGbjGqx8/CU4A8Szlpf7/\nxAZR8w5qFUUlpA2LQYeHHJ5fQVXw7kyL1diNrKNi0G3qcY0IrBh++hT+hnEEXyXu\ng8a0Ux18hoE8D6rAr34rCZl6AWfqW5wjwm+N5Ns2ugr9U4N8uCKJYMPHb2CtdubU\n46IzVucpTfGLdaMCAwEAAaNZMFcwDgYDVR0PAQH/BAQDAgOoMB0GA1UdJQQWMBQG\nCCsGAQUFBwMCBggrBgEFBQcDATAMBgNVHRMBAf8EAjAAMAoGA1UdDgQDBAEAMAwG\nA1UdIwQFMAOAAQAwDQYJKoZIhvcNAQELBQADggEBAEn5SgVpJ3zjsdzPqK7Qd/sB\nbYd1qtPHlrszjhbHBg35C6mDgKhcv4o6N+fuC+FojZb8lIxWzJtvT9pQbfy/V6u3\nwOb816Hm71uiP89sioIOKCvSAstj/p9doKDOUaKOcZBTw0PS2m9eja8bnleZzBvK\nrD8cNkHf74v98KvBhcwBlDifVzmkWzMG6TL1EkRXUyLKiWgoTUFSkCDV927oXXMR\nDKnszq+AVw+K8hbeV2A7GqT7YfeqOAvSbatTDnDtKOPmlCnQui8A149VgZzXv7eU\n29ssJSqjUPyp58dlV6ZuynxPho1QVZUOQgnJToXIQ3/5vIvJRXy52GJCs4/Gh/w=\n-----END CERTIFICATE-----"

const SELF_SIGNED_NO_COMMON_NAME_NO_ORG_NAME = "-----BEGIN CERTIFICATE-----\nMIIC7jCCAdagAwIBAgIBADANBgkqhkiG9w0BAQsFADAaMQswCQYDVQQKEwJjYTEL\nMAkGA1UEAxMCY2EwHhcNMTYwODI4MTgxOTQ1WhcNMjEwODI3MTgxOTQ1WjAAMIIB\nIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAp3E+Jl6DpgzogHUW/i/AAcCM\nfnNJLOamNVKFGmmxhb4XTHxRaWoTzrlsyzIMS0WzivvJeZVe6mWbvuP2kZanKgIz\n35YXRTR9HbqkNTMuvnpUESzWxbGWE2jmt2+a/Jnz89FS4WIYRhF7nI2z8PvZOfrI\n2gETTT2tEpoF2S4soaYfm0DBeT8K0/rogAaf+oeUS6V+v3miRcAooJgpNJGu9kqm\nS0xKPn1RCFVjpiRd6YNS0xZirjYQIBMFBvoSoHjaOdgJptNRBprYPOxVJ/ItzGf0\nkPmzPFCx2tKfxV9HLYBPgxi+fP3IIx8aIYuJn8yReWtYEMYU11hDPeAFN5Gm+wID\nAQABo1kwVzAOBgNVHQ8BAf8EBAMCA6gwHQYDVR0lBBYwFAYIKwYBBQUHAwIGCCsG\nAQUFBwMBMAwGA1UdEwEB/wQCMAAwCgYDVR0OBAMEAQAwDAYDVR0jBAUwA4ABADAN\nBgkqhkiG9w0BAQsFAAOCAQEATZVOFeiCpPM5QysToLv+8k7Rjoqt6L5IxMUJGEpq\n4ENmldmwkhEKr9VnYEJY3njydnnTm97d9vOfnLj9nA9wMBODeOO3KL2uJR2oDnmM\n9z1NSe2aQKnyBb++DM3ZdikpHn/xEpGV19pYKFQVn35x3lpPh2XijqRDO/erKemb\nw67CoNRb81dy+4Q1lGpA8ORoLWh5fIq2t2eNGc4qB8vlTIKiESzAwu7u3sRfuWQi\n4R+gnfLd37FWflMHwztFbVTuNtPOljCX0LN7KcuoXYlr05RhQrmoN7fQHsrZMNLs\n8FVjHdKKu+uPstwd04Uy4BR/H2y1yerN9j/L6ZkMl98iiA==\n-----END CERTIFICATE-----"

const CRITICAL_EXT_ROOT = "-----BEGIN CERTIFICATE-----\nMIIBqzCCAVGgAwIBAgIJAJ+mI/85cXApMAoGCCqGSM49BAMCMB0xDDAKBgNVBAoT\nA09yZzENMAsGA1UEAxMEUm9vdDAeFw0xNTAxMDEwMDAwMDBaFw0yNTAxMDEwMDAw\nMDBaMB0xDDAKBgNVBAoTA09yZzENMAsGA1UEAxMEUm9vdDBZMBMGByqGSM49AgEG\nCCqGSM49AwEHA0IABJGp9joiG2QSQA+1FczEDAsWo84rFiP3GTL+n+ugcS6TyNib\ngzMsdbJgVi+a33y0SzLZxB+YvU3/4KTk8yKLC+2jejB4MA4GA1UdDwEB/wQEAwIC\nBDAdBgNVHSUEFjAUBggrBgEFBQcDAQYIKwYBBQUHAwIwDwYDVR0TAQH/BAUwAwEB\n/zAZBgNVHQ4EEgQQQDfXAftAL7gcflQEJ4xZATAbBgNVHSMEFDASgBBAN9cB+0Av\nuBx+VAQnjFkBMAoGCCqGSM49BAMCA0gAMEUCIFeSV00fABFceWR52K+CfIgOHotY\nFizzGiLB47hGwjMuAiEA8e0um2Kr8FPQ4wmFKaTRKHMaZizCGl3m+RG5QsE1KWo=\n-----END CERTIFICATE-----"

const CRITICAL_EXT_INTERMEDIATE = "-----BEGIN CERTIFICATE-----\nMIIBszCCAVmgAwIBAgIJAL2kcGZKpzVqMAoGCCqGSM49BAMCMB0xDDAKBgNVBAoT\nA09yZzENMAsGA1UEAxMEUm9vdDAeFw0xNTAxMDEwMDAwMDBaFw0yNTAxMDEwMDAw\nMDBaMCUxDDAKBgNVBAoTA09yZzEVMBMGA1UEAxMMSW50ZXJtZWRpYXRlMFkwEwYH\nKoZIzj0CAQYIKoZIzj0DAQcDQgAESqVq92iPEq01cL4o99WiXDc5GZjpjNlzMS1n\nrk8oHcVDp4tQRRQG3F4A6dF1rn/L923ha3b0fhDLlAvXZB+7EKN6MHgwDgYDVR0P\nAQH/BAQDAgIEMB0GA1UdJQQWMBQGCCsGAQUFBwMBBggrBgEFBQcDAjAPBgNVHRMB\nAf8EBTADAQH/MBkGA1UdDgQSBBCMGmiotXbbXVd7H40UsgajMBsGA1UdIwQUMBKA\nEEA31wH7QC+4HH5UBCeMWQEwCgYIKoZIzj0EAwIDSAAwRQIhAOhhNRb6KV7h3wbE\ncdap8bojzvUcPD78fbsQPCNw1jPxAiBOeAJhlTwpKn9KHpeJphYSzydj9NqcS26Y\nxXbdbm27KQ==\n-----END CERTIFICATE-----"

const CRITICAL_EXT_LEAF_WITH_EXT = "-----BEGIN CERTIFICATE-----\nMIIBxTCCAWugAwIBAgIJAJZAUtw5ccb1MAoGCCqGSM49BAMCMCUxDDAKBgNVBAoT\nA09yZzEVMBMGA1UEAxMMSW50ZXJtZWRpYXRlMB4XDTE1MDEwMTAwMDAwMFoXDTI1\nMDEwMTAwMDAwMFowJDEMMAoGA1UEChMDT3JnMRQwEgYDVQQDEwtleGFtcGxlLmNv\nbTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABF3ABa2+B6gUyg6ayCaRQWYY/+No\n6PceLqEavZNUeVNuz7bS74Toy8I7R3bGMkMgbKpLSPlPTroAATvebTXoBaijgYQw\ngYEwDgYDVR0PAQH/BAQDAgWgMB0GA1UdJQQWMBQGCCsGAQUFBwMBBggrBgEFBQcD\nAjAMBgNVHRMBAf8EAjAAMBkGA1UdDgQSBBBRNtBL2vq8nCV3qVp7ycxMMBsGA1Ud\nIwQUMBKAEIwaaKi1dttdV3sfjRSyBqMwCgYDUQMEAQH/BAAwCgYIKoZIzj0EAwID\nSAAwRQIgVjy8GBgZFiagexEuDLqtGjIRJQtBcf7lYgf6XFPH1h4CIQCT6nHhGo6E\nI+crEm4P5q72AnA/Iy0m24l7OvLuXObAmg==\n-----END CERTIFICATE-----"

const CRITICAL_EXT_INTERMEDIATE_WITH_EXT = "-----BEGIN CERTIFICATE-----\nMIIB2TCCAX6gAwIBAgIIQD3NrSZtcUUwCgYIKoZIzj0EAwIwHTEMMAoGA1UEChMD\nT3JnMQ0wCwYDVQQDEwRSb290MB4XDTE1MDEwMTAwMDAwMFoXDTI1MDEwMTAwMDAw\nMFowPTEMMAoGA1UEChMDT3JnMS0wKwYDVQQDEyRJbnRlcm1lZGlhdGUgd2l0aCBD\ncml0aWNhbCBFeHRlbnNpb24wWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAQtnmzH\nmcRm10bdDBnJE7xQEJ25cLCL5okuEphRR0Zneo6+nQZikoh+UBbtt5GV3Dms7LeP\noF5HOplYDCd8wi/wo4GHMIGEMA4GA1UdDwEB/wQEAwICBDAdBgNVHSUEFjAUBggr\nBgEFBQcDAQYIKwYBBQUHAwIwDwYDVR0TAQH/BAUwAwEB/zAZBgNVHQ4EEgQQKxdv\nUuQZ6sO3XvBsxgNZ3zAbBgNVHSMEFDASgBBAN9cB+0AvuBx+VAQnjFkBMAoGA1ED\nBAEB/wQAMAoGCCqGSM49BAMCA0kAMEYCIQCQzTPd6XKex+OAPsKT/1DsoMsg8vcG\nc2qZ4Q0apT/kvgIhAKu2TnNQMIUdcO0BYQIl+Uhxc78dc9h4lO+YJB47pHGx\n-----END CERTIFICATE-----"

const CRITICAL_EXT_LEAF = "-----BEGIN CERTIFICATE-----\nMIIBzzCCAXWgAwIBAgIJANoWFIlhCI9MMAoGCCqGSM49BAMCMD0xDDAKBgNVBAoT\nA09yZzEtMCsGA1UEAxMkSW50ZXJtZWRpYXRlIHdpdGggQ3JpdGljYWwgRXh0ZW5z\naW9uMB4XDTE1MDEwMTAwMDAwMFoXDTI1MDEwMTAwMDAwMFowJDEMMAoGA1UEChMD\nT3JnMRQwEgYDVQQDEwtleGFtcGxlLmNvbTBZMBMGByqGSM49AgEGCCqGSM49AwEH\nA0IABG1Lfh8A0Ho2UvZN5H0+ONil9c8jwtC0y0xIZftyQE+Fwr9XwqG3rV2g4M1h\nGnJa9lV9MPHg8+b85Hixm0ZSw7SjdzB1MA4GA1UdDwEB/wQEAwIFoDAdBgNVHSUE\nFjAUBggrBgEFBQcDAQYIKwYBBQUHAwIwDAYDVR0TAQH/BAIwADAZBgNVHQ4EEgQQ\nUNhY4JhezH9gQYqvDMWrWDAbBgNVHSMEFDASgBArF29S5Bnqw7de8GzGA1nfMAoG\nCCqGSM49BAMCA0gAMEUCIQClA3d4tdrDu9Eb5ZBpgyC+fU1xTZB0dKQHz6M5fPZA\n2AIgN96lM+CPGicwhN24uQI6flOsO3H0TJ5lNzBYLtnQtlc=\n-----END CERTIFICATE-----"

export function test_valid_hostname(mutable t: &testing::T) {
    let tests: [struct { host: string, valid_input: boolean, valid_pattern: boolean }] = [
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "example.com", valid_input: true, valid_pattern: true },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "eXample123-.com", valid_input: true, valid_pattern: true },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "-eXample123-.com" },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "" },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "." },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "example..com" },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: ".example.com" },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "example.com.", valid_input: true },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "*.example.com." },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "*.example.com", valid_pattern: true },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "*foo.example.com" },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "foo.*.example.com" },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "exa_mple.com", valid_input: true, valid_pattern: true },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "foo,bar" },
        struct { host: string, valid_input: boolean, valid_pattern: boolean } { host: "project-dev:us-central1:main" }
    ]
    for tt in tests {
        {
            let got = valid_hostname_pattern(tt.host)
            if got != tt.valid_pattern {
                t.common.errorf("validHostnamePattern(%q) = %v, want %v", tt.host, got, tt.valid_pattern)
            }
        }
        {
            let got = valid_hostname_input(tt.host)
            if got != tt.valid_input {
                t.common.errorf("validHostnameInput(%q) = %v, want %v", tt.host, got, tt.valid_input)
            }
        }
    }
}

function generate_cert(cn: string, is_ca: boolean, mutable issuer: &Certificate, mutable issuer_key: crypto::PrivateKey, mutable priv: crypto::PrivateKey) -> (&Certificate, crypto::PrivateKey, Error) {
    if priv == nil {
        let mutable err: Error = nil
        (priv, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
        if err != nil {
            return (nil, nil, err)
        }
    }
    let serial_number_limit = (&big::Int {}).lsh(big::new_int(1), 128)
    let (serial_number, _) = rand::int(rand::reader, serial_number_limit)
    let template = &Certificate {
        serial_number: serial_number,
        subject: pkix::Name { common_name: cn },
        not_before: time::now().add(-1 * time::HOUR),
        not_after: time::now().add(24 * time::HOUR),
        dns_names: [rand::text()],
        key_usage: KEY_USAGE_KEY_ENCIPHERMENT | KEY_USAGE_DIGITAL_SIGNATURE | KEY_USAGE_CERT_SIGN,
        ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
        basic_constraints_valid: true,
        is_ca: is_ca,
    }
    if issuer == nil {
        issuer = template
        issuer_key = priv
    }
    let (der_bytes, mutable err) = create_certificate(rand::reader, template, issuer, (assert_as<crypto::Signer>(priv)).public(), issuer_key)
    if err != nil {
        return (nil, nil, err)
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(der_bytes)
    if err != nil {
        return (nil, nil, err)
    }
    return (cert, priv, nil)
}

export function test_pathological_chains(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping generation of a long chains of certificates in short mode")
    }
    for test in [struct { same_subject: boolean, same_key: boolean } { same_subject: false, same_key: false }, struct { same_subject: boolean, same_key: boolean } { same_subject: true, same_key: false }, struct { same_subject: boolean, same_key: boolean } { same_subject: false, same_key: true }, struct { same_subject: boolean, same_key: boolean } { same_subject: true, same_key: true }] {
        t.run(fmt::sprintf("sameSubject=%t,sameKey=%t", test.same_subject, test.same_key), function(mutable t: &testing::T) {
            let mutable intermediates = new_cert_pool()
            let mutable intermediate_key: crypto::PrivateKey = nil
            if test.same_key {
                let mutable err: Error = nil
                (intermediate_key, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable leaf_signer: crypto::PrivateKey = nil
            let mutable intermediate: &Certificate = nil
            for i in 0..<100 {
                let mutable cn = "Intermediate CA"
                if not test.same_subject {
                    cn += fmt::sprintf(" #%d", i)
                }
                let mutable err: Error = nil
                (intermediate, leaf_signer, err) = generate_cert(cn, true, intermediate, leaf_signer, intermediate_key)
                if err != nil {
                    t.common.fatal(err)
                }
                intermediates.add_cert(intermediate)
            }
            let (mutable leaf, _, mutable err) = generate_cert("Leaf", false, intermediate, leaf_signer, nil)
            if err != nil {
                t.common.fatal(err)
            }
            let start = time::now()
            (_, err) = leaf.verify(VerifyOptions { roots: new_cert_pool(), intermediates: intermediates })
            t.common.logf("verification took %v", time::since(start))
        })
    }
}

export function test_system_roots_error(mutable t: &testing::T) {
    if runtime::GOOS == "windows" or runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        t.common.skip("Windows and darwin do not use (or support) systemRoots")
    }
    defer function(old_system_roots: &CertPool) {
        system_roots = old_system_roots
    }(system_roots_pool())
    let mutable opts = VerifyOptions { intermediates: new_cert_pool(), dns_name: "www.google.com", current_time: time::unix(1677615892, 0) }
    {
        let ok = opts.intermediates.append_certs_from_pem(GTS_INTERMEDIATE as [byte])
        if not ok {
            t.common.fatalf("failed to parse intermediate")
        }
    }
    let (mutable leaf, mutable err) = certificate_from_pem(GOOGLE_LEAF)
    if err != nil {
        t.common.fatalf("failed to parse leaf: %v", err)
    }
    system_roots = nil
    (_, err) = leaf.verify(opts)
    {
        let (_, ok) = try_as<SystemRootsError>(err)
        if not ok {
            t.common.errorf("error was not SystemRootsError: %v", err)
        }
    }
}

export function test_system_roots_error_unwrap(mutable t: &testing::T) {
    let err1 = errors::new("err1")
    let err = SystemRootsError { err: err1 }
    if not errors::is(err, err1) {
        t.common.error("errors.Is failed, wanted success")
    }
}

function macos_major_version(t: &testing::T) -> (integer, Error) {
    let mutable cmd = testenv::command(t, "sw_vers", "-productVersion")
    let (out, mutable err) = cmd.output()
    if err != nil {
        {
            let (ee, ok) = try_as<&exec::ExitError>(err)
            if ok and ee.stderr.length() > 0 {
                return (0, fmt::errorf("%v: %v\n%s", cmd, err, ee.stderr))
            }
        }
        return (0, fmt::errorf("%v: %v", cmd, err))
    }
    let (before, _, ok) = strings::cut(out as string, ".")
    let mutable major: integer = 0
    (major, err) = strconv::atoi(before)
    if not ok or err != nil {
        return (0, fmt::errorf("%v: unexpected output: %q", cmd, out))
    }
    return (major, nil)
}

export function test_issue51759(mutable t: &testing::T) {
    if runtime::GOOS != "darwin" {
        t.common.skip("only affects darwin")
    }
    testenv::must_have_exec_path(t, "sw_vers")
    {
        let (vers, err) = macos_major_version(t)
        if err != nil {
            {
                let builder = testenv::builder()
                if builder != "" {
                    t.common.fatalf("unable to determine macOS version: %s", err)
                } else {
                    t.common.skip("unable to determine macOS version")
                }
            }
        } else if vers < 11 {
            t.common.skip("behavior only enforced in macOS 11 and after")
        }
    }
    // BAD_CERT_DATA contains a cert that we parse as valid
    // but that macOS SecCertificateCreateWithData rejects.
    const BAD_CERT_DATA = "0\x82\x01U0\x82\x01\a\xa0\x03\x02\x01\x02\x02\x01\x020\x05\x06\x03+ep0R1P0N\x06\x03U\x04\x03\x13Gderpkey8dc58100b2493614ee1692831a461f3f4dd3f9b3b088e244f887f81b4906ac260\x1e\x17\r220112235755Z\x17\r220313235755Z0R1P0N\x06\x03U\x04\x03\x13Gderpkey8dc58100b2493614ee1692831a461f3f4dd3f9b3b088e244f887f81b4906ac260*0\x05\x06\x03+ep\x03!\x00bA\xd8e\xadW\xcb\xefZ\x89\xb5\"\x1eR\x9d\xba\x0e:\x1042Q@\u007f\xbd\xfb{ks\x04\xd1£\x020\x000\x05\x06\x03+ep\x03A\x00[\xa7\x06y\x86(\x94\x97\x9eLwA\x00\x01x\xaa\xbc\xbd Ê]\n(΅!ف0\xf5\x9a%I\x19<\xffo\xf1\xeaaf@\xb1\xa7\xaf\xfd\xe9R\xc7\x0f\x8d&\xd5\xfc\x0f;Ϙ\x82\x84a\xbc\r"
    let (mutable bad_cert, mutable err) = parse_certificate(BAD_CERT_DATA as [byte])
    if err != nil {
        t.common.fatal(err)
    }
    t.run("leaf", function(mutable t: &testing::T) {
        let opts = VerifyOptions {}
        let expected_err = "invalid leaf certificate"
        (_, err) = bad_cert.verify(opts)
        if err == nil or err.error() != expected_err {
            t.common.fatalf("unexpected error: want %q, got %q", expected_err, err)
        }
    })
    let mutable good_cert: &Certificate = nil
    (good_cert, err) = certificate_from_pem(GOOGLE_LEAF)
    if err != nil {
        t.common.fatal(err)
    }
    t.run("intermediate", function(mutable t: &testing::T) {
        let mutable opts = VerifyOptions { intermediates: new_cert_pool() }
        opts.intermediates.add_cert(bad_cert)
        let expected_err = "SecCertificateCreateWithData: invalid certificate"
        (_, err) = good_cert.verify(opts)
        if err == nil or err.error() != expected_err {
            t.common.fatalf("unexpected error: want %q, got %q", expected_err, err)
        }
    })
}

struct TrustGraphEdge {
    export issuer: string,
    export subject: string,
    export type: integer,
    export mutate_template: (&Certificate) -> unit,
    export constraint: ([&Certificate]) -> Error,
}

struct RootDescription {
    export subject: string,
    export mutate_template: (&Certificate) -> unit,
    export constraint: ([&Certificate]) -> Error,
}

struct TrustGraphDescription {
    export roots: [RootDescription],
    export leaf: string,
    export graph: [TrustGraphEdge],
}

function gen_cert_edge(mutable t: &testing::T, subject: string, key: crypto::Signer, mutate_tmpl: (&Certificate) -> unit, cert_type: integer, mutable issuer: &Certificate, mutable signer: crypto::Signer) -> &Certificate {
    t.common.helper()
    let (serial, mutable err) = rand::int(rand::reader, big::new_int(100))
    if err != nil {
        t.common.fatalf("failed to generate test serial: %s", err)
    }
    let mutable tmpl = &Certificate {
        serial_number: serial,
        subject: pkix::Name { common_name: subject },
        not_before: time::now().add(-time::HOUR),
        not_after: time::now().add(time::HOUR),
    }
    if cert_type == ROOT_CERTIFICATE or cert_type == INTERMEDIATE_CERTIFICATE {
        (tmpl.is_ca, tmpl.basic_constraints_valid) = (true, true)
        tmpl.key_usage = KEY_USAGE_CERT_SIGN
    } else if cert_type == LEAF_CERTIFICATE {
        tmpl.dns_names = ["localhost"]
    }
    if mutate_tmpl != nil {
        mutate_tmpl(tmpl)
    }
    if cert_type == ROOT_CERTIFICATE {
        issuer = tmpl
        signer = key
    }
    let mutable d: [byte] = nil
    (d, err) = create_certificate(rand::reader, tmpl, issuer, key.public(), signer)
    if err != nil {
        t.common.fatalf("failed to generate test cert: %s", err)
    }
    let mutable c: &Certificate = nil
    (c, err) = parse_certificate(d)
    if err != nil {
        t.common.fatalf("failed to parse test cert: %s", err)
    }
    return c
}

function build_trust_graph(mutable t: &testing::T, d: TrustGraphDescription) -> (&CertPool, &CertPool, &Certificate) {
    t.common.helper()
    let mutable certs = ({string: &Certificate})::new()
    let mutable keys = ({string: crypto::Signer})::new()
    let mutable root_pool = new_cert_pool()
    for r in d.roots {
        let (k, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
        if err != nil {
            t.common.fatalf("failed to generate test key: %s", err)
        }
        let root = gen_cert_edge(t, r.subject, k, r.mutate_template, ROOT_CERTIFICATE, nil, nil)
        if r.constraint != nil {
            root_pool.add_cert_with_constraint(root, r.constraint)
        } else {
            root_pool.add_cert(root)
        }
        certs[r.subject] = root
        keys[r.subject] = k
    }
    let mutable intermediate_pool = new_cert_pool()
    let mutable leaf: &Certificate = nil
    for e in d.graph {
        let (issuer_cert, mutable ok) = certs[e.issuer]
        if not ok {
            t.common.fatalf("unknown issuer %s", e.issuer)
        }
        let mutable issuer_key: crypto::Signer = nil
        (issuer_key, ok) = keys[e.issuer]
        if not ok {
            t.common.fatalf("unknown issuer %s", e.issuer)
        }
        let mutable k: crypto::Signer = nil
        (k, ok) = keys[e.subject]
        if not ok {
            let mutable err: Error = nil
            (k, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
            if err != nil {
                t.common.fatalf("failed to generate test key: %s", err)
            }
            keys[e.subject] = k
        }
        let cert = gen_cert_edge(t, e.subject, k, e.mutate_template, e.type, issuer_cert, issuer_key)
        certs[e.subject] = cert
        if e.subject == d.leaf {
            leaf = cert
        } else {
            if e.constraint != nil {
                intermediate_pool.add_cert_with_constraint(cert, e.constraint)
            } else {
                intermediate_pool.add_cert(cert)
            }
        }
    }
    return (root_pool, intermediate_pool, leaf)
}

function chains_to_strings(chains: [[&Certificate]]) -> [string] {
    let mutable chain_strings = []
    for chain in chains {
        let mutable names = []
        for c in chain {
            names = names.appending(c.subject.string())
        }
        chain_strings = chain_strings.appending(strings::join(names, " -> "))
    }
    slices::sort(chain_strings)
    return chain_strings
}

export function test_path_building(mutable t: &testing::T) {
    let tests: [struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string }] = [struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "bad EKU", graph: TrustGraphDescription { roots: [RootDescription { subject: "root" }], leaf: "leaf", graph: [TrustGraphEdge { issuer: "root", subject: "inter a", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "root", subject: "inter c", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "inter c", subject: "inter a", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "inter a", subject: "inter c", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge {
        issuer: "inter c",
        subject: "inter b",
        type: INTERMEDIATE_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.ext_key_usage = [EXT_KEY_USAGE_CODE_SIGNING]
        },
    }, TrustGraphEdge { issuer: "inter a", subject: "inter b", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "inter b", subject: "leaf", type: LEAF_CERTIFICATE }] }, expected_chains: ["CN=leaf -> CN=inter b -> CN=inter a -> CN=inter c -> CN=root", "CN=leaf -> CN=inter b -> CN=inter a -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "bad EKU", graph: TrustGraphDescription { roots: [RootDescription { subject: "root" }], leaf: "leaf", graph: [TrustGraphEdge { issuer: "root", subject: "inter a", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "root", subject: "inter c", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "inter c", subject: "inter a", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "inter a", subject: "inter c", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge {
        issuer: "inter c",
        subject: "inter b",
        type: INTERMEDIATE_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.permitted_dns_domains = ["good"]
            t.dns_names = ["bad"]
        },
    }, TrustGraphEdge { issuer: "inter a", subject: "inter b", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "inter b", subject: "leaf", type: LEAF_CERTIFICATE }] }, expected_chains: ["CN=leaf -> CN=inter b -> CN=inter a -> CN=inter c -> CN=root", "CN=leaf -> CN=inter b -> CN=inter a -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "all paths", graph: TrustGraphDescription { roots: [RootDescription { subject: "root" }], leaf: "leaf", graph: [
        TrustGraphEdge { issuer: "root", subject: "inter a", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter a", subject: "inter b", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter a", subject: "inter c", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter b", subject: "inter c", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter c", subject: "leaf", type: LEAF_CERTIFICATE }
    ] }, expected_chains: ["CN=leaf -> CN=inter c -> CN=inter a -> CN=root", "CN=leaf -> CN=inter c -> CN=inter b -> CN=inter a -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "ignore cross-sig loops", graph: TrustGraphDescription { roots: [RootDescription { subject: "root" }], leaf: "leaf", graph: [
        TrustGraphEdge { issuer: "root", subject: "inter a", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "root", subject: "inter c", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter c", subject: "inter a", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter a", subject: "inter c", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter c", subject: "inter b", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter a", subject: "inter b", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter b", subject: "leaf", type: LEAF_CERTIFICATE }
    ] }, expected_chains: ["CN=leaf -> CN=inter b -> CN=inter a -> CN=inter c -> CN=root", "CN=leaf -> CN=inter b -> CN=inter a -> CN=root", "CN=leaf -> CN=inter b -> CN=inter c -> CN=inter a -> CN=root", "CN=leaf -> CN=inter b -> CN=inter c -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "leaf with same subject, key, as parent but with SAN", graph: TrustGraphDescription { roots: [RootDescription { subject: "root" }], leaf: "root", graph: [TrustGraphEdge {
        issuer: "root",
        subject: "root",
        type: LEAF_CERTIFICATE,
        mutate_template: function(mutable c: &Certificate) {
            c.dns_names = ["localhost"]
        },
    }] }, expected_chains: ["CN=root -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "ignore invalid EKU path", graph: TrustGraphDescription { roots: [RootDescription { subject: "root" }], leaf: "leaf", graph: [TrustGraphEdge { issuer: "root", subject: "inter a", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "root", subject: "inter c", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge {
        issuer: "inter c",
        subject: "inter b",
        type: INTERMEDIATE_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.ext_key_usage = [EXT_KEY_USAGE_CODE_SIGNING]
        },
    }, TrustGraphEdge {
        issuer: "inter a",
        subject: "inter b",
        type: INTERMEDIATE_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.ext_key_usage = [EXT_KEY_USAGE_SERVER_AUTH]
        },
    }, TrustGraphEdge {
        issuer: "inter b",
        subject: "leaf",
        type: LEAF_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.ext_key_usage = [EXT_KEY_USAGE_SERVER_AUTH]
        },
    }] }, expected_chains: ["CN=leaf -> CN=inter b -> CN=inter a -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "constrained root, invalid intermediate", graph: TrustGraphDescription { roots: [RootDescription { subject: "root", mutate_template: function(mutable t: &Certificate) {
        t.permitted_dns_domains = ["example.com"]
    } }], leaf: "leaf", graph: [TrustGraphEdge {
        issuer: "root",
        subject: "inter",
        type: INTERMEDIATE_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.dns_names = ["beep.com"]
        },
    }, TrustGraphEdge {
        issuer: "inter",
        subject: "leaf",
        type: LEAF_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.dns_names = ["www.example.com"]
        },
    }] }, expected_err: "x509: a root or intermediate certificate is not authorized to sign for this name: DNS name \"beep.com\" is not permitted by any constraint" }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "constrained intermediate, non-matching SAN", graph: TrustGraphDescription { roots: [RootDescription { subject: "root" }], leaf: "leaf", graph: [TrustGraphEdge {
        issuer: "root",
        subject: "inter",
        type: INTERMEDIATE_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.dns_names = ["beep.com"]
            t.permitted_dns_domains = ["example.com"]
        },
    }, TrustGraphEdge {
        issuer: "inter",
        subject: "leaf",
        type: LEAF_CERTIFICATE,
        mutate_template: function(mutable t: &Certificate) {
            t.dns_names = ["www.example.com"]
        },
    }] }, expected_chains: ["CN=leaf -> CN=inter -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "code constrained root, two paths, one valid", graph: TrustGraphDescription { roots: [RootDescription { subject: "root", constraint: function(chain: [&Certificate]) -> Error {
        for c in chain {
            if c.subject.common_name == "inter a" {
                return errors::new("bad")
            }
        }
        return nil
    } }], leaf: "leaf", graph: [
        TrustGraphEdge { issuer: "root", subject: "inter a", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "root", subject: "inter b", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter a", subject: "inter c", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter b", subject: "inter c", type: INTERMEDIATE_CERTIFICATE },
        TrustGraphEdge { issuer: "inter c", subject: "leaf", type: LEAF_CERTIFICATE }
    ] }, expected_chains: ["CN=leaf -> CN=inter c -> CN=inter b -> CN=root"] }, struct { name: string, graph: TrustGraphDescription, expected_chains: [string], expected_err: string } { name: "code constrained root, one invalid path", graph: TrustGraphDescription { roots: [RootDescription { subject: "root", constraint: function(chain: [&Certificate]) -> Error {
        for c in chain {
            if c.subject.common_name == "leaf" {
                return errors::new("bad")
            }
        }
        return nil
    } }], leaf: "leaf", graph: [TrustGraphEdge { issuer: "root", subject: "inter", type: INTERMEDIATE_CERTIFICATE }, TrustGraphEdge { issuer: "inter", subject: "leaf", type: LEAF_CERTIFICATE }] }, expected_err: "x509: certificate signed by unknown authority (possibly because of \"bad\" while trying to verify candidate authority certificate \"root\")" }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (roots, intermediates, mutable leaf) = build_trust_graph(t, tc.graph)
            let (chains, err) = leaf.verify(VerifyOptions { roots: roots, intermediates: intermediates })
            if err != nil and err.error() != tc.expected_err {
                t.common.fatalf("unexpected error: got %q, want %q", err, tc.expected_err)
            }
            if tc.expected_chains.length() == 0 {
                return
            }
            let got_chains = chains_to_strings(chains)
            if not slices::equal(got_chains, tc.expected_chains) {
                t.common.errorf("unexpected chains returned:\ngot:\n\t%s\nwant:\n\t%s", strings::join(got_chains, "\n\t"), strings::join(tc.expected_chains, "\n\t"))
            }
        })
    }
}

export function test_eku_enforcement(mutable t: &testing::T) {
    struct EkuDescs {
        export ek_us: [ExtKeyUsage],
        export unknown: [asn1::ObjectIdentifier],
    }
    let tests: [struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string }] = [struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "valid, full chain",
        root: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        inters: [EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] }],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH],
    }, struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "valid, only leaf has EKU",
        root: EkuDescs {},
        inters: [EkuDescs {}],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH],
    }, struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "invalid, serverAuth not nested",
        root: EkuDescs { ek_us: [EXT_KEY_USAGE_CLIENT_AUTH] },
        inters: [EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH] }],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH],
        err: "x509: certificate specifies an incompatible key usage",
    }, struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "valid, two EKUs, one path",
        root: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        inters: [EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH] }],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH],
    }, struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "invalid, ladder",
        root: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        inters: [EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH] }, EkuDescs { ek_us: [EXT_KEY_USAGE_CLIENT_AUTH] }, EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH] }, EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] }],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH],
        err: "x509: certificate specifies an incompatible key usage",
    }, struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "valid, intermediate has no EKU",
        root: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        inters: [EkuDescs {}],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH],
    }, struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "invalid, intermediate has no EKU and no nested path",
        root: EkuDescs { ek_us: [EXT_KEY_USAGE_CLIENT_AUTH] },
        inters: [EkuDescs {}],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH, EXT_KEY_USAGE_CLIENT_AUTH],
        err: "x509: certificate specifies an incompatible key usage",
    }, struct { name: string, root: EkuDescs, inters: [EkuDescs], leaf: EkuDescs, verify_ek_us: [ExtKeyUsage], err: string } {
        name: "invalid, intermediate has unknown EKU",
        root: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        inters: [EkuDescs { unknown: [[1, 2, 3]] }],
        leaf: EkuDescs { ek_us: [EXT_KEY_USAGE_SERVER_AUTH] },
        verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH],
        err: "x509: certificate specifies an incompatible key usage",
    }]
    let (k, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("failed to generate test key: %s", err)
    }
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable root_pool = new_cert_pool()
            let root = gen_cert_edge(t, "root", k, function(mutable c: &Certificate) {
                c.ext_key_usage = tc.root.ek_us
                c.unknown_ext_key_usage = tc.root.unknown
            }, ROOT_CERTIFICATE, nil, k)
            root_pool.add_cert(root)
            let mutable parent = root
            let mutable inter_pool = new_cert_pool()
            for (i, inter_ek_us) in tc.inters {
                let inter = gen_cert_edge(t, fmt::sprintf("inter %d", i), k, function(mutable c: &Certificate) {
                    c.ext_key_usage = inter_ek_us.ek_us
                    c.unknown_ext_key_usage = inter_ek_us.unknown
                }, INTERMEDIATE_CERTIFICATE, parent, k)
                inter_pool.add_cert(inter)
                parent = inter
            }
            let mutable leaf = gen_cert_edge(t, "leaf", k, function(mutable c: &Certificate) {
                c.ext_key_usage = tc.leaf.ek_us
                c.unknown_ext_key_usage = tc.leaf.unknown
            }, INTERMEDIATE_CERTIFICATE, parent, k)
            let (_, err) = leaf.verify(VerifyOptions { roots: root_pool, intermediates: inter_pool, key_usages: tc.verify_ek_us })
            if err == nil and tc.err != "" {
                t.common.errorf("expected error")
            } else if err != nil and err.error() != tc.err {
                t.common.errorf("unexpected error: got %q, want %q", err.error(), tc.err)
            }
        })
    }
}

export function test_verify_eku_root_as_leaf(mutable t: &testing::T) {
    let (mutable k, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("failed to generate key: %s", err)
    }
    for tc in [
        struct { root_ek_us: [ExtKeyUsage], verify_ek_us: [ExtKeyUsage], succeed: boolean } { verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH], succeed: true },
        struct { root_ek_us: [ExtKeyUsage], verify_ek_us: [ExtKeyUsage], succeed: boolean } { root_ek_us: [EXT_KEY_USAGE_SERVER_AUTH], succeed: true },
        struct { root_ek_us: [ExtKeyUsage], verify_ek_us: [ExtKeyUsage], succeed: boolean } { root_ek_us: [EXT_KEY_USAGE_SERVER_AUTH], verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH], succeed: true },
        struct { root_ek_us: [ExtKeyUsage], verify_ek_us: [ExtKeyUsage], succeed: boolean } { root_ek_us: [EXT_KEY_USAGE_SERVER_AUTH], verify_ek_us: [EXT_KEY_USAGE_ANY], succeed: true },
        struct { root_ek_us: [ExtKeyUsage], verify_ek_us: [ExtKeyUsage], succeed: boolean } { root_ek_us: [EXT_KEY_USAGE_ANY], verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH], succeed: true },
        struct { root_ek_us: [ExtKeyUsage], verify_ek_us: [ExtKeyUsage], succeed: boolean } { root_ek_us: [EXT_KEY_USAGE_CLIENT_AUTH], verify_ek_us: [EXT_KEY_USAGE_SERVER_AUTH], succeed: false }
    ] {
        t.run(fmt::sprintf("root EKUs %#v, verify EKUs %#v", tc.root_ek_us, tc.verify_ek_us), function(mutable t: &testing::T) {
            let tmpl = &Certificate {
                serial_number: big::new_int(1),
                subject: pkix::Name { common_name: "root" },
                not_before: time::now().add(-time::HOUR),
                not_after: time::now().add(time::HOUR),
                dns_names: ["localhost"],
                ext_key_usage: tc.root_ek_us,
            }
            let (root_der, mutable err) = create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
            if err != nil {
                t.common.fatalf("failed to create certificate: %s", err)
            }
            let mutable root: &Certificate = nil
            (root, err) = parse_certificate(root_der)
            if err != nil {
                t.common.fatalf("failed to parse certificate: %s", err)
            }
            let mutable roots = new_cert_pool()
            roots.add_cert(root)
            (_, err) = root.verify(VerifyOptions { roots: roots, key_usages: tc.verify_ek_us })
            if err == nil and not tc.succeed {
                t.common.error("verification succeed")
            } else if err != nil and tc.succeed {
                t.common.errorf("verification failed: %q", err)
            }
        })
    }
}

export function test_verify_nil_pub_key(mutable t: &testing::T) {
    let mutable c = &Certificate { raw_issuer: [1, 2, 3], authority_key_id: [1, 2, 3] }
    let mutable opts = &VerifyOptions {}
    opts.roots = new_cert_pool()
    let r = &Certificate { raw_subject: [1, 2, 3], subject_key_id: [1, 2, 3] }
    opts.roots.add_cert(r)
    let (_, err) = c.build_chains([r], nil, opts)
    {
        let (_, ok) = try_as<UnknownAuthorityError>(err)
        if not ok {
            t.common.fatalf("buildChains returned unexpected error, got: %v, want %v", err, UnknownAuthorityError {})
        }
    }
}

export function test_verify_bare_wildcard(mutable t: &testing::T) {
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("failed to generate key: %s", err)
    }
    let tmpl = &Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "test" },
        not_before: time::now().add(-time::HOUR),
        not_after: time::now().add(time::HOUR),
        dns_names: ["*"],
    }
    let mutable c_der: [byte] = nil
    (c_der, err) = create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
    if err != nil {
        t.common.fatalf("failed to create certificate: %s", err)
    }
    let mutable c: &Certificate = nil
    (c, err) = parse_certificate(c_der)
    if err != nil {
        t.common.fatalf("failed to parse certificate: %s", err)
    }
    {
        let err = c.verify_hostname("label")
        if err == nil {
            t.common.fatalf("VerifyHostname unexpected success with bare wildcard SAN")
        }
    }
}

export function test_policies_valid(mutable t: &testing::T) {
    let test_oid1 = must_new_oid_from_ints([1, 2, 840, 113554, 4, 1, 72585, 2, 1])
    let test_oid2 = must_new_oid_from_ints([1, 2, 840, 113554, 4, 1, 72585, 2, 2])
    let test_oid3 = must_new_oid_from_ints([1, 2, 840, 113554, 4, 1, 72585, 2, 3])
    let test_oid4 = must_new_oid_from_ints([1, 2, 840, 113554, 4, 1, 72585, 2, 4])
    let test_oid5 = must_new_oid_from_ints([1, 2, 840, 113554, 4, 1, 72585, 2, 5])
    let load_test_cert = function(mutable t: &testing::T, path: string) -> &Certificate {
        let (b, mutable err) = os::read_file(path)
        if err != nil {
            t.common.fatal(err)
        }
        let (p, _) = pem::decode(b)
        let mutable c: &Certificate = nil
        (c, err) = parse_certificate(p.bytes)
        if err != nil {
            t.common.fatal(err)
        }
        return c
    }
    let root = load_test_cert(t, "testdata/policy_root.pem")
    let root_cross_inhibit_mapping = load_test_cert(t, "testdata/policy_root_cross_inhibit_mapping.pem")
    let root2 = load_test_cert(t, "testdata/policy_root2.pem")
    let intermediate = load_test_cert(t, "testdata/policy_intermediate.pem")
    let intermediate_any = load_test_cert(t, "testdata/policy_intermediate_any.pem")
    let intermediate_mapped = load_test_cert(t, "testdata/policy_intermediate_mapped.pem")
    let intermediate_mapped_any = load_test_cert(t, "testdata/policy_intermediate_mapped_any.pem")
    let intermediate_mapped_oid3 = load_test_cert(t, "testdata/policy_intermediate_mapped_oid3.pem")
    let intermediate_require = load_test_cert(t, "testdata/policy_intermediate_require.pem")
    let intermediate_require1 = load_test_cert(t, "testdata/policy_intermediate_require1.pem")
    let intermediate_require2 = load_test_cert(t, "testdata/policy_intermediate_require2.pem")
    let intermediate_require_no_policies = load_test_cert(t, "testdata/policy_intermediate_require_no_policies.pem")
    let leaf = load_test_cert(t, "testdata/policy_leaf.pem")
    let leaf_any = load_test_cert(t, "testdata/policy_leaf_any.pem")
    let leaf_none = load_test_cert(t, "testdata/policy_leaf_none.pem")
    let leaf_oid1 = load_test_cert(t, "testdata/policy_leaf_oid1.pem")
    let leaf_oid2 = load_test_cert(t, "testdata/policy_leaf_oid2.pem")
    let leaf_oid3 = load_test_cert(t, "testdata/policy_leaf_oid3.pem")
    let leaf_oid4 = load_test_cert(t, "testdata/policy_leaf_oid4.pem")
    let leaf_oid5 = load_test_cert(t, "testdata/policy_leaf_oid5.pem")
    let leaf_require = load_test_cert(t, "testdata/policy_leaf_require.pem")
    let leaf_require1 = load_test_cert(t, "testdata/policy_leaf_require1.pem")
    struct TestCase {
        chain: [&Certificate],
        policies: [OID],
        require_explicit_policy: boolean,
        inhibit_policy_mapping: boolean,
        inhibit_any_policy: boolean,
        valid: boolean,
    }
    let mutable tests: [TestCase] = [TestCase { chain: [leaf, intermediate, root], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf, intermediate, root], policies: [test_oid1], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf, intermediate, root], policies: [test_oid2], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf, intermediate, root], policies: [test_oid3], require_explicit_policy: true, valid: false }, TestCase {
        chain: [leaf, intermediate, root],
        policies: [test_oid1, test_oid2],
        require_explicit_policy: true,
        valid: true,
    }, TestCase {
        chain: [leaf, intermediate, root],
        policies: [test_oid1, test_oid3],
        require_explicit_policy: true,
        valid: true,
    }, TestCase { chain: [leaf, intermediate, root], policies: [test_oid1], valid: true }, TestCase { chain: [leaf, intermediate, root], policies: [test_oid3], valid: true }, TestCase { chain: [leaf, intermediate_require, root], policies: [test_oid1], valid: true }, TestCase { chain: [leaf, intermediate_require, root], policies: [test_oid3], valid: false }, TestCase { chain: [leaf_none, intermediate_require, root], require_explicit_policy: true, valid: false }, TestCase { chain: [leaf_require, intermediate, root], valid: true }, TestCase { chain: [leaf_require, intermediate, root], policies: [test_oid1], valid: true }, TestCase { chain: [leaf_require, intermediate, root], policies: [test_oid3], valid: false }, TestCase { chain: [leaf, intermediate_require1, root], policies: [test_oid3], valid: false }, TestCase { chain: [leaf, intermediate_require2, root], policies: [test_oid3], valid: true }, TestCase { chain: [leaf_require1, intermediate, root], policies: [test_oid3], valid: true }, TestCase { chain: [leaf_require1, intermediate_require1, root], policies: [test_oid3], valid: false }, TestCase { chain: [leaf_require, intermediate_require2, root], policies: [test_oid3], valid: false }, TestCase { chain: [leaf, intermediate_require_no_policies, root], policies: [test_oid1], valid: false }, TestCase { chain: [leaf_any, intermediate, root], policies: [test_oid1], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf_any, intermediate, root], policies: [test_oid3], require_explicit_policy: true, valid: false }, TestCase { chain: [leaf, intermediate_any, root], policies: [test_oid1], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf, intermediate_any, root], policies: [test_oid3], require_explicit_policy: true, valid: false }, TestCase {
        chain: [leaf_any, intermediate_any, root],
        policies: [test_oid1],
        require_explicit_policy: true,
        valid: true,
    }, TestCase {
        chain: [leaf_any, intermediate_any, root],
        policies: [test_oid3],
        require_explicit_policy: true,
        valid: true,
    }, TestCase { chain: [root], policies: [test_oid1], require_explicit_policy: true, valid: true }, TestCase {
        chain: [leaf_oid1, intermediate_mapped_oid3, root],
        policies: [test_oid3],
        require_explicit_policy: true,
        valid: true,
    }, TestCase {
        chain: [leaf_oid4, intermediate_mapped_oid3, root],
        policies: [test_oid4],
        require_explicit_policy: true,
        valid: false,
    }, TestCase {
        chain: [leaf_oid1, intermediate_mapped_oid3, root],
        policies: [test_oid3],
        require_explicit_policy: true,
        inhibit_policy_mapping: true,
        valid: false,
    }, TestCase {
        chain: [leaf_oid1, intermediate_mapped_oid3, root_cross_inhibit_mapping, root2],
        policies: [test_oid3],
        require_explicit_policy: true,
        valid: false,
    }]
    for use_any in [false, true] {
        let mutable intermediate: &Certificate = nil
        if use_any {
            intermediate = intermediate_mapped_any
        } else {
            intermediate = intermediate_mapped
        }
        let extra_tests: [TestCase] = [TestCase { chain: [leaf, intermediate, root], policies: [test_oid3], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf_oid1, intermediate, root], policies: [test_oid3], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf_oid2, intermediate, root], policies: [test_oid3], require_explicit_policy: true, valid: true }, TestCase {
            chain: [leaf_oid3, intermediate, root],
            policies: [test_oid3],
            require_explicit_policy: true,
            valid: use_any,
        }, TestCase {
            chain: [leaf_oid1, intermediate, root],
            policies: [test_oid1],
            require_explicit_policy: true,
            valid: not use_any,
        }, TestCase { chain: [leaf_oid4, intermediate, root], policies: [test_oid4], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf_oid4, intermediate, root], policies: [test_oid5], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf_oid5, intermediate, root], policies: [test_oid4], require_explicit_policy: true, valid: true }, TestCase { chain: [leaf_oid5, intermediate, root], policies: [test_oid5], require_explicit_policy: true, valid: true }, TestCase {
            chain: [leaf_oid4, intermediate, root],
            policies: [test_oid4, test_oid5],
            require_explicit_policy: true,
            valid: true,
        }]
        tests = tests.extend(extra_tests)
    }
    for (i, tc) in tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let valid = policies_valid(tc.chain, VerifyOptions {
                certificate_policies: tc.policies,
                require_explicit_policy: tc.require_explicit_policy,
                inhibit_policy_mapping: tc.inhibit_policy_mapping,
                inhibit_any_policy: tc.inhibit_any_policy,
            })
            if valid != tc.valid {
                t.common.errorf("policiesValid: got %t, want %t", valid, tc.valid)
            }
        })
    }
}

export function test_invalid_policy_with_any_key_usage(mutable t: &testing::T) {
    let load_test_cert = function(mutable t: &testing::T, path: string) -> &Certificate {
        let (b, mutable err) = os::read_file(path)
        if err != nil {
            t.common.fatal(err)
        }
        let (p, _) = pem::decode(b)
        let mutable c: &Certificate = nil
        (c, err) = parse_certificate(p.bytes)
        if err != nil {
            t.common.fatal(err)
        }
        return c
    }
    let test_oid3 = must_new_oid_from_ints([1, 2, 840, 113554, 4, 1, 72585, 2, 3])
    let root = load_test_cert(t, "testdata/policy_root.pem")
    let intermediate = load_test_cert(t, "testdata/policy_intermediate_require.pem")
    let mutable leaf = load_test_cert(t, "testdata/policy_leaf.pem")
    let expected_err = "x509: no valid chains built: 1 candidate chains with invalid policies"
    let mutable roots = new_cert_pool()
    let mutable intermediates = new_cert_pool()
    roots.add_cert(root)
    intermediates.add_cert(intermediate)
    let (_, err) = leaf.verify(VerifyOptions {
        roots: roots,
        intermediates: intermediates,
        key_usages: [EXT_KEY_USAGE_ANY],
        certificate_policies: [test_oid3],
    })
    if err == nil {
        t.common.fatal("unexpected success, invalid policy shouldn't be bypassed by passing VerifyOptions.KeyUsages with ExtKeyUsageAny")
    } else if err.error() != expected_err {
        t.common.fatalf("unexpected error, got %q, want %q", err, expected_err)
    }
}

export function test_certificate_chain_signed_by_ecdsa(mutable t: &testing::T) {
    let (mutable ca_key, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable root = &Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "X" },
        not_before: time::now().add(-time::HOUR),
        not_after: time::now().add(365 * 24 * time::HOUR),
        is_ca: true,
        key_usage: KEY_USAGE_CERT_SIGN | KEY_USAGE_CRL_SIGN,
        basic_constraints_valid: true,
    }
    let mutable ca_der: [byte] = nil
    (ca_der, err) = create_certificate(rand::reader, root, root, &ca_key.public_key, ca_key)
    if err != nil {
        t.common.fatal(err)
    }
    (root, err) = parse_certificate(ca_der)
    if err != nil {
        t.common.fatal(err)
    }
    let (mutable leaf_key, _) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    let mutable leaf = &Certificate {
        serial_number: big::new_int(42),
        subject: pkix::Name { common_name: "leaf" },
        not_before: time::now().add(-10 * time::MINUTE),
        not_after: time::now().add(24 * time::HOUR),
        key_usage: KEY_USAGE_DIGITAL_SIGNATURE,
        ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
        basic_constraints_valid: true,
    }
    let mutable leaf_der: [byte] = nil
    (leaf_der, err) = create_certificate(rand::reader, leaf, root, &leaf_key.public_key, ca_key)
    if err != nil {
        t.common.fatal(err)
    }
    (leaf, err) = parse_certificate(leaf_der)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable inter: &Certificate = nil
    (inter, err) = parse_certificate(dsa_self_signed_cnx(t))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable inters = new_cert_pool()
    inters.add_cert(root)
    inters.add_cert(inter)
    let want_err = "certificate signed by unknown authority"
    (_, err) = leaf.verify(VerifyOptions { intermediates: inters, roots: new_cert_pool() })
    if not strings::contains(err.error(), want_err) {
        t.common.errorf("got %v, want %q", err, want_err)
    }
}

// dsa_self_signed_cnx produces DER-encoded
// certificate with the properties:
// Subject=Issuer=CN=X
// DSA SPKI
// Matching inner/outer signature OIDs
// Dummy ECDSA signature
function dsa_self_signed_cnx(mutable t: &testing::T) -> [byte] {
    t.common.helper()
    let mutable params = dsa::Parameters {}
    {
        let err = dsa::generate_parameters(&params, rand::reader, dsa::L1024_N160)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable dsa_priv = dsa::PrivateKey {}
    dsa_priv.public_key.parameters = params
    {
        let err = dsa::generate_key(&dsa_priv, rand::reader)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let dsa_pub = &dsa_priv.public_key
    struct DsaParams {
        export p: &big::Int,
        export q: &big::Int,
        export g: &big::Int,
    }
    let (param_der, mutable err) = asn1::marshal(DsaParams { p: dsa_pub.parameters.p, q: dsa_pub.parameters.q, g: dsa_pub.parameters.g })
    if err != nil {
        t.common.fatal(err)
    }
    let mutable y_der: [byte] = nil
    (y_der, err) = asn1::marshal(dsa_pub.y)
    if err != nil {
        t.common.fatal(err)
    }
    let spki = PublicKeyInfo { algorithm: pkix::AlgorithmIdentifier { algorithm: oid_public_key_dsa, parameters: asn1::RawValue { full_bytes: param_der } }, public_key: asn1::BitString { bytes: y_der, bit_length: 8 * y_der.length() } }
    let rdn = pkix::Name { common_name: "X" }.to_rdn_sequence()
    let mutable b: [byte] = nil
    (b, err) = asn1::marshal(rdn)
    if err != nil {
        t.common.fatal(err)
    }
    let raw_name = asn1::RawValue { full_bytes: b }
    let algo_ident = pkix::AlgorithmIdentifier { algorithm: oid_signature_dsa_with_sha256 }
    let tbs = TbsCertificate {
        version: 0,
        serial_number: big::new_int(1002),
        signature_algorithm: algo_ident,
        issuer: raw_name,
        validity: Validity { not_before: time::now().add(-time::HOUR), not_after: time::now().add(24 * time::HOUR) },
        subject: raw_name,
        public_key: spki,
    }
    let c = Certificate_inner { tbs_certificate: tbs, signature_algorithm: algo_ident, signature_value: asn1::BitString { bytes: [0], bit_length: 8 } }
    let mutable dsa_der: [byte] = nil
    (dsa_der, err) = asn1::marshal(c)
    if err != nil {
        t.common.fatal(err)
    }
    return dsa_der
}

export function test_verify_hostname_ip_addresses(mutable t: &testing::T) {
    let mutable cert = &Certificate { ip_addresses: [net::parse_ip("192.0.2.1"), net::parse_ip("fe80::1")] }
    let tests: [struct { name: string, host: string, match: boolean }] = [
        struct { name: string, host: string, match: boolean } { name: "IPv4", host: "192.0.2.1", match: true },
        struct { name: string, host: string, match: boolean } { name: "IPv4 bracketed", host: "[192.0.2.1]", match: true },
        struct { name: string, host: string, match: boolean } { name: "IPv4 mismatch", host: "192.0.2.2" },
        struct { name: string, host: string, match: boolean } { name: "IPv6", host: "fe80::1", match: true },
        struct { name: string, host: string, match: boolean } { name: "IPv6 bracketed", host: "[fe80::1]", match: true },
        struct { name: string, host: string, match: boolean } { name: "IPv6 with zone", host: "fe80::1%eth0", match: true },
        struct { name: string, host: string, match: boolean } { name: "IPv6 with zone bracketed", host: "[fe80::1%eth0]", match: true },
        struct { name: string, host: string, match: boolean } { name: "IPv6 mismatch", host: "fe80::2" },
        struct { name: string, host: string, match: boolean } { name: "IPv6 with zone mismatch", host: "fe80::2%eth0" }
    ]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let err = cert.verify_hostname(tc.host)
            if tc.match and err != nil {
                t.common.errorf("VerifyHostname(%q) = %v, want nil", tc.host, err)
            }
            if not tc.match and err == nil {
                t.common.errorf("VerifyHostname(%q) = nil, want error", tc.host)
            }
        })
    }
}
